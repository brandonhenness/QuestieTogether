-- Run the toast renderer against DaylightUI's real core, without its Quests
-- module. The checkout's own test harness supplies the client frame methods.
package.path = "tests/?.lua;" .. package.path
local stub = require("stub")
-- WoW passes the remaining arguments to xpcall's function. Bare Lua 5.1 does not.
local protected = xpcall
function xpcall(fn, handler, ...)
    local args, n = {...}, select("#", ...)
    return protected(function() return fn(unpack(args, 1, n)) end, handler)
end

local dui = stub.Load({before = function()
    -- A clean checkout lacks the optional Blizzard widget documentation.
    -- In that case use the stub's default handling of unmodelled methods.
    if not (stub.realMethods and stub.realMethods.SetMovable) then stub.realMethods = nil end
end})
local function textLength(fs)
    local visible = stub.Text(fs):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #visible
end
stub.measure = function(fs) return textLength(fs) * 7, 14 end
assert(dui == DaylightUI and dui.loggedIn and not stub.quests)
local api = dui.API
dui:Set("general", "accent", "custom")
dui:Set("general", "accentColor", {.11, .73, .65})
dui:Set("general", "motion", false)
stub.RunTimers()
assert(not api.MotionOn() and not stub.errors[1], stub.errors[1])

stub.SetUnits({player = {class = "MAGE"}, party1 = {class = "HUNTER"}})
local ns = {settings = {enabled = true, toasts = true}}
function ns:Module() end
function ns:Print(message) error(self.Alerts.lastError or message) end
Questie = {icons = {loot = "loot", slay = "slay", available = "request", complete = "turn-in", checkmark = "check"}}
assert(loadfile(QuestieTogetherRoot .. "/Goals.lua"))("QuestieTogether", ns)
assert(loadfile(QuestieTogetherRoot .. "/Alerts.lua"))("QuestieTogether", ns)

local function find(title)
    for _, f in ipairs(stub.Children(UIParent)) do
        if f.daylight == api and f:IsShown() and stub.Text(f.title) == title then
            assert(dui.Style.GetShell(f).opts.window and f.title:GetFont() == api.Font())
            return f
        end
    end
    error(ns.Alerts.lastError or ("Missing DaylightUI notification for " .. title))
end

local function color(region, expected)
    -- The older host stub records SetStatusBarColor but has no getter.
    local rgb = region.__barColor or (region:IsObjectType("Texture") and {region:GetVertexColor()}) or {region:GetTextColor()}
    for i = 1, 3 do assert(math.abs(rgb[i] - expected[i]) < .001) end
end

local function colored(name, class)
    local r, g, b = api.ClassColor(class)
    return ("|cff%02x%02x%02x%s|r"):format(r*255+.5, g*255+.5, b*255+.5, name)
end

local function checkBadge(f, gain)
    for _, part in ipairs({f.badge, f.badgeBack, f.badgeEdge}) do
        assert(part:IsShown() == (gain ~= nil), "Gain badge was not refreshed")
    end
    if not gain then return end
    local text = "+" .. gain
    assert(f.badge:IsObjectType("FontString") and stub.Text(f.badge) == text and not stub.Text(f.note):match("%+%d+"))
    assert(f.card.gain == gain and f.card.note:find(text, 1, true), "Plain chat lost the gain")
    local corner, parent, relative, x, y = f.badgeEdge:GetPoint(1)
    assert(corner == "BOTTOMRIGHT" and parent == f and relative == "TOPLEFT" and x == 64 and y == -81)
    assert(f.badgeEdge:GetWidth() <= x and f.badge:GetUnboundedStringWidth() <= f.badgeEdge:GetWidth())
    for _, part in ipairs({f.badge, f.badgeBack}) do
        local point, edge, anchor, dx, dy = part:GetPoint(1)
        assert(point == "CENTER" and edge == f.badgeEdge and anchor == "CENTER")
        assert((dx or 0) == 0 and (dy or 0) == 0)
    end
end

-- The host stub stores anchor offsets without resolving screen coordinates.
-- Measure each region in the card's own space, with y increasing downwards.
local function bounds(f, region)
    local point, parent, relative, x, y = region:GetPoint(1)
    assert(region:IsShown() and point == "TOPLEFT" and parent == f and relative == "TOPLEFT")
    local w, h = region:GetWidth(), region:GetHeight()
    assert(w > 0 and h > 0 and x >= 0 and -y >= 0 and x + w <= f:GetWidth() and -y + h <= f:GetHeight())
    return {left = x, right = x + w, top = -y, bottom = -y + h, center = -y + h / 2}
end

