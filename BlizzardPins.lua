local addon, ns = ...
local Pins = {}
ns.BlizzardPins = Pins

-- The game's questPOI setting owns this layer. Never change the CVar,
-- watches, map providers, or personal pins (including the new turn-in).
local entries, shown, spare, session = {}, {}, {}, nil
local shared, turnInLayers = {}, {}
local hovered, selected, canRestoreTip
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

-- A live turn-in can arrive between party snapshots. Do not let a stale
-- in-progress pin or our old counters cover the host's question mark.
local function localReady(row)
    if not row.mine then return false end
    local mine = row.players and row.players[1] and row.players[1].quest
    if mine and mine.ready then return true end
    return not ns.preview and ns.Adapter and ns.Adapter.ReadyForTurnIn and ns.Adapter:ReadyForTurnIn(row.id)
end

local function working(row, goals)
    local mine = row.players[1].quest
    if not mine then return false end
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

-- Grouping also lists ordinary personal quests. A party hand-in needs
-- a teammate, a chain link or an explicit party pin. Keep its color
-- when the first player hands in just before the others.
function Pins:PartyTurnIn(row)
    return row and (not row.mine or row.shared or row.chain or row.retained
        or (session == ns.session and shared[row.id]) or ns.PartyFocus:IsPinned(row.id))
end

function Pins:CanMarkTurnIn(row, hostReady)
    return row and row.mine and enabled() and self:PartyTurnIn(row) and (hostReady or localReady(row))
end

-- The original zone row can be visible without the objective's map open.
function Pins:CanMark(row)
    if not (row and markable(row) and enabled()) or localReady(row) then return false end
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
    if journal and journal.MapHover then
        local ok, err = pcall(journal.MapHover, journal, id)
        if not ok then journal.lastError = tostring(err) end
    end
end

local function leave(b)
    b.qtgRow = nil
    if hovered == b or selected == b then
        if hovered == b then
            hovered, canRestoreTip = nil, nil
            journalHover(nil)
        end
        if selected == b and not b:IsVisible() then selected = nil end
        highlight()
    end
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

local function badgeRow(b)
    if b.qtgSession ~= ns.session or shown[b.qtgKey] ~= b or not b:IsVisible() or not enabled() then return end
    local row = ns.byID[b.qtgID]
    if row and entries[row.id] then return row end
end

local function showTip(b, row)
    b.qtgRow = row
    -- A tooltip skin can draw fewer lines than it received. Keep just the
    -- badge ID and line count for /qtg status, even after closing the map.
    lastTipID, lastTipLines = row.id, nil
    ns:ShowTooltip(b, row, showTip)
    local tip = GameTooltip
    if tip and read(tip.GetOwner, tip) == b then lastTipLines = read(tip.NumLines, tip) end
end

-- Daylight's journal and tracker rows hide GameTooltip on leave, even
-- if a map badge has since taken ownership. Repair a lost card once per
-- hover, using the current party snapshot, without revealing a row again.
local function restoreTip()
    local b, tip = hovered, GameTooltip
    if not canRestoreTip or not b or not tip or (tip.IsForbidden and tip:IsForbidden()) then return end
    local owner = tip:GetOwner()
    if (issecretvalue and issecretvalue(owner)) or (owner and owner ~= b) then
        canRestoreTip = nil
        return
    end
    if tip:IsShown() then
        if owner ~= b or not lastTipLines or lastTipLines <= 1 or read(tip.NumLines, tip) ~= 1 then return end
    end
    canRestoreTip = nil
    local row = badgeRow(b)
    if row and not InCombatLockdown() and read(b.IsMouseMotionFocus, b) then showTip(b, row) end
end

local function enter(b)
    local row = badgeRow(b)
    if not row then return end
    if hovered ~= b then
        hovered = b
        journalHover(row.id)
        canRestoreTip = DaylightUI ~= nil
        if canRestoreTip then C_Timer.After(0, restoreTip) end
    end
    showTip(b, row)
    highlight()
end

