local addon, ns = ...
local Pins = {}
ns.BlizzardPins = Pins

-- The game's questPOI setting owns this layer. Never change the CVar,
-- watches, map providers, or personal pins (including the new turn-in).
local entries, shown, spare, session = {}, {}, {}, nil
local hovered, selected
local lastTipID, lastTipLines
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

local function working(row, goals)
    local mine = row.players[1].quest
    if not mine or mine.ready or read(C_QuestLog and C_QuestLog.IsComplete, row.id) then return false end
    local only
    for i, o in ipairs(mine.objectives) do
        if goals[i] and not o.done and (not o.need or not o.have or o.have < o.need) then
            if only then return true end
            only = i
        end
    end
    return only ~= nil, only
end

-- The journal can put a quest in Party quests even when only we hold
-- it. Follow that decision without treating anyone else as a holder.
local function markable(row)
    return row.mine and (row.shared or ns.PartyFocus:ShouldGroup(row))
end

-- The original zone row can be visible without the objective's map open.
function Pins:CanMark(row)
    if not (row and markable(row) and enabled()) then return false end
    local active = working(row, ns.PartyPins:Goals(row, true))
    return active
end

-- GetQuestsOnMap identifies the quest, not the objective. When a slot
-- closes, keep only camps known to belong to another unfinished slot.
-- The next map read supplies fresh positions even without QuestieDB.
local function updateGoals(entry, goals)
    local previous = entry.goals
    entry.goals = goals
    if not previous then return end
    local retired
    for i, old in pairs(previous) do
        local goal = goals[i]
        if not goal or old.kind ~= goal.kind or old.need ~= goal.need then
            retired = retired or {}
            retired[i] = true
        end
    end
    if retired then
        entry.points = nil
        for _, sites in pairs(entry.saved) do
            for _, site in ipairs(sites) do
                -- The map can lag a log update. Don't reassign the old
                -- position to the remaining objective before the pin moves.
                if not site.index or retired[site.index] then
                    site.currentOnly = true
                    entry.recheck = true
                end
            end
        end
    else
        for i in pairs(goals) do
            if not previous[i] then entry.points = nil end
        end
    end
end

-- Keep distinct objective sites as the native badge moves. Small coordinate
-- corrections belong to the same site. Never save a quest giver as a target.
local function nearby(a, x, y)
    return math.abs(a.x - x) < .018 and math.abs(a.y - y) < .027
end