-- The badge lifts at a different time from the glow. Both must stay
-- clear of the common text column even at their largest size.
local function checkIconSpacing(f)
    local point, parent, relative, x = f.icon:GetPoint(1)
    assert(point == "CENTER" and parent == f and relative == "TOPLEFT" and x == 36)
    local rim = f.rimGlow
    for _, effect in ipairs({f.pulse, f.halo, rim}) do
        local center, icon, anchor, dx, dy = effect:GetPoint(1)
        assert(center == "CENTER" and icon == f.icon and anchor == "CENTER" and (dx or 0) == 0 and (dy or 0) == 0)
        local file = effect == rim and "ToastRim.tga" or "ToastGlow.tga"
        assert(effect:GetTexture() == "Interface\\AddOns\\QuestieTogether\\" .. file)
    end
    local layer, sublevel = rim:GetDrawLayer()
    local badgeLayer, badgeLevel = f.badgeEdge:GetDrawLayer()
    assert(f.icon:GetDrawLayer() == "ARTWORK" and layer == "OVERLAY" and sublevel == -5)
    assert(badgeLayer == layer and badgeLevel > sublevel)
    assert(rim:IsShown() and rim:GetWidth() == 62 and rim:GetHeight() == 62)
    assert(rim:GetAlpha() >= .219 and rim:GetAlpha() <= .721)
    color(rim, {f.halo:GetVertexColor()})
    assert(f.pulse:GetWidth() == 56 and f.pulse:GetHeight() == 56)
    assert(f.halo:GetWidth() == f.halo:GetHeight() and f.halo:GetWidth() <= 62.01)
    local glowEdge = x + math.max(f.halo:GetWidth(), rim:GetWidth()) / 2
    local edge = x + math.max(f.icon:GetWidth(), f.pulse:GetWidth()) / 2
    if f.badgeEdge:IsShown() then
        local side, owner, origin, right = f.badgeEdge:GetPoint(1)
        assert(side == "BOTTOMRIGHT" and owner == f and origin == "TOPLEFT" and right == 64)
        edge = math.max(edge, right)
    end
    for _, label in ipairs({f.title, f.objective, f.partyTag, f.personalTag}) do
        if label:IsShown() then
            local left = bounds(f, label).left
            assert(left == 78 and left - edge >= 12, "Toast text crowds the icon")
            assert(left - glowEdge >= 10, "Animated glow reaches the text")
        end
    end
    if f.note:IsShown() then assert(bounds(f, f.note).left >= 78) end
end

local function advance(f, seconds)
    stub.Advance(seconds)
    f:GetScript("OnUpdate")(f, seconds)
end

local function noEffects(fx)
    assert(not fx.gain:IsShown() and not fx.edge:IsShown() and not fx.shimmer:IsShown())
end

-- Each overlay belongs to its own native StatusBar, so its coordinates
-- should stay inside that bar even as the toast changes size or layout.
local function overlay(bar, effect)
    assert(effect:GetParent() == bar and effect:GetAlpha() > 0)
    local rect = bounds(bar, effect)
    assert(rect.top == 0 and rect.bottom == bar:GetHeight())
    return rect
end

local function checkGain(bar, fx, from, filling)
    local gain = overlay(bar, fx.gain)
    assert(math.abs(gain.left - bar:GetWidth() * from) < .01)
    assert(math.abs(gain.right - bar:GetWidth() * bar:GetValue()) < .01)
    assert(not fx.shimmer:IsShown() and fx.edge:IsShown() == filling)
    if filling then
        local edge = overlay(bar, fx.edge)
        assert(fx.edge:GetWidth() <= 2 and edge.left <= gain.right and edge.right >= gain.right - .01)
    end
end

local function checkShimmer(bar, fx, position)
    local sweep = overlay(bar, fx.shimmer)
    assert(bar:GetValue() == 1 and not fx.edge:IsShown())
    assert(fx.shimmer:GetTexture() == "Interface\\AddOns\\QuestieTogether\\ToastShimmer.tga")
    local u, v, top, bottom = fx.shimmer:GetTexCoord()
    assert(top == 0 and bottom == 1 and u >= 0 and u < v and v <= 1)
    if position == "left" then
        assert(sweep.left == 0 and u > 0 and v == 1)
    elseif position == "right" then
        assert(math.abs(sweep.right - bar:GetWidth()) < .01 and u == 0 and v < 1)
    else
        assert(sweep.left > 0 and sweep.right < bar:GetWidth() and u == 0 and v == 1)
    end
end

local function stillGlow(f, alpha)
    checkIconSpacing(f)
    noEffects(f.partyFX)
    noEffects(f.personalFX)
    assert(f.halo:IsShown() and f.halo:GetWidth() == 56 and f.halo:GetAlpha() > 0)
    assert(math.abs(f.rimGlow:GetAlpha() - .22) < .001)
    assert(not f.pulse:IsShown())
    if alpha then assert(math.abs(f.halo:GetAlpha() - alpha) < .001) end
    return f.halo:GetAlpha()
end

local function brightGlow(f, alpha, localCredit)
    checkIconSpacing(f)
    assert(f.halo:IsShown() and f.halo:GetWidth() > 56 and f.halo:GetAlpha() > alpha)
    assert(f.rimGlow:GetAlpha() > .22)
    assert(f.pulse:IsShown() == localCredit, "Only your own gain should light the personal pulse")
end

-- The rim and halo should keep cycling after the bar has filled, even
-- during the last fraction of a second while the whole card fades.
local function sustainedGlow(f, period, cycles)
    local base = f.halo:GetAlpha()
    advance(f, .28)
    brightGlow(f, base, false)
    local peak = f.rimGlow:GetAlpha()
    assert(math.abs(peak - .72) < .01)
    for i = 1, cycles do
        advance(f, period / 2)
        checkIconSpacing(f)
        local low = f.halo:GetAlpha()
        assert(f.rimGlow:GetAlpha() < peak - .1 and not f.pulse:IsShown())
        advance(f, period / 2)
        noEffects(f.partyFX)
        noEffects(f.personalFX)
        brightGlow(f, low, false)
        assert(math.abs(f.rimGlow:GetAlpha() - peak) < .01)
    end
    advance(f, f.duration - (GetTime() - f.start) - .35)
    local halo, rim = f.halo:GetAlpha(), f.rimGlow:GetAlpha()
    advance(f, .22)
    checkIconSpacing(f)
    assert(f:IsShown() and f:GetAlpha() < 1 and not f.pulse:IsShown())
    assert(math.abs(f.halo:GetAlpha() - halo) > .01 and math.abs(f.rimGlow:GetAlpha() - rim) > .01)
    advance(f, .2)
    assert(not f:IsShown() and not f:GetScript("OnUpdate"))
end

