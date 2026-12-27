-- Simulate map rebuilds and out-of-order reports. The separate Questie
-- fixture loads the installed spawn builders, map and frame pool.
local ns = {active = true, preview = false, settings = {enabled = true, partyPins = true}}
local now, timers, draws, frames, slots = 0, {}, 0, {}, {}
local profile = {enabled = true, iconTheme = "questie", showPartyQuestObjectives = true, partyIconLimit = 500,
    enableMapIcons = true, enableMiniMapIcons = true, enableObjectives = true}
Questie = {db = {profile = profile, char = {hidden = {}}}, usedIcons = {"sword"}}
function Questie.SetIcons() end
function GetTime() return now end
function InCombatLockdown() return false end
C_Timer = {After = function(t, fn) timers[#timers + 1] = {time = now + t, fn = fn} end}
local function step()
    if #timers == 0 then return end
    table.sort(timers, function(a, b) return a.time < b.time end)
    local t = table.remove(timers, 1)
    now = math.max(now, t.time)
    t.fn()
    return true
end
local function drain()
    for _ = 1, 200 do
        if not step() then assert(not ns.PartyPins.lastError, ns.PartyPins.lastError) return end
    end
    error("Map updates did not settle")
end
local function audit()
    now = now + 6
    ns.PartyPins:Tick(now)
    drain()
end
local function tick()
    now = now + .25
    ns.PartyPins:Tick(now)
    drain()
end
local registered, watched = {}, {}
local function ordered(id, nativeOnly)
    local result = {}
    for _, f in ipairs(frames) do
        if f.data and f.data.Id == id and (f.native or not nativeOnly and registered[f]) then
            result[#result + 1] = f
        end
    end
    return result
end
local function count(id, index)
    local n = 0
    for _, f in ipairs(ordered(id)) do
        if not index or f.data.ObjectiveIndex == index then n = n + 1 end
    end
    return n
end
local map, pool = {GetFramesForQuest = function(_, id) return ordered(id, true) end}, {}
local explored = false
map.utils = {IsExplored = function(_, x) return explored or x > 20 end, MapExplorationUpdate = function() end}
local phase = true
function map:DrawWorldIcon(data, area, x, y, flag)
    assert(not (data.ObjectiveData and data.ObjectiveData.QuestieTogether), "QT used Questie's shared draw queue")
    if flag and not phase then return end
    local function icon(mini)
        local f = {native = true, miniMapIcon = mini, data = data, AreaID = area, UiMapID = area + 100, x = x, y = y}
        function f:SetHoverHighlight(on) self.questLogHovered = on end
        frames[#frames + 1] = f
        return f
    end
    draws = draws + 1
    return icon(false), icon(true)
end
function pool:UnloadFrame() error("QT used Questie's shared frame pool") end
function pool:GetFrame() error("QT used Questie's shared frame pool") end

-- The supplements use Questie's icon appearance but have private lifetimes.
-- Leave ShouldBeHidden permissive by default to test QT's own guards.
local function noop() end
local denied = false
local function makeIcon(id, tip)
    assert(tostring(id):find("^QTG") and tip == noop)
    local f = {private = true, texture = {},
        glowTexture = {Hide = noop}, overlayTexture = {Hide = noop}, Hide = noop, Show = noop, SetAlpha = noop,
        SetScript = noop, ClearAllPoints = noop, ShouldBeHidden = function() return denied end}
    function f.texture:GetVertexColor() return 1, 1, 1, self.a end
    function f.texture:SetVertexColor(_, _, _, a) self.a = a end
    function f:GetName() return "QuestieFrame" .. id end
    function f:SetHoverHighlight(on) self.questLogHovered = on end
    function f:UpdateTexture(path)
        self.path = path
        self.texture.a = self.miniMapIcon and 0 or 1 -- Questie's initial minimap fade
    end
    frames[#frames + 1] = f
    return f
end
local hbd = {}
local function add(owner, f, mini, ui, x, y)
    assert(owner == ns.PartyPins and f.private and not registered[f] and f.data.ObjectiveData.QuestieTogether)
    assert(profile.enabled and profile.enableObjectives and profile.showPartyQuestObjectives)
    assert(profile.iconTheme == "questie" or profile.iconTheme == "pfquest" or profile.iconTheme == "custom")
    assert((mini and profile.enableMiniMapIcons) or (not mini and profile.enableMapIcons))
    assert((not not f.miniMapIcon) == mini and ui == f.UiMapID and x == f.x / 100 and y == f.y / 100)
    assert(f.path == Questie.usedIcons[f.data.Icon] and f.texture.a == 1)
    registered[f] = f.data
    if not mini then draws = draws + 1 end
end
function hbd:AddWorldMapIconMap(owner, f, ...) add(owner, f, false, ...) end
function hbd:AddMinimapIconMap(owner, f, ui, x, y, parent, edge)
    assert(parent and edge == profile.floatIconsOnMinimapEdge)
    if self.waitingForMap then return end
    add(owner, f, true, ui, x, y)
    if self.minimapPins then self.minimapPins[f] = {x = x, y = y} end
end
local function remove(owner, f, mini)
    assert(owner == ns.PartyPins and f.private and registered[f] and f.data == registered[f])
    assert((not not f.miniMapIcon) == mini)
    registered[f] = nil
end
function hbd:RemoveWorldMapIcon(owner, f) remove(owner, f, false) end
function hbd:RemoveMinimapIcon(owner, f)
    if self.minimapPins then self.minimapPins[f] = nil end
    remove(owner, f, true)
end
function hooksecurefunc(obj, name, fn)
    local old = obj[name]
    obj[name] = function(...)
        local out = {old(...)}
        fn(...)
        return unpack(out)
    end
end
local function def(kind, spawns)
    local source = {Id = 36, Name = "Spawn", Icon = 1, GetIconScale = function() return 1 end, Spawns = spawns}
    return {Type = kind, Id = 36, Text = "Wolves", spawnList = {source}}
end
local function fixture(id, ...)
    slots[id] = {Id = id, ObjectiveData = {...}}
end
local visibility, opened = {}, nil
local modules = {
    QuestieMap = map, QuestieFramePool = pool, CommsVisibility = {remoteQuestVisibility = visibility},
    QuestieFrame = {CreateIconFrame = makeIcon}, HBDPins = hbd, MapIconTooltip = {Show = noop},
    QuestieQuest = {ShouldShowQuestNotes = function(_, id) return not profile.hideUntrackedQuestsMapIcons or watched[id] == true end},
    QuestieCompat = {IsQuestSequenced = function(id) return id == 42 end,
        OpenWorldMap = function(id) opened = id return true end},
    Phasing = {IsSpawnVisible = function() return phase end},
    QuestieDB = {GetQuest = function(id) return slots[id] end},
    ZoneDB = {GetUiMapIdByAreaId = function(_, id) if id ~= 91 then return id + 100 end end,
        GetDungeonLocation = function(_, id) if id == 91 then return {{7, 15, 25}} end end},
}
function ns:Module(name) return modules[name] end
function ns:Print(reason) error(reason) end
function ns:RequestRefresh() end
for _, name in ipairs({"Goals", "PartyPins", "PartyFocus"}) do
    assert(loadfile(name .. ".lua"))("QuestieTogether", ns)
end
local function log(kind, have, need)
    return {title = "Hunt", objectives = {{kind = kind, have = have, need = need, done = false}}}
end
local function member(name, unit)
    return {name = name, key = name, unit = unit, complete = true, status = "live", quests = {}}
end
local me, ally, third = member("Me", "player"), member("Kai", "party1"), member("Mira", "party2")
ns.members = {me, ally, third}
local function refresh(defer)
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
    for _, row in ipairs(ns.rows) do row.outOfArea = true end
    ns.PartyPins:Refresh()
    if not defer then drain() end
end

-- An ally can be in a different zone with no watch, no Questie marker
-- and no matching local quest. Clicking focus needn't wait on the debounce.
fixture(10, def("monster", {[1] = {{10, 20}, {10, 20}}}))
ally.quests[10] = log("monster", 4, 8)
visibility.Kai = {[10] = false}
refresh(true)
assert(draws == 0)
ns.PartyFocus:Toggle(ns.byID[10])
assert(opened == 101 and count(10) == 2 and ordered(10)[1].questLogHovered)
drain()
assert(draws == 1)
assert(#map:GetFramesForQuest(10) == 0 and #ns.PartyPins:Frames(10) == 2)
ns.PartyFocus:Toggle(ns.byID[10])
-- Local completion and party progress changes keep the same pair.
me.quests[10] = {ready = true, objectives = {}}
ally.quests[10].objectives[1].have = 5
third.quests[10] = log("monster", 8, 8)
refresh()
audit()
assert(draws == 1 and count(10) == 2)

-- Questie owns a late replacement. Do not use the same quest's starter or
-- another index as evidence that the objective is present.
local native = {Id = 10, Type = "monster", ObjectiveIndex = 1, ObjectiveData = {Index = 1}}
phase = false
map:DrawWorldIcon(native, 1, 10, 20, 8)
drain()
assert(count(10) == 2 and #ns.PartyPins:Frames(10) == 2, "A failed native draw removed the party marker")
phase = true
local world, mini = map:DrawWorldIcon(native, 1, 10, 20)
drain()
assert(count(10) == 2 and world.data == native and mini.data == native)
assert(#map:GetFramesForQuest(10) == 2 and not next(registered))
world.hidden = true
audit()
assert(draws == 2)
ns.settings.partyPins = false
refresh()
assert(world.hidden and world.data == native and mini.data == native and count(10) == 2)
ns.settings.partyPins = true
world._needsUnload, mini._needsUnload = true, true
refresh()
assert(count(10) == 4 and world._needsUnload and mini._needsUnload and world.data == native and mini.data == native)
world.data, mini.data = nil, nil
local start = {Id = 10, Type = "available"}
local starter, twin = map:DrawWorldIcon(start, 1, 10, 20)
audit()
assert(count(10, 1) == 2 and starter.data == start)
starter.data, twin.data = nil, nil
-- A frame that changed owners cannot be unregistered or recycled by QT.
local old = ordered(10)
old[1].data = {Id = 17, ObjectiveData = {}}
audit()
assert(old[1].data.Id == 17 and registered[old[1]] and count(10, 1) == 2)
registered[old[1]], old[1].data = nil, nil
ally.quests[10].objectives[1].have = 8
refresh()
assert(count(10) == 0, "full kill counters left extra party icons")
third.quests = {}
me.quests = {}
ally.quests[10].objectives[1].have = 1
ally.status, ally.regional = "questie", true
ally.quests[10].source = "questie"
visibility.Kai, visibility["Kai-"] = nil, {[10] = false}
refresh()
assert(count(10) == 0)
visibility["Kai-"][10] = true
refresh()
assert(count(10) == 2)
ally.quests[10].source = "membership"
refresh()
assert(count(10) == 0)
ally.quests[10].source = "native"
refresh()
assert(count(10) == 2)
ally.status = "stale"
refresh()
assert(count(10) == 0)
ally.status, ally.quests[10].source = "live", nil

-- Changing settings or leaving while a draw is queued must be immediate.
Questie.db.char.TrackerHiddenQuests, Questie.db.char.TrackerHiddenObjectives = {}, {}
for _, spec in ipairs({{ns.settings, "partyPins"}, {ns.settings, "enabled"}, {profile, "showPartyQuestObjectives"},
    {Questie.db.char.TrackerHiddenQuests, 10, true}, {Questie.db.char.TrackerHiddenObjectives, "10 1", true},
    {profile, "enabled"}, {profile, "enableObjectives"}, {ns, "active"}, {ns, "preview", true}, {Questie.db.char.hidden, 10, true}}) do
    local host, key = spec[1], spec[2]
    local previous = host[key]
    refresh(true)
    host[key] = spec[3] or false
    refresh()
    assert(count(10) == 0)
    host[key] = previous
end

-- A missing or unknown setting must never silently grant permission to
-- draw. Check both the immediate focus path and an outstanding timer.
for _, field in ipairs({"enabled", "enableObjectives", "showPartyQuestObjectives", "iconTheme"}) do
    local previous, before = profile[field], draws
    refresh(true)
    profile[field] = nil
    ns.PartyPins:Ensure(10)
    tick()
    assert(count(10) == 0 and draws == before, field)
    profile[field] = previous
end
for _, theme in ipairs({"questie", "pfquest", "custom", "blizzard", "unknown"}) do
    profile.iconTheme = theme
    tick()
    local expected = (theme == "blizzard" or theme == "unknown") and 0 or 2
    assert(count(10) == expected, theme)
end
profile.iconTheme = "questie"
tick()
assert(count(10) == 2)

-- Theme and texture updates can happen between audits with stable counts.
profile.iconTheme, Questie.usedIcons[1] = "custom", "custom-sword"
Questie.SetIcons()
drain()
assert(count(10) == 2 and ordered(10)[1].path == "custom-sword")
Questie.usedIcons[1] = "new-sword"
Questie.SetIcons()
drain()
assert(ordered(10)[1].path == "new-sword")
modules.QuestieQuest._isResetting = true
tick()
assert(count(10) == 0)
modules.QuestieQuest._isResetting = nil
tick()
assert(count(10) == 2)

-- Changing one surface must not suppress the other. Missing values count as off.
profile.enableMapIcons = false
tick()
assert(count(10) == 1 and ordered(10)[1].miniMapIcon)
assert(ns.PartyPins:QuestStatus(ns.byID[10]) == "World map off  ·  Minimap 1")
profile.enableMiniMapIcons = false
tick()
assert(count(10) == 0)
profile.enableMiniMapIcons = nil
tick()
assert(count(10) == 0)
profile.enableMapIcons, profile.enableMiniMapIcons = true, false
tick()
assert(count(10) == 1 and not ordered(10)[1].miniMapIcon)
profile.enableMapIcons = nil
tick()
assert(count(10) == 0)
profile.enableMapIcons, profile.enableMiniMapIcons = true, true
tick()
assert(count(10) == 2)
profile.enabled = false
tick()
assert(not next(registered))
profile.enabled = true
tick()
assert(count(10) == 2)
profile.enableObjectives = false
tick()
assert(not next(registered))
profile.enableObjectives, profile.showPartyQuestObjectives = true, false
tick()
assert(not next(registered))
profile.showPartyQuestObjectives = true
tick()
assert(count(10) == 2)
denied = true
audit()
assert(count(10) == 0, "supplement survived Questie's own visibility check")
denied = false
audit()
assert(count(10) == 2)

-- Under DaylightUI the receiver's watch filter can hide even a live QT report.
profile.hideUntrackedQuestsMapIcons = true
refresh()
assert(count(10) == 0 and ns.PartyPins.status:find("untracked"))
do
    -- One mapped quest must not conceal another quest's watch filter.
    fixture(9, def("monster", {[1] = {{40, 20}}}))
    ally.quests[9], watched[9] = log("monster", 1, 3), true
    refresh()
    assert(count(9) == 2 and count(10) == 0 and ns.PartyPins.status:find("Untracked quests hidden"))
    local before = draws
    local reason = ns.PartyPins:QuestStatus(ns.byID[10])
    assert(reason:find("Hide icons of untracked quests") and not reason:find("Track this quest"))
    assert(ns.PartyPins:QuestStatus(ns.byID[9]) == "World map 1  ·  Minimap 1")
    assert(before == draws and profile.hideUntrackedQuestsMapIcons and not watched[10])
    Questie.db.char.hidden[10], Questie.db.char.TrackerHiddenObjectives["9 1"] = true, true
    assert(ns.PartyPins:QuestStatus(ns.byID[10]) == "Quest hidden in Questie")
    assert(ns.PartyPins:QuestStatus(ns.byID[9]) == "Objectives hidden in Questie")
    Questie.db.char.hidden[10], Questie.db.char.TrackerHiddenObjectives["9 1"] = nil, nil
    local api = modules.QuestieQuest
    modules.QuestieQuest = nil
    assert(ns.PartyPins:QuestStatus(ns.byID[10]) == "Tracking status unavailable")
    modules.QuestieQuest = api
    ally.quests[9], watched[9] = nil, nil
end
watched[10] = true
refresh()
assert(count(10) == 2)
profile.hideUnfocusedQuestObjectiveIcons, Questie.db.char.TrackerFocus = true, 17
refresh()
assert(count(10) == 0 and ns.PartyPins.status:find("focused"))
assert(ns.PartyPins:QuestStatus(ns.byID[10]):find("focused"))
local peerMap, peerX, peerY = ns.PartyPins:FocusLocation(ns.byID[10])
assert(peerMap == 101 and peerX == 10 and peerY == 20 and count(10) == 0)
watched[10] = nil
assert(not ns.PartyPins:FocusLocation(ns.byID[10]))
watched[10] = true
-- A click can reveal the party markers without disabling any preferences.
Questie.API = {ClearFocusQuest = function() Questie.db.char.TrackerFocus = nil end}
opened = nil
ns.PartyFocus:Toggle(ns.byID[10])
drain()
assert(opened == 101 and count(10) == 2 and ordered(10)[1].questLogHovered)
assert(profile.hideUnfocusedQuestObjectiveIcons and not Questie.db.char.TrackerFocus)
ns.PartyFocus:Toggle(ns.byID[10])
Questie.API = nil
Questie.db.char.TrackerFocus = 10
refresh()
assert(count(10) == 2)
profile.hideUntrackedQuestsMapIcons, profile.hideUnfocusedQuestObjectiveIcons = nil, nil
Questie.db.char.TrackerFocus, watched[10] = nil, nil

-- An unexplored first location must not prevent later explored spawns.
fixture(10, def("monster", {[1] = {{10, 20}, {40, 20}}}))
profile.hideUnexploredMapIcons = true
tick()
assert(count(10) == 2 and ordered(10)[1].x == 40)
explored = true
map.utils.MapExplorationUpdate()
drain()
assert(count(10) == 4)
profile.hideUnexploredMapIcons = false

-- World and minimap frames can disappear independently. One registered
-- site costs one slot, even when QT must supply its missing twin.
fixture(13, def("monster", {[1] = {{12, 34}}}))
ally.quests = {[13] = log("monster", 1, 8)}
local pair = {Id = 13, Type = "monster", ObjectiveIndex = 1, ObjectiveTargetId = 36,
    ObjectiveData = {Index = 1, IsPartyObjective = true}}
local a, b = map:DrawWorldIcon(pair, 1, 12, 34)
profile.partyIconLimit, profile.enableIconLimit, profile.iconLimit = 1, true, 1
local function added(worldCount, miniCount)
    local w, m = 0, 0
    for _, f in ipairs(ns.PartyPins:Frames(13)) do
        assert(f.x == 12 and f.y == 34 and f.path == Questie.usedIcons[1])
        if f.miniMapIcon then m = m + 1 else w = w + 1 end
    end
    assert(w == worldCount and m == miniCount, ("expected %d/%d extra icons, got %d/%d"):format(worldCount, miniCount, w, m))
end
for _, theme in ipairs({"questie", "pfquest", "custom"}) do
    profile.iconTheme, Questie.usedIcons[1] = theme, theme .. "-icon"
    for _, worldOn in ipairs({true, false}) do
        profile.enableMapIcons, a.hidden = worldOn, not worldOn
        refresh()
        added(0, 0)
        b._needsUnload = true
        audit()
        added(0, 1)
        b._needsUnload, a._needsUnload = nil, true
        b.IsShown = function() return false end -- out of range, still registered
        audit()
        added(worldOn and 1 or 0, 0)
        a._needsUnload = nil
        audit()
        added(0, 0)
    end
end
profile.enableMapIcons, profile.enableMiniMapIcons = true, false
a.hidden, b.data = false, nil
tick()
added(0, 0)
assert(ns.PartyPins.status:find("Minimap off"))
profile.enableMiniMapIcons = true
tick()
added(0, 1)
assert(ns.PartyPins.status:find("Minimap on"))
b.data = pair
audit()
added(0, 0)
-- HBD silently skips registration when the zone has no transform yet.
-- Try again without moving the existing world icon or duplicating a
-- Questie frame still waiting in its draw queue.
hbd.minimapPins, hbd.waitingForMap = {}, true
audit()
added(0, 0)
b._loaded = true
audit()
assert(not next(registered))
hbd.waitingForMap = false
audit()
added(0, 1)
local repaired = ns.PartyPins:Frames(13)[1]
assert(hbd.minimapPins[repaired] and a.data == pair)
audit()
assert(ns.PartyPins:Frames(13)[1] == repaired)
hbd.minimapPins[b] = {x = 12, y = 34}
audit()
added(0, 0)
assert(not hbd.minimapPins[repaired] and hbd.minimapPins[b])
hbd.minimapPins = nil
a.data, b.data = nil, nil
modules.HBD = {GetWorldCoordinatesFromZone = noop}
audit()
added(0, 0)
assert(not next(registered) and ns.PartyPins.status:find("0/1 objectives mapped"))
modules.HBD.GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 1 end
audit()
added(1, 1)
assert(ns.PartyPins.status:find("1/1 objectives mapped"))
modules.HBD = nil
profile.partyIconLimit, profile.enableIconLimit, profile.iconLimit = 500, nil, nil

-- The only nearby target may be beyond the six world-map samples.
fixture(14, def("monster", {[1] = {{10, 20}, {20, 20}, {30, 20}, {40, 20},
    {50, 20}, {60, 20}, {90, 20}, {90, 20}, {90.1, 20}}}))
modules.QuestieLib = {GetSpawnDistance = function(p, q) return math.abs(p[1]-q[1]) * 1.5 end}
ally.quests = {[14] = log("monster", 1, 8)}
local function markers(worldCount, miniCount)
    local w, m, nearby = 0, 0, 0
    for _, f in ipairs(ns.PartyPins:Frames(14)) do
        if f.miniMapIcon then
            m = m + 1
            if f.x == 90 then nearby = nearby + 1 end
        else w = w + 1 end
    end
    assert(w == worldCount and m == miniCount and nearby == (m > 6 and 1 or 0),
        ("expected %d world, %d minimap icons, got %d, %d"):format(worldCount, miniCount, w, m))
end
refresh()
markers(6, 7)
profile.enableMapIcons = false
tick()
markers(0, 7)
profile.partyIconLimit = 4
audit()
markers(0, 4)
profile.partyIconLimit = 500
audit()
markers(0, 7)
profile.partyObjectiveFilterDistance = 0
audit()
markers(0, 8)
profile.enableMapIcons, profile.enableMiniMapIcons = true, false
tick()
markers(6, 0)
profile.enableMiniMapIcons, profile.partyObjectiveFilterDistance, modules.QuestieLib = true, nil, nil

-- A native kill marker disappears while the only remaining work is
-- collecting. QT must not restore a kill that everyone has finished.
local function errands(kills, drops)
    return {title = "Errands", objectives = {
        {kind = "monster", have = kills, need = 3, done = kills >= 3},
        {kind = "item", have = drops, need = 2, done = drops >= 2},
    }}
end
fixture(11, def("monster", {[3] = {{10, 25}}}), def("item", {[4] = {{40, 55}}}))
ally.quests, me.quests, third.complete = {[11] = errands(1, 0)}, {[11] = errands(2, 2)}, false
local kill = {Id = 11, Type = "monster", ObjectiveIndex = 1, ObjectiveData = {Index = 1}}
local personal, radar = map:DrawWorldIcon(kill, 3, 10, 25)
refresh()
assert(#ns.PartyPins:Frames(11) == 2 and personal.data == kill and radar.data == kill)
assert(count(11, 1) == 2 and count(11, 2) == 2)
personal.data, radar.data = nil, nil
me.quests[11], ally.quests[11] = {ready = true, objectives = {}}, errands(3, 1)
refresh()
assert(count(11, 1) == 0 and count(11, 2) == 2, "a finished kill returned when Questie removed its marker")
profile.partyIconLimit = 1
audit()
assert(count(11, 1) == 0 and count(11, 2) == 2, "completed objectives crowded out outstanding work")
profile.partyIconLimit = 500
me.quests, me.turnedIn = {}, {[11] = true}
refresh()
assert(not ns.byID[11].mine and count(11) == 2 and count(11, 2) == 2, "local hand-in changed the remaining target")
ally.quests[11] = errands(3, 2)
refresh()
assert(count(11) == 0, "a missing unrelated log held a completed quest open")

-- A shortened report must not revive a completed slot.
ally.quests[11] = errands(1, 2)
refresh()
assert(count(11, 1) == 2 and count(11, 2) == 0)
ally.quests[11].objectives[2] = nil
refresh()
local goals = ns.PartyPins:Goals(ns.byID[11])
assert(goals[1] and not goals[2] and count(11, 2) == 0)
ally.quests[11].ready = true
refresh()
assert(not next(ns.PartyPins:Goals(ns.byID[11])) and count(11) == 0)
ally.quests[11] = log("monster", 1, 3)
refresh()
assert(count(11, 1) == 2 and count(11, 2) == 0, "a completed quest leaked old indices")
ally.quests[11].objectives[1].have = nil
refresh()
assert(count(11) == 0, "unknown credit alone held markers open")

-- A separate map layer may ask for coordinates with every Questie icon
-- switch off. No texture lookup or draw, even when one player hands in.
me.turnedIn, third.complete = nil, true
profile.enabled, profile.iconTheme, ns.settings.partyPins, Questie.usedIcons = false, "blizzard", false, nil
me.quests, ally.quests = {[11] = errands(0, 2)}, {[11] = errands(1, 1)}
refresh()
goals = ns.PartyPins:Goals(ns.byID[11])
local points = ns.PartyPins:Locations(11, 2, goals[2])
assert(#points == 1 and points[1].map == 104 and points[1][1] == 40 and points[1][2] == 55)
assert(not points[1].source and not next(registered))
points[1][1] = 88
assert(ns.PartyPins:Locations(11, 2, goals[2])[1][1] == 40)
assert(#ns.PartyPins:Locations(11, 2, goals[1]) == 0)
ally.quests, ally.turnedIn = {}, {[11] = true}
refresh()
goals = ns.PartyPins:Goals(ns.byID[11])
assert(not ns.byID[11].shared and goals[1] and not goals[2] and count(11) == 0)
profile.enabled, profile.iconTheme, ns.settings.partyPins, Questie.usedIcons = true, "questie", true, {"sword"}
refresh()
assert(count(11) == 2 and count(11, 1) == 2, "the last local holder should see only their unfinished objective")
ns.session = {}
refresh()
assert(count(11) == 0, "a historical turn-in made a personal quest into a party quest")
ally.turnedIn, ally.quests = nil, {[11] = errands(1, 1)}
ally.quests[11].objectives[2].need = 4
refresh()
assert(count(11, 1) == 2 and count(11, 2) == 0, "incompatible quotas shared a marker")
ally.status, ally.quests[11].source, visibility.Kai = "questie", "questie", {[11] = false}
refresh()
assert(count(11) == 0, "a hidden report retained the quest")
ally.status, visibility.Kai, me.quests = "live", nil, {}

-- Four same-kind objectives at separate stops. Keep the rope for the
-- lagging teammate, then clear it without waiting for a quest hand-in.
do
    fixture(15, def("item", {[3] = {{10, 25}}}), def("item", {[3] = {{30, 25}}}),
        def("item", {[3] = {{50, 25}}}), def("item", {[3] = {{70, 25}}}))
    local function supplies(a, rope, c, d)
        local q = {title = "Supplies", objectives = {}}
        for i, have in ipairs({a, rope, c, d}) do
            q.objectives[i] = {kind = "item", have = have, need = 1}
        end
        return q
    end
    me.quests, ally.quests = {[15] = supplies(0, 0, 0, 0)}, {[15] = supplies(1, 0, 1, 1)}
    refresh()
    assert(count(15) == 8)
    local before = draws
    me.quests[15] = supplies(1, 1, 1, 1)
    refresh(true)
    assert(count(15) == 2 and count(15, 2) == 2, "completed stops lingered until the next icon audit")
    drain()
    audit()
    assert(draws == before and count(15) == 2 and count(15, 2) == 2 and ordered(15)[1].x == 30)
    ally.quests[15].objectives[2].done = true
    refresh()
    assert(count(15) == 0)
    me.quests[15] = supplies(1, 1, 1, 0)
    refresh()
    assert(count(15) == 2 and count(15, 4) == 2, "losing one item should reopen just its own slot")
end

-- Restore precisely the sites Questie took away, even when it keeps part
-- of the same objective mapped. Ignore unseen locations and invalid targets.
fixture(12, def("monster", {[3] = {{10, 20, 8}, {40, 50}, {65, 70}, {80, 85}}}))
ally.quests, me.quests = {[12] = log("monster", 1, 3)}, {[12] = log("monster", 2, 3)}
local target = {Id = 12, Type = "monster", ObjectiveIndex = 1, ObjectiveData = {Index = 1}, ObjectiveTargetId = 36}
local one, twinOne = map:DrawWorldIcon(target, 3, 10, 20, 8)
local two, twinTwo = map:DrawWorldIcon(target, 3, 40, 50)
refresh()
local three, twinThree = map:DrawWorldIcon(target, 3, 65, 70)
local wrong, twinWrong = map:DrawWorldIcon({Id = 12, Type = "monster", ObjectiveIndex = 1,
    ObjectiveData = {Index = 1}, ObjectiveTargetId = 109}, 3, 80, 85)
drain()
assert(count(12) == 8 and not next(registered))
one.data, twinOne.data, wrong.data, twinWrong.data = nil, nil, nil, nil
me.quests[12] = {ready = true, objectives = {}}
refresh()
assert(count(12) == 6 and #ns.PartyPins:Frames(12) == 2 and ns.PartyPins:Frames(12)[1].x == 10)
assert(two.data == target and twinTwo.data == target and three.data == target and twinThree.data == target)
profile.enableIconLimit, profile.iconLimit = true, 2
audit()
assert(not next(registered) and count(12) == 4, "retained markers ignored existing objective coverage")
profile.enableIconLimit, profile.iconLimit = nil, nil
two.data, twinTwo.data, three.data, twinThree.data, me.quests = nil, nil, nil, nil, {}
refresh()
assert(count(12) == 6, "markers changed sites after local hand-in")
phase = false
audit()
assert(count(12) == 4)
for _, f in ipairs(ordered(12)) do assert(f.x == 40 or f.x == 65) end
phase = true
two, twinTwo = map:DrawWorldIcon(target, 3, 40, 50)
drain()
assert(count(12) == 6 and #ns.PartyPins:Frames(12) == 4)
for _, f in ipairs(ns.PartyPins:Frames(12)) do assert(f.x == 10 or f.x == 65) end
ally.quests[12].objectives[1].have = 3
refresh()
assert(not next(registered) and count(12) == 2 and two.data == target and twinTwo.data == target)
two.data, twinTwo.data = nil, nil
ally.quests[12] = log("monster", 0, 3)
refresh()
assert(count(12) == 8, "a finished quest leaked old native sites into another run")

-- Keep dungeon entrances and in-phase locations. Retry missing DB entries.
ally.quests = {}
fixture(40, def("event", {[91] = {{-1, -1}}}))
fixture(41, def("object", {[6] = {{13, 12, 8}}}))
fixture(42, def("item", {[7] = {{14, 14}}}))
fixture(43, def("item", {[7] = {{14, 15}}}))
ally.quests[40], ally.quests[41] = log("other"), log("other", 0, 1)
ally.quests[42], ally.quests[43] = log("item", 0, 1), log("monster", 0, 1)
ally.quests[44] = log("item", 0, 2)
refresh()
assert(count(40) == 2 and ordered(40)[1].AreaID == 7 and ordered(40)[1].x == 15)
assert(count(41) == 2 and count(42) + count(43) + count(44) == 0)
phase = false
audit()
assert(count(41) == 0)
assert(#ns.PartyPins:Locations(41, 1, ns.PartyPins:Goals(ns.byID[41])[1]) == 0)
assert(#ns.PartyPins:Locations(42, 1, ns.PartyPins:Goals(ns.byID[42])[1]) == 0)
phase = true
fixture(44, def("item", {[8] = {{22, 30}}}))
now = now + 16
audit()
assert(count(41) == 2 and count(44) == 2)
profile.partyIconLimit = 2
audit()
assert(count(40) + count(41) + count(44) == 4 and ns.PartyPins.status:find("limit"))
profile.partyIconLimit = 0
audit()
assert(count(40) + count(41) + count(44) == 0)
profile.partyIconLimit = 500

-- In a crowded log use the budget across objectives, throttle drawing
-- over multiple frames, and cancel the pending batches when leaving.
ally.quests = {}
for id = 100, 122 do
    fixture(id, def("monster", {[1] = {{10, 20}, {40, 50}}, [2] = {{15, 30}}}))
    ally.quests[id] = log("monster", 0, 8)
end
local before = draws
refresh(true)
while draws == before do assert(step()) end
assert(draws - before <= 12 and #timers > 0)
local interrupted = draws
profile.iconTheme = "blizzard"
drain()
assert(not next(registered) and draws == interrupted, "queued batch survived a disabled theme")
profile.iconTheme = "questie"
refresh(true)
while draws == interrupted do assert(step()) end
ns.active = false
refresh()
for id = 100, 122 do assert(count(id) == 0) end
ns.active, profile.partyIconLimit = true, 23
refresh()
for id = 100, 122 do assert(count(id) == 2) end
ns.byID, ns.rows = {}, {}
ns.PartyPins:Refresh()
for id = 100, 122 do assert(count(id) == 0) end
assert(not next(registered), "an add-on marker survived cleanup")
assert(not ns.PartyPins.lastError, ns.PartyPins.lastError)
print("Supplemental party icons, focus, phasing, budget, recycling and cleanup passed")
