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
local ns = {active = true, preview = false, settings = {partySection = true, inline = true}, session = {}, byID = {}, rows = {
    {id = 1, mine = true, shared = true},
    {id = 3, mine = true, shared = true},
    {id = 4, mine = true, shared = true, outOfArea = true},
    {id = 5, title = "Help Mira", turnedIn = true, players = {{state = "Already turned in", turnedIn = true}}},
}}
for _, row in ipairs(ns.rows) do ns.byID[row.id] = row end
assert(loadfile(QuestieTogetherRoot .. "/UI.lua"))("QuestieTogether", ns)
local partyText = ns.PartyText
local lib = {GetEffectiveQuestLevel = function(id) if id == 5 then return 20 end end}
function ns:Module(name) if name == "QuestieLib" then return lib end end
function ns:PartyText() return "Mira needs 2 more" end
function ns:SampleText(row) return self:PartyText(row) end
function ns:Open(id, anchor) self.opened, self.anchor = id, anchor end
function ns:RequestRefresh() self.refreshes = (self.refreshes or 0) + 1 end
assert(loadfile(QuestieTogetherRoot .. "/PinButton.lua"))("QuestieTogether", ns)
local controls = {}
local attach = ns.PinButton.Attach
function ns.PinButton:Attach(host, ...)
    local button = attach(self, host, ...)
    controls[host] = button
    return button
end
local function pinFor(f)
    for holder, button in pairs(controls) do
        if (holder == f or holder:GetParent() == f) and button:IsShown() and button.id then return button end
    end
end
assert(loadfile(QuestieTogetherRoot .. "/PartyFocus.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/BlizzardPins.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/Spoken.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/MapLog.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/DaylightJournal.lua"))("QuestieTogether", ns)
-- Only the first accepted quest has a working objective on this map.
function ns.BlizzardPins:CanMark(row) return ns.active and row and row.id == 1 and row.shared end
function ns.BlizzardPins:CanMarkTurnIn(row, ready) return row.shared and ready end

-- The tracker can have an independently folded source zone and fewer
-- watched quests than the log. Exercise actual Daylight buttons and redraws.
local Tr = stub.quests.Tracker
local beforeJoin = Tr.lastSnap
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
local mine = Tr.frames["quest:1"]
-- The real tracker painter must preserve the green party total in both
-- Daylight releases, including on a row with no personal objectives.
do
    local original, row = ns.PartyText, ns.byID[1]
    local o = {index = 1, kind = "item", need = 30, reporting = 3}
    row.main, row.players, row.holders, row.partial = o, {{}, {}, {}, {}, {}}, 5, true
    function ns:PartyText(r, ...)
        if r == row then return partyText(self, r, ...) end
        return original(self, r, ...)
    end
    local function progress(have)
        o.have, o.count, o.countComplete = have, have .. "/30", have == 30
        ns.Daylight:Refresh(ns.rows, ns.byID)
        stub.RunTimers()
        local label = mine.lines["qtg:party:main"].label
        return label:GetText()
    end
    assert(progress(29) == "3 players  29/30 *")
    assert(progress(30) == "3 players  |cFF28FF2830/30|r *")
    assert(progress(28) == "3 players  28/30 *")
    ns.PartyText = original
    row.main, row.players, row.holders, row.partial = nil, nil, nil, nil
    ns.Daylight:Refresh(ns.rows, ns.byID)
    stub.RunTimers()
