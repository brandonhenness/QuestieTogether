-- Exercise both hovers in CI, even without a Questie checkout.
local id, title = 6543, "The Warsong Reports"
local quest = {Id = id}
local owner = {Quest = quest}
local modules = {
    TrackerData = {GetQuest = function(i) if i == id then return quest end end},
    TrackerQuestTooltip = {Show = function() end},
}
local ns = {active = true, settings = {inline = true, focus = true}, members = {}}
function ns:Module(key) return modules[key] end
function InCombatLockdown() return false end
function hooksecurefunc(object, method, callback)
    local original = object[method]
    object[method] = function(...) original(...); callback(...) end
end
assert(loadfile("Goals.lua"))("QuestieTogether", ns)
assert(loadfile("UI.lua"))("QuestieTogether", ns)
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
    return ns.byID[id]
end
local function member(i, name, objectives)
    ns.members[i] = {name = name, key = name, unit = i == 1 and "player" or "party" .. (i - 1),
        status = "live", complete = true, quests = {[id] = {title = title, objectives = objectives}}}
end
local function reports(scout, runner)
    return {{kind = "item", label = "Warsong Scout Update", have = scout, need = 1},
        {kind = "item", label = "Warsong Runner Update", have = runner, need = 1},
        {kind = "item", label = "Warsong Outrider Update", have = 0, need = 1}}
