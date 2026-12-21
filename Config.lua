local addon, ns = ...
local Config = {}
ns.Config = Config
local defaults = {
    enabled = true, partySection = true, keepFinishedChains = true, localPartyQuests = true, nearby = true, inline = true, focus = true,
    toasts = true, personalProgress = true, announce = false, nameplates = true, classMarks = true, completionChecks = true, partyPins = true,
    priority = "catchup", syncPin = true, shareTurnIns = true, autoShare = false, autoAccept = false,
}
local legend, hints = {}, {}
ns.NameplateColors = {}
for i, cue in ipairs({
    {"FFD24A", "Gold", "Only you", "mine"},
    {"52B5FF", "Blue", "Only teammates", "others"},
    {"49EA84", "Green", "Everyone", "all"},
    {"CE93FF", "Violet", "You and some teammates", "some"},
    {"B9C0C9", "Gray", "Unknown", "uncertain"},
}) do
    local hex = cue[1]
    ns.NameplateColors[cue[4]] = {
        tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255,
    }
    local color = "|cFF" .. cue[1]
    legend[i] = color .. cue[3] .. "|r"
    hints[i] = color .. cue[2] .. "|r  " .. cue[3]
end
local nameplateLegend = table.concat(legend, "  ·  ")
local nameplateHint = "The glow shows who needs the kill or drop. Read marks from left to right in party frame order, including role sorting. If DaylightUI hides your frame, your mark comes first.\n\n"
    .. table.concat(hints, "\n") .. "\n\nEnable the corresponding quest icons under Questie → Nameplates."
local options = {
    {"enabled", "Enable Party Quests", "Exchange active quest IDs and objective counts with your party. Turning this off also stops alerts and automatic sharing."},
    {"partySection", "Group Shared Quests at the Top",
        "Include local quests even when you're the only one who has them. Teammates' quests also appear here, including ones you've already turned in. The quest log includes untracked quests.\n\n" ..
        "WoW or Questie can identify shared quests even when only you use Questie Together. Turn this off to group quests by zone again. Party progress and next-quest suggestions have separate settings."},
    {"keepFinishedChains", "Keep Finished Party Chains",
        "If a teammate finishes a chain while you're catching up, keep your remaining steps in Party quests for this group."},
    {"localPartyQuests", "Only Show Local Party Quests",
        "Limit Party quests to your current zone or dungeon. Uncheck this to see party quests from all areas."},
    {"nearby", "Prioritize Nearby Quests",
        "Keep pins first, then favor quests with 2 minutes left, a hand-in within 30 yards and nearby unfinished objectives. Uses your position and Questie's known locations.\n\n" ..
        "Difficult fights can move down based on party level and recommended group size. Turn this off to use party priorities alone."},
    {"inline", "Show Party Progress", "Show totals, missed credit and confirmed past turn-ins in the tracker, on map objectives and when hovering quests in the map log."},
    {"focus", "Suggest the Next Quest", "Highlight the next party goal. Turning this off keeps the tracker order."},
    {"syncPin", "Sync Party Pins",
        "Share pinned quests with teammates using Questie Together. Anyone can pin or unpin individual quests. Each player's navigation and quest filters stay personal.\n\nTurn this off to pin quests just for yourself. Switching modes clears your current pins."},
    {"toasts", "Show Progress Notifications", "Show contributions, completed quests and share requests. Move the sample in HUD Edit Mode or DaylightUI's Unlock Frames. Right-click it to reset."},
    {"personalProgress", "Show Personal Progress",
        "Show your own bar and count below Party. A green check appears beside each completed count. Turning this off keeps the party bar, its check and contributor highlights."},
    {"announce", "Add Party Progress to Questie Announcements",
        "Questie's party objective announcements must be on. In a regular party, add verified progress to the same message, " ..
        "such as \"Party 12/16 via Questie Together\". No extra messages are sent."},
    {"priority", "Quest Priority", "Choose which party goals come first at similar distances and difficulty. Quests a teammate is too low to accept move down until they reach the minimum level. Pin a quest to do it now.",
        {{"catchup", "Catch up on earlier steps"}, {"shared", "Shared by everyone first"}}},
    {"nameplates", "Color Nameplate and Target Icons", nameplateHint},
    {"classMarks", "Use Class Colors for Party Marks",
        "A solid class color means the player still needs credit. Dark gray means no matching quest.\n\nTurn this off to match active marks to the glow. Checks and question marks work with either setting."},
    {"completionChecks", "Show Checks and Question Marks",
        "Under the sword or bag, a green check means the player finished that objective. A light gray ? means progress is unknown. Each player keeps a full slot.\n\nTurn this off to use thin lines for completed objectives and missing quests, and thick gray lines for unknown progress."},
    {"partyPins", "Show Extra Party Quest Icons",
        "Fill in missing markers until everyone on the quest finishes it. Turning this off removes only the icons and areas added by Questie Together.\n\n" ..
        "Blizzard icons and areas follow WoW's Quest Objectives setting. Questie icons follow Questie's map settings with the Questie, pfQuest or Custom theme. You can use either layer or both."},
    {"shareTurnIns", "Report Past Turn-ins", "Report non-repeatable quests this character has turned in when a teammate has that quest or is catching up to it in this party. You can still see other players' reports if you turn this off."},
    {"autoShare", "Auto-Share Local Quests",
        "Offer eligible quests from your log one at a time, including new pickups. Hold Shift at pickup to skip.\n\n" ..
        "Everyone in the private party needs updated QT and at least one sharing switch on. Leave Auto-Accept off to review incoming offers."},
    {"autoAccept", "Auto-Accept Party Quests",
        "Accept eligible local offers coordinated by QT. This works with Auto-Share off. Hold Shift to review an offer. Questie's own auto-accept takes precedence."},
}

