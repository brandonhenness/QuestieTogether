-- Questie's Forever party parser and tracker renderer, including the redraw
-- timer. Only the Blizzard data, frame methods and two quest logs are mocked.
local function noop() end
local function yes() return true end
local function no() return false end
InCombatLockdown, IsInInstance, IsInGroup = no, no, yes
issecretvalue, issecrettable = no, no
function GetLocale() return "enUS" end
function hooksecurefunc(owner, key, after)
    local original = assert(owner[key])
    owner[key] = function(...) original(...); after(...) end
end
local refresh
C_Timer = {NewTicker = function(_, callback)
    refresh = callback
    return {Cancel = function() refresh = nil end}
end}

local title = "|cFFFFFF00[14] Southsea Freebooters|r"
local quest = {Id = 887, IsComplete = function() return 0 end}
local line = {Quest = quest, mode = "quest", IsVisible = yes, IsMouseOver = yes}
local mods = {
    TrackerData = {GetQuest = function(id) if id == quest.Id then return quest end end,
        GetColoredQuestName = function() return title end},
    TrackerLinePool = {}, TrackerUtils = {CanShareQuest = yes},
    QuestieTooltips = {RegisterNativeQuestTooltip = noop},
}
Questie = {IsForever = true, db = {profile = {enableTooltips = true, trackerEnabled = true,
    enableTooltipsQuestLevel = true, showQuestIDs = {}, trackerbindShareQuest = "shiftleft"}}}
function Questie:Colorize(text) return "|cFFBBBBBB" .. text .. "|r" end
function Questie:GetClassColor(class) return class == "HUNTER" and "|cFFAAD372" or "|cFFFF7C0A" end
function UnitGUID(unit) return unit end
function GetPlayerInfoByGUID(guid) return nil, guid == "player" and "HUNTER" or "DRUID" end
Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}}
QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST = "On quest"
QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST = "Not on quest"
local slain, status = 0, "Not on quest"
C_TooltipInfo = {GetQuestPartyProgress = function(id, omitTitle, ignorePlayer)
    assert(id == 887 and omitTitle and not ignorePlayer)
    return {lines = {
        {type = 1, leftText = "Rowan Vale", guid = "player"},
        {type = 2, leftText = "0/12 Southsea Brigand slain", numFulfilled = 0, numRequired = 12},
        {type = 2, leftText = slain .. "/6 Southsea Cannoneer slain", numFulfilled = slain, numRequired = 6},
        {type = 1, leftText = "Mira Moss", guid = "party1"},
        {type = 2, leftText = status},
    }}
end}

local tip = {IsForbidden = no, SetPoint = noop, SetQuestPartyProgress = noop}
function CreateFrame(kind, name)
    assert(kind == "GameTooltip" and name == "QuestieTrackerQuestTooltip")
    _G[name] = tip
    return tip
end
function tip:SetOwner(owner)
    self.owner, self.lines, self.original = owner, {}, {}
    if self.OnTooltipCleared then self:OnTooltipCleared() end
end
function tip:GetOwner() return self.owner end
function tip:HookScript(event, callback) self[event] = callback end
function tip:Hide() self.shown = false end
function tip:Show() self.shown = true end
function tip:IsShown() return self.shown end
function tip:NumLines() return #self.lines end
function tip:GetLeftLine(i) return self.lines[i] end
function tip:GetRightLine() end
local function setText(self, text) self.text = text end
local function getText(self) return self.text end
function tip:AddLine(text)
    local index = #self.lines + 1
    self.original[index] = text
    self.lines[index] = {text = text, GetText = getText, SetText = setText}
end
tip.SetText = tip.AddLine

dofile("tools/questie_fixture.lua")
QuestieButtonsFixture(mods)
dofile(QuestieModules .. "/Tooltips/Forever.lua")
dofile(QuestieModules .. "/Tracker/TrackerQuestTooltip.lua")
local ns = {active = true, settings = {inline = true, focus = true}, members = {
    {unit = "player", key = "player", name = "Rowan Vale", status = "live", complete = true, quests = {
        [887] = {title = "Southsea Freebooters", objectives = {
            {kind = "monster", have = 0, need = 12}, {kind = "monster", have = 0, need = 6}}}}},
    {unit = "party1", key = "party1", name = "Mira Moss", status = "live", complete = true,
        quests = {[888] = {title = "Stolen Booty", objectives = {}}}},
}}
function ns:Module(name) return mods[name] end
assert(loadfile("Goals.lua"))("QuestieTogether", ns)
assert(loadfile("UI.lua"))("QuestieTogether", ns)
local parents = {[888] = {892}, [892] = {890}, [890] = {887}}
local npc = {[890] = "Wharfmaster Dizzywig", [892] = "Gazlowe"}
ns.rows, ns.byID = ns.Goals.Build(ns.members, {
    Parents = function(_, id) return parents[id] or {} end,
    Title = function() return "The Missing Shipment" end,
    TurnInNPC = function(_, id) return npc[id] end,
}, "catchup")
ns:ConnectMenus()

local function check()
    local function text(i) return tip:GetLeftLine(i):GetText() end
    assert(tip:GetOwner() == line and tip:IsShown() and text(1) == title)
    assert(text(2):find("0/12 Southsea Brigand slain", 1, true))
    assert(text(3):find(slain .. "/6 Southsea Cannoneer slain", 1, true), text(3))
    assert(text(4):find("Not on quest", 1, true))
    assert(text(3):find("|cFFAAD372Rowan Vale|r", 1, true) and text(4):find("|cFFFF7C0AMira Moss|r", 1, true))
    -- The tracker supplies the complete colored strings and share shortcut.
    local rendered = {[text(2)] = true, [text(3)] = true, [text(4)] = true}
    for i = 2, 4 do assert(rendered[tip.original[i]]) end
    assert(text(5) == tip.original[5] and text(5):find("Shift + Left Click: Share Quest", 1, true))
    assert(tip:NumLines() == 13 and text(7) == "Quest chain" and text(8):find("Southsea Freebooters", 1, true))
    assert(text(9):find("The Missing Shipment", 1, true) and text(10):find(npc[890], 1, true))
    assert(text(11):find("The Missing Shipment", 1, true) and text(12):find(npc[892], 1, true))
    assert(text(13):find("Join Mira Moss on ", 1, true) and text(13):find("Stolen Booty", 1, true))
end
mods.TrackerQuestTooltip.Show(line)
check()
slain, status = 1, "|cff888888Not on quest|r"
refresh()
tip:Show()
check()
ns.active = false
refresh()
assert(tip:NumLines() == 5)
for i = 1, 5 do assert(tip:GetLeftLine(i):GetText() == tip.original[i]) end
mods.TrackerQuestTooltip.Hide(line)
assert(not refresh and not tip:IsShown())
print("Questie tracker party tooltip order and refresh passed")
