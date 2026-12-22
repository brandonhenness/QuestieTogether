-- Exercise Questie's actual completion trigger, formatting and send policy.
-- The Lua test VM captures all chat in local tables.
local id = 95261
local link = "|cffffff00|Hquest:95261:0|h[It Takes Guts]|h|r"
local localLink = "[It Takes Guts]"
local function noop() end
local function no() return false end
local now, flags
function GetTime() return now end
gsub = string.gsub -- WoW's global alias used by Questie's logo filter.
LE_PARTY_CATEGORY_INSTANCE = 2
function IsInGroup(category) return category ~= LE_PARTY_CATEGORY_INSTANCE or flags.channel == "INSTANCE_CHAT" end
function IsInRaid() return flags.channel == "RAID" end
IsInInstance, InCombatLockdown = no, no
C_ChatInfo = {InChatMessagingLockdown = function() return flags.locked == true end}
function GetNumGroupMembers() return 2 end
local guids = {player = "Player-1-00000001", party1 = "Player-1-00000002"}
function UnitGUID(unit) return guids[unit] end
function UnitIsConnected(unit) return guids[unit] ~= nil end
function GetLocale() return flags.locale or "enUS" end

local function item(name, have, need)
    return {type = "item", text = name .. ": " .. have .. "/" .. need,
        numFulfilled = have, numRequired = need, finished = have == need}
end
local objectives = {item("Beast Entrails", 15, 15)}
C_QuestLog = {}
function C_QuestLog.GetNumQuestLogEntries() return 1, 1 end
function C_QuestLog.GetInfo(i) if i == 1 then return {questID = id, title = "It Takes Guts"} end end
function C_QuestLog.IsComplete(q) return q == id and objectives[2].finished end
function C_QuestLog.GetQuestObjectives(q) if q == id then return objectives end end
function C_QuestLog.IsOnQuest(q) return q == id end
function C_QuestLog.IsUnitOnQuest(unit, q) return guids[unit] ~= nil and q == id end
Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}}
C_TooltipInfo = {}
function C_TooltipInfo.GetQuestPartyProgress(q)
    if q ~= id or flags.noProgress then return end
    local peer = flags.together and objectives[2].numFulfilled or 4
    return {lines = {
        {type = 1, guid = guids.player},
        {type = 2, numFulfilled = 15, numRequired = 15},
        {type = 2, numFulfilled = objectives[2].numFulfilled, numRequired = 8},
        {type = 1, guid = guids.party1},
        {type = 2, numFulfilled = 15, numRequired = 15},
        {type = 2, numFulfilled = peer, numRequired = 8},
    }}
end

