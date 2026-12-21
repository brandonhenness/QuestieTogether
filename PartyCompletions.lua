local _, ns = ...
local PartyCompletions = {}
ns.PartyCompletions = PartyCompletions

-- Independent of the toast queue and Questie's own completion trigger.
-- Slot zero means the quest is ready. Keep at most one pending line per quest.
local previous, pending, seen, claims, recent, own = {}, {}, {}, {}, {}, {}
local nextChat = 0
local SETTLE, PERSONAL_WAIT, EXPIRE = 1, 2, 7

local function enabled()
    local s = ns.settings
    return s and s.enabled and (s.partycomplete or s.partyready)
end

local function blocked(personalLine)
    if not ns.settings or not ns.settings.enabled or not (enabled() or personalLine and ns.settings.personalannounce) then
        return "Off."
    end
    if not ns.ready then return "Waiting for Questie." end
    if not ns.active or ns.preview or not IsInGroup() or IsInRaid() or IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        or (UnitInBattleground and UnitInBattleground("player")) then return "Waiting for a regular party." end
    if not personalLine and not ns.transport then return "Party sync unavailable." end
    if C_ChatInfo.InChatMessagingLockdown() then return "Chat restricted." end
    local size = #ns.members
    if size < 2 or size > 5 or GetNumGroupMembers() ~= size then return "Waiting for the party roster." end
    local guids = {}
    for _, m in ipairs(ns.members) do
        local guid = UnitGUID(m.unit)
        if (issecretvalue and issecretvalue(guid)) or type(guid) ~= "string" or guid ~= m.guid
            or guids[guid] or not m.online or not UnitIsConnected(m.unit) then
            return "Waiting for all party members to be connected."
        end
        guids[guid] = true
    end
end

function PartyCompletions:Reset()
    previous, pending, seen, claims, recent, own = {}, {}, {}, {}, {}, {}
    self.lastError = nil
end

function PartyCompletions:Status()
    local ok, reason = pcall(blocked)
    if not ok then reason = "Party chat unavailable." end
    return "Party objectives " .. (ns.settings.partycomplete and "on" or "off") ..
        " · Ready to turn in " .. (ns.settings.partyready and "on" or "off") .. " · " ..
        (reason or self.lastError or (next(pending) and "Checking a completion." or "Waiting for party progress."))
end

-- Let a matching shared completion or readiness claim replace this line.
-- A fallback can only replay the original Questie callback if its own
-- outgoing setting is still on. Personal notices need no QT peers.
function PartyCompletions:QueuePersonal(id, index, need, label, fallback)
    if blocked(true) or index < 1 or index > 32 or id <= 0 or need <= 0 then return end
    if fallback then
        if not enabled() or not ns.transport or not previous[id] then return end
    elseif not ns.settings.personalannounce or label == "" or label:find("[|%c]") then return end
    local time = GetTime()
    local key = id .. ":" .. index
    if not own[key] then
        ns:RequestRefresh(true)
        own[key] = {id = id, slot = index, need = need, label = label, fallback = fallback,
            due = time + PERSONAL_WAIT, expires = time + EXPIRE}
    end
    return true
end

-- Joining, losing a report, switching sources or turning in a quest must
-- never count as the final credit. Everyone must be accounted for.
local function comparable(old, row)
    if not old or not row or old.partial or row.partial or #row.players ~= #ns.members
        or #old.players ~= #row.players or old.holders ~= row.holders then return false end
    for i, p in ipairs(row.players) do
        local a = old.players[i]
        if a.key ~= p.key or p.key ~= ns.members[i].key or a.source ~= p.source
            or a.turnedIn ~= p.turnedIn or not (p.turnedIn or (p.verified and a.quest and p.quest)) then
            return false
        end
    end
    return true
end

local function personal(row, index)
    local me = row.players[1]
    if me.turnedIn or me.quest.ready then return true end
    local obj = row.objectives[index]
    local value = obj and obj.values[me.key]
    return value and value.done
end

local function finished(row)
    if not row.objectives[1] then return false end
    for _, obj in ipairs(row.objectives) do
        if not obj.complete or obj.incomplete then return false end
    end
    return true
end