local function progressRow(f, tag, bar, count, label)
    assert(bar:IsObjectType("StatusBar") and dui.Style.BarBack(bar) and not bar:IsMouseEnabled())
    assert(stub.Text(tag) == label and stub.Text(count):match("^%d+/%d+"))
    local name, track, value = bounds(f, tag), bounds(f, bar), bounds(f, count)
    assert(tag:GetUnboundedStringWidth() <= tag:GetWidth() and count:GetUnboundedStringWidth() <= count:GetWidth())
    assert(name.right < track.left and value.left - track.right == 28, "Checkmark column shifted")
    assert(math.abs(name.center - track.center) <= .5 and math.abs(value.center - track.center) <= .5,
        "The progress row is misaligned")
    return {name = name, track = track, value = value}
end

-- Unlike the final count, the check should wait until its own track fills.
-- The same column is reserved when the row is still incomplete.
local function countCheck(mark, glow, count, state)
    if not state then
        assert(not mark:IsShown() and not glow:IsShown(), "Unexpected check or glow")
        return
    end
    assert(mark:IsShown() and mark:GetTexture() == "check")
    local point, label, anchor, x, y = mark:GetPoint(1)
    assert(point == "CENTER" and label == count and anchor == "LEFT" and x == -14 and y == 0)
    assert(mark:GetWidth() == mark:GetHeight() and mark:GetWidth() > 0 and mark:GetWidth() <= 21.01)
    if state == "peak" then
        assert(math.abs(mark:GetWidth() - 21) < .01 and glow:IsShown() and glow:GetAlpha() > 0)
        local r, g, b = glow:GetVertexColor()
        assert(g > r and g > b)
    elseif state == "still" then
        assert(mark:GetWidth() == 16 and not glow:IsShown())
    end
end

local function checks(f, personal, party)
    countCheck(f.check, f.checkGlow, f.personalLabel, personal)
    countCheck(f.partyCheck, f.partyCheckGlow, f.count, party)
end

local function checkProgress(f, dual)
    assert(f:GetWidth() == 398 and f:GetHeight() == 106 and f.bar:GetHeight() == 12)
    checkIconSpacing(f)
    local party = progressRow(f, f.partyTag, f.bar, f.count, "Party")
    local top = math.min(party.name.top, party.track.top, party.value.top)
    local title, objective = bounds(f, f.title), bounds(f, f.objective)
    if f.scope:IsShown() then
        local caption = bounds(f, f.scope)
        assert(title.right < caption.left and title.center == caption.center)
    end
    assert(title.bottom <= objective.top and objective.bottom <= top)
    if f.card.have == f.card.need then
        assert(not f.note:IsShown() and stub.Text(f.note) == "", "A completed card retained a contributor")
        assert(objective.left == party.name.left and objective.right == party.value.right)
        assert(f.card.note == (f.card.gain and "+" .. f.card.gain or ""), "Chat retained a contributor")
    else
        local note = bounds(f, f.note)
        assert(note.bottom <= top)
        if dual or f.card.contributors then
            assert(objective.center == note.center and objective.right < note.left, "Contributor overlaps objective")
        else
            assert(objective.bottom <= note.top)
        end
    end
    if not dual then
        assert(party.track.center > f:GetHeight() / 2)
        assert(not f.personalTag:IsShown() and not f.personalLabel:IsShown() and not f.personalBar:IsShown())
        countCheck(f.check, f.checkGlow, f.personalLabel, false)
        return
    end
    local you = progressRow(f, f.personalTag, f.personalBar, f.personalLabel, "You")
    assert(f.personalBar:GetHeight() == 5 and select(2, f.count:GetFont()) > select(2, f.personalLabel:GetFont()))
    assert(you.track.top - party.track.bottom >= 8, "Party and personal bars are too close together")
    assert(party.name.bottom <= you.name.top and party.value.bottom <= you.value.top)
    assert(party.name.left == you.name.left and party.value.right == you.value.right)
    assert(party.track.left == you.track.left and party.track.right == you.track.right)
end

ns.Alerts:Preview()
local card = find("Supper at the Lodge")
assert(not card:IsMouseEnabled() and stub.Text(card.count) == "12/18")
assert(card.bar:IsShown() and math.abs(card.bar:GetValue() - 12/18) < .001)
checkProgress(card, true)
checkBadge(card, 1)
checks(card, false, false)
local still = stillGlow(card)
advance(card, .25)
stillGlow(card, still)
assert(stub.Text(card.note) == colored("Mira", "MAGE") and not card.pulse:IsShown())
assert(card.scope:IsShown() and stub.Text(card.scope) == "Preview")
assert(stub.Text(card.personalLabel) == "2/6" and not card.check:IsShown())
assert(math.abs(card.personalBar:GetValue() - 2/6) < .001)
color(card.personalTag, {api.ClassColor("MAGE")})
color(card.personalLabel, {api.ClassColor("MAGE")})
color(card.personalBar, {api.ClassColor("MAGE")})
color(card.title, api.Colors().TITLE)
color(card.rimGlow, {api.Accent()})
color(card.partyTag, {api.Accent()})
color(card.count, {api.Accent()})
local firstFont, firstScale = card.title:GetFont(), dui:Get("general", "fontScale")
local defaultMeasure = stub.measure
stub.measure = function(fs)
    local size = select(2, fs:GetFont()) or 12
    return textLength(fs) * size * .57, size
end
dui:Set("general", "font", "fira")
dui:Set("general", "fontScale", 1.6)
dui:Set("general", "accentColor", {.8, .55, .2})
stub.RunTimers()
assert(card:IsShown() and card.title:GetFont() ~= firstFont and card.title:GetFont() == api.Font())
checkProgress(card, true)
checkBadge(card, 1)
assert(stub.Text(card.note) == colored("Mira", "MAGE"))
color(card.rimGlow, {api.Accent()})
color(card.personalBar, {api.ClassColor("MAGE")})
color(card.count, {api.Accent()})
stub.measure = defaultMeasure
dui:Set("general", "fontScale", firstScale)
stub.RunTimers()

