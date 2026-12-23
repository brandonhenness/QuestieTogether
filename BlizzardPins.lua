local addon, ns = ...
local Pins = {}
ns.BlizzardPins = Pins

-- The game's questPOI setting owns this layer. Never change the CVar,
-- watches, map providers, or personal pins (including the new turn-in).
local entries, shown, spare, session = {}, {}, {}, nil
local hovered, selected
local stitchSet, stitchOwner
local function enabled()
    if not (ns.active and not ns.preview and ns.settings and ns.settings.enabled and ns.settings.partyPins) then return false end
    local getter = C_CVar and C_CVar.GetCVar or GetCVar or C_CVar and C_CVar.GetCVarBool or GetCVarBool
    if not getter then return false end
    local ok, on = pcall(getter, "questPOI")
    return ok and not (issecretvalue and issecretvalue(on)) and (on == "1" or on == true or on == 1)
end

local function read(fn, ...)
    if not fn then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function coord(n)
    return not (issecretvalue and issecretvalue(n)) and type(n) == "number" and n >= 0 and n <= 1
end

local function working(row)
    local mine = row.players[1].quest
    if not mine or mine.ready or read(C_QuestLog and C_QuestLog.IsComplete, row.id) then return false end
    for _, o in ipairs(mine.objectives) do
        if not o.done and (not o.need or not o.have or o.have < o.need) then return true end
    end
    return false
end

-- Keep distinct objective sites as the native badge moves. Small coordinate
-- corrections belong to the same site. Never save a quest giver as a target.
local function nearby(a, x, y)
    return math.abs(a.x - x) < .018 and math.abs(a.y - y) < .027
end

