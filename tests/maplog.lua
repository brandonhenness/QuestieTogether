-- Forever uses QuestScrollFrame.Contents (a VerticalLayoutFrame) both in
-- Blizzard's window and when OpenMap positions the log next to the map.
local combat, timers, handlers, events = false, {}, {}, nil
local function noop() end
local gold = "UI-QuestPoi-QuestNumber-SuperTracked"
local normal = "UI-QuestPoi-QuestNumber"
local turnIn = "UI-QuestIcon-TurnIn-Normal"
local partyFocus = "Interface\\AddOns\\QuestieTogether\\PartyFocus.tga"
function InCombatLockdown() return combat end
function issecretvalue(value) return value == "restricted" end
C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
local function drain()
    local calls = 0
    while #timers > 0 do
        calls = calls + 1
        assert(calls < 6, "recursive map refresh")
        table.remove(timers, 1)()
    end
end
EventRegistry = {RegisterCallback = function(_, name, callback, owner)
    handlers[name] = function(...) callback(owner, ...) end
end}
local function frame(parent)
    local f = {parent = parent, shown = true, width = 304, height = 452, children = {}, scripts = {}}
    if parent then table.insert(parent.children, f) end
    function f:GetParent() return self.parent end
    function f:IsShown() return self.shown end
    function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function f:SetScript(key, fn) self.scripts[key] = fn end
    function f:GetScript(key) return self.scripts[key] end
    function f:HookScript(key, fn) assert(not self.scripts[key]) self:SetScript(key, fn) end
    function f:SetShown(value)
        if self.shown == value then return end
        self.shown = value
        local script = self.scripts[value and "OnShow" or "OnHide"]
        if script then script(self) end
    end
    function f:Hide() self:SetShown(false) end
    function f:Show() self:SetShown(true) end
    function f:GetWidth() return self.width end
    function f:GetHeight() return self.height end
    function f:SetHeight(h) self.height = h end
    function f:SetSize(w, h) assert(not combat) self.width, self.height = w, h end
    function f:SetText(s) self.text = s end
    function f:GetText() return self.text or "" end
    function f:GetAlpha() return self.alpha or 1 end
    function f:SetAlpha(alpha) self.alpha = alpha end
    function f:CreateFontString() return frame(self) end
    function f:CreateTexture()
        local t = frame()
        t.parent = self
        function t:SetAllPoints(owner) self.fill = owner or self.parent end
        function t:ClearAllPoints() self.CENTER, self.fill = nil, nil end
        function t:SetBlendMode(mode) self.blend = mode end
        function t:SetScale(scale) self.scale = scale end
        function t:SetTexture(value) self.file, self.atlas = value, nil end
        function t:SetTexCoord(left, right, top, bottom)
            self.left, self.right, self.top, self.bottom = left, right, top, bottom
        end
        function t:SetAtlas(value, useSize) self.atlas, self.file, self.useSize = value, nil, useSize end
        function t:SetVertexColor(r,g,b) self.green = g end
        function t:SetDesaturated(value) self.desaturated = value end
        return t
    end
    function f:CreateLine()
        local line = self:CreateTexture()
        line.SetStartPoint, line.SetEndPoint, line.SetThickness, line.SetColorTexture = noop, noop, noop, noop
        return line
    end
    function f:GetFrameLevel() return self.level or 1 end
    function f:SetFrameLevel(level) self.level = level end
    function f:SetFlattensRenderLayers(value) self.flatten = value end
    function f:SetPoint(point, anchor, rel, x, y)
        self[point] = {anchor = anchor, rel = rel, x = x, y = y}
    end
    f.ClearAllPoints, f.SetHitRectInsets = noop, noop
    f.SetAllPoints, f.EnableMouse = noop, noop
    f.SetWordWrap, f.SetTextColor, f.SetJustifyH = noop, noop, noop
    f.RegisterEvent, f.RegisterForClicks, f.SetHighlightAtlas = noop, noop, noop
    return f
end
function CreateFrame(kind, _, parent, template)
    assert(not combat)
    local f = frame(parent)
    if not parent then assert(kind == "Frame") events = f end
    if template == "InsecureActionButtonTemplate" then
        function f:SetAttribute(key, value) assert(not combat); self[key] = value end
        function f:Click(mouse)
            self.scripts.PreClick(self, mouse)
            assert(not self.scripts.OnClick and self.useOnKeyDown == false)
            if not combat and mouse == "LeftButton" and self.type1 == "click" and self.clickbutton1 then
                self.clickbutton1:Click(mouse)
            end
            self.scripts.PostClick(self, mouse)
            assert(not self.clickbutton1, "A pooled Blizzard title outlived the click")
        end
    elseif template then
        assert(template == "ListHeaderVisualTemplate,ListHeaderCodeTemplate")
        f.SetHeaderText = f.SetText
        function f:UpdateCollapsedState(value) self.collapsed = value end
        function f:SetClickHandler(fn) self.click = fn end
    end
    return f
