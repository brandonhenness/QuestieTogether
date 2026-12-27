-- Minimal Daylight layout fixture. The optional source check runs the same
-- assertions with the host's own Layout.Build.
local ns = {settings = {focus = true, inline = true}}
assert(loadfile("PartyFocus.lua"))("QuestieTogether", ns)
assert(loadfile("Daylight.lua"))("QuestieTogether", ns)
assert(not ns.Daylight:Selected())
ns.Daylight:Hide()
local state = {enabled = true, selected = true, queue = 0, calls = 0}
function InCombatLockdown() return state.locked end
local function noop() end
function CreateFrame(kind, _, parent)
    local f = {kind = kind, shown = true, SetSize = noop, SetPoint = noop, RegisterForClicks = noop}
    function f:GetParent() return parent end
    function f:SetScript(event, fn) self[event] = fn end
    function f:CreateTexture() return {SetAllPoints = noop} end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsVisible() return self.shown end
    function f:SetAlpha(alpha) self.alpha = alpha end
    return f
end
ns.BlizzardPins = {}
function ns.BlizzardPins:PartyTurnIn(row) return row.shared end
function ns.BlizzardPins:StyleBadge(b, focused, row, ready)
    b.icon.gold, b.icon.row, b.icon.ready = focused, row, ready
end
local n = {Rows = {}, Clicks = {}, Tracker = {
    built = true, Wanted = function() return state.selected end,
    Queue = function(animate, ifChanged)
        assert(not animate and ifChanged)
        state.queue = state.queue + 1
    end,
}}
-- Simulate Daylight before the dedicated title-slot API.
ns.PinButton = {}
function ns.PinButton:Attach(host, row, anchor, point, relativePoint, x, y, size)
    assert(host == anchor and point == "TOPRIGHT" and relativePoint == point and x < 0 and y == 0 and size == 15)
    host.pin = row.id
end
function ns.PinButton:Detach(host) host.pin = nil end
function n.Rows.Paint(f, b)
    f.block = b
    f.lines = {title = {label = {SetWidth = function(_, width) f.room = width end}}}
    f.ring = f.ring or CreateFrame("Texture")
    f.ring.shown = b.quest.state == "active"
    f.ready = f.ready or CreateFrame("Texture")
    f.ready.shown = b.quest.state == "ready"
end
function n.Rows.Dim(f, alpha) f.dim = alpha end
function n.Rows.Free(f) f.block = nil end
function n.Clicks.Attach(frame) frame.original = true end
function n.Clicks.QuestTip(quest) GameTooltip.quest = quest end
function n.Clicks.OnEnter(f)
    if not state.rowTips then return end
    GameTooltip.owner = f
    n.Clicks.QuestTip(f.block.quest)
    GameTooltip:Show()
end
local view = {}
function view.Hook(tbl, key, fn)
    local original = tbl[key]
    tbl[key] = function(...) original(...); fn(...) end
    return true
end
function view.Wrap(tbl, key, fn)
    local original = tbl[key]
    tbl[key] = function(...) return fn(original, ...) end
    state.calls = state.calls + 1
    return {}
end
function view.AddQuestMenu(_, menu) state.menu = menu end
DaylightUI = {
    version = "v3.0.1.1-forever",
    Get = function(_, scope, key) assert(scope == "Quests" and key == "rowTips") return state.rowTips end,
    GetModule = function(_, scope) assert(scope == "Quests") return {ns = n} end,
    API = {major = 1, minor = 100, IsModuleEnabled = function() return state.enabled end,
        On = function(name, fn) if name == "SettingChanged" then state.changed = fn end end,
        For = function(addon) assert(addon == "QuestieTogether") return view end},
}
local layout = {OBJ_X = 24, TITLE_X = 18, COUNT_W = 34, LEADING = 3, LINE_GAP = 1,
    HEADER_TOP = 2, HEADER_PAD = 3, HEADER_LINE = 2, HEADER_GAP = 6,
    BAR_BOTTOM = 2, QUEST_GAP = {normal = 7, compact = 4}}
