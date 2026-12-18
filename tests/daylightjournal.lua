-- The journal is independent of the DaylightUI tracker. It can be enabled
-- or disabled while the map stays open.
local ns = {settings = {inline = true, partySection = true}, session = {}, active = true, rows = {}, byID = {}}
assert(loadfile("PartyFocus.lua"))("QuestieTogether", ns)
assert(loadfile("DaylightJournal.lua"))("QuestieTogether", ns)
local journal = ns.DaylightJournal
journal:Refresh()
assert(not journal:Visible())

local function noop() end
local inCombat, deferred, opened, fills, transitions = false, nil, nil, 0, 0
function InCombatLockdown() return inCombat end
function CreateFrame(kind, _, parent)
    assert(parent and kind == "Button" and not inCombat)
    local b = {RegisterForClicks = noop, visible = true}
    function b:CreateTexture() return {SetAllPoints = noop, SetColorTexture = noop} end
    function b:SetScript(k, fn) self[k] = fn end
    function b:IsVisible() return self.visible end
    return b
end
local function text()
    return {SetPoint = noop, SetWordWrap = noop, SetText = function(t, s) t.value = s end,
        GetText = function(t) return t.value end}
end
local stack = {offset = 94, pieces = {}, child = {}}
function stack:Scrolled() return self.offset end
function stack:Begin()
    for _, b in ipairs(self.pieces) do
        if b.OnHide then b:OnHide(); b.visible = false end
    end
    self.pieces, self.offset, self.y = {}, 0, 0
end
function stack:End() self.height = self.y end
function stack:ScrollTo(v) self.offset = math.max(0, math.min(self.height - 50, v)) end
function stack:Section(title, opts)
    local b = self:Piece("section", nil, 26, 8, "section:" .. title)
    b.title, b.value = title, opts.value