-- A reused item card should lose its preview caption. A partial report can
-- keep a Party count without showing a personal row we cannot confirm.
ns:Toast({title = "Rear Guard Patrol", kind = "item", objective = "Riptear's Heart",
    note = "Mira +1", have = 1, need = 2, count = "1/2", personal = {previous = 0, have = 0, need = 1}})
assert(find("Rear Guard Patrol") == card and not card.scope:IsShown())
checkProgress(card, true)
checkBadge(card) -- A plain note containing "+1" is not a structured item gain.
assert(card.bar:GetValue() == .5 and card.personalBar:GetValue() == 0)
ns:Toast({title = "Rear Guard Patrol", kind = "item", objective = "Riptear's Heart",
    note = "Mira +1", gain = 1, contributors = {{unit = "party1", name = "Mira"}},
    have = 1, need = 2, count = "1/2 *", scope = "2 reporting"})
checkProgress(card, false)
checkBadge(card, 1)
checks(card, false, false)
assert(stub.Text(card.note) == colored("Mira", "HUNTER"))
assert(card.scope:IsShown() and stub.Text(card.scope) == "2 reporting")
ns:Toast({title = "Rear Guard Patrol", kind = "item", objective = "Riptear's Heart",
    note = "+1", gain = 1, have = 2, need = 2, count = "2/2 *",
    reportedComplete = true, scope = "2 done, 1 unknown"})
checkProgress(card, false)
checkBadge(card, 1)
checks(card, false, "still")
color(card.count, api.Colors().GOOD)

-- Check the actual DaylightUI bar as well as the green labels. The next
-- regular notification on the same frame must restore the theme's sweep.
ns:Toast({title = "Rear Guard Patrol", kind = "item", objective = "Riptear's Heart",
    note = "+1", gain = 1,
    personal = {previous = 0, have = 1, need = 1},
    previous = 1, have = 2, need = 2, count = "2/2", complete = true, scope = "Objective complete"})
assert(find("Rear Guard Patrol") == card and stub.Text(card.count) == "2/2" and card.bar:GetValue() == 1)
checkProgress(card, true)
assert(card.scope:IsShown() and stub.Text(card.scope):find("[Cc]omplete"))
checkBadge(card, 1)
checks(card, "still", "still")
assert(not card.pulse:IsShown())
for _, region in ipairs({card.objective, card.scope, card.partyTag, card.count, card.bar,
        card.personalTag, card.personalLabel, card.personalBar}) do
    color(region, api.Colors().GOOD)
end
-- Preview Mira is a mage regardless of either real party member's class.
stub.units.player.class = "HUNTER"
ns.Alerts:Preview()
assert(find("Supper at the Lodge") == card and card.bar.__barColor[1] == 1)
checkBadge(card, 1)
assert(stub.Text(card.note) == colored("Mira", "MAGE"))
checks(card, false, false)
assert(stub.Text(card.scope) == "Preview")
color(card.personalBar, {api.ClassColor("HUNTER")})
color(card.count, {api.Accent()})
stub.units.player.class = "MAGE"

-- Remote credit has its own glow, independent of the local credit pulse.
-- Changing Motion on a visible card must honor the setting immediately.
ns.Alerts:Reset()
dui:Set("general", "motion", true)
stub.RunTimers()
assert(api.MotionOn())
ns.Alerts:Preview()
sustainedGlow(card, 1.5, 2)
ns.Alerts:Preview()
local initialAlpha = card.halo:GetAlpha()
advance(card, .05)
checkGain(card.bar, card.partyFX, 11/18, true)
noEffects(card.personalFX)
advance(card, .17)
brightGlow(card, initialAlpha, false)
dui:Set("general", "motion", false)
stub.RunTimers()
assert(not api.MotionOn() and card:IsShown())
stillGlow(card, still)
assert(card.bar:GetValue() == 12/18 and card.personalBar:GetValue() == 2/6)
dui:Set("general", "motion", true)
stub.RunTimers()
assert(api.MotionOn() and card.bar:GetValue() == 12/18, "Motion setting rewound the settled bar")
stillGlow(card, still)
advance(card, .75)
stillGlow(card, still)
ns.Alerts:Reset()

-- Check the native status bar itself keeps moving after the shorter icon
-- animation ends, even while the personal fill stays put.
local function advanceParty(f, seconds, target)
    local before, personal = f.bar:GetValue(), f.personalBar:GetValue()
    advance(f, seconds)
    assert(f.bar:GetValue() > before and f.bar:GetValue() < target)
    assert(f.personalBar:GetValue() == personal)
end

