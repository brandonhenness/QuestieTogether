-- Exercise Questie's actual sort, item-column check, draw and collapse
-- handlers with simulated frame methods and a small Forever quest log.
local function noop() end
local function zero() return 0 end
local combat = false
function InCombatLockdown() return combat end
function IsShiftKeyDown() return false end
function GetQuestLogSpecialItemInfo(index) if index == 2 then return "item:77" end end
function hooksecurefunc(owner, key, after)
    local original = assert(owner[key])
    owner[key] = function(...)
        local result = {original(...)}
        after(...)
        return unpack(result)
    end
end

local lines, quests, item, column = {}, {}
local char = {collapsedZones = {}, collapsedQuests = {}, minAllQuestsInZone = {}, AutoUntrackedQuests = {[5] = true}}
Questie = {Debug = noop, db = {char = char, profile = {trackerZoneSort = "alphabetical", trackerQuestSort = "level",
    autoTrackQuests = true, trackerQuestPadding = 2, trackerShowQuestLevel = true, showQuestIDs = {}}}}
local mods = {
    TrackerUtils = {}, TrackerBaseFrame = {}, QuestieTracker = {}, TrackerLinePool = {},
    QuestieCompat = {GetItemCount = function() return 1 end, GetQuestLogIndexByID = function(id) return id end},
    QuestieCombatQueue = {Queue = function(_, f) f() end},
    TrackerQuestTimers = {UpdateAndGetRemainingTime = noop},
    TrackerLayout = {GetBaseFrame = noop, GetBaseFrameWidth = function() return 310 end,
        TrackLineWidth = noop, UpdateLineWidth = noop, UpdateWidth = noop,
        GetMargins = function() return {left = 10, right = 5, quest = 48, objective = 60, buttonSize = 12,
            playButtonRight = 20, playButtonSize = 14, itemButtonSize = 12, itemButtonLeft = 30} end},
    TrackerData = {GetQuests = function() return quests end, GetObjectiveText = function() return "0/5" end,
        GetColoredQuestName = function(q, level) assert(level) return "[" .. q.level .. "] Test" end},
}
QuestieLoader = {_modules = mods}
function QuestieLoader:ImportModule(name)
    mods[name] = mods[name] or {}
    return mods[name]
end
QuestieLoader.CreateModule = QuestieLoader.ImportModule
for _, file in ipairs({"Sorter/QuestSort", "Sorter/ZoneSort", "Sorter/Sorter", "LinePool/ExpandZoneButton",
    "LinePool/LineBuilder", "Sections/QuestSection", "TrackerUtils"}) do
    dofile(QuestieModules .. "/Tracker/" .. file .. ".lua")
end

local widget = {SetPoint = noop, ClearAllPoints = noop, EnableMouse = noop, RegisterForDrag = noop, RegisterEvent = noop,
    RegisterForClicks = noop, SetSize = noop, SetPlayButton = noop}