local function completed(old, row, now)
    local id = row.id
    -- A local kill can precede the matching party update by a sync tick.
    -- Count it as a simultaneous finish rather than a teammate catching up.
    local candidate, caughtUp, mine = nil, false, recent[id] or {}
    for i, obj in ipairs(row.objectives) do
        local before = old.objectives[i]
        if before and not before.incomplete and not obj.incomplete and before.kind == obj.kind
            and before.need == obj.need and #old.objectives == #row.objectives then
            if not personal(old, i) and personal(row, i) then
                mine[i] = now + PERSONAL_WAIT
            end
            if ns.settings.partycomplete and not before.complete and obj.complete then
                candidate = i
                caughtUp = personal(old, i) and (not mine[i] or now >= mine[i])
            end
        end
    end
    if next(mine) then recent[id] = mine end
    if ns.settings.partyready and row.ready and not old.ready then return 0 end
    return candidate, caughtUp
end

local function valid(event, row)
    if not comparable(event.row, row) then return false end
    if event.slot == 0 then return row.ready end
    local obj, before = row.objectives[event.slot], event.row.objectives[event.slot]
    return obj and obj.complete and not obj.incomplete and obj.kind == before.kind and obj.need == before.need
end

local function compare(current)
    if blocked() then previous, pending = {}, {} return end
    local now = GetTime()
    for id in pairs(previous) do
        if not current[id] then pending[id], seen[id], claims[id], recent[id] = nil, nil, nil, nil end
    end
    for id, row in pairs(current) do
        local old, event = previous[id], pending[id]
        if event and not valid(event, row) then pending[id], event = nil, nil end
        if comparable(old, row) then
            local slot, caughtUp = completed(old, row, now)
            if slot and not (seen[id] and (seen[id][0] or seen[id][slot])) then
                -- A readiness flag can follow the last counter. Upgrade
                -- the queued objective instead of sending both messages.
                if event and (slot == 0 or finished(row)) then
                    event.slot, event.caughtUp = slot, caughtUp
                    if event.claim ~= 0 then event.claim, event.claimed = 0, nil end
                elseif not event then
                    pending[id] = {row = row, slot = slot, caughtUp = caughtUp,
                        claim = finished(row) and 0 or slot, expires = now + EXPIRE}
                end
            end
        end
    end
    previous = current
end

function PartyCompletions:Compare(current)
    if not enabled() then return end
    if not pcall(compare, current) then
        self:Reset()
        self.lastError = "Could not confirm party progress."
    end
end

-- A claim received before our own means somebody is already handling it.
-- For simultaneous claims the lowest player GUID wins, regardless of slot
-- order. Claims can only silence messages, never generate or alter them.
function PartyCompletions:Claimed(guid, id, slot)
    if not (enabled() or ns.settings.personalannounce) or not ns.byID[id] then return false end
    local event = pending[id]
    if event and event.claim == slot and event.claimed and ns.members[1].guid < guid then return true end
    claims[id] = claims[id] or {}
    claims[id][slot] = GetTime() + EXPIRE
    return true
end

-- The last player may already have announced the *party's* full count
-- through Questie. Observe only public QT messages for a known quest.
-- Remember a brief veto, never the chat text or the sender's name.
function PartyCompletions:Observe(message, ...)
    if not (enabled() or ns.settings.personalannounce) then return end
    local guid = select(11, ...)
    if (issecretvalue and (issecretvalue(message) or issecretvalue(guid)))
        or type(message) ~= "string" or type(guid) ~= "string" then return end
    local body = ns.ChatLogo:Body(message)
    local have, need = message:match("%(Party (%d+)/(%d+) via Questie Together%)")
    if body then have, need = body:match(" · Party (%d+)/(%d+) for ") end
    local shared = body and (body:find("^Everyone ") or body:find("^Party caught up!") or body:find("^All remaining players "))
    if not shared and not (have and have == need and tonumber(need) > 0)
        and not message:find("^Questie Together: ") then return end
    local id = tonumber(message:match("|Hquest:(%d+):") or message:match("|Hquestie:(%d+):") or "")
    local row = ns.byID[id]
    if not row then return end
    for _, member in ipairs(ns.members) do
        if member.guid == guid then
            local covered = claims[id] or {}
            local untilTime = GetTime() + EXPIRE
            for i, obj in ipairs(row.objectives) do
                if #row.objectives == 1 or message:find(obj.label, 1, true) then
                    covered[i] = untilTime
                end
            end
            if #row.objectives == 1 or finished(row) or message:find(" ready to turn in ", 1, true) then
                covered[0] = untilTime
            end
            claims[id] = covered
            return
        end
    end
