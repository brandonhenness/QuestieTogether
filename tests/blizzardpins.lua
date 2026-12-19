-- Exercise the Blizzard layer independently of Questie's icon renderer.
-- Native quest pins and objective settings belong to the game.
local now, timers, writes = 0, {}, 0
local mapID, open, poi = 1413, true, "1"
local width, height, zoom = 1000, 600, 1
local tracked, focused, objectiveX, sources = nil, nil, .32, true
local turnX, turnY = .78, .14
local combat, shift, clicks, menus = false, false, 0, 0
local plainAtlas, focusAtlas = "UI-QuestPoi-QuestNumber", "UI-QuestPoi-QuestNumber-SuperTracked"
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
for _, file in ipairs({"Goals", "UI", "PartyPins"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
function ns.PartyPins:Locations(questID, index, goal)
    assert(questID == id and index == 1 and goal.kind == "item")
    if not sources then return {} end
    return {{25, 45, map = 1413, area = 17}}
end
ns.PartyFocus = {FocusedID = function() return focused end}
function ns.PartyFocus:Toggle(row, fromMap)
    assert(row == ns.byID[id] and fromMap == true, "Map clicks must target the latest row without navigating")
    clicks = clicks + 1
    if focused == id then focused = nil else focused = id end
end
function ns:Open(questID, b)
    assert(questID == id and b.qtgID == questID and b.qtgSession == self.session)
    menus = menus + 1
end
C_SuperTrack = {GetSuperTrackedQuestID = function() return tracked end, SetSuperTrackedQuestID = forbidden}
C_Map = {GetBestMapForUnit = function(unit) assert(unit == "player"); return 1413 end}

local native = readOnly({questID = id, GetQuestID = function() return id end,
    IsShown = function() return true end, Show = forbidden, Hide = forbidden, SetPoint = forbidden})
local canvas = readOnly({GetWidth = function() return width end, GetHeight = function() return height end,
    GetSize = function() return width, height end, GetEffectiveScale = function() return zoom end,
    GetFrameLevel = function() return 2000 end, IsShown = function() return open end})
UIParent = {GetEffectiveScale = function() return 1 end}
WorldMapFrame = readOnly({
    GetCanvas = function() return canvas end, GetMapID = function() return mapID end,
    IsShown = function() return open end, IsVisible = function() return open end,
    GetCanvasScale = function() return zoom end, GetGlobalPinScale = function() return 1 end,
    ScrollContainer = {Child = canvas}, HookScript = noop, AcquirePin = forbidden, RemovePin = forbidden,
    EnumeratePinsByTemplate = function(_, template)
        assert(template == "QuestPinTemplate")
        local show = mapID == 1413 and me.quests[id] and poi == "1"
        return function() if show then show = false; return native end end
    end,
})
C_QuestLog = {SetMapForQuestPOIs = forbidden, AddQuestWatch = forbidden, RemoveQuestWatch = forbidden}
function C_QuestLog.IsComplete(questID) return me.quests[questID] and me.quests[questID].ready end
function C_QuestLog.GetQuestsOnMap(map)
    local q = me.quests[id]
    if map ~= 1413 or not q then return {} end
    -- The quest's POI moves to its finisher when the local player is ready.
    return {{questID = id, mapID = map, inProgress = not q.ready, numObjectives = 1,
        x = q.ready and turnX or objectiveX, y = q.ready and turnY or .53}}
end

local buttons, areas, widget = {}, {}, {}
widget.__index = widget
function CreateFrame(kind, _, parent)
    local f = setmetatable({parent = parent, scripts = {}, shown = true}, widget)
    if kind == "Button" then buttons[#buttons + 1] = f end
    if kind == "Frame" then areas[#areas + 1] = f end
    return f
end
function widget:CreateTexture()
    self.fill = CreateFrame("Texture", nil, self)
    return self.fill
end
function widget:EnableMouse(on) self.mouse = on end
function widget:SetPoint(_, parent, _, x, y) self.anchor, self.dx, self.dy = parent, x, y end
function widget:SetScale(scale) self.scale = scale end
function widget:SetSize(w, h) self.w, self.h = w, h end
function widget:SetTexture(texture) self.texture = texture end
function widget:SetVertexColor(r, g, b, alpha) self.r, self.g, self.b, self.alpha = r, g, b, alpha end
function widget:SetAtlas(atlas) self.atlas = atlas end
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
    "SetFixedFrameLevel", "SetBlendMode",
    "SetHighlightTexture", "SetNormalTexture", "SetPassThroughButtons"}) do
    widget[name] = noop
end
function widget:SetFrameLevel(level) self.level = level end
function widget:CreateMaskTexture() return CreateFrame("Mask", nil, self) end
function widget:AddMaskTexture(mask) self.texture = assert(mask.texture) end
function widget:SetColorTexture(_, _, _, alpha) self.alpha = alpha end
function widget:CreateLine() return CreateFrame("Line", nil, self) end
function widget:SetThickness(v) self.thickness = v end
function widget:SetStartPoint(_, parent, x, y) self.sx, self.sy = x, y end
function widget:SetEndPoint(_, parent, x, y) self.ex, self.ey = x, y end
GameTooltip = {}
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:SetText(text) self.lines = {text} end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.owner, self.shown = nil, false end
function GameTooltip:IsShown() return self.shown end

assert(loadfile("BlizzardPins.lua"))("QuestieTogether", ns)
local pins = ns.BlizzardPins
local function positioned(f, x, y)
    local scale = f.scale or 1
    return f.anchor == canvas and math.abs(f.dx * scale / width - x) < .0001
        and math.abs(-f.dy * scale / height - y) < .0001
end
local function areaAt(x, y)
    local found
    for _, a in ipairs(areas) do
        if a:IsShown() then
            assert(x and not found and positioned(a, x, y), "Unexpected estimated area")
            assert(a.mouse == false and a.w > 0 and a.h > 0, "Search areas should allow clicks through")
            assert(a.fill.texture and a.fill.alpha > 0 and a.fill.alpha < 1, "Missing translucent area")
            local first, last = a.edges[1][1], a.edges[24][1]
            assert(first.thickness == 1.4 / zoom and first.sx == a.w / 2 and first.sy == 0)
            assert(math.abs(first.sx - last.ex) < .0001 and math.abs(first.sy - last.ey) < .0001)
            found = a
        end
    end
    assert(not x or found, "Missing estimated area")
    return found
end
local function check(x, y, tickOnly)
    if not tickOnly then
        ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
        ns.PartyPins:Refresh()
        pins:Refresh()
        drain()
    end
    now = now + 2
    pins:Tick(now)
    drain()
    assert(not pins.lastError, pins.lastError)
    assert(writes == 0, "Native pins, watches and CVars must remain untouched")
    local found
    for _, b in ipairs(buttons) do
        if b:IsShown() then
            assert(not found and b.qtgID == id and b.qtgMap == 1413, "Duplicate or stale Blizzard pin")
            found = b
        end
    end
    if not x then
        assert(not found and not GameTooltip.shown, "Unexpected party overlay")
        areaAt()
        return
    end
    assert(found, "Missing party overlay")
    assert(math.abs(found.qtgX - x) < .0001 and math.abs(found.qtgY - y) < .0001, "Wrong party objective position")
    if not found.qtgStitch then
        assert(positioned(found, x, y) and found.scale == 1 / zoom, "Pin did not follow the map")
    end
    return found
end

check() -- The game already shows the personal objective.
objectiveX = .31
check(nil, nil, true) -- Update the remembered position without a progress event.
me.quests[id] = quest(5)
local b = check(.31, .53) -- Keep the original objective beside the game's new turn-in.
assert(b.clicks == "LeftButtonUp,RightButtonUp" and b.Icon.atlas == plainAtlas and b.Icon.r == .52)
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
assert(clicks == 1 and focused == id and b.Icon.atlas == focusAtlas and b.Icon.r == 1)
areaAt(.25, .45)
b.scripts.OnEnter(b)
b.scripts.OnLeave(b)
areaAt(.25, .45)
click(b, "LeftButton")
assert(clicks == 2 and not focused and b.Icon.atlas == plainAtlas and b.Icon.r == .52)
areaAt()
-- An absent super-tracked atlas still leaves a distinct gold selection.
C_Texture = {GetAtlasInfo = function(name) if name ~= focusAtlas then return {} end end}
click(b, "LeftButton")
assert(b.Icon.atlas == plainAtlas and b.Icon.g == .82 and b.Icon.b == 0)
click(b, "LeftButton")
assert(clicks == 4 and b.Icon.b == 1 and not focused)
C_Texture = nil
turnX, turnY = .32, .535
pins:Refresh()
assert(b:IsShown() and b.qtgOffset == -24 and b.dx == .31 * width - 24, "Turn-in hid the remaining objective")
turnX, turnY = .78, .14
assert(check(.31, .53, true) == b and b.qtgOffset == 0)
b.scripts.OnEnter(b)
local text = table.concat(GameTooltip.lines, "\n")
assert(GameTooltip.owner == b and GameTooltip.shown and text:find("Harbor patrol") and text:find("Mira"))
assert(GameTooltip.lines[#GameTooltip.lines] == "Estimated search area")
ally.quests[id].objectives[1].have = 3
check(.31, .53)
assert(table.concat(GameTooltip.lines, " "):find("3/5"), "Stale hovered progress")
areaAt(.25, .45) -- The shade covers known spawns even when the badge is elsewhere.
b.scripts.OnLeave(b)
assert(not GameTooltip.owner)
areaAt()

tracked = id
check(.31, .53, true)
assert(b.Icon.atlas == focusAtlas)
areaAt(.25, .45)
width, height, zoom = 800, 450, 2
check(.31, .53, true)
areaAt(.25, .45)
tracked, focused = nil, id
me.quests[id] = nil
check(.31, .53)
areaAt(.25, .45)
sources, now = false, now + 16 -- Without spawn data, use the last working POI.
check(.31, .53, true)
areaAt(.31, .53)
mapID = 1454
check(nil, nil, true)
mapID = 1413
check(.31, .53, true)
areaAt(.31, .53)
open = false
check(nil, nil, true)
click(b, "LeftButton")
click(b, "RightButton")
assert(clicks == 4 and menus == 1)
assert(pins:MapForQuest(id) == 1413)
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
assert(b.Icon.atlas == plainAtlas and b.Icon.r == .52, "Pooled badge kept its old focus")
areaAt()
ns.settings.partyPins = false
check(nil, nil, true)
assert(not pins:MapForQuest(id))
ns.settings.partyPins = true
check(.25, .45, true)
profile.enabled, profile.enableObjectives, profile.enableMapIcons = true, true, true
profile.iconTheme = "pfquest"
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

-- A second camp is a separate site, even within one zone. While the
-- personal marker covers the new camp the first stays for the party.
me.quests[id], objectiveX = quest(1), .31
check()
objectiveX = .67
check(.31, .53, true)
me.quests[id] = quest(5)
ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
ns.PartyPins:Refresh()
pins:Refresh()
drain()
local camps = {}
for _, button in ipairs(buttons) do
    if button:IsShown() then camps[button.qtgX] = true end
end
assert(camps[.31] and camps[.67] and not camps[.78] and pins:Status():find("2 added by QT"))
ally.quests[id] = quest(5)
check()
ally.quests[id], me.quests[id] = quest(1), nil
check(.25, .45)

-- OpenMap keeps a continent visible even when another zone is under the cursor.
local private, stitch = {pins = {}}, {artTop = 80}
local host = readOnly({data = readOnly({id = id, map = 1413}), IsShown = native.IsShown, Hide = forbidden})
function stitch.IsBuilt() return true end
function stitch.Roots() return canvas end
function stitch.Size() return width, height end
function stitch.Rect(zone) assert(zone == 1413); return .1, .6, .2, .8 end
function stitch.GetPinSet(name) assert(name == "quests"); return {pins = {host}} end
function stitch.PinSet(name) assert(name == "QuestieTogether"); return private end
function stitch.AddPin(set, u, v)
    assert(set == private and #set.pins == 0, "Only add to the party set")
    local pin = CreateFrame("Button", nil, canvas)
    pin.Icon, pin.u, pin.v = pin:CreateTexture(), u, v
    pin.Highlight = pin:CreateTexture()
    set.pins[1] = pin
    return pin
end
function stitch.RemovePin(set, pin)
    assert(set == private and table.remove(set.pins) == pin, "Only remove party pins")
    pin:Hide()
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
assert(b.Icon.atlas == focusAtlas and b.Highlight.atlas == focusAtlas)
assert(not b.scripts.OnClick and not b.clicks, "Stitched pins must leave drag and zoom handling to OpenMap")
areaAt(.225, .47)
tracked = nil
check(.25, .45, true)
assert(b.Icon.atlas == plainAtlas and b.Highlight.atlas == plainAtlas)
areaAt()
b:OnClick("MiddleButton")
assert(clicks == 4 and menus == 1)
shift = true
b:OnClick()
shift = false
assert(clicks == 4 and menus == 2)
b:OnClick() -- OpenMap's map and controller both omit the button name.
assert(clicks == 5 and focused == id and b.Icon.atlas == focusAtlas)
areaAt(.225, .47)
b:OnClick()
assert(clicks == 6 and not focused and b.Icon.atlas == plainAtlas)
areaAt()
tracked = id
hidden = true
check(nil, nil, true)
assert(#private.pins == 0)
b:OnClick()
assert(clicks == 6 and menus == 2, "A recycled OpenMap button dispatched an action")
hidden, view = false, "controller"
assert(check(.25, .45, true) == private.pins[1])
areaAt(.225, .47)
view = "combat"
assert(check(.25, .45, true) == private.pins[1])
assert(areaAt(.225, .47).level == 9199)
view = "normal"
options.allQuests = false
check(nil, nil, true)
assert(#private.pins == 0)
options.allQuests = true
me.quests[id], C_Map = quest(1), nil
check() -- The host alone supplies a matching personal marker.
assert(#private.pins == 0)
me.quests[id] = quest(5)
check(.25, .45)
ns.active = false
check()
assert(#private.pins == 0)
print("Blizzard party map option, cached objectives, personal POIs, estimated areas, OpenMap and cleanup passed")