end
local minePin, peerPin = assert(pinFor(mine)), assert(pinFor(peer))
assert(minePin.id == 1 and peerPin.id == 5 and not pinFor(Tr.frames["quest:4"]))
assert(minePin:GetWidth() == 15 and peerPin:GetWidth() == 15)
assert(peer.lines.title.label:GetWidth() == peer.block.qtgRoom)
if stub.quests.Layout.SlotsRoom then
    assert(minePin:GetParent() == mine.lines.title.slots["QuestieTogether:partyPin"])
    -- A cached read (for example during a zone drag) can predate both
    -- the party and its slot registration. Paint it, then a current read.
    local current = mine.block
    local blocks = stub.quests.Layout.Build(beforeJoin, Tr.Options(), Tr.Measure)
    for _, b in ipairs(blocks) do
        if b.key == current.key then stub.quests.Rows.Paint(mine, b, stub.quests.Rows.look, {}) end
    end
    local fallback = assert(pinFor(mine), "A cached quest lost its party pin")
    assert(fallback:GetParent() == mine and fallback.id == 1 and not minePin.id)
    stub.quests.Rows.Paint(mine, current, stub.quests.Rows.look, {})
    assert(pinFor(mine) == minePin and not fallback.id and not fallback:IsShown())
else
    assert(minePin:GetParent() == mine and mine.lines.title.label:GetWidth() == mine.block.qtgRoom)
end
peerPin:Click()
assert(ns.pins[5] and not ns.opened and not world.Calls("track")[1])
peerPin:Click()
assert(not next(ns.pins) and ns.refreshes == 2)
-- A remote pin can land on the first row without changing quest order.
ns.pins = {[1] = true, [5] = true}
ns.Daylight:Refresh(ns.rows, ns.byID)
stub.RunTimers()
assert(minePin.icon:GetTexCoord() == .5 and peerPin.icon:GetTexCoord() == .5)
ns.pins = {[1] = true}
ns.Daylight:Refresh(ns.rows, ns.byID)
stub.RunTimers()
assert(minePin.icon:GetTexCoord() == .5 and peerPin.icon:GetTexCoord() == 0)
ns.pins = {}
ns.Daylight:Refresh(ns.rows, ns.byID)
stub.RunTimers()
assert(minePin.icon:GetTexCoord() == 0)
ns.session = {}
ns.Daylight:Refresh(ns.rows, ns.byID)
stub.RunTimers()
assert(minePin.session == ns.session and peerPin.session == ns.session)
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
assert(not minePin.id and not peerPin.id, "A released tracker row kept its pin")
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
local grouped = "zone:Party quests, qtg:1, qtg:3, qtg:5, " .. regular
expect(regular)
ns.DaylightJournal:Refresh()
local pieces = expect(grouped)
assert(pieces[1].zone == "Party quests" and pieces[2].quest.id == 1 and pieces[3].quest.id == 3)
assert(pieces[2].quest == pieces[6].quest and pieces[3].quest == pieces[9].quest)
-- Daylight reads the live hand-in flag before QT gets the next party log.
-- The summary and zone use round blue question marks and return to the
-- party symbol on reuse.
do
    local oldReady = C_QuestLog.ReadyForTurnIn
    function C_QuestLog.ReadyForTurnIn(id) return id == 1 end
    assert(not C_QuestLog.IsComplete(1))
    ns.byID[5].ready = true
    host.Refresh(false)
    pieces = expect(grouped)
    assert(pieces[2].quest.state == "ready" and pieces[6].qtgControls:IsVisible())
    local turnIn = "UI-QuestIcon-TurnIn-Normal"
    for _, i in ipairs({2, 4, 6}) do
        local button = pieces[i].qtgControls.focus
        local icon, disc = button.icon, button.disc
        assert(icon:GetAtlas() == turnIn and icon.__desaturated)
        assert(disc:GetAtlas() == "UI-QuestPoi-QuestNumber" and disc.__desaturated)
        assert(icon:GetScale() == 18/24 and disc:GetScale() == 18/24)
        assert(icon:GetPoint(1) == "CENTER" and disc:GetPoint(1) == "CENTER")
        local r, g, b = icon:GetVertexColor()
        assert(r == .38 and g == .79 and b == 1)
    end
    local extra = pieces[4].qtgControls.focus
    extra:Click()
    assert(extra.icon:GetAtlas() == turnIn and not extra.icon.__desaturated)
    assert(extra.disc:GetAtlas() == "UI-QuestPoi-QuestNumber-SuperTracked" and not extra.disc.__desaturated)
    assert(extra.qtgGlow:GetAtlas() == "UI-QuestPoi-OuterGlow" and extra.qtgGlow:IsShown())
    assert(extra.qtgGlow:GetScale() == 18/24)
    extra:Click()
    assert(extra.icon:GetAtlas() == turnIn and extra.icon.__desaturated and not extra.qtgGlow:IsShown())
    C_QuestLog.ReadyForTurnIn, ns.byID[5].ready = oldReady, nil
    host.Refresh(false)
    pieces = expect(grouped)
    assert(pieces[6].qtgControls:IsVisible())
    for _, i in ipairs({2, 4, 6}) do
        local icon = pieces[i].qtgControls.focus.icon
        assert(icon:GetTexture():find("ObjectMarkers.tga", 1, true) and icon:GetTexCoord() == .5)
        assert(icon:GetScale() == 1 and not pieces[i].qtgControls.focus.disc:IsShown())
    end
