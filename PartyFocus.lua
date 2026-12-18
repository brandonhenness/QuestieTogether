local _, ns = ...
local Focus = {}
ns.PartyFocus = Focus

-- Questie's normal focus acts on accepted quests and can hide other icons.
-- A party-only step borrows its map hover glow without changing either
-- Questie's TrackerFocus or Blizzard's super-tracked quest.
local id, preview, queued
local glowing, hooks = {}, {}

local function release(icon, data)
    glowing[icon] = nil
    -- An unloaded frame can already belong to a different quest.
    if icon.data == data and icon.questLogHovered then
        pcall(icon.SetHoverHighlight, icon, false)
    end
end

local function clear()
    id, preview = nil, nil
    for icon, data in pairs(glowing) do release(icon, data) end
end

local function iconsFor(questID)
    local map = ns:Module("QuestieMap")
    if not map or not map.GetFramesForQuest then return {} end
    local ok, frames = pcall(map.GetFramesForQuest, map, questID)
    local found = {}
    local function include(icon)
        local data = icon.data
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

local function highlight(icons)
    for icon, data in pairs(glowing) do
        if icons[icon] ~= data then release(icon, data) end
    end
    for icon, data in pairs(icons) do
        if not icon.questLogHovered and pcall(icon.SetHoverHighlight, icon, true) then
            glowing[icon] = data
        end
    end
end

local function queue()
    if queued or not id or preview then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Focus:Refresh()
    end)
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
    hook("QuestMapHover", "HighlightQuest", function(questID)
        if not id or preview then return end
        if questID == id then
            -- The host only takes ownership of its own registered frames.
            for icon, data in pairs(glowing) do
                if not data.ObjectiveData.QuestieTogether then glowing[icon] = nil end
            end
        else
            queue()
        end
    end)
    hook("QuestMapHover", "ClearQuest", queue)
    hook("QuestieMap", "DrawWorldIcon", function(_, data)
        if id and not preview and data and data.Id == id then queue() end
    end)
end

local function nearestMap(icons)
    local byArea, spawns, fallback = {}, {}, nil
    for icon in pairs(icons) do
        local area, map = icon.AreaID, icon.UiMapID
        if not icon.miniMapIcon and type(map) == "number" and map > 0 then
            fallback = math.min(fallback or map, map)
            if area and icon.x and icon.y then
                byArea[area] = map
                spawns[area] = spawns[area] or {}
                table.insert(spawns[area], {icon.x, icon.y})
            end
        end
    end
    local distances = ns:Module("DistanceUtils")
    if next(spawns) and distances and distances.GetNearestSpawn then
        local ok, _, area = pcall(distances.GetNearestSpawn, spawns)
        if ok and byArea[area] then return byArea[area] end
    end
    return fallback
end

function Focus:FocusedID()
    if id and preview == ns.preview then return id end
end

function Focus:IsFocused(row)
    return row ~= nil and id ~= nil and self:FocusedID() == row.id
end

-- Group only actual tracker entries. Both hosts apply their own visibility
-- filters before asking whether a quest belongs alongside the shared goals.
function Focus:ShouldGroup(row)
    return ns.active and not ns.preview and ns.settings and ns.settings.partySection
        and row and not row.outOfArea and row.mine
        and (row.shared or row.id == ns.pin or row.rank == 1 or row.retained == true)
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

function Focus:Refresh()
    if not id then return end
    local row = ns.byID[id]
    if not row or preview ~= ns.preview or (not preview and (not ns.active or row.mine)) then
        clear()
    elseif not preview then
        highlight(iconsFor(id))
    end
end

function Focus:Toggle(row)
    if not row or ns.byID[row.id] ~= row then return end
    if self:IsFocused(row) then
        clear()
    elseif ns.preview then
        clear()
        id, preview = row.id, true
    elseif ns.active and not row.mine then
        if InCombatLockdown() then return ns:Print("Focus a party quest after combat.") end
        local icons = iconsFor(row.id)
        local map = nearestMap(icons)
        if not map and ns.PartyPins then
            ns.PartyPins:Ensure(row.id)
            map = nearestMap(iconsFor(row.id))
        end
        if not map and ns.BlizzardPins then map = ns.BlizzardPins:MapForQuest(row.id) end
        if not map then
            local db = Questie and Questie.db
            if db and db.profile and db.profile.showPartyQuestObjectives == false then
                return ns:Print("Enable Show party members' tracked quest objectives in Questie's General settings.")
            end
            return ns:Print("No visible Questie objective markers for " .. row.title .. ". Check party tracking and map filters.")
        end
        local compat = ns:Module("QuestieCompat")
        local ok, opened = pcall(compat and compat.OpenWorldMap, map)
        if not ok or not opened then return ns:Print("Questie could not open the map for " .. row.title .. ".") end
        clear()
        id, preview = row.id, false
        observe()
        self:Refresh()
    else
        return
    end
    ns:RequestRefresh()
end
