-- Run the actual renderer and clock against a pair of mock frames.
local ns, now, frames = {settings = {toasts = true, enabled = true}}, 1, {}
local combat = true
local itemID, lookups, sequenced, restricted = 47, 0, false, {}
local modules = {
    QuestieDB = {GetQuest = function(id)
        assert(id == 50 or id == 94968 or id == 962)
        lookups = lookups + 1
        return {Id = id, ObjectiveData = {{Type = "item", Id = itemID}}}
    end},
    QuestieCompat = {
        IsQuestSequenced = function() return sequenced end,
        GetItemIcon = function(id)
            if id == 47 then return 291 end
            if id == 48 then return restricted end
            error("uncached item")
        end,
    },
}
function ns:Module(name) return modules[name] end
function ns:Print(msg) error(self.Alerts.lastError or msg) end
function GetTime() return now end
function issecretvalue(v) return v == restricted end
function InCombatLockdown() return combat end
Questie = {icons = {loot = "loot", slay = "slay", glow = "glow", complete = "?", available = "!"},
    db = {profile = {trackerFontQuest = "MyFont", trackerFontOutline = "OUTLINE"}}}
function LibStub(_, optional)
    assert(optional)
    return {Fetch = function(_, kind, face) assert(kind == "font") return face end}
end
BackdropTemplateMixin, BACKDROP_TOAST_12_12 = {}, {edgeSize = 12}
local width, height = 1280, 720
UIParent = {GetHeight = function() return height end, GetWidth = function() return width end}
function UIParent:GetCenter() return width / 2, height / 2 end
function UIParent:GetEffectiveScale() return .8 end

local function noop() end
local mock = {SetShadowOffset = noop, SetShadowColor = noop, SetJustifyV = noop,
    SetBlendMode = noop, SetBackdropColor = noop, SetBackdropBorderColor = noop}
local function widget() return setmetatable({shown = true}, {__index = mock}) end
function mock:SetFont(face, size, flags) self.face, self.size, self.flags = face, size, flags end
function mock:GetFont() return self.face or "standard", self.size or 12, self.flags end
function mock:SetSize(w, h) self.w, self.h = w, h end
function mock:SetHeight(h) self.h = h end
function mock:SetWidth(w) assert(w > 0) self.w = w end
function mock:SetPoint(...) self.point = {...} end
function mock:ClearAllPoints() self.point = nil end
function mock:SetText(s) self.text = s end
function mock:SetJustifyH(a) self.align = a end
function mock:SetWordWrap(v) self.wrap = v end
function mock:SetTexture(t) assert(t and t ~= restricted) self.texture = t end
function mock:SetTexCoord(...) self.uv = {...} end
function mock:SetTextColor(...) self.color = {...} end
mock.SetVertexColor, mock.SetColorTexture = mock.SetTextColor, mock.SetTextColor
function mock:SetAlpha(a) assert(a >= 0 and a <= 1) self.alpha = a end
function mock:SetShown(v) self.shown = v end
function mock:Show() self.shown = true end
function mock:IsShown() return self.shown end
function mock:Hide()
    local visible = self.shown
    self.shown = false
    if visible and self.OnHide then self:OnHide() end
end
function mock:SetBackdrop(info) assert(info == BACKDROP_TOAST_12_12) end
function mock:SetScript(event, fn)
    if event == "OnUpdate" then self.update = fn else self[event] = fn end
