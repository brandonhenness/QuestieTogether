local _, ns = ...
local Exchange = {}
ns.Exchange = Exchange

-- A native offer goes to the entire party. Each participant announces at
-- most one candidate. Everyone independently selects the same quest and
-- sender, then checks their own eligibility before the sender can proceed.
local OFF, READY, BUSY, RETRY = 0, 1, 2, 3
local PASS, WANT, VETO, LOADING = 0, 1, 2, 3
local HEARTBEAT, EXPIRY, SETTLE = 5, 12, 2
local peers, deferred, offered = {}, {}, {}
local last, sentAt, stable, expected, paused, lastOffer

function Exchange:Reset()
    peers, deferred, offered = {}, {}, {}
    last, sentAt, stable, expected, paused, lastOffer = nil, nil, nil, nil, nil, nil
    self.status = nil
end

function Exchange:Stop()
    paused, stable = true, nil
end

function Exchange:Resume()
    paused, stable = nil, nil
end

function Exchange:Skip(id)
    offered[id] = true
end

-- Once every player who requested the offer actually has the quest, it
-- can be reconsidered for someone who was still ineligible (e.g. full log).
-- A timeout or decline never clears the original skip.
function Exchange:Delivered(id, now)
    offered[id], deferred[id] = nil, now + 60
end

-- Only Sync's verified party sender can update their own vote. IDs and
-- the sender's position in GUID order are sufficient. No names go on wire.
function Exchange:Receive(guid, data, now)
    if not guid or not (ns.settings.autoShare or ns.settings.autoAccept) then return false end
    local state, proposal, choice, slot, reply, pushed = data:match("^([0-3]):(%d+):(%d+):([0-5]):([0-3]):(%d+)$")
    if not state or #proposal > 8 or #choice > 8 or #pushed > 8 then return false end
    peers[guid] = {time = now, state = tonumber(state), proposal = tonumber(proposal),
        choice = tonumber(choice), slot = tonumber(slot), reply = tonumber(reply), pushed = tonumber(pushed)}
    return true
end

local function announce(now, state, proposal, choice, slot, reply)
    local packet = table.concat({state, proposal or 0, choice or 0, slot or 0, reply or PASS, lastOffer or 0}, ":")
    if last == packet and now - sentAt < HEARTBEAT then return true end
    if not ns.Sync:Announce(packet, now) then return false end
    last, sentAt = packet, now
    return true
end

local function membersReady(now)
    for i = 2, #ns.members do
        local m = ns.members[i]
        local vote = peers[m.guid]
        if not vote or now - vote.time > EXPIRY or vote.state == OFF then return false end
    end
    return true
end

-- A recent, affirmative local vote is necessary but never sufficient for
-- acceptance. Sharing revalidates the actual dialog and the character.
function Exchange:Expected(id, guid, now)
    return expected and expected.id == id and expected.guid == guid and now <= expected.untilTime
        and ns.Sync:ExchangeReady(now) and membersReady(now)
end

local function candidate(now)
    if paused or not ns.settings.autoShare then return 0 end
    local best, rank
    for _, row in ipairs(ns.rows) do
        local id = row.id
        local due = deferred[id] or 0
        if row.mine and row.localQuest and row.holders < #ns.members and not offered[id]
            and now >= due and (not best or due < rank or (due == rank and id < best))
            and ns.Sharing:CanPropose(id) then best, rank = id, due end
    end
    return best or 0
end

local function winner(proposal, state)
    local choice, owner = proposal, ns.members[1].guid
    for i = 2, #ns.members do
        local member = ns.members[i]
        local peer = peers[member.guid]
        local id = peer.proposal
        -- Fresh proposals take priority over retries even across holders.
        if id > 0 and member.quests[id] and (choice == 0 or peer.state < state or
            (peer.state == state and (id < choice or (id == choice and member.guid < owner)))) then
            choice, owner, state = id, member.guid, peer.state
        end
    end
    if choice == 0 then return 0, nil, 0 end
    local slot = 1
    for _, member in ipairs(ns.members) do
        if member.guid < owner then slot = slot + 1 end
    end
    return choice, owner, slot
end

local function vote(id)
    if id == 0 then return PASS end
    local row = ns.byID[id]
    if not row then return VETO end
    if row.mine or row.turnedIn then return PASS end
    if not row.localQuest or row.players[1].state ~= "Not in log" or ns.Sharing:Declined(id) then return VETO end
    if ns.Sharing:CanReceive(id) then return WANT end
    if ns.Sharing:Loading(id) then return LOADING end
    return PASS
end

local function agreed(id, slot)
    local wanted, veto = {}, false
    for i = 2, #ns.members do
        local p = peers[ns.members[i].guid]
        if p.choice ~= id or p.slot ~= slot or p.reply == LOADING then return nil end
        if p.reply == WANT then wanted[ns.members[i].guid] = true end
        if p.reply == VETO then veto = true end
    end
    return not veto and next(wanted) and wanted or false
end

-- Called from the half-second ticker, never a message handler. Wait for
-- all votes and a quiet period. One in-flight dialog blocks the next offer.
function Exchange:Tick(now, busy)
    if not (ns.settings.autoShare or ns.settings.autoAccept) or not ns.Sync:ExchangeReady(now) then
        stable, expected = nil, nil
        self.status = "Waiting for full QT sync in a private party"
        if last and announce(now, OFF) then last, peers = nil, {} end
        return
    end
    local ready = membersReady(now)
    local waiting = not ready or busy
    if ready then
        for i = 2, #ns.members do
            local m = ns.members[i]
            local p = peers[m.guid]
            if p.state == BUSY then waiting = true end
            if p.pushed > 0 and m.quests[p.pushed] then offered[p.pushed] = true end
        end
    end
    if waiting then
        stable = nil
        self.status = ready and "Waiting for the party to finish" or "Waiting for everyone to enable sharing or accepting"
        announce(now, busy and BUSY or READY)
        return
    end

    local proposal = candidate(now)
    local state = deferred[proposal] and RETRY or READY
    local id, owner, slot = winner(proposal, state)
    local reply = vote(id)
    self.status = paused and "Outgoing offers paused" or (id == 0 and "Ready" or "Checking quest #" .. id)
    if not announce(now, state, proposal, id, slot, reply) then stable = nil return end
    if reply == WANT then expected = {id = id, guid = owner, untilTime = now + 6} end
    if id == 0 then stable = nil return end

    local recipients = agreed(id, slot)
    if recipients == false and reply ~= WANT then
        -- Revisit a full log or missing prerequisite later. A different
        -- eligible quest should get its turn first, even for co-holders.
        deferred[id] = now + 45
    end
    if not recipients or owner ~= ns.members[1].guid then
        stable = nil
        return
    end
    if not stable or stable.id ~= id then stable = {id = id, since = now} return end
    if now - stable.since < SETTLE then return end
    stable, offered[id] = nil, true
    local ok, message = ns.Sharing:OfferAutomatic(id, now, recipients)
    if ok then
        lastOffer = id
        announce(now, BUSY)
    else
        ns:Print(message)
    end
end