local function click(b, button)
    local row = badgeRow(b)
    if not row or InCombatLockdown() then return end
    local left = button == "LeftButton" or (button == nil and b.qtgStitch)
    if button == "RightButton" or (left and b.qtgStitch and IsShiftKeyDown and IsShiftKeyDown()) then
        canRestoreTip = nil
        -- Match the Party quests log. A pooled badge can move or disappear
        -- while the menu is open, so let Questie anchor it to the cursor.
        ns:Open(row.id)
        return true
    elseif left then
        ns.PartyFocus:Toggle(row, true)
        Pins:Refresh()
    end
end

-- Stitched pins send right clicks to the canvas after OpenMap checks for
-- drags. Only our own current badge may claim a click from that path.
function Pins:OpenHoveredMenu(pin)
    if pin and pin == hovered and pin.qtgStitch then return click(pin, "RightButton") end
end

-- The upper-right tile is the blue two-person symbol. Its transparent
-- margin leaves about 22 pixels of visible art on a 24-pixel button.
local badge = {texture = "Interface\\AddOns\\" .. addon .. "\\ObjectMarkers.tga", coords = {.5, 1, 0, .5}, size = 24}

local function badgeColor(texture, blue)
    texture:SetDesaturated(blue and true or false)
    if blue then texture:SetVertexColor(.38, .79, 1)
    else texture:SetVertexColor(1, 1, 1) end
end

-- The original dark party disc is opaque. Replace its face on focus
-- just as the game replaces the three-dot button when super tracking.
local goldFace = "UI-QuestPoi-QuestNumber-SuperTracked"
local normalFace = "UI-QuestPoi-QuestNumber"
local questionMark = "UI-QuestIcon-TurnIn-Normal"

-- The idle badge includes its blue disc. The focused texture contains
-- only the outlined figures, leaving the game's gold face visible.
local focusedParty = "Interface\\AddOns\\" .. addon .. "\\PartyFocus.tga"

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

-- Forever's POIButton uses three centered atlases with different bounds.
-- Match each live texture when we have a pin. Standalone log buttons use
-- the original atlas sizes, scaled together only for compact tracker slots.
local function poiPart(texture, owner, atlas, scale, live)
    texture:ClearAllPoints()
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetAtlas(atlas, live == nil)
    texture:SetScale(scale)
    if live then texture:SetAllPoints(live)
    else texture:SetPoint("CENTER", owner, "CENTER", 0, 0) end
end

-- Both foregrounds use the same native disc and glow. A blue in-progress
-- badge already includes its own backing, so hide both on deselection.
local function backing(b, face, scale, ring)
    if not face then
        if b.disc then b.disc:Hide() end
        if b.qtgGlow then b.qtgGlow:Hide() end
        return
    end
    b.disc = b.disc or b:CreateTexture(nil, "BACKGROUND")
    poiPart(b.disc, b, face, scale, ring)
    b.disc:Show()
    if face == goldFace then
        b.qtgGlow = b.qtgGlow or b:CreateTexture(nil, "BACKGROUND", nil, -1)
        poiPart(b.qtgGlow, b, "UI-QuestPoi-OuterGlow", scale)
        b.qtgGlow:SetBlendMode("ADD")
        b.qtgGlow:Show()
    elseif b.qtgGlow then
        b.qtgGlow:Hide()
    end
end

local function partyArt(b, icon, focused, scale, highlight)
    backing(b, focused and goldFace, scale, b.qtgRing)
    if focused then badgeColor(b.disc, false) end
    local function face(tex)
        tex:ClearAllPoints()
        tex:SetScale(1)
        tex:SetAllPoints(b)
        tex:SetTexture(focused and focusedParty or badge.texture)
        if focused then tex:SetTexCoord(0, 1, 0, 1)
        else tex:SetTexCoord(unpack(badge.coords)) end
        badgeColor(tex, false)
    end
    face(icon)
    if highlight then
        face(highlight)
        highlight:SetAlpha(.3)
    end
end

local function turnInArt(b, focused, scale, mark, ring, atlas)
    backing(b, focused and goldFace or normalFace, scale, ring)
    poiPart(b.icon, b, atlas or questionMark, scale, mark)
end

