-- Exercise Questie's actual completion trigger, formatting and send policy.
-- The Lua test VM captures all chat in local tables.
local id = 95261
local link = "|cffffff00|Hquest:95261:0|h[It Takes Guts]|h|r"
local localLink = "[It Takes Guts]"
local function noop() end
local function no() return false end
LE_PARTY_CATEGORY_INSTANCE = 2
function IsInGroup(category) return category ~= LE_PARTY_CATEGORY_INSTANCE end
IsInRaid, IsInInstance, InCombatLockdown = no, no, no
C_ChatInfo = {InChatMessagingLockdown = no}
function GetNumGroupMembers() return 2 end
local guids = {player = "Player-1-00000001", party1 = "Player-1-00000002"}
function UnitGUID(unit) return guids[unit] end
function UnitIsConnected(unit) return guids[unit] ~= nil end
function GetLocale() return "enUS" end

local function item(name, have, need)
    return {type = "item", text = name .. ": " .. have .. "/" .. need,
        numFulfilled = have, numRequired = need, finished = have == need}
end
local objectives = {item("Beast Entrails", 15, 15)}
C_QuestLog = {}
function C_QuestLog.GetQuestObjectives(q) if q == id then return objectives end end
function C_QuestLog.IsOnQuest(q) return q == id end
function C_QuestLog.IsUnitOnQuest(unit, q) return guids[unit] ~= nil and q == id end
Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}}
C_TooltipInfo = {}
function C_TooltipInfo.GetQuestPartyProgress(q)
    if q ~= id then return end
    return {lines = {
        {type = 1, guid = guids.player},
        {type = 2, numFulfilled = 15, numRequired = 15},
        {type = 2, numFulfilled = objectives[2].numFulfilled, numRequired = 8},
        {type = 1, guid = guids.party1},
        {type = 2, numFulfilled = 15, numRequired = 15},
        {type = 2, numFulfilled = 4, numRequired = 8},
    }}
end

-- Questie remembers announced objective indices for the session. Reload
-- its module for each independent combination of social settings.
local function complete(optIn, settings)
    local sent, printed = {}, {}
    function SendChatMessage(text, channel)
        assert(channel == "PARTY", "unexpected announcement channel")
        sent[#sent + 1] = text
    end
    local profile = {questAnnounceChannel = "party", questAnnounceObjectives = true,
        questAnnounceLocally = false, questieShutUp = false}
    for key, value in pairs(settings or {}) do profile[key] = value end
    Questie = {IsForever = true, Debug = noop, db = {profile = profile}}
    function Questie:Print(text) printed[#printed + 1] = text end
    local modules = {
        QuestieCompat = {IsQuestSequenced = no}, TaintWatch = {Note = noop}, QuestieDB = {}, Sounds = {},
        QuestieLink = {GetNativeQuestLinkStringById = function(q) assert(q == id) return link end,
            GetQuestHyperLink = function(_, q) assert(q == id) return localLink end},
        l10n = setmetatable({GetUILocale = GetLocale}, {
            __call = function(_, fmt, ...) return string.format(fmt, ...) end,
        }),
    }
    QuestieLoader = {_modules = modules}
    function QuestieLoader:ImportModule(name) return assert(modules[name], name) end
    function QuestieLoader:CreateModule(name) modules[name] = {} return modules[name] end
    dofile(QuestieAnnounceSource)
    local host = modules.QuestieAnnounce
    local ns = {ready = true, active = true, settings = {enabled = true, announce = optIn}, members = {
        {name = "Alice", key = "Alice-Realm", unit = "player", guid = guids.player, online = true, status = "live"},
        {name = "Bryn", key = "Bryn-Realm", unit = "party1", guid = guids.party1, online = true, status = "questie"},
    }}
    for _, file in ipairs({"QuestieAdapter", "Goals", "Announcements"}) do
        assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
    end
    objectives[2] = item("Rotflesh Mushroom", 7, 8)
    ns.Announcements:Refresh()
    assert(not ns.Announcements.lastError, ns.Announcements.lastError)
    local function scan()
        for slot, obj in ipairs(objectives) do
            host:ObjectiveChanged(id, slot, obj.text, obj.numFulfilled, obj.numRequired)
        end
    end
    scan()
    assert(#sent == 0 and #printed == 0, "announced an already completed or unfinished slot")
    objectives[2] = item("Rotflesh Mushroom", 8, 8)
    scan()
    scan()
    assert(#sent <= 1 and #printed <= 1, "duplicate announcement")
    assert(objectives[2].text == "Rotflesh Mushroom: 8/8")
    return sent[1], printed[1]
end

local prefix = "{rt1} Questie: Rotflesh Mushroom: 8/8"
local suffix = " for " .. link .. "!"
local text, printed = complete(true)
assert(text and not printed, "expected a single party announcement")
-- Exact output also excludes player names, GUIDs and individual peer counts.
assert(text == prefix .. " (Party 12/16 via Questie Together)" .. suffix, text)
text, printed = complete(false)
assert(text == prefix .. suffix and not printed, "opt-out changed Questie's message")
for _, override in ipairs({{questAnnounceChannel = "disabled"}, {questAnnounceChannel = "raid"},
    {questieShutUp = true}, {questAnnounceObjectives = false}}) do
    text, printed = complete(true, override)
    assert(not text and not printed, "ignored Questie's social options")
end
text, printed = complete(true, {questAnnounceChannel = "disabled", questAnnounceLocally = true})
assert(not text and printed == "Rotflesh Mushroom: 8/8 for " .. localLink .. "!", "changed local-only output")
