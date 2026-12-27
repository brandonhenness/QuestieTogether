-- Exercise QT's standalone badge tooltip with DaylightUI's real card renderer.
package.path = "tests/?.lua;" .. package.path
local stub, world = require("stub"), require("questworld")
local protected = xpcall
function xpcall(fn, handler, ...)
    local args, n = {...}, select("#", ...)
    return protected(function() return fn(unpack(args, 1, n)) end, handler)
end

local setup = world.world({map = true, zone = "Elwynn Forest", partySize = 1, quests = {
    world.quest(501, "Elixir of Pain", {zone = "Elwynn Forest"}),
}})
stub.Load({tooltip = true, quests = true, before = function()
    if not (stub.realMethods and stub.realMethods.SetMovable) then stub.realMethods = nil end
    setup()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    tip.NineSlice = CreateFrame("Frame", nil, tip)
    stub.TooltipSizes(tip)
    tip:Hide()
    local count, owner = 0, nil
    function tip:NumLines() return count end
    function tip:GetOwner() return owner end
    function tip:SetOwner(frame, anchor)
        self:Hide()
        owner, count, self.__anchorType = frame, 0, anchor
    end
    -- A skin's cached line data can outlive the owner. Only an explicit
    -- clear notifies the renderer that the old one-line title has gone.
    function tip:ClearLines()
        count = 0
        self:GetScript("OnTooltipCleared")(self)
    end
    local function write(side, text, r, g, b)
        local key = "GameTooltipText" .. side .. count
        local fs = _G[key] or tip:CreateFontString(key)
        fs:SetText(text)
        fs:SetTextColor(r or 1, g or 1, b or 1)
    end
    function tip:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
        count = count + 1
        write("Left", left, lr, lg, lb)
        write("Right", right, rr, rg, rb)
    end
    function tip:AddLine(text, r, g, b) self:AddDoubleLine(text, nil, r, g, b) end
    function tip:SetText(text, r, g, b)
        count = 0
        self:AddLine(text, r, g, b)
        -- Exercise the problematic case where the skin receives just the
        -- title as tooltip data, then treats later lines as addon extras.
        stub.tooltip.Rich.Filled(self, {type = 99, lines = {{leftText = text}}})
        self:Show()
    end
end})

world.ShowLog(true)
local host, tip = stub.tooltip, GameTooltip
DaylightUI:Set("Tooltip", "style", "rich")
for _, kind in ipairs(host.RichLayout.KINDS) do
    DaylightUI:Set("Tooltip", "pieces." .. kind .. ".addons", false)
end
stub.RunTimers()
assert(not stub.errors[1], stub.errors[1])
assert(host.Rich.On(tip) and not host.RichForeign.Shown())

local ns = {active = true, session = {}, settings = {
    enabled = true, partySection = true, inline = true, partyPins = true,
}}
function ns:Module() end
for _, name in ipairs({"Goals", "UI", "Priority", "PartyFocus", "PartyPins", "BlizzardPins",
    "Spoken", "PinButton", "MapLog", "Daylight", "DaylightJournal"}) do
    assert(loadfile(QuestieTogetherRoot .. "/" .. name .. ".lua"))("QuestieTogether", ns)
end
local function member(unit, name, have)
    return {unit = unit, name = name, key = name, status = "live", complete = true,
        quests = {[501] = {title = "Elixir of Pain", objectives = {
            {kind = "item", label = "Mountain Lion Blood", have = have, need = 10}}}}}
end
ns.members = {member("player", "Rowan", 2), member("party1", "Mira", 1)}
local function snapshot()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
end
snapshot()
local journal, tracker = stub.quests.Journal, stub.quests.Tracker
local map = WorldMapFrame
function map:GetCanvas() return self.ScrollContainer.Child end
local pin = CreateFrame("Button", nil, map:GetCanvas())
pin.Display = false
function pin:GetQuestID() return 501 end
function pin:GetPosition() return .4, .5 end
function map:EnumeratePinsByTemplate(template)
    assert(template == "QuestPinTemplate")
    return pairs({[pin] = true})
end
function C_QuestLog.GetQuestsOnMap() return {{questID = 501, x = .4, y = .5}} end
C_CVar = C_CVar or {}
function C_CVar.GetCVar(key) if key == "questPOI" then return "1" end end
ns.Daylight:Refresh(ns.rows, ns.byID)
ns.DaylightJournal:Refresh()
-- Without Widget API docs the host treats any capitalized field as a method.
stub.Widget.Icon = false
ns.BlizzardPins:Tick()
stub.Widget.Icon = nil
stub.RunTimers()
assert(not ns.BlizzardPins.lastError, ns.BlizzardPins.lastError)
local badge
for _, child in ipairs({map:GetCanvas():GetChildren()}) do
    if child.qtgID == 501 then badge = child end