function layout.Build(snap, o)
    local blocks, y = {}, 0
    local function push(b)
        b.y = y
        blocks[#blocks + 1], y = b, y + b.h
    end
    if not snap.groups[1] and not o.emptyHeader then return {}, 0, {} end
    push({kind = "header", key = "section:quests", h = 26, folded = o.folds.quests})
    local turnins = {}
    if not o.folds.quests then
        for _, group in ipairs(snap.groups) do
            local current = {}
            local shown = o.filter ~= "zone" or group.name == snap.zone or (snap.here and snap.here[group.name])
            for _, q in ipairs(shown and group.quests or {}) do
                if o.readyLast and q.state == "ready" then turnins[#turnins + 1] = q
                else current[#current + 1] = q end
            end
            if o.zoneNames and #current > 0 then
                local key = "zone:" .. group.name
                push({kind = "zone", key = key, h = 18, count = #current, folded = o.folds[key]})
                if o.folds[key] then current = {} end
            end
            for _, q in ipairs(current) do
                local lines = {{kind = "title", key = "title", y = 0, h = 16, text = q.title}}
                local height = 16
                if q.state == "ready" then
                    lines[2] = {kind = "turnin", text = q.turnIn, key = "turnin", y = 17, h = 14}
                    height = 31
                else
                    for _, ob in ipairs(q.objs) do
                        lines[#lines + 1] = {kind = "obj", key = "obj:" .. ob.index, obj = ob, y = height + 1, h = 14}
                        height = height + 15
                        if ob.kind == "bar" then
                            lines[#lines + 1] = {kind = "bar", key = "bar:" .. ob.index, y = height + 3, h = 7}
                            height = height + 10 + layout.BAR_BOTTOM
                        end
                    end
                end
                push({kind = "quest", key = "quest:" .. q.id, quest = q, gap = 7, h = height + 7,
                    lines = lines, item = q.item ~= nil})
            end
        end
    end
    if #turnins > 0 then
        y = y + 6
        push({kind = "header", key = "section:ready", h = 26, count = tostring(#turnins), folded = o.folds.ready})
        for _, quest in ipairs(not o.folds.ready and turnins or {}) do
            push({kind = "quest", key = "quest:" .. quest.id, quest = quest, h = 38, gap = 7, lines = {
                {kind = "title", key = "title", y = 0, h = 16, text = quest.title},
                {kind = "turnin", text = quest.turnIn, key = "turnin", y = 17, h = 14},
            }})
        end
    end
    return blocks, y, {}
end
n.Layout = layout
if DuiLayout then
    DaylightUI.IsSecret = function() return false end
    DaylightUI.L = setmetatable({}, {__index = function(_, label) return label end})
    DaylightUI.Style = {Upper = string.upper}
    assert(loadfile(DuiLayout))("DaylightUI_Quests", n)
elseif DaylightFixture then
    DaylightFixture(n, state)
end
-- Other extensions may put a block before the Quests header.
local hostBuild = n.Layout.Build
function n.Layout.Build(...)
    local blocks, height, ready = hostBuild(...)
    if state.prefix then
        for _, b in ipairs(blocks) do b.y = b.y + 12 end
        table.insert(blocks, 1, {kind = "header", key = "section:other", y = 0, h = 12})
        height = height + 12
    end
    return blocks, height, ready
end

local sample = {id = 11, title = "Supper", mine = true, main = {index = 1}}
local missed = {id = 12, title = "The flock", mine = true, main = {index = 1}, missedCredit = true}
local earlier = {id = 13, title = "Gather kindling", mine = false, players = {{state = "Not in log"}}}
local rows = {sample, missed, earlier}
local map = {[11] = sample, [12] = missed, [13] = earlier}
ns.byID, ns.session = map, {}
function ns:CatchupText(row)
    if self.settings.inline and row.retained then return "|cFFC0C0C0" .. row.chainNote .. "|r" end
    if self.settings.focus and row.catchup then return "|cFFFFFF00Required for Stolen Booty|r" end
end
function ns:PartyText(row, index, suppressCatchup)
    if row.catchup or row.retained then
        if not suppressCatchup then return self:CatchupText(row) end
        if not row.shared then return end
    end
    if row == earlier then return "Help Mira catch up" end
    if row == missed then return "Mira needs 2 more" end
    if self.settings.inline then return "|cff123456Party total " .. (index == 1 and "12/18" or "2/4") .. "|r" end
    if self.settings.focus and (not index or row.main.index == index) then return "Focus" end
end
function ns:IsPriority(row) return self.settings.focus and row ~= missed end
function ns:TrackerTitle(row) return "|cFFFFFF00[41] " .. row.title .. "|r", 41 end
function ns:SampleText(row)
    if ns.preview then return "6/6 Meat\nParty total 12/18" end
    return self:PartyText(row, nil)
end
function ns:QueueLayout() state.requests = (state.requests or 0) + 1 end
function ns:RequestRefresh() state.refreshes = (state.refreshes or 0) + 1 end
function ns:Open(id, frame) state.opened, state.anchor = id, frame end
function ns:ShowTooltip(_, row) state.hover = row end
local obj = {kind = "count", index = 1, text = "Meat", have = 4, need = 6}
local q = {id = 11, title = "Supper", state = "active", objs = {obj, {kind = "text", index = 2, text = "Fish"}}}
local ready = {id = 12, title = "The flock", state = "ready", turnIn = "Deliver", objs = {}}
local snap = {groups = {{name = "Woods", quests = {q, ready}}}, achievements = {}, logCount = 2, logMax = 25}
local options = {width = 200, sizes = {header = 15, title = 13, objective = 11, zone = 10}, folds = {}}
local function measure(txt, size, width)
    assert(width > 0)
    if state.narrow and txt == "Supper" and width < 170 then return 33 end
    if txt:find("Party") then assert(width == options.width - 24) end
    if txt:find("\n") or (txt:find("Party") and width < 120) then return 28 end
    return size + 3
end
local function build(s)
    local list, height = n.Layout.Build(s or snap, options, measure)
    for i, b in ipairs(list) do
        if i > 1 then assert(b.y >= list[i-1].y + list[i-1].h) end
        local keys, bottom = {}, 0
        for _, ln in ipairs(b.lines or {}) do
            assert(not keys[ln.key] and ln.y >= bottom)
            keys[ln.key], bottom = true, ln.y + ln.h
            if ln.kind == "bar" then bottom = bottom + n.Layout.BAR_BOTTOM end
        end
        if b.lines then assert(b.h == bottom + b.gap) end
    end
    if #list > 0 then assert(list[#list].y + list[#list].h == height) end
    return list, height
end
local original, total = build()
local dui = ns.Daylight
assert(dui:Selected())
assert(dui:Refresh(rows, map) == "DaylightUI tracker")
assert(state.queue == 1 and state.calls == 2)
local list, height = build()
local a, b = list[2], list[3]
assert(#list == 3 and height == total + 3 * 15)
assert(a.lines[2].obj == obj and obj.text == "Meat" and obj.have == 4 and obj.need == 6)
assert(a.lines[3].kind == "qtg" and a.lines[3].text == "Party total 12/18")
assert(a.lines[4].obj.text == "Fish" and a.lines[4].y == original[2].lines[3].y + 15)
assert(a.lines[5].text == "Party total 2/4" and #a.lines == 5)
assert(b.lines[2].text == "Deliver" and b.lines[3].text == "Mira needs 2 more")
options.width = 130
list, height = build()
assert(height == total + 2 * 29 + 15 and list[2].lines[3].h == 28)
assert(list[2].lines[3].key == a.lines[3].key and list[2].lines[4].obj.text == "Fish")
options.width = 200
obj.kind = "bar"
list = build()
assert(list[2].lines[3].kind == "bar" and list[2].lines[4].text == "Party total 12/18")
obj.kind = "count"
-- A hidden main objective still needs a single hint when another one remains.
local allObjectives = q.objs
q.objs = {allObjectives[2]}
list = build()
assert(#list[2].lines == 4 and list[2].lines[2].obj.text == "Fish")
assert(list[2].lines[3].key == a.lines[5].key and list[2].lines[4].key == "qtg:party:main")
q.objs = allObjectives
-- Chain guidance belongs below every objective, even when the primary
-- objective is first. A shared quest still has its per-objective counts.
local chain = "Required for Stolen Booty"
sample.catchup = "You"
list, height = build()
local lines = list[2].lines
assert(#lines == 4 and lines[2].obj == obj and lines[3].obj == q.objs[2])
assert(lines[4].text == chain and height == total + 2 * 15)
q.objs[2].kind = "bar"
lines = build()[2].lines
assert(#lines == 5 and lines[4].kind == "bar" and lines[5].text == chain)
assert(lines[5].y >= lines[4].y + lines[4].h + layout.BAR_BOTTOM)
sample.shared = true
lines = build()[2].lines
assert(#lines == 7 and lines[3].text == "Party total 12/18" and lines[5].kind == "bar")
assert(lines[6].text == "Party total 2/4" and lines[7].text == chain)
sample.shared, q.objs[2].kind = nil, "text"
q.objs = {}
lines = build()[2].lines
assert(#lines == 2 and lines[2].text == chain)
ns.settings.focus = false
assert(#build()[2].lines == 1)
sample.catchup, ns.settings.focus, q.objs = nil, true, allObjectives
-- A filtered local priority should never create a duplicate, synthetic row.
assert(#build({groups = {}, achievements = {}, logCount = 2, logMax = 25}) == 0)
ns.settings.inline = false
list = build()
assert(list[2].lines[2].obj.text == "Meat" and list[2].lines[3].text == "Focus" and #list[2].lines == 4)
ns.settings.focus = false
assert(#build()[2].lines == 3)
ns.settings.focus = true
ns.settings.inline = true

-- Expand the host's own right-click menu. Leave its click scripts alone.
local real = {kind = "quest"}
n.Clicks.Attach(real)
assert(real.original and state.menu.show({questID = 11}))
state.menu.onClick({questID = 11})
assert(state.opened == 11)

-- The journal also calls QuestTip. Only the tracker OnEnter gets this hook.
GameTooltip = {GetOwner = function(t) return t.owner end, IsShown = function(t) return t.shown end,
    Show = function(t) t.shown = true end, IsForbidden = function(t) return t.forbidden end}
local summaries = 0
function ns.AddPartySummary(tip, row)
    assert(tip.quest == q and tip:IsShown() and tip:GetOwner() == real and row == sample)
    summaries = summaries + 1
end
ns.active, sample.chain, real.block = true, {}, a
GameTooltip.owner, GameTooltip.shown = real, true
n.Clicks.QuestTip(q)
assert(summaries == 0)
state.rowTips = true
n.Clicks.OnEnter(real)
assert(summaries == 1)
sample.chain = nil
n.Clicks.OnEnter(real)
assert(summaries == 1)
sample.levelNote = "Mira needs level 22 to accept this quest."
n.Clicks.OnEnter(real)
assert(summaries == 2)
sample.levelNote = nil
sample.hasTurnIns = true
n.Clicks.OnEnter(real)
assert(summaries == 3)
ns.settings.inline = false
n.Clicks.OnEnter(real)
ns.settings.inline, ns.preview = true, true
n.Clicks.OnEnter(real)
ns.preview, GameTooltip.forbidden = false, true
n.Clicks.OnEnter(real)
GameTooltip.forbidden, state.rowTips, GameTooltip.owner = false, false, {}
n.Clicks.OnEnter(real)
GameTooltip.owner, GameTooltip.shown = real, false
n.Clicks.OnEnter(real)
GameTooltip.shown = true
n.Clicks.OnEnter(real)
assert(summaries == 3)
ns.active, sample.hasTurnIns = nil, nil
state.changed("Quests")
assert(state.requests == 1)
local difficultyID
local difficultyLib = {}
function ns:Module(name) if name == "QuestieLib" then return difficultyLib end end
DaylightUI.Npc = {Data = {QuestColor = function(id, level)
    difficultyID = id
    if level == 41 then return {.25, .75, .25} end
end}}
dui:Refresh({earlier, sample, missed}, map)
list = build()
assert(#list == 4 and list[2].kind == "qtg" and list[2].lines[1].text == "[41] " .. earlier.title)
assert(difficultyID == 13 and list[2].quest.diff[2] == .75)
assert(not list[2].quest.id and not list[2].quest.state and list[3].quest == q)
assert(not q.diff and list[3].lines[1].text == original[2].lines[1].text)
assert(list[2].lines[2].text:find("Help Mira"))
-- A cache miss must not force the server's generic rating. A broken or
-- missing optional helper must not prevent the tracker from rendering.
HaveQuestData = function() return false end
assert(build()[2].quest.diff[2] == .75 and not difficultyID)
function difficultyLib:GetDifficultyColorPercent(level, id)
    if level == 41 and not id then return .75, .75, .75 end
end
assert(build()[2].quest.diff[1] == .75)
HaveQuestData = function() return true end
assert(build()[2].quest.diff[1] == .25 and difficultyID == 13)
difficultyLib.GetDifficultyColorPercent = nil
HaveQuestData = nil
local getColor = DaylightUI.Npc.Data.QuestColor
GetQuestDifficultyColor = function(level) if level == 41 then return {r = 1, g = .5, b = .25} end end
for _, fn in ipairs({false, function() error("no color") end, function() return {1, 0} end}) do
    DaylightUI.Npc.Data.QuestColor = fn
    assert(build()[2].quest.diff[2] == .5)
end
GetQuestDifficultyColor = nil
assert(not build()[2].quest.diff)
DaylightUI.Npc.Data.QuestColor = getColor
local frame = {kind = "qtg", block = list[2], SetScript = function(f, key, fn) f[key] = fn end}
n.Clicks.Attach(frame)
frame:OnEnter()
frame:OnClick()
assert(state.hover == earlier and state.opened == 13 and state.anchor == frame)
options.folds.quests = true
assert(#build() == 1)
options.folds.quests = false
ns.preview = true
local hidden = {id = 14, title = "The Beacon", previewHidden = true}
dui:Refresh({sample, hidden, missed, earlier}, map)
list = build()
assert(#list == 6 and list[2].lines[1].text:find("Preview") and list[3].qtgID == missed.id)
assert(list[2].qtgRoom and list[3].qtgRoom and not list[5].qtgRoom)
local synthetic = {}
n.Rows.Paint(synthetic, list[2])
local peerBadge = synthetic.qtgBadge
assert(peerBadge.kind == "Button" and peerBadge.id == 11 and not peerBadge.icon.gold)
peerBadge:OnClick("LeftButton")
assert(ns.PartyFocus:FocusedID() == 11 and build()[2].qtgFocused)
peerBadge:OnClick("LeftButton")
assert(not ns.PartyFocus:FocusedID() and state.refreshes == 2)
n.Rows.Free(synthetic)
assert(not peerBadge.shown and not peerBadge.id and not synthetic.pin)
assert(not difficultyID and list[2].quest.diff[2] == .75 and not list[2].quest.id)
assert(list[2].lines[2].text == "6/6 Meat\nParty total 12/18" and list[2].lines[2].h == 28)
assert(list[5].lines[2].obj.text == "Meat" and not state.menu.show({questID = 11}))
assert(#build({groups = {}, achievements = {}, logCount = 0, logMax = 25}) == 4 and not options.emptyHeader)
ns.preview = false

-- Group only tracked quest blocks. Host controls, secure item ownership and
-- host pool keys survive the move, and a zone containing only peers disappears.
ns.active, ns.settings.partySection = true, true
sample.shared, missed.shared = true, true
q.item = {id = 101}
local solo = {id = 15, title = "Personal", state = "active", objs = {}}
local zones = {groups = {{name = "Woods", quests = {q, solo}}, {name = "Fields", quests = {ready}}},
    achievements = {}, logCount = 3, logMax = 25}
options.zoneNames = true
dui:Refresh({missed, sample}, map)
list = build(zones)
local header = list[2]
assert(#list == 6 and list[1].key == "section:quests" and header.kind == "header" and header.count == "2")
assert(dui:Status() == "DaylightUI tracker (2 party quests)")
assert(header.label == "Party quests" and list[3].quest == ready and list[4].quest == q)
assert(list[4].key == "quest:11" and list[4].item and list[4].lines[3].text == "Party total 12/18")
assert(list[5].key == "zone:Woods" and list[5].count == 1 and list[6].quest == solo)
assert(#zones.groups[1].quests == 2 and #zones.groups[2].quests == 1)
local pooled = {}
n.Rows.Paint(pooled, list[4])
assert(pooled.pin == 11 and pooled.room == options.width - n.Layout.TITLE_X - 18)
local badge = pooled.qtgBadge
assert(badge.shown and badge.kind == "Frame" and not badge.OnClick and badge.id == 11)
assert(not pooled.ring.shown and not badge.icon.gold and badge.icon.row == sample)
-- Changes to the badge alone must survive Daylight's Layout.Same check.
local selected
C_SuperTrack = {GetSuperTrackedQuestID = function() return selected end}
selected = 11
local focused = build(zones)
assert(focused[4].qtgFocused and not list[4].qtgFocused and not focused[4].qtgBehind)
sample.chain = {index = 1}
local behind = build(zones)
assert(behind[4].qtgBehind and behind[4].h == focused[4].h)
if n.Layout.Same then
    assert(not n.Layout.Same(list, focused) and not n.Layout.Same(focused, behind))
    assert(n.Layout.Same(behind, build(zones)))
end
n.Rows.Paint(pooled, behind[4])
assert(badge.icon.gold and pooled.qtgBadge == badge)
n.Rows.Dim(pooled, .35)
assert(badge.alpha == .35)
n.Rows.Dim(pooled, 1)
selected, sample.chain = nil, nil
n.Rows.Paint(pooled, list[3])
assert(badge.shown and badge.icon.ready and not pooled.ready.shown and not pooled.ring.shown and pooled.pin == 12)
n.Rows.Paint(pooled, list[4])
assert(not badge.icon.ready and not pooled.ready.shown and badge.icon.row == sample)
state.narrow, ns.pins = true, {[11] = true, [missed.id] = true}
local marked = build(zones)
local longer = marked[4]
assert(marked[3].qtgPinned and not marked[6].qtgPinned)
assert(longer.qtgPinned and longer.lines[1].h == 33 and longer.lines[2].y == list[4].lines[2].y + 17)
assert(longer.h == list[4].h + 17 and not list[4].qtgPinned)
state.narrow, ns.pins = false, {}
n.Rows.Paint(pooled, list[6])
assert(not pooled.pin and not list[6].qtgPinned, "A personal quest inherited a party control")
assert(not badge.shown and pooled.ring.shown and not badge.id)
options.folds[header.id] = true
list = build(zones)
assert(#list == 4 and list[2].folded and list[3].key == "zone:Woods" and list[4].quest == solo)
assert(dui:Status() == "DaylightUI tracker (2 party quests, folded)")
options.folds[header.id] = nil
state.prefix = true
list = build(zones)
assert(#list == 7 and list[1].key == "section:other" and list[2].key == "section:quests")
assert(list[3].key == header.key and list[3].count == "2" and list[4].quest == ready and list[5].quest == q)
state.prefix = nil

-- Source folds are independent of the Party fold. Restoring the host's
-- folds must never reveal other personal rows or change the saved values.
options.folds["zone:Woods"] = true
options.folds["zone:Fields"] = true
list = build(zones)
assert(#list == 5 and list[2].count == "2" and list[3].quest == ready and list[4].quest == q and list[4].item)
assert(list[5].key == "zone:Woods" and list[5].folded and list[5].count == 1)
assert(options.folds["zone:Woods"] and options.folds["zone:Fields"])
options.folds[header.id] = true
list = build(zones)
assert(#list == 3 and list[2].folded and list[2].count == "2" and list[3].folded and list[3].count == 1)
options.folds[header.id] = nil
options.filter, zones.zone = "zone", "Woods"
list = build(zones)
assert(#list == 4 and list[2].count == "1" and list[3].quest == q and list[4].folded and list[4].count == 1)
assert(dui:Status() == "DaylightUI tracker (1 party quest)")
zones.zone = "City"
assert(#build(zones) == 1)
assert(dui:Status():find("Daylight zone filter"))
options.filter, zones.zone = nil, nil
local personal = {groups = {{name = "Woods", quests = {solo}}}, achievements = {}, logCount = 3, logMax = 25}
list = build(personal)
assert(#list == 2 and list[2].key == "zone:Woods" and list[2].folded and list[2].count == 1)
assert(dui:Status():find("no tracked party quests"))
ns.settings.partySection = false
list = build(zones)
assert(#list == 3 and list[2].folded and list[2].count == 2 and list[3].folded and list[3].count == 1)
assert(dui:Status():find("party section off"))
ns.settings.partySection = true
options.fightOnly = true
list = build(zones)
assert(dui:Status():find("combat focus"))
for _, b in ipairs(list) do assert(b.key ~= header.key) end
options.fightOnly = nil
options.folds["zone:Woods"], options.folds["zone:Fields"] = nil, nil
options.readyLast = true
options.folds.ready = true
solo.state, solo.turnIn = "ready", "Return"
list = build(zones)
assert(#list == 5 and list[2].count == "2" and list[3].quest == ready and list[4].quest == q)
assert(list[5].key == "section:ready" and list[5].count == "1" and list[5].folded and options.folds.ready)
solo.state, solo.turnIn = "active", nil
options.folds.ready = nil
list = build(zones)
assert(#list == 6 and list[3].quest == ready and list[6].quest == solo)
options.frozen = {[11] = 2, [12] = 1, [15] = 3}
dui:Refresh({sample, missed, earlier}, map)
assert(build(zones)[3].quest == ready)
options.folds[header.id] = true
list = build(zones)
assert(list[2].folded and list[2].count == "2" and list[3].key == "zone:Woods")
options.folds[header.id] = nil
options.frozen = nil
list = build(zones)
assert(list[2].count == "3" and list[3].quest == q and list[5].qtgID == earlier.id)
-- Sort native and peer-only blocks on the same positions, including a
-- ready quest. Retain the last painted order until combat releases it.
sample.order, earlier.order, missed.order = 1, 2, 3
list = build(zones)
assert(list[3].quest == q and list[3].item and list[4].qtgID == earlier.id and list[5].quest == ready)
n.Rows.Paint(synthetic, list[4])
assert(synthetic.pin == 13 and peerBadge.shown and peerBadge.id == 13)
local toggle = ns.PartyFocus.Toggle
function ns.PartyFocus:Toggle(row, fromMap)
    assert(row == earlier and fromMap == false)
    state.toggled = true
end
peerBadge:OnEnter()
assert(state.hover == earlier)
peerBadge:OnClick("LeftButton")
assert(state.toggled)
peerBadge:OnClick("RightButton")
assert(state.opened == 13 and state.anchor == synthetic)
state.toggled, state.opened, state.locked = nil, nil, true
peerBadge:OnClick("LeftButton")
peerBadge:OnClick("RightButton")
state.locked = false
peerBadge:OnMouseDown()
ns.session = {}
peerBadge:OnClick("RightButton")
n.Rows.Paint(synthetic, list[4])
assert(not synthetic.pin and not peerBadge.id, "Host repaint reattached an old session's controls")
dui:Refresh({sample, missed, earlier}, map)
n.Rows.Paint(synthetic, list[4])
peerBadge:OnClick("LeftButton")
assert(not state.toggled and not state.opened and not synthetic.pin, "A prior party's layout was reused")
list = build(zones)
n.Rows.Paint(synthetic, list[4])
assert(peerBadge.id == 13 and peerBadge.session == ns.session and synthetic.pin == 13)
peerBadge:OnMouseDown()
ns.session = {}
dui:Refresh({sample, missed, earlier}, map)
list = build(zones)
n.Rows.Paint(synthetic, list[4])
peerBadge:OnClick("LeftButton")
assert(not state.toggled, "Releasing the mouse toggled a new party's goal")
n.Rows.Free(synthetic)
assert(not synthetic.pin and not peerBadge.shown)
ns.PartyFocus.Toggle = toggle
n.Rows.Paint(pooled, list[5])
assert(pooled.pin == 12)
options.frozen = {[11] = 1, [12] = 2, [15] = 3}
sample.order, missed.order = 3, 1
list = build(zones)
assert(list[3].quest == q and list[4].qtgID == earlier.id and list[5].quest == ready)
options.frozen = nil
list = build(zones)
assert(list[3].quest == ready and list[4].qtgID == earlier.id and list[5].quest == q and list[5].item)
sample.order, earlier.order, missed.order = nil, nil, nil
options.readyLast = false

-- The native personal block joins the party section after shared quests.
-- Its one chain note follows both objectives, including the final bar.
local retained = {id = 15, mine = true, retained = true, rank = 4, main = {index = 1},
    chainNote = "Finish chain · Stolen Booty"}
solo.objs = {{kind = "count", index = 1, text = "Brigands", have = 0, need = 12},
    {kind = "bar", index = 2, text = "Cannoneers", pct = 50}}
map[15], ns.settings.focus = retained, false
dui:Refresh({sample, missed, retained}, map)
list = build(zones)
assert(#list == 5 and list[2].count == "3" and list[3].quest == q and list[4].quest == ready)
assert(list[5].key == "quest:15" and list[5].quest == solo)
lines = list[5].lines
assert(#lines == 5 and lines[2].obj == solo.objs[1] and lines[3].obj == solo.objs[2])
assert(lines[4].kind == "bar" and lines[5].text == retained.chainNote)
options.folds[header.id] = true
assert(#build(zones) == 2)
options.folds[header.id], ns.settings.inline = nil, false
list = build(zones)
assert(#list == 5 and list[5].quest == solo and #list[5].lines == 4)
map[15], solo.objs, ns.settings.focus, ns.settings.inline = nil, {}, true, true
-- Peer-only entries belong to the group even without a recommendation or
-- any local tracked quests. The host retains its own buttons on acceptance.
local delivered = {id = 16, title = "Fenris Isle", turnedIn = true, players = {{state = "Already turned in"}}}
map[16], ns.settings.focus = delivered, false
dui:Refresh({sample, earlier, delivered}, map)
list = build({groups = {}, achievements = {}, logCount = 0, logMax = 25})
assert(#list == 4 and list[2].count == "2" and list[3].qtgID == 13 and list[4].qtgID == 16)
assert(list[3].quest.diff[2] == .75 and list[4].quest.diff[2] == .75 and not list[4].quest.state)
local accepted = {id = 13, title = "Gather kindling", state = "active", objs = {}}
list = build({groups = {{name = "Woods", quests = {accepted}}}, achievements = {}, logCount = 1, logMax = 25})
assert(#list == 4 and list[3].quest == accepted and list[4].qtgID == 16)
map[16], ns.settings.focus = nil, true
dui:Refresh({earlier, sample, missed}, map)
list = build(zones)
assert(#list == 7 and list[2].count == "3" and list[3].qtgID == earlier.id and list[4].quest == q)
earlier.outOfArea, sample.outOfArea = true, true
list = build(zones)
assert(#list == 6 and list[2].count == "1" and list[3].quest == ready)
assert(list[4].key == "zone:Woods" and list[5].quest == q and list[5].item)
missed.outOfArea, ns.settings.localPartyQuests, options.folds["zone:Woods"] = true, true, true
list = build(zones)
assert(#list == 4 and list[2].key == "zone:Woods" and list[2].folded and list[2].count == 2)
assert(list[3].key == "zone:Fields" and list[4].quest == ready and dui:Status():find("no eligible party quests here"))
missed.outOfArea, ns.settings.localPartyQuests, options.folds["zone:Woods"] = nil, nil, nil
earlier.outOfArea, sample.outOfArea = nil, nil
options.folds.quests = true
assert(#build(zones) == 1)
assert(dui:Status():find("Quests folded"))
options.folds.quests = false
ns.settings.partySection = false
list = build(zones)
assert(#list == 7 and list[2].qtgID == earlier.id and list[3].key == "zone:Woods" and list[3].count == 2)
assert(list[4].quest == q and list[6].key == "zone:Fields" and list[7].quest == ready)
options.zoneNames, q.item = false, nil
dui:Hide()
assert(not pooled.pin)
assert(dui:Status() == "DaylightUI tracker")
list, height = build()
assert(#list == 3 and height == total and list[2].lines[2].obj.text == "Meat")
assert(state.calls == 2 and not state.menu.show({questID = 11}))
state.opened = nil
frame:OnClick()
assert(not state.opened)
state.selected = false
assert(not dui:Selected())
state.selected, state.enabled = true, false
assert(not dui:Selected())
print("Daylight inline layouts and native actions passed")
