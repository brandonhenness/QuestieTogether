local _, ns = ...
local Adapter = {}
ns.Adapter = Adapter

-- Avoid ImportModule. It creates new entries for missing internal modules.
function ns:Module(name)
    local modules = QuestieLoader and QuestieLoader._modules
    if type(modules) == "table" and type(modules[name]) == "table" then return modules[name] end
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function clean(v)
    if not (issecretvalue and issecretvalue(v)) then return v end
end

local function count(n)
    n = clean(n)
    if type(n) == "number" and n >= 0 and n <= 10000000 and n % 1 == 0 then return n end
end

local function validID(id)
    return count(id) and id > 0
end

local function readable(t)
    return not (issecretvalue and issecretvalue(t)) and type(t) == "table"
        and not (issecrettable and issecrettable(t))
end

-- Questie owns the QuestieDB compatibility check. Wait for its public
-- readiness signal, independent of either addon's release label.
local subscribed
function Adapter:Connect(ready)
    if ns.ready then return true end
    local api = type(Questie) == "table" and Questie.API
    if type(api) ~= "table" then return false end
    local available = clean(api.isReady) == true
    if not available then
        if subscribed == api then return true end
        if type(api.RegisterOnReady) ~= "function" then return false end
    end
    local function onReady()
        if ns.ready or type(Questie) ~= "table" or Questie.API ~= api then return end
        subscribed = nil
        if type(api.RegisterForQuestUpdates) == "function" then
            pcall(api.RegisterForQuestUpdates, function()
                if ns.active then ns:RequestRefresh(true) end
            end)
        end
        ready()
    end
    if available then
        onReady()
        return true
    end
    local ok, result = pcall(api.RegisterOnReady, onReady)
    if ns.ready then return true end -- The callback can run synchronously.
    if not ok or clean(result) == false then return false end
    subscribed = api
    return true
end

local function field(id, key)
    local db = ns:Module("QuestieDB")
    return read(db and db.QueryQuestSingle, id, key)
end

function Adapter:Title(id)
    local title = field(id, "name") or read(C_QuestLog and C_QuestLog.GetTitleForQuestID, id)
    return type(title) == "string" and title ~= "" and title or ("Quest #" .. id)
end

-- Check a later quest reported by Questie even when it isn't in our own
-- log. Only a positive reply verifies membership. It supplies no counts.
function Adapter:ConfirmsQuest(unit, id)
    if not unit or (IsInInstance and read(IsInInstance) ~= false) then return false end
    return read(C_QuestLog and C_QuestLog.IsUnitOnQuest, unit, id) == true
end

-- Preserve nil when the character's status is unavailable. This matters
-- for a second required branch that may have been finished long ago.
function Adapter:CompletionFlag(id)
    local log = C_QuestLog
    if not validID(id) or not log then return end
    local compat = ns:Module("QuestieCompat")
    local check = log.IsQuestFlaggedCompleted or (compat and compat.IsQuestFlaggedCompleted)
    return read(check, id)
end

function Adapter:InLog(id)
    local log = C_QuestLog
    local present = read(log and log.IsOnQuest, id)
    -- During a rebuild the two lookups can briefly disagree. Don't treat
    -- that as a confirmed absence for a map entry, turn-in or abandonment.
    if present == false and validID(read(log.GetLogIndexForQuestID, id)) then return nil end
    return present
end

-- The journal can report a hand-in before IsComplete or Questie's
-- objective cache catches up. Neither flag means it was handed in.
function Adapter:ReadyForTurnIn(id)
    local log = C_QuestLog
    return read(log and log.IsComplete, id) == true or read(log and log.ReadyForTurnIn, id) == true
end

-- A quest leaving the log can also mean abandonment, and a ready quest
-- hasn't been turned in yet.
function Adapter:TurnedIn(id)
    local log = C_QuestLog
    if self:CompletionFlag(id) ~= true or self:InLog(id) ~= false
        or read(log.IsRepeatableQuest, id) ~= false then return false end
    local db = ns:Module("QuestieDB")
    if db and (read(db.IsRepeatable, id) or read(db.IsDailyQuest, id)
        or read(db.IsWeeklyQuest, id) or read(db.IsMonthlyQuest, id)) then return false end
    return true
end

