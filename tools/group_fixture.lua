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
local function check(expected)
    assert(not ns.QuestieRows.lastError, ns.QuestieRows.lastError)
    local visible = {}
    for _, line in ipairs(lines) do
        if line.mode == "zone" then
            visible[#visible + 1] = line.expandZone.zoneId
        elseif line.mode == "quest" then
            assert(line.clickMode == "quest" and line.Quest == quests[line.Quest.Id] and line.questFocus.Quest == line.Quest)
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
