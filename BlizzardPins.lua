local _, ns = ...
local Pins = {}
ns.BlizzardPins = Pins

-- The game's questPOI setting owns this layer. Never change the CVar,
-- watches, map providers, or personal pins (including the new turn-in).
local entries, shown, spare, session = {}, {}, {}, nil
local hovered, selected, areaKey, areas = nil, nil, nil, {}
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

local function noteNative(native, id, mapID, x, y, complete)
    local entry = id and entries[id]
    if not entry or not mapID then return end
    local key = id .. ":" .. mapID
    local sites = native[key] or {}
    native[key] = sites
    local active = entry.mine and not complete
    if active then sites.active = true end
    if not coord(x) or not coord(y) then return end
    sites[#sites + 1] = {x = x, y = y, active = active}
    if not active then return end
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
local function coverage(sites, pos)
    if not sites then return false end
    if sites.active and #sites == 0 then return true end
    local turnIn
    for _, other in ipairs(sites) do
        if nearby(other, pos.x, pos.y) then
            if other.active then return true end
            turnIn = other
        end
    end
    return false, turnIn
end

-- Query local QuestieDB only for missing badges and area hints. The first
-- position on a map is an actual spawn, never the midpoint of two camps.
local function locations(entry)
    local now = GetTime()
    if entry.points and now < entry.expires then return entry.points end
    local points = {}
    for index = 1, 32 do
        local goal = entry.goals[index]
        if goal then
            local list = read(ns.PartyPins.Locations, ns.PartyPins, entry.id, index, goal)
            for _, p in ipairs(list or {}) do
                if p.map and coord(p[1] / 100) and coord(p[2] / 100) then
                    local group = points[p.map] or {}
                    group[#group + 1] = {x = p[1] / 100, y = p[2] / 100}
                    points[p.map] = group
                end
            end
        end
    end
    entry.points, entry.expires = points, now + (next(points) and 15 or 5)
    return points
end

local function hideAreas()
    for _, a in ipairs(areas) do a:Hide() end
    areaKey = nil
end

-- WoW does not publish a teammate's polygon. Draw non-interactive,
-- explicitly estimated search areas around nearby known positions only.
local function pocket(canvas)
    local f = CreateFrame("Frame", nil, canvas)
    f.edges = {}
    f:EnableMouse(false)
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints(f)
    if f.CreateMaskTexture and fill.AddMaskTexture then
        local mask = f:CreateMaskTexture()
        mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(f)
        fill:SetColorTexture(.12, .56, 1, .24)
        fill:AddMaskTexture(mask)
    else
        fill:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        fill:SetVertexColor(.12, .56, 1, .24)
    end
    if f.CreateLine then
        for i = 1, 24 do
            local line = f:CreateLine(nil, "OVERLAY")
            line:SetColorTexture(.36, .78, 1, .76)
            local a, b = (i - 1) * math.pi / 12, i * math.pi / 12
            f.edges[i] = {line, math.cos(a), math.sin(a), math.cos(b), math.sin(b)}
        end
    end
    return f
end

local function project(s, mapID, x, y)
    if not s then return x, y, 1, 1 end
    local l, r, t, b = s.Rect(mapID)
    if l and r > l and b > t then return l + x * (r-l), t + y * (b-t), r-l, b-t end
end

local function shade(button)
    if not button then hideAreas() return end
    local id, zone, s = button.qtgID, button.qtgMap, button.qtgStitch
    local entry = entries[id]
    if not entry then hideAreas() return end
    local canvas = s and s.Roots() or WorldMapFrame:GetCanvas()
    local level = (s and s.artTop or canvas:GetFrameLevel()) + 1
    if s then
        local mod = OpenMap:GetModule("worldmap")
        if mod and mod.OwnCanvas then
            local own, _, icons = mod.OwnCanvas()
            if own and icons then level = math.max(1, icons - 1) end
        end
    end
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    if s then w, h = s.Size() end
    local scale = math.max(.01, canvas.GetEffectiveScale and canvas:GetEffectiveScale() or 1)
    local points = locations(entry)[zone] or empty
    if areaKey and areaKey.button == button and areaKey.points == points and areaKey.canvas == canvas
        and areaKey.scale == scale and areaKey.level == level and areaKey.w == w and areaKey.h == h then return end
    hideAreas()
    local groups = {}
    local function add(x, y)
        for _, g in ipairs(groups) do
            if math.abs(g.x - x) <= .045 and math.abs(g.y - y) <= .065 then
                g.rx = math.max(g.rx, math.abs(g.x - x) + .016)
                g.ry = math.max(g.ry, math.abs(g.y - y) + .024)
                return
            end
        end
        if #groups < 10 then groups[#groups + 1] = {x=x, y=y, rx=.022, ry=.033} end
    end
    for _, p in ipairs(points) do add(p.x, p.y) end
    if #groups == 0 then add(button.qtgX, button.qtgY) end
    for i, g in ipairs(groups) do
        local x, y, sx, sy = project(s, zone, g.x, g.y)
        if x then
            local f = areas[i] or pocket(canvas)
            areas[i] = f
            if f:GetParent() ~= canvas then f:SetParent(canvas) end
            local rx, ry = g.rx * w * sx, g.ry * h * sy
            f:ClearAllPoints()
            f:SetPoint("CENTER", canvas, "TOPLEFT", x*w, -y*h)
            f:SetSize(rx*2, ry*2)
            f:SetFrameLevel(level)
            for _, edge in ipairs(f.edges) do
                edge[1]:SetThickness(1.4 / scale)
                edge[1]:SetStartPoint("CENTER", f, rx * edge[2], ry * edge[3])
                edge[1]:SetEndPoint("CENTER", f, rx * edge[4], ry * edge[5])
            end
            f:Show()
        end
    end
    areaKey = {button=button, points=points, canvas=canvas, scale=scale, level=level, w=w, h=h}
end

local function leave(b)
    b.qtgRow = nil
    if hovered == b then
        hovered = nil
        -- Hover temporarily owns the area. Restore the selection on exit.
        if selected and selected:IsVisible() and enabled() then
            local ok, err = pcall(shade, selected)
            if not ok then Pins.lastError = tostring(err); hideAreas() end
        else
            hideAreas()
        end
    end
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

local function enter(b)
    local row = b.qtgSession == ns.session and ns.byID[b.qtgID]
    if not (enabled() and row and entries[row.id]) then return end
    hovered, b.qtgRow = b, row
    ns:ShowTooltip(b, row)
    if GameTooltip and GameTooltip.AddLine and GameTooltip:GetOwner() == b then
        GameTooltip:AddLine("Estimated search area", .45, .82, 1, true)
        GameTooltip:Show()
    end
    local ok, err = pcall(shade, b)
    if not ok then Pins.lastError = tostring(err); hideAreas() end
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

local badge = {atlas = "UI-QuestPoi-QuestNumber", texture = "Interface\\GossipFrame\\ActiveQuestIcon", size = 22}
local focusAtlas = "UI-QuestPoi-QuestNumber-SuperTracked"
local function setAtlas(t, atlas)
    if not t.SetAtlas or (C_Texture and C_Texture.GetAtlasInfo and not read(C_Texture.GetAtlasInfo, atlas)) then return false end
    local ok, result = pcall(t.SetAtlas, t, atlas)
    return ok and result ~= false
end

local function art(t, atlas, fallback)
    if not setAtlas(t, atlas) then t:SetTexture(fallback) end
end

local function style(b, focused)
    if b.qtgFocused == focused then return end
    local gold = focused and setAtlas(b.Icon, focusAtlas)
    if not gold then art(b.Icon, badge.atlas, badge.texture) end
    if b.Highlight then art(b.Highlight, gold and focusAtlas or badge.atlas, badge.texture) end
    if gold then b.Icon:SetVertexColor(1, 1, 1)
    elseif focused then b.Icon:SetVertexColor(1, .82, 0)
    else b.Icon:SetVertexColor(.52, .86, 1) end
    b.qtgFocused = focused
end

local function acquire(s, canvas, x, y, key)
    local b
    if s then
        if stitchOwner ~= s then
            stitchSet, stitchOwner = s.PinSet("QuestieTogether", 1, 4), s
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
            b.Icon:SetAllPoints(b)
            b:SetSize(22, 22)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", click)
        end
        b:SetFrameLevel(math.max(2008, canvas:GetFrameLevel() + 3))
    end
    if not b.qtgMark then
        b.qtgMark = b:CreateTexture(nil, "OVERLAY")
        b.qtgMark:SetPoint("CENTER", b, "CENTER")
        b.qtgMark:SetSize(16, 16)
        art(b.qtgMark, "Quest-In-Progress-Icon-yellow", "Interface\\GossipFrame\\IncompleteQuestIcon")
    end
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b.qtgScale, b.qtgOffset, b.qtgStitch, b.qtgSession = nil, nil, s, ns.session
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
    hideAreas()
end

local function stitched()
    local s = OpenMap and OpenMap.MapStitch
    if not (s and s.IsBuilt and s.IsBuilt() and s.PinSet and s.AddPin and s.RemovePin
        and s.Rect and s.Roots and s.Size and OpenMap.GetModule) then return end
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

-- A fallback badge often uses the exact same spawn as a Questie sword or
-- bag. Keep both clickable. Offset only our badge, never its map position.
local function besideQuestie(id, zone, pos)
    local profile = Questie and Questie.db and Questie.db.profile
    if not (profile and profile.enabled and profile.enableMapIcons and profile.enableObjectives) then return 0 end
    local function overlaps(frames)
        for _, icon in pairs(frames or empty) do
            if not icon.miniMapIcon and not icon.hidden and not icon._needsUnload and icon.UiMapID == zone
                and icon.x and icon.y and nearby(pos, icon.x / 100, icon.y / 100) then return true end
        end
    end
    local map = ns:Module("QuestieMap")
    if overlaps(ns.PartyPins:Frames(id)) or map and overlaps(read(map.GetFramesForQuest, map, id)) then
        return pos.x > .95 and -20 or 20
    end
    return 0
end

local function paint(map, mapID, native)
    local canvas = map.GetCanvas and map:GetCanvas()
    if not (canvas and mapID) then clear() return end
    local s, zoneOnly = stitched()
    if s and s.WorldPinsHidden and s.WorldPinsHidden("quests") then clear() return end
    if map.EnumeratePinsByTemplate then
        for pin in map:EnumeratePinsByTemplate("QuestPinTemplate") do
            if not pin.IsShown or pin:IsShown() then
                noteNative(native, read(pin.GetQuestID, pin) or pin.questID, mapID)
            end
        end
    end
    if s and s.GetPinSet then
        local set = s.GetPinSet("quests")
        for _, pin in ipairs(set and set.pins or {}) do
            local d = pin.data
            if d and entries[d.id] and d.map and pin:IsShown() then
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
        local covered, turnIn = coverage(native[prefix], pos)
        if covered then return end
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
        -- A turn-in at the same camp is a different action. Show it and
        -- the remaining player's work side by side until everyone finishes.
        local dx = turnIn and (turnIn.x > pos.x and -24 or 24) or besideQuestie(entry.id, zone, pos)
        if s then
            if b.anchor and b.qtgOffset ~= dx then
                b:ClearAllPoints()
                b:SetPoint("CENTER", b.anchor, "TOPLEFT", dx, 0)
            end
        else
            local scale = (map.GetGlobalPinScale and map:GetGlobalPinScale() or 1)
                / math.max(.01, map.GetCanvasScale and map:GetCanvasScale() or 1)
            local w, h = canvas:GetWidth(), canvas:GetHeight()
            if b.qtgScale ~= scale or b.qtgWidth ~= w or b.qtgHeight ~= h or b.qtgOffset ~= dx then
                b:SetScale(scale)
                b:ClearAllPoints()
                b:SetPoint("CENTER", canvas, "TOPLEFT", x * w / scale + dx, -y * h / scale)
                b.qtgScale, b.qtgWidth, b.qtgHeight = scale, w, h
            end
            b:Show()
        end
        b.qtgOffset, keep[key] = dx, true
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
        local here = native[entry.id .. ":" .. mapID]
        if (s and not zoneOnly) or (not entry.saved[mapID] and not (here and here.active)) then
            if not entry.points or now >= entry.expires then
                if budget > 0 then
                    locations(entry)
                    budget = budget - 1
                else
                    continuePaint()
                end
            end
            for zone, points in pairs(entry.points or empty) do
                local sites = native[entry.id .. ":" .. zone]
                if not entry.saved[zone] and not (sites and sites.active) then show(entry, zone, points[1], 1) end
            end
        end
    end
    for key, b in pairs(shown) do if not keep[key] then remove(key, b) end end
    if hovered and hovered.qtgRow ~= ns.byID[hovered.qtgID] and GameTooltip
        and GameTooltip:GetOwner() == hovered then enter(hovered) end
    shade(hovered or selected)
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
        local goals = ns.PartyPins:Goals(row)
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
    if personal then remember(mapID, native) end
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
