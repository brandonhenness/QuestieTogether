local ns, db, quests, lookups = {active = true}, {}, {}, {}
Questie = {ICON_TYPE_SLAY = 1, ICON_TYPE_LOOT = 2, ICON_TYPE_OBJECT = 4, ICON_TYPE_TALK = 5}
local modules = {
    QuestieDB = db,
    QuestieTooltips = {lookupByKey = lookups},
    QuestieCompat = {IsQuestSequenced = function(id) return id == 8 end},
}
local secret = {}
function issecretvalue(v) return v == secret end
function ns:Module(name) assert(self.active and not self.preview) return modules[name] end
for _, file in ipairs({"Goals", "MobObjectives"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local index = ns.MobObjectives
local me = {key = "Me-Realm", name = "Me", status = "live", unit = "player", complete = true, quests = {}}
local peer = {key = "Pat-Realm", name = "Pat", status = "live", unit = "party1", complete = true, quests = {}}
ns.members = {me, peer}
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end})
    index:Refresh()
end
local function quest(...)
    return {title = "Test", objectives = {...}}
end
local function kill(have)
    return {kind = "monster", have = have, need = 5}
end
local function loot(have)
    return {kind = "item", have = have, need = 6}
end
local function expect(npc, id, slot, kind)
    local result = index:Get(npc)
    if not id then assert(#result == 0) return end
    assert(#result == 1 and result[1].id == id and result[1].index == slot and result[1].kind == kind)
end
local calls = 0
function db.GetQuest(id) return quests[id] end
function db:GetItem(id)
    calls = calls + 1
    return {Id = id, Hidden = id == 501, Sources = {
        {Type = "monster", Id = 11}, {Type = "monster", Id = 11}, {Type = "monster", Id = 12},
        {Type = "monster", Id = 13, Vendor = true}, {Type = "monster", Id = 13}, {Type = "object", Id = 14},
    }}
end
-- Peer still needs a kill after a late arrival. Personal loot is complete.
quests[1] = {Id = 1, ObjectiveData = {{Type = "monster", Id = 10, Icon = 1}, {Type = "item", Id = 500, Icon = 2}}}
me.quests[1], peer.quests[1] = quest(kill(5), loot(6)), quest(kill(3), loot(1))
refresh()
expect("10", 1, 1, "monster")
expect(11, 1, 2, "item")
expect(12, 1, 2, "item")
for _, id in ipairs({13, 14, 500, 0, 10.5, -10, secret, "1e1"}) do expect(id) end
me.quests[1] = {ready = true, objectives = {}}
refresh()
expect(10, 1, 1, "monster")
me.quests[1] = nil
refresh()
expect(12, 1, 2, "item")
assert(calls == 1)

-- Real kill-credit sources, never the virtual root. Shared NPCs retain
-- separate objectives, while duplicate references do not multiply them.
quests[2] = {Id = 2, ObjectiveData = {{Type = "killcredit", IdList = {11, 20, 20}, RootId = 21}}}
quests[3] = {Id = 3, ObjectiveData = {{Type = "monster", Id = 30, spawnList = {
    {Id = 30, Hostile = true, TooltipKey = "m_30"}, {Id = 31, Hostile = true, TooltipKey = "m_31"},
    {Id = 32, TooltipKey = "o_32"}, {Id = 33, TooltipKey = "m_33"},
}}}}
me.quests[2], peer.quests[3] = quest(kill(0)), quest(kill(1))
refresh()
assert(#index:Get(11) == 2)
expect(20, 2, 1, "monster")
expect(21)
expect(30, 3, 1, "monster")
expect(31, 3, 1, "monster")
expect(32)
expect(33)

-- Late registrations are checked without invoking Questie's update method.
local obj = {Type = "monster", Index = 1, questId = 2, Needed = 5, Update = function() error("read only") end}
lookups.m_20 = {["2 1"] = {questId = 2, objective = obj}}
expect(20, 2, 1, "monster")
obj.Needed = 4
expect(20)
obj.Needed = secret
expect(20)
obj.Needed = 5
quests[2].Objectives = {{Id = 999, Type = "monster"}}
refresh()
expect(20)

-- Unknown or conflicting stages, hidden loot and finished tasks are skipped.
me.quests[1] = quest(loot(1), loot(0))
me.quests[1].objectives[2].need = 5
quests[4] = {Id = 4, ObjectiveData = {{Type = "item", Id = 501}}}
quests[5] = {Id = 5, ObjectiveData = {{Type = "monster", Id = 50, Icon = Questie.ICON_TYPE_TALK}}}
peer.quests[5] = quest(kill(0))
quests[8] = {Id = 8, ObjectiveData = {{Type = "monster", Id = 80}}}
peer.quests[4], peer.quests[8], peer.quests[3] = quest(loot(0)), quest(kill(1)), quest(kill(5))
refresh()
for _, id in ipairs({10, 11, 12, 30, 50, 80}) do expect(id) end

-- A compacted fallback report cannot override an actual live objective.
me.quests, peer.quests, peer.status = {[1] = quest(kill(2))}, {[1] = quest(loot(0))}, "questie"
refresh()
expect(10, 1, 1, "monster")
expect(11)
peer.quests[1] = quest(kill(0))
refresh()
expect(10, 1, 1, "monster")
-- Without a source ID, a shortened list could have shifted the second
-- objective into the first slot. Don't guess, even after our last kill.
me.quests = {}
refresh()
expect(10)
me.quests[1] = quest(kill(5))
refresh()
expect(10)
peer.quests[1] = quest(kill(0), loot(6))
refresh()
expect(10, 1, 1, "monster")
expect(11)
peer.quests[1].objectives[1].need = 4
refresh()
expect(10)

-- Multi-target credit has no single source ID. A full Questie report
-- can still identify the real targets, until it disappears or goes stale.
me.quests, peer.quests = {}, {[2] = quest(kill(0))}
refresh()
expect(20, 2, 1, "monster")
expect(21)
for _, status in ipairs({"offline", "stale", "waiting", "incompatible"}) do
    peer.status = status
    refresh()
    expect(20)
end
peer.status, peer.quests = "questie", {}
-- Membership without counters preserves the confirmed local task.
me.quests[1], peer.quests[1] = quest(kill(1)), quest()
refresh()
expect(10, 1, 1, "monster")
index:Clear()
expect(10)
refresh()
ns.byID = {}
index:Refresh()
expect(10)
refresh()
expect(10, 1, 1, "monster")
ns.preview = true
index:Refresh()
expect(10)
ns.preview, ns.active = false, false
index:Refresh()
expect(10)
