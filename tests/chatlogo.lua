-- Run the display filter in both possible orders relative to Questie's
-- logo substitution. No chat is sent and other chat arguments survive.
local ns = {settings = {enabled = true}}
local compat, filters, timers, calls = {}, {}, {}, 0
function ns:Module(name) assert(name == "QuestieCompat") return compat end
local function unexpected() error("The chat logo must not send a message") end
SendChatMessage, C_ChatInfo = unexpected, {SendChatMessage = unexpected}
local restricted = {}
function issecretvalue(value) return value == restricted end
Questie = {db = {profile = {}}}
C_Timer = {After = function(delay, fn)
    assert(delay == .1)
    timers[#timers+1] = fn
end}
assert(loadfile("ChatLogo.lua"))("QuestieTogether", ns)
local logo = ns.ChatLogo
local party, leader = "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER"
logo:Initialize() -- compatibility API missing
function compat.AddMessageEventFilter(event, filter)
    calls = calls + 1
    assert((event == party or event == leader) and not filters[event])
    if event == party and calls == 1 then error("CreateSecureFiltersArray") end
    filters[event] = filter
end
logo:Initialize()
logo:Initialize()
assert(#timers == 1 and calls == 2 and filters[leader] and not filters[party])
table.remove(timers)()
logo:Initialize()
assert(calls == 3 and filters[party] and #timers == 0)

local original = "|TInterface\\Addons\\Questie\\Icons\\questie.png:0|t "
local icon = "|TInterface\\AddOns\\QuestieTogether\\ChatLogo.tga:0|t "
local signature = " (via Questie Together)"
local link = "|cffffff00|Hquest:95261:0|h[It Takes Guts]|h|r"
local body = "Rotflesh Mushroom 8/8 for " .. link .. "!"
local converted = "Rotflesh Mushroom 8/8 for |Hquestie:95261:Player-1-00000001|h[It Takes Guts]|h!"
local raw = "{rt1} Questie: "
for event, filter in pairs(filters) do
    for _, prefix in ipairs({raw, "{rt1} Questie : ", "{звезда} Questie: ", original}) do
        local msg = prefix .. body .. signature
        assert(logo:Body(msg) == body)
        local hide, text, sender, a, b, c = filter({}, event, msg, "Test", 1, nil, 3)
        assert(hide == false and text == icon .. body .. signature)
        assert(sender == "Test" and a == 1 and b == nil and c == 3)
        assert(not logo:Body(text) and filter({}, event, text, sender) == nil)
        local rendered = prefix .. converted .. signature
        assert(logo:Body(rendered) == converted)
        local hidden, withLogo = filter({}, event, rendered, sender)
        assert(hidden == false and withLogo == icon .. converted .. signature)
        Questie.db.profile.questieShutUp = true
        assert(filter({}, event, msg, sender) == nil)
        Questie.db.profile.questieShutUp = false
        ns.settings.enabled = false
        assert(filter({}, event, msg, sender) == nil)
        ns.settings.enabled = true
        assert(filter({}, event, msg, restricted) == nil)
    end
    for _, message in ipairs({restricted, false, raw .. body, original .. body,
        body .. signature, "quoted " .. raw .. body .. signature, raw .. "hello" .. signature,
        raw .. "|Hitem:95261:0|h[item]|h" .. signature, raw .. body .. signature .. "!",
        raw .. "|Hquesti:95261:0|h[broken]|h" .. signature, raw .. "|Hquestie:95261:0" .. signature,
        raw .. "Rotflesh Mushroom (Party 16/16 via Questie Together) for " .. link .. "!"}) do
        assert(not logo:Body(message) and filter({}, event, message, "Test") == nil)
    end
end
assert(not logo:Body(nil))
print("QT chat logo, Questie filter order, localized markers, mute and registration passed")