-- Your own drop fills the personal bar before starting the party bar.
-- Partial gains fade without shimmering.
do
    ns.Alerts:Preview("mine")
    local mine = find("Supper at the Lodge")
    local party, you = mine.partyFX, mine.personalFX
    assert(mine.personalBar:GetValue() == 1/6 and mine.bar:GetValue() == 11/18)
    advance(mine, .05)
    checkGain(mine.personalBar, you, 1/6, true)
    assert(mine.bar:GetValue() == 11/18)
    noEffects(party)
    advance(mine, .40) -- .45
    checkGain(mine.personalBar, you, 1/6, true)
    assert(mine.bar:GetValue() == 11/18)
    noEffects(party)
    advance(mine, .06) -- .51
    assert(mine.personalBar:GetValue() == 2/6 and mine.bar:GetValue() > 11/18)
    checkGain(mine.personalBar, you, 1/6, false)
    checkGain(mine.bar, party, 11/18, true)
    advanceParty(mine, .17, 12/18) -- .68
    advanceParty(mine, .23, 12/18) -- .91
    noEffects(you)
    checkGain(mine.bar, party, 11/18, true)
    advance(mine, .02) -- .93
    assert(mine.bar:GetValue() == 12/18)
    checkGain(mine.bar, party, 11/18, false)
    advance(mine, .44)
    noEffects(party)
    noEffects(you)
    -- With only the party bar visible, even a local drop starts immediately.
    ns.settings.personalProgress = false
    ns.Alerts:Preview("mine")
    advance(mine, .05)
    checkProgress(mine, false)
    checkGain(mine.bar, party, 11/18, true)
    noEffects(you)
    ns.Alerts:Preview("complete")
    checkProgress(mine, false)
    checks(mine, false, false)
    advance(mine, .58)
    checks(mine, false, "peak")
    ns.settings.personalProgress = nil
    ns.Alerts:Reset()
end

-- Both last-credit previews should animate two green tracks, keeping
-- the pickup objective distinct from a kill promoted to turn-in readiness.
for _, sample in ipairs({
    {preview = "complete", title = "Supper at the Lodge", kind = "item", objective = "Bear Meat",
        scope = "Objective complete", party = 18, you = 6},
    {preview = "finish", title = "The Runaway Flock", kind = "ready", objective = "Ready to turn in",
        scope = "Preview", party = 3, you = 5},
}) do
    ns.Alerts:Preview(sample.preview)
    local f = find(sample.title)
    local party, you = (sample.party - 1) / sample.party, (sample.you - 1) / sample.you
    assert(f.card.kind == sample.kind and f.card.localCredit)
    assert(stub.Text(f.objective) == sample.objective and f.card.scope == sample.scope)
    local caption = stub.Text(f.scope)
    assert(f.scope:IsShown() and (caption == sample.scope or (sample.preview == "complete" and caption == "Complete")))
    assert(stub.Text(f.count) == sample.party .. "/" .. sample.party and f.bar:GetValue() == party)
    assert(stub.Text(f.personalLabel) == sample.you .. "/" .. sample.you and f.personalBar:GetValue() == you)
    checkProgress(f, true)
    checkBadge(f, 1)
    checks(f, false, false)
    color(f.bar, api.Colors().GOOD)
    color(f.personalBar, api.Colors().GOOD)
    advance(f, .20)
    checkGain(f.personalBar, f.personalFX, you, true)
    noEffects(f.partyFX)
    advance(f, .25) -- .45, just before the first fill ends
    assert(f.bar:GetValue() == party and f.personalBar:GetValue() < 1)
    noEffects(f.partyFX)
    checks(f, false, false)
    advance(f, .02) -- .47, only the personal bar has finished
    assert(f.bar:GetValue() > party and f.personalBar:GetValue() == 1)
    checks(f, true, false)
    advanceParty(f, .11, 1) -- .58, personal peak
    checks(f, "peak", false)
    advanceParty(f, .10, 1) -- .68
    checkGain(f.bar, f.partyFX, party, true)
    checkShimmer(f.personalBar, f.personalFX, "middle")
    advanceParty(f, .13, 1) -- .81
    assert(f.check:GetWidth() == 16)
    advanceParty(f, .10, 1) -- .91, party check still waiting
    checks(f, "still", false)
    noEffects(f.personalFX)
    advance(f, .02) -- .93
    assert(f.bar:GetValue() == 1)
    checks(f, "still", true)
    checkShimmer(f.bar, f.partyFX, "left")
    advance(f, .11) -- 1.04, party peak
    checks(f, "still", "peak")
    advance(f, .10)
    checkShimmer(f.bar, f.partyFX, "middle")
    advance(f, .13) -- 1.27
    assert(f.partyCheck:GetWidth() == 16)
    advance(f, .08) -- 1.35
    checks(f, "still", "still")
    checkShimmer(f.bar, f.partyFX, "right")
    advance(f, .02)
    noEffects(f.partyFX)
    ns.Alerts:Reset()
end

-- A final gain promoted to ready keeps the badge. Two item drops add up,
-- while two players receiving credit for one kill still means one kill.
do
    local adapter = {Parents = function() return {} end}
    ns.members = {
        {name = "Me", key = "Me", unit = "player", status = "live", complete = true},
        {name = "Mira", key = "Mira", unit = "party1", status = "live", complete = true},
    }
    local function snapshot(kind, n)
        local title = kind == "item" and "Rear Guard Patrol" or "The Runaway Flock"
        local label = kind == "item" and "Riptear's Heart" or "Chickens slain"
        for _, m in ipairs(ns.members) do
            m.quests = {[123] = {title = title, ready = n == 1,
                objectives = {{kind = kind, label = label, have = n, need = 1, done = n == 1}}}}
        end
        local _, rows = ns.Goals.Build(ns.members, adapter, "shared")
        return rows
    end
    for _, kind in ipairs({"item", "monster"}) do
        local previous = snapshot(kind, 0)
        ns.byID = snapshot(kind, 1)
        ns.Alerts:Compare(previous, ns.byID)
        stub.Advance(.9)
        ns.Alerts:Tick()
        local promoted = find(ns.byID[123].title)
        assert(promoted.card.kind == "ready" and promoted.icon:GetTexture() == api.Media("quest-ready.png"))
        local base = promoted.halo:GetAlpha()
        advance(promoted, .16)
        assert(promoted.badgeEdge:IsShown() and select(5, promoted.badgeEdge:GetPoint(1)) ~= -81)
        brightGlow(promoted, base, true)
        advance(promoted, .2)
        checkBadge(promoted, kind == "item" and 2 or 1)
        checkProgress(promoted, true)
        ns.Alerts:Reset()
    end
    ns.byID, ns.members = nil, nil