-- Only follow a single required predecessor or the required members of an AND
-- group. A successor, a breadcrumb or one of several alternatives is not proof.
function Adapter:Parents(id, linear)
    local parents = {}
    local single = field(id, "preQuestSingle")
    local group = field(id, "preQuestGroup")
    if linear then
        -- Check the raw lists before filtering them. An AND group can
        -- otherwise look linear when only one member survives filtering.
        local hasSingle = readable(single) and next(single)
        if hasSingle and readable(group) and next(group) then return parents end
        local list = hasSingle and single or group
        if not readable(list) or next(list) ~= 1 or next(list, 1) then return parents end
    end
    local function add(parent, strict)
        if not validID(parent) or parent == id then return end
        local links = field(parent, "exclusiveTo")
        if not strict and type(links) == "table" and next(links) then return end
        if field(parent, "breadcrumbForQuestId") == id then return end
        parents[#parents + 1] = parent
    end
    if readable(single) and next(single) then
        if #single == 1 then add(single[1]) end
    elseif readable(group) then
        for _, parent in ipairs(group) do
            if type(clean(parent)) == "number" then add(math.abs(parent), parent < 0) end
        end
    end
    return parents
end

-- Add context only to a tooltip's copy of the party route. The active
-- steps are also used for recommendations and turn-in reports.
function Adapter:ChainContext(steps)
    local db = not ns.preview and ns:Module("QuestieDB")
    if not db or not db.QueryQuestSingle or not steps[1] then return steps, 0, 0 end
    local corrections = ns:Module("QuestieCorrections")
    local hidden = corrections and corrections.hiddenQuests
    local seen, previous, result = {}, {}, {}
    for _, step in ipairs(steps) do seen[step.id] = true end
    local function lookup(id)
        if not validID(id) or seen[id] or (db.QuestPointers and not db.QuestPointers[id])
            or (hidden and hidden[id]) then return end
        local title = field(id, "name")
        if type(title) ~= "string" or not title:find("%S") then return end
        seen[id] = true
        return {id = id, title = title}
    end
    -- The known path selects a branch. Its earlier quests may lead to
    -- several different chains and have no single forward pointer.
    local id = steps[1].id
    for _ = 1, 30 do
        local parent = lookup(self:Parents(id, true)[1])
        if not parent then break end
        previous[#previous + 1], id = parent, parent.id
    end
    for i = #previous, 1, -1 do result[#result + 1] = previous[i] end
    for _, step in ipairs(steps) do result[#result + 1] = step end
    -- Let Questie select the player's race/class version. Only extend
    -- forward when the next quest also requires this exact predecessor.
    id = steps[#steps].id
    for _ = 1, 30 do
        local child
        if db.GetNextQuestInChain then child = read(db.GetNextQuestInChain, id)
        else child = field(id, "nextQuestInChain") end
        local step = lookup(child)
        if not step or self:Parents(child, true)[1] ~= id then break end
        result[#result + 1], id = step, child
    end
    return result, #previous, #result - #steps - #previous
end

local kinds = {m = "monster", i = "item", k = "monster", item = "item", monster = "monster", killcredit = "monster"}
local function objectives(raw, remote)
    local result = {}
    if type(raw) ~= "table" then return result end
    -- Empty client rows are possible. Keep the original objective indices intact.
    local n = 0
    for i in pairs(raw) do
        if type(i) == "number" and i > n and i <= 32 then n = i end
    end
    for i = 1, n do
        local v = type(raw[i]) == "table" and raw[i] or {}
        local rawKind = clean(v.type)
        local kind = kinds[rawKind] or "other"
        local have = count(remote and clean(v.fulfilled) or v.numFulfilled)
        local need = count(remote and clean(v.required) or v.numRequired)
        if need == 0 then have, need = nil, nil end
        local label = clean(v.text)
        if type(label) == "string" and label ~= "" then
            -- Wording is for display only. Identity and arithmetic never depend on locale.
            label = label:gsub("^%s*%d+%s*/%s*%d+%s+", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
            if label == "" then label = nil end
        else label = nil end
        -- Only an explicit local flag can establish an event without a
        -- quota. Empty slots and Questie's synthetic 0/0 flags are unknown.
        local finished, done = clean(v.finished)
        -- Forever can return 1/1 before an interactable has been used.
        -- Questie also waits for the explicit finished flag in this case.
        if not remote and rawKind == "object" and have == 1 and need == 1 and finished == false then
            have = 0
        end
        if need then done = finished == true or (have and have >= need) or false
        elseif not remote and type(finished) == "boolean" then done = finished end
        result[i] = {kind = kind, have = have, need = need, done = done, label = label}
        if kind == "other" and rawKind then result[i].isObject = rawKind == "object" or rawKind == "o" end
    end
    return result
end

-- The party total can be several times a single item's quota. Match the
-- original reports before attaching wording from this client's quest data.
local function reportedSlot(row, index, defs)
    local kind, need
    for _, player in ipairs(row.players) do
        local quest = readable(player) and player.quest
        local list = readable(quest) and quest.objectives
        local obj = readable(list) and list[index]
        if readable(obj) and player.source ~= "membership" then
            if issecretvalue and (issecretvalue(obj.need) or issecretvalue(obj.sourceID)) then return end
            local k, n, done = clean(obj.kind), count(obj.need), clean(obj.done)
            if not k or (not n and not (k == "other" and type(done) == "boolean"))
                or (kind and (k ~= kind or n ~= need)) then return end
            -- Questie's packets can compact the slots. Check the source
            -- when supplied, otherwise require a complete objective list.
            if obj.sourceID then
                local def = defs and defs[index]
                if not validID(obj.sourceID) or not readable(def)
                    or obj.sourceID ~= (clean(def.Id) or clean(def.RootId)) then return end
            elseif player.source == "questie" and (not defs or #list ~= #defs) then return end
            kind, need = k, n
        end
    end
    return kind, need
end

local otherKinds = {object = "other", event = "other", log = "other", spell = "other", reputation = "other"}
local nameQueries = {item = "QueryItemSingle", object = "QueryObjectSingle",
    monster = "QueryNPCSingle", killcredit = "QueryNPCSingle"}
local function matchesSlot(kind, need, rawType, required)
    if issecretvalue and (issecretvalue(rawType) or issecretvalue(required)) then return false end
    return (kinds[rawType] or otherKinds[rawType]) == kind and (not required or required == 0 or required == need)
end

local function wording(text)
    text = clean(text)
    if type(text) == "string" and text:find("%S") then return text end
end

local function slotLabel(row, index, lib, loaded, db, defs)
    local kind, need = reportedSlot(row, index, defs)
    if not kind then return end
    local native = readable(loaded) and loaded[index]
    if readable(native) then
        if not matchesSlot(kind, need, native.type, native.numRequired) then return end
        local text = wording(native.text)
        if text then return wording(read(lib.GetFullObjectiveText, text) or text) end
    end
    local def = defs and defs[index]
    if not readable(def) or not matchesSlot(kind, need, def.Type, def.Needed)
        or clean(def.IsSourceItem) or clean(def.IsRequiredSourceItem) then return end
    local text = wording(def.Text)
    if text then return text end
    local query = nameQueries[def.Type]
    local id = def.Type == "killcredit" and clean(def.RootId) or clean(def.Id)
    if query and validID(id) then return wording(read(db[query], id, "name")) end
end

-- Questie primes Blizzard's cache even for quests outside our log. Its
-- result can have holes. Recheck on the next hover instead of caching misses.
function Adapter:ObjectiveLabels(row)
    local labels = {}
    if ns.preview or not readable(row) or not validID(row.id)
        or not readable(row.objectives) or not readable(row.players) then return labels end
    local lib, db, loaded, defs, checked
    for index, goal in ipairs(row.objectives) do
        if readable(goal) and not (issecretvalue and (issecretvalue(goal.index) or issecretvalue(goal.label)))
            and (not goal.index or goal.index == index)
            and (not goal.label or goal.label == "" or goal.label == "Objective " .. index) then
            if not checked then
                local compat = ns:Module("QuestieCompat")
                if compat and compat.IsQuestSequenced and read(compat.IsQuestSequenced, row.id) ~= false then return labels end
                lib, db, checked = ns:Module("QuestieLib"), ns:Module("QuestieDB"), true
                loaded = read(lib and lib.GetLoadedQuestObjectives, row.id)
                local q = read(db and db.GetQuest, row.id)
                if readable(q) and clean(q.Id) == row.id and readable(q.ObjectiveData) then defs = q.ObjectiveData end
            end
            labels[index] = slotLabel(row, index, lib, loaded, db, defs)
        end
    end
    return labels
end

local function excludedEntry(info)
    return (issecretvalue and (issecretvalue(info.isHidden) or issecretvalue(info.isInternalOnly)))
        or info.isHidden or info.isInternalOnly
end

function Adapter:LocalLog(previous)
    local log, cache = C_QuestLog, ns:Module("QuestLogCache")
    local quests, excluded = {}, {}
    local ok, size, expected = pcall(log and log.GetNumQuestLogEntries)
    if not ok or not count(size) or size > 500 then return quests, false end
    expected = count(expected)
    local found, valid, header = 0, true
    local function add(id, title, zoneName)
        local saved = read(cache and cache.TryGetQuest, id)
        local ready = self:ReadyForTurnIn(id)
        local raw = readable(saved) and saved.objectives
        if not raw or (saved.isComplete == 1) ~= ready then raw = read(log.GetQuestObjectives, id) end
        quests[id] = {title = title, header = zoneName, ready = ready, objectives = objectives(raw)}
        found = found + 1
    end

    -- The first count includes visible headers. It is not necessarily the
    -- last valid index. Like Questie's tracker, read through folded zones
    -- without touching the user's folds or selected quest.
    for i = 1, 500 do
        if i > size and (not expected or found >= expected) then break end
        local info = read(log.GetInfo, i)
        if not readable(info) then
            if i > size then break end
            valid, header = false, nil
        elseif clean(info.isHeader) then
            header = clean(info.title)
        else
            local id = clean(info.questID)
            if excludedEntry(info) then
                if validID(id) then excluded[id] = true end
            elseif not validID(id) or quests[id] then
                valid = false
            else
                add(id, clean(info.title), i <= size and header or nil)
            end
        end
    end

    -- The list can temporarily omit entire zones. Cached IDs are hints
    -- only. Verify membership with WoW and get fresh counts before sharing.
    if expected and (found < expected or (size == 0 and previous and next(previous))) then
        local function recover(id, watched)
            if not validID(id) or quests[id] or excluded[id] or self:InLog(id) ~= true then return end
            local index = read(log.GetLogIndexForQuestID, id)
            local info = validID(index) and read(log.GetInfo, index)
            if readable(info) then
                if clean(info.questID) == id and not clean(info.isHeader) and not excludedEntry(info) then
                    add(id, clean(info.title), previous and previous[id] and previous[id].header)
                end
            elseif previous and previous[id] then
                add(id, previous[id].title, previous[id].header)
            elseif watched then
                add(id, self:Title(id))
            end
        end
        for id in pairs(previous or {}) do recover(id) end
        if found < expected then
            local watches = count(read(log.GetNumQuestWatches)) or 0
            for i = 1, math.min(100, watches) do
                recover(read(log.GetQuestIDForQuestWatchIndex, i), true)
            end
        end
        local function check(module, method)
            if found >= expected then return end
            local candidates = read(module and module[method])
            if readable(candidates) then
                for id in pairs(candidates) do recover(id) end
            end
        end
        check(ns:Module("TrackerData"), "GetQuests")
        check(ns:Module("ActiveQuests"), "GetAll")
    end
    return quests, valid and expected == found, expected
end

-- Questie stores NPCs and objects separately. Don't pick a destination
-- when the quest can be handed in to more than one NPC or an object.
function Adapter:TurnInNPC(id)
    local targets = field(id, "finishedBy")
    if not readable(targets) then return end
    local npcs, objects = targets[1], targets[2]
    if not readable(npcs) or #npcs ~= 1 or not validID(npcs[1]) then return end
    if objects ~= nil and (not readable(objects) or next(objects)) then return end
    local db = ns:Module("QuestieDB")
    local name = read(db and db.QueryNPCSingle, npcs[1], "name")
    if type(name) == "string" and name ~= "" then return name end
end

-- Forever sometimes replaces the last counter with the single row Questie
-- renders as "Quest Complete!". Only pass this signal to local notifications.
local function finishLine(line)
    if issecretvalue and (issecretvalue(line.numFulfilled) or issecretvalue(line.numRequired)
        or issecretvalue(line.completed) or issecretvalue(line.leftText)) then return false end
    if type(line.leftText) ~= "string" or line.leftText == QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST then return false end
    if (line.numFulfilled ~= nil or line.numRequired ~= nil)
        and not (line.numFulfilled == 0 and line.numRequired == 0) then return false end
    return line.completed == true or (line.completed == nil and line.leftText == QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST)
end

-- Use the same Blizzard party progress as Questie's Forever tracker hover.
-- Only the roster GUID identifies a player. The localized name, objective
-- text and "On quest" row cannot establish counts or turn-in readiness.
local function partyProgress(id, expected, cache)
    local types = Enum and Enum.TooltipDataLineType
    if not types or not types.QuestPlayer or not types.QuestObjective or not expected[1] then return end
    -- A missing quota cannot pass the full-sequence check below.
    for _, obj in ipairs(expected) do
        if not obj.need or obj.need <= 0 then return end
    end
    local compat = ns:Module("QuestieCompat")
    if compat and compat.IsQuestSequenced and read(compat.IsQuestSequenced, id) ~= false then return end
    local data = read(C_TooltipInfo and C_TooltipInfo.GetQuestPartyProgress, id, true, false)
    if not readable(data) then return end
    local surface = TooltipUtil and TooltipUtil.SurfaceArgs
    if surface then surface(data) end
    if not readable(data.lines) then return end
    local byGUID, list = {}, nil
    for _, line in ipairs(data.lines) do
        if not readable(line) then return end
        if surface then surface(line) end
        local kind = clean(line.type)
        if not kind then return end
        if kind == types.QuestPlayer then
            list = nil
            local guid = clean(line.guid)
            if type(guid) == "string" and guid ~= "" then
                if byGUID[guid] then return end
                list = {}
                byGUID[guid] = list
            end
        elseif kind == types.QuestObjective and list then
            local obj = expected[#list + 1]
            local have, need = count(line.numFulfilled), count(line.numRequired)
            if cache and #expected == 1 and #list == 0 and not list.finish and obj.kind == "item" and finishLine(line) then
                list.finish = true
            elseif list.finish or not obj or not have or not need or need == 0 or need ~= obj.need then
                list.invalid = true
                list = nil
            else
                list[#list + 1] = {kind = obj.kind, have = have, need = need, done = have >= need}
            end
        end
    end
    -- A compacted list can shift objective 2 into slot 1 even if the quotas
    -- are the same. Require the entire sequence to line up with the local log.
    for guid, rows in pairs(byGUID) do
        if rows.finish and not rows.invalid then
            cache.itemFinishes = cache.itemFinishes or {}
            cache.itemFinishes[id] = cache.itemFinishes[id] or {}
            cache.itemFinishes[id][guid] = true
        end
        if rows.invalid or #rows ~= #expected then byGUID[guid] = nil end
    end
    return byGUID
end

-- Questie's announcement can precede our next log scan. Match the current
-- objective sequence to a single fresh party tooltip, including our own row.
function Adapter:CurrentPartyObjectives(id, index, required)
    local raw = read(C_QuestLog and C_QuestLog.GetQuestObjectives, id)
    if not readable(raw) then return end
    local expected = objectives(raw)
    local obj = expected[index]
    if not obj or obj.need ~= required or obj.have ~= required
        or (obj.kind ~= "item" and obj.kind ~= "monster") then return end
    return partyProgress(id, expected)
end

local function report(raw, localQuest)
    local list, counted = objectives(raw, true), false
    local expected = localQuest and localQuest.objectives
    -- A ready quest may lose all its counters before hand-in. Treat that
    -- like an absent log entry for peer reports, never like a partial list.
    if localQuest and localQuest.ready and expected and not next(expected) then expected = nil end
    if expected and #list ~= #expected then return end
    for i, obj in ipairs(list) do
        if obj.need and obj.have then
            if expected and (expected[i].kind ~= obj.kind or expected[i].need ~= obj.need) then return end
            -- Questie can compact the objective list. Keep the reported NPC
            -- or item ID for comparison with the local database slot.
            if validID(raw[i].id) then obj.sourceID = raw[i].id end
            counted = true
        end
    end
    if counted then return list end
end

-- Questie's tracker can show public objective counts inside a dungeon and
-- before IsUnitOnQuest catches up. Match those counts to the roster directly.
-- Share a single read (including a failed read) per quest for this refresh.
function Adapter:NativeQuests(member, mine, cache, snapshot, turnedIn)
    local guid = clean(member.guid)
    if type(guid) ~= "string" or guid == "" then return end
    cache = cache or {}
    local quests
    for id, quest in pairs(mine) do
        if not (snapshot and snapshot[id] or turnedIn and turnedIn[id]) then
            if cache[id] == nil then
                cache[id] = read(partyProgress, id, quest.objectives, cache) or false
            end
            local list = cache[id] and cache[id][guid]
            if list then
                quests = quests or {}
                quests[id] = {objectives = list, source = "native"}
            end
        end
    end
    return quests
end

-- Direct entries and reported turn-ins always win. Keep derived entries
-- separate so the next refresh cannot treat a prior inference as live data.
function Adapter:Fallback(member, mine, cache, snapshot, turnedIn)
    local comms = ns:Module("QuestieComms")
    local quests = self:NativeQuests(member, mine, cache, snapshot, turnedIn) or {}
    if not snapshot and comms and readable(comms.remoteQuestLogs) then
        for id in pairs(comms.remoteQuestLogs) do
            if validID(id) and not quests[id] then
                local raw = read(comms.GetQuest, comms, id, member.key)
                if not raw and member.qualified and member.qualified ~= member.key and member.qualified ~= member.name then
                    raw = read(comms.GetQuest, comms, id, member.qualified)
                end
                if not raw and not member.ambiguous and member.name ~= member.key then
                    raw = read(comms.GetQuest, comms, id, member.name)
                end
                -- Forever can also cache a regionally unique name with an
                -- empty realm suffix. Keep that spelling out of roster keys.
                if not raw and member.regional and not member.ambiguous and member.name == member.key then
                    raw = read(comms.GetQuest, comms, id, member.name .. "-")
                end
                if readable(raw) then
                    local list = read(report, raw, mine[id])
                    quests[id] = {objectives = list or {}, source = list and "questie" or "membership"}
                end
            end
        end
    end
    if not IsInInstance or read(IsInInstance) == false then
        for id in pairs(mine) do
            if not (quests[id] or snapshot and snapshot[id] or turnedIn and turnedIn[id])
                and read(C_QuestLog and C_QuestLog.IsUnitOnQuest, member.unit, id) == true then
                quests[id] = {objectives = {}, source = "membership"}
            end
        end
    end
    if not next(quests) then return snapshot end
    for id, quest in pairs(snapshot or {}) do quests[id] = quest end
    return quests
end

function Adapter:Roster()
    if IsInRaid() or not IsInGroup() then return {} end
    local n = count(read(GetNumGroupMembers))
    if not n or n < 2 or n > 5 then return {} end
    local members, seen, keys = {}, {}, {}
    local regional = read(RegionalUniqueNamesEnabled) or (Questie and Questie.IsForever) or false
    for i = 1, n do
        local unit = i == 1 and "player" or ("party" .. (i - 1))
        local name = read(GetUnitName, unit, false) or read(UnitName, unit)
        if type(name) ~= "string" or name == "" then return {} end
        local qualified = read(GetUnitName, unit, true)
        if qualified == name .. "-" then qualified = name end
        if type(qualified) ~= "string" or (qualified ~= name and qualified:sub(1, #name + 1) ~= name .. "-") then
            qualified = nil
        end
        local realm
        -- Forever's UnitFullName returns first name and surname. GetUnitName
        -- preserves both, as does the sender on the party addon channel.
        if UnitFullName and not regional then
            local ok, _, r = pcall(UnitFullName, unit)
            if ok then realm = clean(r) end
        end
        if not realm or realm == "" then realm = read(GetNormalizedRealmName) end
        if not regional and (not realm or realm == "") then realm = read(GetRealmName) end
        if not regional and (not realm or realm == "") then return {} end
        local key = realm and realm ~= "" and (name .. "-" .. realm) or name
        if keys[key] then return {} end
        keys[key] = true
        local m = {unit = unit, key = key, name = name, regional = regional, qualified = qualified, guid = read(UnitGUID, unit),
            online = i == 1 or read(UnitIsConnected, unit) == true}
        if seen[name] then m.ambiguous, seen[name].ambiguous = true, true end
        seen[name], members[i] = m, m
    end
    return members
end