end
member(1, "Rowan Vale", reports(1, 0))
member(2, "Mira Moss", reports(1, 1))
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function tooltip()
    local tip = {owner = owner, lines = {}, counts = {}, wrap = {}}
    function tip:GetOwner() return self.owner end
    function tip:SetOwner(frame) self.owner = frame end
    function tip:Show() self.shown = true end
    function tip:IsShown() return self.shown end
    function tip:IsForbidden() return self.forbidden end
    function tip:GetTooltipData() return self.native end
    function tip:HookScript(event, fn) self[event] = fn end
    function tip:SetText(text)
        self.lines, self.counts, self.wrap = {text}, {}, {}
        if self.OnTooltipCleared then self:OnTooltipCleared() end
    end
    function tip:AddLine(text, _, _, _, wrap)
        self.lines[#self.lines + 1] = text
        self.wrap[#self.lines] = wrap
    end
    function tip:AddDoubleLine(text, count)
        self:AddLine(text)
        self.counts[#self.lines] = count
    end
    function tip:NumLines() return #self.lines end
    function tip:GetLeftLine(i)
        assert(not self.native and not self.forbidden)
        return {GetText = function() return self.lines[i] end,
            SetText = function(_, s) self.lines[i] = s end}
    end
    function tip:GetRightLine(i)
        if self.counts[i] then return {GetText = function() return self.counts[i] end} end
    end
    return tip
end

-- The party map pin. No raw player count vectors or duplicate done ratios.
GameTooltip = tooltip()
local map = GameTooltip
ns:ShowTooltip({}, refresh())
assert(#map.lines == 6 and plain(map.lines[1]) == title and map.lines[2] == "Next for the party")
assert(map.lines[3] == "Warsong Scout Update" and map.counts[3] == "|cFF28FF282/2|r")
assert(map.lines[4] == "Warsong Runner Update" and plain(map.counts[4]) == "1/2")
assert(plain(map.lines[5]) == "   You need 1")
assert(map.lines[6] == "Warsong Outrider Update" and plain(map.counts[6]) == "0/2")

-- Questie tracker prior to the other player's first pickup.
local tip = tooltip()
QuestieTrackerQuestTooltip = tip
ns:ConnectMenus()
ns.members[2].quests[id].objectives[1].have = 0
refresh()
local shortcut = "|cFF808080(Quest can't be shared)|r"
local function paint(change)
    tip:SetText("|cFF00FF00[19] " .. title .. "|r")
    for index = 1, 3 do
        for _, m in ipairs(ns.members) do
            local o = m.quests[id].objectives[index]
            tip:AddLine("   |cFFEEEEEE" .. o.have .. "/1 " .. o.label .. "|r (|cFFFFFFFF" .. m.name .. "|r)")
        end
    end
    tip:AddLine(shortcut)
    if change then change() end
    local before = table.concat(tip.lines, "\n")
    tip:Show()
    modules.TrackerQuestTooltip.Show(owner)
    tip:Show()
    if change then assert(table.concat(tip.lines, "\n") == before, "unexpected rewrite or duplicate summary") end
end
paint()
assert(#tip.lines == 8 and tip.lines[8] == shortcut)
assert(plain(tip.lines[4]) == "   Mira Moss needs 1" and plain(tip.lines[6]) == "   You need 1")
assert(plain(tip.counts[3]) == "1/2" and plain(tip.counts[5]) == "1/2" and plain(tip.counts[7]) == "0/2")
paint(function() tip.lines[3] = tip.lines[3]:gsub("0/1", "1/1") end)
paint(function() tip.lines[3] = tip.lines[3]:gsub("Mira Moss", "Somebody Else") end)
paint(function() tip:AddLine("Additional addon text") end)
paint(function() tip.counts[4] = "Extra column" end)
paint(function()
    tip.lines[3] = "   |cFFEEEEEE" .. "Not on quest|r (|cFFFFFFFFAnother Player|r)"
    tip.counts[3] = "Annotation"
end)
function issecretvalue(text) return text == "private" end
paint(function() tip.lines[6] = "private" end)
paint(function() tip.native = {} end)
tip.native = nil
paint(function() tip.forbidden = true end)
tip.forbidden = false
paint(function() ns.settings.inline = false end)
ns.settings.inline = true
local doubleLine = tip.AddDoubleLine
paint(function() tip.AddDoubleLine = function() error("Unsupported by the host") end end)
tip.AddDoubleLine = doubleLine
paint()
assert(plain(tip.counts[3]) == "1/2")

-- WoW confirmed membership without confirming the teammate's quantities.
ns.members[2].quests[id] = {source = "membership", objectives = {}}
ns:ShowTooltip({}, refresh())
assert(map.lines[2] == "Your progress" and map.lines[3] == "Warsong Scout Update")
assert(plain(map.counts[3]) == "1/1" and plain(map.counts[4]) == "0/1" and plain(map.counts[5]) == "0/1")
assert(plain(map.lines[6]) == "   Mira Moss  ·  On quest  ·  No counts" and #map.lines == 6)

-- Events can be complete without an item or kill count.
local function event(done) return {{kind = "other", label = "Take Silverwing Outpost.", done = done}} end
member(1, "Me", event(true))
member(2, "Mira", event(false))
ns:ShowTooltip({}, refresh())
assert(plain(map.counts[3]) == "1/2 done" and plain(map.lines[4]):find("Mira ?", 1, true))
member(2, "Mira", event(true))
ns:ShowTooltip({}, refresh())
assert(map.counts[3] == "|cFF28FF282/2 done|r" and #map.lines == 3)
for _, m in ipairs(ns.members) do m.quests[id].ready = true end
ns:ShowTooltip({}, refresh())
assert(map.lines[2] == "Party ready to turn in" and #map.lines == 3)
ns.members[1].quests = {}
member(2, "Mira", {{kind = "other", label = "Explored", have = 3, need = 6}})
ns:ShowTooltip({}, refresh())
assert(plain(map.lines[2]) == "Mira" and plain(map.counts[3]) == "3/6")

-- Five players, including a late arrival and two tied for lowest credit.
local long = "Return to the outpost and collect the remaining reports"
for i, name in ipairs({"Me", "Mira", "Kai", "Rowan", "Ellen"}) do
    member(i, name, {{kind = "monster", label = "Chickens slain", have = ({5, 3, 3, 5, 4})[i], need = 5},
        {kind = "item", label = long, have = 1, need = 3}})
end
ns:ShowTooltip({}, refresh())
assert(map.lines[3] == "Chickens slain" and plain(map.counts[3]) == "3/5")
local behind = plain(map.lines[4])
assert(behind:find("Mira 3/5") and behind:find("Kai 3/5") and behind:find("Ellen 4/5"))
assert(not behind:find("You") and not behind:find("Rowan") and map.wrap[4])
assert(map.wrap[5] and plain(map.lines[5]) == "5/15   " .. long and #map.lines == 5)
ns.members[5].quests[id] = {source = "membership", objectives = {}}
ns:ShowTooltip({}, refresh())
assert(plain(map.counts[3]) == "3/5 *")
local text = plain(table.concat(map.lines, "\n"))
assert(text:find("4/12 %*") and text:find("Ellen  ·  On quest  ·  No counts", 1, true))
assert(not text:find("Ellen 0/") and text:find("only players with counts"))

-- Open the Maw. One person has finished, and the other four have the
-- same credit on all three objectives. Only the item adds up across them.
title = "Open the Maw"
local function maw(a, b, c)
    return {
        {kind = "monster", label = "Dragonmaw Saboteur slain", have = a, need = 2},
        {kind = "monster", label = "Dragonmaw Warder slain", have = b, need = 4},
        {kind = "item", label = "Dragonmaw Dispatch", have = c, need = 1},
    }
end
for i, name in ipairs({"Me", "Xarathos Dreadmoor", "Lactose Boss", "Dorandan Darkrage", "Zsin Derella"}) do
    member(i, name, i == 5 and maw(2, 4, 1) or maw(0, 0, 0))
end
ns.members[5].quests[id].ready = true
local function render()
    local row = refresh()
    ns:ShowTooltip({}, row)
    return plain(table.concat(map.lines, "\n")), row
end
local compact, row = render()
assert(#map.lines == 8 and map.lines[6] == "Still need all 3 objectives")
assert(plain(map.counts[3]) == "0/2" and plain(map.counts[4]) == "0/4")
assert(plain(map.counts[5]) == "0/1 each  ·  1/5")
assert(plain(map.lines[7]) == "   You,  Xarathos,  Lactose,  Dorandan")
assert(plain(map.lines[8]) == "   Zsin Derella  ·  Ready to turn in")
assert(row.players[2].name == "Xarathos Dreadmoor" and not compact:find("Dreadmoor"))
assert(row.main == row.objectives[2] and ns:PartyText(row, 1) == "|cFFC0C0C04 players still need kills|r")
assert(ns:PartyText(row, 2) == "|cFFFFFF004 players still need kills|r")
ns.settings.focus = false
assert(ns:PartyText(row, 1) == ns:PartyText(row, 2))
ns.settings.focus = true

-- A different counter or a different roster breaks the shared list.
member(2, "Xarathos Dreadmoor", maw(1, 0, 0))
local mixed = render()
assert(not mixed:find("Still need all", 1, true))
assert(mixed:find("You 0/2") and mixed:find("Xarathos 1/2") and mixed:find("Dorandan 0/2"))
member(2, "Xarathos Dreadmoor", maw(2, 0, 0))
member(3, "Lactose Boss", maw(0, 4, 1))
assert(not render():find("Still need all", 1, true))
assert(not plain(map.lines[4]):find("Xarathos") and plain(map.lines[6]):find("Xarathos"))

-- A shared first name (even with the ready player) and two names that
-- shorten to the same prefix must remain distinguishable.
member(2, "Zsin Frost", maw(0, 0, 0))
member(3, "ABCDEFGHIJX Ash", maw(0, 0, 0))
member(4, "ABCDEFGHIJY Oak", maw(0, 0, 0))
local same = render()
assert(same:find("Zsin Frost") and same:find("Zsin Derella") and same:find("ABCDEFGHIJX") and same:find("ABCDEFGHIJY"))
member(2, "Éléonôréäzz Dreadmoor", maw(1, 0, 0))
local unicode = render()
assert(unicode:find("Éléonôréä… 1/2", 1, true), unicode)
assert(not unicode:find("\n%s*%d+/"), "orphaned count")

-- Unknown or cached reports cannot establish a common party list.
member(2, "Mira Frost", maw(0, 0, 0))
ns.members[2].quests[id].source = "questie"
local partial = render()
assert(not partial:find("Still need all") and partial:find("Counts reported by Questie"))
ns.members[2].quests[id].source = nil
map.AddDoubleLine = nil
assert(render():find("Dragonmaw Dispatch   0/1 each  ·  1/5", 1, true))
print("Compact tracker and map tooltips passed")
