local ns, db, quests, items = {active = true}, {}, {}, {}
QuestieLoader = {_modules = {
    QuestieDB = db,
    QuestieCompat = {IsQuestSequenced = function(id) return id == 4 end},
}}
Questie = {ICON_TYPE_LOOT = 2, ICON_TYPE_OBJECT = 4, ICON_TYPE_TALK = 5}
local secret = {}
function issecretvalue(value) return value == secret end
function db.GetQuest(id) return quests[id] end
function db:GetItem(id) return items[id] end
for _, file in ipairs({"QuestieAdapter", "ObjectObjectives"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local index = ns.ObjectObjectives
local me = {unit = "player", status = "live", quests = {}}
local peer = {unit = "party1", status = "live", quests = {}}
ns.members = {me, peer}
local function expect(object, id)
    local actual = index:Get(object)
    assert(actual == id, tostring(object) .. ": " .. tostring(actual))
end
local function quest(...)
    return {objectives = {...}}
end
local function item(have, need)
    return {kind = "item", have = have, need = need}
end

-- It Takes Guts. The second item drops from the Rotflesh Mushroom object.
-- A peer's unfinished counter never keeps our interaction settings active.
local id, mushroom, object = 95261, 268664, 630588
quests[id] = {Id = id, ObjectiveData = {{Type = "item", Id = 268632}, {Type = "item", Id = mushroom}}}
items[mushroom] = {Id = mushroom, Sources = {{Type = "object", Id = object}}}
peer.quests[id] = quest(item(2, 15), item(1, 8))
local count = item(7, 8)
me.quests[id] = quest(item(3, 15), count)
assert(index:Refresh())
expect(object, id)
for _, invalid in ipairs({id, mushroom, 268632, 0, -1, 1.5, secret, tostring(object)}) do expect(invalid) end
count.have = 8
assert(not index:Refresh())
expect(object)
count.have = nil
assert(not index:Refresh())
count.have, count.done = 7, true
assert(not index:Refresh())
count.done, me.quests[id].ready = false, true
assert(not index:Refresh())
me.quests[id].ready, items[mushroom].Hidden = false, true
assert(not index:Refresh())
items[mushroom].Hidden = false
me.status = "waiting"
assert(not index:Refresh())
me.status = "live"
assert(index:Refresh())
me.quests[id] = nil
for _, source in ipairs({"live", "questie", "native"}) do
    peer.quests[id].source = source
    assert(not index:Refresh())
    expect(object)
end

-- Drop sources are typed and a corrected spawn list overrides the usual
-- drop table, even on colliding IDs.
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
me.quests[id] = quest(item(3, 15), count)
assert(index:Refresh())
expect(10, 1)
for i = 11, 16 do expect(i) end
expect(object, 2) -- Choose the lowest quest ID consistently across multiple uses.
me.quests[id] = nil
quests[2].Objectives = {{Type = "item", Id = 999, Index = 1}}
index:Refresh()
expect(object)
quests[2].Objectives[1].Id, quests[2].Objectives[1].Needed = 200, secret
index:Refresh()
expect(object)

-- GameObject interactions and events both use QT's 'other' counter.
-- Reject explicit non-object types even with an identical ID and quota.
quests[3] = {Id = 3, ObjectiveData = {{Type = "object", Id = 30, Icon = 4}}}
local interaction = {kind = "other", have = 0, need = 1, isObject = true}
peer.quests[3] = quest({kind = "other", have = 0, need = 1})
me.quests = {[3] = quest(interaction)}
assert(index:Refresh())
expect(30, 3)
index:Clear()
expect(30)
interaction.isObject = false
assert(not index:Refresh())
interaction.isObject = nil
assert(not index:Refresh())
interaction.isObject = true
quests[3].ObjectiveData[2] = {Type = "event"}
assert(not index:Refresh())
expect(30) -- A shorter list with no source ID could be the event instead.
quests[3].ObjectiveData[2] = nil
assert(index:Refresh())
ns.preview = true
assert(index:Refresh() == false)
expect(30)
ns.preview = false
expect(30)

-- Solo refreshes use the real adapter once, never on soft target changes.
ns.active = false
C_QuestLog = {}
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
for i = 1, 20 do expect(30, 3) end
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
expect(30, 3)
finished = true
assert(not index:Refresh())
expect(30)