end
do
    local icon = CreateFrame("Button", nil, UIParent)
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    assert(ns.DaylightJournal:OpenMapMenu(1, icon))
    assert(DaylightUI.Widgets.menuOwner == icon and not ns.opened, "Map icon missed the regular zone menu")
    DaylightUI.Widgets.CloseMenu()
end
assert(not pieces[4].quest and not pieces[4].zone)
local journalMine, journalPeer = assert(pinFor(pieces[2])), assert(pinFor(pieces[4]))
assert(journalMine.id == 1 and pinFor(pieces[3]).id == 3 and journalPeer.id == 5)
assert(not pinFor(pieces[6]) and select(4, pieces[2].prog:GetPoint(1)) == -23)
do
    local summary, zone, extra = pieces[2].qtgControls, pieces[6].qtgControls, pieces[4].qtgControls
    assert(summary.detail:GetText() == "Mira needs 2 more" and summary.watch.check:IsShown())
    assert(not pieces[3].qtgControls.watch.check:IsShown() and not extra.watch)
    assert(zone.zone and not (zone.watch and zone.watch:IsShown()) and pieces[2]:GetHeight() > pieces[6]:GetHeight())
    local lit
    local peerRow = pieces[4]
    function peerRow:LockHighlight() lit = self.qtgID end
    function peerRow:UnlockHighlight() lit = nil end
    ns.DaylightJournal:MapHover(1)
    ns.DaylightJournal:MapHover(5)
    host.FillList(false)
    pieces = expect(grouped)
    assert(lit == 5 and pieces[4] == peerRow)
    ns.DaylightJournal:MapHover(nil)
    assert(not lit)
    local tracked, teammate = Tr.frames["quest:1"], Tr.frames["qtg:5"]
    assert(tracked.qtgBadge.id == 1 and not tracked.ring:IsShown() and teammate.qtgBadge.id == 5)
    assert(not Tr.frames["quest:4"].qtgBadge or not Tr.frames["quest:4"].qtgBadge:IsShown())
    local function checkFocus(on)
        ns.Daylight:Refresh(ns.rows, ns.byID)
        pieces = expect(grouped)
        for _, badge in ipairs({tracked.qtgBadge, summary.focus, zone.focus}) do
            assert(badge:IsVisible() and not badge.icon.__desaturated)
            assert(badge.icon:GetScale() == 1)
            if on then
                assert(badge.icon:GetTexture():find("PartyFocus.tga", 1, true) and badge.icon:GetTexCoord() == 0)
                assert(badge.disc:GetAtlas() == "UI-QuestPoi-QuestNumber-SuperTracked" and not badge.disc.__desaturated)
                assert(badge.qtgGlow:GetAtlas() == "UI-QuestPoi-OuterGlow")
                for _, tex in ipairs({badge.disc, badge.qtgGlow}) do
                    assert(tex:GetPoint(1) == "CENTER" and tex:GetScale() == math.min(1, badge:GetWidth()/24))
                end
            else
                assert(badge.icon:GetTexture():find("ObjectMarkers.tga", 1, true) and badge.icon:GetTexCoord() == .5)
            end
            assert((badge.disc and badge.disc:IsShown() or false) == on)
            assert((badge.qtgGlow and badge.qtgGlow:IsShown() or false) == on)
            assert(badge.qtgChevrons[1]:IsShown() == on)
        end
        assert(not next(ns.pins) and summary.id == 1 and not extra.focus.icon.__desaturated)
    end
    ns.byID[1].chain = {index = 1}
    summary.focus:Click()
    checkFocus(true)
    ns.byID[1].chain = nil
    zone.focus:Click()
    checkFocus(false)
    extra.focus:Click()
    assert(extra.focus.qtgGlow:IsShown() and world.state.focus == 0)
    extra.focus:Click()
    assert(not extra.focus.qtgGlow:IsShown() and world.state.focus == 0)
    pieces[2]:Click("RightButton")
    assert(ns.opened == 1 and not ns.anchor and host.S.page == "list")
    extra.focus:Click("RightButton")
    assert(ns.opened == 5 and not ns.anchor)
    ns.opened = nil

    local accepted = pieces[2]
    accepted:GetScript("OnMouseDown")(accepted, "RightButton")
    ns.byID[1].outOfArea = true
    ns.DaylightJournal:Refresh()
    pieces = expect("zone:Party quests, qtg:3, qtg:5, " .. regular)
    assert(accepted == pieces[2] and accepted.quest.id == 3)
    accepted:GetScript("OnMouseUp")(accepted, "RightButton")
    accepted:Click("RightButton")
    assert(not ns.opened, "The party menu opened for a different quest")
    ns.byID[1].outOfArea = nil
    ns.DaylightJournal:Refresh()
    pieces = expect(grouped)

    -- Recycle the same peer button while a click is still in progress.
    local old = pieces[4]
    old:GetScript("OnMouseDown")(old, "LeftButton")
    extra.focus:GetScript("OnMouseDown")(extra.focus, "LeftButton")
    local replacement = {id = 6, title = "Another goal", players = {{state = "Not in log"}}}
    ns.byID[6], ns.rows[4] = replacement, replacement
    ns.DaylightJournal:Refresh()
    pieces = expect("zone:Party quests, qtg:1, qtg:3, qtg:6, " .. regular)
    assert(pieces[4] == old and extra.id == 6)
    old:Click()
    extra.focus:Click("RightButton")
    assert(not ns.opened)
    ns.rows[4], ns.byID[6] = ns.byID[5], nil
    ns.DaylightJournal:Refresh()
    pieces = expect(grouped)