function Pins:StyleBadge(b, focused, row, hostReady)
    local ready = hostReady == true or (row and (row.ready or localReady(row))) or false
    focused = focused == true
    local width = (ready or focused) and read(b.GetWidth, b)
    local scale = width and width > 0 and math.min(1, width / badge.size) or 1
    if b.qtgTurnIn ~= ready or b.qtgFocused ~= focused or b.qtgArtScale ~= scale then
        if ready then
            turnInArt(b, focused, scale)
        else
            partyArt(b, b.icon, focused, scale)
        end
        b.qtgTurnIn, b.qtgFocused, b.qtgArtScale = ready, focused, scale
    end
    if ready then
        local blue = not focused and self:PartyTurnIn(row)
        badgeColor(b.disc, blue)
        badgeColor(b.icon, blue)
    end
    catchup(b, row)
end

local function iconLayer(parent)
    local layer = CreateFrame("Frame", nil, parent)
    layer:EnableMouse(false)
    -- Hosts pool these controls and can show them again for another quest.
    layer:SetScript("OnHide", function(self) self:Hide() end)
    layer.icon = layer:CreateTexture(nil, "ARTWORK")
    layer.icon:SetAllPoints()
    return layer
end

-- Keep Questie's own focus button, its click script and fade settings.
-- Draw the same native turn-in as the journal over Questie's button.
local trackerLayers = {}
function Pins:TrackerBadge(button, row)
    if not button then return end
    local layer = trackerLayers[button]
    local ready = row and (row.ready or localReady(row))
    if not row or not button:IsShown() or (ready and not self:PartyTurnIn(row)) then
        if layer then layer:Hide() end
        return
    end
    if not layer then
        if InCombatLockdown() then return end
        layer = iconLayer(button)
        layer:SetAllPoints(button)
        trackerLayers[button] = layer
    end
    self:StyleBadge(layer, ns.PartyFocus:MapTarget() == row.id, row, ready)
    layer:Show()
    return layer
end

-- The native pin already supplies the selected gold face, glow and glyph.
-- When idle, follow both parts of its art without changing the pooled pin.
function Pins:TurnInLayer(pool, pin, focused, stitchedPin)
    if focused then return end
    local display = stitchedPin and pin or pin.Display
    local mark = display and display.Icon
    if stitchedPin then mark = pin.questMark end
    if not mark or (mark.IsShown and not mark:IsShown()) then return end
    local atlas = read(mark.GetAtlas, mark)
    if atlas and atlas ~= questionMark and atlas ~= "QuestTurnin" then return end
    local layer = pool[pin]
    if not layer then
        if InCombatLockdown() then return end
        layer = iconLayer(display)
        layer:SetFlattensRenderLayers(true)
        pool[pin] = layer
    end
    local ring = stitchedPin and pin.Icon or pin.NormalTexture
    if layer.mark ~= mark or layer.atlas ~= atlas or layer.ring ~= ring then
        layer:ClearAllPoints()
        if ring and atlas then
            layer:SetAllPoints(mark)
            turnInArt(layer, false, 1, mark, ring, atlas)
        else
            layer:SetSize(badge.size, badge.size)
            layer:SetPoint("CENTER", ring or mark, "CENTER", 0, 0)
            turnInArt(layer, false, 1)
        end
        badgeColor(layer.disc, true)
        badgeColor(layer.icon, true)
        layer.mark, layer.atlas, layer.ring = mark, atlas, ring
    end
    layer:Show()
    return layer
end

local function style(b, focused)
    catchup(b, ns.byID[b.qtgID])
    if b.qtgFocused == focused then return end
    partyArt(b, b.Icon, focused, 1, b.Highlight)
    b.qtgFocused = focused
end

local function acquire(s, canvas, x, y, key)
    local b
    if s then
        if stitchOwner ~= s then
            stitchSet, stitchOwner = s.PinSet("QuestieTogether", 1, 7), s
        end
        b = s.AddPin(stitchSet, x, y, badge, {})
        -- OpenMap dispatches pin:OnClick() for a left click or controller
        -- press. Keep Shift-click as a shortcut alongside canvas right-click.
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
            b:SetSize(badge.size, badge.size)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", click)
        end
    end
    -- At the same frame level WoW otherwise draws all the discs before
    -- any of the figures, letting a neighbouring badge split this one.
    b:SetFlattensRenderLayers(true)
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
    backing(b, nil)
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
    for _, layer in pairs(turnInLayers) do layer:Hide() end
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
    return id, style
