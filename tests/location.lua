-- Synthetic quests use the Forever area / instance IDs from QuestieDB.
local ns = {active = true, settings = {localPartyQuests = true, partySection = true, focus = true}}
for _, file in ipairs({"QuestieAdapter", "Goals", "PartyLocation", "PartyFocus", "UI"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local current, instance, name = 380, nil, nil
local parents = {[380] = 17, [392] = 17, [10010] = 796}
local zones = {[1] = 2437, [2] = 17, [3] = 392, [4] = 718, [5] = 1637,
    [6] = -22, [7] = 17, [8] = 1637, [9] = 10010, [10] = 2437}
local dungeonNames = {["Ragefire Chasm"] = 2437, ["The Barrens"] = 17}
local function objective(area)
    return {spawnList = {{Spawns = {[area] = {{0, 0}}}}}}
end
local data = {
    [6] = {Objectives = {objective(17)}},
    [7] = {Objectives = {objective(2437)}},
    [8] = {Finisher = {NPC = {88}}},
    [10] = {Objectives = {objective(2437)}},
}
local modules = {
    QuestiePlayer = {GetCurrentZoneId = function() return current end},
    ZoneDB = {
        instanceIdToAreaId = {[389] = 2437, [43] = 718},
        GetParentZoneId = function(_, id) return parents[id] end,
        GetAreaIdByName = function(_, title) return dungeonNames[title] end,
    },
    QuestieDB = {
        QueryQuestSingle = function(id, key) if key == "zoneOrSort" then return zones[id] end end,
        GetQuest = function(id) return data[id] end,
        GetNPC = function(_, id) if id == 88 then return {spawns = {[392] = {{1, 1}}}} end end,
    },
}
QuestieLoader = {_modules = modules}
function IsInInstance() return instance ~= nil end
function GetInstanceInfo() return name, "party", 1, "Normal", 5, 0, false, instance end
local mine, peer = {}, {}
for i = 1, 12 do
    local q = {ready = i == 8, objectives = {{kind = "monster", have = 0, need = 5}}}
    if i ~= 10 then mine[i] = q end
    peer[i] = q
end
mine[11].header = "The Barrens"
local members = {
    {key = "me", unit = "player", status = "live", complete = true, quests = mine},
    {key = "friend", name = "Friend", unit = "party1", status = "live", complete = true, quests = peer},
}
local function refresh(expected)
    ns.rows, ns.byID = ns.Goals.Build(members, ns.Adapter, "catchup", ns.pins)
    ns.PartyLocation:Apply(ns.rows)
    assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
    local visible = {}
    for i = 1, 12 do
        local row = assert(ns.byID[i])
        if not row.outOfArea then visible[#visible + 1] = i end
        assert(ns.PartyFocus:ShouldGroup(row) == (not row.outOfArea and row.mine))
    end
    assert(table.concat(visible, ",") == expected, table.concat(visible, ","))
end
-- Ratchet and Crossroads share the Barrens parent. Include local work
-- and a turn-in, ignore unknown locations and distant pins.
ns.pins = {[10] = true, [2] = true}
refresh("2,3,6,7,8,11")
assert(ns:IsPriority(ns.byID[2]) and not ns:IsPriority(ns.byID[10]))
assert(#ns.PartyFocus:TrackerQuests(ns.rows, ns.byID) == 0)
current = 1637
refresh("5,8")
-- The exterior map can still be reported while inside the dungeon.
instance = 389
refresh("1,7,10")
assert(ns.pins[2] and ns.pins[10] and ns:IsPriority(ns.byID[10]))
assert(ns.PartyFocus:TrackerQuests(ns.rows, ns.byID)[1] == ns.byID[10])
instance = 43
refresh("4")
-- In the outdoor approach Forever returns the continent map. Questie
-- can't match the leading "The" against its dungeon category.
do
    local real, sub, minimap, map = "The Wailing Caverns", "Cavern of Mists", "Cavern of Mists", 1414
    local oldMap, oldSecrets = C_Map, issecretvalue
    function GetRealZoneText() return real end
    function GetSubZoneText() return sub end
    function GetMinimapZoneText() return minimap end
    function issecretvalue(v) return v == "restricted" end
    C_Map = {GetBestMapForUnit = function(unit) assert(unit == "player"); return map end,
        GetAreaInfo = function(id) if id == 6511 then return "Entrée des cavernes" end end}
    current, instance = 10073, nil
    refresh("4")
    assert(ns.PartyLocation.zone == 6511 and ns.byID[4].entranceQuest and not ns.byID[4].localQuest)
    local q = mine[4]
    mine[4] = nil
    refresh("4")
    assert(ns.PartyFocus:IsPeerQuest(ns.byID[4]) and not ns.byID[4].localQuest)
    mine[4], peer[4] = q, nil
    ns.settings.nearby, ns.Priority = true, {Candidate = function() return true end}
    data[4] = {Objectives = {{spawnList = {{Spawns = {[17] = {{46.46, 35.47}}, [718] = {{-1, -1}}}}}}}}
    refresh("4")
    local row = ns.byID[4]
    assert(row.entranceQuest and not row.shared and not row.localQuest and #row.sites == 1 and row.sites[1].area == 17)
    peer[4], data[4], ns.settings.nearby, ns.Priority = q, nil, nil, nil
    real, sub, minimap = "The Wailing Caverns", "", ""
    refresh("4")
    real, sub = "restricted", "Cavern of Mists"
    refresh("4")
    sub, minimap = "restricted", "Entrée des cavernes"
    refresh("4")
    minimap, map = "restricted", 11
    refresh("4")
    map = 1414
    refresh("") -- a continent, an unrelated cave or restricted text is insufficient
    current, real, map, sub = 17, "The Barrens", 1413, "Lushwater Oasis"
    refresh("2,3,6,7,8,11")
    sub = "Wailing Caverns"
    refresh("2,3,4,6,7,8,11")
    assert(not ns.byID[4].localQuest)
    instance = 43
    refresh("4")
    assert(ns.byID[4].localQuest and not ns.byID[4].entranceQuest)
    C_Map, issecretvalue, GetRealZoneText, GetSubZoneText, GetMinimapZoneText = oldMap, oldSecrets, nil, nil, nil
end
-- Scarlet Monastery's four wings share an exterior in Tirisfal. The
-- approach is useful for grouping even with no work left outdoors.
do
    local previousMap, previousSecrets = C_Map, issecretvalue
    local db = modules.ZoneDB
    local sub, minimap, real, map, pos = "", "", "Tirisfal Glades", 1420
    function GetRealZoneText() return real end
    function GetSubZoneText() return sub end
    function GetMinimapZoneText() return minimap end
    function issecretvalue(v) return v == "restricted" end
    C_Map = {
        GetBestMapForUnit = function(unit) assert(unit == "player") return map end,
        GetPlayerMapPosition = function(id, unit) assert(id == 1420 and unit == "player") return pos end,
        GetAreaInfo = function(id) if id == 5511 then return "Entrée du monastère" end end,
    }
    function db:GetLocalizedDungeonName(id) if id == 796 then return "Monastère écarlate" end end
    db.instanceIdToAreaId[189] = 796
    parents[10008], parents[10009], parents[459] = 796, 796, 85
    local own, other = {}, {}
    local group = {
        {key = "me", unit = "player", status = "live", complete = true, quests = own},
        {key = "friend", name = "Friend", unit = "party1", status = "live", complete = true, quests = other},
    }
    local ids = {1048, 1049, 1051, 1113}
    for _, id in ipairs(ids) do
        local ready = id == 1049 or id == 1113
        local q = {header = "Scarlet Monastery", ready = ready, objectives = {
            {kind = "item", have = ready and 1 or 0, need = 1}}}
        zones[id] = 796
        if id ~= 1049 then own[id] = q end
        if id ~= 1051 then other[id] = q end
    end
    data[1048] = {Objectives = {objective(10009)}}
    data[1051] = {Objectives = {objective(36)}}
    data[1113] = {Objectives = {objective(85)}}
    ns.settings.nearby, ns.Priority = true, {Candidate = function() return true end}
    local function check(expected)
        local rows, index = ns.Goals.Build(group, ns.Adapter, "shared")
        ns.PartyLocation:Apply(rows)
        assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
        for _, id in ipairs(ids) do
            local row = index[id]
            local visible = row.mine and ns.PartyFocus:ShouldGroup(row) or ns.PartyFocus:IsPeerQuest(row)
            assert(visible == (expected ~= "hidden"), "Unexpected Scarlet Monastery visibility for " .. id)
            assert(row.localQuest == (expected == "inside"))
            assert((row.entranceQuest == true) == (expected == "approach"))
            if not instance then assert(#row.sites == 0, "Entrance became a distance target") end
        end
    end
    instance, current = nil, 85
    pos = {x = .8492, y = .3090}
    check("approach")
    pos = {GetXY = function() return .826, .338 end}
    check("approach")
    current, sub, pos = 459, "Scarlet Watch Post", {x = .8214, y = .3922}
    check("hidden")
    pos, sub, current = {x = "restricted", y = .31}, "restricted", 85
    check("hidden")
    pos, sub = nil, "Scarlet Monastery"
    check("approach")
    sub, current, real, map = "Entrée du monastère", 10074, "Eastern Kingdoms", 1415
    check("approach")
    sub, minimap = "", "Monastère écarlate"
    check("approach")
    minimap, real = "", "Scarlet Monastery Entrance"
    check("approach")
    real = "Eastern Kingdoms"
    check("hidden")
    map, current = 19, nil
    check("approach")
    map, current = 1420, 5511
    check("approach")
    current = 796
    check("approach")
    current, sub = 130, "Scarlet Monastery"
    check("hidden")
    current, zones[1048], zones[1049], zones[1051] = 85, 10009, 10008, 10010
    check("approach")
    instance = 189
    check("inside")
    -- A real exterior objective still counts as local before its final credit.
    instance, own[1113].ready, own[1113].objectives[1].have = nil, false, 0
    local rows, index = ns.Goals.Build(group, ns.Adapter)
    ns.PartyLocation:Apply(rows)
    assert(index[1113].localQuest and index[1113].sites[1].area == 85)
    for _, id in ipairs(ids) do zones[id], data[id] = nil, nil end
    ns.settings.nearby, ns.Priority, db.GetLocalizedDungeonName = nil, nil, nil
    C_Map, issecretvalue, GetRealZoneText, GetSubZoneText, GetMinimapZoneText = previousMap, previousSecrets, nil, nil, nil
end
instance, name = 999, "Ragefire Chasm"
refresh("1,7,10")
mine[7].objectives[1].done = true
refresh("1,10")
-- A party member can still need a local event after our own credit.
peer[7] = {objectives = {{kind = "monster", have = 1, need = 5}}}
data[7] = {ObjectiveData = {{Type = "event", Coordinates = {[2437] = {{1, 1}}}}}}
refresh("1,7,10")
peer[7].objectives[1].done = true
refresh("1,10")
instance, name, current = nil, nil, 796
refresh("9")

-- A quest filed in Orgrimmar can require an item from a Barrens subzone.
-- The player finished it already, so Questie only has an empty live row.
local barrens, plus = "2,3,6,7,8,11", "2,3,6,7,8,11,12"
local item = {Id = 123, Sources = {{Type = "monster", Id = 88}}}
current, zones[12] = 380, 1637
mine[12] = {ready = true, objectives = {{kind = "item", have = 1, need = 1, done = true}}}
peer[12] = {objectives = {{kind = "item", have = 0, need = 1}}}
modules.QuestieDB.GetItem = function(_, id) if id == item.Id then return item end end
data[12] = {Objectives = {{Index = 1, Completed = true, spawnList = {}}},
    ObjectiveData = {{Type = "item", Id = item.Id}}}
refresh(plus)
peer[12].objectives[1].done = true
refresh(barrens)
peer[12].objectives[1].done = false
data[12].Objectives[1].spawnList = objective(2437).spawnList
refresh(barrens) -- explicit Questie corrections win over generic item drops
data[12].Objectives = {}
mine[12] = nil
refresh(plus) -- a party-only quest has no live objective at all
item.Hidden = true
refresh(barrens)
item.Hidden = false
modules.QuestieCorrections = {questNPCBlacklist = {[88] = true}}
refresh(barrens)
modules.QuestieCorrections = nil
item.Sources[2] = {Type = "monster", Id = 88, Vendor = true}
refresh(barrens) -- the same NPC also appears as a vendor
item.Sources[3] = {Type = "object", Id = 88}
modules.QuestieDB.QueryObjectSingle = function(id, field)
    if id == 88 and field == "spawns" then return {[2437] = {{1, 1}}} end
end
refresh(barrens)
instance = 389
refresh("1,10,12") -- the object belongs in the dungeon, despite the matching NPC ID
instance = nil

-- The first display row can correspond to a later native objective.
-- Keep its spawn correction separate from a missing native row.
peer[12] = {objectives = {{kind = "monster", have = 0, need = 1}, {kind = "monster", have = 0, need = 1}}}
data[12].ObjectiveData = {{Type = "monster", Id = 88}, {Type = "monster", Id = 88}}
modules.TrackerData = {GetQuest = function(id)
    if id == 12 then return {Objectives = {{NativeIndex = 2, enrichment = objective(2437)}}} end
end}
refresh(plus)
peer[12].objectives[1].done = true
refresh(barrens)
data[12].Objectives[1] = {Index = 2, spawnList = {}}
refresh(plus)

-- Silverpine deliveries are filed under their origin in Forever's DB.
-- A destination alone must not admit unfinished hunts or dungeon quests.
do
    current, parents[228], dungeonNames["Silverpine Forest"] = 228, 130, 130
    dungeonNames["Tirisfal Glades"] = 85
    modules.ZoneDB.IsDungeonZone = function(id) return id == 209 end
    modules.ZoneDB.instanceIdToAreaId[33] = 209
    local headings = {}
    modules.TrackerData.GetQuest = function(id) return headings[id] end
    modules.QuestieDB.GetNPC = function(_, id)
        if id == 1937 or id == 8385 then return {spawns = {[130] = {{44, 40}}}} end
    end
    modules.QuestieDB.GetObject = function(_, id)
        if id == 24776 then return {spawns = {[130] = {{54, 77}}}} end
    end
    local function shared(id, zone, itemID, finish)
        zones[id] = zone
        data[id] = {sourceItemId = itemID, ObjectiveData = {}, Finisher = finish}
        mine[id], peer[id] = {objectives = {}}, {objectives = {}}
    end
    shared(445, 85, 3238, {NPC = {1937}})    -- Delivery to Silverpine Forest
    shared(3301, 17, 10414, {NPC = {8385}}) -- Mura Runetotem
    shared(264, 1638, 6145, {GameObject = {24776}}) -- Until Death Do Us Part
    shared(1098, 209)
    shared(13, 85)
    mine[1098].header = "Silverpine Forest"
    local function eligible(id, expected)
        local rows, index = ns.Goals.Build(members, ns.Adapter, "shared")
        ns.PartyLocation:Apply(rows)
        assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
        local row = assert(index[id])
        assert(row.shared and row.finished == 0 and not row.ready)
        assert(ns.PartyFocus:ShouldGroup(row) == expected, "Unexpected local status for " .. id)
    end
    eligible(445, true)
    eligible(3301, true)
    eligible(264, true)
    eligible(1098, false)
    eligible(13, false)
    headings[13] = {zoneName = "Tirisfal Glades"}
    mine[13].header = "Silverpine Forest"
    eligible(13, true)
    headings[13].zoneName, mine[13].header = "Silverpine Forest", "Tirisfal Glades"
    eligible(13, false)
    mine[13].header = nil
    eligible(13, true)
    data[445].ObjectiveData = nil
    eligible(445, false) -- absent definitions cannot confirm a delivery
    data[445].ObjectiveData = {{Type = "monster", Id = 1}}
    eligible(445, false)
    data[445].ObjectiveData, data[445].SpecialObjectives = {}, {objective(85)}
    eligible(445, false)
    data[445].SpecialObjectives = nil
    peer[445].objectives = {{kind = "item", have = 0, need = 1}}
    eligible(445, false)
    instance = 33
    eligible(3301, false)
    eligible(1098, true)
    instance = nil
end

-- Torek's Assault is local to Ashenvale even if only the viewer accepted
-- it. Membership is independent of grouping, sharing and nearby sorting.
do
    local id = 6544
    current, zones[id] = 331, 331
    mine[id] = {title = "Torek's Assault", header = "Ashenvale",
        objectives = {{kind = "other", label = "Take Silverwing Outpost."}}}
    local function torek()
        ns.rows, ns.byID = ns.Goals.Build(members, ns.Adapter, "catchup")
        ns.PartyLocation:Apply(ns.rows)
        assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
        return ns.byID[id]
    end
    local row = torek()
    assert(row.localQuest and row.mine and not row.shared and row.holders == 1)
    assert(ns.PartyFocus:ShouldGroup(row), "Torek's Assault missing from the holder's party section")
    assert(row.players[2].state == "Not in log" and not ns:PartyText(row))
    assert(#ns.PartyFocus:TrackerQuests({row}, ns.byID) == 0)
    peer[id] = mine[id]
    row = torek()
    assert(row.shared and ns.PartyFocus:ShouldGroup(row) and row.holders == 2)
    mine[id] = nil
    row = torek()
    assert(ns.PartyFocus:IsPeerQuest(row) and not ns.PartyFocus:ShouldGroup(row))
    assert(ns.PartyFocus:TrackerQuests({row}, ns.byID)[1] == row)
    mine[id], peer[id] = peer[id], nil
    current = 17
    assert(not ns.PartyFocus:ShouldGroup(torek()))
    ns.settings.localPartyQuests = false
    assert(not ns.PartyFocus:ShouldGroup(torek()))
    current = 331
    row = torek()
    assert(ns.PartyFocus:ShouldGroup(row))
    ns.settings.partySection = false
    assert(not ns.PartyFocus:ShouldGroup(row) and not ns.PartyFocus:ShouldGroup(torek()))
    ns.settings.partySection, ns.settings.localPartyQuests = true, true
    mine[id], zones[id] = nil, nil
end

-- When the player's zone is unavailable the filter steps aside.
local all = "1,2,3,4,5,6,7,8,9,10,11,12"
current = nil
refresh(all)
current, ns.settings.localPartyQuests = 17, false
refresh(all)
ns.settings.autoShare = true
refresh(all)
assert(ns.byID[2].localQuest and ns.byID[6].localQuest and ns.byID[1].localQuest == false)
current = nil
refresh(all)
assert(ns.byID[2].localQuest == nil)
ns.settings.localPartyQuests, ns.preview = true, true
ns.PartyLocation:Apply(ns.rows)
assert(not ns.byID[1].outOfArea)

-- Brutal Armor has one Hillsbrad objective. The final Powdered Azurite
-- removes the teammate's quest from the local list before alerts run.
do
    assert(loadfile("Alerts.lua"))("QuestieTogether", ns)
    local id, now, cards = 1838, 0, {}
    current, zones[id], ns.settings.toasts, ns.preview = 267, -81, true, false
    function GetTime() return now end
    function ns:Toast(card) cards[#cards + 1] = card end
    local group = {
        {key = "me", unit = "player", status = "live", complete = true, quests = {}},
        {key = "friend", name = "Friend", unit = "party1", status = "live", complete = true, quests = {}},
    }
    data[id] = {Id = id, ObjectiveData = {
        {Type = "item", Id = 7126}, {Type = "item", Id = 7127},
        {Type = "item", Id = 3575}, {Type = "item", Id = 6841},
    }, Finisher = {NPC = {5878}}}
    modules.QuestieDB.GetItem = function(_, key)
        if key == 7127 then return {Id = key, Sources = {{Type = "monster", Id = 2269}}} end
    end
    modules.QuestieDB.GetNPC = function(_, npc)
        if npc == 2269 then return {spawns = {[267] = {{29, 57}}}} end
        if npc == 5878 then return {spawns = {[17] = {{57, 30}}}} end
    end
    modules.QuestieDB.QueryItemSingle = function(key, field)
        if key == 7127 and field == "name" then return "Powdered Azurite" end
    end
    local function report(powder, bars)
        -- QT sends counters without localized names.
        group[2].quests[id] = {title = "Brutal Armor", objectives = {
            {kind = "item", have = 15, need = 15},
            {kind = "item", have = powder, need = 10},
            {kind = "item", have = bars or 0, need = 10},
            {kind = "item", have = 0, need = 1},
        }}
        local rows, index = ns.Goals.Build(group, ns.Adapter, "shared")
        ns.PartyLocation:Apply(rows)
        local row = index[id]
        assert(not row.mine and not row.shared and not row.ready and row.localQuest == (powder < 10))
        assert(row.outOfArea == (powder == 10))
        ns.Alerts:Compare(ns.byID, index)
        ns.byID = index
    end
    local function tick(seconds)
        now = now + seconds
        ns.Alerts:Tick()
    end
    report(8)
    report(9)
    tick(1)
    assert(#cards == 1 and cards[1].count == "9/10")
    report(10)
    tick(.2)
    report(10) -- a refresh while the toast is waiting must keep it alive
    tick(3)
    assert(#cards == 2, "Lost the last local objective when the quest left the zone list")
    local card = cards[2]
    assert(card.id == id and card.index == 2 and card.complete and card.count == "10/10")
    assert(card.previous == 9 and card.gain == 1 and not card.personal and card.objective == "Powdered Azurite")
    report(10, 1)
    report(10, 10)
    tick(3)
    assert(#cards == 2, "An already distant objective produced a notification")
    report(9)
    report(10)
    report(9)
    tick(3)
    assert(#cards == 2, "A corrected completion produced a notification")
    report(8)
    report(9)
    report(10)
    tick(3)
    assert(#cards == 3 and cards[3].gain == 2 and cards[3].previous == 8 and cards[3].count == "10/10")
end

print("Zone and dungeon filtering, locations, priorities, pins, final objective notifications and opt-out passed")