end
do
    -- Daylight normally places a level before the title, but when both
    -- toggles are off it reanchors the title directly on every press.
    local db = DaylightUI:GetModule("Quests").db
    local height = db.journalRowHeight
    db.journalLevels, db.journalDots, db.journalRowHeight = false, false, 18
    host.FillList(false)
    pieces = expect(grouped)
    for _, b in ipairs({pieces[2], pieces[6]}) do
        assert(not b.leveled and not b.dot:IsShown() and not b.level:IsShown())
        for _, event in ipairs({"OnMouseDown", "OnMouseUp"}) do
            b:GetScript(event)(b, "LeftButton")
            local point, _, _, x = b.title:GetPoint(2)
            assert(point == "LEFT" and x >= b.qtgControls.focus:GetWidth())
        end
    end
    db.journalLevels, db.journalDots, db.journalRowHeight = true, true, height
    host.FillList(false)
    pieces = expect(grouped)
    -- Voice packs can finish loading while the journal is open. Exercise
    -- QT's real Spoken adapter and callback without playing audio.
    local callbacks, voiced, played = {}, {}, nil
    local overlay = {}
    Spoken = {RegisterCallback = function(_, name, fn) callbacks[name] = fn end}
    VoiceOver = {AddonFolder = "Spoken_Quests", QuestOverlayUI = overlay, Enums = {SoundEvent = {QuestAccept = 1}},
        DataModules = {PrepareSound = function(_, d) return voiced[d.questID] end}}
    function overlay:ShowsQuestLogButtons() return true end
    function overlay:MakePlayButton(parent) return CreateFrame("Button", nil, parent) end
    function overlay:BindPlayButton(play, id)
        play:SetScript("OnClick", function() played = id end)
    end
    function overlay:SetPlayButtonState() end
    stub.FireEvent("ADDON_LOADED", "Spoken_Quests")
    stub.RunTimers()
    voiced[1], voiced[5] = true, true
    callbacks.VOICE_PACKS_LOADED()
    pieces = expect(grouped)
    local play, other = pieces[2].qtgControls.play, pieces[4].qtgControls.play
    assert(play:IsVisible() and other:IsVisible() and not pieces[3].qtgControls.play)
    assert(select(4, pieces[2].prog:GetPoint(1)) == -40)
    play:Click()
    assert(played == 1 and not ns.opened)
    other:Click()
    assert(played == 5 and not ns.opened)
    voiced = {}
    callbacks.PLAY_BUTTONS_SWITCHED("quest-log")
    pieces = expect(grouped)
    assert(not play:IsShown() and not other:IsShown() and select(4, pieces[2].prog:GetPoint(1)) == -23)
    Spoken, VoiceOver = nil, nil