end

local function text(row, event)
    local slot = event.slot
    if slot == 0 then
        return ns.Announcements:Message(row.id, nil, nil, nil, row.hasTurnIns)
    end
    -- Only use a local objective label. The wire supplies numbers only.
    local me = row.players[1].quest
    local obj = me and me.objectives[slot]
    local label = obj and obj.label
    if not label or label:find("[|%c]") then label = "objective " .. slot end
    if obj and obj.need and obj.need > 1 then label = obj.need .. "/" .. obj.need .. " " .. label end
    local intro = event.caughtUp and "Party caught up! " or "Everyone finished "
    return ns.Announcements:Message(row.id, intro .. label)
end

local function sendLine(message, now)
    local send = C_ChatInfo.SendChatMessage or SendChatMessage
    nextChat = now + 2
    send(message, "PARTY")
    PartyCompletions.lastError = nil
end

local function check(id, event, now)
    local row = ns.byID[id]
    if now > event.expires or not valid(event, row) then pending[id] = nil return end
    local taken = claims[id] and math.max(claims[id][event.claim] or 0, claims[id][event.slot] or 0)
    if taken and now < taken then
        seen[id] = seen[id] or {}
        seen[id][event.claim], pending[id] = true, nil
        return
    end
    if now < nextChat or not ns.Sync:CompletionCurrent(now) then return end
    local message = text(row, event)
    if not message then
        pending[id] = nil
        PartyCompletions.lastError = "Quest link unavailable or message too long."
        return
    end
    if not event.claimed then
        if ns.Sync:ClaimCompletion(id, event.claim, now) then
            event.claimed = now
            -- Recheck the actual log and WoW's party tooltip before chat.
            ns:RequestRefresh(true)
        end
        return
    end
    if now < event.claimed + SETTLE then return end
    pending[id] = nil
    seen[id] = seen[id] or {}
    seen[id][event.claim] = true
    sendLine(message, now)
end

local function sharedTick(now)
    local id, event
    for key, candidate in pairs(pending) do
        if not event or candidate.expires < event.expires then id, event = key, candidate end
    end
    if id then check(id, event, now) end
end

local function personalTick(now)
    local first, key
    for k, event in pairs(own) do
        local id, slot = event.id, event.slot
        local veto, sent, group = claims[id], seen[id], pending[id]
        local covered = (sent and (sent[0] or sent[slot]))
            or (veto and now < math.max(veto[0] or 0, veto[slot] or 0))
        if now > event.expires or covered then
            own[k] = nil
            -- A winning shared message replaces only the public line.
            if covered and event.fallback then event.fallback(true) end
        elseif now >= event.due and not (group and (group.claim == 0 or group.slot == slot))
            and (not first or event.due < first.due) then
            first, key = event, k
        end
    end
    if not first or now < nextChat then return end
    own[key] = nil
    local me = ns.members[1]
    local quest = me.quests and me.quests[first.id]
    local obj = quest and quest.objectives[first.slot]
    -- A completed quest can stop listing objectives before the party
    -- tick. Only its explicit ready flag can stand in for that missing row.
    if not obj then
        if not quest or not quest.ready then return end
    elseif obj.retained or obj.need ~= first.need or obj.have ~= obj.need then return end
    if first.fallback then
        if enabled() then first.fallback() end
        return
    end
    if not ns.settings.personalannounce then return end
    local message = ns.Announcements:Message(first.id, first.label, first.slot, first.need)
    if message then sendLine(message, now)
    else PartyCompletions.lastError = "Quest link unavailable or message too long." end
end

local function tick(now)
    if blocked(true) then previous, pending, own = {}, {}, {} return end
    if next(pending) then
        if blocked() then previous, pending = {}, {} else sharedTick(now) end
    end
    if next(own) then personalTick(now) end
end

function PartyCompletions:Tick(now)
    if (next(pending) or next(own)) and not pcall(tick, now) then
        pending, own = {}, {}
        self.lastError = "Could not send a party completion."
    end
end