widget.__index = widget
function CreateFrame() return setmetatable({height = 12}, widget) end
function widget:SetScript(k, f) self[k] = f end
function widget:GetPoint() return "TOPLEFT", nil, "TOPLEFT", 0, 0 end
function widget:SetWidth(w) self.width = w end
function widget:GetWidth() return self.width end
function widget:SetHeight(h) self.height = h end
function widget:GetHeight() return self.height end
function widget:SetText(t) self.text = t end
function widget:GetUnboundedStringWidth() return #self.text * 6 end
function widget:SetMode(m) self.mode = m end
function widget:SetZone(k) self.expandZone.zoneId = k end
function widget:SetOnClick(mode) self.clickMode = mode end
function widget:SetQuest(q) self.Quest = q end
function widget:SetObjective(o) self.Objective = o end
function widget:SetItem(id, questId) self.id, self.questId = id, questId return true end
function widget:SetParent(frame) self.parent = frame end
function widget:Show() self.shown = true end
function widget:Hide() self.shown = false end
local pool = mods.TrackerLinePool
function pool.GetHighestIndex() return #lines end
function pool.GetLine(i) return lines[i] end
function pool.GetCurrentLine() return lines[#lines] end
function pool.GetNextItemButton() item = CreateFrame() return item end
function pool.GetNextLine()
    local f = CreateFrame()
    for _, k in ipairs({"label", "criteriaMark", "playButton", "expandQuest", "questFocus"}) do f[k] = CreateFrame() end
    f.expandZone = mods.ExpandZoneButton.New(#lines + 1, f, noop, noop)
    lines[#lines + 1] = f
    return f
end

local ns = {active = true, preview = false, settings = {partySection = true}, rows = {}, byID = {}}
for _, file in ipairs({"QuestieAdapter", "PartyFocus", "QuestieRows"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
for id, zone in ipairs({"Arathi", "Arathi", "Riverglades", "Riverglades", "Riverglades"}) do
    quests[id] = {Id = id, level = 30 + id, zoneName = zone, Objectives = {{Index = 1}}, ObjectiveData = {}, IsComplete = zero}
    local row = {id = id, mine = true, shared = id == 2 or id >= 4, rank = 2}
    ns.rows[id], ns.byID[id] = row, row
end
function mods.QuestieTracker:Update()
    lines, item = {}, nil
    local ids, details = mods.TrackerUtils:GetSortedQuestIds()
    column = mods.QuestSection.HasVisibleQuestItems(ids, details)
    mods.QuestSection.Draw(ids, details)
end
-- Questie 12.22 queues zone button redraws. As with the combat queue
-- above, run the update immediately so the checks see the redrawn rows.
function mods.QuestieTracker.QueueUpdate()
    mods.QuestieTracker:Update()
end
local function check(expected)
    assert(not ns.QuestieRows.lastError, ns.QuestieRows.lastError)
    local visible = {}
    for _, line in ipairs(lines) do
        if line.mode == "zone" then
            visible[#visible + 1] = line.expandZone.zoneId
        elseif line.mode == "quest" then
            assert(line.clickMode == "quest" and line.Quest == quests[line.Quest.Id])
            assert(line.questFocus.Quest == line.Quest or line.questFocus.questId == line.Quest.Id)
            visible[#visible + 1] = line.Quest.Id
        end
    end
    assert(table.concat(visible, ",") == expected, table.concat(visible, ","))
end

mods.QuestieTracker:Update()
check("Arathi,1,2,Riverglades,3,4")
ns.QuestieRows:Group(ns.rows)
check("0,2,4,Arathi,1,Riverglades,3")
local header, first = ns.QuestieRows:PartyHeader()
assert(header == lines[1] and header.label.text:find("Party quests") and first == lines[2])
assert(column and item.shown and item.parent == first and item.questId == 2 and item.id == 77)
assert(first.label.text == "[32] Test" and lines[3].Objective == quests[2].Objectives[1] and lines[4].expandQuest.shown)
header.expandZone:OnMouseUp("LeftButton")
check("0,Arathi,1,Riverglades,3")
assert(not column and not item and lines[1].label.text:find("Party quests +", 1, true))
lines[1].expandZone:OnMouseUp("LeftButton")
ns.byID[4].missedCredit = true
ns.QuestieRows:Group(ns.rows)
check("0,4,2,Arathi,1,Riverglades,3")
-- A retained personal chain comes after both active shared quests,
-- regardless of its lower quest level and earlier alphabetical zone.
ns.byID[1].retained, ns.byID[1].rank = true, 4
ns.QuestieRows:Group(ns.rows)
check("0,4,2,1,Riverglades,3")
lines[1].expandZone:OnMouseUp("LeftButton")
check("0,Riverglades,3")
lines[1].expandZone:OnMouseUp("LeftButton")
check("0,4,2,1,Riverglades,3")
ns.byID[1].retained, ns.byID[1].rank = nil, 5
ns.QuestieRows:Group(ns.rows)
check("0,4,2,Arathi,1,Riverglades,3")
-- Only this character has quest 1. Entering its area moves the native
-- row into Party quests once, and leaving restores its original heading.
ns.byID[1].localQuest = true
ns.QuestieRows:Group(ns.rows)
check("0,4,2,1,Riverglades,3")
assert(not ns.byID[1].shared and quests[1].zoneName == "Arathi")
ns.byID[1].localQuest = false
ns.QuestieRows:Group(ns.rows)
check("0,4,2,Arathi,1,Riverglades,3")
-- The sorted list now takes precedence over legacy priorities. A peer or
-- personal row moving around shared IDs doesn't change the host order.
for i, row in ipairs(ns.rows) do row.order = i end
ns.QuestieRows:Group(ns.rows)
check("0,2,4,Arathi,1,Riverglades,3")
local stable = lines
local function ordered(ids)
    local rows = {}
    for i, id in ipairs(ids) do
        rows[i] = ns.byID[id]
        rows[i].order = i
    end
    ns.QuestieRows:Group(rows)
end
ordered({2, 4, 1, 3, 5})
assert(stable == lines, "Index changes alone should not redraw Questie")
combat = true
ordered({4, 2, 1, 3, 5})
assert(stable == lines and item.parent == lines[2])
combat = false
ordered({4, 2, 1, 3, 5})
check("0,4,2,Arathi,1,Riverglades,3")
assert(stable ~= lines and item.questId == 2 and item.parent.Quest.Id == 2)
ns.QuestieRows:Group(nil)
check("Arathi,1,2,Riverglades,3,4")
assert(not ns.QuestieRows:PartyHeader() and quests[2].zoneName == "Arathi" and quests[4].zoneName == "Riverglades")

-- The same completed/zone/watch checks run in Questie's sort and draw.
-- Use a real Silverpine quest with both players still at zero.
for _, file in ipairs({"Goals", "PartyLocation", "Tracker"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
mods.QuestiePlayer.GetCurrentZoneId = function() return 130 end
mods.TrackerData.GetQuest = function(id) return quests[id] end
mods.QuestieTracker.IsTrackedByQuestie = function(id) return not char.AutoUntrackedQuests[id] end
quests = {[442] = {Id = 442, level = 24, zoneName = "Silverpine Forest", zoneOrSort = 130,
    Objectives = {{Index = 1}}, ObjectiveData = {}, IsComplete = zero}}
local q = {title = "Assault on Fenris Isle", header = "Silverpine Forest",
    objectives = {{kind = "item", label = "Thule's Head", have = 0, need = 1}}}
local members = {{unit = "player", key = "Me", status = "live", quests = {[442] = q}},
    {unit = "party1", key = "Ally", status = "live", quests = {[442] = q}}}
ns.settings.localPartyQuests, Questie.db.profile.trackerShowOnlyCurrentZoneQuests = true, true
ns.rows, ns.byID = ns.Goals.Build(members, ns.Adapter, "shared")
ns.PartyLocation:Apply(ns.rows)
local fenris = ns.byID[442]
assert(ns.PartyLocation.zone == 130 and not fenris.outOfArea and fenris.main.count == "0/2")
ns.QuestieRows:Group(ns.rows)
check("0,442")
assert(not ns.Tracker:Exclusion(fenris))
char.AutoUntrackedQuests[442] = true
mods.QuestieTracker:Update()
check("")
assert(ns.Tracker:Exclusion(fenris) == "Untracked in Questie")
char.AutoUntrackedQuests[442] = nil
-- Membership has not changed. A normal QT refresh must notice when the
-- host now allows a previously filtered quest, without requiring a relog.
ns.QuestieRows:Group(ns.rows)
check("0,442")
assert(not ns.Tracker:Exclusion(fenris))
local before = lines
ns.QuestieRows:Group(ns.rows)
assert(before == lines, "Already grouped quests triggered another full layout")
local late = quests[442]
quests[442] = nil
quests[1] = {Id = 1, level = 23, zoneOrSort = 130, zoneName = "Silverpine Forest",
    Objectives = {{Index = 1}}, ObjectiveData = {}, IsComplete = zero}
mods.QuestieTracker:Update()
check("Silverpine Forest,1")
quests[442] = late
ns.QuestieRows:Group(ns.rows)
check("0,442,Silverpine Forest,1")

-- The entrance can report only a continent and "The Wailing Caverns"
-- while Questie knows the dungeon as "Wailing Caverns". Only QT's local
-- filter is enabled. No watches or log entries change across the portal.
do
    local savedQuests, savedZones, savedPlayer = quests, mods.ZoneDB, mods.QuestiePlayer
    local savedEnum, savedLib = Enum, mods.LibQuestieDB
    local savedMap, savedSubzone, savedInside, savedInstance = C_Map, GetSubZoneText, IsInInstance, GetInstanceInfo
    local savedZone, savedMinimap, savedIndoors = GetRealZoneText, GetMinimapZoneText, IsIndoors
    local profile = Questie.db.profile
    local savedFilter = profile.trackerShowOnlyCurrentZoneQuests
    profile.trackerShowOnlyCurrentZoneQuests = false
    local cave, inside = "Wailing Caverns", false
    local zone, map, real, subzone, indoors = 10073, 1414, "The Wailing Caverns", "Cavern of Mists", true
    local names = {[17] = "The Barrens", [718] = cave, [10073] = "Kalimdor"}
    mods.QuestiePlayer = {private = {}}
    mods.ZoneDB = {
        zoneIDs = {KALIMDOR = 10073, WAILING_CAVERNS = 718, WAILING_CAVERNS_ENTRANCE = 6511},
        instanceIdToAreaId = {[43] = 718},
        GetAreaIdByUiMapId = function(_, id) return ({[1414] = 10073, [1413] = 17, [279] = 718})[id] end,
        GetAreaIdByName = function(_, name)
            for id, value in pairs(names) do if name == value then return id end end
        end,
        GetLocalizedDungeonName = function(_, id) if id == 718 then return cave end end,
        IsDungeonZone = function(id) return id == 718 end,
    }
    dofile(QuestieModules .. "/QuestiePlayer.lua")
    Enum = {UIMapType = {Continent = 2, Zone = 3}}
    C_Map = {
        GetBestMapForUnit = function() return map end,
        GetMapInfo = function(id) return {name = names[zone], mapType = id == 1414 and 2 or 3} end,
        GetAreaInfo = function(id) return names[id] end,
    }
    function GetRealZoneText() return real end
    function GetSubZoneText() return subzone end
    function GetMinimapZoneText() return subzone end
    function IsIndoors() return indoors end
    function IsInInstance() return inside end
    function GetInstanceInfo()
        if inside then return cave, "party", 1, "Normal", 5, 0, false, 43 end
        return "Kalimdor", "none", 0, "", 0, 0, false, 1
    end
    local ids, log = {1486, 959, 962, 1491, 1487, 914}, {}
    quests = {}
    for i, id in ipairs(ids) do
        quests[id] = {Id = id, level = 16 + i, zoneName = cave, zoneOrSort = 718,
            Objectives = {{Index = 1}}, ObjectiveData = {}, IsComplete = zero}
        log[id] = {title = "Quest " .. id, header = cave, objectives = {{kind = "item", have = 0, need = 5}}}
    end
    -- Include both shared and personal quests in the same render.
    local party = {{unit = "player", key = "Me", status = "live", quests = log},
        {unit = "party1", key = "Ally", status = "live", complete = true,
            quests = {[1486] = log[1486], [959] = log[959], [962] = log[962]}}}
    local function visit(grouped)
        assert(mods.QuestiePlayer:GetCurrentZoneId() == zone)
        local rows = ns.Goals.Build(party, ns.Adapter, "shared")
        ns.PartyLocation:Apply(rows)
        assert(not ns.PartyLocation.lastError, ns.PartyLocation.lastError)
        for _, row in ipairs(rows) do
            assert(row.localQuest == inside, "Entrance visibility must not grant local auto-share eligibility")
        end
        ns.QuestieRows:Group(rows)
        check((grouped and "0" or cave) .. "," .. table.concat(ids, ","))
        local partyHeader = ns.QuestieRows:PartyHeader()
        assert((partyHeader ~= nil) == grouped)
        if grouped then assert(partyHeader.label.text:find("Party quests", 1, true)) end
    end
    visit(true)
    zone, map, real, subzone, indoors = 17, 1413, "The Barrens", "Lushwater Oasis", false
    visit(false)
    subzone, indoors = cave, true
    visit(true)
    subzone, indoors = "Lushwater Oasis", false
    visit(false)
    inside = true
    visit(true)
    profile.trackerShowOnlyCurrentZoneQuests = savedFilter
    C_Map, GetSubZoneText, IsInInstance, GetInstanceInfo = savedMap, savedSubzone, savedInside, savedInstance
    GetRealZoneText, GetMinimapZoneText, IsIndoors = savedZone, savedMinimap, savedIndoors
    quests, mods.ZoneDB, mods.QuestiePlayer = savedQuests, savedZones, savedPlayer
    Enum, mods.LibQuestieDB = savedEnum, savedLib
end

-- Walk from a shared objective to Wenikee's tent. Exercise the entire
-- decision through Questie's own completed-quest visibility and renderer.
for _, file in ipairs({"Eligibility", "Priority"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local x = 400
function GetTime() return 0 end
function Questie:Colorize(text) return text end
setmetatable(mods.l10n, {__call = function(_, text) return text end})
Questie.db.profile.trackerShowCompleteQuests = true
mods.QuestiePlayer.GetCurrentZoneId = function() return 17 end
mods.ZoneDB.GetUiMapIdByAreaId = function(_, zone) if zone == 17 then return 1413 end end
mods.HBD = {
    GetPlayerWorldPosition = function() return x, 111.7, 1 end,
    GetWorldCoordinatesFromZone = function(_, a, b, map)
        assert(map == 1413)
        return a * 1000, b * 1000, 1
    end,
}
mods.QuestieDB.GetNPC = function(_, npc)
    if npc == 9316 then return {friendly = true, spawns = {[17] = {{49.05, 11.17}}}} end
end
quests = {
    [3921] = {Id = 3921, level = 14, zoneName = "The Barrens", zoneOrSort = 17,
        IsComplete = function() return 1 end, Objectives = {}, ObjectiveData = {}, enrichment = {
            Finisher = {NPC = {9316}}, sourceItemId = 11142, ObjectiveData = {}}},
    [13] = {Id = 13, level = 16, zoneName = "The Barrens", zoneOrSort = 17, IsComplete = zero,
        ObjectiveData = {}, Objectives = {{Index = 1, Coordinates = {[17] = {{40, 11.17}}}}}},
}
local shared = {title = "Shared objective", header = "The Barrens", objectives = {{kind = "item", have = 0, need = 1}}}
members[1].quests = {[3921] = {title = "Wenikee Boltbucket", ready = true, objectives = {}}, [13] = shared}
members[2].quests = {[13] = shared}
ns.members, ns.settings.nearby = members, true
ns.rows, ns.byID = ns.Goals.Build(members, ns.Adapter, "shared")
ns.PartyLocation:Apply(ns.rows)
ns.Priority:Apply(ns.rows)
ns.QuestieRows:Group(ns.rows)
check("0,13,3921")
x = 490
assert(ns.Priority:Tick(3) and ns.byID[3921].band == 0 and ns.byID[3921].action == "turnin")
ns.QuestieRows:Group(ns.rows)
check("0,3921,13")
x = 400
assert(ns.Priority:Tick(6))
ns.QuestieRows:Group(ns.rows)
check("0,13,3921")

-- Exercise the actual three-dot button, eligibility checks, public focus
-- API and independent pushpin. Only the latter changes party order.
Questie.API = {isReady = true}
local profile = Questie.db.profile
profile.trackerFontSizeQuest, profile.trackerShowQuestFocusButtons = 12, true
profile.trackerFollowSuperTracking = false
char.TrackerHiddenQuests = {[13] = true}
local objective = {Index = 1, spawnList = {{Spawns = quests[13].Objectives[1].Coordinates}}}
quests[13].Objectives[1].enrichment = objective
quests[13].enrichment = {Id = 13, Objectives = {objective}, HideIcons = true}
quests[3921].enrichment.Id, quests[3921].enrichment.Objectives = 3921, {}
function mods.ActiveQuests.Iterate() return pairs(quests) end
function mods.QuestieDB.GetQuest(id) return quests[id].enrichment end
mods.TrackerData.RefreshQuest = mods.TrackerData.GetQuest
for _, file in ipairs({"TrackerMapEligibility", "TrackerSuperTrack", "LinePool/QuestFocusButton"}) do
    dofile(QuestieModules .. "/Tracker/" .. file .. ".lua")
end
dofile(QuestieModules .. "/../Public/FocusQuest.lua")
assert(loadfile("PinButton.lua"))("QuestieTogether", ns)
local margins = mods.TrackerLayout.GetMargins()
margins.left, margins.right, margins.buttonSize = 14, 30, 15
mods.TrackerLayout.GetMargins = function() return margins end
ns.PartyText, ns.CatchupText = noop, noop
widget.SetFrameLevel, widget.SetHighlightTexture = noop, noop
function widget:SetNormalTexture(texture) self.texture = texture end
function widget:IsShown() return self.shown end
function widget:CreateTexture()
    return {SetAllPoints = noop, SetTexture = noop, SetTexCoord = function(self, left) self.left = left end}
end
local newWidget = CreateFrame
function CreateFrame(kind, name, parent)
    local f = newWidget()
    if kind == "Button" and not name and parent and parent.label then
        parent.pinButton = f
        function f:SetPoint(point, anchor, relativePoint, dx)
            assert(point == "TOPLEFT" and anchor == parent.label and relativePoint == "TOPRIGHT" and dx >= 2)
        end
    end
    return f
end
local newLine = pool.GetNextLine
function pool.GetNextLine()
    local line = newLine()
    line.questFocus = mods.QuestFocusButton.New(#lines, line)
    return line
end
local tracked, refreshed, queued, restored = 0, 0, {}
C_Timer = {After = function(delay, fn)
    assert(delay == 0)
    queued[#queued + 1] = fn
end}
C_SuperTrack = {GetSuperTrackedQuestID = function() return tracked end}
function C_SuperTrack.SetSuperTrackedQuestID(id)
    assert(id ~= tracked, "redundant super tracking write")
    tracked = id
    C_Timer.After(0, function()
        mods.TrackerSuperTrack.OnSuperTrackingChanged()
        ns.PartyFocus:SuperChanged()
    end)
end
function mods.QuestieCompat.IsSuperTrackingSupported() return true end
function mods.QuestieCompat.GetSuperTrackedQuestID() if tracked ~= 0 then return tracked end end
mods.QuestieCompat.SetSuperTrackedQuestID = C_SuperTrack.SetSuperTrackedQuestID
function mods.QuestieCompat.ClearSuperTrackedQuest() C_SuperTrack.SetSuperTrackedQuestID(0) end
function mods.MapIconVisibility.ToggleQuestNotes(restore) restored = restore end
function ns:RequestRefresh()
    refreshed = refreshed + 1
    self.rows, self.byID = self.Goals.Build(members, self.Adapter, "shared", self.pins)
    self.PartyLocation:Apply(self.rows)
    self.Priority:Apply(self.rows)
    self.QuestieRows:Group(self.rows)
    self.QuestieRows:Refresh(self.byID)
    assert(not self.QuestieRows.lastError, self.QuestieRows.lastError)
end
local function button(id, pin)
    for _, line in ipairs(lines) do
        if line.mode == "quest" and line.Quest.Id == id then
            if pin then return assert(line.pinButton) end
            return line.questFocus
        end
    end
    error("missing tracker button for " .. id)
end
local function focused(id, firstPin, secondPin)
    local steps = 0
    while queued[1] do
        steps = steps + 1
        assert(steps < 10, "focus feedback loop")
        table.remove(queued, 1)()
    end
    assert(refreshed == 1 and ns.PartyFocus:FocusedID() == id)
    refreshed = 0
    assert(char.TrackerFocus == id and tracked == (id or 0) and restored == (id == nil))
    assert(char.TrackerHiddenQuests[13])
    assert(not not quests[13].enrichment.HideIcons == (id ~= 13))
    local textures = mods.QuestFocusButton.TEXTURES
    for key, q in pairs(quests) do
        assert(not not q.enrichment.FadeIcons == (id ~= nil and id ~= key))
        local state = key == 3921 and "complete" or "incomplete"
        assert(button(key).shown and button(key).texture == textures[state .. (id == key and "Focused" or "")])
        local pushpin = button(key, true)
        local pinned = firstPin == key or secondPin == key
        assert(ns.PartyFocus:IsPinned(key) == pinned)
        assert(pushpin.shown and pushpin.icon.left == (pinned and .5 or 0))
    end
    check(firstPin == 3921 and "0,3921,13" or "0,13,3921")
end
mods.QuestieTracker:Update()
C_SuperTrack.SetSuperTrackedQuestID(3921)
focused(3921)
local oldPin = button(3921, true)
oldPin:OnClick("LeftButton")
focused(3921, 3921)
assert(not oldPin.shown)
oldPin:OnClick("LeftButton") -- a retired title cannot toggle the new row
assert(ns.pins[3921] and refreshed == 0)
button(13, true):OnClick("LeftButton")
focused(3921, 13, 3921)
button(13):OnClick("LeftButton") -- Questie clears the old selection before setting this one.
focused(13, 13, 3921)
button(13):OnClick("LeftButton")
focused(nil, 13, 3921)
button(13, true):OnClick("LeftButton")
focused(nil, 3921)
ns.PartyFocus:SetFocus(ns.byID[3921], true)
focused(3921, 3921)
ns.PartyFocus:SetFocus(ns.byID[13], true)
focused(13, 3921)
button(3921, true):OnClick("LeftButton")
focused(13)
C_SuperTrack.SetSuperTrackedQuestID(0)
focused(nil)
button(3921):OnClick("LeftButton")
focused(3921)
ns.PartyFocus:SetFocus(ns.byID[3921], false)
focused(nil)
assert(profile.trackerFollowSuperTracking == false)
-- Questie's own listener may have already set the button before QT runs.
profile.trackerFollowSuperTracking = true
C_SuperTrack.SetSuperTrackedQuestID(3921)
focused(3921)
C_SuperTrack.SetSuperTrackedQuestID(0)
focused(nil)
assert(profile.trackerFollowSuperTracking == true)
ns.active = false
ns.QuestieRows:Hide()
assert(not button(3921, true).shown and not button(13, true).shown)
print("Questie native focus, map navigation, party pin order and icon restoration passed")
