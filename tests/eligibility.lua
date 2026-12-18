local ns = {}
assert(loadfile("QuestieAdapter.lua"))("QuestieTogether", ns)
assert(loadfile("Eligibility.lua"))("QuestieTogether", ns)

local id, level, held, limit = 442, 15, 39, 40
local active, index, completed, doable = false, nil, false, true
local quest = {name = "Assault on Fenris Isle", requiredLevel = 10, requiredMaxLevel = 0, questLevel = 24}
local db = {
    QueryQuestSingle = function(key, field) if key == id then return quest[field] end end,
    IsDoable = function(key) return key == id and doable end,
}
QuestieLoader = {_modules = {QuestieDB = db}}
function UnitLevel(unit) if unit == "player" then return level end end
function issecretvalue(value) return value == "secret" end
C_QuestLog = {
    IsOnQuest = function() return active end,
    GetLogIndexForQuestID = function() return index end,
    IsQuestFlaggedCompleted = function() return completed end,
    GetNumQuestLogEntries = function() return 4, held end,
    GetMaxNumQuestsCanAccept = function() return limit end,
}

local function eligible(expected)
    assert(ns.Eligibility:CanReceive(id) == expected)
end

-- Ordinary quests can be above the player in difficulty or too low to show
-- on the map. Only the actual player-level limits matter.
eligible(true)
level = 9
eligible(false)
level, quest.requiredMaxLevel = 10, 12
eligible(true)
level = 12
eligible(true)
level = 13
eligible(false)
level, quest.requiredMaxLevel = 60, nil
eligible(true)

-- Recheck live state at receipt. A quest learned, turned in, temporarily
-- absent during a log rebuild or blocked by Questie must not be requested.
active = true
eligible(false)
active, index = false, 5
eligible(false)
index, completed = nil, true
eligible(false)
completed, doable = false, false
eligible(false)
doable, held = true, 40
eligible(false)
held = 39
eligible(true)
limit = 25
eligible(false)
held = 0
eligible(true)

-- Unknown or restricted data is not proof of eligibility.
for _, bad in ipairs({0, -1, 1.2, "secret", "442", 999, 2147483648}) do
    assert(ns.Eligibility:CanReceive(bad) == false)
end
held = nil
eligible(false)
held, limit = 5, "secret"
eligible(false)
limit, completed = 40, nil
eligible(false)
completed, active = false, "secret"
eligible(false)
active, level = false, 0
eligible(false)
level, quest.requiredLevel = 20, nil
eligible(false)
quest.requiredLevel, quest.requiredMaxLevel = 10, "secret"
eligible(false)
quest.requiredMaxLevel, doable = 0, nil
eligible(false)
db.IsDoable = function() error("Questie still loading") end
eligible(false)
QuestieLoader = nil
eligible(false)

-- Pickup hints must exclude unrelated class or race quests. Forever race
-- masks can exceed 32 bits and don't follow the order of the race IDs.
local wide = 2 ^ 33
QuestieLoader = {_modules = {QuestieDB = db, LibQuestieDB = {Enum = {raceMaskById = {[96] = wide}}}}}
function UnitClass() return "Mage", "MAGE", 8 end
function UnitRace() return "Skyborne", "Skyborne", 96 end
ns.members = {{key = "Me", unit = "player"}, {key = "Mira", unit = "party1"}}
local row = {id = id, holders = 1, finished = 0, players = {{key = "Me", quest = {}},
    {name = "Mira", key = "Mira", state = "Not in log"}}}
local function note() return ns.Eligibility:LevelNote(row, {24, 20}) end
quest.requiredLevel, quest.requiredClasses, quest.requiredRaces = 22, 128, wide + 1
assert(note():find("Mira needs level 22", 1, true))
quest.requiredClasses = 64
assert(not note())
quest.requiredClasses, quest.requiredRaces = 0, 1
assert(not note())
quest.requiredRaces = wide
function UnitRace() return nil, nil, "secret" end
assert(not note())
quest.requiredRaces, quest.requiredLevel = nil, "secret"
assert(not note())