local function valid(key, value)
    if key == "priority" then return value == "catchup" or value == "shared" end
    return type(defaults[key]) == "boolean" and type(value) == "boolean"
end

function Config:Initialize(saved)
    local settings = {}
    for key, default in pairs(defaults) do
        settings[key] = default
        if type(saved) == "table" and valid(key, saved[key]) then settings[key] = saved[key] end
    end
    -- The toast center is stored as fractions from the left and top edges.
    local pos = type(saved) == "table" and saved.toastPosition
    if type(pos) == "table" and type(pos.x) == "number" and pos.x >= 0 and pos.x <= 1
        and type(pos.y) == "number" and pos.y >= 0 and pos.y <= 1 then
        settings.toastPosition = {x = pos.x, y = pos.y}
    end
    -- Honor the previous visibility choice without carrying over tracker placement.
    if type(saved) == "table" and saved.inline == nil and type(saved.badges) == "boolean" then
        settings.inline = saved.badges
    end
    ns.settings, QuestieTogetherDB = settings, settings
end

-- Questie 12.20 reads this registry once in its startup coroutine. Define
-- the page now, before PLAYER_LOGIN. Getters read our own saved preferences
-- lazily so even an unusually early Questie initialization sees safe defaults.
local modules = QuestieLoader and QuestieLoader._modules
local engine = type(modules) == "table" and modules.QuestieOptionsEngine
local pageLoaded, pageDeclared
local function enabled() return (ns.settings or defaults).enabled end
local function marksEnabled() return enabled() and (ns.settings or defaults).nameplates end
local function notifications() return enabled() and (ns.settings or defaults).toasts end
local function optionPredicate(key)
    if key == "enabled" then return nil end
    if key == "personalProgress" then return notifications end
    return (key == "classMarks" or key == "completionChecks") and marksEnabled or enabled
end
local function grouped() return enabled() and ns.active == true end

