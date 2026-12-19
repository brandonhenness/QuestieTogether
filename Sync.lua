local _, ns = ...

-- Party transport. Only numbers and separators cross the wire. Never use
-- addon messages as a source of player names, UI text, or quest actions.
local Sync = { prefix = "QTogether1" }
ns.Sync = Sync

local MAX_QUESTS, MAX_OBJECTIVES, MAX_COUNT = 100, 32, 99999999
local CHUNK, MAX_PARTS = 200, 64
local REFRESH, STALE, EXPIRE = 60, 130, 240
local ASK_INTERVAL = 10
local kinds = { "item", "monster", "other" }
local codes = { item = 1, monster = 2, other = 3 }
local peers, senders = {}, {}
local started, enabled, channel, serial
local current, previous, batch
local resync, full, nextResync, nextFull, refreshAt, retryAt
local nextAsk = 0
local sent, received, failures, lastFailure = 0, 0, 0
-- Optional mode 5 uses its own counter so older clients can ignore it
-- without seeing a gap in their quest-log delta stream.
local turnSerial, reports
local planSerial, nextPlan, tickSends
local MAX_MATCHES = 4 * MAX_QUESTS
local pin, nextPin, pinSerial = nil, 0, 0

local function partyChannel()
    if ns.preview or (UnitInBattleground and UnitInBattleground("player")) then return nil end
    if IsInRaid and IsInRaid() then return nil end
    if IsInGroup and not IsInGroup() then return nil end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    return "PARTY"
end

local function integer(n, max)
    return type(n) == "number" and n >= 0 and n <= max and n == math.floor(n)
end

local function count(n)
    return integer(n, MAX_COUNT) and n or "-"
end

