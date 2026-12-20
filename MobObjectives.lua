local _, ns = ...
local MobObjectives = {}
ns.MobObjectives = MobObjectives

-- Questie registers unit tooltips for the player's own unfinished objectives.
-- Party-only map pins deliberately skip registration, so build the reverse
-- lookup from the same QuestieDB rows as those pins, even after local turn-in.
local byNPC, drops, empty = {}, {}, {}
local kinds = {monster = "monster", killcredit = "monster", item = "item"}

local function positive(n)
    return not (issecretvalue and issecretvalue(n)) and type(n) == "number" and n > 0 and n % 1 == 0
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function sources(db, itemID)
    local item = read(db.GetItem, db, itemID)
    if type(item) ~= "table" or item.Id ~= itemID or type(item.Sources) ~= "table" then return end
    local ids = {}
    if not item.Hidden then
        for _, source in pairs(item.Sources) do
            -- A vendor may also be listed as dropping the item. Questie
            -- deliberately treats both entries as non-hostile in this case.
            if source.Type == "monster" and positive(source.Id) and ids[source.Id] ~= false then
                ids[source.Id] = not source.Vendor
            end
        end
    end
    return ids
end

-- Some "monster" objectives are conversations or interactions. Leave those
-- to Questie, even when the client reports an ordinary kill counter.
local function supported(icon, kind)
    if not icon then return true end
    if not Questie then return false end
    if kind == "monster" then return icon == Questie.ICON_TYPE_SLAY end
    return icon == Questie.ICON_TYPE_LOOT or icon == Questie.ICON_TYPE_OBJECT
end

-- A Questie-only teammate can be the sole holder after a turn-in. Use
-- their unfinished counter to keep the icon, leaving their mark unknown.
-- Without a source ID (e.g. kill credit), reject shortened reports.
local function reportedNeed(row, index, data, slots, need)
    local reported
    for _, player in ipairs(row.players) do
        local quest = player.source == "questie" and player.quest
        local obj = quest and quest.objectives[index]
        if obj and not quest.ready and not obj.done and obj.kind == kinds[data.Type]
            and positive(obj.need) and obj.have and obj.have < obj.need
            and (not obj.sourceID or obj.sourceID == data.Id)
            and (obj.sourceID or #quest.objectives == slots) then
            if (need and need ~= obj.need) or (reported and reported ~= obj.need) then return end
            reported = obj.need
        end
    end
    return reported
end

local function target(row, index, data, slots)
    local kind = kinds[data.Type]
    if not kind or data.IsSourceItem or data.IsRequiredSourceItem or not supported(data.Icon, kind) then return end
    local need, pending
    for _, player in ipairs(row.players) do
        -- Direct reports and matching in-game counters take precedence.
        local quest = player.verified and player.quest
        local obj = quest and quest.objectives[index]
        -- Some ready quests lose their objective counters.
        if quest and not (quest.ready and not obj) then
            if not obj or obj.kind ~= kind or not positive(obj.need) or (need and obj.need ~= need) then return end
            need = obj.need
            if not quest.ready and not obj.done then
                if not obj.have then return end
                if obj.have < need then pending = true end
            end
        end
    end
    if pending then return need end
    return reportedNeed(row, index, data, slots, need)
end

local function matches(entry, obj)
    if not obj then return true end
    if issecretvalue and (issecretvalue(obj.Type) or issecretvalue(obj.Needed)) then return false end
    return not obj.IsSourceItem and not obj.IsRequiredSourceItem and supported(obj.Icon, entry.kind)
        and (not obj.questId or obj.questId == entry.id) and (not obj.Index or obj.Index == entry.index)
        and (not obj.Type or kinds[obj.Type] == entry.kind) and obj.Id == entry.source
        and (not obj.Needed or obj.Needed == entry.need)
end

local function add(npc, entry)
    if not positive(npc) then return end
    local list = byNPC[npc] or {}
    if list[#list] ~= entry then list[#list + 1] = entry end
    byNPC[npc] = list
end

local function collect(db, items, data, entry)
    if data.spawnList then
        -- Explicit corrections can reference several spawns. Object and
        -- creature IDs overlap, so the numeric table key alone is ambiguous.
        for _, spawn in pairs(data.spawnList) do
            if spawn.Hostile and positive(spawn.Id) and spawn.TooltipKey == "m_" .. spawn.Id then
                add(spawn.Id, entry)
            end
        end
    elseif data.Type == "killcredit" then
        for _, npc in ipairs(data.IdList or empty) do add(npc, entry) end
    elseif data.Type == "monster" then
        add(data.Id, entry)
    elseif positive(data.Id) then
        local ids = items[data.Id] or drops[data.Id] or sources(db, data.Id)
        items[data.Id] = ids
        for npc, drop in pairs(ids or empty) do
            if drop then add(npc, entry) end
        end
    end
end

local function indexQuest(db, items, row)
    local quest = read(db.GetQuest, row.id)
    if not quest or quest.Id ~= row.id or not quest.ObjectiveData then return end
    for index, goal in ipairs(row.objectives) do
        local data = quest.ObjectiveData[index]
        local need = data and not goal.complete and target(row, index, data, #quest.ObjectiveData)
        if need then
            local entry = {id = row.id, index = index, kind = kinds[data.Type], source = data.Id, need = need}
            local live = row.mine and quest.Objectives and quest.Objectives[index]
            if matches(entry, live) then collect(db, items, data, entry) end
        end
    end
end

function MobObjectives:Clear()
    byNPC, drops = {}, {}
end

function MobObjectives:Refresh()
    if not ns.active or ns.preview or not next(ns.byID) then self:Clear() return end
    local db, compat = ns:Module("QuestieDB"), ns:Module("QuestieCompat")
    if not db then self:Clear() return end
    byNPC = {}
    local items = {}
    local sequenced = compat and compat.IsQuestSequenced
    for id, row in pairs(ns.byID) do
        if positive(id) and row.id == id and not row.ready and row.objectives[1]
            and (not sequenced or read(sequenced, id) == false) then
            indexQuest(db, items, row)
        end
    end
    drops = items -- Keep only item sources still needed by this party.
end

function MobObjectives:Get(npc)
    if not ns.active or ns.preview or (issecretvalue and issecretvalue(npc)) then return empty end
    if type(npc) == "string" then npc = tonumber(npc:match("^%d+$") or "") end
    local entries = positive(npc) and byNPC[npc]
    if not entries then return empty end
    -- Questie can populate unit tooltips after the party update. Recheck
    -- these exact slots without invoking the mutating objective:Update().
    local tips = ns:Module("QuestieTooltips")
    local lookup = tips and tips.lookupByKey and tips.lookupByKey["m_" .. npc]
    if not lookup then return entries end
    local result = {}
    for _, entry in ipairs(entries) do
        local tip = lookup[entry.id .. " " .. entry.index]
        if not tip or (tip.questId == entry.id and matches(entry, tip.objective)) then
            result[#result + 1] = entry
        end
    end
    return result
end