local function noteNative(native, id, mapID, x, y, complete, displayOnly)
    if not id or not mapID then return end
    local entry = entries[id]
    local sites = native[mapID] or {active = {}}
    native[mapID] = sites
    local active = entry and entry.mine and not complete
    if active then sites.active[id] = true end
    if not coord(x) or not coord(y) then return end
    sites[#sites + 1] = {x = x, y = y, id = id}
    if not active or displayOnly then return end
    local saved = entry.saved[mapID] or {}
    entry.saved[mapID] = saved
    for _, site in ipairs(saved) do
        if nearby(site, x, y) then
            site.x, site.y = x, y
            return
        end
    end
    if #saved < 32 then saved[#saved + 1] = {x = x, y = y} end
end

local function remember(mapID, native)
    if not mapID or not C_QuestLog then return end
    local list = read(C_QuestLog.GetQuestsOnMap, mapID)
    for _, p in ipairs(list or {}) do
        if not p.isQuestStart and not p.isMapIndicatorQuest and coord(p.x) and coord(p.y)
            and (not p.mapID or p.mapID == mapID) then
            noteNative(native, p.questID, mapID, p.x, p.y, p.inProgress == false)
        end
    end
end

local empty = {}
-- Let a personal objective or hand-in own its spot. When the game moves
-- the pin away, the original objective can reappear at its exact location.
local function covered(sites, id, pos)
    if not sites then return false end
    local located
    for _, other in ipairs(sites) do
        if other.id == id then
            if nearby(other, pos.x, pos.y) then return true end
            located = true
        elseif math.abs(other.x - pos.x) < .001 and math.abs(other.y - pos.y) < .001 then
            return true
        end
    end
    return sites.active[id] and not located
end

-- Only the first known location on each map is needed for a missing badge.
local function locations(entry)
    local now = GetTime()
    if entry.points and now < entry.expires then return entry.points end
    local points = {}
    for index = 1, 32 do
        local goal = entry.goals[index]
        if goal then
            local list = read(ns.PartyPins.Locations, ns.PartyPins, entry.id, index, goal)
            for _, p in ipairs(list or {}) do
                if p.map and not points[p.map] and coord(p[1] / 100) and coord(p[2] / 100) then
                    points[p.map] = {x = p[1] / 100, y = p[2] / 100}
                end
            end
        end
    end
    entry.points, entry.expires = points, now + (next(points) and 15 or 5)
    return points
end

local function project(s, mapID, x, y)
    if not s then return x, y end
    local l, r, t, b = s.Rect(mapID)
    if l and r > l and b > t then return l + x * (r-l), t + y * (b-t) end
end

-- Questie owns the art and scale of each target. The badge is the
-- entire fallback when there are no matching world icons.
local function highlight()
    local b = hovered or selected
    local entry = b and b:IsVisible() and entries[b.qtgID]
    if entry and enabled() then
        ns.PartyFocus:MapHighlight(entry.id, b.qtgMap, entry.goals)
    else
        ns.PartyFocus:MapHighlight(nil)
    end
end

local function leave(b)
    b.qtgRow = nil
    if hovered == b or selected == b then
        if hovered == b then hovered = nil end
        if selected == b and not b:IsVisible() then selected = nil end
        highlight()
    end
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

local function enter(b)
    local row = b.qtgSession == ns.session and ns.byID[b.qtgID]
    if not (enabled() and row and entries[row.id]) then return end
    hovered, b.qtgRow = b, row
    ns:ShowTooltip(b, row)
    highlight()
end

local function click(b, button)
    if b.qtgSession ~= ns.session or shown[b.qtgKey] ~= b or not b:IsVisible()
        or not enabled() or InCombatLockdown() then return end
    local row = ns.byID[b.qtgID]
    if not row or not entries[row.id] then return end
    local left = button == "LeftButton" or (button == nil and b.qtgStitch)
    if button == "RightButton" or (left and b.qtgStitch and IsShiftKeyDown and IsShiftKeyDown()) then
        ns:Open(row.id, b)
    elseif left then
        ns.PartyFocus:Toggle(row, true)
        Pins:Refresh()
    end
end

-- The upper-right tile is the blue two-person symbol. Its transparent
-- margin leaves about 22 pixels of visible art on a 24-pixel button.
local badge = {texture = "Interface\\AddOns\\" .. addon .. "\\ObjectMarkers.tga", coords = {.5, 1, 0, .5}, size = 24}

local function style(b, focused)
    if b.qtgFocused == focused then return end
    local function tint(texture)
        texture:SetDesaturated(focused)
        if focused then texture:SetVertexColor(1, .82, .16)
        else texture:SetVertexColor(1, 1, 1) end
    end
    tint(b.Icon)
    if b.Highlight then tint(b.Highlight) end
    b.qtgFocused = focused
end

local function acquire(s, canvas, x, y, key)
    local b
    if s then
        if stitchOwner ~= s then
            stitchSet, stitchOwner = s.PinSet("QuestieTogether", 1, 7), s
        end
        b = s.AddPin(stitchSet, x, y, badge, {})
        -- OpenMap dispatches pin:OnClick() only for an actual left click
        -- (or controller press). It owns drags and right-click zoom, so
        -- Shift-click opens the party menu here.
        b.OnClick = click
    else
        b = table.remove(spare) or CreateFrame("Button", nil, canvas)
        if b:GetParent() ~= canvas then b:SetParent(canvas) end
        if not b.Icon then
            b.Icon = b:CreateTexture(nil, "ARTWORK")
            b.Highlight = b:CreateTexture(nil, "HIGHLIGHT")
            for _, texture in ipairs({b.Icon, b.Highlight}) do
                texture:SetAllPoints(b)
                texture:SetTexture(badge.texture)
                texture:SetTexCoord(unpack(badge.coords))
            end
            b.Highlight:SetBlendMode("ADD")
            b.Highlight:SetAlpha(.3)
            b:SetSize(badge.size, badge.size)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", click)
        end
        -- Above Questie's overlapping objective art, below its finishers.
        b:SetFrameLevel(math.max(2021, canvas:GetFrameLevel() + 3))
    end
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b.qtgScale, b.qtgStitch, b.qtgSession = nil, s, ns.session
    b.qtgSet, b.qtgKey, b.qtgFocused = s and stitchSet, key, nil
    return b
end

local function remove(key, b)
    if selected == b then selected = nil end
    shown[key], b.qtgKey, b.qtgID, b.qtgSession = nil, nil, nil, nil
    leave(b)
    if b.qtgStitch then
        b.qtgStitch.RemovePin(b.qtgSet, b)
    else
        b:Hide()
        spare[#spare + 1] = b
    end
end

local function clear()
    selected = nil
    for key, b in pairs(shown) do remove(key, b) end
    highlight()
end

local function stitched()
    local s = OpenMap and OpenMap.MapStitch
    if not (s and s.IsBuilt and s.IsBuilt() and s.PinSet and s.AddPin and s.RemovePin
        and s.Rect and OpenMap.GetModule) then return end
    local mod = OpenMap:GetModule("worldmap")
    if mod and ((mod.IsStitched and mod.IsStitched()) or (mod.PadViewOn and mod.PadViewOn())
        or (mod.OwnViewOn and mod.OwnViewOn())) then
        return s, mod.db and mod.db.allQuests == false
    end
end

local queued
local function continuePaint()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = nil
        if enabled() and WorldMapFrame and WorldMapFrame:IsShown() then Pins:Refresh() end
    end)
end

local function pinPosition(pin)
    if pin.GetPosition then
        local ok, x, y = pcall(pin.GetPosition, pin)
        if ok and coord(x) and coord(y) then return x, y end
    end
end

local function paint(map, mapID, native)
    local canvas = map.GetCanvas and map:GetCanvas()
    if not (canvas and mapID) then clear() return end
    local s, zoneOnly = stitched()
    if s and s.WorldPinsHidden and s.WorldPinsHidden("quests") then clear() return end
    if map.EnumeratePinsByTemplate then
        for pin in map:EnumeratePinsByTemplate("QuestPinTemplate") do
            if not pin.IsShown or pin:IsShown() then
                -- A displayed waypoint can differ from the quest site.
                -- Use it for overlap checks only.
                local x, y = pinPosition(pin)
                noteNative(native, read(pin.GetQuestID, pin) or pin.questID, mapID, x, y, nil, true)
            end
        end
    end
    if s and s.GetPinSet then
        local set = s.GetPinSet("quests")
        for _, pin in ipairs(set and set.pins or {}) do
            local d = pin.data
            if d and d.id and d.map and pin:IsShown() then
                local x, y
                if pin.u and pin.v then
                    local left, right, top, bottom = s.Rect(d.map)
                    if left and right > left and bottom > top then
                        x, y = (pin.u - left) / (right - left), (pin.v - top) / (bottom - top)
                    end
                end
                noteNative(native, d.id, d.map, x, y, d.complete)
            end
        end
    end
    local focus = ns.PartyFocus and ns.PartyFocus:FocusedID()
    local tracked = read(C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID)
    selected = nil
    local keep = {}
    local function show(entry, zone, pos, slot)
        if (not s or zoneOnly) and zone ~= mapID then return end
        local prefix = entry.id .. ":" .. zone
        if covered(native[zone], entry.id, pos) then return end
        local key = prefix .. ":" .. slot
        local x, y = project(s, zone, pos.x, pos.y)
        if not x then return end
        local b = shown[key]
        if b and (b.qtgStitch ~= s or b.qtgX ~= pos.x or b.qtgY ~= pos.y
            or not s and b:GetParent() ~= canvas) then
            remove(key, b)
            b = nil
        end
        if not b then
            b = acquire(s, canvas, x, y, key)
            b.qtgID, b.qtgMap, b.qtgX, b.qtgY = entry.id, zone, pos.x, pos.y
            shown[key] = b
        end
        -- OpenMap owns the anchor in stitched views.
        if not s then
            local scale = (map.GetGlobalPinScale and map:GetGlobalPinScale() or 1)
                / math.max(.01, map.GetCanvasScale and map:GetCanvasScale() or 1)
            local w, h = canvas:GetWidth(), canvas:GetHeight()
            if b.qtgScale ~= scale or b.qtgWidth ~= w or b.qtgHeight ~= h then
                b:SetScale(scale)
                b:ClearAllPoints()
                b:SetPoint("CENTER", canvas, "TOPLEFT", x * w / scale, -y * h / scale)
                b.qtgScale, b.qtgWidth, b.qtgHeight = scale, w, h
            end
            b:Show()
        end
        keep[key] = true
        local focused = entry.id == (focus or tracked)
        style(b, focused)
        if focused and (not selected or zone == mapID) then selected = b end
    end
    -- QuestieDB can need to build a whole spawn list. Spread cold lookups
    -- over frames and leave existing badges in place during a cache refresh.
    local budget, now = 4, GetTime()
    for _, entry in pairs(entries) do
        for zone, sites in pairs(entry.saved) do
            for i, pos in ipairs(sites) do show(entry, zone, pos, i) end
        end
        local here = native[mapID]
        if (s and not zoneOnly) or (not entry.saved[mapID] and not (here and here.active[entry.id])) then
            if not entry.points or now >= entry.expires then
                if budget > 0 then
                    locations(entry)
                    budget = budget - 1
                else
                    continuePaint()
                end
            end
            for zone, point in pairs(entry.points or empty) do
                local sites = native[zone]
                if not entry.saved[zone] and not (sites and sites.active[entry.id]) then show(entry, zone, point, 1) end
            end
        end
    end
    for key, b in pairs(shown) do if not keep[key] then remove(key, b) end end
    if hovered and hovered.qtgRow ~= ns.byID[hovered.qtgID] and GameTooltip
        and GameTooltip:GetOwner() == hovered then enter(hovered) end
    highlight()
end

local function refresh()
    local on = enabled()
    if not on or session ~= ns.session then
        clear()
        entries, session = {}, ns.session
        if not on then return end
    end
    local current, native, personal = {}, {}, false
    for _, row in ipairs(ns.rows) do
        local goals = ns.PartyPins:Goals(row, true)
        if next(goals) then
            local entry = entries[row.id] or {id = row.id, saved = {}}
            for index in pairs(entry.goals or empty) do
                if not goals[index] then entry.points = nil end
            end
            for index, goal in pairs(goals) do
                local old = entry.goals and entry.goals[index]
                if not old or old.kind ~= goal.kind or old.need ~= goal.need then entry.points = nil end
            end
            entry.goals, entry.mine = goals, working(row)
            personal = personal or row.mine
            current[row.id] = entry
        end
    end
    entries = current
    if not next(entries) then clear() return end
    local map = WorldMapFrame
    local open = map and map:IsShown()
    local mapID = open and map:GetMapID()
    local here = read(C_Map and C_Map.GetBestMapForUnit, "player")
    if personal and here and here ~= mapID then remember(here, native) end
    if not open then clear() return end
    remember(mapID, native)
    paint(map, mapID, native)
end

function Pins:Status()
    local prefix = "Blizzard party map  ·  "
    if not enabled() then return prefix .. "Quest Objectives off" end
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return prefix .. "Quest Objectives on" end
    local count = 0
    for _ in pairs(shown) do count = count + 1 end
    return prefix .. count .. " added by QT"
end

function Pins:MapForQuest(id)
    local entry = entries[id]
    if not entry or not enabled() then return end
    local here = read(C_Map and C_Map.GetBestMapForUnit, "player")
    local points = locations(entry)
    if here and (points[here] or entry.saved[here]) then return here end
    return next(entry.saved) or next(points)
end

function Pins:Refresh()
    local ok, err = pcall(refresh)
    if not ok then
        self.lastError = tostring(err)
        pcall(clear)
    end
end

-- Opening the map, switching zones, or toggling Quest Objectives does not
-- necessarily change anyone's counters. Never write back to either host.
local open, wasEnabled
function Pins:Tick()
    local on = enabled()
    local visible = on and WorldMapFrame and WorldMapFrame:IsShown()
    if visible or open or wasEnabled ~= on then self:Refresh() end
    open, wasEnabled = visible, on
end
