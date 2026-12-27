-- Standalone Lua 5.1 fixtures for Questie's public callbacks, cache and party
-- records, plus the WoW Forever quest log and two-part character names.
local ns, modules = {}, {}
local secret = {}
function issecretvalue(value) return value == secret end
assert(loadfile("QuestieAdapter.lua"))("QuestieTogether", ns)
local adapter = ns.Adapter
assert(not adapter:Connect(function() error("missing host") end))
assert(not ns:Module("QuestieDB"))
QuestieLoader = {_modules = modules, ImportModule = function() error("would mutate the registry") end}
assert(not ns:Module("missing") and not next(modules))

-- Questie invokes readiness callbacks immediately or after its database loads.
local start, update, registrations, scans = nil, nil, 0, 0
Questie = {IsForever = true, API = {
    RegisterOnReady = function(fn) start = fn end,
    RegisterForQuestUpdates = function(fn) update, registrations = fn, registrations + 1 end,
}}
function ns:RequestRefresh(scan) assert(scan) scans = scans + 1 end
assert(adapter:Connect(function() ns.ready = true end))
assert(start and not ns.ready and not update)
start()
start()
assert(ns.ready and registrations == 1)
update(7, 1, "progress")
assert(scans == 0)
ns.active = true
update(7, nil, "accepted")
assert(scans == 1)
ns.ready = false
Questie.API.RegisterOnReady = function(fn) fn() end
Questie.API.RegisterForQuestUpdates = nil
assert(adapter:Connect(function() ns.ready = true end) and ns.ready)

