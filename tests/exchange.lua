-- Several independent clients, the actual Sync transport, and a delayed
-- native dialog. No sharing action or quest-log changes on message receipt.
local now, clients, packets, pushes, instance, pending, drop, errors
local function make(index)
    local ns = {i = index, guid = "Player-1-" .. index, key = "Name" .. index .. "-Realm",
        active = true, settings = {autoShare = true, autoAccept = true, localPartyQuests = true},
        owned = {}, blocked = {}, done = {}, missing = {}, unshareable = {}, zone = 130,
        selected = 600 + index, accepts = 0, loads = 0, details = 0}
    local units = {}
    local env = setmetatable({
        LE_PARTY_CATEGORY_INSTANCE = 2,
        IsInGroup = function(category) return not category or instance end,
        IsInRaid = function() return false end,
        GetNumGroupMembers = function() return #clients end,
        UnitLevel = function() return ns.level or 40 end,
        UnitGUID = function(unit)
            if unit == "questnpc" then return ns.source end
            return units[unit]
        end,
        InCombatLockdown = function() return ns.combat == true end,
        IsShiftKeyDown = function() return ns.shift end,
        HaveQuestData = function(id) return not ns.missing[id] end,
        GetTime = function() return now end,
        GetServerTime = function() return 1797200000 + math.floor(now) end,
        GetQuestID = function() return ns.id end,
        Questie = {db = {profile = {autoAccept = {enabled = false}}}},
        C_QuestLog = {
            IsOnQuest = function(id) return ns.owned[id] ~= nil end,
            IsQuestFlaggedCompleted = function(id) return ns.done[id] == true end,
            IsRepeatableQuest = function() return false end,
            IsPushableQuest = function(id) return not ns.unshareable[id] end,
            GetNumQuestLogEntries = function() return 0, ns.full and 40 or 3 end,
            GetMaxNumQuestsCanAccept = function() return 40 end,
            GetSelectedQuest = function() return ns.selected end,
            SetSelectedQuest = function(id) ns.selected = id end,
            RequestLoadQuestByID = function(id) ns.loads = ns.loads + 1 end,
        },
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return 0 end,
            SendAddonMessage = function(prefix, data, channel)
                packets[#packets + 1] = {sender = ns, prefix = prefix, data = data, channel = channel}
                ns.count = ns.count + 1
                return 0
            end,
        },
        QuestLogPushQuest = function()
            if pending then errors = errors + 1 end
            pending = {sender = ns, id = ns.selected, time = now}
            pushes[#pushes + 1] = pending
        end,
        AcceptQuest = function()
            ns.accepts = ns.accepts + 1
            ns:add(ns.id)
            ns.Sharing:Event("QUEST_FINISHED")
            ns.Sharing:Event("QUEST_ACCEPTED", ns.id)
        end,
    }, {__index = _G})
    local modules = {
        ZoneDB = {},
        QuestiePlayer = {GetCurrentZoneId = function() return ns.zone end},
        QuestieDB = {
            questTagIds = {ESCORT = 84, PVP = 41},
            QueryQuestSingle = function(id, field)
                if field == "name" then return "Quest " .. id end
                if field == "requiredLevel" then return id == 1234 and 22 or 10 end
                if field == "zoneOrSort" then return id == 900 and 17 or 130 end
            end,
            GetQuestTagInfo = function() end,
            IsDoable = function(id) return not ns.blocked[id] end,
        },
    }
    env.QuestieLoader = {_modules = modules}
    for _, mod in ipairs({"QuestieAdapter", "Eligibility", "Sync", "Exchange", "Sharing", "PartyLocation", "Goals"}) do
        setfenv(assert(loadfile(mod .. ".lua")), env)("QuestieTogether", ns)
    end
    function ns:Print(text) error(text) end
    function ns:PeerChanged() self.dirty = true end
    function ns:add(id)
        self.owned[id] = {title = "Quest " .. id, objectives = {}}
        self.Sync:Publish(self.owned, true)
        self.dirty = true
    end
    function ns:roster()
        self.Sharing:Reset()
        self.members = {}
        local function insert(c, unit)
            units[unit] = c.guid
            table.insert(self.members, {online = true, name = c.key, key = c.key, guid = c.guid, unit = unit})
        end
        insert(self, "player")
        for _, other in ipairs(clients) do
            if other ~= self then insert(other, "party" .. #self.members) end
        end
        self.Sync:SetRoster(self.members)
        self.Sync:Publish(self.owned, true)
        self.dirty = true
    end
    function ns:refresh()
        self.dirty = false
        local me = self.members[1]
        me.quests, me.status, me.complete = self.owned, "live", true
        for i = 2, #self.members do
            local m = self.members[i]
            m.quests, m.status, m.complete, m.turnedIn = self.Sync:Get(m.key)
        end
        self.rows, self.byID = self.Goals.Build(self.members, self.Adapter, "catchup")
        self.PartyLocation:Apply(self.rows)
    end
    ns.Sync:Start()
    return ns
end

local function start(n, matchmade)
    now, packets, pushes, clients, instance, pending, drop, errors = 0, {}, {}, {}, matchmade, nil, nil, 0
    for i = 1, n do clients[i] = make(i) end
    for _, ns in ipairs(clients) do ns:roster() end
    return unpack(clients)
end

local function run(seconds)
    for _ = 1, seconds * 2 do
        now = now + 0.5
        for _, msg in ipairs(packets) do
            assert(#msg.data <= 240 and not msg.data:find("Name"))
            for _, recipient in ipairs(clients) do
                if recipient ~= msg.sender and not (drop and drop(msg, recipient)) then
                    recipient.Sync:Receive(msg.prefix, msg.data, msg.channel, msg.sender.key)
                end
            end
        end
        packets = {}
        if pending then
            for _, recipient in ipairs(clients) do
                local id = pending.id
                if not recipient.owned[id] and not recipient.done[id] and not recipient.blocked[id] and not recipient.full then
                    recipient.source, recipient.id = pending.sender.guid, id
                    recipient.details = recipient.details + 1
                    recipient.Sharing:Event("QUEST_DETAIL")
                end
            end
            pending = nil
        end
        for _, ns in ipairs(clients) do
            ns.count = 0
            ns.Sync:Tick()
            if ns.dirty then ns:refresh() end
            ns.Sharing:Tick()
            assert(ns.count <= 2 and ns.selected == 600 + ns.i)
        end
        assert(errors == 0, "simultaneous pushes")
    end
end

-- Start with pre-existing quests. The sender can opt out of receiving
-- automatically and the recipient can opt out of sending independently.
local a, b = start(2)
a.settings.autoAccept, b.settings.autoShare = false, false
a:add(442)
a:add(450)
a:add(900)
a.settings.localPartyQuests, b.settings.localPartyQuests = false, false
run(3)
assert(#pushes == 0)
run(22)
assert(#pushes == 2 and pushes[1].id == 442 and pushes[2].id == 450)
assert(pushes[2].time - pushes[1].time >= 4 and b.accepts == 2 and not b.owned[900])
a.zone, b.zone, a.dirty, b.dirty = 17, 17, true, true
run(12)
assert(b.owned[900] and #pushes == 3)
-- A new member needs the same quests. Old holders elect just one sender.
local c = make(3)
clients[3] = c
c.zone = 17
for _, ns in ipairs(clients) do ns:roster() end
run(15)
assert(c.owned[900] and #pushes == 4)

-- One party-wide offer, 2 holders, 2 eligible recipients, 1 past turn-in.
local d, e
a, b, c, d, e = start(5)
e.done[442] = true
a:add(442)
b:add(442)
run(20)
assert(#pushes == 1 and pushes[1].sender == a)
assert(c.accepts == 1 and d.accepts == 1 and e.details == 0)
assert(e.byID[442].turnedIn and e.byID[442].holders == 4)
-- Different newly acquired quests in both directions. No echo.
a:add(460)
c:add(459)
a.Sharing:Event("QUEST_ACCEPTED", 460)
c.Sharing:Event("QUEST_ACCEPTED", 1, 459)
run(45)
assert(#pushes == 3 and pushes[2].id == 459 and pushes[3].id == 460)
for _, client in ipairs(clients) do assert(client.owned[459] and client.owned[460]) end

-- Decline while reviewing manually. A new offer must wait for the open
-- dialog even after the sender times out. Abandoning also blocks re-offers.
a, b = start(2)
b.settings.autoAccept = false
a:add(50)
a:add(51)
run(35)
assert(#pushes == 1 and b.details == 1 and b.accepts == 0)
b.Sharing:Event("QUEST_FINISHED")
b.settings.autoAccept = true
run(20)
assert(#pushes == 2 and b.accepts == 1 and b.owned[51])
b.owned[51] = nil
b.Sharing:Event("QUEST_REMOVED", 51)
for _, ns in ipairs(clients) do ns:roster() end
run(90)
assert(#pushes == 2)

-- One eligible recipient now, one after they free a log slot. The first
-- player should never receive a duplicate dialog.
a, b, c = start(3)
c.full = true
a:add(11)
run(15)
assert(#pushes == 1 and b.accepts == 1 and c.accepts == 0)
c.full = false
run(65)
assert(#pushes == 2 and c.accepts == 1 and b.details == 1)

-- The mixed, opted-out, partial, expired and matchmade cases all fail closed.
for _, mode in ipairs({"old", "no", "partial", "lost", "instance", "combat", "full", "remote", "questie"}) do
    a, b, c = start(3, mode == "instance")
    a:add(7)
    if mode == "old" then drop = function(p) return p.sender == c and p.data:sub(1, 2) == "1!" end
    elseif mode == "no" then c.settings.autoShare, c.settings.autoAccept = false, false
    elseif mode == "partial" then c.Sync:Publish({}, false)
    elseif mode == "lost" then
        run(2)
        drop = function(p) return p.sender == c end
    elseif mode == "combat" then c.combat = true
    elseif mode == "full" then b.full, c.full = true, true
    elseif mode == "remote" then c.zone = 17
    elseif mode == "questie" then drop = function(p) return p.sender == c end end
    run(20)
    assert(#pushes == 0, mode)
end

-- Disabling both switches while voting withdraws consent. Stale packets,
-- mismatched senders, wrong channels and invalid proposals cannot opt in.
a, b = start(2)
a:add(13)
run(3)
b.settings.autoAccept, b.settings.autoShare = false, false
run(3)
for _, sample in ipairs({"1!1:1:0:13:1:1:0", "1!1897200000000:1:0:13:1:1:0:0",
    "1!1897200000000:1:0:123456789:1:1:0", "1!1897200000000:1:0:13:9:1:0"}) do
    a.Sync:Receive("QTogether1", sample, "PARTY", b.key)
end
local forged = "1!1897200000000:1:0:13:1:1:0"
a.Sync:Receive("QTogether1", forged, "PARTY", "Other-Realm")
a.Sync:Receive("QTogether1", forged, "WHISPER", b.key)
run(10)
assert(#pushes == 0)
b.settings.autoAccept = true
run(16)
assert(#pushes == 1 and b.accepts == 1)

-- Don't offer simultaneously obtained, unshareable, already completed,
-- Shift-skipped or blocked quests. A brief data load must not cost 45s.
a, b = start(2)
a:add(1)
b:add(1)
a:add(2)
a.unshareable[2] = true
a:add(3)
b.done[3] = true
a:add(4)
a.shift = true
a.Sharing:Event("QUEST_ACCEPTED", 4)
a.shift = false
a:add(5)
b.blocked[5] = true
a:add(6)
b.missing[6] = true
for _ = 1, 20 do run(0.5) if b.loads == 1 then break end end
assert(b.loads == 1)
b.missing[6] = nil
run(9)
assert(#pushes == 1 and b.owned[6])
b.blocked[5] = false
run(55)
assert(#pushes == 2 and b.owned[5])

-- An eligible higher ID from a different sender must get a turn even
-- when earlier candidates take longer than the retry interval to check.
a, b, c = start(3)
for id = 10, 42 do
    a:add(id)
    b.blocked[id], c.blocked[id] = true, true
end
b:add(442)
run(130)
assert(#pushes == 1 and a.owned[442] and c.owned[442])

-- A quest is offered on a later eligibility check once the other
-- character reaches the pickup minimum, without a roster or zone change.
a, b = start(2)
a.level, b.level = 24, 20
a:add(1234)
run(25)
assert(#pushes == 0 and b.accepts == 0)
b.level = 22
run(50)
assert(#pushes == 1 and b.accepts == 1 and b.owned[1234])
print("Whole-party consent, local sharing, eligibility, pacing and real-dialog checks passed")