end
journalMine:Click()
assert(ns.pins[1] and not ns.opened and host.S.page == "list")
journalPeer:Click()
assert(ns.pins[1] and ns.pins[5] and not ns.opened and not world.Calls("track")[1])
ns.DaylightJournal:Refresh()
pieces = expect("zone:Party quests, qtg:1, qtg:5, qtg:3, " .. regular)
assert(pinFor(pieces[2]).icon:GetTexCoord() == .5 and pinFor(pieces[3]).icon:GetTexCoord() == .5)
-- Close the map, receive a different set of pins, then reopen. An
-- untracked local quest can be pinned without giving it a watch.
world.ShowLog(false)
ns.pins = {[3] = true, [5] = true}
ns.DaylightJournal:Refresh()
world.ShowLog(true)
pieces = expect("zone:Party quests, qtg:3, qtg:5, qtg:1, " .. regular)
assert(pinFor(pieces[2]).icon:GetTexCoord() == .5 and not pieces[2].qtgControls.watch.check:IsShown())
assert(not Tr.frames["quest:3"] and not world.Calls("track")[1])
ns.pins = {[1] = true, [5] = true}
ns.DaylightJournal:Refresh()
pieces = expect("zone:Party quests, qtg:1, qtg:5, qtg:3, " .. regular)
pinFor(pieces[2]):Click()
ns.DaylightJournal:Refresh()
pieces = expect("zone:Party quests, qtg:5, qtg:1, qtg:3, " .. regular)
pinFor(pieces[4]):Click()
assert(ns.pins[3] and ns.pins[5] and not ns.pins[1])
ns.DaylightJournal:Refresh()
pieces = expect("zone:Party quests, qtg:3, qtg:5, qtg:1, " .. regular)
pinFor(pieces[3]):Click()
ns.DaylightJournal:Refresh()
pieces = expect("zone:Party quests, qtg:3, qtg:1, qtg:5, " .. regular)
pinFor(pieces[2]):Click()
assert(not next(ns.pins))
ns.DaylightJournal:Refresh()
pieces = expect(grouped)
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
assert(pieces[3].qtgControls.watch.check:IsShown() and pieces[9].dot:IsShown())
pieces[3].qtgControls.watch:Click()
stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 3, false)
pieces = expect(grouped)
assert(not pieces[3].qtgControls.watch.check:IsShown() and not pieces[9].dot:IsShown() and not Tr.frames["quest:3"])
pieces[3].qtgControls.watch:Click()
stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 3, true)
pieces = expect(grouped)
assert(pieces[9].dot:IsShown() and Tr.frames["quest:3"].qtgBadge.id == 3)
pieces[2]:Click()
assert(host.S.page == "quest" and host.S.quest == 1)
host.frame.quest.stack.pieces[1]:Click()
pieces = expect(grouped)
pieces[1]:Click()
pieces = expect("zone:Party quests, " .. regular)
assert(pieces[1].count:GetText() == "3")
assert(not journalPeer.id and not journalMine.id, "A folded journal leaked its pins")
pieces[1]:Click()
expect(grouped)

