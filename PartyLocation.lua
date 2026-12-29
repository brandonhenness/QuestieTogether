local _, ns = ...
local Location = {}
ns.PartyLocation = Location

-- Use Questie area IDs throughout. UI map IDs and instance IDs belong to
-- separate namespaces, and the map the player is browsing can be anywhere.
local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function area(id)
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 then return id end
end

-- Forever sometimes reports only the continent in a dungeon approach.
-- The entrance and dungeon can have different localized names.
local function namedEntrance(zones, real, cave, dungeon, name, alias, extra)
    local caveName = read(C_Map and C_Map.GetAreaInfo, cave)
    local dungeonName = read(zones.GetLocalizedDungeonName, zones, dungeon)
    local function named(text)
        if type(text) ~= "string" or text == "" then return false end
        return text == caveName or text == dungeonName or text == name or text == alias or text == extra
    end
    return named(real) or named(read(GetSubZoneText)) or named(read(GetMinimapZoneText))
end

local function wailingEntrance(zones, id, parent, real)
    local ids = zones.zoneIDs or {}
    local dungeon, cave = ids.WAILING_CAVERNS or 718, ids.WAILING_CAVERNS_ENTRANCE or 6511
    local barrens = ids.THE_BARRENS or 17
    if parent and parent ~= barrens and parent ~= dungeon and id ~= cave
        and parent ~= (ids.KALIMDOR or 10073) and parent ~= (ids.AZEROTH or 10089) then return end

    -- UI map 11 is the entrance cave. Instance 43 is handled separately.
    if id == cave or id == dungeon or read(C_Map and C_Map.GetBestMapForUnit, "player") == 11
        or namedEntrance(zones, real, cave, dungeon, "Wailing Caverns", "The Wailing Caverns", "Cavern of Mists") then
        return parent == barrens and id or cave, dungeon
    end
end

-- The outdoor courtyard and four portals extend northeast of Questie's
-- entrance pin. Use the player's Tirisfal coordinates even on a continent
-- map. Keep the meeting stone and Scarlet Watch Post to the south out.
local function inCourtyard()
    local pos = read(C_Map and C_Map.GetPlayerMapPosition, 1420, "player")
    if not pos or (issecrettable and issecrettable(pos)) then return end
    local x, y
    if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    return area(x) and area(y) and x >= .82 and x <= .865 and y >= .29 and y <= .35
end

local function scarletEntrance(zones, id, parent, real)
    local ids = zones.zoneIDs or {}
    local dungeon, gate = ids.SCARLET_MONASTERY or 796, ids.SCARLET_MONASTERY_ENTRANCE or 5511
    local tirisfal = ids.TIRISFAL_GLADES or 85
    if parent and parent ~= tirisfal and parent ~= dungeon and id ~= gate
        and parent ~= (ids.EASTERN_KINGDOMS or 10074) and parent ~= (ids.AZEROTH or 10089) then return id end
    local exterior = parent == tirisfal and id or gate
    if id == gate or parent == dungeon or read(C_Map and C_Map.GetBestMapForUnit, "player") == 19
        or namedEntrance(zones, real, gate, dungeon, "Scarlet Monastery", "Scarlet Monastery Entrance") then
        return exterior, dungeon
    end
    -- Defer the coordinate check until a quest actually uses this dungeon.
    return id, dungeon, true
end

local function current(zones, inside)
    local player = ns:Module("QuestiePlayer")
    if inside and GetInstanceInfo then
        local ok, name, _, _, _, _, _, _, instance = pcall(GetInstanceInfo)
        if ok then
            local lookup = zones.instanceIdToAreaId
            local dungeon = lookup and area(instance) and area(lookup[instance])
            if dungeon then return dungeon end
            if not (issecretvalue and issecretvalue(name)) and type(name) == "string" then
                dungeon = area(read(zones.GetAreaIdByName, zones, name))
                if dungeon then return dungeon end
            end
        end
    end
    local id = area(read(player and player.GetCurrentZoneId, player))
    local name = read(GetRealZoneText)
    if not id and name then id = area(read(zones.GetAreaIdByName, zones, name)) end
    if inside == false then
        local parent = id and (area(read(zones.GetParentZoneId, zones, id)) or id)
        local exterior, dungeon = wailingEntrance(zones, id, parent, name)
        if exterior then return exterior, dungeon end
        return scarletEntrance(zones, id, parent, name)
    end
    return id
end