end

-- Personal completion can animate while the party's lowest count stays put.
ns.Alerts:Preview("kill")
local kill = find("The Runaway Flock")
assert(kill == card, "The pooled pickup frame should now show the kill")
checkProgress(kill, true)
checkBadge(kill, 1)
assert(stub.Text(kill.note) == colored("You", "MAGE"))
assert(stub.Text(kill.count) == "3/5")
assert(kill.bar:GetValue() == 3/5 and kill.personalBar:GetValue() == 4/5)
checks(kill, false, false)
assert(stub.Text(kill.personalLabel) == "5/5")
color(kill.personalBar, api.Colors().GOOD)
color(kill.personalTag, api.Colors().GOOD)
color(kill.personalLabel, api.Colors().GOOD)
color(kill.partyTag, {api.Accent()})
color(kill.count, {api.Accent()})
local killAlpha = kill.halo:GetAlpha()
advance(kill, .29)
brightGlow(kill, killAlpha, true)
noEffects(kill.partyFX)
checkGain(kill.personalBar, kill.personalFX, 4/5, true)
checks(kill, false, false)
checkProgress(kill, true)
assert(kill.personalBar:GetValue() > 4/5 and kill.personalBar:GetValue() < 1 and kill.bar:GetValue() == 3/5)
advance(kill, .20)
checks(kill, true, false)
checkShimmer(kill.personalBar, kill.personalFX, "left")
advance(kill, .19)
checkShimmer(kill.personalBar, kill.personalFX, "middle")
assert(not kill.pulse:IsShown() and kill.check:IsShown() and kill.personalBar:GetValue() == 1)
advance(kill, .19)
checkShimmer(kill.personalBar, kill.personalFX, "right")
assert(not kill.personalFX.gain:IsShown())
noEffects(kill.partyFX)
advance(kill, .16)
noEffects(kill.personalFX)
checks(kill, "still", false)
ns.Alerts:Reset()
ns.Alerts:Preview("ready")
local ready = find("The Runaway Flock")
checkProgress(ready, true)
checkBadge(ready)
color(ready.objective, api.Colors().GOOD)
color(ready.rimGlow, api.Colors().GOOD)
assert(ready.bar:GetValue() == 2/3 and ready.personalBar:GetValue() == 1)
checks(ready, "still", false)
sustainedGlow(ready, 1.18, 3)
assert(ready.bar:GetValue() == 1 and ready.icon:GetTexture() == api.Media("quest-ready.png"))
ns.Alerts:Preview("ready")
advance(ready, .18)
checkGain(ready.bar, ready.partyFX, 2/3, true)
noEffects(ready.personalFX)
checks(ready, "still", false)
advance(ready, .40)
checks(ready, "still", "peak")
advance(ready, .10)
checkShimmer(ready.bar, ready.partyFX, "middle")
noEffects(ready.personalFX)
-- Reuse a still-shimmering frame for a request with no progress tracks.
ns.Alerts:Reset()
ns.Alerts:Request({id = 123, title = "Request"}, "Mira")
local request = find("Request")
assert(ready == request)
checkBadge(request)
local requestAlpha = stillGlow(request)
assert(not request.bar:IsShown() and not request.personalBar:IsShown())
assert(not request.partyTag:IsShown() and not request.personalTag:IsShown() and not request.count:IsShown())
assert(not request.personalLabel:IsShown() and not request.pulse:IsShown())
checks(request, false, false)
ns.Alerts:Move()
local mover = find("Party notifications")
checkBadge(mover)
assert(mover:IsMouseEnabled() and mover.bar:IsShown())
local moverAlpha = stillGlow(mover)
advance(request, .25)
stillGlow(request, requestAlpha)
stillGlow(mover, moverAlpha)
ns.Alerts:Reset()
assert(not mover:IsShown() and not ready:IsShown() and not card:IsShown())
assert(not ns.Alerts.lastError and not stub.errors[1], ns.Alerts.lastError or stub.errors[1])

-- Exercise the actual Unlock Frames handle without the Quests module or a
-- party. Leave the original command-only checks above independent of setup.
dui:Set("general", "motion", false)
dui:Set("general", "magnet", false)
stub.RunTimers()
local key = "plugin.QuestieTogether.notifications"
local movers = dui.Movers
ns.Alerts:SetupPlacement()
local anchor = assert(api.GetMoverFrame(key), "Missing Questie Together mover")
assert(movers.Get(key).label == "Questie Together notifications")
assert(anchor:GetWidth() == card:GetWidth() and anchor:GetHeight() == card:GetHeight())
local initial = {anchor:GetPoint(1)}
local scale = anchor:GetScale()
assert(initial[1] == "CENTER" and initial[2] == UIParent and not anchor:IsMouseEnabled())
local startY = (initial[3] == "TOP" and 0 or .5) - initial[5] * scale / UIParent:GetHeight()
assert(initial[4] == 0 and math.abs(startY - .18) < .001)
assert(movers.Unlock() and api.IsUnlocked())
local handle = assert(movers.Handle(key))
assert(handle:IsShown() and handle:IsMouseEnabled())
assert(mover:IsShown() and mover.editor == "daylight" and not mover:IsMouseEnabled())
assert(select(2, mover:GetPoint(1)) == anchor)

