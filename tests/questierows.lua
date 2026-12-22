-- Lua 5.1. Keep titles and their notes independent on the same button.
local combat, queued, resized = false, 0, 0
function InCombatLockdown() return combat end
function issecretvalue(v) return v == "secret" end
function CreateFrame() error("A tracker suffix must not create a new frame") end
local function noop() end
local hooks = {}
function hooksecurefunc(owner, name, hook)
    assert(not combat and not hooks[name] and type(owner[name]) == "function")
    hooks[name] = hook
end

local function makeLabel(text)
    local label = {text = text, width = 500, height = 12, writes = 0}
    function label:GetText() return self.text end
    function label:SetText(s) self.text, self.writes = s, self.writes + 1 end
    function label:IsShown() return not self.hidden end
    function label:Show() self.hidden = false end
    function label:Hide() self.hidden = true end
    function label:GetFont() return "QuestieFont", self.size or 12, "OUTLINE" end
    function label:SetFont(face, size, flags)
        assert(not combat and face == "QuestieFont" and flags == "OUTLINE")
        self.size = size
    end
    function label:ClearAllPoints() self.anchor = nil end
    function label:SetPoint(point, anchor, relative)
        assert(not combat and point == "TOPLEFT" and relative == "BOTTOMLEFT")
        self.anchor = anchor
    end
    label.SetJustifyH, label.SetJustifyV = noop, noop
    function label:SetWidth(w) assert(not combat) self.width = w end
    function label:GetWidth() return self.width end
    function label:GetHeight() return self.height end
    function label:SetHeight(h) assert(not combat) self.height = h end
    function label:GetStringHeight()
        local lines = 0
        for part in self.text:gmatch("[^\n]+") do
            part = part:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*")
            lines = lines + math.ceil(#part * 6 / self.width)
        end
        return (self.size or 12) * lines
    end
    function label:IsTruncated() return self:GetStringHeight() > self.height end
    return label
end
local function line(mode, quest, text, objective)
    local f = {mode = mode, Quest = quest, Objective = objective, label = makeLabel(text), height = 16}
    function f:GetHeight() return self.height end
    function f:SetHeight(h) assert(not combat) self.height = h end
    function f:IsShown() return not self.hidden end
    function f:CreateFontString(name)
        assert(not combat and not name and not self.note, "One anonymous note per pooled title")
        self.note = makeLabel("")
        return self.note
    end
    return f
end
local quest = {Id = 7}
local q1, q2 = {Index = 1, NativeIndex = 1}, {Index = 2, NativeIndex = 3}
local title = line("quest", quest, "|cFFFFFF00Bear country|r")
local item = line("objective", quest, "|cFFEEEEEEBear meat: 3/6", q1)
local mob = line("objective", quest, "|cFF28FF28Chickens: 5/5", q2)
local other = line("objective", {Id = 7}, "Achievement", q1)
local timer = line("objective", quest, "5 minutes")
timer.label.activeTimer = true
local lines = {title, other, timer, item, mob}
local pool = {
    GetHighestIndex = function() return #lines end,
    GetLine = function(i) return lines[i] end,
    GetCurrentLine = function() return lines[#lines] end,
    ResetLinesForChange = noop, UpdateQuestLines = noop, HideUnusedLines = noop,
}
local function updateHeight()
    assert(not combat)
    resized = resized + 1
    local f = pool.GetCurrentLine()
    f:SetHeight(f.label:GetStringHeight())
end
Questie = {db = {char = {isTrackerExpanded = true}}}
local modules = {
    TrackerLinePool = pool, QuestieTracker = {UpdateHeight = updateHeight},
    TrackerData = {GetQuest = function(id) if id == 7 then return quest end end},
}
local ns = {active = true, settings = {inline = true, focus = true}}
function ns:Module(name) return modules[name] end
function ns:QueueLayout() queued = queued + 1 end
function ns:PartyText(row, index)
    if not self.settings.inline then
        if self.settings.focus and not index then return "|cFFFFFF00Next for party|r" end
        return
    end
    local o = row.objectives[index] or row.main
    return "|cFFEEEEEE" .. o.text .. "|r"
end
assert(loadfile("QuestieRows.lua"))("QuestieTogether", ns)
local rows = ns.QuestieRows
-- With nearby ordering off, all pins still lead the list, using the
-- underlying quest priority before returning to Questie's own sort.
local sharedPin = rows.Order({rank = 0, normalRank = 2})
local readyPin = rows.Order({rank = 0, normalRank = 7})
assert(sharedPin < readyPin and readyPin < rows.Order({rank = 1, missedCredit = true}))
assert(rows.Order({rank = 0, normalRank = 2, missedCredit = true}) < sharedPin)
assert(rows.Order({rank = 0, normalRank = 7, order = 1}) == 1)
local objectives = {
    {index = 1, text = "Party total 12/18"},
    {index = 2, text = "WRONG"},
    {index = 3, text = "Mira needs 2 more"},
}
local byID = {[7] = {id = 7, mine = true, objectives = objectives, main = objectives[3]}}
local function draw(expected)
    local n, ids = rows:Refresh(byID)
    assert(not rows.lastError, rows.lastError)
    assert(n == expected and (not not ids[7]) == (expected > 0), "Expected " .. expected .. ", got " .. n)
end
local nativeTitle, nativeItem, nativeMob = title.label.text, item.label.text, mob.label.text
draw(2)
assert(title.label.text == nativeTitle and item.label.text:find(nativeItem, 1, true) == 1)
assert(item.label.text:find("Party total 12/18", 1, true) and mob.label.text:find("Mira needs 2", 1, true))
assert(item.label.text:find("\n") and mob.label.text:find("\n") and mob.height == 24)
assert(other.label.text == "Achievement" and timer.label.text == "5 minutes")
assert(not mob.label.text:find("WRONG") and resized == 1)
draw(2)
assert(item.label.writes == 1 and mob.label.writes == 1)
-- Preserve fresh counters written during combat. No resizing or rehooking.
combat = true
nativeItem = "|cFFEEEEEEBear meat: 4/6"
item.label:SetText(nativeItem)
hooks.UpdateQuestLines(7, quest)
assert(queued == 1)
objectives[1].text = "Party total 13/18"
draw(2)
assert(item.label.text:find("4/6") and item.label.text:find("13/18"))
rows:Hide()
assert(item.label.text == nativeItem and mob.label.text == nativeMob)
combat = false
-- Party text has its own line even on wide rows. The final row's padding
-- is stripped by Questie. Repeated redraws must not trigger a resize loop.
item.label.width, mob.label.width = 132, 176
draw(2)
assert(item.label.text:find("Party") and item.label.text:find("\n"))
assert(mob.label.text:find("\n") and mob.height == 24 and mob.label.height >= 24 and resized == 1)
draw(2)
assert(resized == 1)
objectives[3].text = "Mira needs 1 more"
draw(2)
assert(resized == 1 and mob.label.text:find("needs 1"))
combat = true
rows:Hide()
assert(mob.label.text == nativeMob and resized == 1)
combat = false
rows:Hide()
assert(mob.label.height == 12 and mob.height == 12 and resized == 2)
-- Standalone UpdateFormatting must never measure the extended text as
-- Questie's natural width. Each reapplication preserves final-row padding.
for i = 1, 5 do
    draw(2)
    hooks.HideUnusedLines()
    assert(item.label.text == nativeItem and mob.label.text == nativeMob)
    assert(mob.label.height == 12 and mob.height == 12 and resized == 2 + i)
end
-- Long names wrap inside the same button and shrink to normal on refresh.
objectives[3].text = "A very long character name from another realm needs 1 more"
draw(2)
assert(mob.height >= 36 and mob.label.height > 36)
objectives[3].text = "Mira needs 1 more"
draw(2)
assert(mob.height == 24 and mob.label.height == 25)
-- A hidden objective still exposes the laggard unless deliberately folded.
mob.hidden = true
draw(2)
assert(title.label.text == nativeTitle and title.note.text:find("Mira needs 1", 1, true))
assert(title.note:IsShown() and title.note.anchor == title.label)
item.hidden = true
draw(1)
assert(item.label.text == nativeItem)
Questie.db.char.collapsedQuests = {[7] = true}
draw(0)
assert(title.label.text == nativeTitle and not title.note:IsShown())
Questie.db.profile = {collapseCompletedQuests = true}
byID[7].players = {{quest = {ready = true}}}
draw(1)
assert(title.note:IsShown() and title.note.text:find("Mira needs 1", 1, true))
Questie.db.char.collapsedQuests = {}
ns.settings.inline = false
draw(1)
assert(title.note.text:find("Next") and not title.note.text:find("Mira"))
ns.settings.focus = false
draw(0)
assert(title.label.text == nativeTitle and not title.note:IsShown())

-- ForeverQuestTint hooks SetText on Questie's own labels. It treats a
-- change to its last marked text as a new title, even for multiline text.
do
    local name = "|cFF00FF00[31D] Changing Tastes|r"
    local hint = "|cFFFFFF00Next for party|r"
    local icon = "|TInterface\\AddOns\\ForeverQuestTint\\Media\\Infinity.tga:8:13|t"
    local prefix, suffix = "", " " .. icon
    local original = title.label
    local label = makeLabel(name)
    title.label = label
    local setText = label.SetText
    function label:SetFormattedText(fmt, ...) self:SetText(fmt:format(...)) end
    local function tint()
        local text = label:GetText()
        local base = text == label.fqtMarked and label.fqtBase or text
        label.fqtBase, label.fqtMarked = base, prefix .. base .. suffix
        if text ~= label.fqtMarked then setText(label, label.fqtMarked) end
    end
    local function setMarkedText(self, text)
        setText(self, text)
        tint()
    end
    ns.settings.focus = true
    label.SetText = setMarkedText
    label:SetText(name)
    local writes = label.writes
    draw(1)
    local note = title.note
    local noteWrites = note.writes
    for _ = 1, 50 do
        -- A second writer may normalize colors without changing visible text.
        local text = label.text:gsub("|cFFFFFF00", "|cffffff00")
        if text ~= label.text then label:SetText(text) end
        draw(1)
    end
    assert(label.text == name .. suffix and label.writes == writes, "Never rewrite a marked title")
    assert(note.anchor == label and note:IsShown() and note.text == hint and note.writes == noteWrites)
    assert(title.height == 29 and label.height == 12 and note.height == 13)

    -- Changing the marker rescans visible titles even without a Questie redraw.
    prefix, suffix = "|cff99e6f2+|r ", ""
    tint()
    draw(1)
    assert(label.text == prefix .. name and note.text == hint)
    ns.settings.inline = true
    draw(1)
    assert(label.text == prefix .. name and note.text == "|cFFEEEEEEMira needs 1 more|r")
    label.width, label.size = 60, 14
    draw(1)
    assert(note.width == 60 and note.height == 29 and title.height == 45)
    label.width, label.size = 500, 12
    draw(1)
    assert(note.height == 13 and title.height == 29)
    combat = true
    objectives[3].text = string.rep("long name ", 20)
    draw(0)
    assert(not note:IsShown() and title.height == 29)
    objectives[3].text = "Mira needs 1 more"
    draw(1)
    assert(note:IsShown() and title.height == 29)
    combat = false
    hooks.HideUnusedLines()
    assert(not note:IsShown() and label.text == prefix .. name and label.height == 12 and title.height == 16)
    assert(label.fqtBase == name)

    combat = true
    draw(0)
    assert(label.text == prefix .. name and label.fqtBase == name)
    combat = false
    label:SetText("New title 50%")
    draw(1)
    assert(label.text == prefix .. "New title 50%" and note:IsShown())
    label:SetText("Newer title")
    rows:Hide()
    assert(label.text == prefix .. "Newer title" and not note:IsShown())

    -- The marker can also arrive after the first hint, before a refresh or hide.
    ns.settings.inline = false
    for _, refresh in ipairs({true, false}) do
        label.SetText, label.fqtBase, label.fqtMarked = setText, nil, nil
        label:SetText(name)
        draw(1)
        label.SetText = setMarkedText
        tint()
        if refresh then
            draw(1)
            assert(label.text == prefix .. name and note.text == hint and note:IsShown())
        end
        rows:Hide()
        assert(label.text == prefix .. name and label.fqtBase == name and not note:IsShown())
    end
    title.label = original
    ns.settings.focus = false
end

-- A pin belongs to the grouped title, independent of inline notes,
-- suggestions and the objective fold. The line pool can reuse it at once.
local pins = {}
ns.settings.partySection = true
ns.PartyFocus = {ShouldGroup = function(_, row) return row.mine and ns.settings.partySection end}
modules.TrackerLayout = {GetMargins = function() return {left = 14, right = 30, buttonSize = 15} end}
ns.PinButton = {
    Attach = function(_, host, row, anchor, point, relativePoint, x, y, size)
        assert(not combat and host.mode == "quest" and y <= 0)
        if host.altButton and host.altButton:IsShown() then
            assert(anchor == host and point == "TOPRIGHT" and relativePoint == "TOPLEFT" and x == 0 and size == 10)
        else
            assert(anchor == host.label and point == "TOPLEFT" and relativePoint == "TOPRIGHT")
            assert(x >= 2 and x + size <= 16 and size == 14)
        end
        pins[host] = row
        return host
    end,
    Detach = function(_, host) pins[host] = nil end,
}
Questie.db.char.collapsedQuests[7] = true
draw(0)
assert(pins[title] == byID[7] and title.label.text == nativeTitle)
title.hidden = true
draw(0)
assert(not next(pins))
title.hidden = false
draw(0)
assert(pins[title])
ns.settings.partySection = false
draw(0)
assert(not next(pins))
Questie.db.char.collapsedQuests[7], ns.settings.partySection = nil, true
title.altButton = {IsShown = function() return true end}
draw(0)
assert(pins[title] and title.label.text == nativeTitle)
title.altButton = nil
-- Reused rows, external writers and unavailable internals must be left alone.
ns.settings.inline = true
draw(1)
title.label:SetText("Another addon")
rows:Hide()
assert(title.label.text == "Another addon" and not next(pins))
draw(1)
assert(pins[title] == byID[7])
title.mode, title.Quest = "zone", nil
title.label:SetText("A new header")
lines = {}
hooks.ResetLinesForChange()
assert(not next(pins) and not title.note:IsShown())
rows:Hide()
assert(title.label.text == "A new header")
lines = {line("quest", quest, "Fresh title")}
draw(1)
assert(pins[lines[1]] == byID[7])
modules.TrackerData = nil
draw(0)
assert(lines[1].label.text == "Fresh title" and not next(pins))
print("Questie inline row tests passed")
