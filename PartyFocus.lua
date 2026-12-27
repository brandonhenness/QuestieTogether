local _, ns = ...
local Focus = {}
ns.PartyFocus = Focus

-- Only accepted quests can use native navigation. A teammate-only step
-- uses objective highlights while the old personal quest is unfocused.
local id, preview, queued, badge, hovered
local glowing, hooks = {}, {}
local linked, pending, lastTracked, suspended

local function release(icon, owner)
    glowing[icon] = nil
    -- An unloaded frame can already belong to a different quest.
    if icon.data == owner.data and icon.poolGeneration == owner.generation and icon.questLogHovered then
        pcall(icon.SetHoverHighlight, icon, false)
    end
end

local function clear()
    id, preview, badge, hovered = nil, nil, nil, nil
    for icon, owner in pairs(glowing) do release(icon, owner) end
end

local function iconsFor(questID, minimapOnly)
    local map = ns:Module("QuestieMap")
    if not map or not map.GetFramesForQuest then return {} end
    local profile = Questie and Questie.db and Questie.db.profile
    if profile and (profile.enabled == false or profile.enableObjectives == false or profile.iconTheme == "blizzard"
        or profile.showPartyQuestObjectives == false or profile.partyIconLimit == 0) then return {} end
    local ok, frames = pcall(map.GetFramesForQuest, map, questID)
    local found = {}
    local function include(icon)
        local data = icon.data
        if minimapOnly and not icon.miniMapIcon then return end
        if profile and ((icon.miniMapIcon and profile.enableMiniMapIcons == false)
            or (not icon.miniMapIcon and profile.enableMapIcons == false)) then return end
        if data and data.Id == questID and data.ObjectiveData and data.ObjectiveData.IsPartyObjective
            and not icon._needsUnload and not icon.hidden and type(icon.SetHoverHighlight) == "function" then
            found[icon] = data
        end
    end
    if ok and type(frames) == "table" then
        for _, icon in pairs(frames) do include(icon) end
    end
    if ns.PartyPins and ns.PartyPins.Frames then
        for _, icon in ipairs(ns.PartyPins:Frames(questID)) do include(icon) end
    end
    return found
end

-- A tracker or map hover temporarily selects the world icons. Keep the
-- minimap under the existing tracker focus and share matching glows.
local function highlight()
    if not ns.active or ns.preview then
        badge, hovered = nil, nil
        for icon, owner in pairs(glowing) do release(icon, owner) end
        return
    end
    local target = hovered or badge
    local icons = id and not preview and iconsFor(id, target ~= nil) or {}
    if target then
        local goals = target.goals or ns.PartyPins:Goals(ns.byID[target.id])
        for icon, data in pairs(ns.PartyPins:WorldIcons(target.id, target.zone, goals)) do
            icons[icon] = data
        end
    end
    for icon, owner in pairs(glowing) do
        if icons[icon] ~= owner.data or icon.poolGeneration ~= owner.generation then release(icon, owner) end
    end
    for icon, data in pairs(icons) do
        if not icon.questLogHovered and pcall(icon.SetHoverHighlight, icon, true) then
            glowing[icon] = {data = data, generation = icon.poolGeneration}
        end
    end
end

local function queue()
    if queued or preview or not (id or badge or hovered or next(glowing)) then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Focus:Refresh()
    end)
end

-- A delayed batch of supplemental icons can arrive under a still cursor.
function Focus:IconsChanged()
    queue()
end

local function observe()
    if not hooksecurefunc then return end
    local function hook(module, method, fn)
        local owner = ns:Module(module)
        if owner and type(owner[method]) == "function" and not hooks[method] then
            hooks[method] = pcall(hooksecurefunc, owner, method, fn)
        end
    end
    -- Let an actual hover take ownership. Its exit restores party focus
    -- only if still selected, including when a new hover replaced it.
    hook("QuestMapHover", "HighlightQuest", function(questID, source)
        if not ns.active or ns.preview then return end
        -- The tracker and map log use this even when WoW's badge layer
        -- is off. Questie's registry does not contain QT's extra icons.
        hovered = nil
        if ns.PartyPins and ns.PartyPins.WorldIcons and ns.settings.partyPins and ns.byID[questID] then
            hovered = {id = questID, source = source, session = ns.session}
        end
        -- The host only takes ownership of its own registered frames.
        for icon, owner in pairs(glowing) do
            local data = owner.data
            if data.Id == questID and not data.ObjectiveData.QuestieTogether then glowing[icon] = nil end
        end
        queue()
    end)
    hook("QuestMapHover", "ClearQuest", function(source)
        if hovered and source == hovered.source then hovered = nil end
        queue()
    end)
    hook("QuestieMap", "DrawWorldIcon", function(_, data)
        if data and data.Id and (data.Id == id or (badge and data.Id == badge.id)
            or (hovered and data.Id == hovered.id)) then queue() end
    end)