end
assert(badge and badge:IsVisible(), "No QT badge over the shared map objective")
function badge:IsMouseMotionFocus() return self:IsMouseOver() end
local function plain(fs)
    return (stub.Text(fs):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""))
end
local first, shift
function IsShiftKeyDown() return shift end
tip:HookScript("OnShow", function(self) first = self:NumLines() end)
local function enter()
    badge.__over = true
    first = nil
    badge:GetScript("OnEnter")(badge)
end
local function leave()
    badge.__over = false
    badge:GetScript("OnLeave")(badge)
end
local function checkCard(total, other)
    tip:GetScript("OnUpdate")(tip, .02)
    assert(not stub.errors[1], stub.errors[1])
    local card = assert(host.RichPanel.Get(tip))
    assert(tip:IsShown() and card:IsShown() and tip:GetOwner() == badge, "Lost the hovered map badge's tooltip")
    assert(card.count == 5, "Expected 5 lines on the Rich card and got " .. tostring(card.count))
    assert(first == 5, "Incomplete first show, expected 5 lines and got " .. tostring(first))
    local items = card.items
    assert(plain(items[1].title) == "Elixir of Pain" and plain(items[2].fs) == "Party progress")
    assert(plain(items[3].label) == "Mountain Lion Blood" and plain(items[3].value) == total)
    assert(plain(items[4].label) == "You" and plain(items[4].value) == "2/10")
    assert(plain(items[5].label) == "Mira" and plain(items[5].value) == other)
end

enter()
checkCard("3/20", "1/10")
leave()

-- Daylight recycles both copies of the title. The tooltip must not depend
-- on either one being visible in the journal or in the separate tracker.
local pieces = journal.frame.list.stack.pieces
local title = pieces[2]
assert(pieces[1].zone == "Party quests" and title.quest.id == 501 and pieces[4].quest.id == 501)
journal.ToggleFold("Party quests")
journal.ToggleFold("Elwynn Forest")
tracker.frames["section:qtg:party"]:Click()
stub.RunTimers()
assert(#journal.frame.list.stack.pieces == 2 and not title:IsVisible() and not tracker.frames["quest:501"])

-- Start on a different owner's native one-line tooltip. Its data must
-- not make DaylightUI classify QT's counters as optional extra lines.
tip:SetOwner(UIParent, "ANCHOR_LEFT")
tip:ClearLines()
tip:AddLine("Elixir of Pain")
host.Rich.Filled(tip, {type = 99, lines = {{leftText = "Elixir of Pain"}}})
tip:Show()
enter()
checkCard("3/20", "1/10")

-- A late leave from a released native row unconditionally hides the
-- shared GameTooltip. The pointer is still on the map badge.
title:GetScript("OnLeave")(title)
assert(not tip:IsShown())
first = nil
ns.BlizzardPins:Tick()
checkCard("3/20", "1/10")
ns.members[2].quests[501].objectives[1].have = 2
snapshot()
ns.BlizzardPins:Tick()
checkCard("4/20", "2/10")

local row = ns.byID[501]
row.order, row.distance, row.action, row.risk = 1, 300, "objective", 0
for _, down in ipairs({true, false}) do
    shift = down
    ns:TooltipModifierChanged()
    tip:GetScript("OnUpdate")(tip, .02)
    local card = host.RichPanel.Get(tip)
    assert(first == 6 and card.count == 6 and plain(card.items[3].value) == "4/20")
    assert(plain(card.items[6].fs) == (down and "Objective ~300 yd" or "Shift for details"))
end

leave()
DaylightUI:Set("Tooltip", "style", "simple")
stub.RunTimers()
enter()
tip:GetScript("OnUpdate")(tip, .02)
assert(not host.Rich.On(tip) and first == 6 and tip:NumLines() == 6)
assert(plain(GameTooltipTextLeft3) == "Mountain Lion Blood" and plain(GameTooltipTextRight3) == "4/20")
assert(plain(GameTooltipTextLeft5) == "Mira" and plain(GameTooltipTextRight5) == "2/10")
assert(not stub.errors[1], stub.errors[1])