-- Each record is id,ready,kind.have.need,... where kind + 3 means done.
-- A dash preserves an unknown value independently of a confirmed zero.
local function encode(id, quest)
    if not integer(id, 99999999) or id == 0 or type(quest) ~= "table" then return end
    local fields = { id, quest.ready and 1 or 0 }
    local objectives = quest.objectives or {}
    if #objectives > MAX_OBJECTIVES then return end
    for _, o in ipairs(objectives) do
        local code = (codes[o.kind] or 3) + (o.done and 3 or 0)
        fields[#fields + 1] = code .. "." .. count(o.have) .. "." .. count(o.need)
    end
    return table.concat(fields, ",")
end

local function decodeCount(token)
    if token == "-" then return nil end
    if #token > 8 or not token:match("^%d+$") then return false end
    return tonumber(token)
end

local function decode(data)
    local quests, size = {}, 0
    if data == "" then return quests end
    for record in (data .. ";"):gmatch("([^;]*);") do
        size = size + 1
        local id, ready, rest = record:match("^(%d+),([01])(.*)$")
        if not id or #id > 8 or size > MAX_QUESTS then return end
        id = tonumber(id)
        if id == 0 or quests[id] or (rest ~= "" and rest:sub(1, 1) ~= ",") then return end
        local objectives = {}
        for field in rest:gmatch(",([^,]*)") do
            local code, have, need = field:match("^([1-6])%.([%d%-]+)%.([%d%-]+)$")
            if not code or #objectives >= MAX_OBJECTIVES then return end
            code, have, need = tonumber(code), decodeCount(have), decodeCount(need)
            if have == false or need == false then return end
            objectives[#objectives + 1] = {
                kind = kinds[(code - 1) % 3 + 1], done = code > 3, have = have, need = need,
            }
        end
        quests[id] = { ready = ready == "1", objectives = objectives }
    end
    return quests
end

function Sync:Start()
    if not started then
        started = true
        local api = C_ChatInfo or {}
        local ok, result = pcall(api.RegisterAddonMessagePrefix, self.prefix)
        -- Modern clients return an enum (0 success, 1 already registered).
        enabled = ok and (result == true or result == 0 or result == 1)
            and type(api.SendAddonMessage) == "function"
        serial = math.floor((GetServerTime and GetServerTime() or GetTime()) * 1000)
        turnSerial = serial
        planSerial, nextPlan = serial, 0
    end
    return enabled
end

-- Derive aliases exclusively from the roster. Reserve the player's own names
-- and reject collisions even if the host reports conflicting qualified names.
local function alias(aliases, name, peer)
    local previousPeer = aliases[name]
    if previousPeer == nil then aliases[name] = peer
    elseif previousPeer ~= peer then aliases[name] = false end
end

local function addNames(aliases, m, peer, realm)
    local base, home = m.key:match("^([^-]+)%-(.*)$")
    local name = m.name or base or m.key
    local regional = m.regional
    if home and home ~= "" then alias(aliases, m.key, peer) end
    if m.qualified and m.qualified:sub(1, #name + 1) == name .. "-" and #m.qualified > #name + 1 then
        alias(aliases, m.qualified, peer)
    end
    -- Forever has regionally unique "First Last" names. A missing realm
    -- must not prevent matching the bare name supplied by CHAT_MSG_ADDON.
    if not m.ambiguous and (regional or home == realm) then
        alias(aliases, name, peer)
        if regional and (not home or home == "") then alias(aliases, name .. "-", peer) end
    end
end

function Sync:ResetPin()
    pin, nextPin = nil, 0
    for _, peer in pairs(peers) do peer.pinOffer = nil end
end

function Sync:SetRoster(members)
    local route = enabled and #members >= 2 and #members <= 5 and partyChannel() or nil
    local updated, aliases = {}, {}
    local changed, continuing = route ~= channel, false
    if route then
        local realm = members[1].key:match("%-(.*)$")
        addNames(aliases, members[1], false, realm)
        for i = 2, #members do
            local m = members[i]
            local p = peers[m.key]
            if not p or p.guid ~= m.guid or p.online ~= m.online or route ~= channel then
                p = { key = m.key, guid = m.guid, online = m.online,
                    nextAsk = p and p.guid == m.guid and p.nextAsk or 0,
                    status = m.online and "waiting" or "offline" }
                changed = true
            else
                continuing = true
            end
            p.unit, p.ambiguous = m.unit, m.ambiguous
            updated[m.key] = p
            addNames(aliases, m, p, realm)
        end
    end
    for key in pairs(peers) do
        if not updated[key] then changed = true end
    end
    -- Keep the choice through an ordinary join, never across disband,
    -- channel changes or replacement of the entire group.
    if not continuing then self:ResetPin()
    elseif pin and pin.peer and updated[pin.key] ~= pin.peer then pin.retired = true end
    peers, senders, channel = updated, aliases, route
    if changed then
        sent, received, failures, lastFailure = 0, 0, 0, nil
        previous, batch = nil, nil
        reports = {dirty = true, nextCheck = 0, refresh = 0, last = ""}
        resync, full, nextResync, nextFull, refreshAt, retryAt = true, true, 0, 0, 0, 0
        if not route then current = nil end
    end
end

function Sync:Status()
    if not enabled then return "Sync unavailable" end
    if not channel then return "No party channel" end
    local text = channel .. "  ·  " .. sent .. " sent  ·  " .. received .. " received"
    if failures > 0 then text = text .. "  ·  " .. failures .. " failed (" .. lastFailure .. ")" end
    return text
end

function Sync:Get(key)
    local p = peers[key]
    if not p then return nil, "waiting", false end
    return p.quests, p.status, p.status == "live" and p.complete or false, p.status == "live" and p.turnedIn or nil
end

function Sync:Publish(quests, complete)
    if not channel then return end
    local records, size, bytes = {}, 0, 0
    for id, quest in pairs(quests) do
        local record = encode(id, quest)
        if not record then
            complete = false
        elseif size >= MAX_QUESTS or bytes + #record + 1 > CHUNK * MAX_PARTS then
            complete = false
            break
        else
            size, bytes = size + 1, bytes + #record + 1
            records[id] = record
        end
    end
    -- A completion flag can trail the removal event. Give a watched
    -- destination a few quick rechecks before the usual periodic refresh.
    if current and ns.PartyChains then
        for id in pairs(current.records) do
            if not records[id] and ns.PartyChains:Leading(id) then
                reports.nextCheck, reports.retryUntil = 0, GetTime() + 7
                break
            end
        end
    end
    current = { records = records, complete = complete == true }
    reports.dirty = true
end

function Sync:Resync()
    if not channel then return false end
    resync, full = true, true
    return true
end

local function invalidate(p)
    p.pending = nil
    p.pendingReport, p.turnedIn = nil, nil
    resync = true
    if p.status == "live" then
        p.status = "stale"
        ns:PeerChanged(p.key)
    end
end

local function currentMember(p)
    if not p or not p.online then return false end
    -- A unit slot can be reassigned before the next roster refresh.
    if p.guid and p.unit and UnitGUID then
        local guid = UnitGUID(p.unit)
        if (issecretvalue and issecretvalue(guid)) or guid ~= p.guid then return false end
    end
    return true
end

local function live(p, now)
    return p.status == "live" and not p.pending and now - p.time <= STALE
end

-- One party goal, independent of personal navigation. Only an explicit
-- local action can create an outgoing pin. The author alone repeats it with
-- full logs, so a late joiner can recover without any relay or echo loop.
local function pinEnabled()
    return ns.active and ns.settings and ns.settings.syncPin == true and not ns.preview
        and channel and channel == partyChannel()
end

local function held(id)
    if not id or id == 0 then return false end
    for i, m in ipairs(ns.members) do
        if m.online and (m.status == "live" or m.status == "questie") and m.quests and m.quests[id]
            and (i == 1 or currentMember(peers[m.key])) then
            return true
        end
    end
    return false
end

-- Server seconds supply a common clock. Within one second the next click
-- advances past the last observed choice. Concurrent clicks use the same
-- roster identity on every client regardless of party slot or packet order.
local function pinTime()
    return math.floor(GetServerTime and GetServerTime() or GetTime()) * 1000 + 1
end

function Sync:SetPin(id)
    if not pinEnabled() or (issecretvalue and issecretvalue(id)) then return false end
    if id ~= nil and (not integer(id, MAX_COUNT) or not held(id)) then return false end
    local me = ns.members[1]
    -- Do not reuse a stamp if sync is toggled off and on within one second.
    pinSerial = math.max(pinTime(), pinSerial + 1, pin and pin.revision + 1 or 1)
    pin = {revision = pinSerial, rank = me.guid or me.key, key = me.key, id = id or 0, dirty = true}
    return true
end

local function newer(choice)
    return not pin or choice.revision > pin.revision or
        (choice.revision == pin.revision and choice.rank > pin.rank)
end

local function receivePin(p, stamp, value)
    local now = GetTime()
    if not pinEnabled() or not live(p, now) or #stamp > 14 or #value > 8
        or stamp:sub(1, 1) == "0" or (#value > 1 and value:sub(1, 1) == "0") then return end
    local revision, id = tonumber(stamp), tonumber(value)
    if revision > pinTime() + 5000 then return end
    if pin and pin.peer == p and revision == pin.revision and id == pin.id then
        pin.seen = now
        if pin.expired then pin.expired = nil; ns:RequestRefresh() end
        return
    end
    local choice = {revision = revision, id = id, rank = p.guid or p.key, key = p.key, peer = p, seen = now}
    if not newer(choice) then return end
    if id ~= 0 and not held(id) then
        -- Another teammate can be the sole holder. Their snapshot may
        -- arrive after this one. Do not displace a known pin on speculation.
        if not p.pinOffer or revision > p.pinOffer.revision or now - p.pinOffer.seen > 30 then
            p.pinOffer = choice
        end
        return
    end
    received = received + 1
    pin = choice
    ns:RequestRefresh()
end

local function activePin(now)
    if not pin or pin.retired or pin.expired then return false end
    local p = pin.peer
    return not p or (currentMember(p) and p.status == "live"
        and now - p.time <= STALE and now - pin.seen <= STALE)
end

function Sync:ResolvePin()
    if not pinEnabled() then return ns.pin end
    local now = GetTime()
    for _, p in pairs(peers) do
        local choice = p.pinOffer
        if choice then
            if not newer(choice) or now - choice.seen > 30 or not currentMember(p) or not live(p, now) then
                p.pinOffer = nil
            elseif held(choice.id) then
                received = received + 1
                pin, p.pinOffer = choice, nil
            end
        end
    end
    if not pin then return ns.pin end
    if not activePin(now) then return end
    if held(pin.id) then return pin.id end
    -- Do not resurrect a handed-in goal if someone picks it up later.
    -- Keep the revision to block delayed older selections and clears.
    if pin.id ~= 0 then
        for _, m in ipairs(ns.members) do if not m.complete then return end end
        pin.retired = true
    end
end

function Sync:PinOwner(id)
    if pin and id == pin.id and pinEnabled() and activePin(GetTime()) and held(id) then return pin.key end
end

-- Require complete logs on the normal party channel. Never infer consent
-- from Questie data, an old snapshot, or an unanswered request.
function Sync:ExchangeReady(now)
    if channel ~= "PARTY" or partyChannel() ~= channel or not current or not current.complete
        or not previous or not previous.complete or now < retryAt then return false end
    for _, m in ipairs(ns.members) do
        if m.status ~= "live" or not m.quests or not m.complete then return false end
    end
    for i = 2, #ns.members do
        local m = ns.members[i]
        local p = peers[m.key]
        if not currentMember(p) or p.guid ~= m.guid or not live(p, now) or not p.complete then return false end
    end
    return true
end

local function senderPeer(sender)
    if type(sender) ~= "string" or sender == "" then return end
    local exact = senders[sender]
    if exact ~= nil or not Ambiguate then return exact end
    -- Use Questie's AceComm normalization. If the game shortens an unfamiliar
    -- realm-qualified sender, require it to resolve to this exact party slot.
    local ok, name = pcall(Ambiguate, sender, "none")
    if not ok or (issecretvalue and issecretvalue(name)) or type(name) ~= "string" then return end
    local peer = senders[name]
    if not peer or peer.ambiguous then return end
    if sender:find("-", 1, true) then
        if not UnitIsUnit or not peer.unit then return end
        local checked, same = pcall(UnitIsUnit, sender, peer.unit)
        if not checked or (issecretvalue and issecretvalue(same)) or not same then return end
    end
    return peer
end

-- A report can only describe our active quests or a destination this
-- sender held while we were catching up. Empty reports withdraw matches.
local function receiveReport(p, revision, data)
    local matches, count = {}, 0
    if data ~= "" then
        for token in (data .. ","):gmatch("([^,]*),") do
            if #token > 8 or not token:match("^[1-9]%d*$") then return end
            local id = tonumber(token)
            count = count + 1
            if count > MAX_MATCHES or matches[id] then return end
            matches[id] = true
        end
    end
    for id in pairs(matches) do
        if p.quests[id] or (not current.records[id] and not
            (ns.PartyChains and ns.PartyChains:Expected(p.key, id))) then matches[id] = nil end
    end
    local old = p.turnedIn
    p.reportRevision, p.reportTime = revision, GetTime()
    p.turnedIn = next(matches) and matches or nil
    if old or p.turnedIn then ns:PeerChanged(p.key) end
end

-- 1? requests a fresh snapshot. Data packets contain protocol, revision,
-- mode (1 full, 2 partial, 3 delta), index, total parts, and record bytes.
-- A snapshot replaces the log atomically. Deltas only update existing IDs
-- or add new IDs. A removal or completeness change always sends a snapshot.
function Sync:Receive(prefix, message, distribution, sender)
    if issecretvalue and (issecretvalue(prefix) or issecretvalue(message)
        or issecretvalue(distribution) or issecretvalue(sender)) then return end
    if prefix ~= self.prefix or not channel or channel ~= distribution or channel ~= partyChannel() then return end
    local p = senderPeer(sender)
    if not currentMember(p) or type(message) ~= "string" or #message > 240 then return end
    -- Optional 1:6:<revision>:<goal>, zero clears. It cannot be mistaken
    -- for a snapshot, even by earlier clients on the same protocol.
    local stamp, goal = message:match("^1:6:(%d+):(%d+)$")
    if stamp then return receivePin(p, stamp, goal) end
    -- Separate from snapshot revisions. Older clients ignore these records.
    -- The receiver stores a short-lived vote only. It never pushes a quest.
    if message:sub(1, 2) == "1!" then
        if channel ~= "PARTY" or not ns.Exchange then return end
        local revision, data = message:match("^1!(%d+):([%d:]+)$")
        if not revision or #revision > 15 or tonumber(revision) <= (p.planSerial or 0) then return end
        if ns.Exchange:Receive(p.guid, data, GetTime()) then
            p.planSerial = tonumber(revision)
            received = received + 1
        end
        return
    elseif message == "1?" then
        received = received + 1
        full = true
        reports.refresh = 0
        return
    elseif message:match("^[2-9]%?$") then
        received = received + 1
        if p.status ~= "incompatible" then
            p.quests, p.pending, p.status = nil, nil, "incompatible"
            p.pendingReport, p.turnedIn = nil, nil
            ns:PeerChanged(p.key)
        end
        return
    end
    -- Optional 1:4:<questID> is outside the snapshot grammar. Notify the
    -- local player only. A message never authorizes a native quest share.
    local request = message:match("^1:4:([1-9]%d*)$")
    if request then
        local now = GetTime()
        if #request > 8 or now < p.nextAsk or not live(p, now) or not p.complete then return end
        received = received + 1
        local id = tonumber(request)
        if current and current.records[id] and not p.quests[id] and ns.OnAsk then
            p.nextAsk = now + ASK_INTERVAL
            ns:OnAsk(p.key, id)
        end
        return
    end
    local revision, mode, index, total, part = message:match("^1:(%d+):([1235]):(%d+):(%d+):([%d%.,;%-]*)$")
    if not revision or #revision > 15 or #index > 2 or #total > 2 or #part > CHUNK then return end
    revision, index, total = tonumber(revision), tonumber(index), tonumber(total)
    local report = mode == "5"
    local slot = report and "pendingReport" or "pending"
    if report and (not current or not live(p, GetTime()) or total > math.ceil(MAX_MATCHES * 9 / CHUNK)) then return end
    if index < 1 or index > total or total > MAX_PARTS
        or revision <= (p[report and "reportRevision" or "revision"] or 0) then return end
    if index < total and #part ~= CHUNK then return end
    local pending = p[slot]
    if pending and revision < pending.revision then return end
    if mode == "3" and (p.status ~= "live" or revision ~= p.revision + 1) then
        invalidate(p)
        return
    end
    if not pending or revision > pending.revision then
        pending = { revision = revision, mode = mode, total = total, parts = {}, count = 0, time = GetTime() }
        p[slot] = pending
    end
    if mode ~= pending.mode or total ~= pending.total or pending.parts[index] then return end
    received = received + 1
    pending.parts[index] = part
    pending.count = pending.count + 1
    if pending.count ~= total then return end
    p[slot] = nil
    local data = table.concat(pending.parts)
    if report then return receiveReport(p, revision, data) end
    local quests = decode(data)
    if not quests then return end
    if mode == "3" then
        local count = 0
        for id, quest in pairs(p.quests) do quests[id] = quests[id] or quest end
        for _ in pairs(quests) do count = count + 1 end
        if count > MAX_QUESTS then return end
    else
        p.complete = mode == "1"
    end
    for id in pairs(quests) do
        if p.turnedIn then p.turnedIn[id] = nil end
        if not p.quests or not p.quests[id] then reports.refresh = 0 end
    end
    reports.dirty = true
    p.quests, p.status, p.time, p.revision = quests, "live", GetTime(), revision
    ns:PeerChanged(p.key)
end

local function prepare(now)
    local snapshot = now >= refreshAt or (full and now >= nextFull)
        or not previous or current.complete ~= previous.complete
    if not snapshot and current == previous then return end
    if not snapshot then
        for id in pairs(previous.records) do
            if not current.records[id] then snapshot = true break end
        end
    end
    local records = {}
    for id, record in pairs(current.records) do
        if snapshot or previous.records[id] ~= record then records[#records + 1] = record end
    end
    if not snapshot and #records == 0 then previous = current return end
    local data = table.concat(records, ";")
    serial = serial + 1
    batch = {
        source = current, data = data, index = 1, total = math.max(1, math.ceil(#data / CHUNK)),
        header = "1:" .. serial .. ":" .. (snapshot and (current.complete and 1 or 2) or 3) .. ":",
    }
    if snapshot then
        full, nextFull, refreshAt = false, now + 8, now + REFRESH
        if pin and not pin.peer then pin.dirty = true end
    end
end

-- Test active quests first, then a known destination while the other
-- player still holds a prerequisite. Never enumerate a completed log.
local function prepareReport(now, sharing)
    if not previous or now < reports.nextCheck then return end
    if not reports.dirty and now < reports.refresh and now > (reports.retryUntil or -1) then return end
    local matches, seen = {}, {}
    if sharing then
        local function check(id)
            if not current.records[id] and not seen[id] and #matches < MAX_MATCHES then
                seen[id] = true
                if ns.Adapter:TurnedIn(id) then matches[#matches + 1] = id end
            end
        end
        local recipients = {}
        for _, p in pairs(peers) do
            if live(p, now) and currentMember(p) then
                for id in pairs(p.quests) do check(id) end
                recipients[#recipients + 1] = p
            end
        end
        if ns.PartyChains then
            for _, p in ipairs(recipients) do ns.PartyChains:ReportGoals(p, check) end
        end
    end
    table.sort(matches)
    local data = table.concat(matches, ",")
    reports.dirty, reports.nextCheck = false, now + 2
    local repeatDue = now >= reports.refresh
    if repeatDue then reports.refresh = now + REFRESH end
    if data == reports.last and (data == "" or not repeatDue) then return end
    turnSerial = turnSerial + 1
    batch = {report = true, data = data, index = 1, total = math.max(1, math.ceil(#data / CHUNK)),
        header = "1:" .. turnSerial .. ":5:"}
end

local function send(message)
    tickSends = (tickSends or 0) + 1
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, Sync.prefix, message, channel)
    if ok and (result == nil or result == true or result == 0) then
        sent = sent + 1
        return true
    end
    failures, lastFailure = failures + 1, "API error"
    if ok and type(result) == "number" then
        lastFailure = "code " .. result
        for name, code in pairs(Enum and Enum.SendAddonMessageResult or {}) do
            if code == result and type(name) == "string" then lastFailure = name break end
        end
    end
    return false
end

local function sendPin(now)
    if not pin or pin.peer or not pin.dirty or pin.retired or now < nextPin or tickSends >= 2
        or not previous or not pinEnabled() or (pin.id ~= 0 and not held(pin.id)) then return end
    if send("1:6:" .. pin.revision .. ":" .. pin.id) then
        pin.dirty, nextPin = nil, now + 1
    else
        nextPin = now + 5
    end
end

function Sync:Announce(data, now)
    if channel ~= "PARTY" or partyChannel() ~= channel or now < nextPlan or now < retryAt
        or (tickSends or 0) >= 2 then return false end
    planSerial, nextPlan = planSerial + 1, now + 1
    return send("1!" .. planSerial .. ":" .. data)
end

function Sync:Ask(id)
    if not channel or channel ~= partyChannel() then return false, "Party sync is inactive." end
    if (issecretvalue and issecretvalue(id)) or not integer(id, 99999999) or id == 0 then
        return false, "Invalid quest ID."
    end
    if current and current.records[id] then return false, "You already have this quest." end
    if ns.Adapter and ns.Adapter.TurnedIn and ns.Adapter:TurnedIn(id) then
        return false, "You've already turned in this quest."
    end
    if not current or not current.complete or not previous or not previous.complete or previous.records[id] then
        return false, "Wait for your full quest log to sync before asking."
    end
    local now = GetTime()
    if now < nextAsk then
        return false, "Wait " .. math.ceil(nextAsk - now) .. "s before asking again."
    end
    for _, p in pairs(peers) do
        if live(p, now) and p.quests[id] and currentMember(p) then
            nextAsk = now + ASK_INTERVAL
            if send("1:4:" .. id) then return true, "Asked the party to share this quest." end
            return false, "The game could not send your request."
        end
    end
    return false, "No synced party member has this quest."
end

-- The host calls this every half second. Bound throughput even when several
-- players request refreshes or the local quest log is changing rapidly.
function Sync:Tick()
    tickSends = 0
    if not channel or channel ~= partyChannel() then return end
    local now = GetTime()
    if pin and pin.peer and not pin.retired and not pin.expired and now - pin.seen > STALE then
        pin.expired = true
        ns:RequestRefresh()
    end
    for _, p in pairs(peers) do
        if p.pendingReport and now - p.pendingReport.time > 30 then p.pendingReport = nil end
        if p.turnedIn and now - p.reportTime > STALE then
            p.turnedIn = nil
            ns:PeerChanged(p.key)
        end
        if (p.pending and now - p.pending.time > 30) or (p.status == "live" and now - p.time > STALE) then
            invalidate(p)
        end
        if p.quests and now - p.time > EXPIRE then
            p.quests = nil
            ns:PeerChanged(p.key)
        end
    end
    if now < retryAt then return end
    if resync and now >= nextResync then
        resync, nextResync = false, now + 8
        if not send("1?") then resync, retryAt = true, now + 5 end
        return
    end
    local sharing = ns.settings and ns.settings.shareTurnIns == true
    if reports.sharing ~= sharing then
        if batch and batch.report then batch = nil end
        reports.sharing, reports.dirty, reports.nextCheck = sharing, true, 0
    end
    if not batch and current then prepare(now) end
    if not batch and current then prepareReport(now, sharing) end
    if not batch then return sendPin(now) end
    for slot = 1, 2 do
        local i = batch.index
        local part = batch.data:sub((i - 1) * CHUNK + 1, i * CHUNK)
        if not send(batch.header .. i .. ":" .. batch.total .. ":" .. part) then
            -- Never send a delta based on a partially delivered revision.
            reports.dirty, reports.refresh = true, 0
            previous, batch, retryAt = nil, nil, now + 5
            return
        end
        if i == batch.total then
            if batch.report then
                reports.last, reports.refresh = batch.data, now + REFRESH
                batch = nil
                return
            end
            previous, batch = batch.source, nil
            -- When possible deliver the turn-in with the removal so the
            -- tracker handles both in its single coalesced refresh.
            if slot == 1 and previous == current and reports.retryUntil and now <= reports.retryUntil then
                prepareReport(now, sharing)
            end
            if not batch then return sendPin(now) end
        else
            batch.index = i + 1
        end
    end
end