-- The stub does not compute coordinates from anchors. Give the drag its
-- dropped center, then let the real handle snap, save and resize the frame.
handle:GetScript("OnDragStart")(handle)
local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
anchor.__center = {(UIParent:GetWidth() / 2 + 80) / ratio, (UIParent:GetHeight() / 2 + 64) / ratio}
handle:GetScript("OnDragStop")(handle)
local saved = assert(dui.DB.Positions()[key])
assert(math.abs(saved[1] - 80) < 1 and math.abs(saved[2] - 64) < 1)
handle:GetScript("OnMouseWheel")(handle, 1)
assert(anchor:GetScale() > scale)
assert(math.abs(mover:GetEffectiveScale() - anchor:GetEffectiveScale()) < .001)
assert(not ns.settings.toastPosition, "Daylight moves must leave the default UI position alone")
local function checkPosition()
    local point, target, relative, x, y = anchor:GetPoint(1)
    assert(point == "CENTER" and target == UIParent and relative == "CENTER")
    assert(math.abs(x * anchor:GetScale() - saved[1]) < .001 and math.abs(y * anchor:GetScale() - saved[2]) < .001)
end
checkPosition()
movers.Lock()
assert(not api.IsUnlocked() and not handle:IsShown() and not mover:IsShown())

local function checkCard()
    ns.Alerts:Preview()
    local f = find("Supper at the Lodge")
    local point, target, relative, x, y = f:GetPoint(1)
    assert(point == "CENTER" and target == anchor and relative == "CENTER" and x == 0 and y == 0)
    assert(not f:IsMouseEnabled() and math.abs(f:GetEffectiveScale() - anchor:GetEffectiveScale()) < .001)
    ns.Alerts:Reset()
end
checkCard()
assert(movers.Unlock() and handle:IsShown())
ns.settings.toasts = false
ns.Alerts:RefreshPlacement()
assert(not handle:IsShown() and not mover:IsShown())
ns.settings.toasts = true
ns.Alerts:RefreshPlacement()
assert(handle:IsShown() and api.GetMoverFrame(key) == anchor and dui.DB.Positions()[key] == saved)
checkPosition()
handle:GetScript("OnMouseUp")(handle, "RightButton")
assert(not dui.DB.Positions()[key] and anchor:GetScale() == scale)
local reset = {anchor:GetPoint(1)}
for i = 1, 5 do assert(initial[i] == reset[i]) end
movers.Lock()
checkCard()
-- The menu shortcut opens the same handle, using the pre-existing position
-- as its starting point if this Daylight profile has no saved coordinates.
ns.settings.toastPosition = {x = .7, y = .3}
movers.Apply(key)
local old = {anchor:GetPoint(1)}
assert(math.abs(old[4] * anchor:GetScale() - UIParent:GetWidth() * .2) < .001)
assert(math.abs(old[5] * anchor:GetScale() + UIParent:GetHeight() * .3) < .001)
ns.Alerts:Move()
assert(movers.Handle(key) == handle and handle:IsShown() and not mover:IsMouseEnabled())
movers.Lock()
assert(not ns.Alerts.lastError and not stub.errors[1], ns.Alerts.lastError or stub.errors[1])
print("DaylightUI Unlock Frames, notification placement, scale, suspension and reset passed")

-- Let the actual plugin registry inspect the companion's shipping metadata.
-- DaylightUI is already logged in here, without its optional Quests module.
local companion = "QuestieTogether_DaylightUI"
local folder = QuestieTogetherRoot .. "/" .. companion .. "/"
local metadata = {}
for line in io.lines(folder .. companion .. ".toc") do
    local field, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
    if field then metadata[field] = value end
end
assert(metadata.LoadOnDemand == "1" and metadata.Group == companion and metadata.Title)
stub.addonMeta[companion], stub.installedAddOns[companion] = metadata, true
stub.addonState[companion] = {["*"] = true}
stub.installedAddOns.DaylightUI, stub.installedAddOns.QuestieTogether = true, true
stub.loadedAddOns.DaylightUI, stub.loadedAddOns.QuestieTogether = true, true
local originalLoad, loads = C_AddOns.LoadAddOn, 0
C_AddOns.LoadAddOn = function(name, ...)
    if name ~= companion then return originalLoad(name, ...) end
    loads = loads + 1
    assert(loadfile(folder .. "Plugin.lua"))(name, {})
    stub.loadedAddOns[name] = true
    return true
end

local refreshes, roster, syncs, stopped = 0, 0, 0, 0
function ns:RequestRefresh() refreshes = refreshes + 1 end
function ns:UpdateRoster() roster = roster + 1 end
function ns:Resync() syncs = syncs + 1 end
ns.Sharing = {Stop = function() stopped = stopped + 1 end, QuestieAccepts = function() return false end}
assert(loadfile(QuestieTogetherRoot .. "/Config.lua"))("QuestieTogether", ns)
ns.Config:Initialize({priority = "shared"})
ns.Config:Register()
ns.Config:Register()
stub.RunTimers()
assert(not ns.Config.lastError, ns.Config.lastError)
assert(loads == 1, "Expected one load of the settings plugin")
local plugin = assert(dui.Plugins.list.QuestieTogether)
assert(plugin.addon == companion and plugin.title == "Questie Together")
assert(not plugin.untagged and not plugin.unfiled and not plugin.off)
local options, panel = dui.Options, dui.OptionsPanel
local plugins = assert(options.GetPage("plugins"))
local open
for _, group in ipairs(plugins.groups) do
    assert(group.label ~= "QuestieTogether", "Unregistered duplicate of the plugin")
    if group.label == plugin.title then
        assert(not open, "Duplicate plugin card")
        open = group.items[1]
    end
