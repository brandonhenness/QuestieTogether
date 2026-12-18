local _, ns = ...
local Sharing = {}
ns.Sharing = Sharing

-- The native share action offers the selected quest to the whole party. There
-- is no per-recipient push, and a successful call does not mean acceptance.
local MAX_QUEUE, MAX_AGE, OFFER_TIMEOUT = 5, 60, 15
local queue, pending, cooldown, incoming = {}, nil, {}, {}
local nextPush, openOffer = 0, nil
local loading, declined = {}, {}

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and readable(value) then return value end
end

local function validID(id)
    return readable(id) and type(id) == "number" and id > 0 and id < 2147483648 and id % 1 == 0
end

local function partyActive()
    return ns.active and not ns.preview and #ns.members >= 2 and #ns.members <= 5
        and IsInGroup and IsInGroup() and IsInRaid and not IsInRaid()
        and GetNumGroupMembers and GetNumGroupMembers() == #ns.members
        and not (UnitInBattleground and UnitInBattleground("player"))
end

local function inCombat()
    return not InCombatLockdown or InCombatLockdown()
end

local function overrideHeld()
    local auto = ns:Module("AutoQuesting")
    return (IsShiftKeyDown and IsShiftKeyDown()) or (auto and read(auto.IsModifierHeld))
end

function Sharing:QuestieAccepts()
    local profile = Questie and Questie.db and Questie.db.profile
    return profile and profile.autoAccept and profile.autoAccept.enabled
end

-- Both automation switches leave risky or unclassified quests to the player.
local function ordinaryQuest(id)
    local db, auto = ns:Module("QuestieDB"), ns:Module("AutoQuesting")
    local excluded = auto and auto.private and auto.private.disallowedQuests
    if excluded and excluded.accept and excluded.accept[id] then return false end
    if HaveQuestData and read(HaveQuestData, id) ~= true then
        if not loading[id] then
            loading[id] = GetTime() + 4
            read(C_QuestLog and C_QuestLog.RequestLoadQuestByID, id)
        end
        return false
    end
    loading[id] = nil
    if not (db and db.GetQuestTagInfo and db.questTagIds and read(db.QueryQuestSingle, id, "name")
        and C_QuestLog and read(C_QuestLog.IsRepeatableQuest, id) == false) then
        return false
    end
    if read(db.IsRepeatable, id) or read(db.IsDailyQuest, id) or read(db.IsWeeklyQuest, id)
        or read(db.IsMonthlyQuest, id) then return false end
    -- Untagged quests normally return nil. Distinguish that from an API error.
    local ok, tag = pcall(db.GetQuestTagInfo, id)
    return ok and readable(tag) and tag ~= db.questTagIds.ESCORT and tag ~= db.questTagIds.PVP
end

local function samePlayer(member, guid)
    if not member.online or not member.unit then return false end
    local current = read(UnitGUID, member.unit)
    return type(current) == "string" and current ~= "" and readable(member.guid) and current == member.guid
        and (not guid or guid == current)
end

local function fromParty(guid)
    for i = 2, #ns.members do
        if samePlayer(ns.members[i], guid) then return true end
    end
    return false
end

local function onQuest(member, id)
    if read(C_QuestLog and C_QuestLog.IsUnitOnQuest, member.unit, id) then return true end
    return (member.status == "live" or member.status == "questie") and member.quests and member.quests[id]
end

local function needsOffer(id)
    local missing = false
    for i = 2, #ns.members do
        local member = ns.members[i]
        if member.online then
            if not samePlayer(member) then return nil end
            if not onQuest(member, id) and not (member.status == "live" and member.turnedIn and member.turnedIn[id]) then
                missing = true
            end
        end
    end
    return missing
end

