-- Lua 5.1. Validate native text decoration without creating any UI frames.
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
    function label:GetWidth() return self.width end
    function label:GetHeight() return self.height end
    function label:SetHeight(h) assert(not combat) self.height = h end
    function label:GetStringHeight()
        local lines = 0
        for part in self.text:gmatch("[^\n]+") do
            part = part:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            lines = lines + math.ceil(#part * 6 / self.width)
        end
        return 12 * lines
    end
    function label:IsTruncated() return self:GetStringHeight() > self.height end
    return label
end
local function line(mode, quest, text, objective)
    local f = {mode = mode, Quest = quest, Objective = objective, label = makeLabel(text), height = 16}
    function f:GetHeight() return self.height end
    function f:SetHeight(h) assert(not combat) self.height = h end
    function f:IsShown() return not self.hidden end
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
        if self.settings.focus and not index then return "Next" end
        return
    end
    local o = row.objectives[index] or row.main
    return "|cFFEEEEEE" .. o.text .. "|r"
end
assert(loadfile("QuestieRows.lua"))("QuestieTogether", ns)
local rows = ns.QuestieRows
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
assert(title.label.text:find("Mira needs 1", 1, true))
item.hidden = true
draw(1)
assert(item.label.text == nativeItem)
Questie.db.char.collapsedQuests = {[7] = true}
draw(0)
assert(title.label.text == nativeTitle)
Questie.db.profile = {collapseCompletedQuests = true}
byID[7].players = {{quest = {ready = true}}}
draw(1)
assert(title.label.text:find("Mira needs 1", 1, true))
Questie.db.char.collapsedQuests = {}
ns.settings.inline = false
draw(1)
assert(title.label.text:find("Next") and not title.label.text:find("Mira"))
ns.settings.focus = false
draw(0)
assert(title.label.text == nativeTitle)
-- Reused rows, external writers and unavailable internals must be left alone.
ns.settings.inline = true
draw(1)
title.label:SetText("Another addon")
rows:Hide()
assert(title.label.text == "Another addon")
draw(1)
title.mode, title.Quest = "zone", nil
title.label:SetText("A new header")
lines = {}
hooks.ResetLinesForChange()
rows:Hide()
assert(title.label.text == "A new header")
lines = {line("quest", quest, "Fresh title")}
draw(1)
modules.TrackerData = nil
draw(0)
assert(lines[1].label.text == "Fresh title")
print("Questie inline row tests passed")