end
local tip = frame()
GameTooltip = tip
function tip:GetOwner() return self.owner end
function tip:SetOwner(owner) self.owner, self.lines = owner, {} end
function tip:Hide() self.owner = nil end
function tip:AddLine(s) self.lines[#self.lines + 1] = s end
local ns = {settings = {inline = true, partySection = false}, active = true, session = {}, rows = {}, byID = {}}
assert(loadfile("PartyFocus.lua"))("QuestieTogether", ns)
assert(loadfile("PinButton.lua"))("QuestieTogether", ns)
assert(loadfile("BlizzardPins.lua"))("QuestieTogether", ns)
assert(loadfile("Spoken.lua"))("QuestieTogether", ns)
function ns:RequestRefresh() self.refresh = true end
assert(loadfile("UI.lua"))("QuestieTogether", ns)
function ns:Open(id, anchor) self.open, self.anchor = id, anchor end
function ns:ShowTooltip(owner, row) tip.owner, tip.id = owner, row.id end
function ns:PartyText(row) return row.summary end
function ns:QuestTitle(row) return "[42] " .. row.title end
local lit
local hover = {
    HighlightQuest = function(id, source) assert(source == "QuestieTogetherMapLog") lit = id end,
    ClearQuest = function(source) assert(source == "QuestieTogetherMapLog") lit = nil end,
}
function ns:Module(key)
    if key == "QuestieLib" or key == "QuestFocusButton" then return end
    assert(key == "QuestMapHover")
    return hover
end
local function add(id, mine, unknown)
    local row = {id = id, title = "Quest " .. id, shared = mine, mine = mine, summary = "Party total 12/18",
        holders = 3, objectives = {{label = "Meat", have = 12, need = 18, count = "12/18", inStep = true, reporting = 3}},
        players = {{state = mine and "Active" or (unknown and "Unknown" or "Not in log")}}}
    ns.rows[#ns.rows + 1], ns.byID[id] = row, row
end
add(1, true)
add(2, false, true)
for id = 3, 9 do add(id, false) end
assert(loadfile("MapLog.lua"))("QuestieTogether", ns)
local function refresh()
    ns.MapLog:Refresh()
    drain()
    assert(not ns.MapLog.lastError, ns.MapLog.lastError)
end
refresh() -- Blizzard map loads later.
local scroll, layouts = frame(), 0
local details = {}
function QuestMapFrame_ShowQuestDetails(id)
    assert(not combat and not ns.preview and ns.byID[id].mine)
    details[#details + 1] = id
    scroll:Hide()
end
QuestMapFrame = {QuestsFrame = {ScrollFrame = scroll}}
QuestScrollFrame = scroll
local contents = frame(scroll)
scroll.Contents, scroll.SearchBox = contents, frame(scroll)
scroll.EmptyText, scroll.NoSearchResultsText = frame(scroll), frame(scroll)
scroll.EmptyText:SetAlpha(.8)
scroll.EmptyText:Hide()
scroll.NoSearchResultsText:Hide()
local personal = frame(contents)
personal.layoutIndex, personal.height, personal.questID = 1, 22, 1
function contents:Layout()
    assert(not combat)
    local lines, y = {}, 0
    for _, f in ipairs(self.children) do if f:IsShown() then lines[#lines + 1] = f end end
    table.sort(lines, function(a, b) return a.layoutIndex < b.layoutIndex end)
    for _, f in ipairs(lines) do
        f.y = y + (f.topPadding or 0)
        y = f.y + f.height + (f.bottomPadding or 0)
    end
    self.height = y
    layouts = layouts + 1
end
-- A map pin enter or leave rebuilds the native list synchronously. As
-- Contents:ResetUsage releases each POI, its visible children get OnHide.
function QuestLogQuests_Update()
    for poi in contents.buttonPool:EnumerateActive() do
        poi:Hide()
        for _, child in ipairs(poi.children) do
            if child:IsShown() and child.scripts.OnHide then child.scripts.OnHide(child) end
        end
        poi:Show()
    end
end
function hooksecurefunc(name, after)
    assert(name == "QuestLogQuests_Update")
    local original = _G[name]
    _G[name] = function() original() after() end
end
events.scripts.OnEvent(events, "ADDON_LOADED")
drain()
hooksecurefunc = nil
local block = assert(contents.children[2], ns.MapLog.lastError)
assert(block:GetParent() == contents and personal.layoutIndex == 1 and personal.y > block.height)
assert(block.header.text == "Party quests (7)" and block.items[1].title.text == "[42] Quest 3")
ns.byID[3].turnedIn, ns.byID[3].players[1].state = true, "Already turned in"
refresh()
assert(block.header.text == "Party quests (7)" and block.items[1].id == 3)
ns.byID[3].turnedIn, ns.byID[3].players[1].state = false, "Not in log"
ns.byID[3].outOfArea = true
refresh()
assert(block.header.text == "Party quests (6)" and block.items[1].id == 4)
ns.byID[3].outOfArea = nil
refresh()
assert(block.items[1].detail.text == "Party total 12/18")
assert(not block.back and not block.next and not block.counter)
assert(block.height == 22 + 7 * 42 and #block.items == 7)
for i = 1, 7 do assert(block.items[i].id == i + 2 and block.items[i]:IsVisible()) end
-- A Daylight journal replaces the visible Blizzard list when enabled.
ns.DaylightJournal = {Visible = function() return true end}
refresh()
assert(not block.shown and personal.y == 0 and scroll.EmptyText:GetAlpha() == .8)
ns.DaylightJournal = nil
refresh()
assert(block.shown)
local count = layouts
for _ = 1, 20 do refresh() end
assert(layouts == count and #contents.children == 2)
local b = block.items[1]
local pin = assert(b.pin)
assert(pin.width == 16 and pin.height == 16 and pin.icon.file:find("Pin.tga", 1, true))
pin.scripts.OnEnter(pin)
assert(tip.owner == pin and tip.text == "Pin party goal" and pin.icon.left == 0)
pin.scripts.OnClick(pin)
assert(ns.pins[3] and ns.refresh and pin.icon.left == .5 and tip.text == "Unpin party goal")
assert(not ns.open and not lit and not ns.PartyFocus:FocusedID())
pin.scripts.OnClick(pin)
pin.scripts.OnLeave(pin)
assert(not next(ns.pins) and not tip.owner and pin.icon.left == 0)
ns.settings.syncPin, ns.transport, ns.pins = true, true, {[3] = true}
ns.members = {{key = "A"}, {key = "B", name = "Mira"}}
local changes = {}
ns.Sync = {
    PinOwner = function(_, id) return id == 3 and "B" or "A" end,
    SetPin = function(_, id, on) changes[#changes + 1] = {id, on} end,
}
refresh()
pin.scripts.OnEnter(pin)
assert(tip.lines[1] == "Pinned by Mira" and tip.owner == pin and pin.icon.left == .5)
pin.scripts.OnLeave(pin)
-- A teammate can pin the same quest between mouse down and release.
-- A change to an unrelated pin must leave this click usable.
local other = block.items[2].pin
other.scripts.OnMouseDown(other, "LeftButton")
ns.pins = {[3] = true, [4] = true}
refresh()
other.scripts.OnClick(other, "LeftButton")
assert(ns.pins[3] and ns.pins[4] and #changes == 0 and other.icon.left == .5)
other.scripts.OnMouseDown(other, "LeftButton")
ns.pins = {[3] = true, [4] = true, [5] = true}
local snapshot = ns.pins
refresh()
other.scripts.OnClick(other, "LeftButton")
assert(snapshot[4] and not ns.pins[4] and ns.pins[3] and ns.pins[5])
assert(pin.icon.left == .5 and other.icon.left == 0 and changes[1][1] == 4 and changes[1][2] == false)
other.scripts.OnClick(other, "LeftButton")
assert(ns.pins[3] and ns.pins[4] and ns.pins[5] and changes[2][1] == 4 and changes[2][2] == true)
assert(not ns.open and not lit and not ns.PartyFocus:FocusedID())
ns.settings.syncPin, ns.transport, ns.pins, ns.members, ns.Sync = nil, nil, {}, nil, nil
refresh()
pin.scripts.OnMouseDown(pin, "LeftButton")
ns.session = {}
refresh()
pin.scripts.OnClick(pin, "LeftButton")
assert(b.id == 3 and not next(ns.pins), "A click crossed into another party with the same quest")
b.scripts.OnEnter(b)
assert(lit == 3 and tip.id == 3)
b:Click("LeftButton")
assert(ns.open == 3 and ns.anchor == nil)
ns.open = nil
b:Click("RightButton")
assert(ns.open == 3 and ns.anchor == nil and #details == 0)
-- With grouping disabled only missing quests use the extra section.
local third = ns.byID[3]
third.mine, third.shared, third.players[1].state = true, true, "Active"
refresh()
assert(not lit and not tip.owner and b.id == 4 and block.header.text == "Party quests (6)")
assert(ns.open == 3 and ns.anchor == nil, "Recycling the row must not move or retarget the menu")
third.mine, third.shared, third.players[1].state = false, false, "Not in log"
refresh()
assert(b.id == 3 and block.header.text == "Party quests (7)")
-- Grow past the viewport. The map scrolls this one section and its
-- original zone entries together. Keep using the same buttons as it shrinks.
for id = 10, 42 do add(id, false) end
refresh()
assert(block.height == 22 + 40 * 42 and #block.items == 40)
assert(personal.y == block.height + 7 and contents.height == personal.y + personal.height)
assert(personal.y > scroll.height)
local last = block.items[40]
assert(last.id == 42 and last:IsVisible())
last.scripts.OnEnter(last)
assert(lit == 42 and tip.owner == last)
local oldLayouts = layouts
ns.byID[42].summary = "Party total 17/18"
refresh()
assert(last.detail.text == "Party total 17/18" and layouts == oldLayouts)
pin.scripts.OnMouseDown(pin, "LeftButton")
ns.byID[3].outOfArea = true
refresh()
assert(not lit and not tip.owner and b.id == 4 and not last.shown and not last.id and not last.pin.id)
pin.scripts.OnClick(pin, "LeftButton")
assert(not next(ns.pins), "A filter change must not pin a recycled quest")
ns.byID[3].outOfArea = nil
refresh()
assert(block.items[40] == last and last.id == 42)
block.header.click()
refresh()
assert(block.header.collapsed and block.height == 22 and personal.y < 32)
for _, button in ipairs(block.items) do assert(not button.shown and not button.id and not button.pin.id) end
block.header.click()
assert(b.shown and b.id == 3 and last.id == 42 and block.items[40] == last)
for id = 42, 10, -1 do ns.byID[id] = nil; table.remove(ns.rows) end
refresh()
assert(block.height == 22 + 7 * 42 and not block.items[8].shown and not last.shown)
local function titleHover(id)
    tip.lines, tip.owner = {"Native"}, personal
    handlers["QuestMapLogTitleButton.OnEnter"](personal, id)
end
titleHover(1)
assert(tip.lines[1] == "Native" and tip.lines[3] == "Party progress" and tip.lines[4]:find("Meat   |cFFEEEEEE12/18|r", 1, true))
local mine = ns.byID[1]
mine.shared, mine.explanation = false, "You need this step to join Mira on Stolen Booty."
titleHover(1)
assert(#tip.lines == 4 and tip.lines[3] == "Quest chain" and tip.lines[4] == "   " .. mine.explanation)
mine.explanation = nil
titleHover(1)
assert(#tip.lines == 1)
mine.levelNote = "Mira needs level 22 to accept this quest."
titleHover(1)
assert(#tip.lines == 2 and tip.lines[2]:find(mine.levelNote, 1, true))
mine.levelNote = nil
ns.members = {}
mine.hasTurnIns, mine.players[2], mine.players[3] = true, {name = "Rowan", turnedIn = true}, {name = "Mira", turnedIn = true}
titleHover(1)
assert(#tip.lines == 2 and tip.lines[2]:find("Already turned in") and tip.lines[2]:find("Rowan") and tip.lines[2]:find("Mira"))
mine.hasTurnIns, mine.players[2], mine.players[3] = nil, nil, nil
mine.shared = true
titleHover("restricted")
assert(#tip.lines == 1)
ns.settings.inline = false
titleHover(1)
assert(#tip.lines == 1)
ns.settings.inline = true
scroll.SearchBox:SetText("search")
scroll.SearchBox.scripts.OnTextChanged()
drain()
assert(not block.shown and personal.y == 0 and scroll.EmptyText:GetAlpha() == .8)
scroll.SearchBox:SetText("")
scroll:Hide()
refresh()
assert(not block.shown)
scroll:Show()
drain()
assert(block.shown)
scroll.EmptyText:Show()
assert(scroll.EmptyText:GetAlpha() == 0)
scroll.height = 300
scroll.scripts.OnSizeChanged()
drain()
assert(block.height == 22 + 7 * 42 and block.items[7].id == 9 and block.items[7]:IsVisible())
assert(scroll.EmptyText:IsShown() and scroll.EmptyText:GetAlpha() == 0)
block.header.click()
assert(scroll.EmptyText:GetAlpha() == .8 and block.header.collapsed)
block.header.click()
assert(scroll.EmptyText:GetAlpha() == 0)
scroll.height = 800
scroll.scripts.OnSizeChanged()
drain()
assert(scroll.EmptyText:GetAlpha() == .8 and block.items[7].id == 9)
scroll.height = 300
scroll.scripts.OnSizeChanged()
drain()
ns.session, ns.preview, ns.active, ns.open = {}, true, false, nil
b:Click("LeftButton")
pin.scripts.OnClick(pin)
assert(not ns.open and not next(ns.pins))
ns.byID[2].previewHidden = true
scroll.EmptyText:Hide()
refresh()
assert(block.header.text:find("Preview") and b.id == 1 and block.items[2].id == 3)
b.scripts.OnEnter(b)
assert(tip.id == 1 and not lit)
b:Click("LeftButton")
assert(ns.open == 1 and #details == 0)
ns.open = nil
titleHover(1)
assert(#tip.lines == 1)
combat = true
ns.rows, ns.byID, ns.preview = {}, {}, false
refresh()
assert(not block.shown and not b.id and scroll.EmptyText:GetAlpha() == .8)
combat = false
events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
drain()
assert(personal.y == 0 and contents.height == 22 and personal.questID == 1)

-- Verify the real scan, goal and tracker filters against the same map.
-- Orgrimmar stays open and the Barrens folds below it. Neither a fold
-- nor dropping two unrelated quests should change the shared group.
for _, name in ipairs({"QuestieAdapter", "Goals", "PartyFocus"}) do
    assert(loadfile(name .. ".lua"))("QuestieTogether", ns)
end
ns.active, ns.settings.partySection, ns.session = true, true, {}
local me = {unit = "player", key = "Me", status = "live"}
local friend = {unit = "party1", name = "Mira", key = "Mira", status = "live", complete = true, quests = {}}
for _, id in ipairs({1, 2, 3, 4, 35, 36, 81}) do friend.quests[id] = {objectives = {}} end
local size, missing, absent
C_QuestLog = {
    GetNumQuestLogEntries = function() return 6, size end,
    GetInfo = function(i)
        if i == 1 then return {isHeader = true, title = "Orgrimmar"} end
        if i == 6 then return {isHeader = true, title = "The Barrens", isCollapsed = true} end
        local id = i < 6 and i - 1 or i - 2
        if id <= size and id ~= missing then return {questID = id, title = "Quest " .. id} end
    end,
    IsOnQuest = function(id) if id == 81 then return absent end end,
}
local function compare()
    me.quests, me.complete = ns.Adapter:LocalLog(me.quests)
    ns.rows, ns.byID = ns.Goals.Build({me, friend}, ns.Adapter, "catchup", ns.pins)
    refresh()
end
for _, n in ipairs({40, 39, 37}) do
    size = n
    compare()
    assert(me.complete and block.shown and block.header.text == "Party quests (7)" and b.id == 1)
    local grouped = 0
    for _, row in ipairs(ns.rows) do
        if ns.PartyFocus:ShouldGroup(row) then grouped = grouped + 1 end
    end
    assert(grouped == 6 and ns.byID[35].shared and ns.byID[36].shared)
end
-- Even with another row genuinely unreadable, this one can be verified.
missing, absent = 37, false
compare()
assert(not me.complete and block.shown and block.header.text == "Party quests (7)")
-- Pin the last peer in the continuous list. Local and remote pins sort
-- at the top without rebuilding the layout or hiding the remaining rows.
local peerPin = block.items[7].pin
assert(block.items[7].id == 81 and peerPin.id == 81 and peerPin:IsVisible())
oldLayouts = layouts
peerPin.scripts.OnClick(peerPin)
assert(ns.pins[81])
compare()
assert(b.id == 81 and pin.icon.left == .5 and block.items[2].id == 1)
other.scripts.OnClick(other)
compare()
assert(ns.pins[1] and ns.pins[81] and b.id == 1 and block.items[2].id == 81)
assert(pin.icon.left == .5 and other.icon.left == .5)
local thirdPin = block.items[3].pin
assert(thirdPin.id == 2)
thirdPin.scripts.OnClick(thirdPin)
compare()
assert(b.id == 1 and block.items[2].id == 2 and block.items[3].id == 81)
assert(thirdPin.icon.left == .5 and block.items[4].pin.icon.left == 0)
thirdPin.scripts.OnClick(thirdPin)
compare()
assert(block.items[3].id == 3 and block.items[7].id == 81)
ns.pins = {[1] = true, [2] = true, [81] = true}
compare()
assert(block.items[3].id == 81 and thirdPin.icon.left == .5)
other.scripts.OnClick(other)
compare()
pin.scripts.OnClick(pin)
compare()
assert(b.id == 81 and ns.pins[81] and not ns.pins[1] and not ns.pins[2])
pin.scripts.OnClick(pin)
assert(not next(ns.pins))
compare()
assert(block.items[7].id == 81 and layouts == oldLayouts)
for _, value in ipairs({true, "restricted"}) do
    absent = value
    compare()
    assert(block.shown and block.header.text == "Party quests (6)" and ns.byID[81].players[1].state == "Unknown")
end
absent = nil
compare()
assert(block.shown and block.header.text == "Party quests (6)")
missing, friend.quests[81] = nil, nil
compare()
assert(me.complete and block.shown and block.header.text == "Party quests (6)")
ns.byID[5].localQuest = true
refresh()
assert(not ns.byID[5].shared and block.header.text == "Party quests (7)")
ns.byID[5].localQuest = false
refresh()
assert(block.header.text == "Party quests (6)")
ns.settings.partySection = false
refresh()
assert(not block.shown and personal.y == 0)

-- Both players have Assault on Fenris Isle. No watch is required to
-- compare it. Blizzard keeps its original entry and all quest controls.
ns.session, ns.settings.partySection = {}, true
local quest = {title = "Assault on Fenris Isle", header = "Silverpine Forest",
    objectives = {{kind = "item", label = "Thule's Head", have = 0, need = 1}}}
me.quests, friend.quests = {[442] = quest}, {[442] = quest}
ns.rows, ns.byID = ns.Goals.Build({me, friend}, ns.Adapter, "catchup")
refresh()
assert(block.shown and b.id == 442 and block.header.text == "Party quests (1)")
assert(b.title.text:find("Assault on Fenris Isle") and b.detail.text:find("0/2"))
assert(personal.layoutIndex == 1 and personal.questID == 1 and personal.y > block.height)
ns.Tracker = {Exclusion = function(_, row) assert(row.id == 442); return "Untracked in Questie" end}
tip.lines = {}
b.scripts.OnEnter(b)
assert(tip.owner == b and tip.id == 442 and tip.lines[1] == "Untracked in Questie")
tip.lines = {}
refresh()
assert(tip.lines[1] == "Untracked in Questie")
-- The list stays open for party actions. Opening the native details pane
-- hides the list, and Blizzard's Back button shows the same group again.
b:Click("RightButton")
assert(ns.open == 442 and ns.anchor == nil and scroll.shown and #details == 0)
ns.open = nil
local owned = false
function C_QuestLog.IsOnQuest(id) assert(id == 442); return owned end
for _, value in ipairs({false, "restricted"}) do
    owned = value
    b:Click("LeftButton")
    assert(not ns.open and #details == 0, "A stale local quest must not select a different log entry")
end
owned, combat = true, true
b:Click("LeftButton")
b:Click("RightButton")
assert(not ns.open and #details == 0)
combat = false
b.scripts.OnMouseDown(b, "LeftButton")
b:Click("LeftButton")
assert(not ns.open and #details == 1 and details[1] == 442 and not scroll.shown)
assert(not block.shown and not tip.owner and not lit)
scroll:Show()
drain()
assert(b.id == 442 and block.shown and personal.questID == 1)
ns.byID[442].outOfArea = true
refresh()
assert(not block.shown and not tip.owner and personal.y == 0)

-- One local quest and a teammate-only quest in the same list. The
-- Blizzard control beside the original Tanaris entry stays clickable.
assert(loadfile("PartyPins.lua"))("QuestieTogether", ns)
ns.Tracker, ns.rows, ns.byID, ns.session = nil, {}, {}, {}
ns.settings.enabled, ns.settings.partyPins = true, true
add(3520, true)
add(7721, false)
local screecher = ns.byID[3520]
screecher.title, screecher.localQuest, screecher.shared = "Screecher Spirits", true, false
screecher.players[1] = {source = "live", verified = true, quest = {
    objectives = {{kind = "monster", have = 0, need = 3}}}}
local tracked, watched, changes, poiOn = 3520, true, 0, true
C_SuperTrack = {
    GetSuperTrackedQuestID = function() return tracked end,
    SetSuperTrackedQuestID = function(id) assert(id == 3520 or id == 0); tracked = id end,
}
C_QuestLog = {
    IsOnQuest = function(id) return id == 3520 end,
    GetQuestWatchType = function(id) assert(id == 3520); if watched then return 0 end end,
}
function QuestMapQuestOptions_TrackQuest(id)
    assert(id == 3520)
    changes, watched = changes + 1, not watched
end
function GetCVar(key) assert(key == "questPOI"); return poiOn and "1" or "0" end
POIButtonUtil = {Style = {QuestInProgress = 2, QuestComplete = 3}}
local poi = frame()
poi.NormalTexture = poi:CreateTexture()
poi.id, poi.style, poi.scripts.OnClick = 3520, 2, noop
function poi:GetQuestID() return self.id end
function poi:GetStyle() return self.style end
contents.buttonPool = {EnumerateActive = function() return pairs({[poi] = true}) end}
refresh()
local peer, focus, box = block.items[2], b.focus, assert(b.watch)
local function checkFocused(btn, rim)
    local icon, disc, glow = btn.icon, btn.disc, btn.qtgGlow
    assert(icon.file == partyFocus and not icon.desaturated and icon.green == 1)
    assert(icon.fill == btn and not icon.CENTER and icon.scale == 1)
    assert(icon.left == 0 and icon.right == 1 and icon.top == 0 and icon.bottom == 1)
    assert(disc:IsShown() and disc.atlas == gold and not disc.desaturated and disc.scale == 1)
    if rim then
        assert(disc.fill == rim and not disc.useSize, "Zone badge shrank inside the native rim")
    else
        assert(disc.useSize and disc.CENTER.anchor == btn and not disc.fill)
    end
    assert(glow:IsShown() and glow.atlas == "UI-QuestPoi-OuterGlow" and glow.blend == "ADD")
    assert(glow.useSize and glow.CENTER.anchor == btn and glow.scale == 1)
end
checkFocused(focus)
assert(box:IsVisible() and box.check.shown and not peer.watch and peer.focus:IsVisible())
assert(focus.TOPLEFT.x + focus.width < b.title.TOPLEFT.x)
assert(box.TOPRIGHT.y - box.height > pin.TOPRIGHT.y and b.detail.TOPRIGHT.x < -pin.width)
assert(box.check.atlas == "questlog-icon-checkmark-yellow" and b.title.TOPRIGHT.x == -21)
local layer = assert(poi.children[1])
assert(layer:IsVisible() and poi.scripts.OnClick == noop)
checkFocused(layer, poi.NormalTexture)
-- Hovering a turn-in such as Helcular's Revenge also recycles the POI of
-- unrelated in-progress quests such as Elixir of Agony. Never expose the
-- three dots while the next frame's layout and party refresh are pending.
do
    local before = layouts
    for i = 1, 4 do
        scroll.calloutQuestID = i % 2 == 1 and 552 or nil
        QuestLogQuests_Update()
        assert(layer:IsVisible(), "Unrelated zone badge flashed on map hover")
        checkFocused(layer, poi.NormalTexture)
    end
    assert(layouts == before and #timers == 1 and #poi.children == 1)
    poi.style = 3
    QuestLogQuests_Update()
    assert(not layer:IsShown(), "A recycled turn-in inherited the in-progress overlay")
    poi.style = 2
    QuestLogQuests_Update()
    assert(layer:IsVisible())
    drain()
    assert(layer:IsVisible() and layouts == before)
end
-- Forward clicks to the real title even when it was recycled during
-- the press. The visible control is resolved at release, never cached.
do
    local native, forwarded = frame(), 0
    native.questID = 3520
    function QuestLogQuests_GetQuestButton(id)
        if native.shown and native.questID == id then return native end
    end
    function native:Click(mouse)
        assert(mouse == "LeftButton" and self == native and self.questID == b.id)
        forwarded = forwarded + 1
        QuestMapFrame_ShowQuestDetails(self.questID)
    end
    b.scripts.OnMouseDown(b, "LeftButton")
    ns.session = {}
    refresh()
    b:Click("LeftButton")
    assert(forwarded == 0 and #details == 1 and not ns.open)
    b:Click("RightButton")
    assert(ns.open == 3520 and ns.anchor == nil and forwarded == 0 and #details == 1)
    ns.open = nil
    focus.scripts.OnClick(focus, "RightButton")
    assert(ns.open == 3520 and ns.anchor == nil and tracked == 3520 and #details == 1)
    ns.open = nil
    b.scripts.OnEnter(b)
    b.scripts.OnMouseDown(b, "LeftButton")
    native = {questID = 3520, shown = true, Click = native.Click}
    b:Click("LeftButton")
    assert(forwarded == 1 and #details == 2 and not ns.open and not block.shown)
    scroll:Show()
    drain()
    -- Ready quests in folded zones still have local quest details.
    native.shown, screecher.players[1].quest.ready = false, true
    refresh()
    assert(focus.icon.atlas == turnIn and focus.disc.atlas == gold and not layer:IsShown())
    assert(focus.icon.CENTER.anchor == focus and not focus.icon.fill and focus.qtgGlow:IsShown())
    assert(not focus.icon.desaturated and focus.icon.green == 1, "A personal hand-in must stay yellow")
    poi.Display, poi.style, screecher.shared = frame(), 3, true
    poi.Display.Icon = poi.Display:CreateTexture()
    tracked = 0
    refresh()
    local mark = assert(poi.Display.children[1])
    assert(mark:IsShown() and mark.flatten and mark.icon.green == .79 and focus.icon.green == .79)
    assert(focus.icon.atlas == turnIn and focus.disc.atlas == normal and focus.width == 24)
    assert(mark.width == 24 and mark.icon.atlas == turnIn and mark.disc.atlas == normal)
    assert(mark.icon.useSize and mark.disc.useSize, "Missing native pin layers should use the full native art")
    tracked = 3520
    refresh()
    assert(not mark:IsShown() and focus.icon.atlas == turnIn and focus.disc.atlas == gold)
    screecher.shared, poi.style = false, 2
    refresh()
    assert(not mark:IsShown() and focus.icon.green == 1)
    b:Click("LeftButton")
    assert(forwarded == 1 and #details == 3 and details[3] == 3520 and not ns.open)
    screecher.players[1].quest.ready = false
    scroll:Show()
    drain()
    checkFocused(focus)
    assert(b.id == 3520 and tracked == 3520 and watched and changes == 0)
    QuestLogQuests_GetQuestButton = nil
end
-- The summary and the native zone share the same catch-up cue. It
-- belongs to the earlier player, including after a confirmed hand-in.
assert(not focus.qtgChevrons and not layer.qtgChevrons)
screecher.chain = {index = 1}
refresh()
assert(focus.qtgChevrons[1]:IsVisible() and layer.qtgChevrons[1]:IsVisible())
screecher.retained = true
refresh()
assert(focus.qtgChevrons[1]:IsVisible() and layer.qtgChevrons[1]:IsVisible())
screecher.retained, screecher.chain.index = nil, 2
refresh()
assert(not focus.qtgChevrons[1]:IsShown() and not layer.qtgChevrons[1]:IsShown())
screecher.chain = nil
-- Clicking the original map target clears it even if it predates the group.
focus.scripts.OnClick(focus, "LeftButton")
assert(tracked == 0 and not focus.qtgGlow:IsShown() and not layer.qtgGlow:IsShown())
assert(focus.icon.file:find("ObjectMarkers.tga", 1, true) and focus.icon.left == .5 and not focus.icon.desaturated)
assert(layer.icon.fill == layer and focus.icon.fill == focus and not focus.icon.CENTER)
assert(not layer.disc:IsShown() and not focus.disc:IsShown())
focus.scripts.OnClick(focus, "LeftButton")
assert(tracked == 3520 and focus.qtgGlow:IsShown() and layer.qtgGlow:IsShown() and not next(ns.pins))
box.scripts.OnClick(box, "LeftButton")
assert(changes == 1 and tracked == 3520 and not box.check.shown and not next(ns.pins))
watched = true
events.scripts.OnEvent(events, "QUEST_WATCH_LIST_CHANGED", 3520)
drain()
assert(box.check.shown and changes == 1)
peer.focus.scripts.OnClick(peer.focus, "LeftButton")
assert(peer.focus.qtgGlow:IsShown() and not focus.qtgGlow:IsShown() and tracked == 0)
checkFocused(peer.focus)
assert(not focus.disc:IsShown() and focus.icon.file:find("ObjectMarkers.tga", 1, true))
peer.focus.scripts.OnClick(peer.focus, "LeftButton")
assert(not peer.focus.qtgGlow:IsShown() and tracked == 3520)
-- Alliance Relations is ready only for a teammate. Its summary has no
-- underlying zone POI, so the button supplies the entire round face.
ns.byID[7721].ready = true
refresh()
local function checkHandIn(selected)
    local btn = peer.focus
    assert(btn.icon.atlas == turnIn and btn.disc.atlas == (selected and gold or normal))
    for _, tex in ipairs({btn.icon, btn.disc}) do
        assert(tex.useSize and tex.CENTER.anchor == btn and not tex.fill and tex.scale == 1)
        assert(tex.desaturated == not selected and tex.green == (selected and 1 or .79))
    end
    local glow = btn.qtgGlow
    if selected then
        assert(glow:IsShown() and glow.atlas == "UI-QuestPoi-OuterGlow" and glow.blend == "ADD")
        assert(glow.useSize and glow.CENTER.anchor == btn and glow.scale == 1)
    else
        assert(not glow or not glow:IsShown())
    end
end
checkHandIn(false)
peer.focus.scripts.OnClick(peer.focus, "LeftButton")
checkHandIn(true)
peer.focus.scripts.OnClick(peer.focus, "LeftButton")
checkHandIn(false)
ns.byID[7721].ready = nil
-- Never change turn-ins, recycled POIs, or buttons hidden by map settings.
poi.style = 3
refresh()
assert(not layer.shown)
poi.style, poi.id = 2, 7721
refresh()
assert(not layer.shown)
poi.id, poiOn = 3520, false
events.scripts.OnEvent(events, "CVAR_UPDATE", "questPOI")
drain()
assert(not layer.shown)
poiOn = true
refresh()
assert(layer.shown and #poi.children == 1)
-- Load Spoken while the map is open. Only the voiced row reserves space.
local callbacks, played = {}, {}
Spoken = {RegisterCallback = function(_, key, fn) callbacks[key] = fn end}
VoiceOver = {
    AddonFolder = "Spoken_Quests", Enums = {SoundEvent = {QuestAccept = 1}},
    DataModules = {PrepareSound = function(_, sound) return sound.questID == 3520 end},
    QuestOverlayUI = {
        ShowsQuestLogButtons = function() return true end,
        MakePlayButton = function(_, parent) return frame(parent) end,
        BindPlayButton = function(_, play, id)
            play:SetScript("OnClick", function() played[#played + 1] = id end)
        end,
        SetPlayButtonState = noop,
    },
}
events.scripts.OnEvent(events, "ADDON_LOADED", "Spoken_Quests")
drain()
local play = assert(b.play)
assert(play:IsVisible() and not peer.play and b.title.TOPRIGHT.x == -40)
assert(play.TOPRIGHT.x - play.width > b.title.TOPRIGHT.x and play.TOPRIGHT.x < box.TOPRIGHT.x - box.width)
play.scripts.OnClick(play, "LeftButton")
assert(played[1] == 3520 and changes == 1 and tracked == 3520)
VoiceOver.QuestOverlayUI.ShowsQuestLogButtons = function() return false end
callbacks.PLAY_BUTTONS_SWITCHED("quest-log")
drain()
assert(not play.shown and b.title.TOPRIGHT.x == -21)
-- A replacement row cannot inherit a click, a watch or a voice button.
box.scripts.OnMouseDown(box, "LeftButton")
focus.scripts.OnMouseDown(focus, "LeftButton")
b.scripts.OnMouseDown(b, "LeftButton")
screecher.outOfArea = true
refresh()
assert(b.id == 7721 and not box.shown and not play.shown and b.title.TOPRIGHT.x == -5)
box.scripts.OnClick(box, "LeftButton")
focus.scripts.OnClick(focus, "LeftButton")
b:Click("LeftButton")
assert(not ns.open and changes == 1 and ns.PartyFocus:FocusedID() == 3520 and #details == 3)
ns.active, ns.rows, ns.byID = false, {}, {}
refresh()
assert(not block.shown and not layer.shown)
print("Continuous map quest list, native details, party actions, folds, search, hover and cleanup passed")