-- All three settings surfaces share the same per-character values and actions.
local samples, sampleIndex = {"item", "kill", "ready", "mine", "complete", "finish"}, 1
local actions = {
    test = {title = "Test notification", button = "Preview", enabled = notifications,
        hint = "Cycle through six samples, including a completed objective and a quest ready to turn in with or without a final gain. Only you see them.",
        run = function()
            ns.Alerts:Preview(samples[sampleIndex])
            sampleIndex = sampleIndex % #samples + 1
        end},
    move = {title = "Move notifications", button = "Move", enabled = notifications, close = true,
        hint = "Open the draggable sample or DaylightUI's Unlock Frames.",
        run = function() ns.Alerts:Move() end},
    reset = {title = "Reset notification position", button = "Reset", enabled = notifications,
        hint = "Center notifications 18% from the top. Also reset this notification's DaylightUI handle.",
        run = function() ns.Alerts:ResetPosition() end},
    stop = {title = "Queued quest offers", button = "Cancel offers", enabled = enabled,
        hint = "Cancel queued offers and pause outgoing automatic offers for this group. Toggle Auto-Share off and on to resume.",
        run = function() Config:Command("stop") end},
    preview = {title = "Solo tracker preview", button = "Toggle preview", close = true,
        enabled = function() return enabled() and not IsInGroup() end,
        hint = "Start or end a sample party in the tracker. Joining a group ends the preview.",
        run = function() ns:Preview() end},
    quests = {title = "Party quest list", button = "Open", enabled = grouped, close = true,
        hint = "Compare quests, pin a goal, offer a quest or ask a teammate to share one.",
        run = function() ns:Open() end},
    refresh = {title = "Refresh party progress", button = "Refresh", enabled = grouped,
        hint = "Ask your party for updated quest progress.",
        run = function() ns:Resync() end},
    status = {title = "Party sync status", button = "Show in chat",
        hint = "Print the local tracker and connection status in your chat window.",
        run = function() ns:Status() end},
}
local sections = {
    {label = "Party quests", keys = {"enabled"}},
    {label = "Tracker and map", keys = {"partySection", "keepFinishedChains", "localPartyQuests", "nearby", "inline", "focus", "syncPin", "priority", "nameplates", "classMarks", "completionChecks", "partyPins"}},
    {label = "Notifications", keys = {"toasts", "personalProgress", "test", "move", "reset", "announce"}},
    {label = "Quest sharing", keys = {"shareTurnIns", "autoShare", "autoAccept", "stop"}},
    {label = "Party tools", keys = {"quests", "preview", "refresh", "status"}},
}
local byKey = {}
for _, spec in ipairs(options) do byKey[spec[1]] = spec end

local function actionClick(action, source)
    return function()
        if action.enabled and not action.enabled() then return end
        if action.close then
            if InCombatLockdown() then ns:Print("Use this action after combat.") return end
            if source == "wow" and SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel)
            elseif source == "questie" and engine.HideFrame then engine:HideFrame()
            elseif source == "daylight" then
                local panel = DaylightUI.OptionsPanel
                if panel and panel.IsShown and panel.IsShown() and panel.Toggle then panel.Toggle() end
            end
        end
        action.run()
    end
end

local function partyPage()
    local tracker, sharing, tools = {}, {}, {}
    local items = {
        tracker = {type = "container", order = 2, title = "Tracker", items = tracker},
        sharing = {type = "container", order = 3, title = "Quest Sharing", items = sharing},
        tools = {type = "container", order = 4, title = "Party tools", items = tools},
    }
    for order, spec in ipairs(options) do
        local key, title, hint, choices = unpack(spec)
        local control = {
            type = "checkbox", order = order, title = title, tooltip = hint, width = "half",
            get = function() return (ns.settings or defaults)[key] end,
            set = function(_, value) Config:Set(key, value, "questie") end,
        }
        if choices then
            control.type, control.options, control.sortOrder = "dropdown", {}, {}
            for i, choice in ipairs(choices) do
                control.options[choice[1]], control.sortOrder[i] = choice[2], choice[1]
            end
            control.set = function(value) Config:Set(key, value, "questie") end
        end
        if key == "enabled" then
            control.width = "full"
            items.enabled = control
        else
            control.enabled = optionPredicate(key)
            if key == "partySection" or key == "keepFinishedChains" or key == "localPartyQuests" or key == "nearby"
                or key == "classMarks" or key == "completionChecks" or key == "partyPins" or key == "shareTurnIns"
                or key == "syncPin" or key == "announce" then
                control.width = "full"
            elseif key == "nameplates" then
                control.width = "full"
                control.description = nameplateLegend
            end
            local group = (key == "autoShare" or key == "autoAccept" or key == "shareTurnIns") and sharing or tracker
            group[key] = control
        end
    end
    local order = #options
    for _, section in ipairs(sections) do
        for _, key in ipairs(section.keys) do
            local action = actions[key]
            if action then
                order = order + 1
                local target = key == "stop" and sharing or tools
                target[key] = {type = "button", order = order, width = "half", align = "LEFT",
                    title = action.title, btnLabel = key == "stop" and "Cancel queued offers" or action.title,
                    tooltip = action.hint, enabled = action.enabled, func = actionClick(action, "questie")}
            end
        end
    end
    pageLoaded = true
    return {title = "Party", subtitle = "Party Quests", order = 2.5,
        icon = "Interface\\Icons\\Spell_Holy_PrayerOfFortitude", items = items}
end

if type(engine) == "table" and type(engine.tabs) == "table" and engine.tabs.tracker
    and type(engine.ShowFrame) == "function" and not engine.tabs.questieTogether
    and not (Questie and Questie.API and Questie.API.isReady) then
    engine.tabs.questieTogether = {Initialize = partyPage}
    pageDeclared = true
end

