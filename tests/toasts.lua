-- Run the actual renderer and clock against a pair of mock frames.
local ns, now, frames = {settings = {toasts = true, enabled = true}}, 1, {}
local combat = true
local itemID, lookups, sequenced, restricted = 47, 0, false, {}
local modules = {
    QuestieDB = {GetQuest = function(id)
        assert(id == 50 or id == 94968 or id == 95697 or id == 962)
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
    SetBackdropColor = noop, SetBackdropBorderColor = noop}
local function widget() return setmetatable({shown = true}, {__index = mock}) end
function mock:SetFont(face, size, flags) self.face, self.size, self.flags = face, size, flags end
function mock:GetFont() return self.face or "standard", self.size or 12, self.flags end
function mock:SetSize(w, h) self.w, self.h = w, h end
function mock:SetHeight(h) self.h = h end
function mock:SetWidth(w) assert(w > 0) self.w = w end
function mock:GetWidth() return self.w end
function mock:GetHeight() return self.h end
function mock:SetPoint(...) self.point = {...} end
function mock:ClearAllPoints() self.point = nil end
function mock:SetText(s) self.text = s end
function mock:SetTextScale(scale) self.textScale = scale end
function mock:SetJustifyH(a) self.align = a end
function mock:SetWordWrap(v) self.wrap = v end
function mock:SetTexture(t) assert(t and t ~= restricted) self.texture = t end
function mock:SetBlendMode(mode) self.blend = mode end
function mock:SetTexCoord(...) self.uv = {...} end
function mock:SetTextColor(...) self.color = {...} end
mock.SetVertexColor, mock.SetColorTexture = mock.SetTextColor, mock.SetTextColor
function mock:SetAlpha(a) assert(a >= 0 and a <= 1) self.alpha = a end
function mock:SetShown(v) self.shown = not not v end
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
function mock:GetUnboundedStringWidth()
    local visible = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #visible * (self.size or 12) * .57 * (self.textScale or 1)
end
function mock:CreateTexture(name, layer, template, sublevel)
    local region = widget()
    region.layer, region.sublevel = layer, sublevel or 0
    return region
end
mock.CreateFontString = widget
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
local function effectsOff(...)
    for i = 1, select("#", ...) do
        local fx = select(i, ...)
        assert(not fx.gain.shown and not fx.edge.shown and not fx.shimmer.shown, "Unexpected bar animation")
    end
end
local function meter(f, personal)
    local track = personal and (f.personalBar or f.personalTrack) or (f.bar or f.track)
    local fill = personal and f.personalFill or f.fill
    local value = f.daylight and track.value or fill.shown and fill.w / track.w or 0
    return track, value, personal and f.personalFX or f.partyFX
end
-- A check belongs to the visible fill, not the final number printed while
-- the bar is still moving. Hidden rows must drop the shine as well.
local function checkmark(f, personal, size, lit)
    local mark = personal and f.check or f.partyCheck
    local light = personal and f.checkGlow or f.partyCheckGlow
    assert(mark.shown == (size ~= nil))
    if not size then assert(not light.shown) return end
    assert(mark.w == mark.h and math.abs(mark.w - size) < .1)
    if lit ~= nil then assert(light.shown == lit) end
    if lit then
        local p = light.point
        assert(p[1] == "CENTER" and p[2] == mark and p[3] == "CENTER")
        assert(light.layer == mark.layer and light.sublevel < mark.sublevel)
        assert(light.alpha > 0 and light.color[2] > light.color[1] and light.color[2] > light.color[3])
    end
end
local function span(region, track)
    local p = region.point
    assert(region.shown and p[1] == "TOPLEFT" and p[2] == track and p[3] == "TOPLEFT" and p[5] == 0)
    assert(region.h == track.h and region.w > 0 and p[4] >= 0 and p[4] + region.w <= track.w + .001)
    return p[4], p[4] + region.w
end
local function advancing(f, personal, previous, target)
    local track, value, fx = meter(f, personal)
    assert(value > previous and value < target and not fx.shimmer.shown)
    local left, right = span(fx.gain, track)
    assert(math.abs(left - previous * track.w) < .001 and math.abs(right - value * track.w) < .001)
    local a, b = span(fx.edge, track)
    assert(fx.edge.w <= 2 and a >= left - .001 and math.abs(b - right) < .001)
    assert(fx.gain.alpha > 0)
    return fx.gain.alpha
end
local function sweep(f, personal)
    local track, value, fx = meter(f, personal)
    assert(value == 1 and not fx.edge.shown)
    local s = fx.shimmer
    local left, right = span(s, track)
    assert(s.texture:match("ToastShimmer%.tga$") and s.uv[1] >= 0 and s.uv[1] < s.uv[2] and s.uv[2] <= 1)
    assert(s.uv[3] == 0 and s.uv[4] == 1)
    return left, right, s.uv[1], s.uv[2]
end
local function badge(f, amount, settled)
    local edge, back, label = f.badgeEdge, f.badgeBack, f.badge
    local visible = amount ~= nil
    assert(label.shown == visible and edge.shown == visible and back.shown == visible)
    if not visible then return end
    local gain = "+" .. amount
    assert(label.text == gain and f.card.gain == amount)
    assert(not f.note.text:find("%+%d+") and f.card.note:sub(-#gain) == gain and not f.card.note:find("|c", 1, true))
    local p = edge.point
    assert(p[1] == "BOTTOMRIGHT" and p[2] == f and p[3] == "TOPLEFT")
    assert(p[4] == (f.daylight and 64 or 76) and p[4] >= edge.w)
    assert(f.title.point[4] - p[4] >= 12, "Gain badge too close to text")
    if settled then assert(not f.popping and p[5] == (f.daylight and -81 or -86)) end
    for _, region in ipairs({label, back}) do
        local center = region.point
        assert(center[1] == "CENTER" and center[2] == edge and center[3] == "CENTER")
        assert((center[4] or 0) == 0 and (center[5] or 0) == 0)
    end
    assert(edge.w > back.w and edge.h > back.h and back.w >= label.w and label.w >= label:GetUnboundedStringWidth())
    for i = 1, 3 do
        assert(label.color[i] > back.color[i] and edge.color[i] == f.count.color[i])
    end
end
local function previewBadge(f)
    badge(f, 1)
    local r, g, b = f.note.text:match("^|cff(%x%x)(%x%x)(%x%x)Mira|r$")
    assert(r and tonumber(r, 16) < tonumber(g, 16) and tonumber(g, 16) < tonumber(b, 16))
    assert(f.card.note == "Mira +1")
end
local function killPreview(f)
    badge(f, 1)
    assert(f.count.text == "3/5" and f.personalLabel.text == "5/5")
    assert(f.note.shown and f.note.text:match("^|cff%x%x%x%x%x%xYou|r$"))
    assert(f.card.note == "You +1" and #f.card.contributors == 1 and f.card.contributors[1].unit == "player")
end
local function completion(f, amount, settled)
    badge(f, amount, settled)
    assert(not f.card.contributors and f.card.gain == amount)
    assert(f.card.note == (amount and "+" .. amount or ""))
    assert(not f.note.shown and f.note.text == "")
end
local function rimBounds(f)
    if f.daylight then return .22, .72 end
    return .28, .88
end
local function glow(f)
    local center = f.daylight and f.icon.point[4] or f.rim.point[4] + f.rim.w / 2
    local rest, limit = f.daylight and 56 or 72, f.daylight and 62 or 80
    local rim = f.rimGlow
    assert(f.halo.shown and f.halo.w >= rest and f.halo.w <= limit)
    assert(f.halo.texture:find("Interface\\AddOns\\QuestieTogether\\", 1, true) == 1)
    assert(f.halo.texture:match("ToastGlow%.tga$") and f.pulse.texture == f.halo.texture)
    assert(rim.shown and rim.w == limit and rim.texture == f.halo.texture:gsub("ToastGlow", "ToastRim"))
    assert(f.halo.layer == "ARTWORK" and f.icon.layer == "ARTWORK" and f.halo.sublevel < f.icon.sublevel)
    assert(rim.layer == "OVERLAY" and rim.sublevel == -5)
    assert(f.pulse.layer == "OVERLAY" and f.badgeEdge.layer == "OVERLAY")
    assert(rim.sublevel < f.pulse.sublevel and f.pulse.sublevel < f.badgeEdge.sublevel)
    for i = 1, 3 do assert(rim.color[i] == f.halo.color[i]) end
    local low, high = rimBounds(f)
    assert(rim.alpha >= low - .001 and rim.alpha <= high + .001)
    for _, region in ipairs({f.halo, rim, f.pulse}) do
        local p = region.point
        assert(region.blend == "ADD")
        assert(p[1] == "CENTER" and p[2] == f.icon and p[3] == "CENTER")
        assert((p[4] or 0) == 0 and (p[5] or 0) == 0 and region.w == region.h)
        -- The outer six pixels of the 128px texture are fully transparent.
        local radius = region.w * (64 - 6) / 128
        assert(f.title.point[4] - center - radius >= 9.5, "Icon glow overlaps the text column")
    end
    assert(not f.pulse.shown or (f.card and f.card.localCredit and not f.still))
    return f.halo.alpha, f.halo.w, rim.alpha
end
local function resting(f, alpha)
    local current, size = glow(f)
    assert(not f.pulse.shown and size == (f.daylight and 56 or 72))
    assert(math.abs(f.rimGlow.alpha - rimBounds(f)) < .001)
    if alpha then assert(current == alpha) end
    return current
end
-- Sample by elapsed time so the test is independent of frame rate and of
-- the earlier, shorter badge animation. Only the outer light should repeat.
local function cycles(f, period, count)
    local minAlpha, maxAlpha = rimBounds(f)
    local function at(t)
        local dt = f.start + t - now
        assert(dt > 0)
        advance(dt)
        assert(f.shown and f.filled and not f.pulse.shown)
        if t > 1 then effectsOff(f.partyFX, f.personalFX) end
        return glow(f)
    end
    for cycle = 1, count do
        local peak = .28 + period * cycle
        local low, small, dim = at(peak - period / 2)
        local mid, medium, rising = at(peak - period / 4)
        local high, large, bright = at(peak)
        assert(low < mid and mid < high and small < medium and medium < large)
        assert(dim < rising and rising < bright)
        assert(math.abs(dim - minAlpha) < .01 and math.abs(bright - maxAlpha) < .01)
    end
end
local function celebration(f)
    local base = resting(f)
    assert(f.halo.color[2] > f.halo.color[1])
    advance(.28)
    local bright, large, rim = glow(f)
    local _, maxAlpha = rimBounds(f)
    assert(not f.pulse.shown and bright > base and large > (f.daylight and 61 or 79))
    assert(math.abs(rim - maxAlpha) < .01)
    cycles(f, 1.18, 3)
end
-- Measure the actual anchored regions in card coordinates. Both skins
-- must keep the two counters readable as the same frame changes contents.
local function layout(f, mode)
    local function box(region)
        local p = region.point
        assert(p and p[1] == "TOPLEFT" and p[2] == f and p[3] == "TOPLEFT", region.text)
        local x, y = p[4], -p[5]
        assert(region.shown and region.w > 0 and region.h > 0, region.text)
        assert(x >= 0 and y >= 0 and x + region.w <= f.w and y + region.h <= f.h, region.text)
        return {left = x, right = x + region.w, top = y, bottom = y + region.h, center = y + region.h / 2}
    end
    local function beside(a, b)
        assert(a.right < b.left and math.abs(a.center - b.center) <= .5, "Overlapping or misaligned columns")
    end
    local function progress(track, tag, count, edge, fill)
        local bar, label, number = box(track), box(tag), box(count)
        beside(label, bar)
        beside(bar, number)
        assert(number.left - bar.right == 28)
        local personal = count == f.personalLabel
        local mark = personal and f.check or f.partyCheck
        local p = mark.point
        assert(p[1] == "CENTER" and p[2] == count and p[3] == "LEFT" and p[4] == -14 and p[5] == 0)
        local _, fraction = meter(f, personal)
        if fraction < 1 then checkmark(f, personal)
        elseif f.still or not f.effectsActive then checkmark(f, personal, 16, false)
        else assert(mark.shown and mark.w >= 8 and mark.w <= 21) end
        assert(count.align == "RIGHT" and count:GetUnboundedStringWidth() <= count.w + 1, count.text)
        assert(tag:GetUnboundedStringWidth() <= tag.w + 1, tag.text)
        for i = 1, 3 do assert(tag.color[i] == count.color[i], "Mismatched tag and counter colors") end
        if not f.daylight then
            local border = box(edge)
            assert(border.left < bar.left and border.right > bar.right)
            assert(border.top < bar.top and border.bottom > bar.bottom)
            if fill.shown then
                local color = box(fill)
                assert(color.top == bar.top and color.bottom == bar.bottom and color.left == bar.left and color.right <= bar.right)
            end
        end
        return bar, label, number
    end
    assert(f.w == 398 and f.h == 106 and not f.spark)
    local dual, request = mode == "dual", mode == "request"
    if request or f.still then
        assert(not f.effectsActive and f.partyDelay == 0)
        effectsOff(f.partyFX, f.personalFX)
    end
    local title, objective = box(f.title), box(f.objective)
    assert(title.bottom <= objective.top and title.left == objective.left)
    glow(f)
    assert(f.scope.shown == (f.scope.text ~= ""))
    if f.scope.shown then beside(title, box(f.scope)) end
    local last = objective
    if not request and f.card.have >= f.card.need then
        assert(not f.note.shown and f.note.text == "")
        assert(objective.right == f.w - (f.daylight and 16 or 19))
    else
        last = box(f.note)
        if dual or f.card.contributors then
            beside(objective, last)
            assert(f.note.align == "RIGHT")
        else
            assert(objective.bottom <= last.top)
        end
    end
    local track, personal = f.bar or f.track, f.personalBar or f.personalTrack
    assert(f.partyTag.shown == (not request) and track.shown == (not request))
    assert(f.personalTag.shown == dual and f.personalLabel.shown == dual and personal.shown == dual)
    if not dual then
        checkmark(f, true)
        if not f.daylight then assert(not f.personalEdge.shown and not f.personalFill.shown) end
    end
    if request then
        checkmark(f, false)
        assert(not f.count.shown and f.count.text == "" and not f.target)
        if not f.daylight then assert(not f.edge.shown and not f.fill.shown) end
        return
    end
    assert(f.partyTag.text == "Party" and f.count.text:match("^%d+/%d+"))
    local party, tag, count = progress(track, f.partyTag, f.count, f.edge, f.fill)
    assert(tag.left == title.left and track.h == 12 and last.bottom <= math.min(tag.top, count.top))
    if not dual then return end
    assert(f.personalTag.text == "You" and f.personalLabel.text:match("^%d+/%d+$"))
    local mine, you, amount = progress(personal, f.personalTag, f.personalLabel, f.personalEdge, f.personalFill)
    assert(personal.h == 5 and mine.top - party.bottom >= 8 and f.count.size > f.personalLabel.size)
    assert(mine.left == party.left and mine.right == party.right)
    assert(you.left == tag.left and amount.left == count.left and amount.right == count.right)
    assert(tag.bottom <= you.top and count.bottom <= amount.top)
end
assert(loadfile("Goals.lua"))("QuestieTogether", ns)
assert(loadfile("Alerts.lua"))("QuestieTogether", ns)
local alerts = ns.Alerts
alerts:Preview()
local first = frames[1]
assert(first.alpha == 0 and first.shown and first.icon.texture == "loot" and lookups == 0)
assert(first.title.face == "MyFont" and first.title.flags == "OUTLINE")
assert(first.note.face == "standard" and first.scope.text == "Preview")
assert(first.personalLabel.text == "2/6")
previewBadge(first)
layout(first, "dual")
local idleAlpha = resting(first)
assert(first.point[1] == "CENTER" and first.point[3] == "TOP" and first.point[4] == 0)
assert(first.point[5] == -height * .18 and not first.mouse)
local function fraction(f) return f.fill.w / f.track.w end
assert(math.abs(fraction(first) - 11/18) < .001)
advance(.08)
assert(first.alpha > 0 and first.alpha < 1 and fraction(first) > 11/18 and fraction(first) < 12/18)
local initialGain = advancing(first, false, 11/18, 12/18)
effectsOff(first.personalFX)
advance(.08)
local peak = first.badgeEdge
local raised, wide, tall = peak.point[5], peak.w, peak.h
badge(first, 1)
assert(first.badge.textScale > 1)
advance(.12)
local risen, expanded, rimAlpha = glow(first)
assert(risen > idleAlpha and expanded > 79 and rimAlpha > .87 and not first.pulse.shown)
advance(.05)
badge(first, 1, true)
assert(first.badge.textScale == 1)
assert(raised == peak.point[5] + 3 and wide == peak.w + 6 and tall == peak.h + 3)
advance(.3)
assert(first.alpha == 1 and math.abs(fraction(first) - 12/18) < .001)
assert(first.filled and first.partyFX.gain.shown and first.partyFX.gain.alpha < initialGain)
assert(not first.partyFX.edge.shown and not first.partyFX.shimmer.shown)
effectsOff(first.personalFX)
assert(math.abs(first.personalFill.w / first.personalTrack.w - 2/6) < .001)
cycles(first, 1.50, 2)
advance(.25)
assert(first.alpha < 1 and first.alpha > 0)
advance(.4)
assert(not first.update and not first.shown and not first.card)

local item = {title = ("Long title "):rep(15), kind = "item", index = 1, id = 50,
    contributors = {{name = "Ash Greenbough", unit = "party1"}, {name = "Ash Stormwind", unit = "party2"},
        {name = "Mira Bluewater", unit = "party3"}, {name = "Rowan Moss", unit = "party4"}},
    note = "Ash Greenbough, Ash Stormwind, Mira Bluewater, Rowan Moss +6", short = "4 players", gain = 6,
    have = 12, need = 18, previous = 6, count = "12/18 *", objective = "Bear meat", scope = "3 reporting"}
ns:Toast(item)
badge(first, 6)
assert(first.icon.texture == 291 and first.icon.uv[1] > 0 and first.note.text == item.short)
assert(first.count.text == "12/18 *" and first.scope.text == "3 reporting")
layout(first, "single")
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
badge(second)
assert(second.icon.texture == "!" and second.count.text == "" and second.scope.text == "")
assert(not second.personalLabel.shown and not second.personalTrack.shown and not second.check.shown)
layout(second, "request")
local requestAlpha = resting(second)
assert(first.shown and second.shown and second.point[5] - first.point[5] > first.h)
alerts:Preview("kill")
killPreview(first)
assert(first.icon.texture == "slay" and first.count.text == "3/5" and first.fill.shown)
assert(first.scope.text == "Preview" and first.personalLabel.text == "5/5")
layout(first, "dual")
advance(.24)
resting(second, requestAlpha)
advancing(first, true, 4/5, 1)
effectsOff(first.partyFX)
assert(glow(first) > idleAlpha and first.halo.w > 72 and first.pulse.shown and first.pulse.alpha > 0)
advance(.8)
assert(not first.pulse.shown and glow(first) < risen)
resting(second, requestAlpha)
assert(math.abs(fraction(first) - 3/5) < .001)
alerts:Preview("ready")
celebration(second)
completion(second)
assert(second.icon.texture == "?" and second.objective.text == "Ready to turn in")
assert(second.fill.color[2] > second.fill.color[1] and fraction(second) == 1)
assert(second.scope.text == "Preview" and second.personalLabel.text == "5/5")
layout(second, "dual")
alerts:Reset()
for _, f in ipairs(frames) do assert(not f.shown and not f.update and not f.card) end

-- A handcrafted completion with names must still give the objective the full row.
-- The same frame must lose its success colors on the next ordinary gain.
local finished = {kind = "item", id = 50, index = 1, title = "Rear Guard Patrol",
    objective = "Riptear's Heart", complete = true, scope = "Objective complete",
    contributors = {{name = "You", unit = "player"}, {name = "Rowan", unit = "party1"}}, gain = 2,
    note = "You, Rowan +2", count = "2/2", previous = 0, have = 2, need = 2}
sequenced, itemID = false, 47
ns:Toast(finished)
local success = first.card == finished and first or second
celebration(success)
assert(success.scope.text == "Complete" and success.count.text == "2/2")
assert(success.title.text == "Rear Guard Patrol" and success.title:GetUnboundedStringWidth() <= success.title.w)
assert(success.objective.text == finished.objective)
badge(success, 2, true)
assert(success.icon.texture == 291 and fraction(success) == 1)
layout(success, "single")
for _, region in ipairs({success.count, success.scope, success.objective, success.fill, success.rim}) do
    assert(region.color[2] > region.color[1])
end
-- A shorter title leaves room for the full caption on the same frame.
finished.title = "Rear Guard"
ns:Toast(finished)
assert(success.scope.text == "Objective complete" and success.count.text == "2/2")
layout(success, "single")
finished.title = "Rear Guard Patrol"
advance(.24)
assert(glow(success) > idleAlpha)
ns:Toast(item)
assert(success.card == item and success.scope.text == "3 reporting")
resting(success, idleAlpha)
assert(success.halo.color[1] > success.halo.color[2])
badge(success, 6)
assert(success.note.shown and success.note.text == item.short)
assert(success.count.color[1] > success.count.color[2] and success.fill.color[1] > success.fill.color[2])
alerts:Reset()

-- Run three successive Eye of Mugg contributions through the goal model,
-- notification queue and the same live frame. Two dungeon slots have no log.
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
        badge(frame, 1, true)
        assert(frame.personalLabel.text == "1/1" and frame.check.shown)
        layout(frame, "dual")
        assert(not ns.byID[94968].ready and not frame.card.complete)
        if i < 3 then
            assert(frame.scope.text == "" and not frame.card.reportedComplete)
            assert(frame.count.color[1] > frame.count.color[2])
        else
            assert(frame.card.reportedComplete and frame.duration == 5)
            completion(frame, 1)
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
    layout(f, "dual")
    assert(f.card.note == "Player 3 +1" and f.note.shown)
    assert(pickup(10) == f and f.count.text == "30/30 *")
    completion(f, 1, true)
    assert(f.card.reportedComplete and not f.card.complete and f.duration == 5)
    assert(f.scope.text == (themed and "3 done" or "3 done, 2 unknown"))
    assert(f.personalLabel.text == "10/10" and f.check.shown)
    layout(f, "dual")
    local bar = themed and f.bar.tint or f.fill.color
    for _, c in ipairs({bar, f.count.color, f.scope.color, f.objective.color}) do assert(c[2] > c[1]) end
    assert(not ns.byID[962].ready and not ns.byID[962].main.complete)
    alerts:Reset()
end
dungeonLoot(false)
serpentbloom(false)

-- Simulate both sides of a pickup, a shared kill with a stationary minimum
-- and a mixed five-player Vorsha event. The model, queue and actual render
-- path should agree on the same displayed numbers and success state.
local function dualProgress(themed)
    RAID_CLASS_COLORS = {MAGE = {r=.2, g=.6, b=1}, DRUID = {r=1, g=.5, b=0}}
    function UnitClassBase(unit) return unit == "player" and "MAGE" or "DRUID" end
    local function reset()
        alerts:Reset()
        ns.byID = {}
    end
    local function report(kind, mine, friend, ready)
        local isEvent = kind == "other"
        local id = isEvent and 6641 or 50
        local label = isEvent and "Vorsha the Lasher" or kind == "item" and "Wrathtail Head" or "Chickens"
        local members = {}
        for i = 1, isEvent and 5 or 2 do
            local value = i == 1 and mine or friend
            local member = {unit = i == 1 and "player" or "party" .. (i-1),
                name = ({"Ash", "Mira", "Pat", "Kai", "Ray"})[i], key = "key" .. i, quests = {},
                complete = i < 3, status = i < 3 and "live" or (i == 3 and "questie" or "waiting")}
            if i == 3 then
                member.quests[id] = {source = "membership", objectives = {}}
            elseif i < 3 and value >= 0 then
                local obj = {kind = kind, label = label}
                if isEvent and i == 1 then obj.done = value == 1
                else obj.have, obj.need = value, isEvent and 1 or kind == "item" and 20 or 5 end
                member.quests[id] = {title = label, objectives = {obj}, ready = ready or false}
            end
            members[i] = member
        end
        ns.members = members
        local _, rows = ns.Goals.Build(members, {Parents = function() return {} end}, "shared")
        alerts:Compare(ns.byID, rows)
        ns.byID = rows
    end
    local function nextCard()
        advance(2.6)
        alerts:Tick()
        local card
        for _, f in ipairs(frames) do
            if f.shown and f.card then assert(not card, "duplicate notification") card = f end
        end
        assert(card and not alerts.lastError, alerts.lastError)
        return card
    end
    local function value(f)
        return themed and f.personalBar.value or f.personalFill.w / f.personalTrack.w
    end
    local function tone(f)
        return themed and f.personalBar.tint or f.personalFill.color
    end
    reset()
    report("item", 18, 12)
    report("item", 19, 12)
    local f = nextCard()
    assert(f.count.text == "31/40" and f.personalLabel.text == "19/20" and f.scope.text == "")
    layout(f, "dual")
    assert(f.note.text == "|cff3399ffYou|r")
    badge(f, 1, themed)
    assert(not f.check.shown and tone(f)[3] == 1 and tone(f)[1] == .2)
    assert(f.pulse.shown == not themed and f.highlight == not themed)
    assert(math.abs(value(f) - (themed and .95 or .90)) < .001)
    if themed then assert(not f.personalBar.mouse and f.personalBar.shown and not f.personalBar.gradient) end
    advance(.7)
    assert(math.abs(value(f) - .95) < .001 and not f.pulse.shown)
    report("item", 20, 12)
    assert(nextCard() == f and f.count.text == "32/40" and f.personalLabel.text == "20/20")
    assert(f.justDone and f.check.shown == themed and tone(f)[2] > tone(f)[1])
    assert(not f.card.complete and not f.card.reportedComplete and f.duration < 5)
    advance(.29)
    if not themed then assert(f.pulse.shown and f.pulse.alpha > 0 and not f.check.shown) end
    layout(f, "dual")
    advance(.4)
    assert(value(f) == 1 and not f.pulse.shown and f.check.shown and not f.partyCheck.shown)
    if themed then effectsOff(f.partyFX, f.personalFX)
    else
        sweep(f, true)
        advancing(f, false, 31/40, 32/40)
        assert(math.abs(fraction(f) - 31.5/40) < .001)
    end
    report("item", 20, 13)
    assert(nextCard() == f and f.count.text == "33/40")
    effectsOff(f.personalFX)
    checkmark(f, true, 16, false)
    assert(f.note.text == "|cffff8000Mira|r" and f.check.shown and value(f) == 1)
    badge(f, 1)
    assert(not f.pulse.shown and not f.justDone and not f.card.localCredit)
    local start = f.start
    local baseline = resting(f)
    advance(.24)
    local alpha, diameter, rim = glow(f)
    if themed then resting(f, baseline) else assert(alpha > baseline and diameter > 72) end
    ns.settings.personalProgress = false
    alerts:RefreshProgress()
    assert(glow(f) == alpha and f.halo.w == diameter and f.rimGlow.alpha == rim)
    assert(not f.personalLabel.shown and not f.check.shown and not (f.personalBar or f.personalTrack).shown)
    assert(f.start == start and f.count.text == "33/40" and f.note.text == "|cffff8000Mira|r")
    badge(f, 1)
    layout(f, "single")
    ns.settings.personalProgress = true
    alerts:RefreshProgress()
    assert(glow(f) == alpha and f.halo.w == diameter and f.rimGlow.alpha == rim)
    assert(f.personalLabel.shown and f.check.shown and value(f) == 1 and f.start == start)
    layout(f, "dual")
    report("item", 20, 20, true)
    f = nextCard()
    advance(.7)
    assert(f.card.kind == "ready" and not f.card.localCredit)
    completion(f, 7, true)
    assert(f.check.shown and value(f) == 1 and f.count.color[2] > f.count.color[1])
    layout(f, "dual")

    -- Changing Tastes. Four players have finished. The healer's last meat
    -- either arrives with readiness or via Questie after WoW drops the count.
    local function tastes(healer, cached)
        local members = {}
        for i = 1, 5 do
            local n = i == 5 and healer or 4
            local source = i == 5 and cached and (n == 4 and "questie" or "native") or nil
            local q = {title = "Changing Tastes", source = source, ready = not source and n == 4,
                objectives = {{kind = "item", label = "Thicket Raptor Meat", need = 4, have = n, done = n == 4}}}
            members[i] = {key = "key" .. i, name = i == 5 and "Healer" or "Player " .. i,
                unit = i == 1 and "player" or "party" .. (i - 1), status = source and "questie" or "live",
                complete = not source, quests = {[95697] = q}}
        end
        ns.members = members
        local _, rows = ns.Goals.Build(members, {Parents = function() return {} end}, "shared")
        alerts:Compare(ns.byID, rows)
        ns.byID = rows
    end
    for _, cached in ipairs({false, true}) do
        reset()
        tastes(2, cached)
        tastes(3, cached)
        f = nextCard()
        assert(f.count.text == "19/20" and f.card.note == "Healer +1" and f.personalLabel.text == "4/4")
        assert(f.objective.text == "Thicket Raptor Meat" and f.check.shown and not f.partyCheck.shown)
        tastes(4, cached)
        f = nextCard()
        local card = f.card
        assert(f.count.text == (cached and "20/20 *" or "20/20"), "Changing Tastes stopped at " .. f.count.text)
        assert(card.previous == 19 and card.have == 20 and card.need == 20)
        assert(f.personalLabel.text == "4/4" and card.personal.previous == 4 and not card.localCredit)
        assert(not f.justDone and not f.pulse.shown and f.duration == 5)
        if cached then
            assert(card.kind == "item" and card.reportedComplete and not card.complete and not ns.byID[95697].ready)
        else
            assert(card.kind == "ready" and ns.byID[95697].ready)
        end
        advance(.23)
        if themed then assert(f.still and f.bar.value == 1) else advancing(f, false, 19/20, 1) end
        effectsOff(f.personalFX)
        checkmark(f, true, 16, false)
        advance(.8)
        completion(f, 1, true)
        assert((themed and f.bar.value or fraction(f)) == 1 and value(f) == 1)
        checkmark(f, false, 16, false)
        layout(f, "dual")
        tastes(4, cached)
        assert(nextCard().card == card, "Repeated final meat pickup notification")
    end
    reset()
    report("item", 16, 15)
    report("item", 16, 16)
    report("item", 17, 16)
    f = nextCard()
    assert(f.count.text == "33/40" and f.card.localCredit and #f.card.contributors == 2)
    assert(f.note.text:find("|cff3399ffYou|r", 1, true) and f.note.text:find("|cffff8000Mira|r", 1, true), f.note.text)
    assert(f.card.note == "You, Mira +2")
    badge(f, 2)
    reset()
    report("item", 0, 2)
    report("item", 19, 15)
    f = nextCard()
    advance(.7)
    assert(f.count.text == "34/40" and f.card.note == "You, Mira +32")
    badge(f, 32, true)
    reset()
    -- A missed kill leaves the shared minimum unchanged. Only the person
    -- who advanced appears in the toast, even after they finish their share.
    report("monster", 3, 2)
    report("monster", 4, 2)
    f = nextCard()
    assert(f.count.text == "2/5" and f.personalLabel.text == "4/5")
    badge(f, 1)
    assert(f.card.previous == 2 and f.card.personal.previous == 3)
    assert(f.note.text == "|cff3399ffYou|r" and f.card.note == "You +1" and #f.card.contributors == 1)
    layout(f, "dual")
    report("monster", 5, 2)
    assert(nextCard() == f and f.check.shown == themed and f.count.text == "2/5")
    advance(.6)
    assert(f.check.shown and not f.partyCheck.shown)
    assert(f.note.text == "|cff3399ffYou|r" and f.card.note == "You +1")
    badge(f, 1)
    reset()
    -- Split updates for the same kill count once. Multiple kills issued
    -- during the same window use the largest individual increase.
    report("monster", 0, 0)
    report("monster", 0, 1)
    report("monster", 1, 1)
    f = nextCard()
    assert(f.count.text == "1/5" and f.card.note == "You, Mira +1" and #f.card.contributors == 2)
    assert(f.note.text:find("|cff3399ffYou|r", 1, true) and f.note.text:find("|cffff8000Mira|r", 1, true))
    badge(f, 1)
    report("monster", 2, 2)
    report("monster", 2, 3)
    assert(nextCard() == f and f.count.text == "2/5" and f.card.note == "You, Mira +2")
    badge(f, 2)
    report("monster", 5, 5)
    assert(nextCard() == f and f.count.text == "5/5" and f.card.complete and f.check.shown == themed)
    completion(f, 3)
    layout(f, "dual")
    advance(.69)
    if themed then effectsOff(f.partyFX, f.personalFX)
    else
        sweep(f, true)
        advancing(f, false, 2/5, 1)
        checkmark(f, false)
    end
    advance(.45)
    effectsOff(f.personalFX)
    if not themed then sweep(f, false) end
    advance(.24)
    effectsOff(f.partyFX, f.personalFX)
    checkmark(f, true, 16, false)
    checkmark(f, false, 16, false)
    reset()
    report("monster", 4, 4)
    report("monster", 5, 5, true)
    f = nextCard()
    assert(f.card.kind == "ready" and f.count.text == "2/2" and f.personalLabel.text == "5/5")
    completion(f, 1)
    layout(f, "dual")
    reset()
    -- An unchanged counter can become ready without earning another kill.
    report("monster", 5, 5)
    report("monster", 5, 5, true)
    f = nextCard()
    assert(f.card.kind == "ready" and f.check.shown)
    completion(f)
    layout(f, "dual")
    reset()
    report("item", -1, 14)
    report("item", -1, 15)
    f = nextCard()
    assert(f.note.text:find("Mira") and not f.check.shown and not f.personalLabel.shown and not f.pulse.shown)
    badge(f, 1)
    assert(not (f.personalBar or f.personalTrack).shown and not f.personalTarget)
    layout(f, "single")
    reset()
    report("other", 0, 0)
    report("other", 1, 0)
    f = nextCard()
    assert(f.count.text == "1/2 *" and f.check.shown == themed and not f.card.reportedComplete)
    checkmark(f, false)
    assert(f.note.shown and f.card.note == "You")
    badge(f)
    report("other", 1, 1)
    assert(nextCard() == f and f.count.text == "2/2 *" and f.duration == 5)
    advance(.7)
    assert(f.card.kind == "other" and f.card.reportedComplete and not ns.byID[6641].ready)
    completion(f)
    assert(f.check.shown and f.partyCheck.shown and f.personalLabel.text == "1/1" and not f.card.localCredit)
    layout(f, "dual")
    assert(f.count.color[2] > f.count.color[1] and f.objective.color[2] > f.objective.color[1])
    local bar = themed and f.bar.tint or f.fill.color
    assert(bar[2] > bar[1] and (themed and f.bar.value or fraction(f)) == 1)
    reset()
    -- A wider count and coverage marker must resize both tracks together.
    ns:Toast({title = "Stocking Up", kind = "item", objective = "Supplies", note = "Mira +100",
        contributors = {{name = "Mira", unit = "party1"}}, gain = 100, previous = 25,
        have = 125, need = 200, count = "125/200 *", scope = "4 reporting",
        personal = {previous = 8, have = 8, need = 50}})
    f = nextCard()
    layout(f, "dual")
    assert(f.count.text == "125/200 *" and f.personalLabel.text == "8/50")
    badge(f, 100, true)
    assert(f.badge:GetUnboundedStringWidth() <= f.badge.w)
    assert(math.abs((themed and f.bar.value or fraction(f)) - 125/200) < .001)
    assert(math.abs(value(f) - 8/50) < .001)
    reset()
    alerts:Preview("kill")
    f = nextCard()
    killPreview(f)
    assert(f.note.text == "|cff3399ffYou|r")
    reset()
    ns.members, UnitClassBase, RAID_CLASS_COLORS = nil, nil, nil
end
local function barAnimations()
    local function preview(kind)
        alerts:Reset()
        alerts:Preview(kind)
        return frames[1].shown and frames[1] or frames[2]
    end
    local function at(f, elapsed)
        local dt = f.start + elapsed - now
        assert(dt > 0)
        advance(dt)
    end
    -- Observe the fill itself as well as the bright edge. The icon pulse
    -- ends mid-fill, so stopping updates with the pulse would freeze it.
    local function partyFill(f, previous, target)
        at(f, .69)
        advancing(f, false, previous, target)
        local start, middle = f.start, select(2, meter(f, false))
        assert(not f.filled and not f.pulse.shown and math.abs(middle - (previous + target) / 2) < .001)
        alerts:RefreshProgress()
        assert(f.start == start and select(2, meter(f, false)) == middle)
        at(f, .91)
        effectsOff(f.personalFX)
        advancing(f, false, previous, target)
        assert(not f.filled and select(2, meter(f, false)) > middle)
        checkmark(f, false)
    end
    -- Gaining a digit on the last kill must not push either bar left.
    alerts:Reset()
    local width, countX
    for _, have in ipairs({9, 10}) do
        ns:Toast({title = "Hunting Party", kind = "monster", objective = "Wolves slain",
            count = have .. "/10 *", have = have, previous = have - 1, need = 10, localCredit = true,
            personal = {have = have, previous = have - 1, need = 10}, note = "You +1", gain = 1})
        local row = frames[1].shown and frames[1] or frames[2]
        advance(1.4)
        layout(row, "dual")
        assert(row.count.text == have .. "/10 *" and row.personalLabel.text == have .. "/10")
        if width then
            assert(row.barWidth == width and row.count.point[4] == countX)
            checkmark(row, true, 16, false)
            checkmark(row, false, 16, false)
        end
        width, countX = row.barWidth, row.count.point[4]
    end
    -- The two gains start separately for local loot. Disabling personal
    -- progress removes that delay, just like a teammate's contribution.
    local f = preview("mine")
    assert(f.card.localCredit and f.count.text == "12/18" and f.personalLabel.text == "2/6")
    assert(f.effectsActive and f.partyDelay == .46)
    assert(f.card.note == "You +1" and f.note.text:match("^|cff%x%x%x%x%x%xYou|r$"))
    assert(math.abs(select(2, meter(f, true)) - 1/6) < .001)
    badge(f, 1)
    layout(f, "dual")
    advance(.07)
    advancing(f, true, 1/6, 2/6)
    effectsOff(f.partyFX)
    assert(math.abs(select(2, meter(f, false)) - 11/18) < .001)
    at(f, .45)
    advancing(f, true, 1/6, 2/6)
    effectsOff(f.partyFX)
    assert(math.abs(select(2, meter(f, false)) - 11/18) < .001)
    at(f, .50)
    assert(not f.filled and not f.personalFX.edge.shown and f.personalFX.gain.shown)
    assert(math.abs(select(2, meter(f, true)) - 2/6) < .001)
    advancing(f, false, 11/18, 12/18)
    partyFill(f, 11/18, 12/18)
    at(f, .921)
    assert(f.filled and f.effectsActive and not f.partyFX.edge.shown and f.partyFX.gain.shown)
    assert(math.abs(select(2, meter(f, false)) - 12/18) < .001)
    assert(not f.partyFX.shimmer.shown and not f.personalFX.shimmer.shown)
    at(f, 1.31)
    effectsOff(f.personalFX)
    assert(not f.partyFX.shimmer.shown and not f.partyFX.gain.shown)
    at(f, 1.37)
    effectsOff(f.partyFX, f.personalFX)
    assert(not f.effectsActive)
    ns.settings.personalProgress = false
    f = preview("mine")
    layout(f, "single")
    assert(f.partyDelay == 0)
    advance(.07)
    advancing(f, false, 11/18, 12/18)
    effectsOff(f.personalFX)
    local _, before = meter(f, false)
    ns.settings.personalProgress = true
    alerts:RefreshProgress()
    assert(select(2, meter(f, false)) == before, "Changing rows rewound party progress")

    -- The last item finishes an objective. The last kill also makes the
    -- party ready to turn in. Both previews should show the final gain.
    for _, kind in ipairs({"complete", "finish"}) do
        f = preview(kind)
        local item = kind == "complete"
        assert(f.card.preview and f.card.localCredit and f.justDone)
        assert(f.card.kind == (item and "item" or "ready"))
        assert(f.objective.text == (item and "Bear Meat" or "Ready to turn in"))
        assert(f.count.text == (item and "18/18" or "3/3"))
        assert(f.personalLabel.text == (item and "6/6" or "5/5"))
        if item then assert(f.scope.text == "Objective complete" or f.scope.text == "Complete") end
        completion(f, 1)
        layout(f, "dual")
        local partyStart = item and 17/18 or 2/3
        at(f, .24)
        advancing(f, true, item and 5/6 or 4/5, 1)
        effectsOff(f.partyFX)
        -- Each check starts when its own meter fills. Stay a fraction
        -- past the boundary to accommodate floating-point frame times.
        at(f, .455)
        assert(math.abs(select(2, meter(f, false)) - partyStart) < .001)
        checkmark(f, true)
        checkmark(f, false)
        at(f, .4601)
        checkmark(f, true, 8)
        checkmark(f, false)
        at(f, .58)
        checkmark(f, true, 21, true)
        sweep(f, true)
        advancing(f, false, partyStart, 1)
        layout(f, "dual")
        partyFill(f, partyStart, 1)
        local _, peak = rimBounds(f)
        assert(math.abs(f.rimGlow.alpha - peak) < .01, "The portrait dimmed before the party fill ended")
        checkmark(f, true, 16, false)
        at(f, .9201)
        assert(f.filled and select(2, meter(f, false)) == 1)
        checkmark(f, false, 8)
        at(f, 1.04)
        checkmark(f, false, 21, true)
        local shimmer = sweep(f, false)
        effectsOff(f.personalFX)
        completion(f, 1, true)
        ns.settings.personalProgress = false
        alerts:RefreshProgress()
        layout(f, "single")
        assert(not f.check.shown and not f.personalLabel.shown)
        assert(math.abs(sweep(f, false) - shimmer) < .001)
        checkmark(f, false, 21, true)
        at(f, 1.265)
        checkmark(f, false, 16, true)
        at(f, 1.34)
        checkmark(f, false, 16, false)
        sweep(f, false)
        at(f, 1.37)
        effectsOff(f.personalFX, f.partyFX)
        ns.settings.personalProgress = true
        alerts:RefreshProgress()
        checkmark(f, true, 16, false)
        checkmark(f, false, 16, false)
        effectsOff(f.personalFX, f.partyFX)
    end
    -- With only the party meter enabled, its check has no delay.
    ns.settings.personalProgress = false
    f = preview("complete")
    layout(f, "single")
    advance(.58)
    checkmark(f, false, 21, true)
    checkmark(f, true)
    alerts:Preview("mine")
    assert(f.card.kind == "item" and not f.card.complete)
    checkmark(f, true)
    checkmark(f, false)
    ns.settings.personalProgress = true

    -- Each completion sweeps only the newly finished meter. The visible
    -- strip is cropped at the boundaries so it can enter and exit smoothly.
    for _, kind in ipairs({"kill", "ready"}) do
        f = preview(kind)
        local personal = kind == "kill"
        local moving, fixed = personal and f.personalFX or f.partyFX, personal and f.partyFX or f.personalFX
        local track, before = meter(f, personal)
        assert(f.effectsActive and f.partyDelay == 0)
        checkmark(f, personal)
        if personal then checkmark(f, false) else checkmark(f, true, 16, false) end
        assert(math.abs(before - (personal and 4/5 or 2/3)) < .001)
        advance(.23)
        advancing(f, personal, before, 1)
        effectsOff(fixed)
        advance(.26)
        local x, right, u = sweep(f, personal)
        assert(x == 0 and u > 0)
        assert((personal and f.check or f.partyCheck).shown)
        if not personal then
            local _, maxAlpha = rimBounds(f)
            assert(f.rimGlow.alpha > maxAlpha - .02, "Portrait dimmed before the party shimmer")
        end
        advance(.19)
        local center, stop, a, b = sweep(f, personal)
        assert(f.filled, "A single moving meter should already be full")
        assert(center > x and stop < track.w and stop - center > right and a == 0 and b == 1)
        effectsOff(fixed)
        local start = f.start
        alerts:RefreshProgress()
        assert(f.start == start and math.abs(sweep(f, personal) - center) < .001)
        advance(.18)
        local finish, last, _, v = sweep(f, personal)
        assert(finish > center and math.abs(last - track.w) < .001 and v < 1 and not moving.gain.shown)
        checkmark(f, personal, 16)
        effectsOff(fixed)
        -- Reuse the card mid-sweep, then skip directly past the animation.
        alerts:Preview(kind)
        assert(f.shown and f.start ~= start)
        checkmark(f, personal)
        effectsOff(f.partyFX, f.personalFX)
        advance(1.1)
        assert(f.filled and not f.effectsActive and select(2, meter(f, personal)) == 1)
        checkmark(f, personal, 16, false)
        alerts:RefreshProgress()
        checkmark(f, personal, 16, false)
        effectsOff(f.partyFX, f.personalFX)
    end
    alerts:Reset()
end
dualProgress(false)
barAnimations()

width, height = 370, 560
ns:Toast(item)
ns:Toast({id = 50, kind = "ready", title = "Quest", objective = "Ready to turn in",
    note = "You, Rowan", count = "2/2", have = 2, need = 2})
local visible = 0
for _, f in ipairs(frames) do
    if f.shown then
        visible = visible + 1
        assert(f.card.kind == "ready" and f.scale * f.w < width and f.scale * -f.point[5] < height / 2)
        badge(f)
        layout(f, "single")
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
assert(not mover.effectsActive)
effectsOff(mover.partyFX, mover.personalFX)
assert(mover.shown and mover.mouse and mover.scale < 1 and not mover.update)
badge(mover)
local moverAlpha = resting(mover)
advance(10)
resting(mover, moverAlpha)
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
alerts:ApplyPosition(pos)
assert(ns.settings.toastPosition == pos and math.abs(newest.point[4] - 400) < .001)
alerts:ApplyPosition(nil)
assert(not ns.settings.toastPosition and newest.point[4] == 0)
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
assert(themed.scope.text == "Preview" and themed.personalLabel.text == "2/6")
previewBadge(themed)
layout(themed, "dual")
local daylightIdle = resting(themed)
assert(math.abs(themed.bar.value - 11/18) < .001)
advance(.3)
assert(glow(themed) > daylightIdle and themed.halo.w > 56 and not themed.pulse.shown)
assert(themed.bar.value > 11/18 and themed.bar.value < 12/18)
local start = themed.start
accent, motion = .65, false
-- Daylight changes fonts before dispatching StyleChanged. A remeasure
-- should give room back to the bars without restarting either counter.
local largeWidth = themed.bar.w
local fonts = {themed.title, themed.scope, themed.objective, themed.note, themed.count, themed.badge,
    themed.personalLabel, themed.partyTag, themed.personalTag}
for _, label in ipairs(fonts) do label:SetFont("Daylight", label.size / 1.6) end
changed()
assert(themed.start == start and themed.count.color[1] == accent and themed.alpha == 1)
resting(themed)
assert(themed.halo.color[1] == accent)
badge(themed, 1, true)
layout(themed, "dual")
assert(themed.bar.w > largeWidth)
for _, label in ipairs(fonts) do label:SetFont("Daylight", label.size * 1.6) end
changed()
assert(themed.start == start and themed.bar.w == largeWidth)
badge(themed, 1, true)
layout(themed, "dual")
assert(math.abs(themed.bar.value - 12/18) < .001)
assert(math.abs(themed.personalBar.value - 2/6) < .001)
sequenced, itemID = false, 47
ns:Toast(item)
local loot = frames[2]
badge(loot, 6, true)
assert(loot.icon.texture == 291 and loot.icon.color[1] == 1 and loot.icon.uv[1] > 0)
layout(loot, "single")
DaylightUI.Style = {
    SetBarGradient = function(bar, on) bar.gradient = on end,
    SetBarColor = function(bar, ...) bar.tint = {...} end,
}
ns:Toast(finished)
assert(loot.scope.text == "Complete" and loot.count.text == "2/2") -- enlarged fonts
badge(loot, 2, true)
layout(loot, "single")
assert(loot.bar.value == 1 and loot.bar.gradient == false and loot.bar.tint[2] == palette.GOOD[2])
assert(loot.count.color[1] == palette.GOOD[1] and loot.objective.color[2] == palette.GOOD[2])
ns:Toast(item)
assert(loot.bar.gradient and loot.bar.tint[2] == 1 and loot.count.color[1] == accent)
layout(loot, "single")
alerts:Preview("kill")
assert(themed.icon.texture == "theme/objective-kill.png" and themed.bar.value == 3/5)
killPreview(themed)
layout(themed, "dual")
local stillAlpha = resting(themed)
advance(.24)
resting(themed, stillAlpha)
alerts:Preview("ready")
assert(loot.icon.texture == "theme/quest-ready.png" and loot.icon.uv[1] == 0)
completion(loot)
layout(loot, "dual")
local readyAlpha = resting(loot)
advance(.24)
resting(loot, readyAlpha)
advance(.76)
resting(loot, readyAlpha)
assert(loot.bar.value == 1 and loot.objective.color[2] == palette.GOOD[2])
alerts:Request({id = 123, title = "Request"}, "Rowan")
assert(not themed.bar.shown and themed.icon.texture == "theme/ui-mail.png")
badge(themed)
layout(themed, "request")
alerts:Move()
local sample = frames[3]
assert(not sample.effectsActive)
effectsOff(sample.partyFX, sample.personalFX)
local sampleAlpha = resting(sample)
sample:OnDragStart()
accent = .75
changed()
assert(sample.dragging and sample.mouse and sample.count.color[1] == accent and calls == 1)
resting(sample, sampleAlpha)
alerts:Reset()
assert(not sample.shown and not sample.started and not alerts.lastError)
dungeonLoot(true)
serpentbloom(true)
dualProgress(true)
motion = true
barAnimations()
alerts:Preview()
cycles(frames[1].shown and frames[1] or frames[2], 1.50, 2)
alerts:Reset()
alerts:Preview("ready")
celebration(frames[1].shown and frames[1] or frames[2])
alerts:Reset()

-- A failed theme call should fall back to the graphical Questie card once,
-- with no extra frames or handlers accumulated on subsequent notifications.
frames = {}
api.Colors = function() error("incompatible theme") end
alerts:Preview("kill")
local classic = frames[1]
assert(alerts.lastError:find("incompatible theme") and classic.shown and not classic.daylight)
assert(classic.icon.texture == "slay" and classic.fill.shown and classic.count.text == "3/5")
layout(classic, "dual")
alerts:Preview("kill")
changed()
assert(#frames == 1 and classic.shown and calls == 1)
print("Framed party notifications, item art, animation, stacking and cleanup passed")
