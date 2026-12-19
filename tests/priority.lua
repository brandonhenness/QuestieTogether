-- Use a synthetic 1,000-yard map, one subzone, and a second instance
-- which happens to have the same map coordinates. Zero is a valid world.
local ns = {active = true, settings = {nearby = true, localPartyQuests = true,
    focus = true, priority = "catchup", partySection = true}}
for _, file in ipairs({"Goals", "Eligibility", "PartyLocation", "Priority", "PartyFocus", "UI"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local now, px, world, combat, conversions = 0, 0, 0, false, 0
local data, npcs, groups, tags = {}, {}, {}, {}
local levels, ranges = {player = 19, party1 = 21}, {}
local modules = {
    QuestiePlayer = {GetCurrentZoneId = function() return 130 end},
    ZoneDB = {
        GetParentZoneId = function(_, area) if area == 228 or area == 229 then return 130 end end,
        GetUiMapIdByAreaId = function(_, area) return area + 1000 end,
    },
    HBD = {
        GetPlayerWorldPosition = function() return px, 0, world end,
        GetWorldCoordinatesFromZone = function(_, x, y, map)
            conversions = conversions + 1
            assert(x >= 0 and x <= 1 and y >= 0 and y <= 1)
            return x * 1000, y * 1000, map == 1229 and 1 or 0
        end,
    },
    Phasing = {IsSpawnVisible = function(flag) return flag == 1 end},
    QuestieDB = {
        QuestPointers = data, GetQuest = function(id) return data[id] end,
        QueryQuestSingle = function(id, key) return data[id][key] end,
        GetNPC = function(_, id) return npcs[id] end,
        GetObject = function(_, id) return npcs[id] end,
        QueryNPCSingle = function(id) return npcs[id].spawns end,
        GetQuestTagInfo = function(id) return tags[id] end,
        questTagIds = {ELITE = 1},
    },
    QuestieLib = {GetEffectiveQuestLevel = function(id, me)
        if data[id].questLevel == -1 then return me end
        return data[id].questLevel
    end},
    QuestieCompat = {IsQuestSequenced = function(id) return data[id].staged end},
}
function ns:Module(name) return modules[name] end
function UnitLevel(unit) return levels[unit] end
function UnitDistanceSquared(unit) return ranges[unit], ranges[unit] ~= nil end
function issecretvalue(v) return v == "secret" end
function GetTime() return now end
function InCombatLockdown() return combat end
C_QuestLog = {GetSuggestedGroupSize = function(id) return groups[id] end}
local mine, other = {}, {}
ns.members = {
    {name = "Me", key = "Me", unit = "player", online = true, status = "live", complete = true, quests = mine},
    {name = "Mira", key = "Mira", unit = "party1", online = true, status = "live", complete = true, quests = other},
}
local adapter = {}
function adapter:TurnedIn(id) return data[id].done end
function adapter:Parents(id) return data[id].parents or {} end
local function spawns(distance) return {[130] = {{distance / 10, 0}}} end
local function task(n) return {kind = "monster", have = n, need = 5, done = n == 5} end
local function quest(id, yards, level)
    data[id] = {zoneOrSort = 130, questLevel = level or 20, Objectives = {{Coordinates = spawns(yards)}}}
    mine[id] = {title = "Quest " .. id, objectives = {task(1)}}
    other[id] = {title = mine[id].title, objectives = {task(1)}}
end
local function refresh(pins, reset)
    ns.pins = pins or {}
    local old = ns.byID
    ns.rows, ns.byID = ns.Goals.Build(ns.members, adapter, ns.settings.priority, ns.pins)
    ns.PartyLocation:Apply(ns.rows)
    ns.Priority:Apply(ns.rows, not reset and old or nil)
    assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
    assert(not ns.Priority.lastError, ns.Priority.lastError)
    for i, row in ipairs(ns.rows) do assert(not ns.settings.nearby or row.order == i) end
    return ns.byID
end
local function move(where, seconds)
    px, now = where, now + (seconds or 2)
    return ns.Priority:Tick(now)
end

-- Wenikee Boltbucket (3921) is a delivery with no objective rows. Only
-- the player has it. A shared objective and a teammate's errand are nearby.
do
    local id = 3921
    local function wenikee() return ns.byID[id] end
    data[id] = {zoneOrSort = 130, questLevel = 14, sourceItemId = 11142,
        Objectives = {}, ObjectiveData = {}, Finisher = {NPC = {9316}}}
    npcs[9316] = {friendly = true, spawns = spawns(100)}
    mine[id] = {title = "Wenikee Boltbucket", ready = true, objectives = {}}
    quest(11, 90)
    quest(12, 80)
    mine[12] = nil
    px = 96
    local rows = refresh()
    assert(ns.PartyFocus:ShouldGroup(wenikee()) and not wenikee().shared)
    assert(wenikee().order == 1 and wenikee().band == 0 and wenikee().distance == 4,
        "A personal turn-in beside Wenikee should precede nearby objectives")
    assert(ns.Priority:Describe(wenikee()) == "Turn-in nearby" and ns:IsPriority(wenikee()))
    assert(move(67) == false and wenikee().band == 0) -- 35 yd exit margin
    assert(move(60) and rows[11].order == 1 and wenikee().band == 1)
    assert(move(70) and wenikee().order == 1 and wenikee().band == 0)
    assert(refresh({[11] = true})[11].order == 1 and wenikee().order == 2)
    C_QuestLog.GetQuestTimers = function() return {{questID = 11, questTimer = 60}} end
    assert(refresh()[11].order == 1 and wenikee().order == 2)
    C_QuestLog.GetQuestTimers = nil
    -- A source-item delivery can reach the NPC before the ready flag.
    mine[id].ready = false
    assert(refresh()[id].action == "delivery" and wenikee().order == 1)
    ns.settings.partySection = false
    assert(refresh()[id].category == 2 and not wenikee().distance and not ns.PartyFocus:ShouldGroup(wenikee()))
    ns.settings.partySection, ns.settings.localPartyQuests = true, false
    assert(refresh()[id].order == 1)
    -- A quest across the border stays outside the local personal group.
    data[id].zoneOrSort, npcs[9316].spawns = 85, {[85] = {{7, 0}}}
    assert(refresh()[id].category == 2 and not wenikee().distance and not ns.PartyFocus:ShouldGroup(wenikee()))
    ns.settings.localPartyQuests, px = true, 0
    for _, key in ipairs({id, 11, 12}) do mine[key], other[key], data[key] = nil, nil, nil end
end

-- A nearby teammate's remaining objective outranks a distant shared
-- quest and chain step, even when you handed it in in another session.
quest(1, 620)
quest(2, 10)
mine[2], data[2].done = nil, true
quest(3, 420)
other[3] = nil
data[1].parents = {3}
other[1] = nil
quest(4, 610)
local r = refresh()
assert(r[2].turnedIn and r[2].distance == 10 and ns:IsPriority(r[2]))
assert(ns.Priority:Describe(r[2]) == "Objective ~10 yd")
-- The player's own local objectives participate too. At comparable
-- distances, a shared quest still wins over work held only by the player.
assert(r[1].category == 1 and not r[1].shared and r[1].distance == 620)
assert(r[2].order < r[4].order and r[4].order < r[1].order)
assert(move(620) and r[4].order == 1 and r[1].order == 2)
assert(move(420) and r[3].order == 1 and ns:IsPriority(r[3]))
assert(move(0) and r[2].order == 1)
-- A confirmed catch-up branch has to belong to different players.
mine[1], other[1] = nil, mine[1]
r = refresh()
assert(r[3].rank == 1 and r[3].order < r[4].order and r[2].order == 1)
r = refresh({[4] = true})
assert(ns:IsPriority(r[4]) and r[4].order == 1)
-- Pinned quests sort within their own group. The catch-up step wins at
-- equal range, but moving near the other pin reverses just those two.
r = refresh({[3] = true, [4] = true})
assert(r[3].order == 1 and r[4].order == 2 and r[2].order == 3)
assert(move(620) and r[4].order == 1 and r[3].order == 2 and r[1].order == 3)
assert(move(0) and r[3].order == 1 and r[4].order == 2)
ns.settings.nearby = false
r = refresh({[1] = true, [2] = true})
assert(not r[1].order and ns.rows[1] == r[1] and ns.rows[2] == r[2] and ns.rows[3] == r[3])
ns.settings.nearby = true
ns.settings.priority = "shared"
r = refresh()
assert(r[3].rank ~= 1 and r[4].order < r[3].order)
ns.settings.priority = "catchup"

-- Only a ready holder makes the finisher relevant. A distant quest's
-- hand-in outranks a close mob when you can deliver it right here.
data[4].Finisher = {NPC = {700}}
npcs[700] = {friendly = true, spawns = spawns(23)}
r = refresh()
assert(r[4].action == "objective" and r[4].distance == 610)
mine[4].ready, mine[4].objectives = true, {}
r = refresh()
assert(r[4].band == 0 and r[4].order == 1 and r[4].action == "turnin")
assert(ns.Priority:Describe(r[4]) == "Turn-in ~23 yd" and ns:IsPriority(r[4]))
npcs[700].friendly = false
r = refresh()
assert(r[4].distance == 610)
npcs[700].friendly = true
local writes = conversions
r = refresh()
assert(conversions == writes)
assert(move(610) and ns.byID[4].distance == 0 and ns.byID[4].action == "objective")
assert(conversions == writes)
other[4].ready = true
r = refresh()
assert(r[4].distance == 587 and r[4].order > r[1].order)
data[4].Finisher = {GameObject = {701}}
npcs[701] = {spawns = spawns(625)}
r = refresh()
assert(r[4].distance == 15 and r[4].order == 1)
-- A ready peer's blank objective list must not revive a finished step.
other[4].ready, other[4].objectives = false, {task(5), task(1)}
data[4].Finisher = nil
data[4].Objectives = {{NativeIndex = 2, Coordinates = spawns(890)}, {NativeIndex = 1, Coordinates = spawns(611)}}
r = refresh()
assert(r[4].distance == 280)
-- An empty native slot is not proof that a known kill is still needed.
other[4].objectives[1] = {kind = "other", done = false}
data[4].Objectives[2].Type = "monster"
assert(refresh()[4].distance == 280)

-- Equal-distance camps stay stable while moving inside them. Combat,
-- negligible changes, and sub-second updates do not reorder the party.
mine, other, data = {}, {}, {}
ns.members[1].quests, ns.members[2].quests, modules.QuestieDB.QuestPointers = mine, other, data
px = 0
quest(10, 105)
quest(20, 59)
r = refresh(nil, true)
assert(r[20].order == 1)
assert(not move(-6) and r[20].band == 1)
assert(not move(-7) and not move(-11, 0.5))
assert(move(-11) and r[10].order == 1)
combat = true
assert(not move(59) and r[10].order == 1)
combat = false
assert(move(0) and r[20].order == 1)
-- No arbitrary distance when the game hides the player's location.
assert(move("secret") and r[20].distance == nil and r[10].order == 1)
assert(move(0) and r[20].order == 1)
world = 1
assert(move(0) and r[20].distance == nil)
world = 0

-- Don't recommend an invisible phase, wrong instance, placeholder dungeon
-- entrance or vendor. Include every source, even when markers are disabled.
data[20].Objectives = {{spawnList = {
    {Spawns = {[130] = {{-1,-1},{0,0,2},{11,0,1}}, [229] = {{1,0}}}},
    {ItemId = 77, TooltipKey = "m_88", Spawns = spawns(2)},
    {Spawns = {[228] = {{8, 0}}}},
}}}
r = refresh()
assert(r[20].distance == 80)
data[20].staged = true
assert(not refresh()[20].distance)
data[20].staged = nil
data[20].Objectives = {}
data[20].ObjectiveData = {{Type = "item", Id = 77}}
modules.QuestieDB.GetItem = function()
    return {Id = 77, Sources = {{Type = "monster", Id = 11}, {Type = "monster", Id = 12},
        {Type = "monster", Id = 13, Vendor = true}}}
end
npcs[11], npcs[12], npcs[13] = {spawns = spawns(230)}, {spawns = spawns(15)}, {spawns = spawns(1)}
assert(refresh()[20].distance == 15)
data[20].ObjectiveData = {{Type = "killcredit", IdList = {11, 12}}}
modules.QuestieCorrections = {questNPCBlacklist = {[12] = true}}
assert(refresh()[20].distance == 230)
-- A nearby target on another outdoor map counts only if shown, without
-- changing local sharing eligibility. Never substitute a dungeon door.
function IsInInstance() return false end
modules.ZoneDB.IsDungeonZone = function(id) return id == 209 end
data[20].zoneOrSort = 85
data[20].Objectives = {{Coordinates = {[85] = {{0.8, 0}}, [209] = {{0.1, 0}}}}}
assert(refresh()[20].outOfArea and not ns.byID[20].distance)
r = refresh({[10] = true, [20] = true})
assert(r[20].outOfArea and not r[20].distance and not ns.PartyFocus:ShouldGroup(r[20]))
assert(ns:IsPriority(r[10]) and not ns:IsPriority(r[20]))
ns.settings.localPartyQuests = false
r = refresh()
assert(r[20].distance == 8 and not r[20].localQuest and r[20].order == 1)
ns.settings.localPartyQuests = true
data[20].zoneOrSort, data[20].Objectives = 130, {}
data[20].ObjectiveData, data[20].sourceItemId = {}, 66
data[20].Finisher = {NPC = {12}}
mine[20].objectives, other[20].objectives = {}, {}
r = refresh()
assert(r[20].action == "delivery" and r[20].band == 0 and r[20].order == 1)

-- Average effective party level and group size are hints, never exclusions.
quest(20, 18, 25)
r = refresh(nil, true)
assert(ns.Priority.average == 20 and r[20].risk == 2 and r[10].order == 1)
assert(ns.Priority:Describe(r[20]):find("Party average 20", 1, true))
levels.party1 = 31
assert(move(0, 6) and r[20].order == 1)
ranges.party1 = 150 * 150
assert(move(0, 6) and ns.Priority.size == 1 and r[20].risk == 2)
ranges.party1 = "secret"
assert(move(0, 6) and r[20].risk == 0)
groups[20] = 3
r = refresh()
assert(r[20].risk == 2 and ns.Priority:Describe(r[20]):find("2 of 3", 1, true))
assert(refresh({[20] = true})[20].order == 1)
npcs[12].spawns = spawns(8)
mine[20].ready, data[20].Finisher = true, {NPC = {12}}
r = refresh()
assert(r[20].risk == 0 and r[20].order == 1)
groups[20], ns.members[2].online = nil, false
quest(20, 55, -1)
tags[20] = 1
r = refresh()
assert(r[20].questLevel == 19 and ns.Priority.average == 19 and r[20].risk == 1)

-- With equal opportunities, prefer missed credit then a nearly finished goal.
tags[20], ns.members[2].online = nil, true
quest(10, 50)
mine[20].objectives, other[20].objectives = {task(4)}, {task(4)}
r = refresh()
assert(r[20].almostDone and r[20].order == 1)
mine[10].objectives = {task(5)}
r = refresh()
assert(r[10].missedCredit and r[10].order == 1)
-- A time limit can become urgent while standing still. A pin always wins,
-- and another player's timer cannot be inferred from their active quest.
local expires = now + 123
C_QuestLog.GetQuestTimers = function()
    return {{questID = 20, questTimer = expires - now}, {questID = "secret", questTimer = 7}}
end
assert(not refresh()[20].urgent)
assert(move(0, 4) and ns.byID[20].order == 1 and ns.byID[20].urgent)
assert(refresh({[10] = true})[10].order == 1)
assert(refresh({[10] = true, [20] = true})[20].order == 1)
assert(refresh()[20].order == 1)
assert(move(0, 120) and ns.byID[10].order == 1 and not ns.byID[20].urgent)
expires = now + 11
mine[20] = nil
assert(not refresh()[20].urgent)
ns.settings.nearby = false
r = refresh()
assert(not r[10].order and not r[20].order and not move(90))
-- The last point in a large list can be closest. Movement reuses the
-- conversions even when multiple objectives share the same spawn list.
ns.settings.nearby, px = true, 0
local points = {}
for i = 1, 800 do points[i] = {80 + i / 100, 10} end
points[801] = {3, 4}
data[10].Objectives = {{Coordinates = {[130] = points}}}
data[20].Objectives = data[10].Objectives
local initial = conversions
r = refresh()
assert(r[10].distance == 50 and r[20].distance == 50 and conversions - initial == 801)
move(46)
refresh()
assert(conversions - initial == 801)

-- Level 20 beside a quest held by a level 24 player. The average is 22,
-- but earning credit together requires level 22 on the missing character.
mine, other, data, levels, ranges = {}, {}, {}, {player = 20, party1 = 24}, {}
ns.members[1].quests, ns.members[2].quests, modules.QuestieDB.QuestPointers = mine, other, data
C_QuestLog.GetQuestTimers = nil
px = 0
quest(101, 6, 22)
quest(102, 650, 24)
mine[101], data[101].requiredLevel, data[102].requiredLevel = nil, 22, 10
r = refresh()
assert(ns.Priority.average == 22 and r[101].distance == 6 and r[101].risk == 0)
assert(r[101].deferred and r[102].order == 1 and ns:IsPriority(r[102]))
assert(ns.Priority:Describe(r[101]):find("You need level 22", 1, true))
assert(ns.Priority:Describe(r[101]):find("Objective ~6 yd", 1, true))
assert(ns.PartyFocus:TrackerQuests(ns.rows, r)[1] == r[101])
assert(not refresh({[101] = true})[101].deferred and ns:IsPriority(ns.byID[101]))
-- If the blocked goal is the only party option, keep it visible but
-- don't tell the player to do it now.
local a, b = mine[102], other[102]
mine[102], other[102] = nil, nil
assert(refresh()[101].deferred and not ns:IsPriority(ns.byID[101]))
mine[102], other[102] = a, b
-- No motion or change in effective combat level. Recheck the actual level.
function UnitEffectiveLevel() return 24 end
data[101].questLevel = -1
r = refresh()
assert(r[101].questLevel == 24 and r[101].deferred)
levels.player = 22
assert(move(0, 6) and not r[101].deferred and not r[101].levelNote and r[101].order == 1)
assert(ns:IsPriority(r[101]))
levels.player = 20
data[101].done = true
assert(not refresh()[101].deferred)
data[101].done = nil
-- The holder sees the local quest in Party quests, but a teammate who
-- cannot accept it still defers the recommendation and gets no credit.
mine[101], other[101] = other[101], nil
levels.player, levels.party1, ranges.party1 = 24, 20, 200 * 200
r = refresh()
assert(r[101].deferred and ns.PartyFocus:ShouldGroup(r[101]) and not r[101].shared)
assert(ns.Priority:Describe(r[101]):find("Mira needs level 22", 1, true))
-- A second holder makes it shared. An absent third player still needs
-- to reach the minimum even when far away or if nearby sorting is off.
local kai = {name = "Kai", key = "Kai", unit = "party2", online = true, status = "live", complete = true,
    quests = {[101] = {title = "Quest 101", objectives = {task(2)}}}}
ns.members[3], levels.party2 = kai, 23
r = refresh()
assert(r[101].shared and r[101].deferred and r[101].order == 2 and ns.PartyFocus:ShouldGroup(r[101]))
levels.party1 = 22
assert(move(0, 6) and not r[101].deferred and r[101].order == 1)
levels.party1, ns.settings.nearby = 20, false
r = refresh()
assert(r[101].deferred and ns.rows[1].id == 102 and not r[101].order)
levels.party1 = 22
assert(move(0, 6) and not r[101].deferred and ns.rows[1].id == 101)
levels.party1, ns.settings.nearby = 20, true
-- No penalty for known past steps, turn-ins, unreadable levels, offline
-- players or an incomplete log. A current holder always takes precedence.
local mira = ns.members[2]
mira.turnedIn = {[101] = true}
assert(not refresh()[101].deferred)
mira.turnedIn, data[102].parents = nil, {101}
assert(refresh()[101].players[2].pastStep and not ns.byID[101].deferred)
data[102].parents, mira.complete = nil, false
assert(not refresh()[101].deferred)
mira.complete, mira.online = true, false
assert(not refresh()[101].deferred)
mira.online, levels.party1 = true, "secret"
assert(not refresh()[101].deferred)
levels.party1, other[101] = 20, {title = "Quest 101", objectives = {task(1)}}
assert(not refresh()[101].deferred)
other[101] = nil
-- Urgency and an immediate personal hand-in override the wait. Finished
-- work cannot be saved for a later run.
C_QuestLog.GetQuestTimers = function() return {{questID = 101, questTimer = 65}} end
assert(not refresh()[101].deferred and ns.byID[101].order == 1)
C_QuestLog.GetQuestTimers = nil
mine[101].ready = true
data[101].Finisher = {NPC = {12}}
assert(refresh()[101].band == 0 and not ns.byID[101].deferred)
data[101].Finisher, kai.quests[101].ready = nil, true
assert(not refresh()[101].levelNote)
mine[101].ready, kai.quests[101] = false, nil
levels.party2 = 19
assert(refresh()[101].levelNote:find("Mira and Kai need level 22", 1, true))
levels.party1 = 22
assert(move(0, 6) and ns.byID[101].levelNote:find("Kai needs level 22", 1, true))
levels.party2 = 22
assert(move(0, 6) and not ns.byID[101].levelNote)
print("Nearby objectives, immediate turn-ins, movement stability, party difficulty and opt-out passed")
