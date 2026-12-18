-- Optional host check. Only the test character and database are invented.
-- Use the local install's real level formatter, difficulty colors, and buttons.
function QuestieButtonsFixture(mods)
    local tracker = mods.TrackerData
    QuestieLoader = {
        CreateModule = function(_, name) mods[name] = {}; return mods[name] end,
        ImportModule = function(_, name) return mods[name] end,
    }
    WOW_PROJECT_ID = 18
    QUEST_ITEMS_NEEDED, QUEST_MONSTERS_KILLED, QUEST_OBJECTS_FOUND = "%s: %d/%d", "%s: %d/%d", "%s: %d/%d"
    mods.QuestieCompat = {GetQuestDifficulty = function() end, GetQuestGreenRange = function() return 6 end}
    mods.QuestiePlayer = {GetPlayerLevel = function() return 40 end}
    mods.QuestieEvent = {IsEventQuest = function() return false end}
    mods.l10n = setmetatable({GetUILocale = function() return "enUS" end}, {__call = function(_, s) return s end})
    local fields = {name = "Kindling", questLevel = 42, requiredLevel = 35}
    mods.QuestieDB = {
        QueryQuestSingle = function(id, key) if id == 17 then return fields[key] end end,
        GetQuestTagInfo = function() return 81, "Dungeon" end,
        questTagIds = {DUNGEON = 81},
        IsPvPQuest = function() return false end,
        IsRepeatable = function() return false end,
    }
    for _, path in ipairs({"Expansions", "Libs/QuestieLib", "Tracker/TrackerQuestieBehavior",
        "Tracker/TrackerData", "Tracker/LinePool/ExpandQuestButton",
        "Tracker/LinePool/QuestFocusButton"}) do
        dofile(QuestieModules .. "/" .. path .. ".lua")
    end
    -- Keep the test log and the tooltip fixture's own title, if supplied.
    tracker.GetColoredQuestName = tracker.GetColoredQuestName or mods.TrackerData.GetColoredQuestName
    mods.TrackerData = tracker
end