end
assert(open and open.text == "Open" and not options.IsHidden(plugins, open))
open.func()
assert(panel.Current() == "QuestieTogether.party")
local page = assert(options.GetPage(panel.Current()))
assert(page.section == plugin.section and #options.ValidatePage(page) == 0)
local rows = {}
for _, group in ipairs(page.groups) do
    for _, row in ipairs(group.items) do rows[row.label] = row end
end
for _, label in ipairs({"Enable Party Quests", "Group Shared Quests at the Top", "Keep Finished Party Chains", "Show Party Progress",
    "Prioritize Nearby Quests", "Suggest the Next Quest", "Show Progress Notifications", "Show Personal Progress", "Color Nameplate and Target Icons",
    "Use Class Colors for Party Marks", "Show Extra Party Quest Icons", "Report Past Turn-ins", "Auto-Share Local Quests", "Auto-Accept Party Quests"}) do
    assert(rows[label] and rows[label].type == "toggle", label)
end
local enabled, priority = rows["Enable Party Quests"], rows["Quest Priority"]
local chains = rows["Keep Finished Party Chains"]
assert(page.groups[2].label == "Tracker and map" and page.groups[2].items[2] == chains)
local share, accept = rows["Auto-Share Local Quests"], rows["Auto-Accept Party Quests"]
assert(not options.Get(page, share) and not options.Get(page, accept))
assert(priority.type == "dropdown" and options.Get(page, priority) == "shared")
assert(priority.values.shared and priority.values.catchup and priority.order[1] == "catchup")
assert(options.Set(page, enabled, false) and roster == 1 and not QuestieTogetherAccountDB.enabled)
assert(options.IsDisabled(page, priority) and options.IsDisabled(page, share))
assert(options.IsDisabled(page, chains) and options.Get(page, chains))
assert(not options.IsDisabled(page, enabled) and options.Set(page, enabled, true))
assert(not options.IsDisabled(page, chains) and options.Set(page, chains, false))
assert(not ns.settings.keepFinishedChains and not QuestieTogetherAccountDB.keepFinishedChains)
options.ResetItem(page, chains)
assert(ns.settings.keepFinishedChains)
local plates, marks = rows["Color Nameplate and Target Icons"], rows["Use Class Colors for Party Marks"]
assert(options.Get(page, marks) and options.Set(page, marks, false) and not ns.settings.classMarks)
assert(options.Set(page, plates, false) and options.IsDisabled(page, marks))
assert(options.Set(page, plates, true) and not options.IsDisabled(page, marks) and not options.Get(page, marks))
options.ResetItem(page, marks)
assert(ns.settings.classMarks)
local pins = rows["Show Extra Party Quest Icons"]
assert(pins.desc:find("WoW's Quest Objectives", 1, true) and pins.desc:find("Questie's map settings", 1, true))
assert(options.Set(page, pins, false) and not ns.settings.partyPins)
options.ResetItem(page, pins)
assert(ns.settings.partyPins)
local reports = rows["Report Past Turn-ins"]
assert(options.Get(page, reports) and options.Set(page, reports, false) and not ns.settings.shareTurnIns)
options.ResetItem(page, reports)
assert(ns.settings.shareTurnIns)
assert(options.Set(page, share, true) and ns.settings.autoShare and not ns.settings.autoAccept)
options.ResetItem(page, share)
assert(not ns.settings.autoShare and stopped == 1)
options.ResetItem(page, priority)
assert(ns.settings.priority == "catchup")
ns.Config:Set("priority", "shared")
assert(options.Get(page, priority) == "shared" and refreshes > 0)
local test, refresh = rows["Test notification"], rows["Refresh party progress"]
local personal = rows["Show Personal Progress"]
assert(page.groups[3].label == "Notifications" and page.groups[3].items[2] == personal)
assert(options.Get(page, personal) and not options.IsDisabled(page, personal))
assert(test and refresh and not options.IsDisabled(page, test))
assert(options.IsDisabled(page, refresh))
refresh.func()
test.func()
local sample = find("Supper at the Lodge")
assert(sample:IsShown() and syncs == 0)
checkProgress(sample, true)
checkBadge(sample, 1)
local start, barY = sample.start, select(5, sample.bar:GetPoint(1))
stub.Advance(.2)
assert(options.Set(page, personal, false) and not QuestieTogetherAccountDB.personalProgress)
assert(sample:IsShown() and not options.IsDisabled(page, test) and not ns.Alerts.lastError)
checkProgress(sample, false)
checkBadge(sample, 1)
assert(sample.bar:IsShown() and select(5, sample.bar:GetPoint(1)) < barY)
assert(options.Set(page, personal, true) and sample.start == start and find("Supper at the Lodge") == sample)
checkProgress(sample, true)
checkBadge(sample, 1)
assert(sample.bar:GetValue() == 12/18 and sample.personalBar:GetValue() == 2/6)
ns.Alerts:Preview("kill")
local done = find("The Runaway Flock")
checks(done, "still", false)
assert(done.personalBar:GetValue() == 1 and not done.pulse:IsShown())
assert(options.Set(page, personal, false))
checkProgress(done, false)
checkBadge(done, 1)
checks(done, false, false)
assert(stub.Text(done.note) == colored("You", "MAGE"))
assert(done.bar:GetValue() == 3/5)
options.Set(page, rows["Show Progress Notifications"], false)
assert(options.IsDisabled(page, test) and options.IsDisabled(page, personal))
ns.active = true
assert(not options.IsDisabled(page, refresh))
refresh.func()
assert(syncs == 1)
options.ResetItem(page, rows["Show Progress Notifications"])
assert(not options.IsDisabled(page, personal) and not options.Get(page, personal))
options.ResetItem(page, personal)
assert(ns.settings.personalProgress and QuestieTogetherAccountDB.personalProgress)
rows["Move notifications"].func()
assert(not panel.IsShown() and api.IsUnlocked() and movers.Handle(key):IsShown())
movers.Lock()
assert(not stub.ChatContains("Options ("))
assert(not stub.errors[1], stub.errors[1])
print("DaylightUI plugin discovery, settings, actions and reset passed")