-- If only the teammate's quest is relevant nearby it must still lead the list.
ns.byID[1].outOfArea, ns.byID[3].outOfArea = true, true
ns.DaylightJournal:Refresh()
expect("section:Party quests, qtg:5, " .. regular)

-- The owner's local quest belongs beside the teammate's quest even
-- when its original zone is folded. Retain the native tracker button.
local own = {id = 2, mine = true, localQuest = true}
ns.byID[2], ns.rows[#ns.rows + 1] = own, own
ns.Daylight:Refresh(ns.rows, ns.byID)
ns.DaylightJournal:Refresh()
expect("zone:Party quests, qtg:2, qtg:5, " .. regular)
assert(Tr.frames["section:qtg:party"].block.count == "2" and Tr.frames["quest:2"])
assert(not Tr.frames["qtg:2"] and not own.shared)

-- Every quest in the current zone qualifies. Preserve both zone actions
-- and native search results, including after an unchanged log refresh.
ns.byID[1].outOfArea = false
ns.DaylightJournal:Refresh()
local allLocal = "zone:Party quests, qtg:1, qtg:2, qtg:5, " .. regular
pieces = expect(allLocal)
pieces[5]:Click()
pieces = expect("zone:Party quests, qtg:1, qtg:2, qtg:5, zone:Elwynn Forest, zone:Westfall, quest:3, quest:4")
assert(pieces[5].count:GetText() == "2")
host.Refresh(false, true)
host.S.query = "Kobold"
host.FillList(false)
pieces = expect("zone:Elwynn Forest, quest:1")
assert(not pinFor(pieces[2]))
host.S.query = ""
host.FillList(false)
list.stack.pieces[5]:Click()
expect(allLocal)
host.TrackZone("Elwynn Forest", false)
pieces = expect(allLocal)
local removed = world.Calls("untrack")
assert(#removed == 3 and removed[1] == 3 and removed[2] == 1 and removed[3] == 2)
assert(not pieces[2].quest.watched and not pieces[3].quest.watched)
world.state.shift = true
pieces[6]:Click()
world.state.shift = nil
pieces = expect(allLocal)
assert(pieces[2].quest.watched and pieces[6].quest.watched)
host.TrackZone("Elwynn Forest", true)
pieces = expect(allLocal)
assert(pieces[3].quest.watched and pieces[7].quest.watched)

-- A combat-time native repaint drops the decorations. The queued
-- out-of-combat pass should restore them even without another log event.
stub.EnterCombat()
ns.pins = {[5] = true}
host.FillList(false)
ns.DaylightJournal:Refresh()
stub.LeaveCombat()
pieces = expect("zone:Party quests, qtg:5, qtg:1, qtg:2, " .. regular)
assert(pinFor(pieces[2]).icon:GetTexCoord() == .5 and pieces[3].qtgControls.watch:IsVisible())

ns.active, ns.rows, ns.byID = false, {}, {}
ns.Daylight:Hide()
ns.DaylightJournal:Refresh()
expect(regular)
assert(not Tr.frames["section:qtg:party"] and not Tr.frames["quest:1"])
assert(Tr.frames["zone:Elwynn Forest"].block.folded)
for _, b in pairs(controls) do assert(not b.id and not b:IsShown(), "A recycled row kept its pin") end
for _, b in ipairs(list.stack.pieces) do
    assert(not b.qtgControls or not b.qtgControls:IsVisible())
    if b.quest then assert(select(4, b.prog:GetPoint(1)) == -6) end
end
print("DaylightUI native journal grouping, quest actions, fold and cleanup passed")