end

function Focus:MapHighlight(questID, zone, goals)
    if questID and ns.active and not ns.preview then
        if not badge then observe() end
        badge = {id = questID, zone = zone, goals = goals, session = ns.session}
    elseif badge then
        badge = nil
    else
        return
    end
    highlight()
end

local function nearestMap(icons)
    local byArea, spawns, fallback = {}, {}, nil
    for icon in pairs(icons) do
        local area, map = icon.AreaID, icon.UiMapID
        if not icon.miniMapIcon and type(map) == "number" and map > 0 then
            if not fallback or map < fallback.UiMapID then fallback = icon end
            if area and icon.x and icon.y then
                byArea[area] = map
                spawns[area] = spawns[area] or {}
                table.insert(spawns[area], {icon.x, icon.y})
            end
        end
    end
    local distances = ns:Module("DistanceUtils")
    if next(spawns) and distances and distances.GetNearestSpawn then
        local ok, point, area = pcall(distances.GetNearestSpawn, spawns)
        if ok and byArea[area] and point then return byArea[area], point[1], point[2] end
    end
    if fallback then return fallback.UiMapID, fallback.x, fallback.y end
end

function Focus:FocusedID()
    if id and preview == ns.preview then return id end
    if ns.active and not ns.preview then return linked end
end

function Focus:IsFocused(row)
    return row ~= nil and self:FocusedID() == row.id
end

-- Navigation has one target. Priority pins are independent for each quest.
function Focus:IsPinned(questID)
    return ns.pins ~= nil and ns.pins[questID] == true
end

-- Group only actual tracker entries. Both hosts apply their own visibility
-- filters before asking whether a quest belongs alongside the shared goals.
-- Show local work to its holder too. This does not imply shared credit or
-- permission to offer a quest that the other players haven't accepted.
function Focus:ShouldGroup(row)
    return ns.active and not ns.preview and ns.settings and ns.settings.partySection
        and row and not row.outOfArea and row.mine
        and (row.localQuest == true or row.entranceQuest == true or row.shared
            or self:IsPinned(row.id) or row.rank == 1 or row.retained == true)
end

-- A partial local snapshot isn't proof of absence. The log and both
-- trackers can still show a quest we've positively identified as missing
-- or already turned in, even when our teammate is the only holder.
function Focus:IsPeerQuest(row)
    local me = row and row.players and row.players[1]
    return row and not row.mine and not row.outOfArea
        and (row.turnedIn or (me and me.state == "Not in log"))
end

