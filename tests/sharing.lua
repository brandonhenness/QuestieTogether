-- Run from the addon root with Lua 5.1. No WoW client or addon libraries needed.
local now, selected, quest, giver, owned, tags, combat, shift, raid, blocked, full
local sent, accepted, notices = {}, {}, {}
local partyGUID = "Player-9-123"
local peer = {online = true, unit = "party1", guid = partyGUID, status = "live", quests = {}, complete = true}
local me = {online = true, unit = "player", guid = "Player-9-001", status = "live", complete = true}
local ns = {members = {me, peer}, active = true, settings = {}, Sync = {}, Adapter = {}}
function ns.Sync:ExchangeReady() return peer.status == "live" and peer.online end
function ns.Sync:Announce() return true end
function ns.Adapter:InLog(id) return owned[id] == true end
function ns.Adapter:CompletionFlag(id) return C_QuestLog.IsQuestFlaggedCompleted(id) end
local modules = {
    AutoQuesting = {private = {disallowedQuests = {accept = {[155] = true}}}},
    QuestieDB = {
        QueryQuestSingle = function(id, key)
            if id ~= 404 then return key == "name" and "Quest" or 0 end
        end,
        IsDoable = function() return true end,
        questTagIds = {ESCORT = 84, PVP = 41},
        GetQuestTagInfo = function(id) return tags[id] end,
    },
}
function ns:Module(name) return modules[name] end
function ns:Print(text) notices[#notices + 1] = text end
function GetTime() return now end
function GetQuestID() return quest end
function UnitGUID(unit)
    if unit == "player" then return me.guid end
    if unit == "questnpc" then return giver end
    if unit == "party1" then return partyGUID end
end
function UnitLevel() return 20 end
function issecretvalue(value) return value == "secret" end
function IsInGroup() return true end
function IsInRaid() return raid end
function GetNumGroupMembers() return 2 end
function InCombatLockdown() return combat end
function IsShiftKeyDown() return shift end
function QuestFlagsPVP() return quest == 997 end
function AcceptQuest() accepted[#accepted + 1] = quest end
function QuestLogPushQuest()
    if blocked then error("blocked") end
    sent[#sent + 1] = selected
end

Questie = {db = {profile = {autoAccept = {enabled = false}}}}
C_QuestLog = {
    GetSelectedQuest = function() return selected end,
    SetSelectedQuest = function(id) selected = id end,
    IsOnQuest = function(id) return owned[id] == true end,
    IsPushableQuest = function(id) return id ~= 2 end,
    IsQuestFlaggedCompleted = function(id) return id == 998 end,
    IsRepeatableQuest = function(id) return id == 999 end,
    GetNumQuestLogEntries = function() return 30, full and 20 or 18 end,
    GetMaxNumQuestsCanAccept = function() return 20 end,
}

for _, module in ipairs({"Eligibility", "Exchange", "Sharing"}) do
    assert(loadfile(module .. ".lua"))("QuestieTogether", ns)
end
local sharing = ns.Sharing
local function reset()
    sharing:Reset()
    now, selected, quest, giver = (now or 0) + 1000, 25, 9, partyGUID
    owned, tags, sent, accepted, notices = {[1] = true, [2] = true, [3] = true}, {}, {}, {}, {}
    combat, shift, raid, blocked, full = false, false, false, false, false
    peer.guid, peer.online, peer.quests, peer.status = partyGUID, true, {}, "live"
    me.quests, ns.rows, ns.byID = owned, {}, {}
    for _, id in ipairs({1, 2, 3, 9, 997, 998, 999, 404, 155}) do
        local row = {id = id, mine = owned[id], holders = 1, localQuest = true, players = {{state = "Not in log"}}}
        ns.rows[#ns.rows + 1], ns.byID[id] = row, row
    end
    ns.active, ns.preview, ns.settings = true, false, {}
    Questie.db.profile.autoAccept.enabled = false
end
local function tick(seconds)
    now = now + seconds
    sharing:Tick()
end

local function incoming()
    peer.quests[9] = {}
    ns.settings.autoAccept = true
    assert(ns.Exchange:Receive(partyGUID, "1:9:9:2:0:0", now))
    tick(0.5)
    assert(ns.Exchange:Expected(9, partyGUID, now))
end

-- Both switches are opt-in. A manual offer can still use native party
-- sharing, including players without the extension.
reset()
sharing:Event("QUEST_DETAIL")
sharing:Event("QUEST_ACCEPTED", 1)
tick(5)
assert(#sent == 0 and #accepted == 0)
peer.status, peer.quests = "waiting", nil
assert(not sharing:Share(0) and not sharing:Share(2) and not sharing:Share(987))
assert(sharing:Share(1) and sent[1] == 1 and selected == 25)
assert(not sharing:Share(1))
assert(sharing:Share(3))
tick(3)
assert(#sent == 1)
peer.status, peer.quests = "live", {[1] = {}}
tick(1)
assert(sent[2] == 3 and selected == 25)
tick(100)
assert(#sent == 2 and not sharing:Share(1))

-- A blocked push must still restore the user's selection, including zero.
reset()
selected, blocked = 0, true
assert(not sharing:Share(1) and selected == 0 and #sent == 0)
local push = QuestLogPushQuest
QuestLogPushQuest = nil
assert(not sharing:Share(1))
QuestLogPushQuest = push

-- Simultaneous pickups never enqueue raw pushes. The previous version
-- would offer these to anyone in the party, including Questie-only users.
reset()
ns.settings.autoShare = true
sharing:Event("QUEST_ACCEPTED", 1)
sharing:Event("QUEST_ACCEPTED", 15, 1)
sharing:Event("QUEST_ACCEPTED", 3)
tick(2)
tick(60)
assert(#sent == 0)
local function agree()
    assert(ns.Exchange:Receive(partyGUID, "1:0:1:1:1:0", now))
    tick(0.5)
end

-- Changes between the vote and send must take effect.
local function queueOne()
    reset()
    ns.settings.autoShare = true
    sharing:Event("QUEST_ACCEPTED", 1)
    agree()
end
queueOne()
combat = true
tick(2)
assert(#sent == 0 and not sharing:Share(3))
combat = false
agree()
tick(2)
assert(sent[1] == 1)
for _, cancel in ipairs({
    function() ns.settings.autoShare = false end,
    function() ns.preview = true end,
    function() ns.active = false end,
    function() peer.quests[1] = {} end,
    function() peer.guid = "Player-9-changed" end,
    function() peer.online = false end,
    function() raid = true end,
    function() shift = true end,
    function() owned[1] = nil end,
    function() tags[1] = 84 end,
    function() sharing:Event("QUEST_REMOVED", 1) end,
    function() sharing:Stop() end,
    function() sharing:Reset() end,
    function() tick(65) end,
    function() ns.byID[1].localQuest = false end,
    function() ns.Exchange:Receive(partyGUID, "0:0:0:0:0:0", now) end,
}) do
    queueOne()
    cancel()
    tick(2)
    assert(#sent == 0)
end

-- A normal manual offer isn't an automatic QT agreement.
reset()
ns.settings.autoAccept = true
sharing:Event("QUEST_DETAIL")
assert(#accepted == 0)

-- Only the actual party member's current offer can be accepted, once.
reset()
incoming()
sharing:Event("QUEST_DETAIL")
sharing:Event("QUEST_DETAIL")
assert(#accepted == 1 and accepted[1] == 9)
ns.settings.autoShare = true
owned[9] = true
sharing:Event("QUEST_FINISHED")
sharing:Event("QUEST_ACCEPTED", 9)
tick(3)
assert(#sent == 0)

-- Even an offer accepted by the player or by Questie must not echo.
reset()
ns.settings.autoShare = true
sharing:Event("QUEST_DETAIL")
tick(150)
sharing:Event("QUEST_FINISHED")
owned[9] = true
sharing:Event("QUEST_ACCEPTED", 9)
tick(3)
assert(#sent == 0 and #accepted == 0)

for _, suppress in ipairs({
    function() giver = "Creature-9-123" end,
    function() giver = "Player-9-stranger" end,
    function() giver = "secret" end,
    function() giver = nil end,
    function() peer.online = false end,
    function() peer.guid = "Player-9-changed" end,
    function() quest = 0 end,
    function() quest = 404 end,
    function() quest = 155 end,
    function() quest = 997 end,
    function() quest = 998 end,
    function() quest = 999 end,
    function() tags[9] = 41 end,
    function() tags[9] = 84 end,
    function() owned[9] = true end,
    function() full = true end,
    function() raid = true end,
    function() combat = true end,
    function() shift = true end,
    function() ns.preview = true end,
    function() ns.active = false end,
    function() Questie.db.profile.autoAccept.enabled = true end,
}) do
    reset()
    incoming()
    suppress()
    sharing:Event("QUEST_DETAIL")
    assert(#accepted == 0)
end
reset()
incoming()
sharing:Event("QUEST_DETAIL", 12345)
sharing:Event("QUEST_ACCEPT_CONFIRM", "Friend", "Escort", 9)
assert(#accepted == 0)

-- Unsupported APIs, restricted values and throwing compatibility modules
-- must leave the offer manual, without swallowing unrelated player actions.
reset()
incoming()
local getTag = modules.QuestieDB.GetQuestTagInfo
modules.QuestieDB.GetQuestTagInfo = function() error("incompatible") end
sharing:Event("QUEST_DETAIL")
modules.QuestieDB.GetQuestTagInfo = getTag
reset()
incoming()
local count = C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = nil
sharing:Event("QUEST_DETAIL")
C_QuestLog.GetNumQuestLogEntries = count
assert(#accepted == 0)
local check = C_QuestLog.IsPushableQuest
C_QuestLog.IsPushableQuest = function() return "secret" end
assert(not sharing:Share(1))
C_QuestLog.IsPushableQuest = check
assert(sharing:Share(1))

-- The manual queue stays bounded, and cancelling cannot recall
-- a share that the game has already sent.
reset()
ns.settings.autoShare = true
combat = true
for id = 1, 20 do sharing:Event("QUEST_ACCEPTED", id) end
assert(sharing:Stop() == 0)
combat = false
assert(sharing:Share(1))
for id = 4, 8 do owned[id] = true assert(sharing:Share(id)) end
assert(not sharing:Share(3) and sharing:Stop() == 5)
assert(sharing:Share(3))
assert(sharing:Stop() == 1)
tick(90)
assert(#sent == 1 and sent[1] == 1)
print("Sharing tests passed")