local category, controls, daylightPanel = nil, {}, nil
local function refreshDaylight()
    local panel = daylightPanel
    if panel and panel.IsShown and panel.IsShown() and panel.Refresh then panel.Refresh() end
end

function Config:Set(key, value, source)
    if not ns.settings or not valid(key, value) or ns.settings[key] == value then return end
    ns.settings[key] = value
    if key == "enabled" then
        if not value then
            if ns.preview then ns:Preview() end
            ns.Alerts:Reset()
        end
        ns:UpdateRoster()
    elseif key == "syncPin" and not ns.preview then
        ns.pins = {}
        ns.Sync:ResetPin()
        if value and ns.active then ns.Sync:Resync() end
    elseif key == "autoShare" and not value then ns.Sharing:Stop()
    elseif key == "autoShare" and value and ns.Exchange then ns.Exchange:Resume()
    elseif key == "toasts" and not value then ns.Alerts:Reset()
    elseif key == "personalProgress" then ns.Alerts:RefreshProgress() end
    if key == "enabled" or key == "toasts" then ns.Alerts:RefreshPlacement() end
    if (key == "enabled" or key == "announce") and ns.Announcements then
        local hint = ns.Announcements:Refresh()
        if key == "announce" and value and hint then ns:Print(hint) end
    end
    if key == "autoAccept" and value and ns.Sharing:QuestieAccepts() then
        ns:Print("Questie's auto-accept is enabled. Questie will handle offers.")
    end
    ns:RequestRefresh()
    -- A host repaints its own input. Only notify the other surfaces.
    if source ~= "wow" and controls[key] and controls[key].NotifyUpdate then controls[key]:NotifyUpdate() end
    if source ~= "questie" and pageLoaded and type(engine.QueueRefresh) == "function" then engine:QueueRefresh() end
    if source ~= "daylight" and daylightPanel then pcall(refreshDaylight) end
end

local function wowOption(panel, spec)
    local key, title, hint, choices = unpack(spec)
    local kind = choices and Settings.VarType.String or Settings.VarType.Boolean
    local setting = Settings.RegisterProxySetting(panel, addon .. "_" .. key, kind, title,
        defaults[key], function() return ns.settings[key] end, function(v) Config:Set(key, v, "wow") end)
    controls[key] = setting
    if not choices then return Settings.CreateCheckbox(panel, setting, hint) end
    return Settings.CreateDropdown(panel, setting, function()
        local values = Settings.CreateControlTextContainer()
        for _, choice in ipairs(choices) do values:Add(choice[1], choice[2]) end
        return values:GetData()
    end, hint)
end

local function registerBlizzard()
    if category or not Settings or not Settings.RegisterVerticalLayoutCategory then return end
    local panel, layout = Settings.RegisterVerticalLayoutCategory("Questie Together")
    for _, section in ipairs(sections) do
        if layout and CreateSettingsListSectionHeaderInitializer then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(section.label))
        end
        for _, key in ipairs(section.keys) do
            local action = actions[key]
            local row, canUse
            if action then
                if layout and CreateSettingsButtonInitializer then
                    row = CreateSettingsButtonInitializer(action.title, action.button,
                        actionClick(action, "wow"), action.hint, false)
                    layout:AddInitializer(row)
                    canUse = action.enabled
                end
            else
                row = wowOption(panel, byKey[key])
                canUse = optionPredicate(key)
            end
            if canUse and row and row.AddModifyPredicate then row:AddModifyPredicate(canUse) end
        end
    end
    Settings.RegisterAddOnCategory(panel)
    category = panel
end

local function daylightRow(key)
    local action = actions[key]
    if action then
        return {type = "button", label = action.title, text = action.button, desc = action.hint,
            disabled = action.enabled and function() return not action.enabled() end,
            func = actionClick(action, "daylight")}
    end
    local spec = byKey[key]
    local row = {type = "toggle", label = spec[2], desc = spec[3],
        get = function() return ns.settings[key] end,
        set = function(value) Config:Set(key, value, "daylight") end,
        default = function() return defaults[key] end}
    local canUse = optionPredicate(key)
    if canUse then row.disabled = function() return not canUse() end end
    if spec[4] then
        row.type, row.values, row.order = "dropdown", {}, {}
        for i, choice in ipairs(spec[4]) do row.values[choice[1]], row.order[i] = choice[2], choice[1] end
    end
    return row
end