local function matches(row, here, db, tracker, active, zones, sites, acrossBorder)
    local id = row.id
    local display = read(tracker and tracker.GetQuest, id)
    local quest = display and display.enrichment
    if not quest then
        local entry = read(active and active.Get, id)
        quest = entry and entry.quest
    end
    local zone = area(display and display.zoneOrSort) or area(quest and quest.zoneOrSort)
        or area(read(db.QueryQuestSingle, id, "zoneOrSort"))
    local found = here(zone, row)
    if found and not sites then return true end
    -- An accepted quest can be filed under a different native zone from
    -- QuestieDB's category. Prefer our own log to a cached tracker heading.
    local mine = row.players[1].quest
    if not zone or (mine and not read(zones.IsDungeonZone, zone)) then
        local header = (mine and mine.header) or (display and display.zoneName)
        if header and here(read(zones.GetAreaIdByName, zones, header), row) then found = true end
    end
    if found and not sites then return true end

    -- Use original spawn areas, never a marker projected to the dungeon
    -- entrance. A teammate may still need an objective we already finished.
    -- A zone match is enough to display a row. For ordering we also need
    -- the original points of *all* relevant objectives, not just the first.
    local objectiveIndex, objectiveType, finish
    local corrections = ns:Module("QuestieCorrections")
    local hidden = corrections and corrections.questNPCBlacklist
    local function spawns(list, skipDistance)
        for key, points in pairs(list or {}) do
            local localArea = here(key, row)
            if localArea then
                found = true
                if not sites then return true end
            end
            -- The exterior cave's real targets (e.g. Mad Magglish) use
            -- Barrens coordinates. They can contribute distance without
            -- turning the whole Barrens into the current area.
            if sites and not skipDistance and type(points) == "table"
                and (localArea or (row.entranceQuest and key == 17 and Location.zone == 6511)
                    or (acrossBorder and area(key) and read(zones.IsDungeonZone, key) == false)) then
                sites[#sites + 1] = {area = key, points = points, index = objectiveIndex,
                    kind = objectiveType, finish = finish}
            end
        end
    end
    local function target(getter, key, lookup)
        if key and lookup then return spawns(read(lookup, key, "spawns")) end
        local obj = key and read(getter, db, key)
        return obj and spawns(obj.spawns, finish and obj.friendly == false)
    end
    -- An item may still be needed by a teammate after Questie has stopped
    -- building our map notes. Look up actual drops in the original areas.
    local function itemHere(key)
        local item = key and read(db.GetItem, db, key)
        if not item or item.Id ~= key or item.Hidden or type(item.Sources) ~= "table" then return end
        local vendors = {}
        for _, source in pairs(item.Sources) do
            -- A vendor can also appear in the drop list under the same NPC ID.
            if source.Type == "monster" and source.Vendor and source.Id then vendors[source.Id] = true end
        end
        for _, source in pairs(item.Sources) do
            if source.Type == "monster" and not vendors[source.Id] and not (hidden and hidden[source.Id])
                and target(db.GetNPC, source.Id, db.QueryNPCSingle) then return true end
            if source.Type == "object" and not source.Vendor
                and target(db.GetObject, source.Id, db.QueryObjectSingle) then return true end
        end
    end
    local function objective(o, definition)
        -- A live objective can exist while its spawn list is still empty.
        -- Prefer populated lists, including corrections limiting an otherwise
        -- widespread target to a particular zone.
        if definition and not o.Coordinates and not (o.spawnList and next(o.spawnList))
            and (not o.Id or o.Id == definition.Id) then o = definition end
        objectiveType = o.Type or (definition and definition.Type)
        if o.Coordinates and next(o.Coordinates) then return spawns(o.Coordinates) end
        if o.spawnList and next(o.spawnList) then
            for _, source in pairs(o.spawnList) do
                local vendor = source.Vendor or (source.ItemId and not source.Hostile
                    and type(source.TooltipKey) == "string" and source.TooltipKey:match("^m_"))
                if spawns(source.Spawns, vendor) then return true end
            end
            return false
        end
        if o.Type == "item" then return itemHere(o.Id) end
        if o.Type == "spell" and o.ItemSourceId then return itemHere(o.ItemSourceId) end
        if o.Type == "killcredit" then
            for _, npc in ipairs(o.IdList or {}) do
                if not (hidden and hidden[npc]) and target(db.GetNPC, npc) then return true end
            end
        end
        if o.Type == "monster" and not (hidden and hidden[o.Id]) then return target(db.GetNPC, o.Id) end
        if o.Type == "object" then return target(db.GetObject, o.Id) end
    end

    if not quest and (not db.QuestPointers or db.QuestPointers[id]) then quest = read(db.GetQuest, id) end
    quest = quest or {}
    if not zone and here(quest.zoneOrSort, row) then found = true end
    if found and not sites then return true end
    local checkFinisher = row.finished > 0
    if row.finished < row.holders then
        local objectives = quest.Objectives
        if not objectives or not next(objectives) then objectives = (display and display.Objectives) or {} end
        local definitions, seen = quest.ObjectiveData or {}, {}
        for index, o in pairs(objectives) do
            local native = o.NativeIndex or o.Index or index
            local progress = row.objectives[native]
            seen[native] = true
            objectiveIndex = native
            if (progress and not progress.complete or not progress and not o.Completed)
                and objective(o.enrichment or o, progress and definitions[native]) then return true end
        end
        for index, o in pairs(definitions) do
            local progress = row.objectives[index]
            objectiveIndex = index
            if not seen[index] and progress and not progress.complete and objective(o) then return true end
        end
        for _, o in pairs(quest.SpecialObjectives or {}) do
            objectiveIndex = o.RealObjectiveIndex
            local progress = objectiveIndex and row.objectives[objectiveIndex]
            if (progress and not progress.complete or not progress and not o.Completed) and objective(o) then return true end
        end
        -- Deliveries such as Mura Runetotem (3301) have a source item and
        -- no objectives. The destination is relevant before a ready flag
        -- arrives. A missing log snapshot alone cannot establish this.
        if type(quest.sourceItemId) == "number" and quest.sourceItemId > 0
            and quest.ObjectiveData and not next(definitions) and not quest.triggerEnd
            and not next(objectives) and not next(row.objectives)
            and not (quest.SpecialObjectives and next(quest.SpecialObjectives)) then
            checkFinisher = true
        end
    end
    if checkFinisher then
        objectiveIndex, finish = nil, row.finished > 0 and "turnin" or "delivery"
        local targets = quest.Finisher or (display and display.Finisher) or {}
        for _, npc in ipairs(targets.NPC or {}) do if target(db.GetNPC, npc) then return true end end
        for _, obj in ipairs(targets.GameObject or {}) do if target(db.GetObject, obj) then return true end end
    end
    return found
