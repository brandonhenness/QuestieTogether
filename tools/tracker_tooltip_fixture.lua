-- Questie's Forever party parser and tracker renderer, including the redraw
-- timer. Only the Blizzard data, frame methods and quest logs are mocked.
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
function tip:ClearLines()
    self.lines, self.right = {}, {}
    if self.OnTooltipCleared then self:OnTooltipCleared() end
end
function tip:SetOwner(owner)
    self.owner, self.original, self.capturing = owner, {}, true
    self:ClearLines()
end
function tip:GetOwner() return self.owner end
function tip:HookScript(event, callback) self[event] = callback end
function tip:Hide() self.shown = false end
function tip:Show() self.shown, self.capturing = true, false end
function tip:IsShown() return self.shown end
function tip:NumLines() return #self.lines end
function tip:GetLeftLine(i) return self.lines[i] end
function tip:GetRightLine(i) return self.right[i] end
local function setText(self, text) self.text = text end
local function getText(self) return self.text end
function tip:AddLine(text)
    local index = #self.lines + 1
    -- Keep the host's first paint for comparison after QT rebuilds the tip.
    if self.capturing then self.original[index] = text end
    self.lines[index] = {text = text, GetText = getText, SetText = setText}
end
function tip:AddDoubleLine(left, right)
    self:AddLine(left)
    self.right[#self.lines] = {text = right, GetText = getText, SetText = setText, IsShown = yes}
end
function tip:SetText(text)
    self:ClearLines()
    self:AddLine(text)
end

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

-- Two people picked up different reports. Questie renders six objective
-- lines. QT should keep the title and shortcut but group the counts by item.
ns.active = true
title, quest.Id = "|cFF40C040[19] The Warsong Reports|r", 6543
RAID_CLASS_COLORS = {HUNTER = {colorStr = "FFAAD372"}, DRUID = {colorStr = "FFFF7C0A"}}
function UnitClass(unit) return GetPlayerInfoByGUID(unit) end
local labels = {"Warsong Scout Update", "Warsong Runner Update", "Warsong Outrider Update"}
for i, member in ipairs(ns.members) do
    local objectives = {}
    for j, label in ipairs(labels) do
        objectives[j] = {label = label, kind = "item", have = i == j and 1 or 0, need = 1, done = i == j}
    end
    member.quests = {[quest.Id] = {title = "The Warsong Reports", ready = false, objectives = objectives}}
end
function C_TooltipInfo.GetQuestPartyProgress(id, omitTitle, ignorePlayer)
    assert(id == quest.Id and omitTitle and not ignorePlayer)
    local lines = {}
    for _, member in ipairs(ns.members) do
        lines[#lines + 1] = {type = 1, leftText = member.name, guid = member.unit}
        local q = member.quests[id]
        if q.ready then
            lines[#lines + 1] = {type = 2, leftText = QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST}
        else
            for _, obj in ipairs(q.objectives) do
                lines[#lines + 1] = {type = 2, leftText = obj.have .. "/" .. obj.need .. " " .. obj.label,
                    numFulfilled = obj.have, numRequired = obj.need, completed = obj.done}
            end
        end
    end
    return {lines = lines}
end
local function sharedRows()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
end
local function lineText(i)
    local right = tip:GetRightLine(i)
    return tip:GetLeftLine(i):GetText() .. (right and " " .. right:GetText() or "")
end
local function plainText(text)
    return text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
end
local function checkShared(scoutDone)
    assert(tip:IsShown() and tip:GetOwner() == line and tip:GetLeftLine(1):GetText() == title)
    assert(#tip.original == 8 and tip.original[8] == Questie:Colorize("(Shift + Left Click: Share Quest)"))
    local rows = {}
    for i = 2, tip:NumLines() - 1 do
        local text = lineText(i)
        local plain = plainText(text)
        if plain == "Mira Moss needs 1" then assert(text:find("|cFFFF7C0AMira Moss|r", 1, true)) end
        if plain == "You need 1" then assert(text:find("|cFFAAD372You|r", 1, true)) end
        if plain ~= "" and plain ~= "Next for the party" and plain ~= "Party progress" then
            rows[#rows + 1] = plain
        end
    end
    local function checkRow(i, expected)
        assert(rows[i] == expected, table.concat(rows, "\n"))
    end
    checkRow(1, labels[1] .. (scoutDone and " 2/2" or " 1/2"))
    if not scoutDone then checkRow(2, "Mira Moss needs 1") end
    local runner = scoutDone and 2 or 3
    checkRow(runner, labels[2] .. " 1/2")
    checkRow(runner + 1, "You need 1")
    checkRow(runner + 2, labels[3] .. " 0/2")
    assert(#rows == runner + 2 and tip:GetLeftLine(tip:NumLines()):GetText() == tip.original[8])
end
sharedRows()
mods.TrackerQuestTooltip.Show(line)
checkShared(false)
local scout = ns.members[2].quests[quest.Id].objectives[1]
scout.have, scout.done = 1, true
sharedRows()
refresh()
tip:Show()
checkShared(true)
local doubleLine = tip.AddDoubleLine
tip.AddDoubleLine = nil
refresh()
checkShared(true)
tip.AddDoubleLine = doubleLine
ns.active = false
refresh()
assert(tip:NumLines() == 8)
for i = 1, 8 do assert(tip:GetLeftLine(i):GetText() == tip.original[i]) end
mods.TrackerQuestTooltip.Hide(line)
assert(not refresh and not tip:IsShown())

-- Four players need all three objectives. Questie sees their full names
-- for every objective and a separate completion notice for the fifth.
ns.active = true
title, quest.Id = "|cFFFF1A1A[31D] Open the Maw|r", 99001
for i, name in ipairs({"Rowan Vale", "Xarathos Dreadmoor", "Lactose Boss", "Dorandan Darkrage", "Zsin Derella"}) do
    local unit, ready = i == 1 and "player" or "party" .. (i - 1), i == 5
    local function objective(kind, label, need)
        return {kind = kind, label = label, need = need, have = ready and need or 0, done = ready}
    end
    ns.members[i] = {unit = unit, key = unit, name = name, status = "live", complete = true, quests = {
        [quest.Id] = {title = "Open the Maw", ready = ready, objectives = {
            objective("monster", "Dragonmaw Saboteur slain", 2),
            objective("monster", "Dragonmaw Warder slain", 4),
            objective("item", "Dragonmaw Dispatch", 1),
        }}}}
end
local function checkMaw(progressed)
    local rows = {}
    for i = 1, tip:NumLines() do rows[i] = lineText(i) end
    local text = table.concat(rows, "\n")
    local plain = plainText(text)
    assert(rows[1] == title and rows[#rows] == Questie:Colorize("(Shift + Left Click: Share Quest)"), text)
    for _, expected in ipairs({"Dragonmaw Saboteur slain 0/2", "Dragonmaw Warder slain 0/4",
            "Dragonmaw Dispatch", "0/1 each", "1/5", "Zsin Derella", "Ready to turn in"}) do
        assert(plain:find(expected, 1, true), text)
    end
    for i, name in ipairs({"You", "Xarathos", "Lactose", "Dorandan", "Zsin Derella"}) do
        local color = Questie:GetClassColor(i == 1 and "HUNTER" or "DRUID")
        assert(text:find(color .. name .. "|r", 1, true), text)
        local _, count = plain:gsub(name, "")
        if not progressed or i == 5 then assert(count == 1, text) end
    end
    if progressed then
        assert(plain:find("Xarathos 1/2", 1, true), text)
    else
        assert(not plain:find("1/2", 1, true), text)
    end
end
sharedRows()
mods.TrackerQuestTooltip.Show(line)
assert(table.concat(tip.original, "\n"):find("Xarathos Dreadmoor", 1, true))
checkMaw(false)
ns.members[2].quests[quest.Id].objectives[1].have = 1
sharedRows()
refresh()
tip:Show()
checkMaw(true)
mods.TrackerQuestTooltip.Hide(line)

-- Compare Questie's five actual rendered lines to QT's inline count using
-- the same structured WoW data. Two players have no synced quest logs.
ns.active, IsInInstance = true, yes
QuestieLoader._modules = mods
assert(loadfile("QuestieAdapter.lua"))("QuestieTogether", ns)
title, quest.Id = "|cFF40C040[18D] Serpentbloom|r", 962
local native, cache = {}, {}
for i, name in ipairs({"Rowan Vale", "Mira Moss", "Kai Pine", "Pat Ash", "Ivy Leaf"}) do
    local unit, have = i == 1 and "player" or "party" .. (i - 1), i == 5 and 2 or 0
    native[#native + 1] = {type = 1, leftText = name, guid = unit}
    native[#native + 1] = {type = 2, leftText = have .. "/10 Serpentbloom", numFulfilled = have, numRequired = 10}
    local member = {unit = unit, guid = unit, key = unit, name = name, status = "live", complete = true}
    if i <= 3 then
        member.quests = {[quest.Id] = {title = "Serpentbloom",
            objectives = {{kind = "item", have = have, need = 10, label = "Serpentbloom"}}}}
    end
    ns.members[i] = member
end
function C_TooltipInfo.GetQuestPartyProgress(id, omitTitle, ignorePlayer)
    assert(id == quest.Id and omitTitle and not ignorePlayer)
    return {lines = native}
end
for i = 4, 5 do
    local member = ns.members[i]
    member.quests = ns.Adapter:Fallback(member, ns.members[1].quests, cache)
    member.status = member.quests and "questie" or "waiting"
end
sharedRows()
mods.TrackerQuestTooltip.Show(line)
assert(#tip.original == 7)
for i = 2, 6 do assert(tip.original[i]:find(i == 6 and "2/10 Serpentbloom" or "0/10 Serpentbloom", 1, true)) end
assert(ns:PartyText(ns.byID[962], 1):find("2/50", 1, true))
assert(lineText(3):find("2/50", 1, true))
mods.TrackerQuestTooltip.Hide(line)
print("Questie tracker party tooltip order and refresh passed")
