local combat, refreshes, opened, messages, pending = false, 0, {}, {}, {}
local preview = {id = 1, mine = true, title = "Preview"}
local first = {id = 7, title = "Kindling", players = {{state = "Not in log"}}}
local second = {id = 8, title = "Flames", players = {{state = "Not in log"}}}
local mine = {id = 9, title = "Personal focus", mine = true}
local ns = {preview = true, active = false, byID = {[1] = preview}}
Questie = {db = {char = {TrackerFocus = 9}, profile = {showPartyQuestObjectives = true}}}
local function noop() end
function InCombatLockdown() return combat end
C_Timer = {After = function(_, f) pending[#pending + 1] = f end}
local function drain()
    while #pending > 0 do table.remove(pending, 1)() end
end
function hooksecurefunc(owner, method, fn)
    local original = owner[method]
    owner[method] = function(...) original(...) fn(...) end
end

local function icon(id, area, minimap)
    local f = {data = {Id = id, ObjectiveData = {IsPartyObjective = true}},
        UiMapID = area + 100, AreaID = area, x = 44, y = 31, miniMapIcon = minimap, changes = 0}
    function f:SetHoverHighlight(enable)
        self.questLogHovered = enable or nil
        self.changes = self.changes + 1
    end
    return f
end
local nearby, twin, far = icon(7, 5), icon(7, 5, true), icon(7, 3)
local hidden, stale, unrelated, starter = icon(7, 1), icon(7, 2), icon(9, 3), icon(7, 4)
hidden.hidden, stale._needsUnload, starter.data.ObjectiveData = true, true, nil
local frames = {[7] = {nearby, twin, far, hidden, stale, unrelated, starter}, [8] = {}}
local map = {DrawWorldIcon = noop, GetFramesForQuest = function(_, id)
    assert(not ns.preview)
    return frames[id]
end}
local hovered, hoverSource
local hover = {}
function hover.ClearQuest(source)
    if source ~= hoverSource then return end
    for _, f in ipairs(hovered or {}) do f:SetHoverHighlight(false) end
    hovered, hoverSource = nil, nil
end
function hover.HighlightQuest(id, source)
    hover.ClearQuest(hoverSource)
    hovered, hoverSource = frames[id], source
    for _, f in ipairs(hovered or {}) do f:SetHoverHighlight(true) end
end
local modules = {
    QuestieMap = map, QuestMapHover = hover,
    QuestieCompat = {OpenWorldMap = function(id) opened[#opened + 1] = id return true end},
    DistanceUtils = {GetNearestSpawn = function(areas)
        if areas[5] then assert(#areas[5] == 1 and areas[3] and not areas[4]) end
        return {44, 31}, 5
    end},
}
function ns:Module(name) assert(not self.preview) return modules[name] end
function ns:Print(message) messages[#messages + 1] = message end
function ns:RequestRefresh() refreshes = refreshes + 1 end
assert(loadfile("PartyFocus.lua"))("QuestieTogether", ns)
local focus = ns.PartyFocus

-- Sample IDs can collide with real quests. They never touch the map.
focus:Toggle(preview)
focus:Refresh()
assert(focus:IsFocused(preview) and #opened == 0 and refreshes == 1)
focus:Toggle(preview)
assert(not focus:FocusedID())
focus:Toggle(preview)
ns.preview, ns.active, ns.byID = false, true, {[7] = first, [8] = second, [9] = mine}
focus:Refresh()
focus:Toggle(preview)
focus:Toggle(mine)
assert(not focus:FocusedID() and #opened == 0)

-- A teammate's badge pauses a prior personal selection. Never pass the
-- teammate ID to Questie or Blizzard, including when changing teammates.
local selected = 9
local writes, clears, invalid = 0, 0, 0
local function track(q)
    if q ~= 0 and q ~= 9 then invalid = invalid + 1 end
    writes, selected = writes + 1, q
    focus:SuperChanged()
end
C_SuperTrack = {GetSuperTrackedQuestID = function() return selected end, SetSuperTrackedQuestID = track}
Questie.API = {
    SetFocusQuest = function(q) Questie.db.char.TrackerFocus = q; track(q) end,
    ClearFocusQuest = function()
        clears = clears + 1
        if selected == Questie.db.char.TrackerFocus then track(0) end
        Questie.db.char.TrackerFocus = nil
    end,
}
ns.session = {}
ns.pins = {[9] = true, [7] = true}
selected = 0
assert(focus:MapTarget() == 9, "Lost a quest focused only in Questie's tracker")
selected = 9
local function pinsIntact()
    return focus:IsPinned(7) and focus:IsPinned(9) and not focus:IsPinned(8)
end
focus:Toggle(second, true)
assert(pinsIntact() and focus:IsFocused(second) and #opened == 0)
assert(clears == 1 and selected == 0 and not Questie.db.char.TrackerFocus)
focus:SuperChanged() -- the delayed native clear must not undo party focus
drain()
assert(pinsIntact() and focus:IsFocused(second))
focus:Toggle(first, true)
drain()
assert(focus:IsFocused(first) and clears == 1 and selected == 0)
focus:Toggle(first, true)
drain()
assert(pinsIntact() and focus:IsFocused(mine) and selected == 9 and Questie.db.char.TrackerFocus == 9)
focus:Toggle(mine, true)
drain()
assert(not focus:FocusedID() and selected == 0)
selected = 9
focus:SuperChanged()
ns.session = {}
drain()
assert(pinsIntact() and not focus:FocusedID(), "A previous roster's pending focus crossed the session boundary")
focus:Toggle(first, true)
assert(pinsIntact() and focus:IsFocused(first) and nearby.questLogHovered and #opened == 0 and selected == 0)
local before = writes
C_SuperTrack.IsSuperTrackingUserWaypoint = function() return true end
focus:Toggle(first)
assert(pinsIntact() and not nearby.questLogHovered and #opened == 0 and writes == before)
C_SuperTrack.IsSuperTrackingUserWaypoint = nil
drain()
-- The same old personal quest can be deliberately selected again.
track(9)
drain()
focus:Toggle(first, true)
drain()
assert(focus:IsFocused(first) and selected == 0)
track(9)
drain()
assert(focus:IsFocused(mine) and not nearby.questLogHovered)
assert(invalid == 0 and pinsIntact())
-- A native selection for a newly accepted quest can beat QT's log scan.
focus:Toggle(first, true)
drain()
selected = 123
focus:SuperChanged()
drain()
assert(selected == 123 and not focus:FocusedID() and not nearby.questLogHovered)
track(9)
drain()
focus:Toggle(mine, true)
drain()
Questie.db.char.TrackerFocus = 9
C_SuperTrack, Questie.API = nil, nil
-- Never light up a second quest if an old Questie build cannot release its focus.
focus:Toggle(first, true)
assert(not focus:FocusedID() and Questie.db.char.TrackerFocus == 9 and messages[1]:find("previous quest focus"))
Questie.db.char.TrackerFocus, nearby.changes, messages = nil, 0, {}

-- Journal focus glides to the nearest point at the user's current zoom.
local glides = 0
WorldMapFrame = {IsShown = function() return true end, GetMapID = function() return 105 end}
OpenMapAPI = {
    WorldFromMap = function(zone, x, y)
        if zone == 105 and x == .44 and y == .31 then return .4, .8 end
    end,
    ShowWorld = function(u, v, zoom)
        if u == .4 and v == .8 and zoom == nil then glides = glides + 1 end
        return true
    end,
}
focus:Toggle(first, "journal")
assert(focus:IsFocused(first) and glides == 1 and #opened == 0)
focus:Toggle(first, "journal")
OpenMapAPI = nil
focus:Toggle(first, "journal")
assert(focus:IsFocused(first) and #opened == 0, "Reopened the same zone in the map log")
focus:Toggle(first, "journal")
WorldMapFrame, nearby.changes = nil, 0

-- Opening chooses the nearest party objective's zone and highlights both
-- its world and minimap icons, leaving unrelated and hidden notes alone.
focus:Toggle(first)
assert(focus:FocusedID() == 7 and pinsIntact() and opened[1] == 105 and #messages == 0)
function ns:IsPriority(row) return row == second or row == first end
assert(focus:TrackerQuests({mine, first}, ns.byID)[1] == first)
assert(#focus:TrackerQuests({first, second}, ns.byID) == 1)
local extra = focus:TrackerQuests({second, first}, ns.byID)
assert(extra[1] == second and extra[2] == first)
first.outOfArea = true
extra = focus:TrackerQuests({first, second}, ns.byID)
assert(#extra == 1 and extra[1] == second and focus:IsFocused(first))
first.outOfArea = nil
-- No focus, catch-up rank, pin or simultaneous party session is required.
local previous = {id = 23, turnedIn = true, players = {{state = "Already turned in"}}}
local uncertain = {id = 24, players = {{state = "Unknown"}}}
local peers = {mine, second, previous, uncertain, first}
ns.settings = {partySection = true}
extra = focus:TrackerQuests(peers, ns.byID)
assert(#extra == 3 and extra[1] == second and extra[2] == previous and extra[3] == first)
previous.outOfArea = true
assert(#focus:TrackerQuests(peers, ns.byID) == 2)
ns.settings.partySection = false
extra = focus:TrackerQuests(peers, ns.byID)
assert(#extra == 1 and extra[1] == first, "Only the explicit map focus should survive")
assert(nearby.questLogHovered and far.questLogHovered and twin.questLogHovered)
assert(hidden.changes + stale.changes + unrelated.changes + starter.changes == 0)
focus:Refresh()
assert(nearby.changes == 1 and #opened == 1)
focus:Toggle(second)
assert(messages[1]:find("Flames") and focus:IsFocused(first) and pinsIntact())
Questie.db.profile.showPartyQuestObjectives = false
focus:Toggle(second)
assert(messages[2]:find("General"))
Questie.db.profile.showPartyQuestObjectives = true

-- Genuine tracker hover takes ownership. Its exit restores the glow if
-- selected, and unfocusing while hovering never dismisses Questie's glow.
local private = icon(7, 2)
private.data.ObjectiveData.QuestieTogether = true
ns.PartyPins = {Frames = function(_, id) return id == 7 and {private} or {} end}
focus:Refresh()
assert(private.questLogHovered)
hover.HighlightQuest(7)
hover.ClearQuest()
drain()
assert(nearby.questLogHovered and not unrelated.questLogHovered)
hover.HighlightQuest(7)
focus:Toggle(first)
assert(not focus:FocusedID() and nearby.questLogHovered)
assert(not private.questLogHovered)
ns.PartyPins = nil
hover.ClearQuest()
drain()
assert(not nearby.questLogHovered)
second.ready = true
focus:Toggle(second)
assert(focus:MapTarget() == 8 and #messages == 2, "Ready teammate quest has no remaining camp")
focus:Toggle(second)
assert(not focus:FocusedID())
second.ready = nil
focus:Toggle(first)
local replacement = icon(7, 6)
frames[7][1] = replacement
nearby.data = {Id = 22}
map:DrawWorldIcon(replacement.data)
map:DrawWorldIcon(replacement.data)
assert(#pending == 1)
drain()
assert(replacement.questLogHovered and nearby.questLogHovered)

-- Blocked map attempts keep the existing selection. Clearing a stale
-- session releases only icons still owned by that exact party objective.
frames[8][1] = icon(8, 8)
combat = true
focus:Toggle(second)
assert(messages[3]:find("combat") and focus:IsFocused(first))
combat = false
local open = modules.QuestieCompat.OpenWorldMap
modules.QuestieCompat.OpenWorldMap = function() return false end
focus:Toggle(second)
assert(messages[4]:find("could not") and focus:IsFocused(first))
modules.QuestieCompat.OpenWorldMap = open
focus:Toggle(second)
assert(focus:IsFocused(second) and not replacement.questLogHovered and frames[8][1].questLogHovered)
second.mine = true
focus:Refresh()
assert(not focus:FocusedID() and not frames[8][1].questLogHovered)
assert(#focus:TrackerQuests({second}, ns.byID) == 0)
focus:Toggle(first)
map:DrawWorldIcon(replacement.data)
ns.byID = {}
focus:Refresh()
drain()
assert(not focus:FocusedID() and not replacement.questLogHovered and not twin.questLogHovered)
assert(not Questie.db.char.TrackerFocus)

-- A preset can switch off WoW's badges. With only Questie's icon layer,
-- the log and tracker still light QT's extra world icons alongside its own.
assert(loadfile("PartyPins.lua"))("QuestieTogether", ns)
Questie.db.profile = {enabled = true, enableMapIcons = true, enableObjectives = true,
    showPartyQuestObjectives = true, iconTheme = "pfquest"}
ns.byID, ns.settings.partyPins, second.mine = {[7] = first, [8] = second}, true, false
local goal = {{kind = "item"}}
local native, extra, mini, other = icon(7, 5), icon(7, 5), icon(7, 5, true), icon(8, 6)
for _, f in ipairs({native, extra, mini, other}) do
    f.data.Type, f.data.ObjectiveIndex = "item", 1
end
extra.data.ObjectiveData.QuestieTogether, mini.data.ObjectiveData.QuestieTogether = true, true
frames = {[7] = {native}, [8] = {other}}
function ns.PartyPins:Frames(id) return id == 7 and {extra, mini} or {} end
function ns.PartyPins:Goals(row)
    assert(row == ns.byID[row.id])
    return goal
end
focus:Refresh()
hover.HighlightQuest(7, "Tracker")
drain()
assert(native.questLogHovered and extra.questLogHovered and not mini.questLogHovered)
hover.ClearQuest("MapQuestLog")
drain()
assert(extra.questLogHovered)
hover.ClearQuest("Tracker")
drain()
assert(not native.questLogHovered and not extra.questLogHovered)

-- A real hover can precede the badge or take over while it's lit.
hover.HighlightQuest(7, "MapQuestLog")
focus:MapHighlight(7, 105, goal)
focus:MapHighlight(nil)
assert(native.questLogHovered)
hover.ClearQuest("MapQuestLog")
drain()
assert(not extra.questLogHovered)
focus:MapHighlight(7, 105, goal)
hover.HighlightQuest(7, "Tracker")
focus:MapHighlight(nil)
drain()
assert(native.questLogHovered and extra.questLogHovered and not mini.questLogHovered)
hover.ClearQuest("Tracker")
drain()
assert(not native.questLogHovered and not extra.questLogHovered and not focus:FocusedID())

-- Temporarily switch the map to a different quest without changing the
-- tracker focus or minimap. A reused frame may retain identical data.
focus:Toggle(first, true)
assert(native.questLogHovered and extra.questLogHovered and mini.questLogHovered)
focus:MapHighlight(8, 106, goal)
assert(other.questLogHovered and not native.questLogHovered and not extra.questLogHovered)
assert(focus:IsFocused(first) and mini.questLogHovered)
other.poolGeneration = 2
focus:MapHighlight(nil)
assert(other.questLogHovered and native.questLogHovered and extra.questLogHovered)
focus:Toggle(first, true)
assert(not extra.questLogHovered and not mini.questLogHovered)
focus:MapHighlight(7, 105, goal)
ns.session = {}
focus:Refresh()
assert(not native.questLogHovered and not extra.questLogHovered)
print("Party-only map focus and preview isolation passed")
