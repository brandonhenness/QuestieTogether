-- Exercise Questie's installed spawn builders, icon pool, map registration
-- and visibility filters with simulated quest data, widgets and map queue.
local function noop() end
local function yes() return true end
local function no() return false end
InCombatLockdown, IsInRaid, IsInGroup, UnitIsConnected = no, no, yes, yes
function GetNumGroupMembers() return 2 end
tremove, tinsert = table.remove, table.insert
function hooksecurefunc(owner, name, after)
    local original = assert(owner[name])
    owner[name] = function(...)
        local result = {original(...)}
        after(...)
        return unpack(result)
    end
end

local timers, now = {}, 0
function GetTime() return now end
C_Timer = {}
function C_Timer.NewTimer(delay, callback)
    local timer = {at = now + delay, callback = callback}
    function timer:Cancel() self.cancelled = true end
    timers[#timers + 1] = timer
    return timer
end
C_Timer.After = C_Timer.NewTimer
local function advance(seconds)
    local untilTime = now + seconds
    for _ = 1, 200 do
        local nextIndex
        for i, timer in ipairs(timers) do
            if timer.at <= untilTime and (not nextIndex or timer.at < timers[nextIndex].at) then nextIndex = i end
        end
        if not nextIndex then now = untilTime return end
        local timer = table.remove(timers, nextIndex)
        now = timer.at
        if not timer.cancelled then timer.callback() end
    end
    error("Party objective timers did not settle")
end

local widget = {SetVertexColor = noop, SetBlendMode = noop,
    SetTexCoord = noop, SetDesaturated = noop,
    SetTexelSnappingBias = noop, SetSnapToPixelGrid = noop, RegisterForClicks = noop,
    ShouldButtonPassThrough = yes, SetFlattensRenderLayers = noop, SetFixedFrameLevel = noop}
widget.__index = widget
function CreateFrame(_, name)
    assert(not name or not _G[name], "Replaced a named Questie frame")
    local f = setmetatable({name = name, scripts = {}}, widget)
    if name then _G[name] = f end
    return f
end
function widget:CreateTexture() return CreateFrame() end
function widget:GetName() return self.name end
function widget:SetScript(key, fn) self.scripts[key] = fn end
function widget:ClearAllPoints() self.point, self.target, self.fill = nil, nil, nil end
function widget:SetPoint(point, target) self.point, self.target = point, target end
function widget:SetAllPoints(target) self.fill = target end
function widget:SetSize(w, h) self.w, self.h = w, h end
function widget:SetFrameLevel(level) self.level = level end
function widget:GetFrameLevel() return self.level end
function widget:GetWidth() return self.w end
function widget:GetHeight() return self.h end
function widget:Hide() self.shown = false end
function widget:Show() self.shown = true end
function widget:IsShown() return self.shown end
widget.IsVisible = widget.IsShown
function widget:GetVertexColor() return self.r, self.g, self.b, self.a end
function widget:SetAlpha(value) self.alpha = value end
function widget:SetTexture(value) self.image = value end

local iconPath = "Interface\\Addons\\Questie\\Icons\\"
local themes = {
    questie = {iconPath .. "slay.blp", iconPath .. "loot.blp", [4] = iconPath .. "object.blp"},
    pfquest = {iconPath .. "node.tga", iconPath .. "node.tga", [4] = iconPath .. "node.tga"},
    custom = {iconPath .. "slay_mono.tga", iconPath .. "loot_mono.tga", [4] = iconPath .. "object_mono.tga"},
}
Questie = {Debug = noop, Warning = error, Error = error, icons = {glow = "glow"},
    ICON_TYPE_SLAY = 1, ICON_TYPE_LOOT = 2, ICON_TYPE_OBJECT = 4, usedIcons = themes.questie,
    db = {char = {hidden = {}}, profile = {enabled = true, enableObjectives = true,
        enableMapIcons = true, enableMiniMapIcons = true, showPartyQuestObjectives = true,
        globalMiniMapScale = .875, fadeLevel = 20, fadeOverPlayerDistance = 0,
        showAvailableQuests = true, enableAvailable = true, enableTurnins = true, iconTheme = "questie",
        partyIconLimit = 500, partyObjectiveFilterDistance = 2}}}
local quest = {Id = 111, name = "Harbor patrol", ObjectiveData = {
    {Type = "monster", Id = 11, Text = "Captain"},
    {Type = "killcredit", IdList = {12, 13}, RootId = 99, Text = "Brigands"},
    {Type = "item", Id = 41, Text = "Insignia"}, {Type = "item", Id = 42, Text = "Supply crate"},
}}
local db = {IsRepeatable = no, IsActiveEventQuest = no, IsDungeonQuest = no, IsRaidQuest = no, IsPvPQuest = no}
local manyPoints
function db.GetQuest(id) if id == quest.Id then return quest end end
function db.QueryNPCSingle(id, key)
    if key == "name" then return "Target " .. id end
    if key == "spawns" and manyPoints then return {[17] = {{10, 55}, {20, 55}, {30, 55}, {40, 55}, {50, 55}}} end
    if key == "spawns" then return {[17] = {{(id - 10) * 10, 55}}} end
end
db.QueryObjectSingle = db.QueryNPCSingle
function db:GetItem(id)
    return {Id = id, Sources = {id == 41 and {Type = "monster", Id = 14} or {Type = "object", Id = 15}}}
end
local ns
HBD_PINS_WORLDMAP_SHOW_WORLD = 3
local worldMap = {GetMapID = function() return 1413 end}
local hbd, registered = {worldmapProvider = {GetMap = function() return worldMap end}}, {}
local function add(owner, pin, map, x, y, mini)
    assert(not registered[pin], "Duplicate registration")
    assert(owner == ns.PartyPins and pin.data.ObjectiveData.QuestieTogether, "Expected private QT registration")
    assert((not not pin.miniMapIcon) == mini and map == 1413 and x == pin.x / 100 and y == pin.y / 100)
    registered[pin] = owner
end
function hbd:AddWorldMapIconMap(owner, pin, map, x, y) add(owner, pin, map, x, y, false) end
function hbd:AddMinimapIconMap(owner, pin, map, x, y) add(owner, pin, map, x, y, true) end
function hbd.EnumerateRegisteredWorldMapIcons()
    local key
    return function()
        repeat key = next(registered, key) until not key or not key.miniMapIcon
        return key
    end
end
local function remove(owner, pin, mini)
    if (not not pin.miniMapIcon) ~= mini then return end -- native Unload tries both
    assert(registered[pin] == owner, "Removed another owner's icon")
    registered[pin] = nil
end
function hbd:RemoveWorldMapIcon(owner, pin) remove(owner, pin, false) end
function hbd:RemoveMinimapIcon(owner, pin) remove(owner, pin, true) end
local function queue(args)
    local owner, pin, map, x, y = unpack(args)
    assert(not registered[pin] and owner == Questie and map == 1413 and x == pin.x / 100 and y == pin.y / 100)
    registered[pin] = owner
    pin._loaded = true
end
local mods = {
    QuestieDB = db, QuestieCorrections = {questNPCBlacklist = {}}, QuestieCompat = {IsQuestSequenced = no},
    QuestiePopup = {Dialogs = {}}, QuestieComms = {remoteQuestLogs = {}},
    QuestLogCache = {questLog_DO_NOT_MODIFY = {}}, QuestiePlayer = {GetGroupType = function() return "party" end},
    ThreadLib = {Thread = function(fn) coroutine.wrap(fn)() end},
    QuestieLib = {
        ColorWheel = function() return {1, 1, 1} end,
        ContinueOnQuestObjectivesLoad = function(_, callback) callback({}) end,
        Euclid = function(x1, y1, x2, y2) return math.sqrt((x1 - x2)^2 + (y1 - y2)^2) end,
        GetSpawnDistance = function(a, b) return math.abs(a[1] - b[1]) end,
    },
    HBD = {GetWorldCoordinatesFromZone = function(_, x, y) return x, y, 0 end, GetPlayerZonePosition = noop},
    QuestieDBMIntegration = {private = {hudEnabled = false}, RegisterHudQuestIcon = noop, UnregisterHudQuestIcon = noop},
    QuestieWaypoints = {RemoveOwner = noop, OwnerChanged = noop},
    HBDPins = hbd, MapIconTooltip = {Show = noop},
    MapDrawQueue = {PushWorld = queue, PushMinimap = queue},
    Phasing = {IsSpawnVisible = yes},
    ZoneDB = {GetUiMapIdByAreaId = function(_, area) if area == 17 then return 1413 end end, GetDungeonLocation = noop},
}
QuestieLoader = {_modules = mods}
function QuestieLoader:ImportModule(name)
    mods[name] = mods[name] or {private = {}}
    return mods[name]
end
QuestieLoader.CreateModule = QuestieLoader.ImportModule
EventRegistry = {RegisterCallback = noop}
for _, path in ipairs({"Quest/QuestieQuest", "Quest/QuestieQuestPrivates", "FramePool/QuestieFrame",
    "FramePool/QuestieFramePool", "Map/QuestieMap", "Map/QuestieMapUtils", "Map/QuestMapHover",
    "Network/CommsVisibility", "Network/QuestiePartyObjectives"}) do
    dofile(QuestieModules .. "/" .. path .. ".lua")
end

local log = {title = quest.name, ready = false, objectives = {}}
for i, kind in ipairs({"monster", "monster", "item", "item"}) do
    log.objectives[i] = {kind = kind, label = quest.ObjectiveData[i].Text, have = 0, need = 2, done = false}
end
ns = {active = true, ready = true, settings = {enabled = true, partyPins = true}, members = {
    {key = "You", name = "You", unit = "player", online = true, status = "live", complete = true, quests = {}},
    {key = "Kai", name = "Kai", unit = "party1", online = true, status = "live", complete = true, quests = {[111] = log}},
}}
for _, file in ipairs({"QuestieAdapter", "Goals", "PartyFocus", "PartyPins"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local function update()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter, "shared")
    ns.PartyPins:Refresh()
    for _ = 1, 12 do
        advance(.5)
        ns.PartyPins:Tick(now)
    end
    assert(not ns.PartyPins.lastError, ns.PartyPins.lastError)
end

local map = mods.QuestieMap
local function refresh()
    update()
    local frames = map:GetFramesForQuest(quest.Id)
    for _, pin in pairs(frames) do
        assert(registered[pin] == Questie and pin._loaded and not pin.data.ObjectiveData.QuestieTogether)
    end
    for _, pin in ipairs(ns.PartyPins:Frames(quest.Id)) do
        assert(registered[pin] == ns.PartyPins and not frames[pin:GetName()])
        assert(pin.texture.a > 0, "A private objective texture is transparent")
        frames[pin:GetName()] = pin
    end
    for pin, owner in pairs(registered) do
        if owner == ns.PartyPins then assert(frames[pin:GetName()] == pin, "Orphaned private pin") end
    end
    return frames
end

-- Questie snapshots a quest's frame references, unloads 30 per tick and
-- assumes each pending frame still belongs to that quest. In alpha.29 QT
-- could release such a frame from the shared pool during the yield. Questie
-- could then reuse it for an unrelated quest, losing it as the unload resumed.
local function nativePair(id)
    local data = {Id = id, QuestData = {Id = id}, ObjectiveIndex = 10, Type = "monster",
        Icon = 1, GetIconScale = function() return 1 end, IconScale = 1, ObjectiveData = {AlreadySpawned = {}}}
    return map:DrawWorldIcon(data, 17, 5, 10)
end
local function unload(id)
    return coroutine.create(function() map:UnloadQuestFrames(id) end)
end
local function finish(thread)
    while coroutine.status(thread) ~= "dead" do assert(coroutine.resume(thread)) end
end
local function checkConcurrentUnload()
    manyPoints = true -- more than one batch of QT frames, regardless of pairs() order
    for _ = 1, 44 do nativePair(quest.Id) end
    update()
    local count = 0
    for pin in pairs(registered) do
        if pin.data.ObjectiveData.QuestieTogether then count = count + 1 end
    end
    assert(count > 30, "Need enough party pins to reproduce the yield")
    local thread = unload(quest.Id)
    assert(coroutine.resume(thread))
    assert(coroutine.status(thread) == "suspended")
    ns.settings.partyPins = false
    ns.PartyPins:Refresh()
    local replacements = {}
    for _ = 1, count / 2 do
        local world, mini = nativePair(222)
        replacements[world], replacements[mini] = world.data, mini.data
    end
    finish(thread)
    local intact = map:GetFramesForQuest(222)
    for pin, data in pairs(replacements) do
        assert(intact[pin:GetName()] == pin and pin.data == data and registered[pin] == Questie,
            "Removing QT pins during Questie's redraw lost a native icon on an unrelated quest")
    end
    finish(unload(222))
    assert(not next(registered))
    ns.settings.partyPins, manyPoints = true, nil
end
checkConcurrentUnload()

local profile = Questie.db.profile
local iconAtIndex = {1, 1, 2, 4}
local function imageFor(index) return themes[profile.iconTheme][iconAtIndex[index]] end
local objectiveAtX = {[10] = 1, [20] = 2, [30] = 2, [40] = 3, [50] = 4}
-- Exercise the installed Questie map coroutine with native and private
-- icons in the same active HBD set. The badge must only affect the world map.
local function checkMinis(frames)
    local found, distance = {}, 0
    hbd.activeMinimapPins = {}
    mods.HBD.GetPlayerWorldPosition = function() return distance, 0 end
    for _, pin in pairs(frames) do
        if not profile.enableMapIcons then assert(pin.miniMapIcon and not pin.minimapTwin) end
        if pin.miniMapIcon then
            assert(not found[pin.x] and objectiveAtX[pin.x] == pin.data.ObjectiveIndex)
            found[pin.x] = true
            hbd.activeMinimapPins[pin] = {distanceFromMinimapCenter = .5}
            assert(not pin.hidden and pin:GetWidth() == 14 and pin:GetHeight() == 14)
            pin:Show()
        end
    end
    for x in pairs(objectiveAtX) do assert(found[x], "Missing minimap pin at " .. x) end
    local tick = coroutine.wrap(map.ProcessShownMinimapIcons)
    for _, step in ipairs({{350, 0}, {250, .5}, {50, 1}}) do
        distance = step[1]
        tick()
        for pin in pairs(hbd.activeMinimapPins) do
            assert(not pin.questLogHovered and not pin.glowTexture:IsShown() and pin.alpha == .5)
            assert(pin.texture.image == imageFor(pin.data.ObjectiveIndex))
            assert(math.abs(pin.texture.a - step[2]) < .01, "Incorrect minimap fade")
        end
    end
    hbd.activeMinimapPins = {}
end

local function check(frames)
    local found, locations = {}, {}
    for _, pin in pairs(frames) do
        local data = pin.data
        local index = data.ObjectiveIndex
        assert(data.Id == quest.Id and data.ObjectiveData.IsPartyObjective and data.ObjectiveData.Description)
        assert(not pin.hidden and pin.alpha == .5)
        assert(pin.texture.image == imageFor(index))
        if not pin.miniMapIcon then
            assert(pin.minimapTwin.miniMapIcon and pin.minimapTwin.data == data)
            assert(frames[pin.minimapTwin:GetName()] == pin.minimapTwin)
            -- Either NPC can grant credit for the second objective.
            assert(objectiveAtX[pin.x] == index and pin.y == 55)
            assert(not locations[pin.x], "Duplicate objective pin")
            locations[pin.x] = true
            found[index] = true
        end
    end
    for index = 1, 4 do assert(found[index], "Missing party pin for objective " .. index) end
    -- The simulated map is open at these coordinates. Both native and
    -- supplemental frames are registered but HBD has no real canvas.
    for _, pin in pairs(frames) do
        if not pin.miniMapIcon then pin:SetPoint("CENTER", worldMap) end
        pin:Show()
    end
    local goals = ns.PartyPins:Goals(ns.byID[quest.Id])
    local icons = ns.PartyPins:WorldIcons(quest.Id, 1413, goals)
    ns.PartyFocus:MapHighlight(quest.Id, 1413, goals)
    checkMinis(frames)
    for pin, data in pairs(icons) do
        assert(not pin.miniMapIcon and locations[pin.x] and pin.data == data)
        locations[pin.x] = nil
        local image, twin = imageFor(data.ObjectiveIndex), pin.minimapTwin
        for _, zoom in ipairs({2, .5, 1}) do
            map.utils.RescaleIcon(pin, zoom)
            assert(pin.questLogHovered and pin.glowTexture:IsShown())
            assert(pin.point == "CENTER" and pin.target == worldMap)
            assert(pin.texture.point == "CENTER" and pin.texture.target == pin)
            assert(math.abs(pin.glowTexture:GetWidth() - pin:GetWidth() * 1.8) < .001)
            assert(pin.texture.image == image and twin.texture.image == image and not twin.questLogHovered)
        end
        pin:Hide()
        pin.scripts.OnHide(pin)
        assert(not pin.glowTexture:IsShown() and not ns.PartyPins:WorldIcons(quest.Id, 1413, goals)[pin])
        pin:Show()
        pin.scripts.OnShow(pin)
        assert(pin.glowTexture:IsShown())
    end
    assert(not next(locations), "Missed a visible world icon")
    ns.PartyFocus:MapHighlight(nil)
    for pin, data in pairs(icons) do
        assert(not pin.questLogHovered and not pin.glowTexture:IsShown() and pin.texture.fill == pin)
        assert(pin.texture.image == imageFor(data.ObjectiveIndex) and not pin.minimapTwin.questLogHovered)
    end
    local hover = mods.QuestMapHover
    hover.HighlightQuest(quest.Id, hover.SOURCE_TRACKER)
    advance(0)
    for pin in pairs(icons) do assert(pin.questLogHovered) end
    hover.ClearQuest(hover.SOURCE_TRACKER)
    advance(0)
    for pin in pairs(icons) do assert(not pin.questLogHovered) end
end

-- The ally is reporting through QT alone. Questie's network tables stay empty.
check(refresh())
check(refresh())
assert(not next(map:GetFramesForQuest(quest.Id)), "QT inserted a pin in Questie's native registry")
assert(not next(mods.QuestieComms.remoteQuestLogs))

-- World map addons can raise Questie's whole icon layer. Supplements
-- should remain one level below a personal objective at the same spot.
map.SetWorldMapIconBaseFrameLevel(2200)
for pin in pairs(registered) do
    assert(pin.level == (pin.miniMapIcon and 2019 or 2203))
end
map.SetWorldMapIconBaseFrameLevel(nil)

-- The same QT switch cuts both layers. WoW can independently request
-- badges while Questie's own source builders supply the coordinates.
do
    local poi = "1"
    function GetCVar(key) assert(key == "questPOI"); return poi end
    function widget:SetParent(parent) self.parent = parent end
    function widget:GetParent() return self.parent end
    function widget:SetScale(scale) self.scale = scale end
    local canvas = CreateFrame()
    canvas:SetSize(1000, 600)
    canvas:SetFrameLevel(2000)
    WorldMapFrame = {IsShown = yes, GetMapID = worldMap.GetMapID, GetCanvas = function() return canvas end}
    assert(loadfile("BlizzardPins.lua"))("QuestieTogether", ns)
    local function layers(wow, theme, master, expectQuestie, expectBlizzard)
        poi, profile.iconTheme, ns.settings.partyPins = wow, theme, master
        Questie.usedIcons = themes[theme] or themes.questie
        local frames = refresh()
        if expectQuestie then check(frames) else assert(not next(frames)) end
        ns.BlizzardPins:Refresh()
        advance(1)
        assert(not ns.BlizzardPins.lastError, ns.BlizzardPins.lastError)
        assert(ns.BlizzardPins:MapForQuest(quest.Id) == (expectBlizzard and 1413 or nil))
        local text = ns.BlizzardPins:Status()
        if expectBlizzard then assert(text:find("1 added by QT"), text)
        else assert(not text:find("1 added by QT"), text) end
        assert(not next(map:GetFramesForQuest(quest.Id)))
    end
    layers("1", "questie", true, true, true)
    layers("0", "pfquest", true, true, false)
    layers("0", "blizzard", true, false, false)
    layers("1", "blizzard", true, false, true)
    layers("1", "custom", true, true, true)
    layers("1", "custom", false, false, false)
    layers("0", "questie", true, true, false)
    WorldMapFrame, GetCVar = nil, nil
end
profile.enableMiniMapIcons = false
local only = refresh()
assert(next(only))
for _, pin in pairs(only) do assert(not pin.miniMapIcon and not pin.minimapTwin) end
profile.enableMapIcons = false
for _, theme in ipairs({"pfquest", "custom", "questie"}) do
    profile.iconTheme, Questie.usedIcons = theme, themes[theme]
    profile.enableMiniMapIcons = true
    checkMinis(refresh())
    profile.enableMiniMapIcons = false
    assert(not next(refresh()) and not next(registered), "QT pins survived disabled icons")
end
profile.enableMapIcons, profile.enableMiniMapIcons = true, true
check(refresh())

-- Questie's own packet arrives late. Its native renderer draws the single
-- target and loot icons. A killcredit row can still be missing (no Id).
mods.QuestieComms.remoteQuestLogs[quest.Id] = {Kai = {
    {type = "m", id = 11}, {type = "m", id = 99}, {type = "i", id = 41}, {type = "i", id = 42},
}}
mods.QuestiePartyObjectives:Update()
local native = {}
for _, pin in pairs(mods.QuestieMap:GetFramesForQuest(quest.Id)) do
    if not pin.data.ObjectiveData.QuestieTogether then native[pin] = pin.data end
end
assert(next(native), "Questie did not populate its party icons")
check(refresh())

-- The same Questie button factory serves QT's private objectives and
-- Questie's normal pins. Only a world icon can claim a canvas click.
do
    local target, click, normal, party
    local previous = C_QuestLog
    WorldMapFrame = {IsShown = yes, AddCanvasClickHandler = function(_, fn) click = fn end}
    C_QuestLog = {IsOnQuest = yes}
    function GetMouseFoci() return {target} end
    function QuestMapLogTitleButton_CreateContextMenu(q) normal = q.questID end
    function ns:Open(id) party = id end
    assert(loadfile("MapMenus.lua"))("QuestieTogether", ns)
    ns.MapMenus:Connect()
    local regular, extra = 0, 0
    for frame, owner in pairs(registered) do
        if frame.data.Id == quest.Id then
            local visible = frame.shown
            frame:Show()
            target, normal, party = frame, nil, nil
            local handled = click(WorldMapFrame, "RightButton")
            assert(not ns.MapMenus.lastError, ns.MapMenus.lastError)
            if frame.miniMapIcon then
                assert(not handled and not normal and not party)
            elseif owner == Questie then
                assert(handled and normal == quest.Id and not party)
                regular = regular + 1
            else
                assert(handled and party == quest.Id and not normal)
                extra = extra + 1
            end
            frame.shown = visible
        end
    end
    assert(regular > 0 and extra > 0)
    WorldMapFrame, C_QuestLog, GetMouseFoci = nil, previous, nil
    QuestMapLogTitleButton_CreateContextMenu, ns.Open = nil, nil
end

-- Toggle only the QT extension in a mixed quest. Every existing native
-- frame, including Questie's own party icons, must keep its registration.
ns.settings.partyPins = false
local remaining = refresh()
for pin, data in pairs(native) do
    assert(remaining[pin:GetName()] == pin and pin.data == data and not pin.hidden,
        "Disabling QT changed a native Questie pin")
end
for _, pin in pairs(remaining) do assert(native[pin], "QT left a private supplement behind") end
ns.settings.partyPins = true
check(refresh())

-- If Kai stops tracking this quest, Questie drops the native pins. Their QT
-- report still supplies the objectives without a change to any counters.
mods.CommsVisibility.remoteQuestVisibility.Kai = {[111] = false}
mods.QuestiePartyObjectives:Update()
local restored = refresh()
check(restored)
for _, pin in pairs(restored) do assert(pin.data.ObjectiveData.QuestieTogether) end
mods.QuestieComms.remoteQuestLogs[quest.Id] = nil
ns.members[2].quests = {}
mods.QuestiePartyObjectives:Clear()
assert(not next(refresh()), "Party pins survived abandonment")
assert(not next(registered), "A pin survived in the HBD registry")
assert(not next(mods.QuestieComms.remoteQuestLogs) and not next(quest.Objectives or {}))
print("Questie party spawn sources, private map and minimap pins, concurrent redraw and cleanup passed")