-- Questie remembers announced objective indices for the session. Reload
-- its module for each independent combination of social settings.
local function complete(qt, settings, simulation)
    now, flags = 0, simulation or {}
    local sent, printed, claims = {}, {}, {}
    local function capture(text, channel)
        assert(channel == (flags.channel or "PARTY"), "unexpected announcement channel")
        assert(#text <= 255, "overlong party announcement")
        sent[#sent + 1] = text
    end
    SendChatMessage, C_ChatInfo.SendChatMessage = capture, capture
    local profile = {questAnnounceChannel = "party", questAnnounceObjectives = true,
        questAnnounceLocally = false, questieShutUp = false}
    for key, value in pairs(settings or {}) do profile[key] = value end
    local readOnly = setmetatable({}, {__index = profile, __newindex = function()
        error("QT must not change Questie's settings")
    end})
    Questie = {IsForever = true, Debug = noop, db = {profile = readOnly}}
    function Questie:Print(text) printed[#printed + 1] = text end
    local modules = {
        QuestieCompat = {IsQuestSequenced = no, AddMessageEventFilter = noop,
            -- Questie 12.22 routes announcements through this helper.
            SendPlayerChat = function(text, channel)
                if C_ChatInfo.InChatMessagingLockdown() then return false end
                capture(text, channel)
                return true
            end},
        TaintWatch = {Note = noop}, QuestieDB = {}, Sounds = {},
        QuestieLink = {GetNativeQuestLinkStringById = function(q) assert(q == id) return link end,
            GetQuestHyperLink = function(_, q) assert(q == id) return localLink end},
        l10n = setmetatable({GetUILocale = GetLocale}, {
            __call = function(_, fmt, ...) return string.format(fmt, ...) end,
        }),
    }
    QuestieLoader = {_modules = modules}
    function QuestieLoader:ImportModule(name) return assert(modules[name], name) end
    function QuestieLoader:CreateModule(name) modules[name] = {} return modules[name] end
    dofile(QuestieAnnounceSource)
    local host = modules.QuestieAnnounce
    host:InitializeLogoFilter()
    local opts = {enabled = true, partycounts = true, partycomplete = false, partyready = false}
    for key, value in pairs(qt) do opts[key] = value end
    local ns = {ready = true, active = true, preview = flags.preview, settings = opts, members = {
        {name = "Alice", key = "Alice-Realm", unit = "player", guid = guids.player, online = true, status = "live"},
        {name = "Bryn", key = "Bryn-Realm", unit = "party1", guid = guids.party1, online = true, status = "questie"},
    }}
    function ns:RequestRefresh() end
    for _, file in ipairs({"QuestieAdapter", "Goals", "ChatLogo", "Announcements", "PartyCompletions"}) do
        assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
    end
    if opts.partycomplete or opts.partyready then
        ns.transport, ns.Sync = true, {}
        function ns.Sync:CompletionCurrent() return true end
        function ns.Sync:ClaimCompletion(q, slot)
            assert(q == id)
            claims[#claims + 1] = slot
            return true
        end
    end
    objectives[2] = item("Rotflesh Mushroom", 7, 8)
    ns.Announcements:Refresh()
    assert(not ns.Announcements.lastError, ns.Announcements.lastError)
    assert(SendChatMessage == capture and C_ChatInfo.SendChatMessage == capture, "replaced a shared chat API")
    local function scan()
        for slot, obj in ipairs(objectives) do
            host:ObjectiveChanged(id, slot, obj.text, obj.numFulfilled, obj.numRequired)
        end
        -- Questie can observe the new counter before QT's next log scan.
        local me, peer = ns.members[1], ns.members[2]
        me.quests = ns.Adapter:LocalLog()
        if ns.transport then
            if flags.ready then
                -- A synced teammate can confirm readiness. Native counts alone cannot.
                peer.status, peer.quests = "live", ns.Adapter:LocalLog()
            else
                peer.quests = ns.Adapter:NativeQuests(peer, me.quests)
            end
            ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter)
            ns.PartyCompletions:Compare(ns.byID)
        end
    end
    local function settle()
        for _ = 1, 9 do
            ns.PartyCompletions:Tick(now)
            now = now + .5
        end
    end
    scan()
    settle()
    assert(#sent == 0 and #printed == 0, "announced an already completed or unfinished slot")
    objectives[2] = item("Rotflesh Mushroom", 8, 8)
    local raw = flags.grammar or objectives[2].text
    objectives[2].text = raw
    scan()
    scan()
    if flags.cancel then
        assert(not sent[1], "sent before checking the latest log")
        opts.personalannounce = false
        ns.Announcements:Refresh()
        ns.PartyCompletions:Reset()
    end
    settle()
    scan()
    settle()
    assert(#sent <= 1 and #printed <= 1, "duplicate announcement")
    assert(objectives[2].text == raw, "edited the native quest log")
    if sent[1] and opts.personalannounce and not flags.channel then
        local filtered, rendered = host.LogoFilter({}, "CHAT_MSG_PARTY", sent[1], "Alice")
        assert(filtered == false and rendered:find("questie.png", 1, true), "Questie-only recipient lost its logo")
        local body = ns.ChatLogo:Body(sent[1])
        assert(body and ns.ChatLogo:Body(rendered) == body, "QT cannot recognize the message after Questie's filter")
    end
    if flags.accept then
        host:AcceptedQuest(id)
        assert(#sent == 2 and sent[2] == "{rt1} Questie: Quest Accepted: " .. link,
            "changed Questie's separate quest-acceptance notice")
    end
    return sent[1], printed[1], claims
end

-- Existing opt-ins only extend a message Questie already sends.
local legacy = {announce = true}
local prefix = "{rt1} Questie: Rotflesh Mushroom: 8/8"
local suffix = " for " .. link .. "!"
local text, printed = complete(legacy)
assert(text and not printed, "expected a single party announcement")
-- Exact output also excludes player names, GUIDs and individual peer counts.
assert(text == prefix .. " (Party 12/16 via Questie Together)" .. suffix, text)
text, printed = complete({})
assert(text == prefix .. suffix and not printed, "opt-out changed Questie's message")
local quiet = {{questAnnounceChannel = "disabled"}, {questAnnounceChannel = "raid"},
    {questieShutUp = true}, {questAnnounceObjectives = false}}
for _, override in ipairs(quiet) do
    text, printed = complete(legacy, override)
    assert(not text and not printed, "ignored Questie's social options")
end
local localOnly = {questAnnounceChannel = "disabled", questAnnounceLocally = true}
local localText = "Rotflesh Mushroom: 8/8 for " .. localLink .. "!"
text, printed = complete(legacy, localOnly)
assert(not text and printed == localText, "changed local-only output")

-- Explicit QT personal announcements own a single party line regardless
-- of Questie's outgoing settings, including when no teammate runs QT.
local personal = {personalannounce = true}
local function check(message, counts)
    assert(message, "expected one personal announcement in party chat")
    assert(message:find("Rotflesh Mushroom", 1, true) and message:find("8/8", 1, true), message)
    assert(message:find(link, 1, true) and message:find(" (via Questie Together)", 1, true), message)
    if counts then assert(message:find("Party 12/16", 1, true), message)
    else assert(not message:find("Party ") and not message:find("12/16"), message) end
    for _, private in ipairs({"Bryn", "Alice", "Player-1-", "4/8"}) do
        assert(not message:find(private, 1, true), message)
    end
end
text, printed = complete(personal, {questAnnounceAccepted = true}, {accept = true})
check(text, true)
assert(not printed)
for _, override in ipairs(quiet) do
    text, printed = complete(personal, override)
    check(text, true)
    assert(not printed)
end
for _, override in ipairs({localOnly, {questAnnounceLocally = true}}) do
    text, printed = complete(personal, override)
    check(text, true)
    assert(printed == localText, "lost or changed Questie's private print")
end
text = complete({personalannounce = true, partycounts = false})
check(text, false)
text = complete(personal, nil, {noProgress = true})
check(text, false)
text = complete(personal, nil, {locale = "frFR", grammar = "Champignon : 8/8 |4objet ramassé:objets ramassés;"})
assert(text and text:find("objets ramassés", 1, true) and not text:find("|4", 1, true), text)
text = complete(personal, nil, {locale = "ruRU"})
check(text, true)
assert(text:find("^{звезда} Questie: "), text)
for _, scenario in ipairs({{locked = true}, {preview = true}, {cancel = true}}) do
    text = complete(personal, {questAnnounceObjectives = false}, scenario)
    assert(not text, "sent a restricted or cancelled message")
end
for _, channel in ipairs({"RAID", "INSTANCE_CHAT"}) do
    text = complete(personal, {questAnnounceChannel = "both"}, {channel = channel})
    assert(text == prefix .. suffix, "changed a Questie message outside regular party chat")
    text = complete(personal, {questAnnounceChannel = "disabled"}, {channel = channel})
    assert(not text, "started an announcement outside regular party chat")
end

-- With only QT's group options on, a partial group still gets Questie's
-- original line. Simultaneous credit replaces that line with one group result.
local group = {partycomplete = true, partyready = true, personalannounce = false}
local claims
for _, echo in ipairs({false, true}) do
    local profile, expectedEcho = {questAnnounceLocally = echo}, echo and localText or nil
    text, printed, claims = complete(group, profile)
    assert(text == prefix .. suffix and #claims == 0, "lost Questie's personal fallback")
    assert(printed == expectedEcho, "changed the personal fallback's private print")
    for _, ready in ipairs({false, true}) do
        text, printed, claims = complete(group, profile, {together = true, ready = ready})
        assert(#claims == 1 and claims[1] == 0, "expected exactly one shared completion claim")
        local phrase = ready and "Everyone is ready to turn in " or "Everyone finished 8/8 Rotflesh Mushroom for "
        assert(text == "{rt1} Questie: " .. phrase .. link .. "! (via Questie Together)", text)
        assert(printed == expectedEcho, "a shared announcement changed Questie's private print")
    end
end
print("Questie's native trigger, grammar, logo, private echo and independent QT announcements passed")
