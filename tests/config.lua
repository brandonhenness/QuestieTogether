-- Questie, Blizzard and optional DaylightUI all edit the same preferences.
local function fixture(engine, ready)
    local f = {calls = {}, checks = {}, categories = 0, updates = 0, messages = {}, headers = {}, buttons = {}}
    local function predicate(row, fn) row.allowed = fn end
    local env = setmetatable({
        QuestieLoader = {_modules = {QuestieOptionsEngine = engine}},
        Questie = {API = {isReady = ready, RegisterOnReady = function(fn) f.ready = fn end}},
        InCombatLockdown = function() return f.combat end,
        IsInGroup = function() return f.grouped end,
        CreateSettingsListSectionHeaderInitializer = function(name) return {heading = name} end,
        CreateSettingsButtonInitializer = function(name, label, click, hint, searchable)
            assert(label and click and hint and searchable == false)
            return {name = name, click = click, AddModifyPredicate = predicate}
        end,
        Settings = {
            RegisterVerticalLayoutCategory = function(name)
                assert(name == "Questie Together")
                f.categories = f.categories + 1
                local function add(_, row)
                    if row.heading then f.headers[#f.headers + 1] = row.heading
                    else f.buttons[row.name] = row end
                end
                return {GetID = function() return 91 end}, {AddInitializer = add}
            end,
            VarType = {Boolean = "boolean", String = "string"},
            RegisterProxySetting = function(_, id, kind, title, default, get, set)
                assert(not f.checks[id])
                local setting = {kind = kind, title = title, default = default, get = get, set = set, AddModifyPredicate = predicate,
                    NotifyUpdate = function() f.updates = f.updates + 1 end}
                f.checks[id] = setting
                return setting
            end,
            CreateControlTextContainer = function()
                return {Add = function(self, key, value) self[key] = value end, GetData = function(self) return self end}
            end,
            CreateDropdown = function(_, setting, options) setting.values = options() return setting end,
            CreateCheckbox = function(_, setting, hint) setting.tooltip = hint return setting end,
            RegisterAddOnCategory = function() assert(not f.added) f.added = true end,
            OpenToCategory = function(id) f.opened = id end,
        },
    }, {__index = _G})
    env._G = env
    local ns = {
        RequestRefresh = function() f.calls.refresh = true end,
        UpdateRoster = function() f.calls.roster = true end,
        Print = function(_, message) table.insert(f.messages, message) end,
        Sharing = {Stop = function() f.calls.stop = true end, QuestieAccepts = function() return true end},
        Sync = {ResetPin = function() f.calls.pinReset = true end,
            Resync = function() f.calls.pinSync = true end},
        Alerts = {Reset = function() f.calls.reset = true end,
            RefreshPlacement = function() f.calls.placement = true end,
            RefreshProgress = function() f.calls.progress = (f.calls.progress or 0) + 1 end,
            Preview = function(_, kind) f.calls.toast = kind end,
            Move = function() f.calls.move = true end,
            ResetPosition = function() f.calls.place = true end},
        Preview = function() f.calls.preview = true end,
        Open = function() f.calls.open = true end,
        Status = function() f.calls.status = true end,
        Resync = function() f.calls.resync = true end,
    }
    setfenv(assert(loadfile("Config.lua")), env)("QuestieTogether", ns)
    return ns.Config, f, ns, env
end

local tracker = {}
local engine = {tabs = {tracker = tracker}}
function engine:ShowFrame() self.shown = true end
function engine:QueueRefresh() self.refresh = true end
local config, f, ns, env = fixture(engine, false)
assert(engine.tabs.tracker == tracker and engine.tabs.questieTogether)
config:Initialize({badges = false, side = "right", autoAccept = 1})
config:Register()
assert(f.added and f.categories == 1 and not config.lastError)
config:Open()
assert(f.categories == 1 and f.opened == 91)
f.messages = {}
local page = engine.tabs.questieTogether:Initialize()
env.Questie.API.isReady = true
config:Register()
assert(f.categories == 1 and page.title == "Party" and page.order > 2 and page.order < 3)
assert(#f.headers == 5 and f.headers[3] == "Notifications")
assert(f.checks.QuestieTogether_priority.values.shared == "Shared by everyone first")
assert(f.checks.QuestieTogether_priority.values.catchup == "Catch up on earlier steps")
local test = f.buttons["Test notification"]
assert(test.allowed() and not f.buttons["Refresh party progress"].allowed())
for _, kind in ipairs({"item", "kill", "ready", "mine", "complete", "finish", "item"}) do
    test.click()
    assert(f.calls.toast == kind, "Unexpected notification preview at " .. kind)
end
f.buttons["Party sync status"].click()
assert(f.calls.status)
local root, trackerItems, sharing = page.items, page.items.tracker.items, page.items.sharing.items
assert(not trackerItems.side and not trackerItems.badges and not trackerItems.inline.get())
assert(not ns.settings.badges and not ns.settings.side and env.QuestieTogetherDB == ns.settings)
assert(root.enabled.get() and trackerItems.focus.get() and trackerItems.toasts.get())
local personal, wowPersonal = trackerItems.personalProgress, f.checks.QuestieTogether_personalProgress
assert(personal.type == "checkbox" and personal.order == trackerItems.toasts.order + 1)
assert(personal.title == "Show Personal Progress" and personal.title == wowPersonal.title)
assert(personal.tooltip == wowPersonal.tooltip and personal.tooltip:find("contributor highlights", 1, true))
assert(wowPersonal.kind == "boolean" and wowPersonal.default and personal.get() and wowPersonal.get())
assert(personal.enabled() and wowPersonal.allowed() and env.QuestieTogetherDB.personalProgress)
local announce, wowAnnounce = trackerItems.announce, f.checks.QuestieTogether_announce
assert(announce.type == "checkbox" and announce.width == "full" and announce.order == personal.order + 1)
assert(announce.title == "Add Party Progress to Questie Announcements" and announce.title == wowAnnounce.title)
assert(announce.tooltip == wowAnnounce.tooltip and announce.tooltip:find("Party 12/16 via Questie Together", 1, true))
assert(announce.get() == false and wowAnnounce.default == false and wowAnnounce.get() == false)
assert(sharing.shareTurnIns.get() and f.checks.QuestieTogether_shareTurnIns.get())
f.checks.QuestieTogether_shareTurnIns.set(false)
assert(not sharing.shareTurnIns.get() and not env.QuestieTogetherDB.shareTurnIns)
assert(engine.refresh)
engine.refresh = nil
config:Command(" MOVE ")
config:Command("reset")
assert(f.calls.move and f.calls.place and not f.calls.reset)
f.calls.move, f.calls.place = nil, nil
config:Command("toast move")
config:Command("toast reset")
assert(f.calls.move and f.calls.place and not f.calls.reset)
local section = trackerItems.partySection
assert(section.type == "checkbox" and section.width == "full" and section.get())
assert(section.title == "Group Shared Quests at the Top" and section.tooltip:find("WoW or Questie", 1, true))
section.set({}, false)
assert(not env.QuestieTogetherDB.partySection and f.calls.refresh and not engine.refresh)
assert(not f.checks.QuestieTogether_partySection.get() and f.updates == 1)
f.checks.QuestieTogether_partySection.set(true)
assert(engine.refresh and section.get() and f.updates == 1)
f.checks.QuestieTogether_partySection.set(false)
engine.refresh = nil
config:Command("section on")
assert(section.get() and engine.refresh and not trackerItems.inline.get() and trackerItems.focus.get())
engine.refresh, f.calls.refresh = nil, nil
local chains, wowChains = trackerItems.keepFinishedChains, f.checks.QuestieTogether_keepFinishedChains
assert(chains.type == "checkbox" and chains.width == "full" and chains.order == section.order + 1)
assert(chains.title == "Keep Finished Party Chains" and chains.tooltip == wowChains.tooltip)
assert(chains.get() and wowChains.get() and chains.enabled() and wowChains.allowed())
wowChains.set(false)
assert(not chains.get() and not env.QuestieTogetherDB.keepFinishedChains and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
chains.set({}, true)
assert(wowChains.get() and not engine.refresh and f.calls.refresh)
local area, wowArea = trackerItems.localPartyQuests, f.checks.QuestieTogether_localPartyQuests
assert(area.type == "checkbox" and area.width == "full" and area.order == chains.order + 1)
assert(area.title == "Only Show Local Party Quests" and area.tooltip == wowArea.tooltip)
assert(area.tooltip:find("current zone or dungeon", 1, true) and area.get() and wowArea.get())
f.calls.refresh = nil
wowArea.set(false)
assert(not area.get() and not env.QuestieTogetherDB.localPartyQuests and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
area.set({}, true)
assert(wowArea.get() and not engine.refresh and f.calls.refresh)
local nearby, wowNearby = trackerItems.nearby, f.checks.QuestieTogether_nearby
assert(nearby.title == "Prioritize Nearby Quests" and nearby.get() and wowNearby.get())
wowNearby.set(false)
assert(not nearby.get() and not env.QuestieTogetherDB.nearby and area.get())
nearby.set({}, true)
assert(wowNearby.get())
engine.refresh = nil
local pins, wowPins = trackerItems.partyPins, f.checks.QuestieTogether_partyPins
assert(pins.get() and pins.width == "full" and pins.title == "Show Extra Party Quest Icons")
assert(wowPins.get() and pins.tooltip == wowPins.tooltip)
assert(pins.tooltip:find("Questie, pfQuest or Custom", 1, true) and pins.tooltip:find("WoW's Quest Objectives", 1, true))
assert(pins.tooltip:find("Questie's map settings", 1, true) and pins.tooltip:find("either layer or both", 1, true))
assert(pins.tooltip:find("removes only the icons and areas added by Questie Together", 1, true))
assert(not trackerItems.blizzardPins and not f.checks.QuestieTogether_blizzardPins and ns.settings.blizzardPins == nil)
wowPins.set(false)
assert(not pins.get() and not env.QuestieTogetherDB.partyPins)
pins.set({}, true)
assert(wowPins.get())
engine.refresh, f.calls.refresh = nil, nil
local nameplates = trackerItems.nameplates
local marks, wowMarks = trackerItems.classMarks, f.checks.QuestieTogether_classMarks
assert(marks.type == "checkbox" and marks.get() and marks.enabled() and wowMarks.get() and wowMarks.allowed())
assert(marks.title == "Use Class Colors for Party Marks" and marks.tooltip == wowMarks.tooltip)
local checks, wowChecks = trackerItems.completionChecks, f.checks.QuestieTogether_completionChecks
assert(checks.type == "checkbox" and checks.width == "full" and checks.order == marks.order + 1)
assert(checks.title == "Show Checks and Question Marks" and checks.tooltip == wowChecks.tooltip)
assert(checks.tooltip:find("green check", 1, true) and checks.tooltip:find("light gray ?", 1, true))
assert(checks.get() and wowChecks.get() and checks.enabled() and wowChecks.allowed())
assert(nameplates.type == "checkbox" and nameplates.width == "full" and nameplates.get())
assert(nameplates.title:find("Nameplate") and nameplates.title:find("Target"))
assert(nameplates.tooltip:find("Questie") and nameplates.tooltip:find("Nameplates"))
assert(nameplates.tooltip:find("party frame order") and nameplates.tooltip:find("role sorting"))
for color, cue in pairs({FFD24A = "Gold", ["52B5FF"] = "Blue", ["49EA84"] = "Green", CE93FF = "Violet", B9C0C9 = "Gray"}) do
    assert(nameplates.tooltip:find(cue, 1, true))
    assert(nameplates.description:find("|cFF" .. color, 1, true))
end
nameplates.set({}, false)
assert(not ns.settings.nameplates and f.calls.refresh and not engine.refresh)
assert(not marks.enabled() and not wowMarks.allowed() and marks.get())
assert(not checks.enabled() and not wowChecks.allowed() and checks.get())
config:Command("nameplates on")
assert(nameplates.get() and engine.refresh)
assert(marks.enabled() and wowMarks.allowed())
f.calls.refresh = nil
wowMarks.set(false)
assert(not marks.get() and not ns.settings.classMarks and f.calls.refresh)
assert(checks.enabled() and wowChecks.allowed() and checks.get())
engine.refresh, f.calls.refresh = nil, nil
wowChecks.set(false)
assert(not checks.get() and not env.QuestieTogetherDB.completionChecks and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
checks.set({}, true)
assert(wowChecks.get() and not engine.refresh and f.calls.refresh and not marks.get())
marks.set({}, true)
assert(wowMarks.get())
engine.refresh = nil
assert(not sharing.autoAccept.get() and not sharing.autoShare.get())
local decisions = {}
ns.Announcements = {Refresh = function()
    decisions[#decisions + 1] = ns.settings.enabled and ns.settings.announce
end}
announce.set({}, true)
assert(wowAnnounce.get() and env.QuestieTogetherDB.announce and decisions[1])
root.enabled.set({}, false)
assert(not announce.enabled() and not wowAnnounce.allowed() and announce.get() and decisions[2] == false)
assert(not f.checks.QuestieTogether_inline.allowed() and not test.allowed())
assert(not personal.enabled() and not wowPersonal.allowed() and personal.get())
assert(f.calls.roster and not sharing.autoAccept.enabled() and not trackerItems.focus.enabled() and not nameplates.enabled())
assert(not section.enabled() and not marks.enabled() and not wowMarks.allowed())
assert(not checks.enabled() and not wowChecks.allowed() and checks.get())
assert(not chains.enabled() and not wowChains.allowed() and chains.get())
assert(not area.enabled() and not wowArea.allowed() and area.get())
assert(not pins.enabled() and not wowPins.allowed() and pins.get())
root.enabled.set({}, true)
assert(announce.enabled() and wowAnnounce.allowed() and decisions[3])
assert(pins.enabled() and wowPins.allowed() and pins.get())
assert(chains.enabled() and wowChains.allowed())
assert(area.enabled() and wowArea.allowed())
assert(nameplates.enabled() and nameplates.get() and section.enabled() and section.get())
assert(trackerItems.priority.options.shared and trackerItems.priority.sortOrder[1] == "catchup")
trackerItems.priority.set("shared")
trackerItems.priority.set("bogus")
assert(trackerItems.priority.get() == "shared")
sharing.autoShare.set({}, true)
sharing.autoShare.set({}, false)
assert(f.calls.stop)
sharing.autoAccept.set({}, true)
assert(f.messages[1]:find("Questie") and ns.settings.autoAccept)
f.calls.placement, f.calls.reset = nil, nil
personal.set({}, false)
assert(not wowPersonal.get() and not env.QuestieTogetherDB.personalProgress and trackerItems.toasts.get())
assert(f.calls.progress == 1 and not f.calls.placement and not f.calls.reset and test.allowed())
wowPersonal.set(false)
assert(f.calls.progress == 1)
trackerItems.toasts.set({}, false)
assert(f.calls.reset and f.calls.placement and not ns.settings.toasts)
assert(not test.allowed() and not f.checks.QuestieTogether_toasts.get())
assert(not personal.enabled() and not wowPersonal.allowed() and not personal.get())
assert(announce.enabled() and wowAnnounce.allowed() and announce.get() and #decisions == 3)
wowAnnounce.set(false)
assert(not announce.get() and decisions[4] == false)
config:Command("announce on")
assert(wowAnnounce.get() and decisions[5] and not ns.settings.toasts)
config:Command("announce off")
assert(not announce.get() and decisions[6] == false and not ns.settings.toasts)
f.calls.toast = false
test.click()
assert(not f.calls.toast)
f.checks.QuestieTogether_toasts.set(true)
assert(trackerItems.toasts.get() and test.allowed())
assert(personal.enabled() and wowPersonal.allowed() and not wowPersonal.get())
wowPersonal.set(true)
assert(personal.get() and env.QuestieTogetherDB.personalProgress and f.calls.progress == 2)
config:Command("inline on")
assert(engine.refresh and f.calls.refresh and trackerItems.inline.get())
config:Command("")
config:Command("preview")
assert(f.calls.open and f.calls.preview)

local search = "other"
engine.popup = {searchBox = {GetText = function() return search end, SetText = function(_, text) search = text end}}
env.QuestieStandaloneSettings_Tab_questieTogether = {button = {Click = function() f.clicked = true end}}
f.combat = true
config:Command("options")
assert(not engine.shown and not f.clicked)
f.combat = false
config:Command("options")
assert(engine.shown and f.clicked and search == "" and f.categories == 1)

-- A build with tabs already enumerated must not receive a second native page.
local late = {tabs = {tracker = tracker}, ShowFrame = engine.ShowFrame}
config, f, ns = fixture(late, true)
assert(not late.tabs.questieTogether)
for _, pos in ipairs({"top", {}, {x = false, y = 1}, {x = -1, y = .2}, {x = .5, y = 0/0}, {x = .5, y = 1.1}}) do
    config:Initialize({toastPosition = pos})
    assert(not ns.settings.toastPosition)
end
config:Initialize({toastPosition = {x = .8, y = .35, other = "discarded"}})
assert(ns.settings.toastPosition.x == .8 and ns.settings.toastPosition.y == .35 and not ns.settings.toastPosition.other)
config:Initialize({completionChecks = "off", personalProgress = "off", announce = "on"})
assert(ns.settings.completionChecks == true and ns.settings.personalProgress == true and ns.settings.announce == false)
config:Initialize({badges = true, inline = false, nameplates = false, partySection = false,
    classMarks = false, completionChecks = false, keepFinishedChains = false, localPartyQuests = false, partyPins = false,
    personalProgress = false, announce = true})
assert(ns.settings.completionChecks == false and ns.settings.partyPins == false)
assert(not ns.settings.classMarks and not ns.settings.keepFinishedChains and not ns.settings.localPartyQuests)
config:Register()
config:Register()
config:Command("options")
assert(f.categories == 1 and f.opened == 91)
assert(f.checks.QuestieTogether_personalProgress.get() == false and ns.settings.toasts)
assert(f.checks.QuestieTogether_announce.get() and ns.settings.announce)
assert(not f.checks.QuestieTogether_inline.get() and not f.checks.QuestieTogether_side)
f.checks.QuestieTogether_inline.set(true)
assert(ns.settings.inline and f.updates == 0)
config:Command("inline off")
assert(f.updates == 1 and not ns.settings.inline)
local fallback = f.checks.QuestieTogether_nameplates
assert(not fallback.get() and fallback.tooltip == nameplates.tooltip)
fallback.set(true)
assert(ns.settings.nameplates and f.updates == 1)
config:Command("nameplates off")
assert(not fallback.get() and f.updates == 2)
config:Command("nameplates bogus")
assert(not fallback.get() and f.messages[#f.messages]:find("nameplates"))
assert(f.messages[#f.messages]:find("announce", 1, true))
local fallbackSection = f.checks.QuestieTogether_partySection
assert(not fallbackSection.get() and fallbackSection.tooltip == section.tooltip)
fallbackSection.set(true)
assert(ns.settings.partySection and f.updates == 2)
config:Command(" SECTION off ")
assert(not fallbackSection.get() and f.updates == 3)
config:Command("section bogus")
assert(not fallbackSection.get() and f.messages[#f.messages]:find("section"))

-- The Blizzard category is independent of Questie's startup and loads
-- even when the optional settings providers are missing or incompatible.
config, f = fixture(late, false)
config:Initialize()
config:Register()
assert(f.categories == 1 and f.added)

-- A login during combat defers the optional module. Both other settings
-- surfaces remain usable and updating one never calls back into its setter.
engine = {tabs = {tracker = tracker}, ShowFrame = engine.ShowFrame, QueueRefresh = engine.QueueRefresh}
config, f, ns, env = fixture(engine, false)
local loads, panels, module = 0, 0
env.DaylightUI = {
    API = {major = 1}, RegisterPlugin = function() end,
    RegisterModule = function(_, name, def)
        assert(not module and name == "QuestieTogether" and def.plugin == name)
        module = def
    end,
    OptionsPanel = {IsShown = function() return true end, Refresh = function() panels = panels + 1 end},
}
env.C_AddOns = {LoadAddOn = function(name)
    assert(not f.combat and name == "QuestieTogether_DaylightUI")
    loads = loads + 1
    return true
end}
config:Initialize()
page = engine.tabs.questieTogether:Initialize()
f.combat = true
config:Register()
assert(f.categories == 1 and loads == 0 and config.pendingDaylight)
f.combat = false
config:Register()
config:Register()
assert(loads == 1 and f.categories == 1 and module and not config.pendingDaylight)
local row = module.options.pages[1].groups[1].items[1]
row.set(false)
assert(engine.refresh and f.updates == 1 and not page.items.enabled.get() and panels == 0)
engine.refresh = nil
page.items.enabled.set({}, true)
assert(not engine.refresh and row.get() and panels == 1 and f.updates == 2)
f.checks.QuestieTogether_enabled.set(false)
assert(engine.refresh and panels == 2 and f.updates == 2 and not row.get())
local daylightArea = module.options.pages[1].groups[2].items[3]
assert(daylightArea.type == "toggle" and daylightArea.label == area.title and daylightArea.desc == area.tooltip)
assert(daylightArea.default() and daylightArea.get() and daylightArea.disabled())
row.set(true)
assert(not daylightArea.disabled())
daylightArea.set(false)
assert(not page.items.tracker.items.localPartyQuests.get() and not f.checks.QuestieTogether_localPartyQuests.get())
f.checks.QuestieTogether_localPartyQuests.set(true)
assert(daylightArea.get() and panels == 3)
local daylightNearby = module.options.pages[1].groups[2].items[4]
assert(daylightNearby.label == nearby.title and daylightNearby.default() and daylightNearby.get())
daylightNearby.set(false)
assert(not f.checks.QuestieTogether_nearby.get() and not page.items.tracker.items.nearby.get())
local sharedPin = module.options.pages[1].groups[2].items[7]
local wowPin, trackerPin = f.checks.QuestieTogether_syncPin, page.items.tracker.items.syncPin
assert(sharedPin.label == "Sync Party Pins" and sharedPin.default() and sharedPin.get())
assert(wowPin.get() and trackerPin.get() and sharedPin.desc == trackerPin.tooltip)
ns.active, ns.pins = true, {[12] = true, [54] = true}
sharedPin.set(false)
assert(not next(ns.pins) and f.calls.pinReset and not f.calls.pinSync)
assert(not wowPin.get() and not trackerPin.get() and not env.QuestieTogetherDB.syncPin)
ns.pins = {[54] = true, [39] = true}
wowPin.set(true)
assert(not next(ns.pins) and f.calls.pinSync and trackerPin.get() and sharedPin.get())
local daylightChecks = module.options.pages[1].groups[2].items[11]
assert(daylightChecks.type == "toggle" and daylightChecks.label == checks.title and daylightChecks.desc == checks.tooltip)
assert(daylightChecks.default() and daylightChecks.get() and not daylightChecks.disabled())
daylightChecks.set(false)
assert(not page.items.tracker.items.completionChecks.get() and not f.checks.QuestieTogether_completionChecks.get())
f.checks.QuestieTogether_nameplates.set(false)
assert(daylightChecks.disabled() and not daylightChecks.get())
f.checks.QuestieTogether_nameplates.set(true)
page.items.tracker.items.completionChecks.set({}, true)
assert(not daylightChecks.disabled() and daylightChecks.get() and f.checks.QuestieTogether_completionChecks.get())
local daylightPins = module.options.pages[1].groups[2].items[12]
assert(daylightPins.default() and daylightPins.get() and daylightPins.label == pins.title)
assert(daylightPins.desc == pins.tooltip)
daylightPins.set(false)
assert(not page.items.tracker.items.partyPins.get() and not f.checks.QuestieTogether_partyPins.get())
local notifications = module.options.pages[1].groups[3]
local daylightToasts, daylightPersonal = notifications.items[1], notifications.items[2]
assert(notifications.label == "Notifications" and daylightToasts.label == "Show Progress Notifications")
assert(daylightPersonal.type == "toggle" and daylightPersonal.label == personal.title and daylightPersonal.desc == personal.tooltip)
assert(daylightPersonal.default() and daylightPersonal.get() and not daylightPersonal.disabled())
daylightPersonal.set(false)
assert(not page.items.tracker.items.personalProgress.get() and not f.checks.QuestieTogether_personalProgress.get())
assert(not env.QuestieTogetherDB.personalProgress and f.calls.progress == 1)
daylightToasts.set(false)
assert(daylightPersonal.disabled() and not daylightPersonal.get())
local daylightAnnounce = notifications.items[6]
assert(notifications.items[3].label == "Test notification" and notifications.items[5].label == "Reset notification position")
assert(daylightAnnounce.type == "toggle" and daylightAnnounce.label == announce.title and daylightAnnounce.desc == announce.tooltip)
assert(daylightAnnounce.default() == false and not daylightAnnounce.get() and not daylightAnnounce.disabled())
daylightAnnounce.set(true)
assert(page.items.tracker.items.announce.get() and f.checks.QuestieTogether_announce.get() and not daylightToasts.get())
f.checks.QuestieTogether_toasts.set(true)
assert(not daylightPersonal.disabled() and not daylightPersonal.get())
page.items.tracker.items.personalProgress.set({}, true)
assert(daylightPersonal.get() and f.calls.progress == 2)

config, f, ns, env = fixture(nil, true)
env.DaylightUI = {API = {major = 1}, RegisterPlugin = function() end, RegisterModule = function() error("unreachable") end}
env.C_AddOns = {LoadAddOn = function() return nil, "DISABLED" end}
config:Initialize()
config:Register()
assert(f.added and f.categories == 1 and not config.lastError)
print("Questie Party tab, Blizzard category, shared preferences and actions passed")