end
function stack:Piece(kind, make, height, gap, key)
    if kind == "qtgParty" then assert(height > 22 and gap == 0) end
    local b = make and make(self.child) or {}
    if #self.pieces > 0 then self.y = self.y + gap end
    b.stackY, b.stackKey = self.y, key
    b.ClearAllPoints, b.GetHeight = noop, function() return height end
    function b:SetPoint(_, parent, _, x, y)
        assert(parent == stack.child and x == 0 and y == -self.stackY)
    end
    self.pieces[#self.pieces + 1], self.y = b, self.y + height
    return b
end
local f = {shown = true, visible = true, list = {stack = stack}}
function f:IsShown() return self.shown end
function f:IsVisible() return self.shown and self.visible end
local host = {S = {page = "list", query = ""}, frame = f}
local quests = {{id = 1, watched = true}, {id = 2}}
local data, reads, folded = nil, 0, {}
function host.Read()
    reads = reads + 1
    return {count = #quests, max = 40, groups = #quests > 0 and {{name = "The woods", quests = quests}} or {}}
end
function host.Refresh()
    data = host.Read()
    if host.S.page == "list" then host.FillList(false) end
end
function host.FillList()
    fills = fills + 1
    local keep = stack:Scrolled()
    stack:Begin()
    for _, g in ipairs(data.groups) do
        local z = stack:Piece("zone", nil, 26, 8, "zone:" .. g.name)
        z.zone, z.chevAt, z.count = g.name, folded[g.name] and 1 or 0, text()
        if folded[g.name] then
            z.count:SetText(tostring(#g.quests))
        else
            for _, q in ipairs(g.quests) do
                local b = stack:Piece("quest", nil, 40, 0, "quest:" .. q.id)
                b.quest = q
            end
        end
    end
    if #stack.pieces == 0 then stack:Piece("text", nil, 20, 0, "text:No quests yet.") end
    stack:End()
    stack:ScrollTo(keep)
end
local function expect(keys)
    local got, y = {}, 0
    for _, b in ipairs(stack.pieces) do
        got[#got + 1] = b.stackKey
        assert(b.stackY >= y)
        y = b.stackY + b:GetHeight()
    end
    assert(stack.height == y and data.count == #quests and data.max == 40)
    assert(table.concat(got, ",") == keys, table.concat(got, ","))
end
function host.Apply(on) f.shown = on end
function host.Tip(b) GameTooltip.owner = b end
local view = {}
function view.Wrap(tbl, key, fn)
    assert(tbl == host and (key == "FillList" or key == "Read"))
    local orig = tbl[key]
    tbl[key] = function(...) return fn(orig, ...) end
    return true
end
function view.Hook(tbl, key, fn)
    local orig = tbl[key]
    tbl[key] = function(...) orig(...); fn(...) end
    return true
end
DaylightUI = {
    L = {["No quests yet."] = "No quests yet."},
    API = {major = 1, For = function() return view end},
    GetModule = function(_, k) assert(k == "Quests") return {ns = {Journal = host}} end,
    Style = {SIZE = {body = 13, small = 11}, Text = text},
    AfterCombat = function(fn) deferred = fn end,
}
GameTooltip = {
    Hide = function(t) t.owner = nil end, GetOwner = function(t) return t.owner end,
    IsShown = function() return true end, AddLine = noop, Show = noop,
}
function ns:QuestTitle(row) return "[19] " .. row.title end
function ns:PartyText(row) return row.hint end
function ns:ShowTooltip(b, row) GameTooltip.owner, GameTooltip.row = b, row end
function ns.AddPartySummary(t, row) t.summary = row end
function ns:Open(id, b) opened = {id, b} end
ns.MapLog = {Refresh = function() transitions = transitions + 1 end}
local mine = {id = 1, mine = true, shared = true, title = "Meat", reason = "Shared"}
local prior = {id = 3, title = "Kindling", hint = "Mira needs 2 more", players = {{state = "Not in log"}}}
local unknown = {id = 4, title = "The Beacon", previewHidden = true, players = {{state = "Unknown"}}}
ns.rows, ns.byID = {mine, prior, unknown}, {[1] = mine, [3] = prior, [4] = unknown}
journal:Refresh()
local regular = "zone:The woods,quest:1,quest:2"
local party = "zone:Party quests,quest:1,qtg:3,zone:The woods,quest:2"
expect(party)
assert(journal:Visible() and stack.offset == 94)
local original = stack.pieces[2]
assert(original.quest == quests[1] and original.quest.watched and #quests == 2)
local button = stack.pieces[3]
assert(not button.quest and not button.zone and button.stackKey == "qtg:3")
assert(button.title.value == "[19] Kindling" and button.detail.value == prior.hint)
button:OnEnter()
assert(GameTooltip.row == prior)
button:OnClick()
assert(opened[1] == 3 and opened[2] == button)
prior.hint = "Mira needs 1 more"
prior.turnedIn, prior.players[1].state = true, "Already turned in"
journal:Refresh()
expect(party)
prior.turnedIn, prior.players[1].state = false, "Not in log"
assert(fills == 1 and reads == 1 and button.detail.value == prior.hint)
host.Tip(original)
assert(GameTooltip.summary == mine)
GameTooltip.summary, mine.shared = nil, false
host.Tip(original)
assert(not GameTooltip.summary)
mine.levelNote = "Mira needs level 22 to accept this quest."
host.Tip(original)
assert(GameTooltip.summary == mine)
GameTooltip.summary, mine.levelNote = nil, nil
mine.hasTurnIns = true
host.Tip(original)
assert(GameTooltip.summary == mine)
GameTooltip.summary, mine.hasTurnIns = nil, nil
mine.explanation = "You need this step to join Mira on Stolen Booty."
host.Tip(original)
assert(GameTooltip.summary == mine)
mine.shared, mine.explanation = true, nil

-- Leave search and quest details to Daylight. Back uses current membership.
host.S.query = "K"
host.FillList(false)
journal:Refresh()
expect("zone:Party quests,quest:1,zone:The woods,quest:2")
assert(fills == 2)
host.S.query, host.S.page = "", "quest"
mine.outOfArea = true
journal:Refresh()
assert(fills == 2 and reads == 2 and host.S.page == "quest")
host.S.page = "list"
host.FillList(true)
expect("section:Party quests,qtg:3," .. regular)
mine.outOfArea = nil
journal:Refresh()
expect(party)

-- Separate zone folds and local filters. Folded peers don't cause a refill
-- every time new objective counts arrive.
folded["The woods"] = true
host.FillList()
expect("zone:Party quests,quest:1,qtg:3,zone:The woods")
folded["Party quests"] = true
host.FillList()
expect("zone:Party quests,zone:The woods")
local before = fills
journal:Refresh()
assert(stack.pieces[1].count.value == "2" and fills == before)
prior.outOfArea = true
journal:Refresh()
assert(stack.pieces[1].count.value == "1")
folded = {}
host.FillList()
expect("zone:Party quests,quest:1,zone:The woods,quest:2")
ns.settings.partySection = false
journal:Refresh()
expect(regular)
ns.settings.partySection, prior.outOfArea = true, nil
journal:Refresh()
expect(party)

-- A new acceptance in the game's log wins even before QT sees it.
quests[3] = {id = 3}
host.Refresh()
expect("zone:Party quests,quest:1,zone:The woods,quest:2,quest:3")
prior.mine, prior.shared = true, true
journal:Refresh()
expect("zone:Party quests,quest:1,quest:3,zone:The woods,quest:2")
prior.mine, prior.shared, quests[3] = nil, nil, nil
journal:Refresh()
expect(party)

-- A peer-only quest is also valid with an entirely empty personal log.
local saved = quests
quests = {}
host.Refresh()
expect("section:Party quests,qtg:3")
quests = saved
host.Refresh()
local stale = stack.pieces[3]
ns.session, ns.active, ns.preview = {}, false, true
opened = nil
stale:OnClick()
assert(not opened)
journal:Refresh()
expect("section:Party quests (Preview),qtg:1,qtg:3," .. regular)
assert(stack.pieces[2].detail.value == "Shared" and stack.pieces[3].qtgID == 3)
inCombat = true
ns.preview, ns.rows, ns.byID = false, {}, {}
journal:Refresh()
assert(deferred)
stack.pieces[3]:OnClick()
assert(not opened)
inCombat = false
deferred()
expect(regular)
assert(not GameTooltip.owner or GameTooltip.owner == original)
host.Apply(false)
assert(not journal:Visible() and transitions == 1)
host.Apply(true)
assert(journal:Visible() and transitions == 2)
expect(regular)
print("Daylight map journal, search, scroll and cleanup passed")