local function noteNative(native, id, mapID, x, y, complete, pin, displayOnly)
    if not id or not mapID then return end
    local entry = entries[id]
    local sites = native[mapID] or {active = {}, current = {}}
    native[mapID] = sites
    local active = entry and entry.mine and not complete
    if active then sites.active[id] = true end
    if not coord(x) or not coord(y) then return end
    sites[#sites + 1] = {x = x, y = y, id = id, active = active, pin = pin}
    if not active or displayOnly then return end
    local saved = entry.saved[mapID] or {}
    entry.saved[mapID] = saved
    for _, site in ipairs(saved) do
        if nearby(site, x, y) then
            site.x, site.y = x, y
            sites.current[site] = true
            return
        end
    end
    if #saved < 32 then
        local site = {x = x, y = y, index = entry.only}
        saved[#saved + 1] = site
        sites.current[site] = true
    end
end

local function prune(entry, native)
    for zone, saved in pairs(entry.saved) do
        local sites = native[zone]
        for i = #saved, 1, -1 do
            local site = saved[i]
            if sites and sites.current[site] then
                site.last = entry.only
            else
                -- A delayed map move can leave an old site under a new
                -- count. Only commit that last slot if it stayed here
                -- through our hand-in and a teammate still needs it.
                if not entry.mine and site.last and entry.goals[site.last] then
                    site.index, site.currentOnly = site.last, nil
                end
                site.last = nil
                if site.currentOnly and not entry.recheck then table.remove(saved, i) end
            end
        end
        if not saved[1] then entry.saved[zone] = nil end
    end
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
-- Only use proximity for remembered camps. Two displayed pins can be
-- close together, including an objective and a waypoint for the same ID.
local function canPlace(sites, entry, pos, pin)
    if not pin then
        if entry.nativeOnly or (pos.currentOnly and not (sites and sites.current[pos])) then return false end
        if not sites then return true end
    end
    local located
    for _, other in ipairs(sites) do
        if not pin and other.id == entry.id then
            if nearby(other, pos.x, pos.y) and
                (not entry.mark or not other.active or other.pin or sites.enumerated) then return false end
            if other.display and nearby(other.display, pos.x, pos.y) then return false end
            located = true
        end
        local point = other.display or other
        if (other.id ~= entry.id or (other.pin and not other.active))
            and math.abs(point.x - pos.x) < .001 and math.abs(point.y - pos.y) < .001 then
            return false
        end
    end
    return pin ~= nil or located or not sites.active[entry.id]
end

-- Keep one fallback per map. An indexed spawn can also confirm that an
-- older camp still has work, even if the current pin is somewhere else.
local function locations(entry)
    local now = GetTime()
    if entry.points and now < entry.expires then return entry.points end
    local points = {}
    for index = 1, 32 do
        local goal = entry.goals[index]
        if goal then
            local list = read(ns.PartyPins.Locations, ns.PartyPins, entry.id, index, goal)
            for _, p in ipairs(list or {}) do
                local x, y = p[1] / 100, p[2] / 100
                if p.map and coord(x) and coord(y) then
                    points[p.map] = points[p.map] or {x = x, y = y}
                    if entry.recheck then
                        for _, site in ipairs(entry.saved[p.map] or empty) do
                            if site.currentOnly and nearby(site, x, y) then
                                site.index, site.currentOnly = index, nil
                            end
                        end
                    end
                end
            end
        end
    end
    entry.recheck = nil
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

-- Our badge receives the pointer instead of the underlying quest pin.
-- Tell Daylight's journal directly, without firing Blizzard's map events.
local function journalHover(id)
    local journal = ns.DaylightJournal
    if journal and journal.MapHover then journal:MapHover(id) end
end

local function leave(b)
    b.qtgRow = nil
    if hovered == b or selected == b then
        if hovered == b then
            hovered = nil
            journalHover(nil)
        end
        if selected == b and not b:IsVisible() then selected = nil end
        highlight()
    end
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

local function enter(b)
    local row = b.qtgSession == ns.session and ns.byID[b.qtgID]
    if not (enabled() and row and entries[row.id] and shown[b.qtgKey] == b and b:IsVisible()) then return end
    local changed = hovered ~= b
    hovered, b.qtgRow = b, row
    if changed then journalHover(row.id) end
    -- A tooltip skin can draw fewer lines than it received. Keep just the
    -- badge ID and line count for /qtg status, even after closing the map.
    lastTipID, lastTipLines = row.id, nil
    ns:ShowTooltip(b, row)
    local tip = GameTooltip
    if tip and read(tip.GetOwner, tip) == b then lastTipLines = read(tip.NumLines, tip) end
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

local function tint(texture, focused)
    texture:SetDesaturated(focused)
    if focused then texture:SetVertexColor(1, .82, .16)
    else texture:SetVertexColor(1, 1, 1) end
end

-- Draw a small outlined » in the lower right. Lines scale with the icon
-- and leave its click target, drag handling and quest-chain tooltip alone.
local function makeChevrons(b)
    local lines = {}
    for layer = 0, 1 do
        for x = -8, -3, 5 do
            for side = -1, 1, 2 do
                local line = b:CreateLine(nil, "OVERLAY", nil, layer)
                line:SetStartPoint("BOTTOMRIGHT", b, x, 3.5 + side * 3.5)
                line:SetEndPoint("BOTTOMRIGHT", b, x + 3.5, 3.5 - side * .35)
                if layer == 0 then
                    line:SetThickness(4)
                    line:SetColorTexture(.03, .06, .1, 1)
                else
                    line:SetThickness(2)
                    line:SetColorTexture(1, 1, 1, 1)
                end
                lines[#lines + 1] = line
            end
        end
    end
    return lines
end

local function catchup(b, row)
    -- The chain identifies the player catching up even when a pin or
    -- shared-first sorting changes the quest's rank. Player 1 is us.
    local behind = row and row.mine and row.chain and row.chain.index == 1 or false
    if behind and not b.qtgChevrons then b.qtgChevrons = makeChevrons(b) end
    local lines = b.qtgChevrons
    if lines and lines[1]:IsShown() ~= behind then
        for _, line in ipairs(lines) do line:SetShown(behind) end
    end
end

function Pins:StyleBadge(b, focused, row)
    b.icon:SetTexture(badge.texture)
    b.icon:SetTexCoord(unpack(badge.coords))
    tint(b.icon, focused)
    catchup(b, row)
end

local function style(b, focused)
    catchup(b, ns.byID[b.qtgID])
    if b.qtgFocused == focused then return end
    tint(b.Icon, focused)
    if b.Highlight then tint(b.Highlight, focused) end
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
        -- Creating children directly under the open map can trigger a
        -- protected controller navigation rescan during combat.
        b = table.remove(spare) or CreateFrame("Button")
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
    catchup(b, nil)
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

-- Blizzard can spread overlapping pins apart. Follow the displayed
-- position, but remember only the underlying objective, never a waypoint.
local function matchPin(native, mapID, pin)
    local id = read(pin.GetQuestID, pin) or pin.questID
    local x, y = pinPosition(pin)
    local sites = native[mapID]
    local progress = POIButtonUtil and POIButtonUtil.Style and POIButtonUtil.Style.QuestInProgress
    local style = read(pin.GetStyle, pin)
    local objective = progress and style == progress
    local match, distance
    if sites and sites.active[id] and (not progress or not style or objective) then
        for _, site in ipairs(sites) do
            if site.id == id and site.active and not site.pin
                and (not x or nearby(site, x, y) or objective) then
                local d = x and ((site.x - x)^2 + (site.y - y)^2) or 0
                if not distance or d < distance then match, distance = site, d end
            end
        end
    end
    if match then
        match.pin = pin
        if x then match.display = {x = x, y = y} end
    else
        -- The live pin can precede GetQuestsOnMap or belong to a bordering
        -- zone. Trust its explicit style for this draw only. Never save a
        -- displaced display coordinate as a permanent objective location.
        noteNative(native, id, mapID, x, y, not (objective and x), pin, true)
    end
end

local function paint(map, mapID, native)
    local canvas = map.GetCanvas and map:GetCanvas()
    if not (canvas and mapID) then clear() return end
    local s, zoneOnly = stitched()
    if s and s.WorldPinsHidden and s.WorldPinsHidden("quests") then clear() return end
    if map.EnumeratePinsByTemplate then
        if native[mapID] then native[mapID].enumerated = true end
        for pin in map:EnumeratePinsByTemplate("QuestPinTemplate") do
            if not pin.IsShown or pin:IsShown() then
                matchPin(native, mapID, pin)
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
                noteNative(native, d.id, d.map, x, y, d.complete, pin)
            end
        end
    end
    local focus = ns.PartyFocus:MapTarget()
    selected = nil
    local keep = {}
    local function show(entry, zone, pos, pin)
        if (not s or zoneOnly) and zone ~= mapID then return end
        if not canPlace(native[zone], entry, pos, pin) then return end
        -- The same point can be reported by both hosts with slightly
        -- different rounding. Keep one button above both frames.
        local key = string.format("%d:%d:%.7f:%.7f", entry.id, zone, pos.x, pos.y)
        local x, y = project(s, zone, pos.x, pos.y)
        if not x then return end
        local b = shown[key]
        if b and (b.qtgStitch ~= s or not s and b:GetParent() ~= canvas) then
            remove(key, b)
            b = nil
        end
        if not b then
            b = acquire(s, canvas, x, y, key)
            b.qtgID, b.qtgMap, b.qtgX, b.qtgY = entry.id, zone, pos.x, pos.y
            shown[key] = b
        end
        -- A focused Blizzard pin can be above OpenMap's entire icon layer.
        -- Only lift our button for as long as it covers that pin.
        local base = s and stitchSet.frame and stitchSet.frame:GetFrameLevel()
            or math.max(2021, canvas:GetFrameLevel() + 3)
        local level = math.max(base, keep[key] or 0)
        if pin then
            local display = pin.Display
            level = math.max(level, (read(pin.GetFrameLevel, pin) or 0) + 1,
                (display and read(display.GetFrameLevel, display) or 0) + 1)
        end
        if not b.GetFrameLevel or b:GetFrameLevel() ~= level then b:SetFrameLevel(level) end
        -- OpenMap owns the anchor. Its quest pins stay full size even
        -- when the user scales down its other icons.
        if s then
            local scale = s.iconScale or 1
            if pin then scale = math.max(scale, 1) end
            if b.GetScale and b:GetScale() ~= scale then b:SetScale(scale) end
        else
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
        keep[key] = level
        local focused = entry.id == focus
        style(b, focused)
        if focused and (not selected or zone == mapID) then selected = b end
    end
    -- One badge per displayed objective, independently of how many raw
    -- positions the map reported or how many sites we remembered.
    for zone, sites in pairs(native) do
        for _, site in ipairs(sites) do
            if site.active and site.pin and entries[site.id].mark then
                show(entries[site.id], zone, site.display or site, site.pin)
            end
        end
    end
    -- QuestieDB can need to build a whole spawn list. Spread cold lookups
    -- over frames and leave existing badges in place during a cache refresh.
    local budget, now = 4, GetTime()
    for _, entry in pairs(entries) do
        local here = native[mapID]
        if not entry.nativeOnly and (entry.recheck or (s and not zoneOnly)
            or (not entry.saved[mapID] and not (here and here.active[entry.id]))) then
            if not entry.points or now >= entry.expires then
                if budget > 0 then
                    locations(entry)
                    budget = budget - 1
                else
                    continuePaint()
                end
            end
        end
        prune(entry, native)
        for zone, sites in pairs(entry.saved) do
            for _, pos in ipairs(sites) do show(entry, zone, pos) end
        end
        for zone, point in pairs(entry.points or empty) do
            local sites = native[zone]
            if not entry.saved[zone] and not (sites and sites.active[entry.id]) then show(entry, zone, point) end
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
        lastTipID, lastTipLines = nil, nil
        if not on then return end
    end
    local current, native, personal = {}, {}, false
    for _, row in ipairs(ns.rows) do
        local mark = markable(row)
        local goals = ns.PartyPins:Goals(row, mark)
        if next(goals) then
            -- Only cover current three-dot pins for a personal quest
            -- grouped by location. Previously shared quests keep camps.
            local nativeOnly = ns.PartyPins:PersonalOnly(row)
            local entry = entries[row.id]
            if not entry or entry.nativeOnly or nativeOnly then
                entry = {id = row.id, saved = {}, nativeOnly = nativeOnly}
            end
            updateGoals(entry, goals)
            entry.mine, entry.only = working(row, goals)
            entry.mark = mark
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
    if not open then
        for _, entry in pairs(entries) do prune(entry, native) end
        clear()
        return
    end
    remember(mapID, native)
    paint(map, mapID, native)
end

function Pins:Status()
    local prefix = "Blizzard party map  ·  "
    if not enabled() then return prefix .. "Quest Objectives off" end
    local info = "Quest Objectives on"
    if WorldMapFrame and WorldMapFrame:IsShown() then
        local count = 0
        for _ in pairs(shown) do count = count + 1 end
        info = count .. " added by QT"
    end
    if lastTipID and session == ns.session then
        local lines = lastTipLines and (lastTipLines .. (lastTipLines == 1 and " line" or " lines")) or "count unavailable"
        info = info .. "  ·  Last badge tooltip " .. lastTipID .. "  ·  " .. lines
    end
    return prefix .. info
end

function Pins:MapForQuest(id)
    local entry = entries[id]
    if not entry or entry.nativeOnly or not enabled() then return end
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
