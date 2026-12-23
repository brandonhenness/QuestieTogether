local _, ns = ...
local ObjectObjectives = {}
ns.ObjectObjectives = ObjectObjectives

-- Only the GameObject entry from a GUID can query this index. Item IDs,
-- creature IDs, localized names and map coordinates are separate identities.
local byObject = {}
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

local function add(object, id)
    if not positive(object) then return end
    local old = byObject[object]
    if not old or id < old then byObject[object] = id end
end

local function collect(db, data, id)
    if data.spawnList then
        -- Questie corrections replace the usual sources. Both creatures
        -- and objects can appear here, even under the same numeric ID.
        if type(data.spawnList) ~= "table" then return end
        for _, spawn in pairs(data.spawnList) do
            if type(spawn) == "table" and positive(spawn.Id) and spawn.TooltipKey == "o_" .. spawn.Id then
                add(spawn.Id, id)
            end
        end
    elseif data.Type == "object" then
        add(data.Id, id)
    else
        local item = read(db.GetItem, db, data.Id)
        if type(item) ~= "table" or item.Id ~= data.Id or item.Hidden or type(item.Sources) ~= "table" then return end
        for _, source in pairs(item.Sources) do
            if type(source) == "table" and source.Type == "object" and not source.Vendor then
                add(source.Id, id)
            end
        end
    end
end

local function needed(quest, index, data, slots)
    local obj = quest.objectives[index]
    if not obj or obj.retained or obj.done or obj.kind ~= kinds[data.Type] or not positive(obj.need)
        or (obj.have ~= 0 and not positive(obj.have)) then return end
    -- Objects and events share the "other" counter. Require an explicit
    -- object type and a matching objective sequence before targeting.
    if data.Type == "object" and not obj.isObject then return end
    if obj.sourceID and obj.sourceID ~= data.Id then return end
    if not obj.sourceID and #quest.objectives ~= slots then return end
    if obj.have < obj.need then return obj.need end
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
    for index, data in ipairs(quest.ObjectiveData) do
        if type(data) == "table" and kinds[data.Type] and positive(data.Id) and supported(data) then
            local need = needed(mine, index, data, #quest.ObjectiveData)
            local live = quest.Objectives and quest.Objectives[index]
            if need and matches(live, id, index, data, need) then collect(db, data, id) end
        end
    end
end

function ObjectObjectives:Clear()
    byObject = {}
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
    if not ns.preview and positive(object) then return byObject[object] end
end