-- Group every local peer quest. With grouping off, keep the independent
-- next-quest suggestion and the button to clear an explicit map focus.
function Focus:TrackerQuests(rows, byID)
    if ns.preview then return rows end
    local result, selected = {}, byID[self:FocusedID()]
    local group = ns.settings and ns.settings.partySection
    local first = true
    for _, row in ipairs(rows) do
        if not row.outOfArea then
            if self:IsPeerQuest(row) and (group or row == selected or (first and ns:IsPriority(row))) then
                result[#result + 1] = row
            end
            if not row.deferred then first = false end
        end
    end
    return result
end

-- A public zero means the player cleared navigation. An unreadable ID
-- must never act like a clear, especially during combat or zone changes.
local function tracked()
    local get = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID
    if type(get) ~= "function" then return end
    local ok, value = pcall(get)
    if not ok or (issecretvalue and issecretvalue(value)) then return end
    if value == nil then return 0 end
    if type(value) == "number" and value >= 0 and value % 1 == 0 then return value end
end

local function questieFocus()
    local char = Questie and Questie.db and Questie.db.char
    local value = char and char.TrackerFocus
    if not (issecretvalue and issecretvalue(value)) then return value end
end

-- Joining a party can leave an existing focus on either host. A real
-- navigation target takes priority over Questie's tracker-only selection.
function Focus:MapTarget()
    local selected = self:FocusedID()
    if selected or not ns.active or ns.preview then return selected end
    local target = tracked()
    if target and target > 0 then return target end
    return questieFocus() or target
end

-- Use Questie's own eligibility checks, icon updates and tracker redraw.
-- It normally sets Blizzard's target too. Only a direct QT map click needs a
-- fallback for quests Questie cannot focus (for example missing map data).
local function nativeFocus(questID, enabled, fromGame, previous)
    local api = Questie and Questie.API
    local current = questieFocus()
    if enabled and current ~= questID and api and api.SetFocusQuest then
        pcall(api.SetFocusQuest, questID)
        -- If Questie has no locations for this quest, release only the
        -- old focus we linked. Its button must not stay lit on another row.
        if previous and current == previous and questieFocus() == previous and api.ClearFocusQuest then
            pcall(api.ClearFocusQuest)
        end
    elseif not enabled and current == questID and api and api.ClearFocusQuest then
        pcall(api.ClearFocusQuest)
    end
    local target = tracked()
    if not fromGame and target and C_SuperTrack.SetSuperTrackedQuestID
        and ((enabled and target ~= questID) or (not enabled and target == questID)) then
        pcall(C_SuperTrack.SetSuperTrackedQuestID, enabled and questID or 0)
    end
    lastTracked = tracked()
end

-- Leaving TrackerFocus set fades other quests and can hide the party
-- markers altogether. Questie's API also clears a matching WoW target.
local function pausePersonal()
    local old, target = questieFocus(), tracked()
    local api = Questie and Questie.API
    if old then
        if not (api and api.ClearFocusQuest) then return false end
        if not pcall(api.ClearFocusQuest) or questieFocus() then return false end
    end
    local now = tracked()
    if now and now > 0 then
        if now ~= target or not C_SuperTrack.SetSuperTrackedQuestID then return false end
        pcall(C_SuperTrack.SetSuperTrackedQuestID, 0)
        if tracked() ~= 0 then return false end
    end
    if target and target > 0 then
        suspended = {id = target, questie = old == target, session = ns.session}
    end
    return true
end

-- Restore only on an explicit toggle off, never on a roster change,
-- accepting the quest, or picking a different navigation target.
local function resumePersonal()
    local saved = suspended
    suspended = nil
    if not saved or saved.session ~= ns.session or tracked() ~= 0 or questieFocus() then return end
    local row = ns.byID[saved.id]
    if not (row and row.mine) or (ns.Adapter and ns.Adapter.InLog and ns.Adapter:InLog(saved.id) ~= true) then return end
    if C_SuperTrack.IsSuperTrackingUserWaypoint then
        local ok, waypoint = pcall(C_SuperTrack.IsSuperTrackingUserWaypoint)
        if not ok or (issecretvalue and issecretvalue(waypoint)) or waypoint then return end
    end
    if saved.questie then
        nativeFocus(saved.id, true, false)
    elseif C_SuperTrack.SetSuperTrackedQuestID then
        pcall(C_SuperTrack.SetSuperTrackedQuestID, saved.id)
    end
    if tracked() == saved.id then linked = saved.id end
end

-- Navigation is personal. Selecting a map target never publishes a party
-- goal and a received priority change never calls the navigation APIs.
function Focus:SetFocus(row, enabled, fromGame)
    if not ns.active or ns.preview or not row or ns.byID[row.id] ~= row then return end
    if not enabled and not self:IsFocused(row) then return end
    if InCombatLockdown() then return ns:Print("Focus a party quest after combat.") end
    -- A map click can arrive after abandoning a quest but before the
    -- next local log scan. Never navigate to a stale personal entry.
    if enabled and row.mine and ns.Adapter and ns.Adapter.InLog and ns.Adapter:InLog(row.id) == false then return end
    pending = nil
    if enabled and not row.mine and not pausePersonal() then
        return ns:Print("Could not clear the previous quest focus. Try again after the map updates.")
    end
    id, preview = nil, nil
    local previous = linked
    linked = row.mine and enabled and row.id or nil
    if row.mine then
        suspended = nil
        nativeFocus(row.id, enabled, fromGame, previous)
    else
        if enabled then
            id, preview = row.id, false
            observe()
            if badge and badge.id ~= id then badge = nil end
            if hovered and hovered.id ~= id then
                local hover = ns:Module("QuestMapHover")
                if hover and hover.ClearQuest then pcall(hover.ClearQuest, hovered.source) end
                hovered = nil
            end
            if ns.PartyPins and ns.PartyPins.Ensure then ns.PartyPins:Ensure(id) end
        else
            resumePersonal()
        end
        lastTracked = tracked()
    end
    highlight()
    ns:RequestRefresh()
end

-- WoW, OpenMap and DaylightUI use the same selection. Questie can clear
-- the old target before selecting the new one. Read the final ID once
-- after all listeners run, and revalidate it against this party's log.
local function followTarget(token)
    if token ~= pending or InCombatLockdown() then return end
    pending = nil
    if token.session ~= ns.session or not ns.active or ns.preview then return end
    local target = tracked()
    if not target or target == lastTracked then return end
    lastTracked = target
    if target == 0 then
        if linked then Focus:SetFocus(ns.byID[linked], false, true) end
    else
        local row = ns.byID[target]
        if row and row.mine then
            Focus:SetFocus(row, true, true)
        elseif id then
            -- A new personal selection can precede QT's next log scan.
            -- Yield immediately without writing to the new native target.
            id, preview, suspended = nil, nil, nil
            highlight()
            ns:RequestRefresh()
        end
    end
end

function Focus:SuperChanged()
    if not ns.active or ns.preview or pending then return end
    local token = {session = ns.session}
    pending = token
    C_Timer.After(0, function() followTarget(token) end)
end

local function outdated(target)
    return target and (not ns.active or ns.preview or target.session ~= ns.session
        or not ns.byID[target.id] or not ns.settings.partyPins)
end

function Focus:Refresh()
    if not ns.active or ns.preview or not next(ns.byID) then
        linked, pending, lastTracked, suspended = nil, nil, nil, nil
    else
        if pending then followTarget(pending) end
        -- Joining a group isn't a new click. Ignore notifications that
        -- only repeat the navigation target from the previous session.
        if not pending and lastTracked == nil then lastTracked = tracked() end
        if linked and (not ns.byID[linked] or not ns.byID[linked].mine) then linked = nil end
    end
    if ns.active and not ns.preview and ns.PartyPins and ns.settings.partyPins and not hooks.HighlightQuest then
        observe()
    end
    if outdated(badge) then badge = nil end
    if outdated(hovered) then hovered = nil end
    if not id and not badge and not hovered and not next(glowing) then return end
    local row = ns.byID[id]
    if id and (not row or preview ~= ns.preview or (not preview and (not ns.active or row.mine))) then
        id, preview, suspended = nil, nil, nil
    end
    highlight()
end

local function peerLocation(row)
    local map, x, y = nearestMap(iconsFor(row.id))
    if not map and ns.PartyPins and ns.PartyPins.Ensure then
        ns.PartyPins:Ensure(row.id)
        map, x, y = nearestMap(iconsFor(row.id))
    end
    if not map and ns.BlizzardPins and ns.BlizzardPins.MapForQuest then
        map, x, y = ns.BlizzardPins:MapForQuest(row.id)
    end
    -- Questie's focus filter may have hidden every marker for this quest.
    -- Locate a known goal before releasing the old personal selection.
    if not map and ns.PartyPins and ns.PartyPins.FocusLocation then
        return ns.PartyPins:FocusLocation(row)
    end
    return map, x, y
end

local function openPeerMap(map, x, y)
    local api, frame = OpenMapAPI, WorldMapFrame
    local open = frame and frame:IsShown()
    if open and x and y and api and api.WorldFromMap and api.ShowWorld then
        local ok, u, v = pcall(api.WorldFromMap, map, x / 100, y / 100)
        if ok and u and v then
            local shown, moved = pcall(api.ShowWorld, u, v)
            if shown and moved then return true end
        end
    end
    if open and frame:GetMapID() == map then return true end
    local compat = ns:Module("QuestieCompat")
    local ok, opened = pcall(compat and compat.OpenWorldMap, map)
    return ok and opened
end

function Focus:Toggle(row, source)
    if not row or ns.byID[row.id] ~= row then return end
    if ns.preview then
        local selected = self:IsFocused(row)
        clear()
        if not selected then id, preview = row.id, true end
        return ns:RequestRefresh()
    end
    if not ns.active or (row.mine and not source) then return end
    if source and row.mine and not linked and not id and self:MapTarget() == row.id then
        -- Adopt a pre-existing target only on an explicit click to clear it.
        linked = row.id
    end
    if self:IsFocused(row) then return self:SetFocus(row, false) end
    -- A badge click is already at the desired location. A tracker or
    -- journal selection can be on a completely different part of the map.
    if not row.mine and (not source or source == "journal") then
        if InCombatLockdown() then return ns:Print("Focus a party quest after combat.") end
        local map, x, y = peerLocation(row)
        -- A teammate's ready quest can be selected even though their
        -- last objective has disappeared and we have no personal hand-in.
        if not map and not source and not row.ready then
            local db = Questie and Questie.db
            if db and db.profile and db.profile.showPartyQuestObjectives == false then
                return ns:Print("Enable Show party members' tracked quest objectives in Questie's General settings.")
            end
            return ns:Print("No visible Questie objective markers for " .. row.title .. ". Check party tracking and map filters.")
        end
        if map and not openPeerMap(map, x, y) and not source then
            return ns:Print("Questie could not open the map for " .. row.title .. ".")
        end
    end
    self:SetFocus(row, true)
end