end
function mock:SetScale(v) self.scale = v end
function mock:SetClampedToScreen(v) assert(v) end
function mock:EnableMouse(v) assert(not v or self.movable) self.mouse = v end
function mock:SetMovable(v) self.movable = v end
function mock:RegisterForDrag(button) assert(button == "LeftButton" and self.mouse) end
function mock:RegisterEvent(event) assert(event == "PLAYER_REGEN_DISABLED") end
function mock:StartMoving() assert(not combat and self.mouse) self.started = true end
function mock:StopMovingOrSizing() assert(self.started) self.started = false end
function mock:GetCenter() return self.x, self.y end
function mock:GetEffectiveScale() return UIParent:GetEffectiveScale() * self.scale end
function mock:SetFrameStrata(v) assert(v == "HIGH") end
function mock:GetUnboundedStringWidth() return #self.text * self.size * .57 end
mock.CreateTexture, mock.CreateFontString = widget, widget
function CreateFrame(kind, name, parent, template)
    assert(kind == "Frame" and not name and parent == UIParent)
    assert(template == "BackdropTemplate" or (DaylightUI and not template))
    assert(#frames < 3, "two normal cards and one mover at most")
    local f = widget()
    frames[#frames + 1] = f
    return f
end
local function advance(elapsed)
    now = now + elapsed
    for _, f in ipairs(frames) do
        if f.update then assert(f.shown) f:update(elapsed) end
    end
end
assert(loadfile("Alerts.lua"))("QuestieTogether", ns)
local alerts = ns.Alerts
alerts:Preview()
local first = frames[1]
assert(first.alpha == 0 and first.shown and first.icon.texture == "loot" and lookups == 0)
assert(first.title.face == "MyFont" and first.title.flags == "OUTLINE")
assert(first.note.face == "standard" and first.scope.text == "Party total")
assert(first.point[1] == "CENTER" and first.point[3] == "TOP" and first.point[4] == 0)
assert(first.point[5] == -height * .18 and not first.mouse)
local function fraction(f) return f.fill.w / f.track.w end
assert(math.abs(fraction(first) - 11/18) < .001)
advance(.08)
assert(first.alpha > 0 and first.alpha < 1 and fraction(first) > 11/18 and fraction(first) < 12/18)
advance(.55)
assert(first.alpha == 1 and math.abs(fraction(first) - 12/18) < .001 and first.spark.shown)
advance(2.9)
assert(first.alpha < 1 and first.alpha > 0)
advance(.4)
assert(not first.update and not first.shown and not first.card)

local item = {title = ("Long title "):rep(15), kind = "item", index = 1, id = 50, note = ("Long name "):rep(9),
    short = "4 players +6", have = 12, need = 18, previous = 6, count = "12/18 *", objective = "Bear meat", scope = "3 reporting"}
ns:Toast(item)
assert(first.icon.texture == 291 and first.icon.uv[1] > 0 and first.note.text == item.short)
assert(first.count.text == "12/18 *" and first.scope.text == "3 reporting")
assert(first.count.w + first.objective.w < first.title.w and first.note.w == first.objective.w)
assert(not first.title.wrap and not first.note.wrap and first.count.align == "RIGHT")
for _, id in ipairs({48, 49}) do
    itemID = id
    ns:Toast(item)
    assert(first.icon.texture == "loot" and first.icon.uv[1] == 0 and #frames == 1)
end
sequenced = true
ns:Toast(item)
assert(lookups == 3 and first.icon.texture == "loot")
alerts:Request({id = 50, title = "Quest"}, "Rowan")
local second = frames[2]
assert(second.icon.texture == "!" and second.count.text == "" and second.scope.text == "")
assert(not second.track.shown and not second.fill.shown and not second.spark.shown)
assert(first.shown and second.shown and second.point[5] - first.point[5] > first.h)
alerts:Preview("kill")
assert(first.icon.texture == "slay" and first.count.text == "3/5" and first.fill.shown)
advance(1)
assert(math.abs(fraction(first) - 3/5) < .001)
alerts:Preview("ready")
advance(.8)
assert(second.icon.texture == "?" and second.objective.text == "Ready to turn in")
assert(second.fill.color[2] > second.fill.color[1] and fraction(second) == 1)
alerts:Reset()
for _, f in ipairs(frames) do assert(not f.shown and not f.update and not f.card) end

-- Keep the objective art, names and final total on the success card.
-- The same frame must lose its success colors on the next ordinary gain.
local finished = {kind = "item", id = 50, index = 1, title = "Rear Guard Patrol",
    objective = "Riptear's Heart", complete = true, scope = "Objective complete",
    note = "You, Rowan +2", count = "2/2", previous = 0, have = 2, need = 2}
sequenced, itemID = false, 47
ns:Toast(finished)
advance(.7)
local success = first.card == finished and first or second
assert(success.scope.text == "Objective complete" and success.count.text == "2/2")
assert(success.objective.text == finished.objective and success.note.text == finished.note)
assert(success.icon.texture == 291 and fraction(success) == 1)
for _, region in ipairs({success.count, success.scope, success.objective, success.fill, success.rim}) do
    assert(region.color[2] > region.color[1])
end
ns:Toast(item)
assert(success.card == item and success.scope.text == "3 reporting")
assert(success.count.color[1] > success.count.color[2] and success.fill.color[1] > success.fill.color[2])
alerts:Reset()

-- Run three successive Eye of Mugg contributions through the goal model,
-- notification queue and the same live frame. Two dungeon slots have no log.
assert(loadfile("Goals.lua"))("QuestieTogether", ns)
local function dungeonLoot(themed)
    local adapter = {Parents = function() return {} end}
    local function pickup(n, known)
        local members = {}
        for i = 1, 5 do
            local quest
            if i <= 3 then
                quest = {title = "Eye of Mugg", ready = n >= i, objectives = {
                    {kind = "item", label = "Eye of Mugg", need = 1, have = n >= i and 1 or 0, done = n >= i}}}
            end
            members[i] = {key = tostring(i), name = "Player " .. i, unit = i == 1 and "player" or ("party" .. (i-1)),
                status = "live", complete = i <= 3 or known, quests = {[94968] = quest}}
        end
        local _, rows = ns.Goals.Build(members, adapter, "shared")
        alerts:Compare(ns.byID, rows)
        ns.byID = rows
        advance(2.6)
        alerts:Tick()
        advance(.65)
    end
    ns.byID = {}
    pickup(0, false)
    local previous
    for i = 1, 3 do
        pickup(i, false)
        local frame
        for _, f in ipairs(frames) do
            if f.shown and f.card then assert(not frame) frame = f end
        end
        assert(frame and (not previous or frame == previous) and not alerts.lastError)
        assert(frame.count.text == i .. "/3 *" and frame.objective.text == "Eye of Mugg")
        assert(not ns.byID[94968].ready and not frame.card.complete)
        if i < 3 then
            assert(frame.scope.text == "Party total" and not frame.card.reportedComplete)
            assert(frame.count.color[1] > frame.count.color[2])
        else
            assert(frame.card.reportedComplete and frame.duration == 5)
            assert(frame.scope.text == (themed and "3 done" or "Reported complete"))
            local bar = themed and frame.bar.tint or frame.fill.color
            assert(bar[2] > bar[1] and frame.count.color[2] > frame.count.color[1])
            assert((themed and frame.bar.value or fraction(frame)) == 1)
        end
        previous = frame
    end
    -- When the two remaining logs finally confirm absence, avoid a second
    -- toast for the same pickup while the completed card is visible.
    local last = previous.card
    pickup(3, true)
    assert(ns.byID[94968].ready and previous.card == last and previous.shown)
    alerts:Reset()
end
-- Watch a teammate pick the last Serpentbloom. Two other players have
-- the quest but no readable counters, so only three contribute to 30/30.
local function serpentbloom(themed)
    local members = {}
    for i = 1, 5 do
        local q = {title = "Serpentbloom", objectives = {}}
        if i <= 3 then
            q.objectives[1] = {kind = "item", label = q.title, need = 10, have = 10}
        else
            q.source = "membership"
        end
        members[i] = {key = "p" .. i, name = "Player " .. i, unit = i == 1 and "player" or "party" .. (i-1),
            status = i <= 3 and "live" or "questie", complete = i <= 3, quests = {[962] = q}}
    end
    local function pickup(n)
        members[3].quests[962].objectives[1].have = n
        local _, rows = ns.Goals.Build(members, {Parents = function() return {} end}, "shared")
        alerts:Compare(ns.byID, rows)
        ns.byID = rows
        advance(2.6)
        alerts:Tick()
        advance(.65)
        for _, f in ipairs(frames) do if f.shown and f.card then return f end end
    end
    ns.byID = {}
    assert(not pickup(8))
    local f = assert(pickup(9))
    assert(f.count.text == "29/30 *" and f.count.color[1] > f.count.color[2])
    assert(f.scope.text == "3 reporting" and not f.card.reportedComplete)
    assert(pickup(10) == f and f.count.text == "30/30 *" and f.card.note == "Player 3 +1")
    assert(f.card.reportedComplete and not f.card.complete and f.duration == 5)
    assert(f.scope.text == (themed and "3 done" or "3 done, 2 unknown"))
    local bar = themed and f.bar.tint or f.fill.color
    for _, c in ipairs({bar, f.count.color, f.scope.color, f.objective.color}) do assert(c[2] > c[1]) end
    assert(not ns.byID[962].ready and not ns.byID[962].main.complete)
    alerts:Reset()
end
dungeonLoot(false)
serpentbloom(false)

width, height = 370, 560
ns:Toast(item)
ns:Toast({id = 50, kind = "ready", title = "Quest", objective = "Ready to turn in",
    note = "You, Rowan", count = "2/2", have = 2, need = 2})
local visible = 0
for _, f in ipairs(frames) do
    if f.shown then
        visible = visible + 1
        assert(f.card.kind == "ready" and f.scale * f.w < width and f.scale * -f.point[5] < height / 2)
    end
end
assert(visible == 1)
advance(5.1)
ns.settings.toasts = false
ns:Toast(item)
assert(not first.shown and not second.shown and not alerts.lastError)

function ns:Print(msg) assert(not self.Alerts.lastError, self.Alerts.lastError) self.msg = msg end
ns.settings.toasts = true
alerts:Move()
assert(#frames == 2 and ns.msg:find("combat"))
combat = false
width, height = 1280, 560
alerts:Move()
local mover = frames[3]
assert(mover.shown and mover.mouse and mover.scale < 1 and not mover.update)
advance(10)
assert(mover.shown and math.abs(mover.point[5] * mover.scale + height * .18) < .001)
mover:OnDragStart()
ns:Toast(item)
local live = first.shown and first or second
assert(mover.started and live.shown and not live.mouse and not live.movable and not mover.update)
assert(mover.point[5] - live.point[5] > mover.h)
mover.x, mover.y = width * .75 / mover.scale, height * .9 / mover.scale
mover:OnDragStop()
local pos = ns.settings.toastPosition
assert(not mover.started and not mover.shown and ns.msg:find("saved"))
assert(math.abs(pos.x - .75) < .001 and math.abs(pos.y - .1) < .001)
assert(math.abs(live.point[4] * live.scale - width / 4) < .001)
assert(math.abs(live.point[5] * live.scale + height / 10) < .001)
-- At a different resolution the second alert belongs below the first.
width, height = 1600, 900
alerts:Preview("kill")
local newest = live == first and second or first
assert(math.abs(newest.point[4] - 400) < .001 and math.abs(newest.point[5] + 90) < .001)
assert(newest.point[5] - live.point[5] > live.h and not newest.mouse)
alerts:Move()
mover:OnMouseDown("RightButton")
assert(not mover.shown and ns.settings.toastPosition == pos)
alerts:Move()
mover:OnDragStart()
combat = true
mover:OnEvent("PLAYER_REGEN_DISABLED")
mover:OnDragStop()
assert(not mover.shown and not mover.started and ns.settings.toastPosition == pos)
combat = false
alerts:Move()
alerts:Move()
assert(not mover.shown)
alerts:ResetPosition()
assert(not ns.settings.toastPosition and newest.point[4] == 0 and newest.point[5] == -height * .18)
alerts:Move()
alerts:Reset()
assert(not mover.shown and not newest.shown and #frames == 3)

-- HUD Edit Mode can load after login. It owns the duration of the sample,
-- while each completed drag persists without a Blizzard layout write.
local handlers = {}
EventRegistry = {RegisterCallback = function(_, event, callback, owner)
    assert(owner == alerts and not handlers[event])
    handlers[event] = function() callback(owner) end
end}
alerts:SetupPlacement()
alerts:SetupPlacement()
local enter, leave = handlers["EditMode.Enter"], handlers["EditMode.Exit"]
assert(enter and leave and not mover.shown)
enter()
assert(mover.shown and mover.mouse and mover.editor == "hud" and not mover.update)
assert(mover.note.text:find("reset") and mover.objective.text:find("save"))
for _, v in ipairs({.65, .35}) do
    mover:OnDragStart()
    enter()
    assert(mover.started and mover.dragging)
    mover.x, mover.y = width * v, height * .7
    mover:OnDragStop()
    local saved = ns.settings.toastPosition
    assert(mover.shown and not mover.dragging)
    assert(math.abs(saved.x - v) < .001 and math.abs(saved.y - .3) < .001)
end
alerts:Preview()
local active = first.shown and first or second
assert(mover.shown and not active.mouse and active.point[5] > mover.point[5])
local saved = ns.settings.toastPosition
mover:OnDragStart()
leave()
mover:OnDragStop()
assert(not mover.shown and not mover.started and ns.settings.toastPosition == saved)
assert(math.abs(active.point[5] + height * .3) < .001)
enter()
alerts:Reset() -- roster changes cannot dismiss an active editor
assert(mover.shown and not active.shown)
mover:OnMouseDown("RightButton")
assert(not ns.settings.toastPosition and mover.shown and mover.point[5] == -height * .18)
ns.settings.toasts = false
alerts:RefreshPlacement()
assert(not mover.shown)
ns.settings.toasts = true
alerts:RefreshPlacement()
assert(mover.shown)
mover:OnDragStart()
combat = true
mover:OnEvent("PLAYER_REGEN_DISABLED")
leave()
combat = false
alerts:SetupPlacement()
assert(not mover.shown and not mover.dragging and not ns.settings.toastPosition)
alerts:Move()
assert(mover.shown and mover.note.text:find("cancel") and not mover.editor)
mover:OnMouseDown("RightButton")
assert(not mover.shown and #frames == 3)
-- At 1080 UI units both cards fit above the screen center with the older
-- one above the newest. The newest stays at 18% in either stack direction.
width, height = 1920, 1080
alerts:Preview()
alerts:Preview("kill")
local top = math.max(first.point[5], second.point[5])
local bottom = math.min(first.point[5], second.point[5])
assert(first.shown and second.shown and bottom == -height * .18)
assert(top - bottom > first.h and top + first.h / 2 <= 0)

-- The optional skin works with just the core API, even if loaded after the
-- first preview. Unknown or incomplete APIs leave the original cards alone.
alerts:Reset()
DaylightUI = {API = {major = 2}}
alerts:Preview()
DaylightUI.API.major = 1
alerts:Preview()
assert(#frames == 3 and not alerts.lastError)
local palette = {TITLE = {1, 1, 1}, TEXT = {.9, .9, .9}, LABEL = {.8, .7, .6}, GOOD = {.5, .85, .5}}
local changed, accent, motion, calls = nil, .2, true, 0
local api = DaylightUI.API
function api.On(name, fn, owner)
    assert(name == "StyleChanged" and owner == "QuestieTogether")
    changed, calls = fn, calls + 1
end
function api.Skin(f, opts) assert(opts.window) f.skin = true return {} end
function api.Colors() return palette end
function api.Accent() return accent, .4, .7 end
function api.MotionOn() return motion end
function api.Media(file) return "theme/" .. file end
function api.Text(parent, size, align)
    assert(parent.skin)
    local label = widget()
    label:SetFont("Daylight", ({head = 15, body = 13, small = 12, title = 18})[size] * 1.6)
    label:SetJustifyH(align)
    return label
end
function api.Bar()
    local bar = widget()
    function bar:SetMinMaxValues(low, high) assert(low == 0 and high == 1) end
    function bar:SetValue(v) assert(v >= 0 and v <= 1) self.value = v end
    return bar
end
frames = {}
alerts:Preview()
local themed = frames[1]
assert(not alerts.lastError and themed.shown, alerts.lastError)
assert(not first.shown and not second.shown and not themed.mouse and not themed.bar.mouse)
assert(themed.daylight == api and themed.title.face == "Daylight" and not themed.fill and not themed.rim)
assert(themed.icon.texture == "theme/objective-loot.png" and themed.count.color[1] == accent)
assert(themed.note.w + themed.count.w < themed.w - 86)
assert(-themed.note.point[5] + themed.note.h < themed.h - themed.bar.h - themed.bar.point[5])
assert(math.abs(themed.bar.value - 11/18) < .001)
advance(.3)
assert(themed.bar.value > 11/18 and themed.bar.value < 12/18)
local start = themed.start
accent, motion = .65, false
changed()
assert(themed.start == start and themed.count.color[1] == accent and themed.alpha == 1)
assert(math.abs(themed.bar.value - 12/18) < .001)
sequenced, itemID = false, 47
ns:Toast(item)
local loot = frames[2]
assert(loot.icon.texture == 291 and loot.icon.color[1] == 1 and loot.icon.uv[1] > 0)
DaylightUI.Style = {
    SetBarGradient = function(bar, on) bar.gradient = on end,
    SetBarColor = function(bar, ...) bar.tint = {...} end,
}
ns:Toast(finished)
assert(loot.scope.text == "Complete" and loot.count.text == "2/2") -- enlarged fonts
assert(loot.bar.value == 1 and loot.bar.gradient == false and loot.bar.tint[2] == palette.GOOD[2])
assert(loot.count.color[1] == palette.GOOD[1] and loot.objective.color[2] == palette.GOOD[2])
ns:Toast(item)
assert(loot.bar.gradient and loot.bar.tint[2] == 1 and loot.count.color[1] == accent)
alerts:Preview("kill")
assert(themed.icon.texture == "theme/objective-kill.png" and themed.bar.value == 3/5)
alerts:Preview("ready")
assert(loot.icon.texture == "theme/quest-ready.png" and loot.icon.uv[1] == 0)
assert(loot.bar.value == 1 and loot.objective.color[2] == palette.GOOD[2])
alerts:Request({id = 123, title = "Request"}, "Rowan")
assert(not themed.bar.shown and themed.icon.texture == "theme/ui-mail.png")
alerts:Move()
local sample = frames[3]
sample:OnDragStart()
accent = .75
changed()
assert(sample.dragging and sample.mouse and sample.count.color[1] == accent and calls == 1)
alerts:Reset()
assert(not sample.shown and not sample.started and not alerts.lastError)
dungeonLoot(true)
serpentbloom(true)

-- A failed theme call should fall back to the graphical Questie card once,
-- with no extra frames or handlers accumulated on subsequent notifications.
frames = {}
api.Colors = function() error("incompatible theme") end
alerts:Preview("kill")
local classic = frames[1]
assert(alerts.lastError:find("incompatible theme") and classic.shown and not classic.daylight)
assert(classic.icon.texture == "slay" and classic.fill.shown and classic.count.text == "3/5")
alerts:Preview("kill")
changed()
assert(#frames == 1 and classic.shown and calls == 1)
print("Framed party notifications, item art, animation, stacking and cleanup passed")