end

local function paint(map, mapID, native, ready)
    local canvas = map.GetCanvas and map:GetCanvas()
    if not (canvas and mapID) then clear() return end
    local s, zoneOnly = stitched()
    if s and s.WorldPinsHidden and s.WorldPinsHidden("quests") then clear() return end
    local focus, keep = ns.PartyFocus:MapTarget(), {}
    local function markTurnIn(pin, id, stitchedPin)
        local layer = Pins:TurnInLayer(turnInLayers, pin, id == focus, stitchedPin)
        if layer then keep[layer] = true end
    end
    if map.EnumeratePinsByTemplate then
        local complete = POIButtonUtil and POIButtonUtil.Style and POIButtonUtil.Style.QuestComplete
        if native[mapID] then native[mapID].enumerated = true end
        for pin in map:EnumeratePinsByTemplate("QuestPinTemplate") do
            if not pin.IsShown or pin:IsShown() then
                local id, style = matchPin(native, mapID, pin)
                if complete and style == complete and ready[id] then markTurnIn(pin, id) end
            end
        end
    end
    if s and s.GetPinSet then
        local set = s.GetPinSet("quests")
        for _, pin in ipairs(set and set.pins or {}) do
            local d = pin.data
            if d and d.id and d.map and pin:IsShown() then
                if d.complete and ready[d.id] then markTurnIn(pin, d.id, true) end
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
    for _, layer in pairs(turnInLayers) do
        if not keep[layer] then layer:Hide() end
    end
    selected = nil
    local highestIdle = 0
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
        if not focused then highestIdle = math.max(highestIdle, level) end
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
    -- Wait for both hosts and all sites before raising the selected quest.
    -- Start from the current host levels on every redraw so clearing focus
    -- or recycling a button restores its normal stacking order.
    for key, b in pairs(shown) do
        local level = keep[key]
        if level then
            if b.qtgFocused then level = math.max(level, highestIdle + 1) end
            if b:GetFrameLevel() ~= level then b:SetFrameLevel(level) end
        else
            remove(key, b)
        end
    end
    if hovered and hovered.qtgRow ~= ns.byID[hovered.qtgID] and GameTooltip
        and GameTooltip:IsShown() and GameTooltip:GetOwner() == hovered then enter(hovered) end
    highlight()
end

local function refresh()
    local on = enabled()
    if not on or session ~= ns.session then
        clear()
        entries, session, shared = {}, ns.session, {}
        lastTipID, lastTipLines = nil, nil
        if not on then return end
    end
    local current, native, personal, turnIns = {}, {}, false, {}
    for id in pairs(shared) do
        if not ns.byID[id] or not ns.byID[id].mine then shared[id] = nil end
    end
    for _, row in ipairs(ns.rows) do
        if row.shared then shared[row.id] = true end
        local mark = markable(row)
        local ready = localReady(row)
        if ready and Pins:PartyTurnIn(row) then turnIns[row.id] = true end
        local goals = ns.PartyPins:Goals(row, mark, ready)
        if next(goals) then
            -- Only cover current three-dot pins for a personal quest
            -- grouped by location. Previously shared quests keep camps.
            local nativeOnly = ns.PartyPins:PersonalOnly(row)
            local entry = entries[row.id]
            if not entry or entry.nativeOnly or nativeOnly then
                entry = {id = row.id, saved = {}, nativeOnly = nativeOnly}
            end
            updateGoals(entry, goals)
            entry.mine, entry.only = false, nil
            if not ready then entry.mine, entry.only = working(row, goals) end
            entry.mark = mark
            personal = personal or row.mine
            current[row.id] = entry
        end
    end
    entries = current
    if not next(entries) and not next(turnIns) then clear() return end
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
    paint(map, mapID, native, turnIns)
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
    local map = here and (points[here] or entry.saved[here]) and here or next(entry.saved) or next(points)
    if not map then return end
    local pos = entry.saved[map] and entry.saved[map][1] or points[map]
    if pos then return map, pos.x * 100, pos.y * 100 end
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
    if visible and canRestoreTip then restoreTip() end
    open, wasEnabled = visible, on
end
