-- Exercise the actual DaylightUI Quests module, its hook API and its stack.
package.path = "tests/?.lua;" .. package.path
local stub, world = require("stub"), require("questworld")
-- WoW forwards arguments through xpcall. Vanilla Lua 5.1 drops them.
local protected = xpcall
function xpcall(fn, handler, ...)
    local args, n = {...}, select("#", ...)
    return protected(function() return fn(unpack(args, 1, n)) end, handler)
end

local setup = world.world({map = true, zone = "Elwynn Forest", partySize = 1, quests = {
    world.quest(1, "Kobold Candles", {zone = "Elwynn Forest"}),
    world.quest(2, "A Personal Errand", {zone = "Elwynn Forest"}),
    world.quest(3, "Westfall Stew", {zone = "Westfall", watched = false}),
    world.quest(4, "A Distant Goal", {zone = "Westfall"}),
}})
stub.Load({quests = true, before = function()
    if not (stub.realMethods and stub.realMethods.SetMovable) then stub.realMethods = nil end
    setup()
end})
world.ShowLog(true)
stub.RunTimers()
assert(not stub.errors[1], stub.errors[1])
local host = assert(stub.quests.Journal)
local list = assert(host.frame.list)

-- Simulate party data arriving after the player already opened the map.
local ns = {active = true, settings = {partySection = true, inline = true}, session = {}, byID = {}, rows = {
    {id = 1, mine = true, shared = true},
    {id = 3, mine = true, shared = true},
    {id = 4, mine = true, shared = true, outOfArea = true},
    {id = 5, title = "Help Mira", turnedIn = true, players = {{state = "Already turned in", turnedIn = true}}},
}}
for _, row in ipairs(ns.rows) do ns.byID[row.id] = row end
assert(loadfile(QuestieTogetherRoot .. "/UI.lua"))("QuestieTogether", ns)
local lib = {GetEffectiveQuestLevel = function(id) if id == 5 then return 20 end end}
function ns:Module(name) if name == "QuestieLib" then return lib end end
function ns:PartyText() return "Mira needs 2 more" end
function ns:SampleText(row) return self:PartyText(row) end
function ns:Open(id) self.opened = id end
assert(loadfile(QuestieTogetherRoot .. "/PartyFocus.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/DaylightJournal.lua"))("QuestieTogether", ns)

-- The tracker can have an independently folded source zone and fewer
-- watched quests than the log. Exercise actual Daylight buttons and redraws.
local Tr = stub.quests.Tracker
function ns:CatchupText() end
function ns:IsPriority() return false end
assert(loadfile(QuestieTogetherRoot .. "/Daylight.lua"))("QuestieTogether", ns)
Tr.Folds()["zone:Elwynn Forest"] = true
assert(ns.Daylight:Refresh(ns.rows, ns.byID) == "DaylightUI tracker")
stub.RunTimers()
local header = assert(Tr.frames["section:qtg:party"])
assert(header.block.count == "2" and header.block.y < Tr.frames["quest:1"].block.y)
local peer = assert(Tr.frames["qtg:5"])
assert(peer.block.lines[2].text == "Mira needs 2 more" and not Tr.frames["quest:5"])
-- The real painter should use level difficulty, even with no nearby sort,
-- then honor a custom single title color without granting local controls.
local function checkTitle(expected)
    local r, g, b = peer.lines.title.label:GetTextColor()
    assert(r == expected[1] and g == expected[2] and b == expected[3], "Wrong DaylightUI party title color")
    assert(not peer.ring:IsShown() and not peer.ready:IsShown() and not peer.failed:IsShown())
    assert(not peer.block.quest.id and not peer.block.quest.state)
end
local painter, look = stub.quests.Rows, stub.quests.Rows.look
local function checkDifficulty()
    local diff = DaylightUI.Npc.Data.QuestColor(nil, 20)
    checkTitle({stub.quests.Look.TitleColor(look, {diff = diff})})
end
checkDifficulty()
local mode, custom = look.c.titleMode, look.c.title
look.c.titleMode, look.c.title = "one", {.12, .23, .54}
painter.Paint(peer, peer.block, look, {})
checkTitle(look.c.title)
look.c.titleMode, look.c.title = mode, custom
painter.Paint(peer, peer.block, look, {})
checkDifficulty()
-- Leveling changes the difficulty from red to orange with identical text.
local red = peer.block.quest.diff
world.state.playerLevel = 17
ns.Daylight:Refresh(ns.rows, ns.byID)
stub.RunTimers()
assert(peer.block.quest.diff[2] ~= red[2])
checkDifficulty()
-- A peer can pass a watched goal. Renumbering for untracked quests must
-- not force another host paint when both visible positions stay put.
local function order(ids)
    local sorted = {}
    for i, id in ipairs(ids) do
        sorted[i] = ns.byID[id]
        sorted[i].order = i
    end
    ns.Daylight:Refresh(sorted, ns.byID)
    stub.RunTimers()
    assert(not stub.errors[1], stub.errors[1])