-- An OR list, a breadcrumb and a successor link are not mandatory steps.
-- A negative group entry requires that exact predecessor, even if exclusive.
local fields = {
    [1] = {name = "Bait", nextQuestInChain = 2},
    [2] = {preQuestSingle = {1}},
    [3] = {preQuestSingle = {1, 2}},
    [4] = {preQuestSingle = {5}},
    [5] = {breadcrumbForQuestId = 4},
    [6] = {exclusiveTo = {7}},
    [7] = {preQuestSingle = {6}},
    [8] = {preQuestGroup = {1, 6, 2}},
    [9] = {preQuestGroup = {-6, 0, 9}},
}
modules.QuestieDB = {QueryQuestSingle = function(id, key)
    if id == 10 then error("no data") end
    if fields[id] then return fields[id][key] end
end}
C_QuestLog = {GetTitleForQuestID = function(id) if id == 10 then return "Native" end end}
assert(adapter:Title(1) == "Bait" and adapter:Title(10) == "Native" and adapter:Title(11) == "Quest #11")
for _, id in ipairs({1, 3, 4, 7, 10}) do assert(#adapter:Parents(id) == 0) end
assert(table.concat(adapter:Parents(2), ",") == "1")
assert(table.concat(adapter:Parents(8), ",") == "1,2")
assert(table.concat(adapter:Parents(9), ",") == "6")

-- Tooltip context is a bounded, linear extension of the known party route.
-- It must not silently add optional prerequisites or unrelated branches.
do
    local original = modules.QuestieDB
    local data = {
        [20] = {name = "Intro"},
        [21] = {name = "Here", preQuestSingle = {20}},
        [22] = {name = "There", preQuestSingle = {21}, nextQuestInChain = 23},
        [23] = {name = "Older version", preQuestSingle = {22}},
        [24] = {name = "Player's version", preQuestSingle = {22}},
        [25] = {name = "Other", exclusiveTo = {26}},
    }
    local db = {QueryQuestSingle = function(id, key) return data[id] and data[id][key] end}
    modules.QuestieDB = db
    local active = {{id = 21}, {id = 22}}
    local function check(ids, before, after)
        local list, first, last = adapter:ChainContext(active)
        local result = {}
        for _, step in ipairs(list) do result[#result + 1] = step.id end
        assert(table.concat(result, ",") == ids and first == before and last == after, table.concat(result, ","))
        assert(#active == 2 and active[1].id == 21 and active[2].id == 22)
    end
    check("20,21,22,23", 1, 1)
    db.GetNextQuestInChain = function(id) return id == 22 and 24 or 21 end
    check("20,21,22,24", 1, 1)
    data[20].preQuestSingle = {21}
    check("20,21,22,24", 1, 1)
    data[20].breadcrumbForQuestId = 21
    for _, invalid in ipairs({{22, 23}, {23}, {secret}, {22, [3] = 25}, {}}) do
        data[24].preQuestSingle = invalid
        check("21,22", 0, 0)
    end
    data[24].preQuestGroup = {22, 25}
    check("21,22", 0, 0)
    data[24].preQuestGroup = {22}
    check("21,22,24", 0, 1)
    modules.QuestieCorrections = {hiddenQuests = {[24] = true}}
    check("21,22", 0, 0)
    modules.QuestieCorrections = nil
    db.QuestPointers = {[21] = true, [22] = true}
    check("21,22", 0, 0)
    db.QuestPointers = nil
    db.GetNextQuestInChain = function() error("unavailable") end
    check("21,22", 0, 0)
    local calls = 0
    db.GetNextQuestInChain = function(id) calls = calls + 1 return id + 1 end
    ns.preview = true
    check("21,22", 0, 0)
    assert(calls == 0)
    ns.preview = nil
    for id = 23, 70 do data[id] = {name = "Step", preQuestSingle = {id - 1}} end
    local list = adapter:ChainContext(active)
    assert(#list == 32 and calls == 30)
    modules.QuestieDB = original
end
-- Only an unambiguous turn-in NPC can identify otherwise identical titles.
fields[890] = {finishedBy = {{3453}, {}}}
fields[892] = {finishedBy = {{3391}}}
modules.QuestieDB.QueryNPCSingle = function(id, key)
    assert(key == "name")
    if id == 3453 then return "Wharfmaster Dizzywig" end
    if id == 3391 then return "Gazlowe" end
end
assert(adapter:TurnInNPC(890) == "Wharfmaster Dizzywig" and adapter:TurnInNPC(892) == "Gazlowe")
for _, targets in ipairs({{{3453, 3391}}, {{3391}, {123}}, {{secret}}, {{0}}, secret, {}}) do
    fields[890].finishedBy = targets
    assert(not adapter:TurnInNPC(890))
end
assert(not adapter:TurnInNPC(10))

-- A confirmed one-time turn-in must belong to this character.
do
    local log = C_QuestLog
    C_QuestLog = {
        IsOnQuest = function(id) return id == 11 end,
        IsQuestFlaggedCompletedOnAccount = function() return true end,
        IsQuestFlaggedCompleted = function(id)
            if id == 13 then return secret end
            if id == 14 then error("restricted") end
            return id ~= 12
        end,
        IsRepeatableQuest = function(id) return id == 15 end,
    }
    modules.QuestieDB.IsDailyQuest = function(id) return id == 16 end
    assert(adapter:TurnedIn(10) and adapter:CompletionFlag(12) == false and adapter:CompletionFlag(13) == nil)
    for id = 11, 16 do assert(not adapter:TurnedIn(id)) end
    C_QuestLog.IsQuestFlaggedCompleted = nil
    assert(not adapter:TurnedIn(10))
    C_QuestLog, modules.QuestieDB.IsDailyQuest = log, nil
end

-- Preserve objective indices through gaps in Questie's borrowed cache.
local cache = {
    [11] = {isComplete = 0, objectives = {
        [1] = {type = "item", numFulfilled = 0, numRequired = 6, text = "Viande : 0/6"},
        [3] = {type = "monster", numFulfilled = 3, numRequired = 5, text = "Hens: 3 / 5"},
    }},
    [12] = {isComplete = 0, objectives = {{type = "item", numFulfilled = 1, numRequired = 5}}},
}
modules.QuestLogCache = {TryGetQuest = function(id) return cache[id] end}
local entries = {
    {isHeader = true, title = "Zone"},
    {questID = 11, title = "Dinner"},
    {questID = 12, title = "Catch up"},
    {questID = 13, title = "Scene"},
    {questID = 14, isHidden = true},
}
function C_QuestLog.GetNumQuestLogEntries() return #entries, 3 end
function C_QuestLog.GetInfo(i) return entries[i] end
function C_QuestLog.IsComplete(id) return id == 12 end
function C_QuestLog.GetQuestObjectives(id)
    if id == 12 then return {{type = "killcredit", numFulfilled = 5, numRequired = 5, text = "5/5 Chickens slain"}} end
    if id == 13 then return {
        {type = "object", finished = true, numFulfilled = 0, numRequired = 0},
        {type = secret, text = secret, numFulfilled = secret, numRequired = -1},
        {type = "event", finished = false},
    } end
end
local mine, complete = adapter:LocalLog()
assert(complete and not mine[14] and not mine[0] and mine[11].title == "Dinner")
assert(mine[11].header == "Zone")
local rows = mine[11].objectives
assert(#rows == 3 and rows[1].kind == "item" and rows[1].have == 0 and rows[1].label == "Viande")
assert(rows[2].kind == "other" and not rows[2].have and rows[2].done == nil)
assert(rows[3].kind == "monster" and rows[3].have == 3 and rows[3].need == 5 and rows[3].label == "Hens")
assert(mine[12].ready and mine[12].objectives[1].kind == "monster" and mine[12].objectives[1].done)
assert(mine[12].objectives[1].label == "Chickens slain")
assert(mine[13].objectives[1].done and not mine[13].objectives[1].need)
assert(not mine[13].objectives[2].have and not mine[13].objectives[2].label)
assert(mine[13].objectives[2].done == nil and mine[13].objectives[3].done == false)
rows[1].have = 99
assert(cache[11].objectives[1].numFulfilled == 0 and cache[11].objectives[1].text == "Viande : 0/6")

-- Daylight can see a hand-in while IsComplete and Questie's cache
-- still report progress. Never use a protected result as confirmation.
function C_QuestLog.ReadyForTurnIn(id)
    if id == 11 then return true end
    if id == 13 then return secret end
    error("unavailable")
end
local handIn = adapter:LocalLog()
assert(handIn[11].ready and not handIn[11].objectives[1])
assert(handIn[12].ready and not handIn[13].ready and not adapter:ReadyForTurnIn(14))
C_QuestLog.ReadyForTurnIn = nil

entries[1].isCollapsed = true
local partial, full = adapter:LocalLog()
assert(full and partial[11] and partial[12] and partial[13])
-- A folded heading can also move real quests past numShownEntries.
function C_QuestLog.GetNumQuestLogEntries() return 2, 3 end
partial, full = adapter:LocalLog()
assert(full and partial[12] and partial[13])
-- Recover an isolated omitted zone from a confirmed prior ID or direct
-- index. Questie's stale, hidden and explicitly abandoned IDs stay out.
entries = {{isHeader = true, isCollapsed = true}, {questID = 11},
    {questID = 14, isHidden = true}, {questID = 15, isInternalOnly = true}, [7] = {questID = 12}}
function C_QuestLog.GetNumQuestLogEntries() return 4, 3 end
function C_QuestLog.GetLogIndexForQuestID(id) if id == 12 then return 7 end end
function C_QuestLog.IsOnQuest(id) return id ~= 16 end
local hints = {[12] = {}, [16] = {}}
modules.TrackerData = {GetQuests = function() return hints end}
local old = {[13] = mine[13], [14] = {}, [15] = {}, [16] = {}}
partial, full = adapter:LocalLog(old)
assert(full and partial[11] and partial[12].ready and partial[13].title == "Scene")
assert(not partial[14] and not partial[15] and not partial[16] and old[16] and hints[16])
-- The first scan after a reload has no prior IDs. WoW's watch list is
-- another candidate source, subject to the same membership checks.
function C_QuestLog.GetNumQuestWatches() return 4 end
function C_QuestLog.GetQuestIDForQuestWatchIndex(i) return 12 + i end
partial, full = adapter:LocalLog()
assert(full and partial[12] and partial[13] and not partial[14] and not partial[15] and not partial[16])
C_QuestLog.GetNumQuestWatches, C_QuestLog.GetQuestIDForQuestWatchIndex = nil, nil
function C_QuestLog.IsOnQuest(id)
    if id == 13 then return secret end
    if id == 16 then error("unavailable") end
    return id == 12
end
partial, full = adapter:LocalLog(old)
assert(not full and partial[12] and not partial[13] and not partial[16])
function C_QuestLog.IsOnQuest() return false end
assert(adapter:InLog(12) == nil and adapter:InLog(16) == false)
modules.TrackerData, C_QuestLog.GetLogIndexForQuestID, C_QuestLog.IsOnQuest = nil, nil, nil
function C_QuestLog.GetNumQuestLogEntries() return #entries, 2 end
entries = {{questID = 11}, {questID = 11}}
partial, full = adapter:LocalLog()
assert(not full and partial[11])
entries = {{questID = secret}, {questID = 0}}
partial, full = adapter:LocalLog()
assert(not next(partial) and not full)
entries = {}
function C_QuestLog.GetNumQuestLogEntries() return 0, 0 end
partial, full = adapter:LocalLog()
assert(not next(partial) and full)
function C_QuestLog.IsOnQuest(id) return id == 11 end
partial, full = adapter:LocalLog(mine)
assert(partial[11] and not partial[12] and not partial[13] and not full)
C_QuestLog.IsOnQuest = nil
function C_QuestLog.GetNumQuestLogEntries() error("restricted") end
partial, full = adapter:LocalLog()
assert(not next(partial) and not full)

-- Questie-only peers can report progress and native membership can establish
-- ownership, but neither source proves the whole log or turn-in state.
local peer = {unit = "party1", name = "Mira Vale", key = "Mira Vale-Realm"}
local comms = {remoteQuestLogs = {
    [11] = {["Mira Vale"] = {{type = "m", fulfilled = 3, required = 5, finished = false}}},
    [16] = {["Mira Vale"] = {{type = "i", fulfilled = 4, required = 6, finished = false}}},
    [21] = {["Mira Vale-Realm"] = {{type = "m", fulfilled = 5, required = 5, finished = true}}},
    [22] = {["Someone Else"] = {{type = "m", fulfilled = 2, required = 5}}},
    [23] = {["Mira Vale"] = {{type = "o", fulfilled = 0, required = 0, finished = true}}},
}}
function comms:GetQuest(id, playerName) return self.remoteQuestLogs[id][playerName] end
modules.QuestieComms = comms
function C_QuestLog.IsUnitOnQuest(unit, id) return unit == "party1" and id == 12 end
local remote = adapter:Fallback(peer, mine)
-- The sender's compact array skipped the second local objective. A guess
-- about which row survived could credit the wrong objective.
assert(remote[11] and #remote[11].objectives == 0)
assert(remote[11].source == "membership" and remote[12].source == "membership")
local readyPeer = adapter:Fallback(peer, {[11] = {ready = true, objectives = {}}})
assert(readyPeer[11].source == "questie" and readyPeer[11].objectives[1].have == 3)
assert(adapter:Fallback(peer, {[11] = {objectives = {}}})[11].source == "membership")
assert(remote[16].source == "questie" and remote[21].source == "questie")
assert(remote[16].objectives[1].kind == "item" and remote[16].objectives[1].have == 4)
assert(remote[21].objectives[1].kind == "monster" and remote[21].objectives[1].done and not remote[21].ready)
assert(#remote[12].objectives == 0 and not remote[22] and not remote[13])
-- Questie V2 derives finished from equality even for empty 0/0 counts.
local zero = remote[23] and remote[23].objectives[1]
assert(not zero or (not zero.need and not zero.done))
peer.ambiguous = true
remote = adapter:Fallback(peer, mine)
assert(not remote[16] and remote[21])
modules.QuestieComms = nil
assert(not adapter:Fallback(peer, {}))

-- Two waiting players share one Blizzard tooltip read per quest and refresh.
-- Keep numbers and identity independent of localized labels and row names.
local first = {name = "Mira Vale", key = "Mira Vale", qualified = "Mira Vale-Actual", unit = "party1", guid = "P1"}
local second = {name = "Cora Bell", key = "Cora Bell", unit = "party2", guid = "P2"}
local shared = {objectives = {{kind = "item", need = 8}, {kind = "monster", need = 10}}}
local localLog = {[30] = shared, [31] = shared}
comms.remoteQuestLogs = {[30] = {["Mira Vale-Actual"] = {
    {type = "i", fulfilled = 1, required = 8}, {type = "m", fulfilled = 3, required = 10},
}}}
modules.QuestieComms = comms
local calls, otherCalls, membershipCalls, inside, data = 0, 0, 0, false
function IsInInstance() return inside end
function C_QuestLog.IsUnitOnQuest(unit, id)
    membershipCalls = membershipCalls + 1
    assert(not inside)
    return id == 30 and unit == "party2"
end
Enum = {TooltipDataLineType = {QuestPlayer = 18, QuestObjective = 8}}
TooltipUtil = {SurfaceArgs = function(t)
    for k, v in pairs(t.args or {}) do t[k] = v end
end}
C_TooltipInfo = {GetQuestPartyProgress = function(id, omitTitle, ignorePlayer)
    if id == 31 then otherCalls = otherCalls + 1 return end
    calls = calls + 1
    assert(id == 30 and omitTitle and not ignorePlayer)
    if data == "error" then error("unavailable") end
    return data
end}
local function player(guid) return {type = 18, leftText = "Mira Vale", args = {guid = guid}} end
local function objective(have, need)
    return {type = 8, leftText = "99/100", args = {numFulfilled = have, numRequired = need}}
end
data = {args = {lines = {
    player("Self"), objective(1, 8), objective(0, 10),
    player("P2"), objective(0, 8), objective(2, 10),
    player("P1"), objective(8, 8), objective(10, 10),
}}}
local snapshot = {}
local q1 = adapter:Fallback(first, localLog, snapshot)[30]
local q2 = adapter:Fallback(second, localLog, snapshot)[30]
assert(calls == 1 and otherCalls == 1 and q1.source == "native" and q2.source == "native")
assert(q1.objectives[1].have == 8 and q1.objectives[2].done and not q1.ready)
assert(q2.objectives[1].kind == "item" and q2.objectives[1].have == 0)
assert(q2.objectives[2].kind == "monster" and q2.objectives[2].have == 2 and not q2.objectives[2].done)
assert(comms.remoteQuestLogs[30][first.qualified][1].fulfilled == 1)

-- Unreadable, truncated, extra or mismatched rows cannot replace a trusted
-- cache count. A generic "On quest" row never fabricates ready status.
local blocked = {}
function issecrettable(t) return t == blocked end

-- Rot and Regret is item-first after Questie's correction. QT peers send
-- counters only, and the native text can arrive after the first hover.
do
    local previous, loaded, reads = modules.QuestieDB, nil, 0
    local defs = {{Type = "item", Id = 258296}, {Type = "monster", Id = 254674}}
    local quest = {Id = 93404, ObjectiveData = defs, objectivesText = {"Venture to Maraudon..."}}
    modules.QuestieDB = {
        GetQuest = function(id) if id == quest.Id then return quest end end,
        QueryItemSingle = function(id, key) if id == 258296 and key == "name" then return "Vial of Earth Song Water" end end,
        QueryNPCSingle = function(id, key) if id == 254674 and key == "name" then return "Woodwyrd" end end,
    }
    modules.QuestieLib = {
        GetLoadedQuestObjectives = function(id) reads = reads + 1 if id == quest.Id then return loaded end end,
        GetFullObjectiveText = function(text) return text:match("^%d+/%d+ (.+)$") or text:match("^(.-)：%d+/%d+$") end,
    }
    local reports = {{kind = "item", have = 0, need = 1}, {kind = "monster", have = 1, need = 1}}
    local peer = {source = "live", quest = {objectives = reports}}
    local row = {id = quest.Id, players = {{}, peer}, objectives = {
        {index = 1, label = "Objective 1", need = 2}, {index = 2, label = ""},
    }}
    local labels = adapter:ObjectiveLabels(row)
    assert(reads == 1 and labels[1] == "Vial of Earth Song Water" and labels[2] == "Woodwyrd")
    loaded = {[2] = {type = "monster", text = "0/1 Woodwyrd extinguished", numRequired = 1, numFulfilled = 0}}
    labels = adapter:ObjectiveLabels(row)
    assert(reads == 2 and labels[1] == "Vial of Earth Song Water" and labels[2] == "Woodwyrd extinguished")
    assert(reports[2].have == 1 and not reports[2].label and row.objectives[2].label == "" and loaded[2].numFulfilled == 0)
    loaded[1] = {type = "item", text = "大地之歌泉水：0/1", numRequired = 1}
    row.objectives[2].label = "Local wording"
    labels = adapter:ObjectiveLabels(row)
    assert(labels[1] == "大地之歌泉水" and not labels[2])
    row.objectives[1].label = "Local item"
    assert(not next(adapter:ObjectiveLabels(row)) and reads == 3)
    row.objectives[1].label = nil
    row.players[3] = {source = "live", quest = {objectives = {{kind = "item", need = 2}}}}
    assert(not next(adapter:ObjectiveLabels(row)))
    row.players[3] = nil
    loaded[1].numRequired = 9
    assert(not next(adapter:ObjectiveLabels(row)))
    loaded[1].numRequired, loaded[1].type = 1, "monster"
    assert(not next(adapter:ObjectiveLabels(row)))
    loaded, peer.source, reports[2] = nil, "questie", nil
    assert(not next(adapter:ObjectiveLabels(row)), "Compacted report has no trusted slot")
    reports[1].sourceID = 258296
    defs[1].Text = "Récupérer la fiole"
    assert(adapter:ObjectiveLabels(row)[1] == defs[1].Text)
    reports[1].sourceID = 42
    assert(not next(adapter:ObjectiveLabels(row)))
    peer.source, reports[1].sourceID = "live", nil
    modules.QuestieCompat = {IsQuestSequenced = function() return true end}
    assert(not next(adapter:ObjectiveLabels(row)))
    modules.QuestieCompat = nil
    defs[1], reports[1] = {Type = "killcredit", RootId = 254674}, {kind = "monster", need = 1}
    assert(adapter:ObjectiveLabels(row)[1] == "Woodwyrd")
    defs[1], reports[1] = {Type = "event", Text = "Reach the grove"}, {kind = "other", done = false}
    assert(adapter:ObjectiveLabels(row)[1] == defs[1].Text)
    reports[1].done = secret
    assert(not next(adapter:ObjectiveLabels(row)))
    reports[1] = {kind = "item", need = 1}
    for _, unreadable in ipairs({secret, blocked, {type = "item", text = secret}}) do
        loaded, defs[1] = {unreadable}, unreadable
        assert(not next(adapter:ObjectiveLabels(row)))
    end
    modules.QuestieLib.GetLoadedQuestObjectives = function() error("restricted") end
    modules.QuestieDB.GetQuest = function() return blocked end
    assert(not next(adapter:ObjectiveLabels(row)))
    modules.QuestieDB, modules.QuestieLib = previous, nil
end

for _, value in ipairs({
    "error", secret, blocked, {lines = secret}, {lines = blocked},
    {lines = {player("P2"), {type = 8, leftText = "On quest", completed = true}}},
    {lines = {player("P2"), objective(1, 8)}},
    {lines = {player("P2"), objective(1, 8), objective(2, 10), objective(2, 10)}},
    {lines = {player("P2"), objective(1, 7), objective(2, 10)}},
    {lines = {player("P2"), objective(1, 8), objective(secret, 10)}},
    {lines = {player("P2"), objective(1, 8), {type = secret}, objective(2, 10)}},
    {lines = {player(secret), objective(1, 8), objective(2, 10)}},
    {lines = {player("Other"), objective(1, 8), objective(2, 10)}},
}) do
    data = value
    local before = calls
    snapshot = {}
    q1, q2 = adapter:Fallback(first, localLog, snapshot)[30], adapter:Fallback(second, localLog, snapshot)[30]
    assert(calls == before + 1 and q1.source == "questie" and q1.objectives[1].have == 1)
    assert(q2.source == "membership" and not q2.ready and not q2.objectives[1])
end
local before = calls
local previousMembership = membershipCalls
inside = true
assert(not adapter:ConfirmsQuest("party2", 30))
-- Public GUID and objective rows are usable inside instances even with no
-- independent membership API. One bad row must not erase another player.
data = {lines = {player("P2"), objective(0, 8), objective(2, 10),
    player("P1"), objective(secret, 8), objective(3, 10)}}
snapshot = {}
q2 = adapter:Fallback(second, localLog, snapshot)[30]
q1 = adapter:Fallback(first, localLog, snapshot)[30]
assert(q2.source == "native" and q2.objectives[1].have == 0 and q2.objectives[2].have == 2)
assert(q1.source == "questie" and calls == before + 1)
data = "error"
snapshot = {}
assert(not adapter:Fallback(second, localLog, snapshot))
assert(adapter:Fallback(first, localLog, snapshot)[30].source == "questie" and calls == before + 2)
assert(membershipCalls == previousMembership)
before = calls
inside = false
assert(adapter:ConfirmsQuest("party2", 30) and not adapter:ConfirmsQuest("party1", 30))
local isOnQuest = C_QuestLog.IsUnitOnQuest
C_QuestLog.IsUnitOnQuest = function() return secret end
assert(not adapter:ConfirmsQuest("party2", 30))
data = {lines = {player("P2"), objective(1, 8), objective(2, 10)}}
assert(adapter:Fallback(second, localLog)[30].source == "native")
assert(not adapter:Fallback({guid=secret, unit="party2"}, localLog))
before = calls
C_QuestLog.IsUnitOnQuest = isOnQuest
modules.QuestieCompat = {IsQuestSequenced = function(id) return id == 30 end}
assert(adapter:Fallback(second, localLog)[30].source == "membership" and calls == before)
modules.QuestieCompat = nil
data = {lines = {player("P2"), objective(1, 8), objective(2, 10)}}
assert(adapter:Fallback(second, localLog)[30].source == "native" and calls == before + 1)
-- A partial synced log can gain a confirmed shared objective for display
-- without altering protocol state, overriding a turn-in or trusting cache.
inside = true
local direct = {[31] = {ready = true, objectives = {}}}
local supplemented = adapter:Fallback(second, localLog, {}, direct)
assert(supplemented[30].source == "native" and supplemented[31] == direct[31] and not direct[30])
assert(adapter:Fallback(first, localLog, {}, direct) == direct)
before = calls
assert(adapter:Fallback(second, localLog, {}, direct, {[30] = true}) == direct)
direct[30] = {ready = true, objectives = {}}
assert(adapter:Fallback(second, localLog, {}, direct) == direct and direct[30].ready)
assert(calls == before, "never read over a direct report or confirmed turn-in")
inside = false

-- Forever's compact completion row is a notification hint only. It never
-- creates an objective, grants readiness or bypasses protected fields.
do
    local expected = {[30] = {objectives = {{kind = "item", need = 4}}}}
    local finish = {type = 8, leftText = "Ready to turn in", completed = true}
    QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST = "On quest"
    QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST = "Not on quest"
    local function signal(...)
        data = {lines = {player("P2"), ...}}
        local cache = {}
        local q = adapter:Fallback(second, expected, cache)[30]
        assert(q.source == "membership" and not q.ready and not q.objectives[1])
        return cache.itemFinishes and cache.itemFinishes[30]["P2"]
    end
    assert(signal(finish))
    assert(signal({type = 8, leftText = "On quest"}))
    assert(not signal({type = 8, leftText = "On quest", completed = false}))
    assert(not signal({type = 8, leftText = "Not on quest", completed = true}))
    assert(not signal({type = 8, leftText = secret, completed = true}))
    assert(not signal({type = 8, leftText = "On quest", completed = secret}))
    assert(not signal({type = 8, leftText = "On quest", numFulfilled = secret, completed = true}))
    assert(not signal({type = 8, leftText = "On quest", numRequired = 4, completed = true}))
    assert(not signal(finish, finish) and not signal(finish, objective(4, 4)))
    assert(not signal(finish, player("P2"), finish))
    expected[30].objectives[2] = {kind = "item", need = 4}
    assert(not signal(finish))
    QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST, QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST = nil, nil
end

-- Forever's tuple APIs yield first name and surname. Using the second return
-- as a realm prevents the transport from recognizing bare "First Last" senders.
local identities = {player = {"Ari", "Ash"}, party1 = {"Mira", "Vale"}, party2 = {"Mira", "Reed"}}
local grouped, raid, size = true, false, 3
function RegionalUniqueNamesEnabled() return true end
function GetUnitName(unit) return table.concat(identities[unit], " ") end
function UnitFullName(unit) return unpack(identities[unit]) end
UnitName, UnitNameUnmodified = UnitFullName, UnitFullName
function GetNormalizedRealmName() return "Home" end
function IsInGroup() return grouped end
function IsInRaid() return raid end
function GetNumGroupMembers() return size end
function UnitIsConnected(unit) return unit ~= "party2" end
function UnitGUID(unit) return "Player-" .. unit end
local roster = adapter:Roster()
assert(#roster == 3 and roster[1].unit == "player" and roster[1].online)
assert(roster[2].name == "Mira Vale" and roster[3].name == "Mira Reed")
assert(roster[2].regional and roster[2].qualified == "Mira Vale")
assert(roster[2].online and not roster[3].online and roster[2].guid == "Player-party1")
for _, member in ipairs(roster) do
    assert(member.key == member.name or member.key == member.name .. "-Home", member.key)
end
-- Realm-less Forever characters keep their entire name as the key, even if
-- GetRealmName returns a non-empty display name or a qualified name ends in -.
function GetNormalizedRealmName() return "" end
function GetRealmName() return "Display Realm" end
function GetUnitName(unit, qualified)
    local name = table.concat(identities[unit], " ")
    if qualified then
        if unit == "party2" then return "Mira" end
        return name .. (unit == "player" and "-Actual" or "-")
    end
    return name
end
roster = adapter:Roster()
assert(roster[1].key == "Ari Ash" and roster[1].qualified == "Ari Ash-Actual")
assert(roster[2].key == "Mira Vale" and roster[2].qualified == "Mira Vale")
assert(roster[3].key == "Mira Reed" and not roster[3].qualified)
comms.remoteQuestLogs = {[41] = {["Mira Vale-"] = {{type = "i", fulfilled = 2, required = 8}}}}
assert(adapter:Fallback(roster[2], {})[41].objectives[1].have == 2)
roster[2].regional = false
assert(not adapter:Fallback(roster[2], {}))
function GetNormalizedRealmName() end
assert(adapter:Roster()[2].key == "Mira Vale")
identities.party2 = identities.party1
assert(#adapter:Roster() == 0)
size = 6
assert(#adapter:Roster() == 0)
size, raid = 2, true
assert(#adapter:Roster() == 0)
raid, grouped = false, false
assert(#adapter:Roster() == 0)
print("Adapter tests passed")
