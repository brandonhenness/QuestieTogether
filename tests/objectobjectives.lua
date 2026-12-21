local ns, db, quests, items = {active = true}, {}, {}, {}
local comms = {remoteQuestLogs = {}}
function comms:GetQuest(id, key) return self.remoteQuestLogs[id][key] end
QuestieLoader = {_modules = {
    QuestieDB = db, QuestieComms = comms,
    QuestieCompat = {IsQuestSequenced = function(id) return id == 4 end},
}}
Questie = {ICON_TYPE_LOOT = 2, ICON_TYPE_OBJECT = 4, ICON_TYPE_TALK = 5}
local secret = {}
function issecretvalue(value) return value == secret end
function db.GetQuest(id) return quests[id] end
function db:GetItem(id) return items[id] end
for _, file in ipairs({"QuestieAdapter", "Goals", "ObjectObjectives"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local index = ns.ObjectObjectives
local me = {key = "Me", name = "Me", unit = "player", status = "live", online = true, complete = true, quests = {}}
local peer = {key = "Pat", name = "Pat", unit = "party1", status = "questie", online = true}
ns.members = {me, peer}
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter)
    index:Refresh()
end
local function expect(object, owner, id)
    local actual, quest = index:Get(object)
    assert(actual == owner and quest == id, tostring(object) .. ": " .. tostring(actual) .. " " .. tostring(quest))
end
local function quest(...)
    return {objectives = {...}}
end
local function item(have, need)
    return {kind = "item", have = have, need = need}
end

-- It Takes Guts. The second item drops from the Rotflesh Mushroom object.
-- A Questie-only peer may still need it after our 8/8 or even our hand-in.
local id, mushroom, object = 95261, 268664, 630588
quests[id] = {Id = id, ObjectiveData = {{Type = "item", Id = 268632}, {Type = "item", Id = mushroom}}}
items[mushroom] = {Id = mushroom, Sources = {{Type = "object", Id = object}}}
local report = {type = "i", id = mushroom, fulfilled = 5, required = 8, finished = false}
local raw = {{type = "i", id = 268632, fulfilled = 1, required = 15}, report}
comms.remoteQuestLogs[id] = {Pat = raw}
local turnedIn = false
C_QuestLog = {
    IsQuestFlaggedCompleted = function(q) return turnedIn and q == id end,
    IsOnQuest = function(q) if me.complete then return me.quests[q] ~= nil end end,
    IsRepeatableQuest = function() return false end,
}
local function fallback(owner)
    peer.quests = ns.Adapter:Fallback(peer, me.quests)
    refresh()
    expect(object, owner, owner and id)
end
local count = item(7, 8)
me.quests[id] = quest(item(3, 15), count)
fallback("mine")
for _, invalid in ipairs({id, mushroom, 268632, 0, -1, 1.5, secret, tostring(object)}) do expect(invalid) end
count.have = 8
fallback("party")
ns.settings = {partyObjects = false, partyPins = false, nameplates = false}
assert(index:Refresh() == false)
expect(object)
count.have = 7
fallback("mine")
count.have, ns.settings.partyObjects = 8, true
fallback("party")
report.fulfilled = 8
fallback() -- The other slot still needs work.
report.fulfilled, count.have = 5, nil
fallback() -- Our progress is unknown.
me.quests[id] = {ready = true, objectives = {}}
fallback("party")
me.quests[id], me.complete = nil, false
fallback() -- Absent from a partial log, with no membership check.
me.complete = true
fallback("party")
turnedIn = true
fallback("party")
assert(ns.byID[id].turnedIn and ns.byID[id].players[2].source == "questie")
report.id = 268632
fallback()
report.id, report.type = mushroom, "m"
fallback()
report.type, report.required = "i", 0
fallback()
report.required, report.finished = 8, true
fallback()
report.finished = false
for _, status in ipairs({"offline", "waiting", "stale", "incompatible"}) do
    peer.status = status
    fallback()
end
peer.status, peer.online = "questie", false
fallback()
peer.online, comms.remoteQuestLogs[id].Pat = true, {}
fallback() -- Membership alone.
comms.remoteQuestLogs[id] = nil
fallback()

-- A verified counter also works. Drop sources are typed and a corrected
-- spawn list overrides the usual drop table, even on colliding IDs.
peer.status, peer.quests = "live", {[id] = quest(item(2, 15), item(1, 8))}
refresh()
expect(object, "party", id)
me.quests[id] = quest(item(0, 15), item(7, 7))
refresh()
expect(object) -- Conflicting quotas.
me.quests[id] = nil
peer.quests[id].ready = true
refresh()
expect(object)
peer.quests[id].ready, items[mushroom].Hidden = false, true
refresh()
expect(object)
items[mushroom].Hidden = false
quests[1] = {Id = 1, ObjectiveData = {{Type = "item", Id = 100, spawnList = {
    [10] = {Id = 10, TooltipKey = "m_10"}, o_10 = {Id = 10, TooltipKey = "o_10"},
    [11] = {Id = 11, TooltipKey = "m_11"}, [12] = {Id = 12}, [13] = {Id = 13, TooltipKey = "o_11"},
}}}}
items[100] = {Id = 100, Sources = {{Type = "object", Id = 14}}}
items[200] = {Id = 200, Sources = {
    {Type = "object", Id = object}, {Type = "monster", Id = 15}, {Type = "object", Id = 16, Vendor = true},
}}
quests[2] = {Id = 2, ObjectiveData = {{Type = "item", Id = 200, Icon = 2}}}
me.quests[1], me.quests[2] = quest(item(0, 1)), quest(item(0, 1))
refresh()
expect(10, "mine", 1)
for i = 11, 16 do expect(i) end
expect(object, "mine", 2) -- Our own quest wins even with multiple uses.
quests[2].Objectives = {{Type = "item", Id = 999, Index = 1}}
refresh()
expect(object, "party", id)
quests[2].Objectives[1].Id, quests[2].Objectives[1].Needed = 200, secret
refresh()
expect(object, "party", id)

-- GameObject interactions and events both use QT's 'other' counter.
-- Reject explicit non-object types even with an identical ID and quota.
quests[3] = {Id = 3, ObjectiveData = {{Type = "object", Id = 30, Icon = 4}}}
local interaction = {type = "o", id = 30, fulfilled = 0, required = 1}
comms.remoteQuestLogs[3] = {Pat = {interaction}}
me.quests, peer.status = {}, "questie"
fallback()
expect(30, "party", 3)
interaction.type = "e"
fallback()
expect(30)
interaction.type, interaction.id = "o", 31
fallback()
expect(30)
interaction.id = 30
fallback()
index:Clear()
expect(30)
peer.status, peer.quests = "live", {[3] = quest({kind = "other", have = 0, need = 1})}
refresh()
expect(30, "party", 3)
peer.quests[3].source = "native"
refresh()
expect(30, "party", 3)
quests[3].ObjectiveData[2] = {Type = "event"}
refresh()
expect(30) -- A shorter list with no source ID could be the event instead.
quests[3].ObjectiveData[2] = nil
refresh()
ns.preview = true
assert(index:Refresh() == false)
expect(30)
ns.preview = false
expect(30)

-- Solo refreshes use the real adapter once, never on soft target changes.
ns.active = false
local scans, grouped, kind = 0, false, "object"
function IsInGroup() return grouped end
for i = 4, 6 do quests[i] = {Id = i, ObjectiveData = {{Type = "object", Id = i * 10}}} end
quests[5].ObjectiveData[1].IsSourceItem = true
quests[6].ObjectiveData[1].Icon = Questie.ICON_TYPE_TALK
function C_QuestLog.GetNumQuestLogEntries() scans = scans + 1 return 4, 4 end
function C_QuestLog.GetInfo(i) return {questID = i + 2} end
function C_QuestLog.GetQuestObjectives()
    return {{type = kind, numFulfilled = 0, numRequired = 1, finished = false}}
end
assert(index:Refresh() == true)
for i = 1, 20 do expect(30, "mine", 3) end
assert(scans == 1)
for i = 4, 6 do expect(i * 10) end
kind = "event"
assert(index:Refresh() == false)
expect(30)
kind, grouped = "object", true
assert(index:Refresh() == false)
expect(30)
assert(scans == 2)
grouped = false
local finished = false
function C_QuestLog.GetQuestObjectives()
    return {{type="object", numFulfilled=1, numRequired=1, finished=finished}}
end
assert(index:Refresh())
expect(30, "mine", 3)
finished = true
assert(not index:Refresh())
expect(30)