end
assert(peer.block.y > Tr.frames["quest:1"].block.y)
order({5, 1, 3, 4})
assert(peer.block.y < Tr.frames["quest:1"].block.y)
local unchanged = peer.block
order({3, 5, 4, 1})
assert(unchanged == peer.block)
order({1, 3, 4, 5})
assert(peer.block.y > Tr.frames["quest:1"].block.y)
peer:Click()
assert(ns.opened == 5)
ns.opened = nil
assert(not Tr.frames["quest:2"] and not Tr.frames["quest:3"])
assert(ns.Daylight:Exclusion(3) == "Untracked in DaylightUI" and not ns.Daylight:Exclusion(1))
assert(Tr.frames["zone:Elwynn Forest"].block.folded and Tr.frames["quest:4"])
header:Click()
stub.RunTimers()
assert(not Tr.frames["quest:1"] and not Tr.frames["qtg:5"] and ns.Daylight:Status():find("folded"))
assert(ns.Daylight:Exclusion(1):find("folded"))
header:Click()
stub.RunTimers()
assert(Tr.frames["quest:1"] and Tr.frames["qtg:5"] and not Tr.frames["quest:2"])
assert(not stub.errors[1],stub.errors[1])

local function expect(order)
    stub.RunTimers()
    -- Let the native opening and zone-fold animations reach their final anchors.
    for _ = 1, 30 do
        local lift, glide = DaylightUI.Win.Feel.Driver(), DaylightUI.Motion.Driver()
        if lift then stub.RunOnUpdate(lift, 1/30) end
        if glide then stub.RunOnUpdate(glide, 1/30) end
    end
    assert(not stub.errors[1], stub.errors[1])
    local keys, bottom = {}, 0
    for i, piece in ipairs(list.stack.pieces) do
        keys[i] = piece.stackKey
        assert(piece:IsShown() and piece.stackY >= bottom, "Overlapping or hidden " .. keys[i])
        assert(select(5, piece:GetPoint(1)) == -piece.stackY, "Misplaced " .. keys[i])
        bottom = piece.stackY + piece:GetHeight()
    end
    assert(list.stack.height == bottom, "The scroll range must include the last quest")
    local actual = table.concat(keys, ", ")
    assert(actual == order, "Expected " .. order .. ", got " .. actual)
    assert(list.count:GetText() == "4/25", "Only accepted quests count towards the log limit")
    return list.stack.pieces
end

local regular = "zone:Elwynn Forest, quest:1, quest:2, zone:Westfall, quest:3, quest:4"
local remaining = "zone:Elwynn Forest, quest:2, zone:Westfall, quest:4"
local grouped = "zone:Party quests, quest:1, quest:3, qtg:5, " .. remaining
expect(regular)
ns.DaylightJournal:Refresh()
local pieces = expect(grouped)
assert(pieces[1].zone == "Party quests" and pieces[2].quest.id == 1 and pieces[3].quest.id == 3)
assert(not pieces[4].quest and not pieces[4].zone)
pieces[4]:Click()
assert(ns.opened == 5)

-- Native clicks still track an unwatched quest, open details and fold the group.
world.state.shift = true
pieces[3]:Click()
world.state.shift = nil
assert(world.Calls("track")[1] == 3)
stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 3, true)
pieces = expect(grouped)
assert(Tr.frames["quest:3"] and not ns.Daylight:Exclusion(3))
pieces[2]:Click()
assert(host.S.page == "quest" and host.S.quest == 1)
host.frame.quest.stack.pieces[1]:Click()
pieces = expect(grouped)
pieces[1]:Click()
pieces = expect("zone:Party quests, " .. remaining)
assert(pieces[1].count:GetText() == "3")
pieces[1]:Click()
expect(grouped)

-- If only the teammate's quest is relevant nearby it must still lead the list.
ns.byID[1].outOfArea, ns.byID[3].outOfArea = true, true
ns.DaylightJournal:Refresh()
expect("section:Party quests, qtg:5, " .. regular)

ns.active, ns.rows, ns.byID = false, {}, {}
ns.Daylight:Hide()
ns.DaylightJournal:Refresh()
expect(regular)
assert(not Tr.frames["section:qtg:party"] and not Tr.frames["quest:1"])
assert(Tr.frames["zone:Elwynn Forest"].block.folded)
print("DaylightUI native journal grouping, quest actions, fold and cleanup passed")
