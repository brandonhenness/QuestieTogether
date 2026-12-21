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

local function add(object, owner, id)
    if not positive(object) then return end
    local old = byObject[object]
    if not old or (owner == "mine" and old.owner == "party") or (owner == old.owner and id < old.id) then
        byObject[object] = {owner = owner, id = id}
    end
end

local function collect(db, data, owner, id)
    if data.spawnList then
        -- Questie corrections replace the usual sources. Both creatures
        -- and objects can appear here, even under the same numeric ID.
        if type(data.spawnList) ~= "table" then return end
        for _, spawn in pairs(data.spawnList) do
            if type(spawn) == "table" and positive(spawn.Id) and spawn.TooltipKey == "o_" .. spawn.Id then
                add(spawn.Id, owner, id)
            end
        end
    elseif data.Type == "object" then
        add(data.Id, owner, id)
    else
        local item = read(db.GetItem, db, data.Id)
        if type(item) ~= "table" or item.Id ~= data.Id or item.Hidden or type(item.Sources) ~= "table" then return end
        for _, source in pairs(item.Sources) do
            if type(source) == "table" and source.Type == "object" and not source.Vendor then
                add(source.Id, owner, id)
            end
        end
    end
end

local function counter(quest, index, data, slots, source)
    local obj = quest.objectives[index]
    if not obj or obj.retained or obj.kind ~= kinds[data.Type] or not positive(obj.need)
        or (obj.have ~= 0 and not positive(obj.have)) then return end
    -- Questie can compact its report. Without an exact ID the whole
    -- sequence must line up. QT's wire format groups objects with events.
    if obj.sourceID and obj.sourceID ~= data.Id then return end
    if not obj.sourceID and #quest.objectives ~= slots then return end
    if data.Type == "object" then
        if obj.isObject == false then return end
        if not obj.isObject and source ~= "live" and source ~= "native" then return end
    end
    return obj
end

local function ownerOf(mine, players, index, data, slots)
    local need
    if mine and not mine.ready then
        local obj = counter(mine, index, data, slots)
        if not obj then return end -- An unreadable personal counter isn't finished.
        if not obj.done and obj.have < obj.need then return "mine", obj.need end
        need = obj.need
    end
    -- A nonempty index also enables WoW's temporary interaction settings.
    if not players or (ns.settings and ns.settings.partyObjects == false) then return end
    local pending
    for i = 2, #players do
        local player, member = players[i], ns.members[i]
        local quest = player.quest
        if member and member.online ~= false and member.key == player.key and member.status == player.status
            and (player.verified or player.source == "questie") and quest and not quest.ready then
            local obj = counter(quest, index, data, slots, player.source)
            if obj then
                if need and need ~= obj.need then return end
                need = obj.need
                if not obj.done and obj.have < need then pending = true end
            end
        end
    end
    if pending then return "party", need end
end

local function matches(live, id, index, data, need)
    if not live then return true end
    if issecretvalue and (issecretvalue(live.Type) or issecretvalue(live.Needed)) then return false end
    return supported(live) and live.Id == data.Id and (not live.Type or live.Type == data.Type)
        and (not live.questId or live.questId == id) and (not live.Index or live.Index == index)
        and (not live.Needed or live.Needed == need)
end

local function indexQuest(db, sequenced, id, mine, players)
    if not positive(id) or (sequenced and read(sequenced, id) ~= false) then return end
    local quest = read(db.GetQuest, id)
    if type(quest) ~= "table" or quest.Id ~= id or type(quest.ObjectiveData) ~= "table" then return end
    for index, data in ipairs(quest.ObjectiveData) do
        if type(data) == "table" and kinds[data.Type] and positive(data.Id) and supported(data) then
            local owner, need = ownerOf(mine, players, index, data, #quest.ObjectiveData)
            local live = mine and not mine.ready and quest.Objectives and quest.Objectives[index]
            if owner and matches(live, id, index, data, need) then collect(db, data, owner, id) end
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
    local sequenced = compat and compat.IsQuestSequenced
    if ns.active then
        for id, row in pairs(ns.byID) do
            local me = row.players[1]
            if row.id == id and not row.ready and row.objectives[1] and me and me.status == "live"
                and (me.quest or me.turnedIn or me.pastStep or me.state == "Not in log") then
                indexQuest(db, sequenced, id, me.quest, row.players)
            end
        end
    elseif not IsInGroup or read(IsInGroup) == false then
        local mine = read(ns.Adapter.LocalLog, ns.Adapter)
        for id, quest in pairs(mine or {}) do
            if not quest.ready then indexQuest(db, sequenced, id, quest) end
        end
    end
    return next(byObject) ~= nil
end

function ObjectObjectives:Get(object)
    local entry = not ns.preview and positive(object) and byObject[object]
    if entry then return entry.owner, entry.id end
end
