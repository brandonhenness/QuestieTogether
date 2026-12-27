-- Exercise QT's standalone badge tooltip with DaylightUI's real card renderer.
package.path = "tests/?.lua;" .. package.path
local stub = require("stub")
local protected = xpcall
function xpcall(fn, handler, ...)
    local args, n = {...}, select("#", ...)
    return protected(function() return fn(unpack(args, 1, n)) end, handler)
end

stub.Load({tooltip = true, before = function()
    if not (stub.realMethods and stub.realMethods.SetMovable) then stub.realMethods = nil end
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

local host, tip = stub.tooltip, GameTooltip
DaylightUI:Set("Tooltip", "style", "rich")
for _, kind in ipairs(host.RichLayout.KINDS) do
    DaylightUI:Set("Tooltip", "pieces." .. kind .. ".addons", false)
end
stub.RunTimers()
assert(not stub.errors[1], stub.errors[1])
assert(host.Rich.On(tip) and not host.RichForeign.Shown())

local ns = {active = true, settings = {}, members = {}}
function ns:Module() end
for _, name in ipairs({"Goals", "UI", "Priority"}) do
    assert(loadfile(QuestieTogetherRoot .. "/" .. name .. ".lua"))("QuestieTogether", ns)
end
local function member(unit, name, have)
    return {unit = unit, name = name, key = name, status = "live", complete = true,
        quests = {[501] = {title = "Elixir of Pain", objectives = {
            {kind = "item", label = "Mountain Lion Blood", have = have, need = 10}}}}}
end
ns.members = {member("player", "Rowan", 2), member("party1", "Mira", 1)}
local badge = CreateFrame("Button", nil, UIParent)
local function plain(fs)
    return (stub.Text(fs):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""))
end
local first, shift
function IsShiftKeyDown() return shift end
tip:HookScript("OnShow", function(self) first = self:NumLines() end)
local function hover(total, other)
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
    first = nil
    ns:ShowTooltip(badge, ns.byID[501])
    tip:GetScript("OnUpdate")(tip, .02)
    assert(not stub.errors[1], stub.errors[1])
    local card = assert(host.RichPanel.Get(tip))
    assert(card:IsShown() and tip:GetOwner() == badge)
    assert(card.count == 5, "Expected 5 lines on the Rich card and got " .. tostring(card.count))
    assert(first == 5, "Incomplete first show, expected 5 lines and got " .. tostring(first))
    local items = card.items
    assert(plain(items[1].title) == "Elixir of Pain" and plain(items[2].fs) == "Party progress")
    assert(plain(items[3].label) == "Mountain Lion Blood" and plain(items[3].value) == total)
    assert(plain(items[4].label) == "You" and plain(items[4].value) == "2/10")
    assert(plain(items[5].label) == "Mira" and plain(items[5].value) == other)
end

-- Start on a different owner's native one-line tooltip. Its data must
-- not make DaylightUI classify QT's counters as optional extra lines.
tip:SetOwner(UIParent, "ANCHOR_LEFT")
tip:AddLine("Elixir of Pain")
host.Rich.Filled(tip, {type = 99, lines = {{leftText = "Elixir of Pain"}}})
tip:Show()
hover("3/20", "1/10")
ns.members[2].quests[501].objectives[1].have = 2
hover("4/20", "2/10")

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

tip:Hide()
DaylightUI:Set("Tooltip", "style", "simple")
stub.RunTimers()
ns:ShowTooltip(badge, row)
tip:GetScript("OnUpdate")(tip, .02)
assert(not host.Rich.On(tip) and first == 6 and tip:NumLines() == 6)
assert(plain(GameTooltipTextLeft3) == "Mountain Lion Blood" and plain(GameTooltipTextRight3) == "4/20")
assert(plain(GameTooltipTextLeft5) == "Mira" and plain(GameTooltipTextRight5) == "2/10")
assert(not stub.errors[1], stub.errors[1])