local function checkShare(id)
    local log = C_QuestLog
    if not (log and log.IsOnQuest and log.IsPushableQuest and log.SetSelectedQuest
        and log.GetSelectedQuest and QuestLogPushQuest) then
        return "Quest sharing is unavailable on this client."
    end
    if not read(log.IsOnQuest, id) then return "That quest is not in your log." end
    if not read(log.IsPushableQuest, id) then return "This quest cannot be shared." end
    local needed = needsOffer(id)
    if needed == nil then return "Can't verify the party roster yet." end
    if not needed then return "No online party member needs this quest." end
end

local function selectAndPush(id)
    C_QuestLog.SetSelectedQuest(id)
    local selected = C_QuestLog.GetSelectedQuest()
    if not readable(selected) or selected ~= id then return false end
    QuestLogPushQuest()
    return true
end

local function offer(id, now, recipients)
    local reason = checkShare(id)
    if reason then return false, reason end
    local previous = read(C_QuestLog.GetSelectedQuest)
    if type(previous) ~= "number" then
        return false, "Can't read the quest log selection."
    end
    -- Always restore the original selection, even if a client restriction
    -- blocks sharing or another addon intercepts the call.
    local ok, pushed = pcall(selectAndPush, id)
    pcall(C_QuestLog.SetSelectedQuest, previous)
    if not ok or not pushed then return false, "Could not share this quest. Try the quest log." end
    cooldown[id] = now + 60
    nextPush = now + (recipients and 4 or 2)
    ns.Exchange:Skip(id)
    pending = { id = id, expires = now + OFFER_TIMEOUT, recipients = recipients }
    return true, "Quest offered to your party."
end

local function queued(id, now)
    if (cooldown[id] or 0) > now then return true end
    for _, item in ipairs(queue) do
        if item.id == id then return true end
    end
    return false
end

