-- Run the installed Questie filters in the order used by QuestieInit.
-- Only the WoW chat frame, quest data and coloring helpers are simulated.
local id, name, guid = 95261, "It Takes Guts", "Player-1-00000001"
local profile = {showQuestIDs = {}}
local function no() return false end
local function noop() end
Questie = {started = true, IsForever = true, db = {profile = profile}, Debug = noop}
function HaveQuestData(q) return q == id end
gsub = string.gsub

local filters = {}
local function register(event, filter)
    filters[event] = filters[event] or {}
    table.insert(filters[event], filter)
end
local modules = {
    QuestieCompat = {AddMessageEventFilter = register},
    QuestieDB = {QuestPointers = {[id] = true}, IsRepeatable = no, IsPvPQuest = no,
        QueryQuestSingle = function(q, key) if q == id and key == "name" then return name end end},
    QuestieLib = {
        GetEffectiveQuestLevel = function() return 25 end,
        GetColoredQuestName = function() return "|cffffff00" .. name .. "|r" end,
        PrintDifficultyColor = function(_, _, text) return text end,
    },
    QuestieEvent = {IsEventQuest = no},
    QuestLogCache = {}, ActiveQuests = {}, l10n = {}, ZoneDB = {}, QuestieReputation = {},
    HandleSetHyperlink = {}, TaintWatch = {}, Sounds = {},
}
QuestieLoader = {_modules = modules}
function QuestieLoader:ImportModule(key) return assert(modules[key], key) end
function QuestieLoader:CreateModule(key) modules[key] = {} return modules[key] end
for _, file in ipairs({"QuestLinks/Link", "QuestLinks/ChatFilter", "QuestieAnnounce", "QuestieShutUp"}) do
    dofile(QuestieModules .. "/" .. file .. ".lua")
end
modules.QuestieAnnounce:InitializeLogoFilter()
modules.ChatFilter:RegisterEvents()
local ns = {settings = {enabled = true}}
assert(loadfile("QuestieAdapter.lua"))("QuestieTogether", ns)
assert(loadfile("ChatLogo.lua"))("QuestieTogether", ns)
ns.ChatLogo:Initialize()

local function display(event, message)
    for _, filter in ipairs(filters[event]) do
        local hide, text, sender, _, _, _, _, _, _, _, _, line, source =
            filter({}, event, message, "Test", "", "", "", "", 0, 0, "", nil, 25, guid)
        if hide then return end
        if text then
            assert(sender == "Test" and line == 25 and source == guid)
            message = text
        end
    end
    return message
end

local native = modules.QuestieLink.GetNativeQuestLinkStringById(id)
local converted = modules.QuestieLink:GetQuestHyperLink(id, guid)
assert(native:find("|Hquest:95261:", 1, true) and converted:find("|Hquestie:95261:" .. guid, 1, true))
local body, suffix = "Everyone is ready to turn in ", "! (via Questie Together)"
for _, event in ipairs({"CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER"}) do
    for _, prefix in ipairs({"{rt1} Questie: ", "{rt1} Questie : ", "{звезда} Questie: "}) do
        local plain = prefix .. body .. native
        local regular = display(event, plain .. "!")
        assert(regular:find("questie.png", 1, true) and regular:find(converted, 1, true))
        assert(display(event, plain .. suffix) == ns.ChatLogo.texture .. " " .. body .. converted .. suffix)
    end
end
profile.questieShutUp = true
modules.QuestieShutUp:ToggleFilters(true)
assert(not display("CHAT_MSG_PARTY", "{rt1} Questie: " .. body .. native .. suffix))
print("Questie logo, native link replacement, QT compass and Questie mute passed together")
