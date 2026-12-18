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
stub.measure = function(fs) return #stub.Text(fs) * 7, 14 end
assert(dui == DaylightUI and dui.loggedIn and not stub.quests)
local api = dui.API
dui:Set("general", "accent", "custom")
dui:Set("general", "accentColor", {.11, .73, .65})
dui:Set("general", "motion", false)
stub.RunTimers()
assert(not api.MotionOn() and not stub.errors[1], stub.errors[1])

local ns = {settings = {enabled = true, toasts = true}}
function ns:Module() end
function ns:Print(message) error(self.Alerts.lastError or message) end
Questie = {icons = {loot = "loot", slay = "slay", available = "request", complete = "turn-in"}}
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

local function color(label, expected)
    local rgb = {label:GetTextColor()}
    for i = 1, 3 do assert(math.abs(rgb[i] - expected[i]) < .001) end
end

ns.Alerts:Preview()
local card = find("Supper at the Lodge")
assert(not card:IsMouseEnabled() and stub.Text(card.count) == "12/18")
assert(card.bar:IsShown() and math.abs(card.bar:GetValue() - 12/18) < .001)
color(card.title, api.Colors().TITLE)
color(card.count, {api.Accent()})
local firstFont = card.title:GetFont()
dui:Set("general", "font", "fira")
dui:Set("general", "accentColor", {.8, .55, .2})
stub.RunTimers()
assert(card:IsShown() and card.title:GetFont() ~= firstFont and card.title:GetFont() == api.Font())
color(card.count, {api.Accent()})

-- Check the actual DaylightUI bar as well as the green labels. The next
-- regular notification on the same frame must restore the theme's sweep.
ns:Toast({title = "Rear Guard Patrol", kind = "item", objective = "Riptear's Heart",
    note = "You, Rowan +2", have = 2, need = 2, count = "2/2", complete = true, scope = "Objective complete"})
assert(find("Rear Guard Patrol") == card and stub.Text(card.count) == "2/2" and card.bar:GetValue() == 1)
for _, label in ipairs({card.objective, card.scope, card.count}) do color(label, api.Colors().GOOD) end
assert(card.bar.__barColor[1] == api.Colors().GOOD[1] and card.bar.__barColor[2] == api.Colors().GOOD[2])
ns.Alerts:Preview()
assert(find("Supper at the Lodge") == card and card.bar.__barColor[1] == 1)
color(card.count, {api.Accent()})

dui:Set("general", "motion", true)
stub.RunTimers()
ns.Alerts:Preview("ready")
local ready = find("The Runaway Flock")
color(ready.objective, api.Colors().GOOD)
assert(ready.bar:GetValue() < 1)
stub.Advance(.8)
ready:GetScript("OnUpdate")(ready, .8)
assert(ready.bar:GetValue() == 1 and ready.icon:GetTexture() == api.Media("quest-ready.png"))
ns.Alerts:Request({id = 123, title = "Request"}, "Mira")
assert(not find("Request").bar:IsShown())
ns.Alerts:Move()
local mover = find("Party notifications")
assert(mover:IsMouseEnabled() and mover.bar:IsShown())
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
    "Prioritize Nearby Quests", "Suggest the Next Quest", "Show Progress Notifications", "Color Nameplate and Target Icons",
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
assert(options.Set(page, enabled, false) and roster == 1 and not QuestieTogetherDB.enabled)
assert(options.IsDisabled(page, priority) and options.IsDisabled(page, share))
assert(options.IsDisabled(page, chains) and options.Get(page, chains))
assert(not options.IsDisabled(page, enabled) and options.Set(page, enabled, true))
assert(not options.IsDisabled(page, chains) and options.Set(page, chains, false))
assert(not ns.settings.keepFinishedChains and not QuestieTogetherDB.keepFinishedChains)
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
assert(test and refresh and not options.IsDisabled(page, test))
assert(options.IsDisabled(page, refresh))
refresh.func()
test.func()
assert(find("Supper at the Lodge"):IsShown() and syncs == 0)
options.Set(page, rows["Show Progress Notifications"], false)
assert(options.IsDisabled(page, test))
ns.active = true
assert(not options.IsDisabled(page, refresh))
refresh.func()
assert(syncs == 1)
options.ResetItem(page, rows["Show Progress Notifications"])
rows["Move notifications"].func()
assert(not panel.IsShown() and api.IsUnlocked() and movers.Handle(key):IsShown())
movers.Lock()
assert(not stub.ChatContains("Options ("))
assert(not stub.errors[1], stub.errors[1])
print("DaylightUI plugin discovery, settings, actions and reset passed")
