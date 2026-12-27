local _, ns = ...
local Eligibility = {}
ns.Eligibility = Eligibility

local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function count(value)
    return readable(value) and type(value) == "number" and value >= 0 and value % 1 == 0
end

-- Run on the recipient, both when requesting a share and when it arrives.
-- An unverified log or an unavailable Questie database leaves the choice manual.
local function canReceive(id)
    if not count(id) or id == 0 or id >= 2147483648 then return false end
    if ns.Adapter:InLog(id) ~= false or ns.Adapter:CompletionFlag(id) ~= false then return false end

    -- The first result counts visible rows, including headers, and can shrink
    -- when the user collapses a zone even if the log is full.
    local _, held = C_QuestLog.GetNumQuestLogEntries()
    local limit = C_QuestLog.GetMaxNumQuestsCanAccept()
    if not count(held) or not count(limit) or held >= limit then return false end

    local db = ns:Module("QuestieDB")
    if not db or not db.QueryQuestSingle or not db.IsDoable then return false end
    local name = db.QueryQuestSingle(id, "name")
    if not readable(name) or type(name) ~= "string" or name == "" then return false end

    -- IsDoable handles prerequisites, exclusive branches, race, class, skills,
    -- reputation and hidden quests. Questie checks level separately when it
    -- draws the map. Use actual requirements without its map display filters.
    local level = UnitLevel("player")
    local minimum = db.QueryQuestSingle(id, "requiredLevel")
    local maximum = db.QueryQuestSingle(id, "requiredMaxLevel")
    if not count(level) or level == 0 or not count(minimum) or level < minimum then return false end
    if not readable(maximum) then return false end
    if maximum ~= nil and maximum ~= 0 and (not count(maximum) or level > maximum) then return false end

    local doable = db.IsDoable(id)
    return readable(doable) and doable == true
end

function Eligibility:CanReceive(id)
    local ok, result = pcall(canReceive, id)
    return ok and result == true
end

-- A pickup minimum matters only for a character who could belong to
-- this quest. Questie uses provider-specific race flags (including flags
-- wider than 32 bits), while class IDs are one-based bit positions.
local function matches(mask, unit, race)
    if not readable(mask) then return false end
    if mask == nil or mask == 0 then return true end
    if not count(mask) then return false end
    local lookup = UnitClass
    if race then lookup = UnitRace end
    local ok, _, _, id = pcall(lookup, unit)
    -- Unknown is different from a confirmed class mismatch.
    if not ok or not count(id) or id == 0 or (not race and id > 32) then return nil end
    local flag
    if race then
        local provider = ns:Module("LibQuestieDB")
        local flags = provider and provider.Enum and provider.Enum.raceMaskById
        flag = flags and flags[id]
    else
        flag = 2 ^ (id - 1)
    end
    return count(flag) and flag > 0 and mask % (2 * flag) >= flag
end

-- Questie knows class restrictions even for a quest only a teammate
-- holds. Keep log membership intact for grouping, credit and sync.
local function describeClasses(row)
    local db = ns:Module("QuestieDB")
    if not (db and db.QueryQuestSingle) then return end
    local mask = db.QueryQuestSingle(row.id, "requiredClasses")
    if not count(mask) or mask == 0 or (db.classKeys and mask == db.classKeys.ALL_CLASSES) then return end
    local lib = ns:Module("QuestieLib")
    local names = lib and lib.GetClassString and lib:GetClassString(mask)
    if not readable(names) or type(names) ~= "string" or names == "" then return end
    row.classNote = "Class quest  ·  " .. names
    for i, p in ipairs(row.players) do
        local m = ns.members[i]
        if p.state == "Not in log" and not p.quest and not p.turnedIn and not p.pastStep
            and m and m.key == p.key and matches(mask, m.unit, false) == false then
            p.classReason = names .. " only"
        end
    end
end

function Eligibility:DescribeClasses(row)
    if not ns.preview then pcall(describeClasses, row) end
end

-- This is only a scheduling hint. Clearing the minimum level does not
-- establish prerequisites or authorize an offer. CanReceive checks those.
local function levelNote(row, levels)
    local db = ns:Module("QuestieDB")
    if not (db and db.QueryQuestSingle) then return end
    -- Never use the recommended level or Questie's scaled display level.
    local minimum = db.QueryQuestSingle(row.id, "requiredLevel")
    if not count(minimum) or minimum <= 1 then return end
    local names = {}
    for i, p in ipairs(row.players) do
        local level, member = levels[i], ns.members[i]
        if level and level < minimum and p.state == "Not in log" and not p.quest and not p.turnedIn
            and not p.pastStep and member and p.key == member.key
            and matches(db.QueryQuestSingle(row.id, "requiredClasses"), member.unit, false)
            and matches(db.QueryQuestSingle(row.id, "requiredRaces"), member.unit, true) then
            names[#names + 1] = p.name
        end
    end
    if not names[1] then return end
    local who = names[1]
    if #names > 1 then who = table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names] end
    return who .. (#names == 1 and who ~= "You" and " needs" or " need") .. " level " .. minimum .. " to accept this quest."
end

function Eligibility:LevelNote(row, levels)
    if row.outOfArea or row.holders == #row.players or row.finished == row.holders then return end
    local ok, note = pcall(levelNote, row, levels)
    if ok then return note end
end