local function enqueue(id, now)
    if queued(id, now) then return false, "Already queued or offered recently." end
    if #queue >= MAX_QUEUE then return false, "The share queue is full." end
    if not pending and #queue == 0 and now >= nextPush then return offer(id, now) end
    local reason = checkShare(id)
    if reason then return false, reason end
    queue[#queue + 1] = { id = id, after = now + 1.5, expires = now + MAX_AGE }
    return true, "Quest queued for sharing."
end

function Sharing:Share(id)
    if not partyActive() then return false, "Join a party to share quests." end
    if not validID(id) then return false, "Choose a valid quest." end
    if inCombat() then return false, "Wait until combat ends to share a quest." end
    return enqueue(id, GetTime())
end

function Sharing:Stop()
    local count = #queue
    queue = {}
    ns.Exchange:Stop()
    return count
end

function Sharing:Reset()
    queue = {}
    ns.Exchange:Reset()
    pending, nextPush, openOffer = nil, 0, nil
    cooldown, incoming, loading = {}, {}, {}
end

local function expire(cache, now)
    for id, untilTime in pairs(cache) do
        if now >= untilTime then cache[id] = nil end
    end
end

function Sharing:Declined(id)
    return declined[id] and declined[id] > GetTime()
end

function Sharing:CanReceive(id)
    return ordinaryQuest(id) and ns.Eligibility:CanReceive(id)
end

function Sharing:Loading(id)
    return loading[id] and GetTime() < loading[id]
end

function Sharing:CanPropose(id)
    return validID(id) and not incoming[id] and not cooldown[id]
        and ordinaryQuest(id) and not checkShare(id)
end

local function verifiedRoster()
    for _, member in ipairs(ns.members) do
        if not samePlayer(member) or member.status ~= "live" or not member.complete or not member.quests then
            return false
        end
    end
    return true
end

function Sharing:OfferAutomatic(id, now, recipients)
    local row = ns.byID[id]
    if not ns.settings.autoShare or not partyActive() or inCombat() or overrideHeld() or not verifiedRoster()
        or not row or not row.mine or not row.localQuest or not self:CanPropose(id) then
        return false, "Automatic offer cancelled."
    end
    return offer(id, now, recipients)
end

local function dialog(frame)
    return frame and read(frame.IsShown, frame)
end

local function delivered(now)
    if not pending.recipients then return needsOffer(pending.id) == false end
    if not verifiedRoster() then return false end
    for i = 2, #ns.members do
        local m = ns.members[i]
        if pending.recipients[m.guid] and not onQuest(m, pending.id) then return false end
    end
    ns.Exchange:Delivered(pending.id, now)
    return true
end

function Sharing:Tick()
    if not partyActive() then self:Reset() return end
    local now = GetTime()
    expire(cooldown, now)
    expire(incoming, now)
    expire(declined, now)
    local automatic = ns.settings.autoShare or ns.settings.autoAccept
    if not automatic and not pending and #queue == 0 then return ns.Exchange:Tick(now) end
    for i = #queue, 1, -1 do
        if now >= queue[i].expires then
            table.remove(queue, i)
            ns:Print("Queued share expired. Share again from the quest log.")
        end
    end
    -- Manual requests take priority. Never stack automatic offers over a
    -- pending push, a quest interaction, or another player's open dialog.
    if pending and (now >= pending.expires or delivered(now)) then pending = nil end
    local busy = inCombat() or now < nextPush or pending or openOffer or dialog(QuestFrame) or dialog(GossipFrame)
    local item = queue[1]
    if item and not busy and now >= item.after then
        table.remove(queue, 1)
        local ok, message = offer(item.id, now)
        if not ok then ns:Print(message) end
    end
    ns.Exchange:Tick(now, busy or item or (automatic and (overrideHeld() or not verifiedRoster())))
end

-- Only a live Blizzard quest dialog can authorize an acceptance. Questie
-- owns this interaction if its own automation is enabled or cannot be read.
local function detail(itemID, now)
    local id, source = read(GetQuestID), read(UnitGUID, "questnpc")
    if not validID(id) then return end
    if type(source) == "string" and not source:match("^Player%-") then return end
    openOffer = id
    incoming[id] = now + 120
    if type(source) ~= "string" then
        return
    end
    local skipped = Sharing:Declined(id)
    -- A manual decline or Shift override must survive roster churn and
    -- ordinary zone transitions, even after the sender's offer times out.
    declined[id] = now + 600
    local row = ns.byID[id]
    if not ns.settings.autoAccept or skipped or inCombat() or overrideHeld()
        or Sharing:QuestieAccepts() ~= false or not readable(itemID) or (itemID and itemID ~= 0)
        or not AcceptQuest or not fromParty(source) or not verifiedRoster()
        or not row or not row.localQuest or row.mine or row.turnedIn
        or not ns.Exchange:Expected(id, source, now) or not Sharing:CanReceive(id) then return end
    if QuestFlagsPVP then
        local ok, pvp = pcall(QuestFlagsPVP)
        if not ok or not readable(pvp) or pvp then return end
    end

    if read(GetQuestID) ~= id or read(UnitGUID, "questnpc") ~= source then return end
    pcall(AcceptQuest)
end

function Sharing:Event(event, first, second)
    if not partyActive() then return end
    local now = GetTime()
    if event == "QUEST_DETAIL" and (ns.settings.autoAccept or ns.settings.autoShare) then
        detail(first, now)
    elseif event == "QUEST_FINISHED" and openOffer then
        -- The acceptance event can arrive after a long-open dialog closes.
        incoming[openOffer], openOffer = now + 60, nil
    elseif event == "QUEST_ACCEPTED" and readable(second) then
        local id = second or first -- Forever supplies only the quest ID.
        if validID(id) and (id == openOffer or incoming[id] or (ns.settings.autoShare and overrideHeld())) then
            ns.Exchange:Skip(id)
        end
    elseif event == "QUEST_REMOVED" and validID(first) then
        declined[first] = now + 600
        ns.Exchange:Skip(first)
        for i = #queue, 1, -1 do
            if queue[i].id == first then table.remove(queue, i) end
        end
    end
    -- Leave escort QUEST_ACCEPT_CONFIRM to the game and Questie.
end
