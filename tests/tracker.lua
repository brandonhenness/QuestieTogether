-- Native tracker integration. Pins belong to their title rows, and
-- peer and preview rows must scroll with Questie.
local noop = function() end
local frames, nextFrame, combat = {}, {}, false
local child, lastMenu
C_Timer = {After = function(_, fn) nextFrame[#nextFrame + 1] = fn end}
local function drain()
    local n = 0
    while #nextFrame > 0 do
        n = n + 1
        assert(n < 6, "recursive tracker update")
        table.remove(nextFrame, 1)()
    end
end
function InCombatLockdown() return combat end
function hooksecurefunc(owner, name, callback)
    local original = owner[name]
    assert(original)
    owner[name] = function(...)
        original(...)
        callback(...)
    end
end
local function frame(h, width)
    local f = {height = h, width = width or 440, shown = true}
    function f:SetSize(w, height) self.width, self.height = w, height end
    function f:SetHeight(value) self.height = value end
    function f:GetHeight() return self.height end
    function f:GetWidth() return self.width end
    function f:IsVisible() return self.shown end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:HookScript(key, fn) self[key] = fn end
    function f:SetPoint(...) self.point = {...} end
    function f:GetPoint() return unpack(self.point) end
    f.GetNumPoints = function() return 1 end
    f.SetScript, f.IsShown = f.HookScript, f.IsVisible
    f.RegisterForClicks, f.RegisterEvent = noop, noop
    f.SetAlpha = function(self, a) self.alpha = a end
    f.GetAlpha = function(self) return self.alpha or 1 end
    f.SetWidth = function(self, w) self.width = w end
    f.ClearAllPoints = function(self) self.point, self.fill = nil, nil end
    function f:SetTexture(value) self.icon, self.atlas = value, nil end
    function f:SetNormalTexture(value) self.icon = value end
    function f:SetAllPoints(owner) self.fill = owner end
    f.SetHighlightTexture, f.SetFrameLevel, f.EnableMouse = noop, noop, noop
    f.SetBlendMode, f.SetTexCoord, f.SetDesaturated = noop, noop, noop
    function f:SetAtlas(atlas, useSize) self.atlas, self.useSize, self.icon = atlas, useSize, nil end
    function f:SetScale(scale) self.scale = scale end
    function f:SetVertexColor(r, g, b) self.red, self.green, self.blue = r, g, b end
    function f:SetShown(shown) self.shown = shown end
    f.CreateTexture = function() return frame(0) end
    return f
end
local function label(value)
    local l = frame(12)
    l.text = value
    l.SetJustifyH, l.SetJustifyV = noop, noop
    l.SetWidth = function(self, width) self.width = width end
    l.GetFont = function() return "QuestieFont", 12, "OUTLINE" end
    l.SetFont = function(self, name) self.face = name end
    l.GetText = function(self) return self.text end
    l.SetText = function(self, text) self.text = text end
    l.GetStringHeight = function(self)
        local _, breaks = self.text:gsub("\n", "")
        return 12 * (1 + breaks)
    end
    function l:IsTruncated() return self:GetStringHeight() > self:GetHeight() end
    return l
end
local function createNote(self, name)
    assert(not combat and not name and not self.note)
    self.note = label("")
    return self.note
end
function CreateFrame(kind, name, parent)
    if kind == "Frame" then return frame(0) end
    if name then
        assert(name:find("QuestieTogether") and parent.label and not combat)
        return frame(0)
    end
    assert(kind == "Button" and parent == child and not combat)
    local f = frame(0)
    f.CreateFontString = function() return label("") end
    frames[#frames + 1] = f
    return f
end
local q = {Id = 11}
local base, view, first, title, objective = frame(120), frame(90), frame(16), frame(16), frame(12)
child = frame(90)
view.ScrollChildFrame = child
first:SetPoint("TOPLEFT", child, "TOPLEFT", 10, 0)
first.mode, first.label = "zone", label("Darkshore")
title.mode, title.Quest, title.label = "quest", q, label("The hunt")
title.CreateFontString = createNote
objective.mode, objective.Quest = "objective", q
objective.Objective, objective.label = {NativeIndex = 1}, label("Chickens 5/5")
local lines = {first, title, objective}
local pool = {
    GetFirstLine = function() return first end, GetCurrentLine = function() return lines[#lines] end,
    GetHighestIndex = function() return #lines end, GetLine = function(i) return lines[i] end,
    HideUnusedLines = noop, ResetLinesForChange = noop,
    UpdateQuestLines = function(_, quest)
        for _, line in ipairs(lines) do
            if line.Quest == quest and line.Objective then
                line.label:SetText(quest.Objectives[line.Objective.Index].Description)
            end
        end
    end,
    SetAllExpandQuestAlpha = noop, SetAllQuestFocusAlpha = noop,
}
local mods = {
    TrackerLinePool = pool, TrackerData = {GetQuest = function(id) if id == 11 then return q end end},
    TrackerLayout = {GetMargins = function() return {right = 30, quest = 34, objective = 46,
        buttonSize = 15, expandQuestRight = 32, focusButtonRight = 15} end},
    TrackerBaseFrame = {baseFrame = base}, TrackerQuestFrame = {questFrame = view},
    QuestieTracker = {UpdateFormatting = noop, UpdateHeight = function()
        -- Questie discards the last title button's padding and measures
        -- only the title itself in its scroll height.
        if pool.GetCurrentLine() == title then title:SetHeight(title.label:GetStringHeight()) end
        base.height, view.height, child.height = 120, 90, 90
    end},
    TrackerMenu = {addLinkToChatOption = function(menu) menu[#menu + 1] = {text = "Link to chat"} end},
    QuestieLib = {
        GetRGBForObjective = function(_, o) assert(o.Needed > 0) return "|cFFABCDE0" end,
        GetEffectiveQuestLevel = function(id) if id == 17 then return 42 end end,
        GetColoredQuestName = function(_, id, level, state, showId)
            assert(id == 17 and not state)
            return "|cFFFFFF00" .. (level and "[42D] " or "") .. "Kindling" .. (showId and " (17)" or "") .. "|r"
        end,
        PrintDifficultyColor = function(_, level, name, _, _, _, id)
            assert(level == 40 and not id)
            return "|cFFFFFF00" .. name .. "|r"
        end,
    },
    TrackerQuestTooltip = {Show = noop},
    QuestieMenuBuilder = {Show = function(menu) lastMenu = menu end},
}
Questie = {db = {profile = {trackerEnabled = true, TrackerHeight = 160, trackerShowQuestFocusButtons = true,
    trackerFontSizeQuest = 12, trackerShowQuestLevel = true, showQuestIDs = {tracker = false}},
    char = {isTrackerExpanded = true, collapsedQuests = {}, TrackerFocus = 11}}}
local function control(i, parent)
    local button = CreateFrame("Button", "QuestieTogether" .. i, parent)
    button.SetMode = function(self, v) self.mode = v end
    return button
end
mods.ExpandQuestButton = {New = control}
mods.QuestFocusButton = {New = control, TEXTURES = {
    incomplete = "open", incompleteFocused = "open-focused", complete = "done", completeFocused = "done-focused"}}
if QuestieButtonsFixture then QuestieButtonsFixture(mods) end
local ns = {settings = {inline = true, focus = true, priority = "catchup"}, active = true, members = {}}
function ns:Module(k) return mods[k] end
function ns:RequestRefresh() self:QueueLayout() end
for _, file in ipairs({"Goals", "UI", "PartyFocus", "BlizzardPins", "QuestieRows", "Daylight", "Tracker"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end

for i, name in ipairs({"You", "Kai", "Mira"}) do
    local kills = i == 3 and 3 or 5
    ns.members[i] = {name = name, key = name, unit = i == 1 and "player" or ("party" .. (i - 1)),
        status = "live", complete = true, quests = {[11] = {title = "The hunt", ready = kills == 5,
            objectives = {{kind = "monster", have = kills, need = 5, done = kills == 5, label = "Chickens"}}}}}
end
local function update()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared", ns.pins)
    if ns.preview then for _, row in ipairs(ns.rows) do row.previewLevel = 40 end end
    ns.PartyFocus:Refresh()
    ns.Tracker:Refresh(ns.rows)
    assert(not ns.Tracker.lastError, ns.Tracker.lastError)
    drain()
end
update()
assert(#frames == 0 and objective.label.text:find("Chickens 5/5"))
assert(objective.label.text:find("\n") and objective.label.text:find("Mira needs 2 more"))
assert(not objective.label.text:find("3/5") and not objective.label.text:find("2/3 done"))
assert(objective.height >= 24)
assert(title.label.text == "The hunt" and first.point[5] == 0 and base.height == 120)
local native = objective.label.text
-- Maraudon, two players on Rot and Regret. Check what the player sees
-- at the end of each native paint, before a zero-delay timer can run.
do
    local group, oldLines, getQuest = ns.members, lines, mods.TrackerData.GetQuest
    local id, vial, woodwyrd = 93404, "0/1 Vial of Earth Song Water", "0/1 Woodwyrd extinguished"
    local quest = {Id = id, Objectives = {
        {Index = 1, NativeIndex = 1, Type = "item", Description = vial, Collected = 0, Needed = 1},
        {Index = 2, NativeIndex = 2, Type = "monster", Description = woodwyrd, Collected = 0, Needed = 1},
    }}
    mods.TrackerData.GetQuest = function(key) if key == id then return quest end end
    ns.members = {}
    for i = 1, 2 do
        ns.members[i] = {name = group[i].name, key = group[i].key, unit = group[i].unit,
            status = "live", complete = true, quests = {[id] = {title = "Rot and Regret", objectives = {
                {kind = "item", have = 0, need = 1}, {kind = "monster", have = 0, need = 1},
            }}}}
    end
    lines = {first}
    for i, obj in ipairs(quest.Objectives) do
        local f = frame(12)
        f.mode, f.Quest, f.Objective, f.label = "objective", quest, obj, label(obj.Description)
        lines[i + 1] = f
        if pool.AddQuestLine then pool.AddQuestLine(id, f) end
    end
    update()
    local function check(personal, total)
        local text = lines[2].label.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local expected = (personal or vial) .. "\nParty total " .. (total or "0/2")
        assert(text == expected, "Party total blinked during a native update: " .. text)
        assert(lines[2].height == 25 and lines[3].height == 12)
    end
    check()
    for i = 1, 40 do
        combat = i % 2 == 0
        pool.UpdateQuestLines(id, quest)
        check()
        combat = false
        pool.HideUnusedLines()
        assert(lines[2].height == 12, "Questie must measure its own text")
        mods.QuestieTracker:UpdateHeight() -- a queued resize must not defer the paint
        mods.QuestieTracker:UpdateFormatting()
        check()
        assert(#nextFrame == 1, "A native repaint queued redundant layouts")
        drain()
        check()
    end
    -- A new local count must survive our repaint, including in combat.
    local collected = "1/1 Vial of Earth Song Water"
    quest.Objectives[1].Description, quest.Objectives[1].Collected = collected, 1
    combat = true
    pool.UpdateQuestLines(id, quest)
    check(collected)
    ns.members[1].quests[id].objectives[1].have = 1
    update()
    check(collected, "1/2")
    combat = false
    -- A full rebuild clears every row before Questie draws the quest again.
    local previous = lines
    lines = {}
    pool.ResetLinesForChange()
    lines = previous
    for i, obj in ipairs(quest.Objectives) do
        local line = lines[i + 1]
        line.label:SetText(obj.Description)
        line.label:SetHeight(12)
        line:SetHeight(12)
    end
    mods.QuestieTracker:UpdateFormatting()
    check(collected, "1/2")
    ns.members, lines, mods.TrackerData.GetQuest = group, oldLines, getQuest
    update()
end
-- The suggested quest has no inline progress line with party counts off.
-- Its title and the marker must survive repeated updates and a fold.
do
    local marked = "|cFF00FF00[31D] Changing Tastes|r |TInterface\\AddOns\\ForeverQuestTint\\Media\\Infinity.tga:8:13|t"
    title.label:SetText(marked)
    ns.settings.inline = false
    ns.byID[11].ready = false
    for _ = 1, 50 do
        ns.Tracker:Refresh(ns.rows)
        drain()
        assert(title.label.text == marked and title.note:IsShown())
        assert(title.note.text == "|cFFFFFF00Next for party|r" and title.height == 29)
        assert(objective.label.text == "Chickens 5/5")
    end
    Questie.db.char.collapsedQuests[11] = true
    ns.Tracker:Refresh(ns.rows)
    assert(title.label.text == marked and not title.note:IsShown() and title.height == 16)
    Questie.db.char.collapsedQuests[11] = nil
    title.label:SetText("The hunt")
    ns.settings.inline = true
    update()
    assert(objective.label.text == native and not title.note:IsShown())
end

-- Questie's default minimal mode returns white even for full counters.
-- The addon highlights the reported total without touching personal text.
do
    local group = ns.members
    ns.members = {}
    for i = 1, 5 do
        local quest = {title = "Serpentbloom", objectives = {}}
        if i <= 3 then
            quest.objectives[1] = {kind = "item", label = quest.title, have = 10, need = 10}
        else quest.source = "membership" end
        ns.members[i] = {name = "p" .. i, key = "p" .. i, unit = i == 1 and "player" or "party" .. (i-1),
            status = i <= 3 and "live" or "questie", complete = i <= 3, quests = {[11] = quest}}
    end
    local peer = ns.members[3].quests[11].objectives[1]
    peer.have = 9
    update()
    assert(objective.label.text:find("29/30", 1, true) and not objective.label.text:find("|cFF28FF28", 1, true))
    peer.have = 10
    update()
    local line = objective.label.text
    assert(line:find("3 players", 1, true) and line:find("|cFF28FF2830/30|r|cFFC0C0C0 *|r", 1, true), line)
    local tip = {lines = {}, AddLine = function(self, label) self.lines[#self.lines + 1] = label end}
    ns.AddPartySummary(tip, ns.byID[11])
    assert(table.concat(tip.lines):find("|cFF28FF2830/30", 1, true))
    assert(not ns.byID[11].main.complete and not ns.byID[11].ready)
    -- Expanding coverage reveals an unfinished fourth player.
    ns.members[4].quests[11] = {source = "native", objectives = {{kind = "item", have = 4, need = 10}}}
    update()
    assert(objective.label.text:find("34/40", 1, true) and not objective.label.text:find("|cFF28FF28", 1, true))
    ns.members = group
    update()
    assert(objective.label.text == native)
end
-- A selected Daylight tracker can lack a compatible layout after an update.
-- Keep the visible Questie tracker usable and respect its own visibility.
do
    local probes, wraps, queued = 0, 0, 0
    local layout = {Build = noop, OBJ_X = 24, LINE_GAP = 1, LEADING = 3}
    local tracker = {built = true, Wanted = function() probes = probes + 1; return true end,
        Queue = function() queued = queued + 1 end}
    local host = {Tracker = tracker, Rows = {}, Layout = layout}
    local function view()
        return {Wrap = function() wraps = wraps + 1; return true end}
    end
    local api = {major = 2, For = view}
    DaylightUI = {API = api, GetModule = function() return {ns = host} end}
    update()
    assert(objective.label.text == native and wraps == 0 and ns.Tracker:Status():find("Questie tracker"))
    base.shown = false
    update()
    assert(not base.shown and objective.label.text == "Chickens 5/5")
    assert(ns.Tracker:Status() == "DaylightUI layout unavailable")
    base.shown = true
    api.major, api.For = 1, nil
    update()
    assert(objective.label.text == native)
    api.For = function() error("Daylight API still loading") end
    update()
    assert(objective.label.text == native and ns.Daylight.lastError:find("Daylight API still loading"))

    -- Recover on the next refresh, probe once per pass and wrap only once.
    api.For, probes = view, 0
    update()
    update()
    assert(probes == 2 and wraps == 1 and queued == 2 and not ns.Daylight.lastError)
    assert(ns.Tracker:Status() == "DaylightUI tracker" and objective.label.text == "Chickens 5/5")
    mods.QuestieTracker:UpdateFormatting()
    assert(probes == 2 and queued == 2 and objective.label.text == "Chickens 5/5")
    tracker.Queue = function() queued = queued + 1; error("Daylight layout unavailable") end
    update()
    assert(queued == 3, "Do not call a failed queue again during cleanup")
    assert(objective.label.text == native and ns.Tracker:Status():find("Questie tracker"))
    DaylightUI = nil
end
for i = 1, 40 do
    pool.HideUnusedLines()
    assert(objective.label.text == "Chickens 5/5")
    mods.QuestieTracker:UpdateFormatting()
    assert(native == objective.label.text, "Waited a frame to restore the party note")
    drain()
    assert(native == objective.label.text and #frames == 0 and base.height == 120)
end

-- Questie's normal menu and tooltip stay in place. A native repaint does not
-- accumulate additional party sections, even if it issues more than one Show.
local menu = {}
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
mods.TrackerMenu.addLinkToChatOption(menu, q)
assert(#menu == 2 and menu[1].text == "Link to chat" and menu[2].text == "Party progress")
local tip = frame(20)
tip.lines = {"The hunt", "Native entry"}
function tip:GetOwner() return title end
function tip:NumLines() return #self.lines end
function tip:AddLine(s) self.lines[#self.lines + 1] = s end
QuestieTrackerQuestTooltip = tip
mods.TrackerQuestTooltip.Show(title)
assert(tip.lines[2] == "Native entry" and plain(tip.lines[5]) == "Chickens   3/5")
assert(plain(tip.lines[6]) == "   5/5   You" and plain(tip.lines[7]) == "   5/5   Kai")
assert(plain(tip.lines[8]) == "   3/5   Mira" and not table.concat(tip.lines):find("2/3 done"))
local n = tip:NumLines()
tip:Show()
assert(tip:NumLines() == n)
tip.lines = {"The hunt", "Refreshed"}
tip:OnTooltipCleared()
tip:Show()
assert(tip:NumLines() == n and tip.lines[2] == "Refreshed")

-- With tied credit nobody should be called out by roster order. The tooltip
-- keeps the exact numbers while the tracker names the remaining group.
local function setKills(i, count)
    local quest = ns.members[i].quests[11]
    local obj = quest.objectives[1]
    quest.ready, obj.have, obj.done = count == 5, count, count == 5
end
setKills(2, 3)
update()
assert(not ns.byID[11].main.laggard and ns.byID[11].missedCredit)
assert(objective.label.text:find("2 players still need kills") and not objective.label.text:find("Kai"))
assert(objective.label.text:find("|cFFC0C0C02 players still need kills|r", 1, true))
setKills(2, 4)
update()
assert(objective.label.text:find("2 players still need kills"))
setKills(1, 3)
setKills(2, 3)
objective.label:SetText("3/5 Chickens")
ns.settings.focus = false
update()
assert(objective.label.text == "3/5 Chickens" and objective.height == 12)
ns.settings.focus = true
setKills(1, 5)
setKills(2, 5)
objective.label:SetText("Chickens 5/5")
update()
assert(objective.label.text == native)

-- An earlier step without a local quest needs a single in-flow entry.
local pins = {}
ns.PinButton = {
    Attach = function(_, f, row, anchor, point, relativePoint, x, y, size)
        assert(not combat and anchor == f.label and point == "TOPLEFT" and relativePoint == "TOPRIGHT")
        assert(x >= 2 and x + size <= 30 and size == 14 and y <= 0)
        pins[f] = row
        return f
    end,
    Detach = function(_, f) pins[f] = nil end,
}
ns.members[3].quests[17] = {title = "Kindling", objectives = {}}
ns.pins = {[17] = true}
update()
assert(#frames == 3 and frames[2].label.text:find("Kindling") and frames[2].label.face == "QuestieFont")
assert(not pins[frames[1]] and pins[frames[2]] == ns.byID[17] and not pins[frames[3]])
-- Questie uses the viewer's level for its tracker, even if a quest-ID
-- lookup would paint everything yellow. No local quest record is needed.
do
    local lib, tracker = mods.QuestieLib, mods.TrackerData
    local formatter, name = tracker.GetColoredQuestName, lib.GetColoredQuestName
    local printColor, effective = lib.PrintDifficultyColor, lib.GetEffectiveQuestLevel
    local db, player = mods.QuestieDB, mods.QuestiePlayer
    local viewer = 37
    if QuestieButtonsFixture then
        assert(formatter)
        player.GetPlayerLevel = function() return viewer end
    else
        tracker.GetColoredQuestName = function(display, showLevel, showState, showID)
            assert(display.Id == 17 and display.level == 42 and display.name == "Kindling")
            assert(showLevel and not showState and not showID)
            return (viewer == 37 and "|cFFFF1A1A" or "|cFF40C040") .. "[42D] Kindling|r"
        end
    end
    lib.GetColoredQuestName = function() return "|cFFFFFF00[42D] Kindling|r" end
    update()
    assert(frames[2].label.text == "|cFFFF1A1A[42D] Kindling|r")
    viewer = 45
    update()
    assert(frames[2].label.text == "|cFF40C040[42D] Kindling|r")
    if QuestieButtonsFixture then
        db.IsRepeatable = function() return true end
        update()
        assert(frames[2].label.text == "|cFF21CCE7[42D] Kindling|r")
        db.IsRepeatable = function() return false end
        viewer = 40
    end
    -- Older hosts may lack a tracker formatter, title, or an effective
    -- level. Keep the available name and color it from the known level.
    tracker.GetColoredQuestName = nil
    lib.GetColoredQuestName = function() return "|cFFFFFF00[Missing name: 17]|r" end
    lib.GetEffectiveQuestLevel = function() error("unavailable") end
    lib.PrintDifficultyColor = function(_, level, text)
        if level == 42 then return "|cFFFF8040" .. text .. "|r" end
    end
    local log = C_QuestLog
    C_QuestLog = {GetQuestDifficultyLevel = function(id) if id == 17 then return 42 end end}
    update()
    assert(frames[2].label.text:find("^|cFFFF8040%[42D?%] Kindling|r$"))
    Questie.db.profile.trackerShowQuestLevel = false
    update()
    assert(frames[2].label.text == "|cFFFF8040Kindling|r")
    Questie.db.profile.trackerShowQuestLevel = true
    C_QuestLog = log
    lib.PrintDifficultyColor, lib.GetEffectiveQuestLevel = printColor, effective
    tracker.GetColoredQuestName, lib.GetColoredQuestName = formatter, name
    update()
end
assert(first.point[5] < 0 and base.height == 160 and view.height == 130 and child.height > 130)
assert(frames[1].point[4] == 10 and frames[2].point[4] == 44 and frames[3].point[4] == 56)
local h = child.height
frames[2]:OnClick("LeftButton")
assert(lastMenu[1].text:find("[42D] Kindling", 1, true))
local expand, focus = frames[2].expandQuest, frames[2].questFocus
local art = ns.BlizzardPins:TrackerBadge(focus, frames[2].row)
assert(art.icon.green == 1 and art.icon.icon:find("ObjectMarkers.tga", 1, true))
do
    local done = {id = 17, ready = true, mine = true, shared = true}
    local turnIn = "UI-QuestIcon-TurnIn-Normal"
    art:SetWidth(16)
    assert(ns.BlizzardPins:TrackerBadge(focus, done) == art)
    assert(art.icon.atlas == turnIn and art.icon.green == .79 and art.disc.atlas == "UI-QuestPoi-QuestNumber")
    assert(art.icon.useSize and art.disc.useSize and art.icon.scale == 16/24 and art.disc.scale == 16/24)
    local oldTarget = ns.PartyFocus.MapTarget
    function ns.PartyFocus:MapTarget() return done.id end
    local active = {id = done.id, shared = true, mine = true}
    for _, width in ipairs({16, 18, 24, 16}) do
        art:SetWidth(width)
        ns.BlizzardPins:TrackerBadge(focus, active)
        assert(art.icon.icon:find("PartyFocus.tga", 1, true) and art.icon.green == 1)
        assert(art.icon.scale == 1 and art.icon.fill == art and not art.icon.point)
        assert(art.disc.atlas == "UI-QuestPoi-QuestNumber-SuperTracked")
        assert(art.qtgGlow.atlas == "UI-QuestPoi-OuterGlow")
        for _, tex in ipairs({art.disc, art.qtgGlow}) do
            assert(tex:IsShown() and tex.useSize and tex.scale == width/24 and tex.point[1] == "CENTER")
        end
    end
    ns.BlizzardPins:TrackerBadge(focus, done)
    assert(art.icon.point[1] == "CENTER" and not art.icon.fill and art.icon.scale == 16/24)
    assert(art.icon.atlas == turnIn and art.icon.green == 1 and art.disc.atlas == "UI-QuestPoi-QuestNumber-SuperTracked")
    assert(art.qtgGlow:IsShown() and art.qtgGlow.scale == 16/24)
    art:SetWidth(18)
    ns.BlizzardPins:TrackerBadge(focus, done)
    assert(art.icon.scale == .75 and art.disc.scale == .75 and art.qtgGlow.scale == .75)
    ns.PartyFocus.MapTarget = oldTarget
    done.shared = false
    assert(ns.BlizzardPins:TrackerBadge(focus, done) == art, "A pinned party goal keeps its blue question mark")
    assert(art.icon.atlas == turnIn and art.icon.green == .79 and not art.qtgGlow:IsShown())
    done.id = 99 -- The focus button is recycled for a personal quest.
    assert(not ns.BlizzardPins:TrackerBadge(focus, done) and not art.shown)
    ns.BlizzardPins:TrackerBadge(focus, frames[2].row)
    assert(art.shown and art.icon.icon:find("ObjectMarkers.tga", 1, true))
    assert(art.icon.scale == 1 and not art.disc:IsShown() and not art.qtgGlow:IsShown())
end
local glowing
mods.QuestMapHover = {
    HighlightQuest = function(id) glowing = id end,
    ClearQuest = function() glowing = nil end,
}
frames[2]:OnEnter()
assert(glowing == 17)
frames[2]:OnLeave()
assert(not glowing)
assert(expand.mode == 1 and expand.point[4] == -2 and focus.point[4] == -19)
assert(focus.icon == mods.QuestFocusButton.TEXTURES.incomplete)
expand:OnClick()
drain()
assert(expand.mode == 0 and not frames[3].shown and child.height < h)
update()
assert(expand.mode == 0 and not Questie.db.char.collapsedQuests[17])
expand:OnClick()
drain()
assert(expand.mode == 1 and frames[3].shown and child.height == h)
local profile = Questie.db.profile
profile.trackerShowQuestLevel, profile.trackerShowQuestFocusButtons, profile.showQuestIDs.tracker = false, false, true
update()
assert(not focus.shown and frames[2].label.text == "|cFFFFFF00Kindling (17)|r")
profile.trackerShowQuestLevel, profile.trackerShowQuestFocusButtons, profile.showQuestIDs.tracker = true, true, false
profile.trackerFadeMinMaxButtons, profile.trackerFadeQuestFocusButtons = true, true
update()
pool.SetAllQuestFocusAlpha(.65)
pool.SetAllExpandQuestAlpha(.4)
assert(expand.alpha == .4 and focus.alpha == .65)
profile.trackerFadeMinMaxButtons, profile.trackerFadeQuestFocusButtons = false, false
update()
assert(focus.shown and focus.alpha == 1 and expand.alpha == 1)
for i = 1, 12 do
    mods.QuestieTracker:UpdateHeight()
    drain()
    assert(child.height == h and base.height == 160 and #frames == 3)
end
ns.pins = {}
update()
assert(not frames[1].shown and first.point[5] == 0 and base.height == 120 and child.height == 90)
assert(not next(pins))
ns.preview, ns.active = true, false
update()
assert(frames[1].label.text:find("Preview") and #frames == 5 and objective.label.text == "Chickens 5/5")
assert(pins[frames[2]] == ns.byID[11] and pins[frames[4]] == ns.byID[17] and not pins[title])
assert(frames[2].label.text == "|cFFFFFF00[40] The hunt|r")
frames[2]:OnEnter()
assert(not glowing, "A preview ID must not highlight a real quest")
focus:OnClick()
drain()
assert(focus.icon == mods.QuestFocusButton.TEXTURES.incompleteFocused)
assert(ns.PartyFocus:FocusedID() == 11 and Questie.db.char.TrackerFocus == 11)
frames[4].questFocus:OnClick()
drain()
assert(ns.PartyFocus:FocusedID() == 17 and Questie.db.char.TrackerFocus == 11)
assert(focus.icon == mods.QuestFocusButton.TEXTURES.incomplete)
expand:OnClick()
drain()
assert(frames[3].row.id == 17 and frames[3].questFocus.shown and not frames[4].questFocus.shown)
assert(pins[frames[3]] == ns.byID[17] and not pins[frames[4]])
expand:OnClick()
drain()
assert(frames[3].row.id == 11 and not frames[3].questFocus.shown and frames[4].questFocus.shown)
assert(not pins[frames[3]] and pins[frames[4]] == ns.byID[17])
-- About 200 pixels of objective text remain in a narrow 290px tracker.
child.width = 290
mods.TrackerLayout.GetMargins = function() return {right = 7, quest = 68, objective = 81} end
ns.byID[17].previewHidden = true
ns.Tracker:Refresh(ns.rows)
assert(frames[3].label:GetWidth() == 192 and frames[3]:GetHeight() == 24)
assert(frames[3].label.text:find("5/5 Chickens") and frames[3].label.text:find("\n"))
assert(not frames[4].shown and not frames[5].shown)
assert(not next(pins), "Don't overlap titles in a tracker missing the right gutter")
combat = true
ns.Tracker:Hide()
assert(not frames[1].shown)
combat = false
ns:QueueLayout()
drain()
assert(base.height == 120 and first.point[5] == 0 and child.height == 90)

-- A hidden or changed host must never trigger a detached fallback.
ns.preview, ns.active = false, true
base.shown = false
update()
assert(not frames[1].shown and ns.Tracker:Status():find("hidden"))
base.shown, ns.settings.inline, ns.settings.focus = true, false, false
update()
assert(objective.label.text == "Chickens 5/5" and title.label.text == "The hunt")
ns.settings.inline, ns.settings.focus = true, true
update()
assert(objective.label.text == native)
ns.Tracker:Hide()
assert(first.point[5] == 0 and objective.label.text == "Chickens 5/5")

-- Only the local player has QT. Neither exact counts nor inline text is
-- necessary for placing the shared quest under the native party header.
ns.settings.partySection, ns.settings.inline, ns.settings.focus = true, false, false
for i = 2, 3 do
    ns.members[i].status = "questie"
    ns.members[i].quests[11] = {title = "The hunt", source = "membership", objectives = {}}
end
mods.TrackerLayout.GetMargins = function() return {left = 14, right = 30, quest = 68, objective = 81, buttonSize = 15} end
mods.TrackerLayout.UpdateWidth, mods.TrackerLayout.TrackLineWidth = noop, noop
mods.Sorter, mods.QuestSection, mods.LineBuilder = {Sort = noop}, {HasVisibleQuestItems = noop}, {AddHeader = noop}
first.expandZone = frame(12)
function first.label:GetUnboundedStringWidth() return #self.text * 5 end
Questie.db.char.collapsedZones = {}
title:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, 0)
local draws = 0
function mods.QuestieTracker:Update()
    assert(not combat)
    draws = draws + 1
    local details = {[11] = {quest = q, zoneName = "Darkshore", isShown = true}}
    mods.Sorter.Sort(details)
    mods.QuestSection.HasVisibleQuestItems({11}, details)
    local key = details[11].zoneName
    lines[2], lines[3] = nil, nil
    first.expandZone.zoneId = key
    first.label:SetText(tostring(key))
    mods.LineBuilder.AddHeader({key = key})
    if not Questie.db.char.collapsedZones[key] then lines[2], lines[3] = title, objective end
end
update()
assert(first.label.text:find("Party quests") and ns.Tracker:Status():find("party section"))
assert(pins[title] == ns.byID[11] and pins[frames[1]] == ns.byID[17] and not pins[objective])
assert(frames[1].shown and frames[1].row.id == 17 and frames[1].point[2] == objective)
assert(frames[2].label.text:find("Mira") and title.point[5] == 0 and #lines == 3)
-- A note below the last title needs space even if Questie has no more
-- lines. A peer entry may follow it and the tracker may reach its cap.
do
    local peerHeight = child.height - 90
    local function refresh()
        ns.Tracker:Refresh(ns.rows)
        drain()
        assert(not ns.Tracker.lastError, ns.Tracker.lastError)
        assert(not ns.QuestieRows.lastError, ns.QuestieRows.lastError)
    end
    lines[3], ns.byID[11].requested = nil, "Mira"
    for _ = 1, 5 do
        refresh()
        assert(title.label.text == "The hunt" and title.note:IsShown() and title.note.text:find("Mira"))
        assert(title.height == 25 and frames[1].point[2] == title)
        assert(child.height == 103 + peerHeight and base.height == 160 and view.height == 130)
    end
    ns.byID[17].outOfArea = true
    refresh()
    assert(not frames[1].shown and child.height == 103 and base.height == 133 and view.height == 103)
    mods.QuestieTracker:UpdateHeight()
    drain()
    assert(title.height == 25 and child.height == 103 and base.height == 133)
    ns.byID[11].requested = nil
    refresh()
    assert(not title.note:IsShown() and title.height == 12 and child.height == 90 and base.height == 120)
    lines[3], ns.byID[17].outOfArea = objective, nil
    title:SetHeight(16)
end
update()
assert(draws == 1, "unchanged party grouping should not force a full redraw")
ns.pins = {[17] = true}
update()
local gap = title.point[5]
assert(frames[1].shown and frames[1].row.id == 17 and frames[1].point[2] == first)
assert(gap < 0 and title.point[2] == first and not frames[3].shown)
update()
assert(title.point[5] == gap and frames[1].shown and draws == 1)
-- A pinned peer goal precedes the native group. A second errand goes
-- below it, leaving room for the next zone and preserving the scroll range.
local nextZone = frame(12)
nextZone:SetPoint("TOPLEFT", objective, "BOTTOMLEFT", 0, 0)
nextZone.mode, nextZone.label, lines[4] = "zone", label("Westfall"), nextZone
ns.members[2].quests[18] = {title = "Candles", objectives = {}}
update()
local after, full = nextZone.point[5], child.height
assert(after < 0 and title.point[5] == gap and frames[3].row.id == 18 and frames[3].point[2] == objective)
update()
assert(nextZone.point[5] == after and child.height == full and base.height == 160)
-- A new order moves Candles ahead of The hunt, despite its lower rank.
-- Only peer rows move, so Questie must not rebuild its native buttons.
local hunt, pinned, candles = ns.byID[11], ns.byID[17], ns.byID[18]
local function ordered(a, b, c)
    ns.rows = {a, b, c}
    for i, row in ipairs(ns.rows) do row.order = i end
    ns.Tracker:Refresh(ns.rows)
    assert(not ns.Tracker.lastError, ns.Tracker.lastError)
    drain()
end
combat = true
ordered(pinned, candles, hunt)
assert(title.point[5] == gap and nextZone.point[5] == after and frames[3].point[2] == objective)
combat = false
ordered(pinned, candles, hunt)
assert(title.point[5] == gap + after and nextZone.point[5] == 0 and frames[3].point[2] == first)
assert(child.height == full and draws == 1)
ordered(pinned, hunt, candles)
assert(title.point[5] == gap and nextZone.point[5] == after and frames[3].point[2] == objective)
assert(child.height == full and draws == 1)
-- Questie got the watch event first. Hand the row back immediately.
nextZone.mode, nextZone.Quest = "quest", {Id = 18}
update()
assert(nextZone.point[5] == 0 and not frames[3].shown and child.height == full + after)
lines[4], ns.members[2].quests[18] = nil, nil
Questie.db.char.collapsedZones[0] = true
mods.QuestieTracker:Update()
update()
assert(first.label.text:find("Party quests +", 1, true) and #lines == 1)
assert(not next(pins))
assert(title.point[5] == 0 and not frames[1].shown and child.height == 90)
Questie.db.char.collapsedZones[0] = nil
mods.QuestieTracker:Update()
update()
assert(title.point[5] == gap and frames[1].shown and #lines == 3)
ns.pins, ns.settings.partySection, combat = {}, false, true
update()
assert(first.label.text:find("Party quests"))
combat = false
update()
assert(first.label.text == "Darkshore" and title.point[5] == 0 and not frames[1].shown)
assert(not next(pins))
ns.settings.partySection = true
update()
assert(first.label.text:find("Party quests"))
ns.byID[11].outOfArea, ns.byID[17].outOfArea = true, true
ns.Tracker:Refresh(ns.rows)
drain()
assert(first.label.text == "Darkshore" and not frames[1].shown)
ns.byID[11].outOfArea, ns.byID[17].outOfArea = false, false
ns.Tracker:Refresh(ns.rows)
drain()
assert(first.label.text:find("Party quests"))
ns.Tracker:Hide()
assert(first.label.text == "Darkshore" and child.height == 90)
assert(not next(pins))

-- Questie can keep an expanded, visible tracker even with no local rows.
-- Peer goals must still be in the scroll child and release cleanly.
local nativeLines = lines
lines = {}
ns.members[1].quests, ns.members[2].quests = {}, {}
ns.members[3].quests[11] = nil
update()
assert(frames[1].group and frames[1].point[2] == child and frames[2].row.id == 17)
assert(child.height > 90 and first.point[5] == 0)
ns.Tracker:Hide()
assert(child.height == 90 and not frames[1].shown)
lines = nativeLines

-- A hand-in with no displayed objective puts the recommendation on the
-- title. The native tooltip must explain it only once, even on refresh.
local chain = {Title = function(_, id)
    if id == 890 or id == 892 then return "The Missing Shipment" end
end, TurnInNPC = function(_, id)
    if id == 890 then return "Wharfmaster Dizzywig" end
    if id == 892 then return "Gazlowe" end
end, Parents = function(_, id)
    if id == 888 then return {892} end
    if id == 892 then return {890} end
    if id == 890 then return {887} end
    return {}
end}
local earlier = {title = "The Missing Shipment", objectives = {}}
local later = {title = "Stolen Booty", objectives = {}}
ns.members = {
    {unit = "player", name = "Me", key = "me", status = "live", complete = true, quests = {[892] = earlier}},
    {unit = "party1", name = "Mira Vale", key = "mira", status = "live", complete = true, quests = {[888] = later}},
}
ns.settings.focus, ns.settings.inline = true, true
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
q.Id, title.label.text, lines[3] = 892, earlier.title, nil
mods.TrackerData.GetQuest = function(id) if id == q.Id then return q end end
assert(ns.QuestieRows:Refresh(ns.byID) == 1)
assert(title.label.text == "The Missing Shipment" and title.note:IsShown())
assert(plain(title.note.text) == "Required for Stolen Booty")
assert(plain(ns:PartyText(ns.byID[888])) == "Mira Vale has this quest")
tip.lines = {earlier.title, "Native entry"}
tip:OnTooltipCleared()
tip:Show()
tip:Show()
assert(#tip.lines == 6 and tip.lines[2] == "Native entry" and tip.lines[4] == "Quest chain")
assert(plain(tip.lines[5]) == "   1. The Missing Shipment  ·  You")
assert(plain(tip.lines[6]) == "   2. Stolen Booty  ·  Mira Vale")
-- A partial peer log with a known later step shouldn't add a warning.
-- The ready quest remains in the list until it's actually handed in.
ns.members[2].complete, earlier.ready = false, true
ns.members[1].quests, q.Id = {[890] = earlier}, 890
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
tip.lines = {earlier.title, "Quest Complete!"}
tip:OnTooltipCleared()
tip:Show()
tip:Show()
assert(#tip.lines == 9 and tip.lines[4] == "Quest chain")
assert(plain(tip.lines[5]) == "   1. The Missing Shipment  ·  You (Ready)")
assert(plain(tip.lines[6]) == "       Turn in to Wharfmaster Dizzywig")
assert(plain(tip.lines[7]) == "   2. The Missing Shipment")
assert(plain(tip.lines[8]) == "       Turn in to Gazlowe")
assert(plain(tip.lines[9]) == "   3. Stolen Booty  ·  Mira Vale")
ns.members[1].quests, q.Id = {[892] = earlier}, 892
ns.members[2].complete, earlier.ready = true, false
ns.members[2].quests, ns.members[2].turnedIn = {}, {[892] = true}
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
tip.lines = {earlier.title, "Native entry"}
tip:OnTooltipCleared()
tip:Show()
tip:Show()
assert(#tip.lines == 3 and plain(tip.lines[3]) == "   Already turned in  ·  Mira Vale")
ns.members[2].quests, ns.members[2].turnedIn = {[888] = later}, nil
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
ns.settings.focus = false
ns.QuestieRows:Refresh(ns.byID)
assert(title.label.text == earlier.title and not title.note:IsShown())
ns.settings.focus = true

-- The other player sees the earlier quest in a QT-owned row. Any name
-- must have context without relying on the far side of the tooltip.
ns.members[1].quests, ns.members[2].quests = ns.members[2].quests, ns.members[1].quests
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
GameTooltip = {SetOwner = function(self) self.lines = {} end, Show = noop, AddLine = tip.AddLine,
    SetText = function(self, text) self.lines = {text} end}
ns:ShowTooltip(title, ns.byID[892])
assert(#GameTooltip.lines == 4 and GameTooltip.lines[2] == "Quest chain")
assert(plain(GameTooltip.lines[3]) == "   1. The Missing Shipment  ·  Mira Vale")
assert(plain(GameTooltip.lines[4]) == "   2. Stolen Booty  ·  You")
assert(plain(ns:PartyText(ns.byID[892])) == "Help Mira Vale catch up")
earlier.objectives = {{kind = "item", label = "Crates", have = 2, need = 3}}
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
ns:ShowTooltip(title, ns.byID[892])
assert(#GameTooltip.lines == 6 and plain(GameTooltip.lines[2]) == "Mira Vale's progress")
assert(plain(GameTooltip.lines[3]) == "Crates   2/3")

-- Southsea Freebooters has two visible kill objectives. The first is
-- primary, but the prerequisite note belongs below both, even after redraw.
local brigand, cannon = "0/12 Southsea Brigand slain", "0/6 Southsea Cannoneer slain"
local note = "\nRequired for Stolen Booty"
local last = frame(12)
last.mode, last.Quest, last.Objective = "objective", q, {NativeIndex = 2}
last.label, objective.label, lines[3], lines[4] = label(cannon), label(brigand), objective, last
q.Id, title.label.text = 887, "Southsea Freebooters"
ns.members[1].quests = {[887] = {title = title.label.text, objectives = {
    {kind = "monster", have = 0, need = 12}, {kind = "monster", have = 0, need = 6}}}}
ns.members[2].quests = {[888] = later}
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
assert(ns.byID[887].main.index == 1)
for i = 1, 3 do
    assert(ns.QuestieRows:Refresh(ns.byID) == 1)
    assert(title.label.text == "Southsea Freebooters" and objective.label.text == brigand)
    assert(plain(last.label.text) == cannon .. note and last.height >= 24)
end
last:Hide()
assert(ns.QuestieRows:Refresh(ns.byID) == 1)
assert(plain(objective.label.text) == brigand .. note and last.label.text == cannon)
last:Show()
ns.settings.inline = false
assert(ns.QuestieRows:Refresh(ns.byID) == 1)
assert(objective.label.text == brigand and plain(last.label.text) == cannon .. note)
ns.settings.inline = true
-- Shared kill credit still belongs directly under the relevant objective.
ns.members[3] = {unit = "party2", name = "Kai", key = "kai", status = "live", complete = true,
    quests = {[887] = {objectives = {
        {kind = "monster", have = 1, need = 12}, {kind = "monster", have = 1, need = 6}}}}}
ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup")
assert(ns.QuestieRows:Refresh(ns.byID) == 2)
assert(plain(objective.label.text) == brigand .. "\nYou need 12 more")
assert(plain(last.label.text) == cannon .. "\nYou need 6 more" .. note)
ns.QuestieRows:Hide()
assert(objective.label.text == brigand and last.label.text == cannon)

-- Preserve Questie's exact text, order within each group and share hint.
-- Two missing players and a localized status must move together. Never
-- partially reshuffle a tooltip if the client protects any later row.
local function partyLine(text, who)
    return "   |cFFEEEEEE" .. text .. "|r (|cFFFF7C0A" .. who .. "|r)"
end
local one, two = partyLine(brigand, "Me"), partyLine(cannon, "Me")
local a = partyLine("|cff888888Not on quest|r", "Mira Vale")
QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST = "Sans quête"
local b = partyLine(QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST, "Rowan")
local hint = "(Shift + Left Click: Share Quest)"
local writes = 0
function tip:GetLeftLine(index)
    return {GetText = function() return self.lines[index] end, SetText = function(_, value)
        writes, self.lines[index] = writes + 1, value
    end}
end
local function repaint(blocked)
    tip.lines = {title.label.text, one, a, b, two, blocked or hint}
    tip:OnTooltipCleared()
    tip:Show()
    tip:Show()
end
function issecretvalue(text) return text == "restricted" end
repaint("restricted")
assert(writes == 0 and tip.lines[3] == a and tip.lines[5] == two)
repaint()
assert(writes == 3 and tip.lines[2] == one and tip.lines[3] == two)
assert(tip.lines[4] == a and tip.lines[5] == b and tip.lines[6] == hint)
assert(tip.lines[8] == "Quest chain" and plain(tip.lines[9]):find("1. Southsea Freebooters", 1, true))
assert(plain(tip.lines[10]) == "   2. The Missing Shipment" and tip.lines[11]:find("Wharfmaster Dizzywig"))
assert(plain(tip.lines[12]) == "   3. The Missing Shipment" and tip.lines[13]:find("Gazlowe"))
assert(plain(tip.lines[9]):find("You, Kai", 1, true))
assert(plain(tip.lines[14]) == "   4. Stolen Booty  ·  Mira Vale" and #tip.lines == 14)

-- Mira turns in Stolen Booty. The player's own Southsea Freebooters stays
-- below another live recommendation and an active shared quest. Both notes
-- must survive the same paint, each on its own last visible line.
assert(loadfile("PartyChains.lua"))("QuestieTogether", ns)
ns.settings.keepFinishedChains = true
chain.CompletionFlag = function() return false end
local parents = chain.Parents
function chain:Parents(id)
    if id == 902 then return {901} end
    return parents(self, id)
end
local function rebuild()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, chain, "catchup", nil, ns.PartyChains)
end
ns.members[3].quests = {}
rebuild()
local shared = {title = "Shared", objectives = {}}
ns.members[2].quests, ns.members[2].turnedIn = {[700] = shared}, {[888] = true}
ns.members[3].quests[902] = {title = "The Beacon", objectives = {}}
ns.members[1].quests[901], ns.members[1].quests[700] = {title = "Kindling", objectives = {}}, shared
rebuild()
local retained = ns.byID[887]
assert(ns.rows[1].id == 901 and ns.rows[2].id == 700 and ns.rows[3] == retained)
assert(retained.mine and retained.retained and not retained.shared and retained.rank == 4)
local peerSteps = ns.PartyFocus:TrackerQuests(ns.rows, ns.byID)
assert(ns.PartyFocus:ShouldGroup(retained) and #peerSteps == 1 and peerSteps[1].id == 902)
local active = frame(16)
active.CreateFontString = createNote
active.mode, active.Quest, active.label = "quest", {Id = 901}, label("Kindling")
table.insert(lines, 2, active)
mods.TrackerData.GetQuest = function(id)
    if id == 901 then return active.Quest elseif id == q.Id then return q end
end
local finish = "\nFinish chain · Stolen Booty"
for _ = 1, 2 do
    assert(ns.QuestieRows:Refresh(ns.byID) == 2)
    assert(active.label.text == "Kindling" and active.note:IsShown())
    assert(plain(active.note.text) == "Required for The Beacon")
    assert(title.label.text == "Southsea Freebooters" and objective.label.text == brigand)
    assert(plain(last.label.text) == cannon .. finish and last.height >= 24)
end
tip.lines = {title.label.text, one, two}
tip:OnTooltipCleared()
tip:Show()
assert(tip.lines[5] == "Quest chain" and plain(tip.lines[#tip.lines]) == "   Mira Vale has finished this chain.")
local handin = frame(12)
handin.mode, handin.Quest, handin.label = "objective", q, label("Return to Ratchet")
lines[#lines + 1] = handin
ns.settings.focus = false
assert(ns.QuestieRows:Refresh(ns.byID) == 1)
assert(active.label.text == "Kindling" and not active.note:IsShown() and last.label.text == cannon and last.height == 12)
assert(plain(handin.label.text) == "Return to Ratchet" .. finish)
ns.settings.keepFinishedChains = false
rebuild()
assert(not ns.PartyFocus:ShouldGroup(ns.byID[887]))
assert(ns.QuestieRows:Refresh(ns.byID) == 0)
assert(handin.label.text == "Return to Ratchet" and handin.height == 12)
print("Native tracker, menu, tooltip, section layout and cleanup passed")
