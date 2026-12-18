local _, ns = ...
local Pins = {}
ns.PartyPins = Pins

-- Questie's quest unload can hold a snapshot of its frames across several
-- game frames. Never put supplements into that registry or its shared pool.
-- Use Questie's icon factory and its HereBeDragons instance with a QT owner.
local active, ordered, pending, nextCheck = {}, {}, nil, 0
local available, owned, serial = {}, {}, 0
local lastProfile, lastMode, worldBase
local MAX_SAMPLES, PER_FRAME = 6, 5
local function noop() end

local function valid(frame, data)
    return frame and owned[frame] == data and frame.data == data and not frame._needsUnload
end

local function recycle(frame, hbd)
    if frame.questLogHovered then frame:SetHoverHighlight(false) end
    if frame.data.touchedPins then
        local factory = ns:Module("QuestieFrame")
        if factory and factory.ResetHoverHighlights then factory.ResetHoverHighlights(frame) end
    end
    if frame._loaded then
        if frame.miniMapIcon then
            hbd:RemoveMinimapIcon(Pins, frame)
        else
            hbd:RemoveWorldMapIcon(Pins, frame)
        end
    end
    frame:Hide()
    frame.data, frame.minimapTwin, frame._loaded = nil, nil, nil
    available[#available + 1] = frame
end

local function release(entry, keep)
    for i = #entry.pins, (keep or 0) + 1, -1 do
        local pin = entry.pins[i]
        entry.pins[i] = nil
        for _, frame in ipairs(pin) do
            if valid(frame, pin.data) then
                local ok, err = pcall(recycle, frame, pin.hbd)
                if not ok then Pins.lastError = tostring(err) end
            end
            if owned[frame] == pin.data then owned[frame] = nil end
        end
    end
end

-- Focus can use our markers without advertising them as Questie quest frames.
function Pins:Frames(id)
    local frames = {}
    for _, entry in pairs(active[id] or {}) do
        for _, pin in ipairs(entry.pins) do
            for _, frame in ipairs(pin) do
                if valid(frame, pin.data) then frames[#frames + 1] = frame end
            end
        end
    end
    return frames
end

local function clear()
    for _, entry in ipairs(ordered) do release(entry) end
    active, ordered, pending = {}, {}, nil
end

local themes = {questie = true, pfquest = true, custom = true}
local function settings()
    if not (ns.active and not ns.preview and ns.settings.enabled and ns.settings.partyPins
        and ns.byID and next(ns.byID)) then return end
    local db = Questie and Questie.db
    local profile = db and db.profile
    if not profile then return end
    if not profile.enabled then return nil, "Questie icons are off" end
    if not themes[profile.iconTheme] then
        return nil, profile.iconTheme == "blizzard" and "Blizzard icon theme" or "Unsupported Questie icon theme"
    end
    if not profile.enableObjectives then return nil, "Questie's objective icons are off" end
    if not profile.enableMapIcons and not profile.enableMiniMapIcons then
        return nil, "World map and minimap icons are off"
    end
    if not profile.showPartyQuestObjectives then return nil, "Questie's party objectives are off" end
    if profile.partyIconLimit == 0 then return nil, "Questie's party icon limit is zero" end
    local quest = ns:Module("QuestieQuest")
    if quest and quest._isResetting then return nil, "Questie is rebuilding icons" end
    -- Also check between batches and on the half-second party tick. A theme
    -- change can leave the same profile table and objective counts in place.
    local mode = profile.iconTheme .. (profile.enableMapIcons and "W" or "")
        .. (profile.enableMiniMapIcons and "M" or "") .. (profile.floatIconsOnMinimapEdge and "E" or "")
        .. (profile.hideUntrackedQuestsMapIcons and "T" or "") .. (profile.hideUnexploredMapIcons and "X" or "")
        .. (profile.hideUnfocusedQuestObjectiveIcons and tostring(db.char and db.char.TrackerFocus) or "")
    return profile, mode
end

local function allowed(profile, char, id, index)
    if (char.hidden and char.hidden[id]) or (char.TrackerHiddenQuests and char.TrackerHiddenQuests[id]) then return false end
    if index and char.TrackerHiddenObjectives and char.TrackerHiddenObjectives[id .. " " .. index] then return false end
    if profile.hideUnfocusedQuestObjectiveIcons and char.TrackerFocus and char.TrackerFocus ~= id then return false end
    if profile.hideUntrackedQuestsMapIcons then
        local quest = ns:Module("QuestieQuest")
        if not (quest and quest.ShouldShowQuestNotes) then return false end
        local ok, shown = pcall(quest.ShouldShowQuestNotes, quest, id)
        return ok and shown == true
    end
    return true
end

-- QT snapshots describe active quests independently of the sender's tracker.
-- For Questie-only peers respect their visibility snapshot, including Forever
-- names that appear in the comms cache with an empty realm suffix.
local function visible(player, member, id)
    if player.source == "live" then return true end
    local visibility = ns:Module("CommsVisibility")
    local reports = visibility and visibility.remoteQuestVisibility
    if not reports or not member then return true end
    local snapshot = reports[member.key] or reports[member.qualified]
    if not snapshot and not member.ambiguous then
        snapshot = reports[member.name] or (member.regional and reports[member.name .. "-"])
    end
    return not snapshot or snapshot[id] == true
end

-- Store only objective identities while this group has confirmed work on
-- the quest. Ready holders can lose their objective rows before hand-in.
local history, session = {}, nil

local function unfinished(obj)
    return not obj.retained and not obj.done and (not obj.need or (obj.have and obj.have < obj.need))
end

-- Both marker layers use the same quest lifetime. A full counter can close
-- an objective even when no ready flag is available from a Questie peer.
-- Unknown membership alone cannot open a quest or keep it alive.
function Pins:Goals(row)
    if not row or not ns.active or ns.preview then return {} end
    local prior = session == ns.session and history[row.id]
    if row.mine and not row.shared and not (prior and prior.shared) then return {} end
    local slots, conflicts, work = {}, {}, {}
    local teammate
    for i, player in ipairs(row.players) do
        local q = player.quest
        if q and (player.verified or player.source == "questie")
            and (i == 1 or visible(player, ns.members[i], row.id)) then
            if i > 1 then teammate = true end
            for index, obj in ipairs(q.objectives) do
                local counted = obj.have and obj.need and obj.need > 0
                local event = player.source == "live" and obj.kind == "other" and not obj.need and not obj.have
                if counted or event then
                    local other = slots[index]
                    if other and (other.kind ~= obj.kind or other.need ~= obj.need) then
                        conflicts[index] = true
                    elseif not q.ready and unfinished(obj) then
                        slots[index], work[index] = obj, true
                    elseif not other then
                        slots[index] = obj
                    end
                end
            end
        end
    end
    -- Preserve the last local holder after the others turn in. A hidden
    -- remote report still in the party log must not bypass visibility.
    if not teammate and (row.shared or not (row.mine and prior and prior.shared)) then return {} end
    for index in pairs(conflicts) do slots[index], work[index] = nil, nil end
    if not next(work) then return {} end
    if prior and not next(conflicts) then
        for index, old in pairs(prior.slots) do
            if not slots[index] then slots[index] = old end
        end
    end
    return slots
end

-- Record sharing even if the Questie icon theme is off. Both layers may
-- be toggled while a quest is in progress, including after one hand-in.
local function remember()
    local current, goals = {}, {}
    if ns.active and not ns.preview then
        for _, row in ipairs(ns.rows) do
            local slots = Pins:Goals(row)
            if next(slots) then
                local saved = {shared = row.mine, slots = {}, last = 0}
                for i, goal in pairs(slots) do
                    saved.slots[i] = {kind = goal.kind, need = goal.need, retained = true}
                    saved.last = math.max(saved.last, i)
                end
                current[row.id], goals[row.id] = saved, slots
            end
        end
    end
    history, session = current, ns.session
    return goals
end

local kinds = {monster = "monster", killcredit = "monster", item = "item",
    object = "other", event = "other", spell = "other"}

-- Only use local database identities. In particular a killcredit row has
-- an IdList instead of an Id. Questie's builders also handle loot sources,
-- corrected icons, object interactions and blacklisted creatures.
local function objective(entry, def)
    if not def or kinds[def.Type] ~= entry.kind or def.IsSourceItem or def.IsRequiredSourceItem
        or def.HideIcons or (not entry.need and def.Type ~= "event")
        or (def.Needed and def.Needed > 0 and def.Needed ~= entry.need) then return end
    local obj = {questId = entry.id, Index = entry.index, Type = def.Type, Id = def.Id, Icon = def.Icon,
        Coordinates = def.Coordinates, Description = def.Text or "", Completed = false, Update = noop,
        AlreadySpawned = {}, IsPartyObjective = true, QuestieTogether = true,
        hasRegisteredTooltips = true, registeredItemTooltips = true}
    local sources = def.spawnList
    if not (sources and next(sources)) then
        local host = ns:Module("QuestieQuest")
        local builders = host and host.private and host.private.objectiveSpawnListCallTable
        local build = builders and builders[def.Type]
        if not build or not (def.Id or def.Coordinates or (def.Type == "killcredit" and def.IdList)) then return end
        if def.Type == "spell" and not def.ItemSourceId then return end
        sources = build(def.Id, obj, def)
    end
    if not sources or not next(sources) then return end
    if obj.Description == "" then
        local db = ns:Module("QuestieDB")
        local item = def.Type == "item" and db.GetItem and db:GetItem(def.Id)
        local row = ns.byID and ns.byID[entry.id]
        local goal = row and row.objectives[entry.index]
        local name = def.RootId and db.QueryNPCSingle and db.QueryNPCSingle(def.RootId, "name")
        obj.Description = (item and item.name) or name or (goal and goal.label) or ("Objective " .. entry.index)
    end
    obj.spawnList = sources
    return obj
end

local function siteKey(area, x, y)
    return area .. ":" .. x .. ":" .. y
end

-- Sample actual spawn points, never a centroid. Give each area a marker
-- before adding nearby alternatives. Leave clustering, filters, textures
-- and screen placement to the same Questie helpers used by its own notes.
local function locations(entry, profile)
    local coordinatesOnly = not profile
    profile = profile or {}
    local db, zones = ns:Module("QuestieDB"), ns:Module("ZoneDB")
    local compat, lib = ns:Module("QuestieCompat"), ns:Module("QuestieLib")
    if not (db and db.GetQuest and zones and zones.GetUiMapIdByAreaId and compat and compat.IsQuestSequenced)
        or compat.IsQuestSequenced(entry.id) ~= false or (db.QuestPointers and not db.QuestPointers[entry.id]) then return end
    local quest = db.GetQuest(entry.id)
    if not quest or quest.Id ~= entry.id or quest.HideIcons or not quest.ObjectiveData then return end
    local obj = objective(entry, quest.ObjectiveData[entry.index])
    if not obj then return end
    local phase = ns:Module("Phasing")
    local first, more, byArea = {}, {}, {}
    local retained, used = {}, {}
    local distance = profile.partyObjectiveFilterDistance or 2
    local function add(source, area, x, y, flag)
        local uiMap = zones:GetUiMapIdByAreaId(area)
        if type(x) ~= "number" or type(y) ~= "number" or x < 0 or y < 0 or x > 100 or y > 100
            or not uiMap or not (coordinatesOnly or (Questie.usedIcons and Questie.usedIcons[source.Icon])) then return end
        if profile.hideUnexploredMapIcons then
            local utils = ns:Module("QuestieMap").utils
            if not (utils and utils.IsExplored and utils.IsExplored(uiMap, x, y)) then return end
        end
        if entry.sites then
            -- Restore only sites validated against this objective's current
            -- spawn sources. Never top up a partially mapped slot at random.
            local site = entry.sites[siteKey(area, x, y)]
            if site and site.missing and not used[site] and (not site.target or site.target == source.Id) then
                retained[#retained + 1] = {x, y, area = area, map = uiMap, source = source, phase = flag}
                used[site] = true
            end
            if entry.nativeCount > 0 or retained[1] then return end
        end
        local points = byArea[area]
        if points and #more >= MAX_SAMPLES - 1 then return end
        local pos = {x, y, area = area, map = uiMap, source = source, phase = flag}
        if points then
            for _, other in ipairs(points) do
                if (other[1] == x and other[2] == y) or (lib and lib.GetSpawnDistance
                    and lib.GetSpawnDistance(other, pos) < distance) then return end
            end
            more[#more + 1] = pos
        else
            first[#first + 1] = pos
            points = {}
            byArea[area] = points
        end
        points[#points + 1] = pos
    end
    entry.phases = nil
    local function visibleSpawn(flag)
        if not flag then return true end
        if not (phase and phase.IsSpawnVisible) then return false end
        entry.phases = entry.phases or {}
        if entry.phases[flag] == nil then entry.phases[flag] = phase.IsSpawnVisible(flag) end
        return entry.phases[flag]
    end
    for _, source in pairs(obj.spawnList) do
        if coordinatesOnly or (source.Icon and source.GetIconScale) then
            for area, points in pairs(source.Spawns or {}) do
                for _, xy in ipairs(points) do
                    if not entry.sites and byArea[area] and #more >= MAX_SAMPLES - 1 then break end
                    if visibleSpawn(xy[3]) then
                        if xy[1] == -1 and xy[2] == -1 then
                            local doors = zones.GetDungeonLocation and zones:GetDungeonLocation(area)
                            for _, door in ipairs(doors or {}) do add(source, door[1], door[2], door[3], xy[3]) end
                        else
                            add(source, area, xy[1], xy[2], xy[3])
                        end
                    end
                end
            end
        end
    end
    if retained[1] then first, more = retained, {} end
    if not first[1] then return end
    local limit = profile.enableIconLimit and profile.iconLimit
    limit = limit and math.max(0, limit - (entry.nativeCount or 0)) or math.max(#first, MAX_SAMPLES)
    for _, pos in ipairs(more) do
        if #first >= math.min(limit, MAX_SAMPLES) then break end
        first[#first + 1] = pos
    end
    while #first > limit do first[#first] = nil end
    entry.quest, entry.objective = quest, obj
    -- Keep Questie's color wheel untouched when no local color is assigned.
    entry.color = quest.Color or {.45, .8, 1}
    obj.Color = entry.color
    return first
end

-- Coordinate lookup for a separately enabled layer. Never require a
-- Questie texture or return mutable database records to its caller.
function Pins:Locations(id, index, goal)
    local points = {}
    if not goal then return points end
    local ok, found = pcall(locations, {id = id, index = index, kind = goal.kind, need = goal.need})
    if not ok then self.lastError = tostring(found) return points end
    for i, pos in ipairs(found or {}) do
        points[i] = {pos[1], pos[2], area = pos.area, map = pos.map, phase = pos.phase}
    end
    return points
end

-- Questie starts minimap textures transparent and normally fades them via
-- its pooled frames. Our private frames participate in the same HBD tick.
local function fadeMini(frame)
    local map, profile = ns:Module("QuestieMap"), lastProfile
    if not (profile and map and frame.worldX and frame.worldY and map.playerX and map.playerY) then return end
    local dx, dy = map.playerX - frame.worldX, map.playerY - frame.worldY
    local distance = math.sqrt(dx * dx + dy * dy) / 10
    local alpha = 1
    if profile.fadeLevel and distance > profile.fadeLevel then
        alpha = math.max(0, 1 - (distance - profile.fadeLevel) / 10)
    elseif profile.fadeOverPlayer and distance < (profile.fadeOverPlayerDistance or 0) then
        alpha = 1 - (1 - (profile.fadeOverPlayerLevel or 0)) * (1 - distance / profile.fadeOverPlayerDistance)
    end
    if frame.texture.a ~= alpha then
        local t, glow = frame.texture, frame.glowTexture
        t:SetVertexColor(t.r, t.g, t.b, alpha)
        if glow:IsShown() then glow:SetVertexColor(glow.r, glow.g, glow.b, alpha) end
    end
end

-- Keep Questie's own objectives clickable where different quests overlap.
local function layer(frame, map)
    local utils = map.utils
    if not (utils and utils.SetDrawOrder) then return end
    utils.SetDrawOrder(frame, not frame.miniMapIcon and worldBase or nil)
    if frame.GetFrameLevel then
        local level = frame:GetFrameLevel()
        frame:SetFixedFrameLevel(false)
        frame:SetFrameLevel(math.max(0, level - 1))
        frame:SetFixedFrameLevel(true)
    end
end

local function place(pin, pos, map, mini)
    local frame = table.remove(available)
    if not frame then
        serial = serial + 1
        frame = ns:Module("QuestieFrame").CreateIconFrame("QTG" .. serial, ns:Module("MapIconTooltip").Show)
        frame:SetScript("OnShow", frame.BaseOnShow)
        frame:SetScript("OnHide", frame.BaseOnHide)
    end
    pin[#pin + 1], owned[frame], frame.data = frame, pin.data, pin.data
    frame.miniMapIcon, frame.FadeLogic = mini, mini and fadeMini or nil
    frame.x, frame.y, frame.AreaID, frame.UiMapID = pos[1], pos[2], pos.area, pos.map
    frame.worldX, frame.worldY = nil, nil
    if frame:ShouldBeHidden() then return false end
    frame:UpdateTexture(Questie.usedIcons[pin.data.Icon])
    local x, y = pos[1] / 100, pos[2] / 100
    if mini then
        local r, g, b = frame.texture:GetVertexColor()
        frame.texture:SetVertexColor(r, g, b, 1)
        local hbd = ns:Module("HBD")
        if hbd and hbd.GetWorldCoordinatesFromZone then
            frame.worldX, frame.worldY = hbd:GetWorldCoordinatesFromZone(x, y, pos.map)
        end
    end
    layer(frame, map)
    frame._loaded = true
    if mini then
        pin.hbd:AddMinimapIconMap(Pins, frame, pos.map, x, y, true, lastProfile.floatIconsOnMinimapEdge)
    else
        pin.hbd:AddWorldMapIconMap(Pins, frame, pos.map, x, y, HBD_PINS_WORLDMAP_SHOW_WORLD)
    end
    return true
end

local function register(pin, pos, map)
    if lastProfile.enableMapIcons and not place(pin, pos, map, false) then return false end
    if lastProfile.enableMiniMapIcons and not place(pin, pos, map, true) then return false end
    if pin[2] then pin[1].minimapTwin = pin[2] end
    return true
end

local function draw(entry, pos, map, hbd)
    local obj, source = entry.objective, pos.source
    if not allowed(lastProfile, Questie.db.char or {}, entry.id, entry.index) then return end
    if not (Questie.usedIcons and Questie.usedIcons[source.Icon]) then return end
    if obj.Description == "Objective " .. entry.index and source.Name then
        -- A corrected list may cover several creatures with different names.
        local copy = {}
        for k, v in pairs(obj) do copy[k] = v end
        copy.Description = source.Name
        obj = copy
    end
    local data = {Id = entry.id, ObjectiveIndex = entry.index, QuestData = entry.quest,
        ObjectiveData = obj, Type = obj.Type, ObjectiveTargetId = source.Id, Name = source.Name,
        Icon = source.Icon, IconColor = entry.color, GetIconScale = source.GetIconScale,
        IconScale = source.GetIconScale()}
    local pin = {data = data, hbd = hbd}
    entry.pins[#entry.pins + 1] = pin
    local ok, added = pcall(register, pin, pos, map)
    if not ok or not added then
        release(entry, #entry.pins - 1)
        if not ok then Pins.lastError = tostring(added) end
    end
end

-- Give Questie first chance to draw (its updates are coalesced for 1.5s).
-- A frame can be off-screen, on a different map, or deliberately filtered.
-- Its visibility on screen is not evidence that the objective is missing.
local function inspect(map, profile)
    local budget = profile.partyIconLimit or 500
    for id, objectives in pairs(active) do
        for _, entry in pairs(objectives) do entry.count, entry.blocked = 0, false end
        for _, frame in pairs(map:GetFramesForQuest(id)) do
            local data = frame.data
            local obj = data and data.ObjectiveData
            if obj and not obj.QuestieTogether and data.Id == id and not frame.miniMapIcon
                and not frame._needsUnload then
                if obj.IsPartyObjective then budget = budget - 1 end
                local entry = objectives[data.ObjectiveIndex]
                if entry and not obj.IsSourceItem and not obj.IsRequiredSourceItem
                    and data.Type ~= "available" and data.Type ~= "complete" then
                    entry.count = entry.count + 1
                    -- Hold scalar positions only. Questie's frames and data
                    -- can be recycled while we're waiting for the next audit.
                    if frame.AreaID and frame.x and frame.y and not frame.hidden
                        and kinds[data.Type] == entry.kind and (not obj.Index or obj.Index == entry.index) then
                        local key = siteKey(frame.AreaID, frame.x, frame.y)
                        entry.sites = entry.sites or {}
                        local site = entry.sites[key] or {}
                        site.present, site.target = true, data.ObjectiveTargetId
                        entry.sites[key] = site
                    else
                        entry.blocked = true
                    end
                end
            end
        end
        for _, entry in pairs(objectives) do
            local changed, missing = entry.nativeCount ~= entry.count, false
            for _, site in pairs(entry.sites or {}) do
                local absent = not site.present
                if absent ~= site.missing then changed = true end
                site.missing, site.present = absent, nil
                if absent then missing = true end
            end
            entry.nativeCount = entry.count
            entry.native = entry.count > 0 and (not missing or entry.blocked)
            if changed then
                release(entry)
                entry.points, entry.retry = nil, nil
            end
        end
    end
    return math.max(budget, 0)
end

local function prepare(entry, profile)
    if entry.native then release(entry) return end
    if entry.phases then
        local phase = ns:Module("Phasing")
        for flag, shown in pairs(entry.phases) do
            if not phase or phase.IsSpawnVisible(flag) ~= shown then
                release(entry)
                entry.points, entry.retry = nil, nil
                break
            end
        end
    end
    for _, pin in ipairs(entry.pins) do
        for _, frame in ipairs(pin) do
            if not valid(frame, pin.data) or frame:ShouldBeHidden() then
                release(entry)
                break
            end
        end
    end
    local distance = profile.partyObjectiveFilterDistance
    local limit = profile.enableIconLimit and profile.iconLimit
    if entry.distance ~= distance or entry.limit ~= limit then
        release(entry)
        entry.distance, entry.limit, entry.points, entry.retry = distance, limit, nil, nil
    end
    if not entry.points and (not entry.retry or GetTime() >= entry.retry) then
        entry.retry = GetTime() + 15
        entry.points = locations(entry, profile)
    end
end

local function host()
    local map, pins = ns:Module("QuestieMap"), ns:Module("HBDPins")
    local factory, tip = ns:Module("QuestieFrame"), ns:Module("MapIconTooltip")
    if map and map.GetFramesForQuest and pins and pins.AddWorldMapIconMap and pins.RemoveWorldMapIcon
        and pins.AddMinimapIconMap and pins.RemoveMinimapIcon and factory and factory.CreateIconFrame
        and tip and tip.Show then
        return map, pins
    end
end

-- Plan one pin for every objective first. Only spend the remaining budget
-- on extra locations. No frame is redrawn when just a counter changes.
local function allocate(list, budget)
    local work, limited, max = {}, false, 0
    for _, entry in ipairs(list) do
        entry.take = 0
        if entry.points and not entry.native then max = math.max(max, #entry.points) end
    end
    for i = 1, max do
        for _, entry in ipairs(list) do
            if not entry.native and entry.points and entry.points[i] then
                if budget > 0 then
                    entry.take, budget = i, budget - 1
                    if i > #entry.pins then work[#work + 1] = {entry, entry.points[i]} end
                elseif i == 1 then limited = true end
            end
        end
    end
    for _, entry in ipairs(list) do release(entry, entry.take) end
    return work, limited
end

local function report(list, limited)
    local restored, covered = 0, 0
    for _, entry in ipairs(list) do
        if #entry.pins > 0 then restored = restored + 1 end
        if entry.nativeCount > 0 or #entry.pins > 0 then covered = covered + 1 end
    end
    Pins.status = ("Questie party map  ·  %d/%d objectives mapped  ·  %d added by QT"):format(covered, #list, restored)
        .. (limited and "  ·  Party icon limit reached" or "")
end

-- Build sources and draw frames in small batches. Leaving the party or
-- changing the objective set invalidates the remaining work immediately.
local function schedule(delay)
    if pending then return end
    local token, list, index = {}, ordered, 1
    pending = token
    local map, hbd, work, limited
    local function step()
        local profile, mode = settings()
        if not profile or profile ~= lastProfile or mode ~= lastMode then
            Pins:Refresh(true)
            return
        end
        if not map then
            map, hbd = host()
            if not map then
                Pins.status = "Questie party map  ·  Questie map unavailable"
                pending = nil
                return
            end
            inspect(map, profile)
        end
        if not work then
            local stop = math.min(#list, index + PER_FRAME - 1)
            for i = index, stop do
                local ok, err = pcall(prepare, list[i], profile)
                if not ok then Pins.lastError = tostring(err) end
            end
            index = stop + 1
            if index <= #list then return end
            work, limited = allocate(list, inspect(map, profile))
            index = 1
        end
        local stop = math.min(#work, index + 11)
        for i = index, stop do
            local entry, pos = unpack(work[i])
            if not entry.native and entry.points and entry.points[#entry.pins + 1] == pos then
                local ok, err = pcall(draw, entry, pos, map, hbd)
                if not ok then Pins.lastError = tostring(err) end
            end
        end
        index = stop + 1
        if index > #work then
            report(list, limited)
            pending = nil
            if ns.PartyFocus and ns.PartyFocus:FocusedID() then ns.PartyFocus:Refresh() end
        end
    end
    local function run()
        if pending ~= token then return end
        local ok, err = pcall(step)
        if not ok then pending, Pins.lastError = nil, tostring(err) end
        if pending == token then C_Timer.After(0, run) end
    end
    C_Timer.After(delay, run)
end

-- A DrawWorldIcon call can fail its phase check or be discarded by the
-- host's budget. Check the actual registrations after this batch of draws.
local hooked, queued = {}, false
local function redraw()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        local ok, err = pcall(Pins.Refresh, Pins, true)
        if not ok then Pins.lastError = tostring(err) end
    end)
end

local function nativeDraw(_, data)
    local entries = data and active[data.Id]
    local entry = entries and entries[data.ObjectiveIndex]
    -- A second batch can add sites to an already mapped objective.
    if not entry or (entry.native and pending) then return end
    local obj = data.ObjectiveData
    if obj and not obj.IsSourceItem and not obj.IsRequiredSourceItem then
        pending = nil -- invalidate any remaining placements planned before this draw
        redraw()
    end
end

local function setBase(level)
    worldBase = level
    local map = ns:Module("QuestieMap")
    for frame, data in pairs(owned) do
        if valid(frame, data) and not frame.miniMapIcon then pcall(layer, frame, map) end
    end
end

local function invalidate()
    if not lastProfile then return end
    lastProfile = nil
    redraw()
end

local function observe()
    if not hooksecurefunc or (InCombatLockdown and InCombatLockdown()) then return end
    local function hook(owner, key, fn)
        if owner and type(owner[key]) == "function" and hooked[key] ~= owner
            and pcall(hooksecurefunc, owner, key, fn) then hooked[key] = owner end
    end
    local map = ns:Module("QuestieMap")
    local quest = ns:Module("QuestieQuest")
    local visibility = ns:Module("MapIconVisibility")
    hook(map, "DrawWorldIcon", nativeDraw)
    hook(map, "SetWorldMapIconBaseFrameLevel", setBase)
    hook(map, "RescaleIcons", invalidate)
    hook(map and map.utils, "MapExplorationUpdate", invalidate)
    hook(Questie, "SetIcons", invalidate)
    hook(quest, "ToggleNotes", redraw)
    hook(quest, "SmoothReset", redraw)
    hook(quest, "HideQuest", redraw)
    hook(quest, "UnhideQuest", redraw)
    hook(visibility, "Refresh", redraw)
    hook(visibility, "ToggleQuestNotes", redraw)
    hook(ns:Module("QuestiePartyObjectives"), "Update", redraw)
end

function Pins:Refresh(audit)
    local profile, mode = settings()
    if profile ~= lastProfile or mode ~= lastMode or session ~= ns.session then
        clear()
        self.status = nil
        lastProfile, lastMode = profile, mode
    end
    local goals = remember()
    if not profile then
        self.status = mode and ("Questie party map  ·  " .. mode)
        return
    end
    observe()
    local char = Questie.db.char or {}
    local objectives = char.TrackerHiddenObjectives or {}
    local current, list, completed, changed = {}, {}, {}, false
    for _, row in ipairs(ns.rows) do
        local slots = goals[row.id]
        if slots and allowed(profile, char, row.id) then
            local mine = row.players[1].quest
            for i = 1, history[row.id].last do
                local goal = not objectives[row.id .. " " .. i] and slots[i]
                if goal then
                    local old = active[row.id] and active[row.id][i]
                    local localGoal = mine and not mine.ready and mine.objectives[i]
                    local personal = localGoal and unfinished(localGoal) or false
                    local done = not unfinished(goal)
                    if not old or old.kind ~= goal.kind or old.need ~= goal.need then
                        old = {id = row.id, index = i, need = goal.need, kind = goal.kind, pins = {}}
                        changed = true
                    elseif old.personal ~= personal or old.done ~= done or old.mine ~= row.mine then
                        -- Questie may have just retired its markers, without
                        -- any change to the identity of our objective.
                        changed, audit = true, true
                    end
                    old.personal, old.done, old.mine = personal, done, row.mine
                    current[row.id] = current[row.id] or {}
                    current[row.id][i] = old
                    local target = done and completed or list
                    target[#target + 1] = old
                end
            end
        end
    end
    -- Spend a tight marker budget on unfinished objectives first.
    for _, entry in ipairs(completed) do list[#list + 1] = entry end
    for _, entry in ipairs(ordered) do
        if not current[entry.id] or current[entry.id][entry.index] ~= entry then
            release(entry)
            changed = true
        end
    end
    active, ordered = current, list
    if changed then pending = nil end
    if not list[1] then
        self.status = nil
        if profile.hideUntrackedQuestsMapIcons then self.status = "Questie party map  ·  Questie hides untracked quests" end
        if profile.hideUnfocusedQuestObjectiveIcons and char.TrackerFocus then
            self.status = "Questie party map  ·  Questie shows only the focused quest"
        end
        return
    end
    if changed or audit then schedule(audit and 0 or 1.7) end
end

-- Host rebuilds, zone changes and pooled icon replacement don't necessarily
-- change any quest counts. Recheck while grouped even without a quest event.
function Pins:Tick(now)
    local profile, mode = settings()
    if now < nextCheck and profile == lastProfile and mode == lastMode then return end
    nextCheck = now + 5
    local ok, err = pcall(self.Refresh, self, true)
    if not ok then self.lastError = tostring(err) end
end

-- Focus can be clicked before the first scheduled pass. Draw one marker
-- now so Questie's map opener has a real location to highlight.
local function ensure(id)
    local profile, mode = settings()
    if profile ~= lastProfile or mode ~= lastMode then Pins:Refresh(true) end
    local map, hbd = host()
    if not profile or not profile.enableMapIcons or not map or not active[id] then return end
    local budget = inspect(map, profile)
    for _, entry in ipairs(ordered) do budget = budget - #entry.pins end
    if budget < 1 then return end
    for _, entry in pairs(active[id]) do
        prepare(entry, profile)
        if not entry.native and not entry.pins[1] and entry.points and entry.points[1] then
            pending = nil
            draw(entry, entry.points[1], map, hbd)
            schedule(0)
            return
        end
    end
end

function Pins:Ensure(id)
    local ok, err = pcall(ensure, id)
    if not ok then self.lastError = tostring(err) end
end
