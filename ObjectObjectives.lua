local _, ns = ...
local ObjectObjectives = {}
ns.ObjectObjectives = ObjectObjectives

-- Only the GameObject entry from a GUID can query this index. Item IDs,
-- creature IDs, localized names and map coordinates are separate identities.
local byObject, shared = {}, {}
local kinds = {item = "item", object = "other"}

local function positive(n)
    return not (issecretvalue and issecretvalue(n)) and type(n) == "number" and n > 0 and n % 1 == 0
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function supported(data)
    if data.IsSourceItem or data.IsRequiredSourceItem then return false end
    local icon = data.Icon
    return not icon or (Questie and (icon == Questie.ICON_TYPE_LOOT or icon == Questie.ICON_TYPE_OBJECT))
end

local function add(object, id, together)
    if not positive(object) then return end
    local old = byObject[object]
    if not old or id < old then byObject[object] = id end
    -- Several objectives can use the same object. Keep the stable quest ID
    -- for diagnostics and the union of independently matched shared needs.
    if together then shared[object] = true end
end

local function collect(db, data, id, together)
    if data.spawnList then
        -- Questie corrections replace the usual sources. Both creatures
        -- and objects can appear here, even under the same numeric ID.
        if type(data.spawnList) ~= "table" then return end
        for _, spawn in pairs(data.spawnList) do
            if type(spawn) == "table" and positive(spawn.Id) and spawn.TooltipKey == "o_" .. spawn.Id then
                add(spawn.Id, id, together)
            end
        end
    elseif data.Type == "object" then
        add(data.Id, id, together)
    else
        local item = read(db.GetItem, db, data.Id)
        if type(item) ~= "table" or item.Id ~= data.Id or item.Hidden or type(item.Sources) ~= "table" then return end
        for _, source in pairs(item.Sources) do
            if type(source) == "table" and source.Type == "object" and not source.Vendor then
                add(source.Id, id, together)
            end
        end
    end
end

local function needed(quest, index, data, slots, peer)
    local obj = quest.objectives and quest.objectives[index]
    if obj and issecretvalue and (issecretvalue(obj.have) or issecretvalue(obj.sourceID)) then return end
    if not obj or obj.retained or obj.done or obj.kind ~= kinds[data.Type] or not positive(obj.need)
        or (obj.have ~= 0 and not positive(obj.have)) then return end
    -- Only our log distinguishes objects from events. QT snapshots and
    -- native party counts omit that flag, but preserve the objective slot.
    if data.Type == "object" and not obj.isObject and not (peer and obj.isObject == nil) then return end
    if obj.sourceID and obj.sourceID ~= data.Id then return end
    if not obj.sourceID and #quest.objectives ~= slots then return end
    if obj.have < obj.need then return obj.need end
end

-- As in Goals, a native fallback can be verified even when other quests
-- from the same member are limited Questie reports.
local function verified(member, quest)
    if not quest or member.online == false or (member.status ~= "live" and member.status ~= "questie") then return false end
    local source = quest.source or member.status
    return source == "live" or source == "native"
end

local function teammateNeeds(id, index, data, slots, need)
    for i = 2, #ns.members do
        local member = ns.members[i]
        local quest = member.quests and member.quests[id]
        if verified(member, quest) and not quest.ready
            and needed(quest, index, data, slots, true) == need then return true end
    end
    return false
end

local function matches(live, id, index, data, need)
    if not live then return true end
    if issecretvalue and (issecretvalue(live.Type) or issecretvalue(live.Needed)) then return false end
    return supported(live) and live.Id == data.Id and (not live.Type or live.Type == data.Type)
        and (not live.questId or live.questId == id) and (not live.Index or live.Index == index)
        and (not live.Needed or live.Needed == need)
end

local function indexQuest(db, sequenced, id, mine)
    if not positive(id) or (sequenced and read(sequenced, id) ~= false) then return end
    local quest = read(db.GetQuest, id)
    if type(quest) ~= "table" or quest.Id ~= id or type(quest.ObjectiveData) ~= "table" then return end
    local compare = ns.active and verified(ns.members[1], mine)
    local slots = #quest.ObjectiveData
    for index, data in ipairs(quest.ObjectiveData) do
        if type(data) == "table" and kinds[data.Type] and positive(data.Id) and supported(data) then
            local need = needed(mine, index, data, slots)
            local live = quest.Objectives and quest.Objectives[index]
            if need and matches(live, id, index, data, need) then
                collect(db, data, id, compare and teammateNeeds(id, index, data, slots, need))
            end
        end
    end
end

function ObjectObjectives:Clear()
    byObject, shared = {}, {}
end

function ObjectObjectives:Refresh()
    self:Clear()
    if ns.preview then return false end
    local db, compat = ns:Module("QuestieDB"), ns:Module("QuestieCompat")
    if not db then return false end
    -- WoW may remove the interaction target once we finish our objective.
    -- Only our own log can justify temporary interaction settings.
    local mine
    if ns.active then
        local me = ns.members[1]
        if me and me.unit == "player" and me.status == "live" then mine = me.quests end
    elseif not IsInGroup or read(IsInGroup) == false then
        mine = read(ns.Adapter.LocalLog, ns.Adapter)
    end
    local sequenced = compat and compat.IsQuestSequenced
    for id, quest in pairs(mine or {}) do
        if not quest.ready and quest.objectives[1] then indexQuest(db, sequenced, id, quest) end
    end
    return next(byObject) ~= nil
end

function ObjectObjectives:Get(object)
    if not ns.preview and positive(object) then
        return byObject[object], ns.active and shared[object] == true or false
    end
end
