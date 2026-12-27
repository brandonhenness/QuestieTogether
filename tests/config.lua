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
            return {name = name, click = click, hint = hint, AddModifyPredicate = predicate}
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
            ApplyPosition = function(_, pos) env.QuestieTogetherAccountDB.toastPosition = pos end,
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

-- Simulate WoW loading the account file plus a different old character
-- file on each login. Only the active account table should ever change.
do
    local function login(account, character)
        local config, f, ns, env = fixture(nil, true)
        env.QuestieTogetherAccountDB, env.QuestieTogetherDB = account, character
        config:Initialize(env.QuestieTogetherAccountDB, env.QuestieTogetherDB)
        config:Register()
        assert(env.QuestieTogetherAccountDB == ns.settings and env.QuestieTogetherDB == character)
        assert(ns.settings ~= character and not ns.settings.quests and not ns.settings.pins)
        return config, f, ns.settings
    end
    local main = {badges = false, priority = "shared", objectIcons = true, objectSparkles = true,
        toasts = false, partycomplete = true, announce = true, autoAccept = true, autoShare = true,
        toastPosition = {x = .36, y = .82, extra = 1}, quests = {123}, pins = {456}}
    local alt = {inline = true, priority = "catchup", objectIcons = false, toasts = true,
        autoAccept = true, autoShare = false, toastPosition = {x = .15, y = .8}}
    local config, f, account = login(nil, main)
    assert(not account.inline and account.priority == "shared" and account.objectIcons and account.objectSparkles)
    assert(not account.toasts and account.partycomplete and account.announce and account.autoAccept and account.autoShare)
    assert(not account.personalannounce and account.partyready and account.partycounts)
    assert(account.toastPosition.x == .36 and account.toastPosition.y == .82 and not account.toastPosition.extra)
    assert(account.toastPosition ~= main.toastPosition)
    config:Command("autoaccept off")
    config:Command("announce off")
    account.toastPosition = nil
    config, f, account = login(account, alt)
    assert(not account.inline and account.objectIcons and not account.toasts and account.priority == "shared")
    assert(account.partycomplete and account.autoShare and not account.autoAccept and not account.announce)
    assert(not account.toastPosition and main.autoAccept and main.announce and main.toastPosition.x == .36)
    config:Command("priority catchup")
    config:Command("partycomplete off")
    config, f, account = login(account, main)
    assert(account.priority == "catchup" and not account.partycomplete and account.partyready and not account.toastPosition)
    config, f, account = login(account, nil)
    config:Command("import confirm")
    assert(account.objectIcons and not account.autoAccept and f.messages[1]:find("No previous"))
    config, f, account = login(account, alt)
    config:Command("import")
    assert(account.objectIcons and not account.autoAccept and f.messages[2]:find("/qtg import confirm"))
    config:Command("import confirm")
    assert(not account.objectIcons and account.autoAccept and account.toasts and not account.autoShare)
    assert(account.toastPosition ~= alt.toastPosition and account.toastPosition.x == .15)
    config, f, account = login(account, main)
    assert(not account.objectIcons and account.autoAccept and not account.autoShare)
    assert(account.toastPosition.x == .15 and main.objectIcons and main.autoShare)
    -- The old counts-only setting survives an import, but never opts anyone
    -- into sending their own messages when Questie announcements are off.
    config:Command("announce on")
    assert(account.personalannounce and not account.announce)
    config:Command("import")
    assert(f.messages[#f.messages - 1]:find("personal announcements off, party objectives on, party readiness on"))
    config:Command("import confirm")
    assert(not account.personalannounce and account.announce and account.partycomplete and account.partyready)
    assert(main.personalannounce == nil and main.partyready == nil and main.announce)
    config:Command("partyready off")
    config:Command("partycounts off")
    config, f, account = login(account, alt)
    assert(account.announce and not account.personalannounce and account.partycomplete and not account.partyready)
    assert(not account.partycounts)
    f.checks.QuestieTogether_personalannounce.set(true)
    config, f, account = login(account, main)
    assert(account.personalannounce and not account.announce and not account.partyready and not account.partycounts)
    -- Missing, malformed and reset fields must not leak from old characters.
    config, f, account = login({inline = false, autoShare = "yes", toastPosition = {x = 2, y = .5}}, main)
    assert(not account.inline and not account.announce and not account.autoShare and not account.toastPosition)
    config, f, account = login(nil, nil)
    assert(account.enabled and not account.autoShare and not account.announce and not account.partycomplete)
    assert(not account.personalannounce and not account.partyready and account.partycounts)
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
-- Questie formats every label and tooltip even when no arguments were
-- supplied. A bad format string prevents both layout and search.
local function checkQuestieText(item)
    for _, field in ipairs({"title", "subtitle", "description", "tooltip", "btnLabel"}) do
        if item[field] then string.format(item[field]) end
    end
    for _, child in pairs(item.items or {}) do checkQuestieText(child) end
end
checkQuestieText(page)
local resetHint = f.buttons["Reset notification position"].hint
assert(resetHint:find("18% from the top", 1, true))
assert(string.format(page.items.tools.items.reset.tooltip) == resetHint)
env.Questie.API.isReady = true
config:Register()
assert(f.categories == 1 and page.title == "Party" and page.order > 2 and page.order < 3)
assert(#f.headers == 6 and f.headers[3] == "Notifications" and f.headers[4] == "Party chat")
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
assert(not ns.settings.badges and not ns.settings.side and env.QuestieTogetherAccountDB == ns.settings)
assert(root.enabled.get() and trackerItems.focus.get() and trackerItems.toasts.get())
local personal, wowPersonal = trackerItems.personalProgress, f.checks.QuestieTogether_personalProgress
assert(personal.type == "checkbox" and personal.order == trackerItems.toasts.order + 1)
assert(personal.title == "Show Personal Progress" and personal.title == wowPersonal.title)
assert(personal.tooltip == wowPersonal.tooltip and personal.tooltip:find("contributor highlights", 1, true))
assert(wowPersonal.kind == "boolean" and wowPersonal.default and personal.get() and wowPersonal.get())
assert(personal.enabled() and wowPersonal.allowed() and env.QuestieTogetherAccountDB.personalProgress)
local announce, wowAnnounce = root.chat.items.personalannounce, f.checks.QuestieTogether_personalannounce
assert(announce.type == "checkbox" and announce.width == "full" and announce.order == personal.order + 1)
assert(announce.title == "Announce Personal Objective Completions" and announce.title == wowAnnounce.title)
assert(announce.tooltip == wowAnnounce.tooltip and announce.tooltip:find("even when Questie's announcements are off", 1, true))
assert(not trackerItems.announce and not f.checks.QuestieTogether_announce)
assert(announce.get() == false and wowAnnounce.default == false and wowAnnounce.get() == false)
assert(sharing.shareTurnIns.get() and f.checks.QuestieTogether_shareTurnIns.get())
f.checks.QuestieTogether_shareTurnIns.set(false)
assert(not sharing.shareTurnIns.get() and not env.QuestieTogetherAccountDB.shareTurnIns)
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
assert(not env.QuestieTogetherAccountDB.partySection and f.calls.refresh and not engine.refresh)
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
assert(not chains.get() and not env.QuestieTogetherAccountDB.keepFinishedChains and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
chains.set({}, true)
assert(wowChains.get() and not engine.refresh and f.calls.refresh)
local area, wowArea = trackerItems.localPartyQuests, f.checks.QuestieTogether_localPartyQuests
assert(area.type == "checkbox" and area.width == "full" and area.order == chains.order + 1)
assert(area.title == "Only Show Local Party Quests" and area.tooltip == wowArea.tooltip)
assert(area.tooltip:find("current zone or dungeon", 1, true) and area.get() and wowArea.get())
f.calls.refresh = nil
wowArea.set(false)
assert(not area.get() and not env.QuestieTogetherAccountDB.localPartyQuests and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
area.set({}, true)
assert(wowArea.get() and not engine.refresh and f.calls.refresh)
local nearby, wowNearby = trackerItems.nearby, f.checks.QuestieTogether_nearby
assert(nearby.title == "Prioritize Nearby Quests" and nearby.get() and wowNearby.get())
wowNearby.set(false)
assert(not nearby.get() and not env.QuestieTogetherAccountDB.nearby and area.get())
nearby.set({}, true)
assert(wowNearby.get())
engine.refresh = nil
local pins, wowPins = trackerItems.partyPins, f.checks.QuestieTogether_partyPins
assert(pins.get() and pins.width == "full" and pins.title == "Show Extra Party Quest Icons")
assert(wowPins.get() and pins.tooltip == wowPins.tooltip)
assert(pins.tooltip:find("Questie, pfQuest or Custom", 1, true) and pins.tooltip:find("WoW's Quest Objectives", 1, true))
assert(pins.tooltip:find("Questie's map settings", 1, true) and pins.tooltip:find("either layer or both", 1, true))
assert(pins.tooltip:find("blue question mark", 1, true) and pins.tooltip:find("highlight matching world map icons", 1, true))
assert(pins.tooltip:find("blue party badges", 1, true) and pins.tooltip:find("fill with gold", 1, true))
assert(pins.tooltip:find("Enable Minimap Icons", 1, true))
assert(not trackerItems.blizzardPins and not f.checks.QuestieTogether_blizzardPins and ns.settings.blizzardPins == nil)
wowPins.set(false)
assert(not pins.get() and not env.QuestieTogetherAccountDB.partyPins)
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
assert(not checks.get() and not env.QuestieTogetherAccountDB.completionChecks and engine.refresh and f.calls.refresh)
engine.refresh, f.calls.refresh = nil, nil
checks.set({}, true)
assert(wowChecks.get() and not engine.refresh and f.calls.refresh and not marks.get())
marks.set({}, true)
assert(wowMarks.get())
engine.refresh = nil
assert(not sharing.autoAccept.get() and not sharing.autoShare.get())
local decisions = {}
ns.Announcements = {Status = function() return "Personal status" end, Refresh = function()
    decisions[#decisions + 1] = ns.settings.enabled and ns.settings.personalannounce
end}
announce.set({}, true)
assert(wowAnnounce.get() and env.QuestieTogetherAccountDB.personalannounce and not ns.settings.announce and decisions[1])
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
assert(not wowPersonal.get() and not env.QuestieTogetherAccountDB.personalProgress and trackerItems.toasts.get())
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
config:Command("announce status")
assert(f.messages[#f.messages] == "Personal status" and #decisions == 5)
config:Command("announce off")
assert(not announce.get() and decisions[6] == false and not ns.settings.toasts)
f.calls.toast = false
test.click()
assert(not f.calls.toast)
f.checks.QuestieTogether_toasts.set(true)
assert(trackerItems.toasts.get() and test.allowed())
assert(personal.enabled() and wowPersonal.allowed() and not wowPersonal.get())
wowPersonal.set(true)
assert(personal.get() and env.QuestieTogetherAccountDB.personalProgress and f.calls.progress == 2)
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
config:Initialize({completionChecks = "off", personalProgress = "off", announce = "on", partycomplete = "on",
    personalannounce = "on", partyready = 1, partycounts = "off",
    objectIcons = "on", objectSparkles = 1, partyObjects = "off"})
assert(ns.settings.completionChecks == true and ns.settings.personalProgress == true and ns.settings.announce == false)
assert(ns.settings.partycomplete == false)
assert(not ns.settings.personalannounce and not ns.settings.partyready and ns.settings.partycounts)
assert(ns.settings.objectIcons == false and ns.settings.objectSparkles == false and ns.settings.partyObjects == nil)
config:Initialize({badges = true, inline = false, nameplates = false, partySection = false,
    classMarks = false, completionChecks = false, keepFinishedChains = false, localPartyQuests = false, partyPins = false,
    personalProgress = false, announce = true, partycomplete = true, objectIcons = true, objectSparkles = true, partyObjects = false})
assert(ns.settings.completionChecks == false and ns.settings.partyPins == false)
assert(ns.settings.objectIcons and ns.settings.objectSparkles and ns.settings.partyObjects == nil)
assert(not ns.settings.classMarks and not ns.settings.keepFinishedChains and not ns.settings.localPartyQuests)
config:Register()
config:Register()
config:Command("options")
assert(f.categories == 1 and f.opened == 91)
assert(f.checks.QuestieTogether_personalProgress.get() == false and ns.settings.toasts)
assert(not f.checks.QuestieTogether_personalannounce.get() and ns.settings.announce)
assert(f.checks.QuestieTogether_partycomplete.get() and ns.settings.partycomplete)
assert(f.checks.QuestieTogether_partyready.get() and ns.settings.partyready)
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
for _, cmd in ipairs({"announce", "partycomplete", "partyready", "partycounts"}) do
    assert(f.messages[#f.messages - 1]:find(cmd .. " [status|on|off]", 1, true))
end
assert(f.messages[#f.messages - 1]:find("chatpreview", 1, true))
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
assert(not wowPin.get() and not trackerPin.get() and not env.QuestieTogetherAccountDB.syncPin)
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

-- Object markers are opt-in and independent of tracker, map and NPC settings.
do
    local items = page.items.tracker.items
    local daylight = module.options.pages[1].groups[2].items
    local refreshes, previews, effects = 0, 0, 0
    ns.ObjectSparkles = {Refresh = function() effects = effects + 1 end}
    ns.ObjectMarkers = {
        Refresh = function() refreshes = refreshes + 1 end,
        Preview = function() previews = previews + 1 end,
        Status = function() return "Object status " .. refreshes end,
    }
    items.nameplates.set({}, false)
    items.partySection.set({}, false)
    items.inline.set({}, false)
    assert(refreshes == 0)
    local function check(index, key, title, default)
        local q, w, d = items[key], f.checks["QuestieTogether_" .. key], daylight[12 + index]
        assert(q.type == "checkbox" and q.width == "full" and q.order == items.partyPins.order + index)
        assert(w.kind == "boolean" and d.type == "toggle")
        assert(q.title == title and w.title == title and d.label == title)
        assert(q.tooltip == w.tooltip and d.desc == q.tooltip)
        assert(w.default == default and d.default() == default)
        return function(value, allowed)
            assert(q.get() == value and w.get() == value and d.get() == value and env.QuestieTogetherAccountDB[key] == value)
            assert(q.enabled() == allowed and w.allowed() == allowed and d.disabled() == not allowed)
        end
    end
    local icons = check(1, "objectIcons", "Show Quest Object Icons", false)
    local sparkles = check(2, "objectSparkles", "Show Quest Object Sparkles", false)
    assert(not items.partyObjects and not f.checks.QuestieTogether_partyObjects and not daylight[15])
    local gear = items.objectIcons.tooltip
    assert(gear:find("gold gear", 1, true) and gear:find("one nearby object", 1, true))
    assert(gear:find("blue when a teammate", 1, true))
    assert(gear:find("temporarily enables Interact targeting", 1, true) and gear:find("friendly NPC nameplates", 1, true))
    local sparkle = items.objectSparkles.tooltip
    assert(sparkle:find("lootable quest objects", 1, true) and sparkle:find("quest givers", 1, true))
    assert(sparkle:find("blue glints", 1, true) and sparkle:find("usual color", 1, true))
    assert(not sparkle:find("Interact targeting", 1, true))
    icons(false, true)
    sparkles(false, true)
    items.objectIcons.set({}, true)
    icons(true, true)
    assert(refreshes == 1 and effects == 0)
    daylight[14].set(true)
    sparkles(true, true)
    assert(refreshes == 1 and effects == 1)
    row.set(false)
    icons(true, false)
    sparkles(true, false)
    assert(refreshes == 2 and effects == 2)
    row.set(true)
    assert(refreshes == 3 and effects == 3)

    local function command(message)
        local before = #f.messages
        config:Command(message)
        assert(#f.messages == before + 1 and f.messages[before + 1] == "Object status " .. refreshes, message)
    end
    command(" ObJeCts ")
    command("objects status")
    config:Command("objects preview")
    assert(previews == 1 and not f.calls.preview and refreshes == 3 and effects == 3)
    command("objects off")
    icons(false, true)
    sparkles(false, true)
    command("sparkles on")
    icons(false, true)
    sparkles(true, true)
    command("sparkles off")
    assert(refreshes == 4 and effects == 6)
    command("icons on")
    icons(true, true)
    sparkles(false, true)
    command("icons off")
    assert(refreshes == 6 and effects == 6)
    command("objects on")
    icons(true, true)
    sparkles(true, true)
    assert(refreshes == 7 and effects == 7)
    assert(not items.nameplates.get() and not items.partySection.get() and not items.partyPins.get())
    local firstHelp = #f.messages + 1
    config:Command("objects bogus")
    local help = table.concat(f.messages, "\n", firstHelp)
    assert(help:find("objects [status|preview|on|off]", 1, true) and help:find("icons|sparkles on|off", 1, true))
    assert(not help:find("partyobjects"))
    icons(true, true)
    sparkles(true, true)
end
local notifications = module.options.pages[1].groups[3]
local daylightToasts, daylightPersonal = notifications.items[1], notifications.items[2]
assert(notifications.label == "Notifications" and daylightToasts.label == "Show Progress Notifications")
assert(daylightPersonal.type == "toggle" and daylightPersonal.label == personal.title and daylightPersonal.desc == personal.tooltip)
assert(daylightPersonal.default() and daylightPersonal.get() and not daylightPersonal.disabled())
daylightPersonal.set(false)
assert(not page.items.tracker.items.personalProgress.get() and not f.checks.QuestieTogether_personalProgress.get())
assert(not env.QuestieTogetherAccountDB.personalProgress and f.calls.progress == 1)
daylightToasts.set(false)
assert(daylightPersonal.disabled() and not daylightPersonal.get())
assert(notifications.items[3].label == "Test notification" and notifications.items[5].label == "Reset notification position")
assert(notifications.items[5].desc == resetHint)
-- All three settings surfaces share the same independent chat options.
-- Preview is local even while all three message types are disabled.
do
    local questie, daylight = page.items.chat, module.options.pages[1].groups[4]
    assert(questie.title == "Party chat" and daylight.label == questie.title)
    local resets, refreshes, previews = 0, 0, 0
    ns.PartyCompletions = {
        Reset = function() resets = resets + 1 end,
        Status = function() return ns.settings.partycomplete and "Completions on" or "Completions off" end,
    }
    ns.Announcements = {
        Refresh = function() refreshes = refreshes + 1 end,
        Preview = function() previews = previews + 1 end,
        Status = function() return "Personal status" end,
    }
    local sample = daylight.items[5]
    assert(sample.type == "button" and sample.label == "Preview Chat Messages")
    assert(sample.desc:find("Only you see them") and sample.desc == questie.items.chatpreview.tooltip)
    sample.func()
    questie.items.chatpreview.func()
    f.buttons[sample.label].click()
    config:Command(" CHATPREVIEW ")
    assert(previews == 4 and resets == 0 and refreshes == 0)
    for i, spec in ipairs({
        {"personalannounce", "Announce Personal Objective Completions", false, "announce"},
        {"partycomplete", "Announce Party Objective Completions", false},
        {"partyready", "Announce Party Ready to Turn In", false},
        {"partycounts", "Include Party Progress", true},
    }) do
        local key, title, default, cmd = unpack(spec)
        local q, w, d = questie.items[key], f.checks["QuestieTogether_" .. key], daylight.items[i]
        assert(q.type == "checkbox" and q.width == "full" and q.order == questie.items.personalannounce.order + i - 1)
        assert(q.title == title and w.title == q.title and d.label == q.title)
        assert(w.kind == "boolean" and d.type == "toggle" and w.default == default and d.default() == default)
        assert(w.tooltip == q.tooltip and d.desc == q.tooltip)
        if not default then assert(q.tooltip:find("regular party chat", 1, true)) end
        local before = resets
        local function check(on, allowed, total)
            assert(q.get() == on and w.get() == on and d.get() == on and env.QuestieTogetherAccountDB[key] == on)
            assert(q.enabled() == allowed and w.allowed() == allowed and d.disabled() == not allowed)
            assert(resets == before + total and refreshes == resets and not daylightToasts.get())
        end
        check(default, true, 0)
        d.set(not default)
        check(not default, true, 1)
        row.set(false)
        check(not default, false, 2)
        row.set(true)
        w.set(default)
        check(default, true, 4)
        q.set({}, true)
        local total = default and 4 or 5
        check(true, true, total)
        local function command(arg, on, changed)
            local messages = #f.messages
            config:Command(" " .. (cmd or key):upper() .. " " .. arg .. " ")
            if changed then total = total + 1 end
            check(on, true, total)
            local status = key == "personalannounce" and ns.Announcements:Status()
                or key == "partycounts" and ("Include Party Progress  ·  " .. (on and "On" or "Off"))
                or ns.PartyCompletions:Status()
            assert(#f.messages == messages + 1 and f.messages[messages + 1] == status)
        end
        command("status", true)
        command("off", false, true)
        command("", false)
        command("on", true, true)
        command("on", true)
    end
    assert(ns.settings.personalannounce and ns.settings.partycomplete and ns.settings.partyready and ns.settings.partycounts)
    assert(not ns.settings.announce and previews == 4)
    ns.PartyCompletions, ns.Announcements = nil, nil
end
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
