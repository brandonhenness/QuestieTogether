-- Exercise the Blizzard layer independently of Questie's icon renderer.
-- Native quest pins and objective settings belong to the game.
local now, timers, writes = 0, {}, 0
local zone, mapID, open, poi = 1413, 1413, true, "1"
local width, height, zoom = 1000, 600, 1
local tracked, focused, objectiveX, sources = nil, nil, .32, true
local turnX, turnY = .78, .14
local combat, shift, clicks, menus = false, false, 0, 0
local partyTexture = "Interface\\AddOns\\QuestieTogether\\ObjectMarkers.tga"
local focusedTexture = "Interface\\AddOns\\QuestieTogether\\PartyFocus.tga"
local selectedFace = "UI-QuestPoi-QuestNumber-SuperTracked"
local function noop() end
local function forbidden()
    writes = writes + 1
    error("A party pin changed native map state")
end
local function readOnly(t)
    return setmetatable({}, {__index = t, __newindex = forbidden})
end
function GetTime() return now end
function InCombatLockdown() return combat end
function IsShiftKeyDown() return shift end
function GetCVar(name) if name == "questPOI" then return poi end end
function GetCVarBool(name) return GetCVar(name) == "1" end
SetCVar = forbidden
C_CVar = {GetCVar = GetCVar, GetCVarBool = GetCVarBool, SetCVar = forbidden}
C_Timer = {After = function(delay, fn) timers[#timers + 1] = {delay, fn} end}
local function drain()
    for _ = 1, 50 do
        if #timers == 0 then return end
        local timer = table.remove(timers, 1)
        now = now + timer[1]
        timer[2]()
    end
    error("Blizzard map redraw did not settle")
end

local id = 111
local function quest(have)
    return {title = "Harbor patrol", ready = have == 5,
        objectives = {{label = "Insignia", kind = "item", have = have, need = 5, done = have == 5}}}
end
local me = {unit = "player", name = "Me", key = "Me", complete = true, status = "live", quests = {[id] = quest(2)}}
local ally = {unit = "party1", name = "Mira", key = "Mira", complete = true, status = "live", quests = {[id] = quest(1)}}
local profile = {enabled = false, iconTheme = "blizzard", enableObjectives = false, enableMapIcons = false}
Questie = {db = {profile = readOnly(profile), char = {hidden = {}}}}
local ns = {active = true, ready = true, preview = false, session = {}, members = {me, ally},
    settings = {enabled = true, inline = true, partyPins = true}}
function ns:Module() end
for _, file in ipairs({"QuestieAdapter", "Goals", "UI", "PartyPins", "PartyFocus"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local databaseLocations = ns.PartyPins.Locations
function ns.PartyPins:Locations(questID, index, goal)
    assert(questID == id and index == 1 and goal.kind == "item")
    if not sources then return {} end
    return {{25, 45, map = 1413, area = 17}}
end
function ns.PartyFocus:FocusedID() return focused end
function ns.PartyFocus:Toggle(row, fromMap)
    assert(row == ns.byID[id] and fromMap == true, "Map clicks must target the latest row without navigating")
    clicks = clicks + 1
    if focused == id then focused = nil else focused = id end
end
function ns:Open(questID, anchor)
    assert(questID == id and not anchor, "Party quest menus must stay at the cursor")
    menus = menus + 1
end
C_SuperTrack = {GetSuperTrackedQuestID = function() return tracked end, SetSuperTrackedQuestID = forbidden}
C_Map = {GetBestMapForUnit = function(unit) assert(unit == "player"); return 1413 end}

local hostX, hostY, hostStyle, hideHost, otherPOI, secondPin
POIButtonUtil = {Style = {QuestInProgress = 1, Waypoint = 2, QuestComplete = 3}}
local display, layers = {}, {}
local native = readOnly({Display = display, NormalTexture = readOnly({}), questID = id, GetQuestID = function() return id end,
    GetPosition = function() return hostX, hostY end,
    GetStyle = function() return hostStyle end, GetFrameLevel = function() return 2500 end,
    IsShown = function() return not hideHost end, Show = forbidden, Hide = forbidden, SetPoint = forbidden})
local canvas = readOnly({GetWidth = function() return width end, GetHeight = function() return height end,
    GetSize = function() return width, height end, GetEffectiveScale = function() return zoom end,
    GetFrameLevel = function() return 2000 end, IsShown = function() return open end})
UIParent = {GetEffectiveScale = function() return 1 end}
local target, canvasClick
function GetMouseFoci() return {target} end
WorldMapFrame = readOnly({
    AddCanvasClickHandler = function(_, fn, priority)
        assert(not canvasClick and priority == 0)
        canvasClick = fn
    end,
    GetCanvas = function() return canvas end, GetMapID = function() return mapID end,
    IsShown = function() return open end, IsVisible = function() return open end,
    GetCanvasScale = function() return zoom end, GetGlobalPinScale = function() return 1 end,
    ScrollContainer = {Child = canvas}, HookScript = noop, AcquirePin = forbidden, RemovePin = forbidden,
    EnumeratePinsByTemplate = function(_, template)
        assert(template == "QuestPinTemplate")
        local show = mapID == zone and (me.quests[id] or hostX) and poi == "1"
        local extra = show and secondPin
        return function()
            if show then show = false; return native end
            if extra then extra = false; return secondPin end
        end
    end,
})
C_QuestLog = {SetMapForQuestPOIs = forbidden, AddQuestWatch = forbidden, RemoveQuestWatch = forbidden}
function C_QuestLog.IsComplete(questID) return me.quests[questID] and me.quests[questID].ready end
function C_QuestLog.GetQuestsOnMap(map)
    local q = me.quests[id]
    if map ~= zone or not q then return {} end
    -- The quest's POI moves to its finisher when the local player is ready.
    return {{questID = id, mapID = map, inProgress = not q.ready, numObjectives = #q.objectives,
        x = q.ready and turnX or objectiveX, y = q.ready and turnY or .53}, otherPOI}
end

local buttons, widget = {}, {}
widget.__index = widget
function CreateFrame(kind, _, parent)
    assert(not (combat and parent == canvas), "The controller blocks creation under the open map in combat")
    local f = setmetatable({parent = parent, scripts = {}, shown = true}, widget)
    if kind == "Button" then buttons[#buttons + 1] = f end
    if kind == "Frame" then layers[parent] = f end
    assert(kind == "Button" or kind == "Texture" or kind == "Frame", "Unexpected area highlight")
    return f
end
function widget:CreateTexture()
    self.fill = CreateFrame("Texture", nil, self)
    return self.fill
end
function widget:CreateLine(_, layer, _, level)
    assert(layer == "OVERLAY")
    local line = setmetatable({parent = self, level = level, scripts = {}, shown = true}, widget)
    function line:SetStartPoint(point, owner, x, y)
        assert(owner == self.parent and point == "BOTTOMRIGHT")
        self.x1, self.y1 = x, y
    end
    function line:SetEndPoint(point, owner, x, y)
        assert(owner == self.parent and point == "BOTTOMRIGHT")
        self.x2, self.y2 = x, y
    end
    function line:SetThickness(n) self.thickness = n end
    function line:SetColorTexture(r, g, b) self.r, self.g, self.b = r, g, b end
    return line
end
function widget:EnableMouse(on) self.mouse = on end
function widget:SetPoint(_, parent, _, x, y) self.anchor, self.dx, self.dy = parent, x, y end
function widget:SetScale(scale) self.scale = scale end
function widget:GetScale() return self.scale or 1 end
function widget:SetSize(w, h) self.w, self.h = w, h end
function widget:SetTexture(texture) self.texture, self.atlas = texture, nil end
function widget:SetAtlas(atlas, useSize) self.atlas, self.texture, self.useSize = atlas, nil, useSize end
function widget:SetVertexColor(r, g, b, alpha) self.r, self.g, self.b, self.alpha = r, g, b, alpha end
function widget:SetTexCoord(...) self.coords = table.concat({...}, ",") end
function widget:SetDesaturated(value) self.desaturated = value end
function widget:RegisterForClicks(...) self.clicks = table.concat({...}, ",") end
function widget:SetScript(event, fn) self.scripts[event] = fn end
function widget:GetScript(event) return self.scripts[event] end
function widget:SetParent(parent) self.parent = parent end
function widget:GetParent() return self.parent end
function widget:SetShown(show)
    if self.shown == show then return end
    self.shown = show
    local fn = self.scripts[show and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function widget:Hide() self:SetShown(false) end
function widget:Show() self:SetShown(true) end
function widget:IsShown() return self.shown end
function widget:IsVisible() return self.shown and open end
for _, name in ipairs({"SetAllPoints", "ClearAllPoints", "SetAlpha", "SetFrameLevel",
    "SetFixedFrameLevel",
    "SetHighlightTexture", "SetNormalTexture", "SetPassThroughButtons"}) do
    widget[name] = noop
end
function widget:SetFrameLevel(level) self.level = level end
function widget:SetFlattensRenderLayers(flatten) self.flatten = flatten end
function widget:SetBlendMode(mode) self.blend = mode end
function widget:SetAlpha(alpha) self.alpha = alpha end
function widget:SetAllPoints(region) self.anchor = region end
function widget:GetFrameLevel() return self.level end
GameTooltip = {}
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:SetText(text) self.lines = {text}; self:Show() end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
function GameTooltip:NumLines() return #self.lines end
function GameTooltip:Show()
    assert(#self.lines > 1, "A party badge showed just the title")
    self.shown = true
end
function GameTooltip:Hide() self.owner, self.shown = nil, false end
function GameTooltip:IsShown() return self.shown end

assert(loadfile("BlizzardPins.lua"))("QuestieTogether", ns)
assert(loadfile("MapMenus.lua"))("QuestieTogether", ns)
ns.MapMenus:Connect()
local pins = ns.BlizzardPins
local function art(b, gold)
    local function verify(tex)
        assert(tex.anchor == b and tex.scale == 1)
        if gold then assert(tex.texture == focusedTexture and tex.coords == "0,1,0,1", "Wrong focused party symbol")
        else assert(tex.texture == partyTexture and tex.coords == "0.5,1,0,0.5", "Wrong party symbol") end
        assert(not tex.desaturated and tex.r == 1 and tex.g == 1 and tex.b == 1, "Unexpected recoloring")
    end
    assert(b.w == 24 and b.h == 24 and not b.qtgMark)
    verify(b.Icon)
    verify(b.Highlight)
    assert(b.Highlight.alpha == .3, "Hover washed out the selected symbol")
    assert((b.disc and b.disc:IsShown() or false) == gold)
    assert((b.qtgGlow and b.qtgGlow:IsShown() or false) == gold)
    if gold then
        assert(b.disc.atlas == selectedFace and not b.disc.desaturated)
        assert(b.qtgGlow.atlas == "UI-QuestPoi-OuterGlow" and b.qtgGlow.blend == "ADD")
        for _, tex in ipairs({b.disc, b.qtgGlow}) do
            assert(tex.anchor == b and tex.dx == 0 and tex.dy == 0 and tex.useSize and tex.scale == 1)
        end
    end
end
local function positioned(f, x, y)
    local scale = f.scale or 1
    return f.anchor == canvas and math.abs(f.dx * scale / width - x) < .0001
        and math.abs(-f.dy * scale / height - y) < .0001
end
local parents = {}
local function refresh(tickOnly)
    if not tickOnly then
        ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function(_, q) return parents[q] or {} end}, "shared", ns.pins)
        if ns.PartyLocation then ns.PartyLocation:Apply(ns.rows) end
        ns.PartyPins:Refresh()
        pins:Refresh()
        drain()
    end
    now = now + 2
    pins:Tick(now)
    drain()
    assert(not pins.lastError, pins.lastError)
    assert(writes == 0, "Native pins, watches and CVars must remain untouched")
end
local function check(x, y, tickOnly)
    refresh(tickOnly)
    local found
    for _, b in ipairs(buttons) do
        if b:IsShown() then
            assert(not found and b.qtgID == id and b.qtgMap == zone, "Duplicate or stale Blizzard pin")
            found = b
        end
    end
    if not x then
        assert(not found and not GameTooltip.shown, "Unexpected party overlay")
        return
    end
    assert(found, "Missing party overlay")
    assert(math.abs(found.qtgX - x) < .0001 and math.abs(found.qtgY - y) < .0001, "Wrong party objective position")
    if not found.qtgStitch then
        assert(positioned(found, x, y) and found.scale == 1 / zoom, "Pin did not follow the map")
    end
    return found
end

-- One party button covers the three dots. Blizzard keeps ownership of
-- the frame, including its position adjustments and waypoint styles.
ally.quests[id] = nil
check() -- An ordinary personal objective.
ally.quests[id] = quest(1)
combat = true
local b = check(.32, .53)
combat = false
assert(#buttons == 1 and b:GetParent() == canvas)
art(b, false)
assert(b.level > native:GetFrameLevel())
hostStyle, hostX, hostY = 1, .327, .525
b = check(hostX, hostY, true)
b.scripts.OnEnter(b)
assert(GameTooltip.owner == b and table.concat(GameTooltip.lines, " "):find("Mira"))
b.scripts.OnLeave(b)
-- A tooltip repaint under a still mouse must not scroll Daylight's
-- journal again. Hiding or recycling the owner clears it exactly once.
local journal = {events = {}}
function journal:MapHover(questID)
    self.events[#self.events + 1] = questID or false
end
ns.DaylightJournal = journal
b.scripts.OnEnter(b)
check(hostX, hostY)
assert(#journal.events == 1 and journal.events[1] == id)
b:Hide()
b.scripts.OnLeave(b)
b.scripts.OnEnter(b)
assert(#journal.events == 2 and journal.events[2] == false and not GameTooltip.owner)
b:Show()
b.scripts.OnEnter(b)
otherPOI = {questID = id + 1, mapID = zone, inProgress = false, x = hostX, y = hostY}
check(nil, nil, true) -- Never cover another quest's turn-in.
b.scripts.OnLeave(b)
assert(#journal.events == 4 and journal.events[3] == id and journal.events[4] == false)
otherPOI = nil

-- A disappearing Daylight row can still run its OnLeave after the badge
-- receives the mouse. Recover once, without scrolling or opening a zone.
DaylightUI = {}
b = check(hostX, hostY, true)
function b:IsMouseMotionFocus() return target == self end
target = b
b.scripts.OnEnter(b)
GameTooltip:Hide()
drain()
assert(GameTooltip.shown and GameTooltip.owner == b and table.concat(GameTooltip.lines, " "):find("Mira"))
GameTooltip:Hide()
check(hostX, hostY, true)
assert(not GameTooltip.shown and #journal.events == 5, "Repeated tooltip recovery or journal reveal")
b.scripts.OnLeave(b)
b.scripts.OnEnter(b)
GameTooltip.lines = {"Harbor patrol"}
drain()
assert(GameTooltip:NumLines() > 1, "A shortened tooltip retained only the title")
b.scripts.OnLeave(b)

-- Never take another owner's tooltip, reopen after leaving, or paint
-- through an overlapping control, even if the hover event was delayed.
b.scripts.OnEnter(b)
local other = {}
GameTooltip:SetOwner(other)
GameTooltip:AddLine("Another owner")
drain()
assert(GameTooltip.owner == other)
b.scripts.OnLeave(b)
GameTooltip:Hide()
b.scripts.OnEnter(b)
GameTooltip:Hide()
target = other
check(hostX, hostY, true)
assert(not GameTooltip.shown)
target = b
b.scripts.OnLeave(b)
drain()
assert(not GameTooltip.shown)

-- Opening the cursor menu or leaving the session cancels a pending repair.
local beforeMenus = menus
b.scripts.OnEnter(b)
b.scripts.OnClick(b, "RightButton")
GameTooltip:Hide()
drain()
assert(not GameTooltip.shown and menus == beforeMenus + 1)
menus = beforeMenus
b.scripts.OnLeave(b)
local beforeSession = ns.session
b.scripts.OnEnter(b)
GameTooltip:Hide()
ns.session = {}
drain()
assert(not GameTooltip.shown)
ns.session = beforeSession
b.scripts.OnLeave(b)

-- A journal between layouts must never prevent the badge from drawing.
ns.DaylightJournal = {MapHover = function() error("journal unavailable") end}
b.scripts.OnEnter(b)
assert(GameTooltip.owner == b and GameTooltip:NumLines() > 1 and ns.DaylightJournal.lastError:find("journal unavailable"))
b.scripts.OnLeave(b)
drain()
assert(not GameTooltip.shown)
target, DaylightUI, ns.DaylightJournal = nil, nil, nil
ally.quests[id] = nil
check() -- Return the spot to Blizzard when the quest stops being shared.
ally.quests[id] = quest(1)
check(hostX, hostY)
hostStyle = 2
check(nil, nil, true)
hostStyle = 3
check(nil, nil, true)
hideHost, hostStyle = true, 1
check(nil, nil, true)
hideHost, hostX, hostY, hostStyle = false, nil, nil, nil
objectiveX = .31
check(.31, .53, true) -- Update the remembered position without a progress event.
me.quests[id] = quest(5)
b = check(.31, .53) -- The turn-in is elsewhere.
assert(b.level == 2021)
assert(b.clicks == "LeftButtonUp,RightButtonUp")
art(b, false)
local click = b.scripts.OnClick
click(b, "MiddleButton")
click(b)
combat = true
click(b, "LeftButton")
click(b, "RightButton")
combat = false
local old = ns.session
ns.session = {}
click(b, "LeftButton")
click(b, "RightButton")
ns.session = old
assert(clicks == 0 and menus == 0)
click(b, "RightButton")
assert(menus == 1 and clicks == 0 and not focused)
click(b, "LeftButton")
assert(clicks == 1 and focused == id)
art(b, true)
b.scripts.OnEnter(b)
b.scripts.OnLeave(b)
click(b, "LeftButton")
assert(clicks == 2 and not focused)
art(b, false)
-- A local turn-in takes the same spot while the party badge is selected.
click(b, "LeftButton")
turnX, turnY = .32, .535
check(nil, nil, true)
assert(not b:IsShown() and focused == id)
turnX, turnY = .78, .14
assert(check(.31, .53, true) == b)
art(b, true)
click(b, "LeftButton")
assert(clicks == 4 and not focused)
art(b, false)
b.scripts.OnEnter(b)
local text = table.concat(GameTooltip.lines, "\n")
assert(GameTooltip.owner == b and GameTooltip.shown and text:find("Harbor patrol") and text:find("Mira"))
assert(not text:find("estimate"))
ally.quests[id].objectives[1].have = 3
check(.31, .53)
assert(table.concat(GameTooltip.lines, " "):find("3/5"), "Stale hovered progress")
local lastTip = "Last badge tooltip 111  ·  " .. GameTooltip:NumLines() .. " lines"
assert(pins:Status():find(lastTip, 1, true))
b.scripts.OnLeave(b)
assert(not GameTooltip.owner)

tracked = id
check(.31, .53, true)
art(b, true)
width, height, zoom = 800, 450, 2
check(.31, .53, true)
tracked, focused = nil, id
me.quests[id] = nil
hostX, hostY = .31, .53 -- A pin can outlast the local log entry.
check()
hostX, hostY = nil, nil
check(.31, .53)
sources, now = false, now + 16 -- Without spawn data, use the last working POI.
check(.31, .53, true)
mapID = 1454
check(nil, nil, true)
mapID = 1413
check(.31, .53, true)
open = false
check(nil, nil, true)
assert(pins:Status():find(lastTip, 1, true))
click(b, "LeftButton")
click(b, "RightButton")
assert(clicks == 4 and menus == 1)
local peerMap, peerX, peerY = pins:MapForQuest(id)
assert(peerMap == 1413 and peerX == 31 and peerY == 53)
open = true
b = check(.31, .53, true)
b.scripts.OnEnter(b)
ally.quests[id] = quest(5)
check()
assert(not pins:MapForQuest(id))

-- A new party with no personal POI uses known objective coordinates.
ns.active, ns.session, focused, sources = false, {}, nil, true
check()
ns.active, ally.quests[id] = true, quest(2)
check(.25, .45)
peerMap, peerX, peerY = pins:MapForQuest(id)
assert(peerMap == 1413 and peerX == 25 and peerY == 45)
art(b, false)
ns.settings.partyPins = false
check(nil, nil, true)
assert(not pins:MapForQuest(id))
ns.settings.partyPins = true
check(.25, .45, true)
profile.enabled, profile.enableObjectives, profile.enableMapIcons = true, true, true
profile.iconTheme = "pfquest"
-- Overlapping Questie art must not nudge a party badge right by 20px.
function ns.PartyPins:Frames() return {{UiMapID = 1413, x = 25, y = 45}} end
b = check(.25, .45)
b.scripts.OnEnter(b)
poi = "0"
check(nil, nil, true)
assert(pins:Status():find("Quest Objectives off"))
b.scripts.OnEnter(b)
assert(not GameTooltip.owner, "Disabled pins must not reopen the tooltip")
poi = "1"
check(.25, .45, true)
ns.preview = true
check()
ns.preview = false
check(.25, .45)
assert(pins:Status():find("1 added by QT"))
assert(not pins:Status():find("Last badge tooltip"))

-- Two camps for one unfinished objective. Clicking the newly covered
-- Blizzard marker focuses both locations, just like the first badge.
me.quests[id], objectiveX = quest(1), .31
check(.31, .53)
objectiveX = .67
local function camps(tickOnly)
    refresh(tickOnly)
    local found = {}
    for _, button in ipairs(buttons) do
        if button:IsShown() then
            assert(button.qtgID == id and not found[button.qtgX])
            found[button.qtgX] = button
        end
    end
    return found
end
local sites = camps(true)
assert(sites[.31] and sites[.67] and pins:Status():find("2 added by QT"))
ns.DaylightJournal, journal.events = journal, {}
sites[.31].scripts.OnEnter(sites[.31])
sites[.67].scripts.OnEnter(sites[.67])
sites[.31].scripts.OnLeave(sites[.31])
assert(#journal.events == 2 and journal.events[2] == id, "Late leave cleared the new hover")
assert(GameTooltip.owner == sites[.67] and #GameTooltip.lines > 1)
sites[.67].scripts.OnLeave(sites[.67])
assert(#journal.events == 3 and journal.events[3] == false)
ns.DaylightJournal = nil
click(sites[.67], "LeftButton")
art(sites[.31], true)
art(sites[.67], true)
click(sites[.31], "LeftButton")
art(sites[.67], false)
me.quests[id] = quest(5)
sites = camps()
assert(sites[.31] and sites[.67] and not sites[.78] and pins:Status():find("2 added by QT"))
ally.quests[id] = quest(5)
check()
ally.quests[id], me.quests[id] = quest(1), nil
check(.25, .45)

-- OpenMap keeps a continent visible even when another zone is under the cursor.
local private, stitch = {pins = {}, frame = {GetFrameLevel = function() return 107 end}}, {artTop = 80}
local occupied
local hostData = {id = id, map = 1413, complete = false}
local hostProps = {data = readOnly(hostData), IsShown = native.IsShown, Hide = forbidden,
    GetFrameLevel = function() return 105 end}
local host = readOnly(hostProps)
local handIn = readOnly({data = readOnly({id = id, map = 1413, complete = true}),
    IsShown = function() return occupied end, u = .225, v = .47, Hide = forbidden})
function stitch.IsBuilt() return true end
function stitch.Rect(map) assert(map == zone); return .1, .6, .2, .8 end
function stitch.GetPinSet(name) assert(name == "quests"); return {pins = {host, handIn}} end
function stitch.PinSet(name, _, level) assert(name == "QuestieTogether" and level == 7); return private end
function stitch.AddPin(set, u, v, look)
    assert(set == private, "Only add to the party set")
    local pin = CreateFrame("Button", nil, canvas)
    pin.Icon, pin.u, pin.v = pin:CreateTexture(), u, v
    pin.Highlight = pin:CreateTexture()
    pin:SetSize(look.size, look.size)
    for _, tex in ipairs({pin.Icon, pin.Highlight}) do
        tex:SetTexture(look.texture)
        tex:SetTexCoord(unpack(look.coords))
    end
    pin.anchor, pin.SetPoint, pin.ClearAllPoints = {}, forbidden, forbidden
    set.pins[#set.pins + 1] = pin
    return pin
end
function stitch.RemovePin(set, pin)
    assert(set == private)
    for i, other in ipairs(set.pins) do
        if other == pin then
            table.remove(set.pins, i)
            pin:Hide()
            return
        end
    end
    error("Only remove party pins")
end
local options = {allQuests = true}
local view, hidden = "normal", false
function stitch.WorldPinsHidden(key) assert(key == "quests"); return hidden end
-- The four-part OpenMap hotfix label must not disable the stitched view.
OpenMap = {version = "v0.8.19.1", MapStitch = stitch, GetModule = function(_, module)
    assert(module == "worldmap")
    return {IsStitched = function() return view == "normal" end, db = options,
        PadViewOn = function() return view == "controller" end,
        OwnViewOn = function() return view == "combat" end,
        OwnCanvas = function() if view == "combat" then return canvas, zoom, 9200 end end}
end}
mapID, tracked = 1454, id
b = check(.25, .45, true)
assert(private.pins[1] == b and math.abs(b.u - .225) < .0001 and math.abs(b.v - .47) < .0001)
art(b, true)
assert(not b.scripts.OnClick and not b.clicks, "Stitched pins must leave drag and zoom handling to OpenMap")
tracked = nil
check(.25, .45, true)
art(b, false)
b:OnClick("MiddleButton")
assert(clicks == 6 and menus == 1)
shift = true
b:OnClick()
shift = false
assert(clicks == 6 and menus == 2)
b:OnClick() -- OpenMap's map and controller both omit the button name.
assert(clicks == 7 and focused == id)
art(b, true)
b:OnClick()
assert(clicks == 8 and not focused)
art(b, false)
ns.DaylightJournal, journal.events = journal, {}
b.scripts.OnEnter(b)
target = b
assert(not canvasClick(WorldMapFrame, "LeftButton"))
assert(canvasClick(WorldMapFrame, "RightButton"))
assert(menus == 3 and clicks == 8 and not focused)
occupied = true
check(nil, nil, true)
assert(#private.pins == 0)
assert(not canvasClick(WorldMapFrame, "RightButton") and not ns.MapMenus.lastError)
target = nil
assert(#journal.events == 2 and journal.events[1] == id and journal.events[2] == false)
occupied = false
b = check(.25, .45, true)
art(b, false)
tracked = id
hidden = true
check(nil, nil, true)
assert(#private.pins == 0)
assert(#journal.events == 2, "Removing a focused pin without a hover must not clear Daylight's row")
ns.DaylightJournal = nil
b:OnClick()
assert(clicks == 8 and menus == 3, "A recycled OpenMap button dispatched an action")
hidden, view = false, "controller"
assert(check(.25, .45, true) == private.pins[1])
view = "combat"
assert(check(.25, .45, true) == private.pins[1])
view = "normal"
options.allQuests = false
check(nil, nil, true)
assert(#private.pins == 0)
options.allQuests = true
me.quests[id], C_Map = quest(1), nil
check() -- The host alone supplies a matching personal marker.
assert(#private.pins == 0)
hostProps.u, hostProps.v, stitch.iconScale = .225, .47, .6
b = check(.25, .45, true)
assert(private.pins[1] == b and b.level > host:GetFrameLevel() and b:GetScale() == 1)
art(b, true)
-- OpenMap can still have a cached in-progress pin at the hand-in.
function C_QuestLog.ReadyForTurnIn(q) return q == id end
check(nil, nil, true)
assert(#private.pins == 0 and not hostData.complete)
C_QuestLog.ReadyForTurnIn = nil
art(check(.25, .45, true), true)
hostData.complete = true
check(nil, nil, true)
hostProps.u, hostProps.v = nil, nil
me.quests[id] = quest(5)
assert(check(.25, .45):GetScale() == .6)
ns.active = false
check()
assert(#private.pins == 0)

-- An Unholy Alliance in The Barrens. One spawn anchors the badge even
-- with no icon layer. Its other spawns must not turn into a search area.
id, tracked, focused, mapID = 6521, nil, nil, 1413
ns.active, ns.session = true, {}
profile.enabled = false
me.quests, ally.quests = {}, {[id] = {title = "An Unholy Alliance",
    objectives = {{kind = "item", have = 0, need = 1}}}}
local patrol = {{46.2,90.2}, {47.8,90.6}, {48,92.4}, {48.2,92.6},
    {48.4,95.4}, {48.4,95.6}, {48.6,95.4}, {48.6,95.6}}
local source = {Id = 12865, Spawns = {[17] = patrol}}
local data = {Id = id, ObjectiveData = {{Id = 17009, Type = "item", spawnList = {source}}}}
local hostIcons, extraIcons = {}, {}
local mods = {
    QuestieDB = {GetQuest = function(q) if q == id then return data end end},
    QuestieCompat = {IsQuestSequenced = function() return false end},
    ZoneDB = {GetUiMapIdByAreaId = function(_, area) if area == 17 then return 1413 end end},
    QuestieMap = {GetFramesForQuest = function() return hostIcons end},
    QuestieLib = {GetSpawnDistance = function(a, b)
        return math.sqrt(((a[1]-b[1])*1.5)^2 + (a[2]-b[2])^2)
    end},
}
function ns:Module(name) return mods[name] end
ns.PartyPins.Locations = databaseLocations
function ns.PartyPins:Frames() return extraIcons end
width, height, zoom = 12000, 4000/.6, 1
b = check(.462, .902)
b.scripts.OnEnter(b)
art(b, false)
assert(not ns.PartyFocus:FocusedID())

-- Questie can add, hide, replace or remove icons while the cursor stays
-- still. Only unfinished objectives on the badge's map should glow.
local function icon()
    local f = {UiMapID = 1413, changes = 0, data = {Id = id, ObjectiveIndex = 1, Type = "item",
        ObjectiveData = {Index = 1, IsPartyObjective = true}}}
    function f:SetHoverHighlight(on)
        self.changes = self.changes + 1
        self.questLogHovered = on
    end
    return f
end
local first, extra = icon(), icon()
extra.data.ObjectiveData.QuestieTogether = true
local ignored = {mini = icon(), hidden = icon(), old = icon(), other = icon(), recycled = icon(),
    complete = icon(), source = icon(), invisible = icon(), faded = icon(), finisher = icon(), wrong = icon()}
ignored.mini.miniMapIcon, ignored.hidden.hidden, ignored.old._needsUnload = true, true, true
ignored.other.UiMapID, ignored.recycled.data.Id, ignored.complete.data.ObjectiveIndex = 1454, 123, 2
ignored.source.data.ObjectiveData.IsSourceItem = true
ignored.invisible.IsShown = function() return false end
ignored.faded.texture, ignored.finisher.data.ObjectiveData, ignored.wrong.data.Type = {a = 0}, nil, "event"
for key, f in pairs(ignored) do hostIcons[key] = f end
hostIcons.first, extraIcons[1] = first, extra
profile.enabled, profile.showPartyQuestObjectives, profile.iconTheme = true, true, "blizzard"
check(.462, .902, true)
assert(first.changes + extra.changes == 0)
for _, theme in ipairs({"questie", "pfquest", "custom"}) do
    profile.iconTheme = theme
    for _, z in ipairs({.5, 1, 2, 8, 1}) do
        zoom = z
        assert(check(.462, .902, true) == b)
        assert(first.questLogHovered and extra.questLogHovered)
        assert(first.changes == 1 and extra.changes == 1, "Zoom toggled the icon glow")
    end
end
for key, f in pairs(ignored) do assert(f.changes == 0, key) end
for _, key in ipairs({"enableMapIcons", "enableObjectives", "enabled", "showPartyQuestObjectives"}) do
    profile[key] = false
    check(.462, .902, true)
    assert(not first.questLogHovered and not extra.questLogHovered, key)
    profile[key] = true
    check(.462, .902, true)
    assert(first.questLogHovered and extra.questLogHovered)
end
hostIcons, extraIcons = {}, {}
check(.462, .902, true)
assert(not first.questLogHovered and not extra.questLogHovered)
hostIcons.first = first
check(.462, .902, true)
assert(first.questLogHovered)
b:OnClick()
b.scripts.OnLeave(b)
art(b, true)
assert(first.questLogHovered, "Selected badge lost its glow on leave")
b:OnClick()
assert(not first.questLogHovered)
-- The standard map uses the same real icons without a stitched canvas.
local stitchedMap = OpenMap
OpenMap = nil
b = check(.462, .902, true)
b.scripts.OnEnter(b)
assert(first.questLogHovered)
b.scripts.OnLeave(b)
assert(not first.questLogHovered)
b.scripts.OnEnter(b)
open = false
check(nil, nil, true)
assert(not first.questLogHovered)
ns.active = false
check()

-- Warsong Supplies. Three stops have been visited, and the active
-- three-dot POI is now the rope. Its first DB spawn is in another camp.
id, zone, mapID, open, ns.active, ns.session = 6571, 1440, 1440, true, true, {}
local function supplies(a, b, c, rope)
    local q = {title = "Warsong Supplies", objectives = {}}
    for i, have in ipairs({a, b, c, rope}) do
        q.objectives[i] = {kind = "item", have = have, need = 1, done = have == 1}
    end
    return q
end
local function supplyIcon(i)
    local f = icon()
    f.UiMapID, f.data.ObjectiveIndex, f.data.ObjectiveData.Index = zone, i, i
    return f
end
hostIcons, extraIcons = {supplyIcon(1), supplyIcon(2), supplyIcon(3), supplyIcon(4)}, {}
function ns.PartyPins:Locations(questID, index)
    assert(questID == id)
    if index == 4 then return {{40.41, 32.15, map = zone}} end
    return {{index == 3 and 67 or 73, 53, map = zone}}
end
me.quests, ally.quests = {[id] = supplies(0, 0, 0, 0)}, {[id] = supplies(0, 0, 0, 0)}
hostStyle, objectiveX = 1, .73
check(.73, .53)
for _, x in ipairs({.67, .79, .54}) do
    objectiveX = x
    sites = camps(true)
end
assert(sites[.73] and sites[.67] and sites[.79] and sites[.54])
click(sites[.54], "LeftButton")
for _, button in pairs(sites) do art(button, true) end
for _, f in ipairs(hostIcons) do assert(f.questLogHovered) end
me.quests[id] = supplies(1, 1, 1, 0)
sites = camps()
assert(sites[.73] and sites[.67] and sites[.79] and sites[.54], "Mira still needs the other supplies")
ally.quests[id] = supplies(1, 1, 0, 0)
sites = camps()
assert(sites[.67] and sites[.54] and not sites[.73], "Keep the known oil camp while Mira needs oil")
ally.quests[id] = supplies(1, 1, 1, 0)
b = check(.54, .53)
art(b, true)
for i, f in ipairs(hostIcons) do
    assert((not not f.questLogHovered) == (i == 4), "Only the rope should glow")
end
me.quests[id].ready, me.quests[id].objectives = true, {}
check(.54, .53) -- Still needed by Mira after the player's turn-in becomes available.
ally.quests[id] = supplies(1, 1, 1, 1)
check()
assert(not hostIcons[4].questLogHovered)

-- Progress can arrive before the map moves. The old POI must not
-- become another remembered rope camp during the intervening refresh.
for _, together in ipairs({true, false}) do
    ns.session, objectiveX = {}, .67
    me.quests[id], ally.quests[id] = supplies(1, 1, 0, 0), supplies(1, 1, 0, 0)
    check(.67, .53)
    me.quests[id] = supplies(1, 1, 1, 0)
    if together then ally.quests[id] = supplies(1, 1, 1, 0) end
    refresh()
    objectiveX, hostX, hostY = .54, .67, .53
    check(.67, .53, true) -- The displayed pin is one redraw behind.
    hostX, hostY = nil, nil
    if not together then
        sites = camps(true)
        assert(sites[.67] and sites[.54])
        ally.quests[id] = supplies(1, 1, 1, 0)
    end
    check(.54, .53)
end
-- The POI can also stay in the same camp as both players advance.
ns.session, me.quests[id], ally.quests[id] = {}, supplies(1, 1, 0, 0), supplies(1, 1, 0, 0)
check(.54, .53)
me.quests[id], ally.quests[id] = supplies(1, 1, 1, 0), supplies(1, 1, 1, 0)
check(.54, .53)
me.quests[id].ready = true
check(.54, .53)
-- Without a live POI the fallback must move to the remaining slot too.
ns.session, me.quests, ally.quests[id] = {}, {}, supplies(0, 0, 0, 0)
check(.73, .53)
ally.quests[id] = supplies(1, 1, 1, 0)
check(.4041, .3215)
ally.quests[id] = supplies(1, 1, 1, 1)
check()

-- Screecher Spirits is filed under Tanaris. The Vale Screechers are
-- extra targets in Feralas for the one real "spirits collected" slot.
-- We alone have the quest, but it is in the local Party quests section.
assert(loadfile("PartyLocation.lua"))("QuestieTogether", ns)
id, zone, mapID, ns.session, objectiveX = 3520, 1444, 1444, {}, .48
tracked, focused, hostStyle = id, nil, 1
ns.settings.partySection, ns.settings.localPartyQuests = true, true
local here, lookups = 357, 0
mods.QuestiePlayer = {GetCurrentZoneId = function() return here end}
function mods.ZoneDB:GetAreaIdByName(name) if name == "Tanaris" then return 440 end end
function ns.PartyPins:Locations() lookups = lookups + 1; return {} end
local special = {Id = 5307, Type = "monster", Index = 65, questId = id, RealObjectiveIndex = 0,
    isSpecial = true, spawnList = {{Spawns = {[357] = {{48,53}}}}}}
data = {Id = id, zoneOrSort = 440, SpecialObjectives = {special}, ObjectiveData = {{Id = 8612, Type = "monster"}}}
local spirits = {title = "Screecher Spirits", header = "Tanaris", objectives = {{kind = "monster", have = 0, need = 3}}}
me.quests, ally.quests = {[id] = spirits}, {}
local spirit, screecher = icon(), icon()
hostIcons = {spirit, screecher}
for _, f in ipairs(hostIcons) do
    f.UiMapID, f.data.Type, f.data.QuestData = zone, "monster", data
end
spirit.data.ObjectiveData = {Index = 1, Type = "monster", Id = 8612}
screecher.data.ObjectiveIndex, screecher.data.ObjectiveData = 0, special
b = check(.48, .53)
local row = ns.byID[id]
assert(row.localQuest and not row.shared and row.holders == 1 and ns.PartyFocus:ShouldGroup(row))
assert(pins:CanMark(row) and not next(ns.PartyPins:Goals(row)) and not pins:MapForQuest(id))
art(b, true)
assert(spirit.questLogHovered and screecher.questLogHovered)
tracked = nil
b = check(.48, .53, true)
assert(not spirit.questLogHovered and not screecher.questLogHovered)
click(b, "LeftButton")
assert(spirit.questLogHovered and screecher.questLogHovered)
local badge = setmetatable({icon = CreateFrame("Texture")}, widget)
pins:StyleBadge(badge, true)
assert(badge.icon.texture == focusedTexture and badge.icon.texture == b.Icon.texture)
assert(badge.disc.atlas == selectedFace and badge.disc.atlas == b.disc.atlas and badge.qtgGlow:IsShown())
-- No guessing on multi-objective quests. A real link only follows its own slot.
data.ObjectiveData[2] = {Id = 123, Type = "monster"}
for _, index in ipairs({0, 1, 2}) do
    special.RealObjectiveIndex = index
    check(.48, .53, true)
    assert(spirit.questLogHovered and (not not screecher.questLogHovered) == (index == 1))
end
data.ObjectiveData[2], special.RealObjectiveIndex = nil, 0
-- Questie's party copy uses the offset as its frame index and drops
-- RealObjectiveIndex. It must still belong to this exact extra target.
local copy = {Index = 65, Id = 5307, Type = "monster", IsPartyObjective = true}
screecher.data.ObjectiveIndex, screecher.data.ObjectiveData = 65, copy
check(.48, .53, true)
assert(screecher.questLogHovered)
copy.Id = 123
check(.48, .53, true)
assert(not screecher.questLogHovered)
screecher.data.ObjectiveIndex, screecher.data.ObjectiveData = 0, special
click(b, "LeftButton")
pins:StyleBadge(badge, false)
assert(badge.icon.texture == partyTexture and not badge.icon.desaturated and not badge.qtgGlow:IsShown())
assert(not badge.disc:IsShown())
-- Never manufacture additional camps or cover a turn-in or waypoint.
objectiveX = .52
check(.52, .53, true)
for _, style in ipairs({2, 3}) do hostStyle = style; check(nil, nil, true) end
hostStyle, hideHost = 1, true
check(nil, nil, true)
hideHost, mapID = false, 1446
check(nil, nil, true)
assert(pins:CanMark(row), "The Tanaris log row must not depend on browsing Feralas")
OpenMap, hostData.id, hostData.map, hostData.complete = stitchedMap, id, zone, false
hostProps.u, hostProps.v = .34, .518
assert(check(.48, .53, true) == private.pins[1])
hostData.complete = true
check(nil, nil, true)
OpenMap, mapID = nil, zone
assert(lookups == 0, "Personal POIs should not seed database fallbacks")
for _, key in ipairs({"partySection", "partyPins", "enabled"}) do
    ns.settings[key] = false
    check()
    assert(not pins:CanMark(ns.byID[id]))
    ns.settings[key] = true
end
poi = "0"
check()
assert(not pins:CanMark(ns.byID[id]))
poi, here = "1", 17
check()
assert(not pins:CanMark(ns.byID[id]))
here, spirits.objectives[1].have = 357, 3
check()
assert(not pins:CanMark(ns.byID[id]))
spirits.objectives[1].have, spirits.ready = 0, true
check()
assert(not pins:CanMark(ns.byID[id]))
-- A friend moves ahead, then we catch up, without changing map focus.
-- The decoration follows the actual chain under shared-first sorting and
-- a manual pin. Hover still opens the normal numbered quest-chain tooltip.
do
    local later = 90001
    spirits.ready, parents[later], ns.pins = nil, {id}, {[id] = true}
    local original = check(.52, .53)
    ally.quests[later] = {title = "A later step", objectives = {}}
    b = check(.52, .53)
    assert(b == original and ns.byID[id].rank == 0 and ns.byID[id].chain.index == 1)
    local arrows = assert(b.qtgChevrons)
    assert(#arrows == 8 and not b.qtgFocused)
    for i, line in ipairs(arrows) do
        assert(line:IsShown() and line.x2 > line.x1 and line.x1 > -12 and line.y1 < 10)
        if i <= 4 then assert(line.level == 0 and line.thickness == 4 and line.r < .2)
        else assert(line.level == 1 and line.thickness == 2 and line.r == 1) end
    end
    b.scripts.OnEnter(b)
    local text = table.concat(GameTooltip.lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    assert(text:find("Quest chain") and text:find("Screecher Spirits.-You") and text:find("A later step.-Mira"), text)
    b.scripts.OnLeave(b)
    click(b, "LeftButton")
    art(b, true)
    assert(b.qtgChevrons == arrows and arrows[1]:IsShown())
    ally.quests[later], ally.quests[id] = nil, spirits
    assert(check(.52, .53) == b)
    art(b, true)
    for _, line in ipairs(arrows) do assert(not line:IsShown()) end
    ally.quests[id], ally.quests[later] = nil, {title = "A later step", objectives = {}}
    check(.52, .53)
    assert(b.qtgChevrons == arrows and arrows[1]:IsShown())
    -- Show the same camp in OpenMap's stitched coordinates.
    OpenMap, hostData.complete, hostProps.u = stitchedMap, false, .36
    local stitched = check(.52, .53, true)
    assert(stitched.qtgChevrons[1]:IsShown() and not arrows[1]:IsShown())
    stitched.scripts.OnEnter(stitched)
    assert(GameTooltip.owner == stitched and table.concat(GameTooltip.lines, " "):find("A later step"))
    stitched.scripts.OnLeave(stitched)
    OpenMap, ns.pins, focused, ally.quests[later], parents[later] = nil, nil, nil, nil, nil
    ns.session = {}
end
-- A final holder after a teammate's hand-in retains both known sites.
spirits.ready, ally.quests[id] = nil, spirits
check(.52, .53)
objectiveX = .62
sites = camps(true)
assert(sites[.52] and sites[.62])
ally.quests[id] = nil
sites = camps()
assert(sites[.52] and sites[.62] and pins:CanMark(ns.byID[id]))

-- Elixir of Pain (501) has Mountain Lion Blood sources in both Hillsbrad
-- and Alterac. The visible quest pin can disagree with the zone lookup.
do
    id, zone, mapID, ns.session = 501, 1424, 1424, {}
    tracked, focused, hostStyle, hostX, hostY = id, nil, 1, .49, .14
    hostIcons, extraIcons = {}, {}
    local function blood()
        return {title = "Elixir of Pain", objectives = {
            {kind = "item", label = "Mountain Lion Blood", have = 2, need = 10}}}
    end
    me.quests, ally.quests = {[id] = blood()}, {[id] = blood()}
    local raw = {questID = id, mapID = 1416, x = .42, y = .76, inProgress = true}
    local records = {raw}
    function C_QuestLog.GetQuestsOnMap(map) return map == zone and records or {} end
    function ns.PartyPins:Locations() return {{61, 35, map = zone}} end
    refresh()
    assert(ns.byID[id].objectives[1].count == "4/20" and pins:CanMark(ns.byID[id]))
    local selected = check(hostX, hostY, true)
    art(selected, true)
    assert(selected.level > native:GetFrameLevel())
    records = {}
    art(check(hostX, hostY, true), true)
    OpenMap, hideHost = stitchedMap, false
    function stitch.GetPinSet() return {pins = {}} end
    local stitched = check(hostX, hostY, true)
    assert(stitched.qtgStitch and stitched.level > native:GetFrameLevel())
    art(stitched, true)
    OpenMap = nil
    raw.mapID, raw.x, raw.y, raw.inProgress = zone, hostX, hostY, false
    records = {raw}
    check(hostX, hostY, true)
    hostStyle = 3
    check(.61, .35, true) -- Only the distant fallback. The turn-in keeps its spot.
    hostStyle, raw.inProgress = 1, true
    local secondStyle, secondX = 2, .50
    secondPin = readOnly({questID = id, GetPosition = function() return secondX, hostY end,
        Display = readOnly({GetFrameLevel = function() return 2681 end}),
        GetStyle = function() return secondStyle end, GetFrameLevel = function() return 2680 end})
    check(hostX, hostY, true) -- A nearby waypoint is a separate pin.
    secondStyle = 1
    sites = camps(true)
    assert(sites[hostX] and sites[secondX] and sites[secondX].level > 2681)
    art(sites[hostX], true)
    art(sites[secondX], true)
    records[2] = {questID = id, mapID = zone, x = secondX, y = hostY, inProgress = true}
    sites = camps(true)
    assert(sites[hostX] and sites[secondX], "Only remembered camps may merge nearby positions")
    secondX = hostX
    assert(check(hostX, hostY, true).level > 2681) -- One badge above both pins.
    secondStyle = 2
    check(nil, nil, true) -- Never cover a waypoint at the exact position.
    secondPin, records, ns.session, hostStyle = nil, {}, {}, 2
    assert(check(.61, .35).level == 2021) -- No progress pin to cover.
    hostStyle = nil
    check(.61, .35, true) -- A position alone cannot identify an active objective.
    hostStyle = 1
    check(hostX, hostY, true)
    hideHost = true
    check(.61, .35, true) -- Do not remember the displaced position from a live pin.
    hideHost = false
    check(hostX, hostY, true)
    me.quests[id].ready, ally.quests[id].ready = true, true
    check()
end

-- A hand-in can be ready before IsComplete, the pin style and our
-- personal objective counters update. Only Mira's distant camp remains.
do
    id, ns.session, DaylightUI = 552, {}, {}
    local function rod(done)
        return {title = "Helcular's Revenge", ready = done, objectives = {
            {kind = "item", label = "Helcular's Rod", have = done and 1 or 0, need = 1}}}
    end
    me.quests, ally.quests = {[id] = rod(false)}, {[id] = rod(false)}
    function C_QuestLog.GetQuestsOnMap(map)
        if map ~= zone then return {} end
        return {{questID = id, mapID = zone, x = hostX, y = hostY, inProgress = false}}
    end
    hostX, hostY, hostStyle = .637, .195, 1
    check(hostX, hostY)
    assert(pins:CanMark(ns.byID[id]))
    function C_QuestLog.ReadyForTurnIn(q) return q == id end
    check(.61, .35, true)
    assert(not pins:CanMark(ns.byID[id]))
    hostStyle = 3
    local atlas = "UI-QuestIcon-TurnIn-Normal"
    display.Icon = readOnly({GetAtlas = function() return atlas end, SetVertexColor = forbidden})
    tracked = id
    check(.61, .35, true)
    assert(not layers[display] or not layers[display]:IsShown(), "Let WoW draw the focused hand-in")
    tracked = nil
    ally.quests[id] = rod(true)
    check()
    local mark = assert(layers[display])
    assert(mark:IsShown() and mark.flatten and mark.mouse == false and mark.anchor == display.Icon and mark.icon.atlas == atlas)
    assert(mark.icon.desaturated and mark.icon.g == .79 and mark.icon.b == 1)
    assert(mark.disc.anchor == native.NormalTexture and mark.disc.atlas == "UI-QuestPoi-QuestNumber")
    assert(mark.disc.desaturated and mark.disc.g == .79)
    tracked = id
    check(nil, nil, true)
    assert(not mark:IsShown(), "The blue layer masked a new gold selection")
    tracked = nil
    atlas = "UI-QuestPoiRecurring-QuestBangTurnIn"
    check(nil, nil, true)
    assert(not mark:IsShown(), "Covered a special hand-in icon")
    atlas = "UI-QuestIcon-TurnIn-Normal"
    check(nil, nil, true)
    assert(layers[display] == mark and mark:IsShown())
    hostStyle = 2
    check(nil, nil, true)
    assert(not mark:IsShown(), "A waypoint inherited the question mark")
    hostStyle = 3
    OpenMap, hostData.id, hostData.map, hostData.complete = stitchedMap, id, zone, true
    hostProps.questMark, hostProps.u, hostProps.v, hostProps.Icon = display.Icon, .4, .31, readOnly({})
    function stitch.GetPinSet() return {pins = {host}} end
    check(nil, nil, true)
    local stitchedMark = assert(layers[host])
    assert(stitchedMark.flatten and stitchedMark.anchor == hostProps.questMark and stitchedMark.icon.g == .79)
    assert(stitchedMark.disc.anchor == hostProps.Icon)
    hostData.complete = false
    check(nil, nil, true)
    assert(not stitchedMark:IsShown() and mark:IsShown())
    OpenMap = nil
    ally.quests[id] = nil
    check()
    assert(mark:IsShown(), "Handing in first must not change the second player's color")
    ns.session = {}
    check()
    assert(not mark:IsShown(), "A personal quest inherited the previous party's color")
    ally.quests[id] = rod(true)
    check()
    assert(mark:IsShown())
    hostStyle = 1
    check(nil, nil, true)
    assert(not mark:IsShown())
    C_QuestLog.ReadyForTurnIn, DaylightUI = nil, nil
    check(hostX, hostY, true)
end
-- The two badges overlap by 14 pixels. WoW must draw the gold disc,
-- people and hover as one button, above the entire blue badge.
do
    local other, level = 501, 2500
    width, height, zoom = 1000, 600, 1
    hostX, hostY, hostStyle = .5, .5, 1
    me.quests, ally.quests = {[id] = quest(2), [other] = quest(2)}, {[id] = quest(1), [other] = quest(1)}
    function C_QuestLog.GetQuestsOnMap() return {} end
    function stitch.GetPinSet() return {pins = {}} end
    secondPin = readOnly({questID = other, GetStyle = function() return 1 end,
        GetPosition = function() return .51, .5 end, GetFrameLevel = function() return level end})
    for _, stitchedView in ipairs({false, true}) do
        OpenMap = stitchedView and stitchedMap or nil
        tracked, ns.session, level = id, {}, 2500
        refresh()
        local left, right
        for _, button in ipairs(buttons) do
            if button:IsShown() then
                if button.qtgID == id then left = button else right = button end
            end
        end
        assert(left.qtgX == .5 and right.qtgX == .51 and right.qtgID == other)
        assert(left.level > right.level, "Focused badge shared the idle badge's frame level")
        assert(left.flatten and right.flatten, "Overlapping badges can interleave their textures")
        level = 2680
        refresh(true)
        assert(left.level > right.level and right.level > level)
        local raised = left.level
        refresh(true)
        assert(left.level == raised, "Repeated refresh raised the selected badge again")
        tracked = other
        refresh(true)
        art(left, false)
        art(right, true)
        assert(left.level == 2501 and right.level == 2681)
        tracked, level = nil, 2500
        refresh(true)
        assert(left.level == 2501 and right.level == left.level, "Clearing focus kept a raised badge")
    end
    ns.active = false
    check()
    assert(#private.pins == 0)
end
print("Blizzard party badges, per-objective cleanup, OpenMap zoom and themed highlights passed")