local registeredDaylight
local function registerDaylight()
    local dui = DaylightUI
    if registeredDaylight or not (type(dui) == "table" and type(dui.API) == "table" and dui.API.major == 1
        and type(dui.RegisterPlugin) == "function" and type(dui.RegisterModule) == "function"
        and C_AddOns and type(C_AddOns.LoadAddOn) == "function") then return end
    Config.pendingDaylight = InCombatLockdown()
    if Config.pendingDaylight then return end
    -- The companion owns the listing, never a second settings database.
    local loaded, reason = C_AddOns.LoadAddOn("QuestieTogether_DaylightUI")
    if not loaded then
        if reason ~= "DISABLED" then Config.lastError = "DaylightUI settings plugin unavailable (" .. tostring(reason) .. ")" end
        return
    end
    local groups = {}
    for _, section in ipairs(sections) do
        local items = {}
        for _, key in ipairs(section.keys) do items[#items + 1] = daylightRow(key) end
        groups[#groups + 1] = {label = section.label, items = items}
    end
    dui:RegisterModule(addon, {plugin = addon, label = "Questie Together", options = {pages = {
        {id = "party", label = "Party quests", groups = groups,
            desc = "These settings apply to this character and are shared with Questie's Party tab."},
    }}})
    registeredDaylight, daylightPanel = true, dui.OptionsPanel
end

function Config:Register()
    -- Never let one host's registration failure hide the other settings pages.
    local ok, err = pcall(registerBlizzard)
    if not ok then self.lastError = tostring(err) end
    local registered, why = pcall(registerDaylight)
    if not registered then self.lastError = tostring(why) end
end

local function openPartyPage()
    engine:ShowFrame()
    local tab = _G.QuestieStandaloneSettings_Tab_questieTogether
    if not tab or not tab.button or not tab.button.Click then return false end
    -- Selecting a tab with the search filter still active can hide every option.
    local search = engine.popup and engine.popup.searchBox
    if search and search:GetText() ~= "" then search:SetText("") end
    tab.button:Click()
    return true
end

function Config:Open()
    if InCombatLockdown() then ns:Print("Open settings after combat.") return end
    if pageDeclared and not category and Questie and Questie.API and Questie.API.isReady == false then
        ns:Print("Wait for Questie to finish loading, then use /qtg options.")
        return
    end
    if pageLoaded then
        local ok, opened = pcall(openPartyPage)
        if ok and opened then return end
        if ok and engine.popup then ns:Print("Select Party in Questie's settings.") return end
    end
    if not category then pcall(registerBlizzard) end
    if category and Settings.OpenToCategory then Settings.OpenToCategory(category:GetID())
    else ns:Print("Settings unavailable. Type /qtg help for commands.") end
end

function Config:Command(message)
    local cmd, arg = (message or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" then ns:Open()
    elseif cmd == "options" or cmd == "config" then self:Open()
    elseif cmd == "status" then ns:Status(tonumber(arg))
    elseif cmd == "preview" then ns:Preview()
    elseif cmd == "move" or (cmd == "toast" and arg == "move") then ns.Alerts:Move()
    elseif cmd == "reset" or (cmd == "toast" and arg == "reset") then ns.Alerts:ResetPosition()
    elseif cmd == "toast" then ns.Alerts:Preview(arg)
    elseif cmd == "resync" then ns:Resync()
    elseif cmd == "stop" then ns.Sharing:Stop() ns:Print("Queued offers cancelled. Automatic offers paused for this group.")
    elseif cmd == "share" and tonumber(arg) then ns:Offer(tonumber(arg))
    elseif cmd == "priority" and valid("priority", arg) then
        self:Set("priority", arg)
        ns:Print(arg == "shared" and "Shared quests first." or "Catch-up steps first.")
    elseif cmd == "section" and (arg == "on" or arg == "off") then
        self:Set("partySection", arg == "on")
    elseif (arg == "on" or arg == "off") and type(defaults[cmd]) == "boolean" then
        self:Set(cmd, arg == "on")
    elseif (cmd == "autoshare" or cmd == "autoaccept") and (arg == "on" or arg == "off") then
        self:Set(cmd == "autoshare" and "autoShare" or "autoAccept", arg == "on")
        ns:Print(cmd .. " " .. arg)
    else
        ns:Print("/qtg  ·  options  ·  preview  ·  toast [mine|kill|complete|finish|ready]  ·  move  ·  reset  ·  status [quest ID]  ·  resync  ·  priority catchup|shared  ·  nearby on|off")
        ns:Print("share <quest ID>  ·  stop  ·  enabled|autoshare|autoaccept|toasts|section|inline|focus|nameplates|announce on|off")
    end
end
