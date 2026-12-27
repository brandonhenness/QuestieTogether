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
    function tip:SetOwner(frame) self.owner, self.lines, self.counts, self.wrap = frame, {}, {}, {} end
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

-- Check the two columns separately. Each player's number belongs on the
-- same line, with no word wrapping or other names in the left column.
local function playerRow(tip, index, name, count)
    assert(plain(tip.lines[index]) == "   " .. name, tip.lines[index])
    assert(not tip.wrap[index] and plain(tip.counts[index]) == count, tip.counts[index])
end

-- The party map pin shows individual credit even for tied and finished goals.
GameTooltip = tooltip()
local map = GameTooltip
ns:ShowTooltip({}, refresh())
assert(#map.lines == 11 and plain(map.lines[1]) == title and map.lines[2] == "Next for the party")
assert(map.lines[3] == "Warsong Scout Update" and map.counts[3] == "|cFF28FF282/2|r")
playerRow(map, 4, "You", "1/1")
playerRow(map, 5, "Mira Moss", "1/1")
assert(map.lines[6] == "Warsong Runner Update" and plain(map.counts[6]) == "1/2")
playerRow(map, 7, "You", "0/1")
playerRow(map, 8, "Mira Moss", "1/1")
assert(map.lines[9] == "Warsong Outrider Update" and plain(map.counts[9]) == "0/2")
playerRow(map, 10, "You", "0/1")
playerRow(map, 11, "Mira Moss", "0/1")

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
assert(#tip.lines == 12 and tip.lines[12] == shortcut)
playerRow(tip, 5, "Mira Moss", "0/1")
playerRow(tip, 7, "You", "0/1")
assert(plain(tip.counts[3]) == "1/2" and plain(tip.counts[6]) == "1/2" and plain(tip.counts[9]) == "0/2")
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
assert(plain(map.counts[3]) == "1/2 done")
playerRow(map, 4, "You", "Done")
playerRow(map, 5, "Mira", "?")
member(2, "Mira", event(true))
ns:ShowTooltip({}, refresh())
assert(map.counts[3] == "|cFF28FF282/2 done|r" and #map.lines == 5)
playerRow(map, 5, "Mira", "Done")
for _, m in ipairs(ns.members) do m.quests[id].ready = true end
ns:ShowTooltip({}, refresh())
assert(map.lines[2] == "Party ready to turn in" and #map.lines == 5)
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
for i, name in ipairs({"You", "Mira", "Kai", "Rowan", "Ellen"}) do
    playerRow(map, 3 + i, name, ({"5/5", "3/5", "3/5", "5/5", "4/5"})[i])
    playerRow(map, 9 + i, name, "1/3")
end
assert(map.wrap[9] and plain(map.lines[9]) == "5/15   " .. long and #map.lines == 14)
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
local _, row = render()
assert(#map.lines == 21 and map.lines[2] == "Next for the party")
local function checkMaw()
    for j, total in ipairs({"0/2", "0/4", "1/5"}) do
        local header = 3 + (j - 1) * 6
        assert(plain(map.counts[header]) == total)
        for i, m in ipairs(ns.members) do
            local o = m.quests[id].objectives[j]
            playerRow(map, header + i, i == 1 and "You" or m.name, o.have .. "/" .. o.need)
            local hue = o.have == o.need and "|cFF28FF28" or "|cFFC0C0C0"
            assert(map.counts[header + i]:sub(1, 10) == hue)
        end
    end
    assert(plain(map.lines[21]) == "   Zsin Derella  ·  Ready to turn in")
end
checkMaw()

-- The suggestion applies to the quest. Both progress lines stay neutral,
-- even when the tracker hides the primary objective below a folded title.
local silver = "|cFFC0C0C04 players still need kills|r"
assert(row.main == row.objectives[2] and ns:PartyText(row, 1) == silver)
assert(ns:PartyText(row, 2) == silver and ns:PartyText(row) == silver)
assert(ns:PartyText(row, 3):find("|cFFC0C0C0Party total ", 1, true))
row.requested = "Mira"
assert(ns:PartyText(row, 2) == "|cFFFFFF00Mira asked to share|r|cFFC0C0C0  ·  |r" .. silver)
row.requested = nil
ns.settings.focus = false
assert(ns:PartyText(row, 1) == silver and ns:PartyText(row, 2) == silver)
ns.settings.focus = true

-- A player catching up, tied names and non-ASCII names keep their own cells.
member(2, "Xarathos Dreadmoor", maw(1, 0, 0))
render()
checkMaw()
member(2, "Zsin Frost", maw(2, 0, 0))
member(3, "Éléonôréäzz Dreadmoor", maw(0, 4, 0))
render()
checkMaw()

member(2, "Mira Frost", maw(0, 0, 0))
ns.members[2].quests[id].source = "questie"
assert(render():find("Counts reported by Questie"))
playerRow(map, 5, "Mira Frost", "0/2")
ns.members[2].quests[id].source = nil
map.AddDoubleLine = nil
render()
assert(plain(map.lines[15]) == "Dragonmaw Dispatch   1/5")
assert(plain(map.lines[16]) == "   0/1   You" and plain(map.lines[17]) == "   0/1   Mira Frost")
assert(plain(map.lines[20]) == "   1/1   Zsin Derella" and not map.wrap[20])

-- Rot and Regret is already turned in locally. The live peer snapshot
-- carries numbers only. Look up text without borrowing the viewer's counts.
do
    local rot, blame, blood = 93404, 93601, 93604
    local questNames = {[rot] = "Rot and Regret", [blame] = "Passing the Blame", [blood] = "Agamaggan's Blood"}
    local levels = {[rot] = 49, [blame] = 45, [blood] = 45}
    local parents = {[blame] = {rot}, [blood] = {blame}}
    C_QuestLog = {
        IsQuestFlaggedCompleted = function(i) return i == rot end,
        IsOnQuest = function(i) return i == blood end,
        IsRepeatableQuest = function() return false end,
    }
    QuestieLoader = {_modules = modules}
    Questie = {db = {profile = {enableTooltipsQuestLevel = true}}}
    modules.QuestieDB = {QueryQuestSingle = function(i, key)
        if key == "name" then return questNames[i] end
        if key == "preQuestSingle" then return parents[i] end
    end}
    modules.QuestieLib = {
        GetEffectiveQuestLevel = function(i) return levels[i] end,
        GetColoredQuestName = function(_, i, level)
            local dungeon = i == rot or i == blood
            local tag = level and ("[" .. levels[i] .. (dungeon and "D] " or "] ")) or ""
            return (i == rot and "|cFFFF8040" or "|cFFFFFF00") .. tag .. questNames[i] .. "|r"
        end,
        GetLoadedQuestObjectives = function(i)
            if i == rot then return {
                {type = "item", numRequired = 1, numFulfilled = 1, text = "1/1 Vial of Earth Song Water"},
                {type = "monster", numRequired = 1, numFulfilled = 1, text = "1/1 Woodwyrd extinguished"},
            } end
        end,
        GetFullObjectiveText = function(text) return (text:gsub("^1/1 ", "")) end,
    }
    assert(loadfile("QuestieAdapter.lua"))("QuestieTogether", ns)
    assert(loadfile("Priority.lua"))("QuestieTogether", ns)
    ns.members, ns.Priority.average, ns.Priority.size = {}, 46, 2
    local function onStep(i, name, step)
        member(i, name, {})
        ns.members[i].quests = {[step] = {title = questNames[step], objectives = step == rot and {
            {kind = "item", have = 0, need = 1}, {kind = "monster", have = 0, need = 1},
        } or {}}}
    end
    local shift, frame = false, {}
    function IsShiftKeyDown() return shift end
    map.AddDoubleLine = doubleLine
    local function show()
        ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter, "catchup")
        local row = ns.byID[rot]
        row.order, row.category, row.risk, row.questLevel = 1, 1, 1, 49
        row.distance, row.action = 551, "objective"
        ns:ShowTooltip(frame, row)
        return row
    end
    local function lines()
        local text = {}
        for i, line in ipairs(map.lines) do
            text[i] = plain(line) .. (map.counts[i] and (" | " .. plain(map.counts[i])) or "")
        end
        return table.concat(text, "\n")
    end
    onStep(1, "Me", blood)
    onStep(2, "Zsin Derella", rot)
    local row = show()
    local compact = lines()
    assert(map.lines[1] == "|cFFFF8040[49D] Rot and Regret|r" and map.lines[7]:find(map.lines[1], 1, true))
    assert(compact:find("You already turned this in.\nZsin Derella's progress", 1, true), compact)
    assert(compact:find("Vial of Earth Song Water | 0/1\nWoodwyrd extinguished | 0/1", 1, true))
    assert(compact:find("1. [49D] Rot and Regret | Zsin Derella", 1, true))
    assert(compact:find("2. [45] Passing the Blame\n", 1, true))
    assert(compact:find("3. [45D] Agamaggan's Blood | You", 1, true))
    assert(not compact:find("In progress") and not compact:find("joins") and not compact:find("Party average"))
    assert(not compact:find("yd") and compact:find("Shift for details"))
    shift = true
    ns:TooltipModifierChanged()
    assert(lines():find("Objective ~551 yd", 1, true) and lines():find("Party average 46"))
    shift = false
    ns:TooltipModifierChanged()
    assert(lines() == compact, "Shift release left extra lines")
    row.urgent, row.levelNote = true, "You need level 50 to accept this quest."
    ns:ShowTooltip(frame, row)
    assert(lines():find(row.levelNote, 1, true) and lines():find("2 min or less left") and not lines():find("551 yd"))
    Questie.db.profile.enableTooltipsQuestLevel = false
    show()
    assert(not lines():find("[49D]", 1, true) and not lines():find("[45", 1, true))
    Questie.db.profile.enableTooltipsQuestLevel = true

    -- A fifth player occupies the middle step. The route still reaches
    -- the player even if the first catch-up destination is intermediate.
    onStep(3, "Mira", rot)
    onStep(4, "Kai", rot)
    onStep(5, "Rowan", blame)
    show()
    local group = lines()
    assert(group:find("Rot and Regret | 3 teammates", 1, true) and not group:find("Zsin Derella"), group)
    assert(group:find("Passing the Blame | Rowan", 1, true) and group:find("Agamaggan's Blood | You", 1, true))
    shift = true
    ns:TooltipModifierChanged()
    assert(lines():find("Zsin Derella, Mira, Kai", 1, true) and lines():find("Party average 46"))
    shift = false
    ns:TooltipModifierChanged()
    assert(lines() == group)
    onStep(5, "Rowan", rot)
    show()
    assert(lines():find("Rot and Regret | 4 teammates", 1, true) and not lines():find("Rowan"))
    onStep(2, "Zsin Derella", blood)
    onStep(3, "Mira", blood)
    show()
    assert(lines():find("Agamaggan's Blood | You + 2 teammates", 1, true))
    assert(lines():find("Rot and Regret | 2 teammates", 1, true) and not lines():find("Rowan"))

    -- The path through Forlorn Gardens has side branches without a
    -- unique forward link. The hovered quest selects the correct route.
    local terms, necklace = 93606, 93609
    local route = {
        {92914, "Strange Pylons", 43}, {96010, "Fragments of the Pylons", 41},
        {96018, "Powering the Pylons", 43}, {93016, "A Brief History Lesson", 43},
        {93394, "Meeting the Magister", 43}, {93341, "Forlorn Gardens", 43},
        {93594, "Word of the Woods", 43}, {rot, questNames[rot], 49},
        {blame, questNames[blame], 45}, {blood, questNames[blood], 45},
        {terms, "Not on Squealing Terms", 45}, {necklace, "Forlorn Necklace", 45},
    }
    local successors = {}
    for i, step in ipairs(route) do
        local key = step[1]
        questNames[key], levels[key] = step[2], step[3]
        if i > 1 then parents[key] = {route[i - 1][1]} end
        if i ~= 5 and i ~= 6 and route[i + 1] then successors[key] = route[i + 1][1] end
    end
    modules.QuestieDB.GetNextQuestInChain = function(i) return successors[i] or 0 end
    C_QuestLog.IsOnQuest = function(i) return i == terms end
    ns.members = {}
    onStep(1, "Me", terms)
    onStep(2, "Zsin Derella", rot)
    local active = show()
    local short = lines()
    assert(short:find("7 earlier steps\n   8. [49D] Rot and Regret | Zsin Derella", 1, true), short)
    assert(short:find("11. [45] Not on Squealing Terms | You\n   12. [45] Forlorn Necklace\n", 1, true), short)
    assert(not short:find("Strange Pylons") and short:find("Shift for full chain", 1, true))
    assert(not ns.byID[necklace] and #ns.rows == 2 and #active.chain.steps == 3 and active.nextID == terms)
    shift = true
    ns:TooltipModifierChanged()
    local full = lines()
    local position = 1
    for i, step in ipairs(route) do
        local tag = (step[1] == rot or step[1] == blood) and "D" or ""
        local label = "   " .. i .. ". [" .. step[3] .. tag .. "] " .. step[2]
        local first, last = full:find(label, position, true)
        assert(first and not full:find(label, last + 1, true), full)
        position = last + 1
    end
    assert(not full:find("earlier steps") and full:find("Party average 46", 1, true))
    assert(#active.chain.steps == 3 and #ns.rows == 2 and not ns.byID[92914])
    shift = false
    ns:TooltipModifierChanged()
    assert(lines() == short)

    -- Changes of party position only move names, never the step numbers.
    onStep(1, "Me", blood)
    C_QuestLog.IsOnQuest = function(i) return i == blood end
    show()
    assert(lines():find("10. [45D] Agamaggan's Blood | You\n   11. [45] Not on Squealing Terms\n   12. [45] Forlorn Necklace", 1, true))
    onStep(3, "Rowan", 93341)
    show()
    assert(lines():find("5 earlier steps\n   6. [43] Forlorn Gardens | Rowan", 1, true), lines())
    assert(lines():find("8. [49D] Rot and Regret | Zsin Derella", 1, true))

    -- The full-chain hint is independent of ranking details.
    ns.byID[rot].order = nil
    ns:ShowTooltip(frame, ns.byID[rot])
    assert(lines():find("Shift for full chain", 1, true))
    map:SetOwner({})
    map:SetText("Another tooltip")
    shift = true
    ns:TooltipModifierChanged()
    assert(lines() == "Another tooltip")

    -- Reverse the two players. The earlier quest now belongs to the
    -- viewer, on both party badges and the native quest log tooltip.
    shift, ns.members = false, {}
    C_QuestLog.IsQuestFlaggedCompleted = function() return false end
    C_QuestLog.IsOnQuest = function(i) return i == rot end
    onStep(1, "Me", rot)
    onStep(2, "Zsin Derella", terms)
    local behind = show()
    local mine = lines()
    local function checkPositions(text)
        assert(text:find("8. [49D] Rot and Regret | You\n", 1, true), text)
        assert(text:find("11. [45] Not on Squealing Terms | Zsin Derella\n", 1, true), text)
    end
    checkPositions(mine)
    assert(mine:find("Your progress") and not mine:find("You already turned this in"))
    assert(mine:find("7 earlier steps") and mine:find("Shift for full chain"))
    shift = true
    ns:TooltipModifierChanged()
    checkPositions(lines())
    assert(lines():find("1. [43] Strange Pylons", 1, true) and not lines():find("earlier steps"))
    shift = false
    ns:TooltipModifierChanged()
    assert(lines() == mine)
    map:SetText(questNames[rot])
    ns.AddPartySummary(map, behind)
    checkPositions(lines())
end
print("Aligned tracker and map tooltip player rows passed")