end

-- Showing all zones should never allow offers of distant quests. Automation
-- requires a positive location match, even when the display filter is off.
function Location:Apply(rows)
    self.zone, self.lastError, self.courtyard = nil, nil, nil
    local filter = ns.settings.localPartyQuests
    local nearby = ns.settings.nearby and ns.Priority
    -- Even when viewing all party areas, a player's own unshared quests
    -- belong at the top only if they have a confirmed local match.
    if ns.preview or not (filter or nearby or ns.settings.partySection or ns.settings.autoShare or ns.settings.autoAccept) then return end
    local zones, db = ns:Module("ZoneDB"), ns:Module("QuestieDB")
    if not zones or not db then return end
    local inside = read(IsInInstance)
    local zone, entrance, checkCourtyard = current(zones, inside)
    if not zone then return end
    local tracker, active = ns:Module("TrackerData"), ns:Module("ActiveQuests")
    local parent = area(read(zones.GetParentZoneId, zones, zone)) or zone
    self.zone = parent
    local memo = {[zone] = parent, [parent] = parent}
    local acrossBorder = not filter and inside == false and read(zones.IsDungeonZone, parent) == false
    local function here(id, row)
        if not area(id) then return false end
        -- Wings such as the Armory can use a separate Questie area ID.
        if memo[id] == nil then memo[id] = area(read(zones.GetParentZoneId, zones, id)) or id end
        local root = memo[id]
        -- Display dungeon work in the approach without treating the portal
        -- as an objective, a turn-in point or permission to auto-share.
        if root == entrance then
            if checkCourtyard and self.courtyard == nil then self.courtyard = read(inCourtyard) == true end
            if not checkCourtyard or self.courtyard then row.entranceQuest = true end
            return false
        end
        return root == parent
    end
    for _, row in ipairs(rows) do
        row.entranceQuest = nil
        -- A personal quest can qualify for the party section through the
        -- very NPC or objective we are about to look up. Collect its points
        -- on this pass and let Priority check the confirmed area afterwards.
        local collect = nearby and ((row.mine and ns.settings.partySection) or nearby:Candidate(row))
        local sites = collect and {} or nil
        local ok, localQuest = pcall(matches, row, here, db, tracker, active, zones, sites, acrossBorder)
        if ok then
            row.sites = sites
            row.localQuest = localQuest == true
            row.outOfArea = filter and not (localQuest or row.entranceQuest)
        else
            self.lastError = tostring(localQuest)
        end
    end
end

-- Crossing the courtyard need not fire a zone event. Only check while a
-- Scarlet Monastery quest depends on position, and refresh on changes.
function Location:CourtyardChanged(now)
    if self.courtyard == nil or now < (self.nextCheck or 0) or (InCombatLockdown and InCombatLockdown()) then return end
    self.nextCheck = now + 1
    return self.courtyard ~= (read(inCourtyard) == true)
end
