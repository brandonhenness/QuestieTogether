local _, ns = ...
local Priority = {}
ns.Priority = Priority

-- A local quest in the party section uses the same distance rules even
-- when only its owner has it. Keep unrelated personal quests out.
function Priority:Candidate(row)
    if not row.mine then return row.turnedIn or row.players[1].state == "Not in log" end
    return row.rank == 0 or row.rank == 1 or row.shared or row.retained or ns.PartyFocus:ShouldGroup(row)
end

local function number(n)
    return not (issecretvalue and issecretvalue(n)) and type(n) == "number" and math.abs(n) < math.huge
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, v = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(v)) then return v end
end

local function position(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, x, y, world = pcall(fn, ...)
    if ok and number(x) and number(y) and number(world) then return x, y, world end
end

local function level(unit)
    local n = read(UnitEffectiveLevel, unit)
    if not number(n) or n < 1 then n = read(UnitLevel, unit) end
    if number(n) and n >= 1 then return n end
end

-- Pickup eligibility follows each actual character level, including
-- distant party members. Effective combat levels can stay fixed on level-up.
local function pickupLevels(old)
    local levels, changed = {}, false
    for i, m in ipairs(ns.members) do
        local n = m.online and read(UnitLevel, m.unit)
        if number(n) and n > 0 and n % 1 == 0 then levels[i] = n end
        if old and old[i] ~= levels[i] then changed = true end
    end
    return levels, changed
end

local function updateNotes(rows, levels)
    local changed = false
    for _, row in ipairs(rows) do
        local note = ns.Eligibility:LevelNote(row, levels)
        if row.levelNote ~= note then changed = true end
        row.levelNote = note
    end
    return changed
end

local function defer(row)
    return row.levelNote ~= nil and row.rank ~= 0 and not row.urgent and row.band ~= 0
end

-- With distance sorting disabled, preserve the original party order and
-- Questie's tie breaks. Just move level-blocked quests below the others.
local function byLevel(rows)
    for i, row in ipairs(rows) do
        row.standardOrder = row.standardOrder or i
        row.deferred = defer(row)
    end
    table.sort(rows, function(a, b)
        if a.deferred ~= b.deferred then return not a.deferred end
        return a.standardOrder < b.standardOrder
    end)
end

-- Ignore known distant helpers. If a client can't report party distances,
-- use the online party. Never send positions or levels over the party wire.
local function available(member)
    if member.unit == "player" then return true end
    if not member.online or read(UnitIsDeadOrGhost, member.unit) then return false end
    if UnitDistanceSquared then
        local ok, squared, checked = pcall(UnitDistanceSquared, member.unit)
        if ok and number(squared) and not (issecretvalue and issecretvalue(checked)) and checked == true then
            return squared <= 100 * 100
        end
    end
    return true
end

local function party()
    local count, known, total = 0, 0, 0
    for _, m in ipairs(ns.members) do
        if available(m) then
            count = count + 1
            local n = level(m.unit)
            if n then known, total = known + 1, total + n end
        end
    end
    return count, known > 0 and total / known or nil
end

local function metadata(row, lib, db, playerLevel)
    local log = C_QuestLog or {}
    local n = read(lib and lib.GetEffectiveQuestLevel, row.id, playerLevel)
    if not number(n) then n = read(log.GetQuestDifficultyLevel, row.id) end
    if not number(n) then n = read(db and db.QueryQuestSingle, row.id, "questLevel") end
    if number(n) and n > 0 then row.questLevel = n end
    local size = read(log.GetSuggestedGroupSize, row.id)
    if number(size) and size > 1 then row.suggestedSize = size end
    local tag = read(db and db.GetQuestTagInfo, row.id)
    if tag and db.questTagIds and tag == db.questTagIds.ELITE then row.elite = true end
end

-- Require a positive outstanding objective. A ready player can have an
-- empty objective list, and missing counts must not revive a finished step.
local function needed(row, index, kind)
    if not index then return row.finished < row.holders end
    local counted = kind == "monster" or kind == "item" or kind == "killcredit"
    for _, p in ipairs(row.players) do
        local q = p.quest
        local o = q and not q.ready and q.objectives[index]
        if o and not o.done and not (o.need and o.need > 0 and o.have and o.have >= o.need)
            and not (counted and o.kind == "other" and not o.need and not o.label) then return true end
    end
    return false
end

-- Keep the data independent of map icon visibility, sampling and clustering.
-- Cache the conversion, never a phase decision or the player's own position.
local converted = setmetatable({}, {__mode = "k"})
local function point(hbd, map, xy)
    local x, y = xy[1], xy[2]
    if not number(x) or not number(y) or x < 0 or x > 100 or y < 0 or y > 100 then return end
    local saved = converted[xy]
    if not saved or saved.map ~= map or saved.x ~= x or saved.y ~= y then
        local wx, wy, world = position(hbd.GetWorldCoordinatesFromZone, hbd, x / 100, y / 100, map)
        if not wx then return end
        saved = {map = map, x = x, y = y, wx = wx, wy = wy, world = world}
        converted[xy] = saved
    end
    return saved
end

local function prepare(row, maps, hbd, zones, phase, compat)
    local sites = row.sites
    row.sites = nil
    if not sites or not sites[1] or not hbd or not zones then return end
    local sequenced = read(compat and compat.IsQuestSequenced, row.id)
    local targets = {}
    for _, site in ipairs(sites) do
        if site.finish or (not sequenced and needed(row, site.index, site.kind)) then
            local area = site.area
            if maps[area] == nil then maps[area] = read(zones.GetUiMapIdByAreaId, zones, area) or false end
            local map = maps[area]
            if number(map) and map > 0 then
                local points = {}
                for _, xy in pairs(site.points) do
                    if type(xy) == "table" and (not xy[3] or read(phase and phase.IsSpawnVisible, xy[3]) == true) then
                        local p = point(hbd, map, xy)
                        if p then points[#points + 1] = p end
                    end
                end
                if points[1] then targets[#targets + 1] = {finish = site.finish, points = points} end
            end
        end
    end
    if targets[1] then row.targets = targets end
end

local function nearest(row, x, y, world)
    if not x or not row.targets then return end
    local best, action, handIn
    local mine = row.players[1].quest
    for _, target in ipairs(row.targets) do
        for _, p in ipairs(target.points) do
            if p.world == world then
                local dx, dy = p.wx - x, p.wy - y
                local d = dx * dx + dy * dy
                local immediate = d <= 30 * 30 and mine and (target.finish == "delivery"
                    or (target.finish == "turnin" and mine.ready)) or false
                if not best or (immediate and not handIn)
                    or (immediate == handIn and (d < best or (d == best and target.finish))) then
                    best, action, handIn = d, target.finish or "objective", immediate
                end
            end
        end
    end
    if best then return math.sqrt(best), action end
end

local labels = {turnin = "Turn-in", delivery = "Delivery", objective = "Objective"}
function Priority:Describe(row, hideRanking)
    if not row.order or row.outOfArea or row.category == 2 then return row.levelNote end
    local parts = {}
    if row.urgent then parts[1] = "2 min or less left" end
    if row.distance and not hideRanking then
        local yards = math.floor(row.distance + 0.5)
        local label = labels[row.action]
        local mine = row.players[1].quest
        if row.action == "turnin" and not (mine and mine.ready) then label = "Teammate's turn-in" end
        parts[#parts + 1] = label .. (yards < 5 and " nearby" or " ~" .. yards .. " yd")
    end
    if row.levelNote then
        parts[#parts + 1] = row.levelNote
    elseif not hideRanking and row.risk > 0 then
        if row.suggestedSize and row.suggestedSize > self.size then
            parts[#parts + 1] = self.size .. " of " .. row.suggestedSize .. " recommended players"
        elseif row.questLevel and self.average and row.questLevel - self.average >= 3 then
            parts[#parts + 1] = "Quest level " .. row.questLevel .. " · Party average " .. math.floor(self.average + 0.5)
        elseif row.elite then
            parts[#parts + 1] = "Elite"
        end
    end
    if parts[1] then return table.concat(parts, "  ·  ") end
end

-- Give an immediately usable hand-in its own band. To leave a band, walk
-- a little beyond the boundary. Moving around one camp shouldn't shuffle it.
local limits = {60, 150, 350, 800}
local function band(distance, handIn, previous)
    if not distance then return 5 end
    if handIn and distance <= (previous == 0 and 35 or 30) then return 0 end
    for i, limit in ipairs(limits) do
        if distance <= limit or (previous and previous <= i and distance <= limit * 1.12) then return i end
    end
    return 5
end

local function almostDone(row)
    if row.partial or not row.objectives[1] or row.finished == row.holders then return false end
    for _, o in ipairs(row.objectives) do
        if not o.complete and (not o.have or not o.need or o.have < o.need * 0.8) then return false end
    end
    return true
end

local function evaluate(row, old, x, y, world, size, average)
    local distance, action = nearest(row, x, y, world)
    local previous = old and old.action == action and old.world == world and old.band or nil
    local mine = row.players[1].quest
    local handIn = mine and (action == "delivery" or (action == "turnin" and mine.ready))
    row.distance, row.action, row.world = distance, action, world
    row.band = band(distance, handIn, previous)
    row.risk = 0
    if row.finished < row.holders and action ~= "turnin" and action ~= "delivery" then
        local gap = average and row.questLevel and row.questLevel - average or 0
        if (row.suggestedSize and size < row.suggestedSize) or gap >= 5 then row.risk = 2
        elseif gap >= 3 or (row.elite and size == 1) then row.risk = 1 end
    end
    -- A particularly hard fight can slip by one distance band, never
    -- disappear from the list or override a pin.
    row.rangeOrder = math.min(5, row.band + (row.risk == 2 and 1 or 0))
end

local function before(a, b)
    if a.category ~= b.category then return a.category < b.category end
    if a.urgent ~= b.urgent then return (a.urgent or math.huge) < (b.urgent or math.huge) end
    if a.deferred ~= b.deferred then return not a.deferred end
    if a.rangeOrder ~= b.rangeOrder then return a.rangeOrder < b.rangeOrder end
    if a.risk ~= b.risk then return a.risk < b.risk end
    -- Category already put every pin first. Compare the underlying goals
    -- within that group just as we do for unpinned quests.
    if a.normalRank ~= b.normalRank then return a.normalRank < b.normalRank end
    if a.missedCredit ~= b.missedCredit then return a.missedCredit end
    if a.holders ~= b.holders then return a.holders > b.holders end
    if a.almostDone ~= b.almostDone then return a.almostDone end
    return a.id < b.id
end

-- Only the local game can confirm a countdown. Ignore legacy timers
-- without a quest ID and never change the selected quest to read one.
local function deadlines()
    local list = read(C_QuestLog and C_QuestLog.GetQuestTimers)
    local result = {}
    if type(list) == "table" and not (issecrettable and issecrettable(list)) then
        for _, timer in ipairs(list) do
            if not (issecretvalue and issecretvalue(timer)) and type(timer) == "table"
                and not (issecrettable and issecrettable(timer)) and number(timer.questID) and number(timer.questTimer)
                and timer.questTimer > 0 then result[timer.questID] = timer.questTimer end
        end
    end
    return result
end

local lastX, lastY, lastWorld, nextMove, nextParty, nextDeadline
local function sort(rows, old, x, y, world, size, average, now)
    local timers = deadlines()
    local changed = false
    nextDeadline = math.huge
    for _, row in ipairs(rows) do
        evaluate(row, old and old[row.id] or row, x, y, world, size, average)
        local seconds = row.mine and row.category ~= 2 and timers[row.id]
        row.urgent = nil
        if seconds then
            if seconds <= 120 then row.urgent = seconds end
            nextDeadline = math.min(nextDeadline, now + (row.urgent or seconds - 120))
        end
        local waiting = defer(row)
        if row.deferred ~= waiting then changed = true end
        row.deferred = waiting
    end
    table.sort(rows, before)
    for index, row in ipairs(rows) do
        if row.order ~= index then changed = true end
        row.order = index
    end
    lastX, lastY, lastWorld, nextMove = x, y, world, now + 2
    Priority.size, Priority.average = size, average
    return changed
end

function Priority:Apply(rows, old)
    if ns.preview then return end
    local now = GetTime()
    nextParty = now + 5
    self.levels = pickupLevels()
    updateNotes(rows, self.levels)
    if not ns.settings.nearby then return byLevel(rows) end
    if self.zone ~= ns.PartyLocation.zone or self.session ~= ns.session then
        self.zone, self.session = ns.PartyLocation.zone, ns.session
        converted = setmetatable({}, {__mode = "k"})
    end
    local hbd, zones, phase = ns:Module("HBD"), ns:Module("ZoneDB"), ns:Module("Phasing")
    local db, lib, compat = ns:Module("QuestieDB"), ns:Module("QuestieLib"), ns:Module("QuestieCompat")
    local maps, playerLevel = {}, level("player")
    self.lastError = nil
    for _, row in ipairs(rows) do
        row.category = row.rank == 0 and 0 or (self:Candidate(row) and 1 or 2)
        row.almostDone = almostDone(row)
        if row.category < 2 and not row.outOfArea then
            metadata(row, lib, db, playerLevel)
            local ok, err = pcall(prepare, row, maps, hbd, zones, phase, compat)
            if not ok then self.lastError = tostring(err) end
        else
            row.sites = nil
        end
    end
    local x, y, world = position(hbd and hbd.GetPlayerWorldPosition, hbd)
    local size, average = party()
    sort(rows, old, x, y, world, size, average, now)
end

-- The party ticker already runs twice per second. Reuse prepared sites,
-- avoid log rescans and sync traffic, and repaint for order or eligibility changes.
function Priority:Tick(now)
    local rows = ns.rows
    if ns.preview or not rows[1] or not nextParty or (InCombatLockdown and InCombatLockdown()) then return end
    local nearby = ns.settings.nearby and rows[1].order
    if now < nextParty and (not nearby or now < nextMove) then return end
    local size, average = self.size, self.average
    local notesChanged = false
    if now >= nextParty then
        local levels, changed = pickupLevels(self.levels)
        self.levels = levels
        if changed then notesChanged = updateNotes(rows, levels) end
        if nearby then size, average = party() end
        nextParty = now + 5
    end
    if not nearby then
        if notesChanged then byLevel(rows) end
        return notesChanged
    end
    nextMove = now + 2
    local hbd = ns:Module("HBD")
    local x, y, world = position(hbd and hbd.GetPlayerWorldPosition, hbd)
    if not notesChanged and now < nextDeadline and size == self.size and average == self.average and world == lastWorld
        and (not x or ((x - lastX)^2 + (y - lastY)^2 < 25)) then return end
    return sort(rows, nil, x, y, world, size, average, now) or notesChanged
end
