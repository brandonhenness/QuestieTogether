-- Capture only the arguments Questie receives. No outbound chat API is needed.
local id, originalText = 95261, "Rotflesh Mushroom: 8/8"
local members = {
    {key = "Self", name = "Self", unit = "player", guid = "A", online = true},
    {key = "Friend", name = "Friend", unit = "party1", guid = "B", online = true, status = "questie"},
    {key = "Ally", name = "Ally", unit = "party2", guid = "C", online = true, status = "live"},
}
local ns = {ready = true, active = true, members = members, settings = {enabled = true, announce = false}}
local calls, reads, secret = 0, 0, {}
function issecretvalue(value) return value == secret end
local function original(self, quest, index, text, have, need, extra)
    assert(self == QuestieLoader._modules.QuestieAnnounce and quest == id and index == 2 and extra == "tail")
    calls = calls + 1
    return text, have, need
end
local profile = {questAnnounceChannel = "both", questAnnounceObjectives = true}
Questie = {db = {profile = profile}}
local host = {ObjectiveChanged = original}
local link = "[It Takes Guts]"
QuestieLoader = {_modules = {
    QuestieLink = {GetNativeQuestLinkStringById = function() return link end},
    l10n = setmetatable({}, {__call = function(_, fmt, ...) return string.format(fmt, ...) end}),
}}
local guids = {player = "A", party1 = "B", party2 = "C"}
local state = {size = 3}
LE_PARTY_CATEGORY_INSTANCE = 2
function IsInGroup(category) return not state.solo and (category == nil or state.instance) end
function IsInRaid() return state.raid end
function UnitInBattleground() return state.pvp end
function GetNumGroupMembers() return state.size end
function UnitGUID(unit) return guids[unit] end
function UnitIsConnected(unit) return state.disconnected ~= unit end
C_ChatInfo = {InChatMessagingLockdown = function() return state.locked == true end}
local slot = {type = "item", numFulfilled = 8, numRequired = 8}
C_QuestLog = {GetQuestObjectives = function(q)
    assert(q == id)
    return {{type = "item", numFulfilled = 15, numRequired = 15}, slot}
end}
Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}}
local lines
local function progress(a, b, c)
    lines = {}
    for i, have in ipairs({a, b, c}) do
        lines[#lines + 1] = {type = 1, guid = members[i].guid}
        lines[#lines + 1] = {type = 2, numFulfilled = 15, numRequired = 15}
        lines[#lines + 1] = {type = 2, numFulfilled = have, numRequired = 8}
    end
end
C_TooltipInfo = {GetQuestPartyProgress = function(q, omitTitle, ignorePlayer)
    assert(q == id and omitTitle and not ignorePlayer)
    reads = reads + 1
    if state.broken then error("tooltip unavailable") end
    return {lines = lines}
end}
for _, name in ipairs({"QuestieAdapter", "Goals", "ChatLogo", "Announcements"}) do
    assert(loadfile(name .. ".lua"))("QuestieTogether", ns)
end
local integration = ns.Announcements
integration:Refresh()
assert(not integration.lastError)
ns.settings.announce = true
integration:Refresh()
assert(integration.lastError)
QuestieLoader._modules.QuestieAnnounce = host
integration:Refresh()
local wrapper = host.ObjectiveChanged
profile.questAnnounceChannel = "disabled"
assert(integration:Refresh():find("Social Options"))
profile.questAnnounceChannel = "both"
assert(not integration:Refresh())
assert(not integration.lastError and wrapper ~= original and wrapper == host.ObjectiveChanged)

local function scan(have, text)
    local before = calls
    local label, returned, need = host:ObjectiveChanged(id, 2, text, have, 8, "tail")
    assert(calls == before + 1 and returned == have and need == 8)
    return label
end
local function expect(suffix, text)
    text = text or originalText
    assert(scan(7, "unfinished") == "unfinished")
    local result = scan(8, text)
    assert(result == (suffix and text .. " (Party " .. suffix .. " via Questie Together)" or text), result)
end
progress(8, 4, 6)
expect("18/24")
assert(reads == 1)
scan(8, originalText)
assert(reads == 1, "repeated log scans reread party progress")

-- A signed message must preserve the entire native link and UTF-8 label.
-- At the limit, drop the party count first, then decline an oversized line.
local savedLink = link
link = "|cffffff00|Hquest:95261:0|h[It Takes Guts]|h|r"
local plain = integration:Message(id, "é", 2, 8)
assert(plain:find("Party 18/24", 1, true))
local long = string.rep("é", math.floor((255 - #integration:Message(id, "x") + 1) / 2))
local bounded = integration:Message(id, long, 2, 8)
assert(#bounded <= 255 and bounded:find(long, 1, true) and bounded:find(link, 1, true))
assert(not bounded:find("Party ", 1, true) and not integration:Message(id, long .. "é", 2, 8))
assert(not integration:Message(id, "Bad|Htext") and not integration:Message(id + 1, "wrong quest"))
link = savedLink
slot.type = "monster"
expect("4/8", "Enemies slain: 8/8")
slot.type = "event"
expect()
slot.type = "item"
expect(nil, secret)
expect(nil, string.rep("x", 235))
link = string.rep("x", 210)
expect()
link = "[It Takes Guts]"

-- Stale local data, missing players, mismatched objectives and restricted
-- observations must never turn a subtotal into a party announcement.
progress(7, 4, 6)
expect()
progress(8, 4)
expect()
progress(8, secret, 6)
expect()
progress(8, 4, 6)
lines[5].numRequired = 8
expect()
progress(8, 4, 6)
slot.numFulfilled = 7
expect()
slot.numFulfilled = 8
for _, key in ipairs({"broken", "instance", "raid", "pvp", "solo", "locked"}) do
    state[key] = true
    expect()
    state[key] = nil
end
state.size = 4
expect()
state.size, state.disconnected = 3, "party2"
expect()
state.disconnected, guids.party1 = nil, "D"
expect()
guids.party1 = secret
expect()
guids.party1 = "B"
ns.preview = true
expect()
ns.preview = false
ns.active = false
expect()
ns.active = true
expect("18/24")

ns.settings.announce = false
integration:Refresh()
assert(host.ObjectiveChanged == original)
ns.settings.announce = true
integration:Refresh()
local inner = host.ObjectiveChanged
local function later(...) return inner(...) end
host.ObjectiveChanged = later
ns.settings.enabled = false
integration:Refresh()
assert(host.ObjectiveChanged == later)
expect()
ns.settings.enabled = true
integration:Refresh()
assert(host.ObjectiveChanged == later)
expect("18/24")
print("Party announcement counts, restricted data, channel guards and wrapper lifecycle passed")
