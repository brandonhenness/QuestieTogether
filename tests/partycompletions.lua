-- Each simulated client runs the real tracker, party transport and
-- completion logic. All chat and addon packets stay in local tables.
local id, now = 123, 0
local link = "|cffffff00|Hquest:123:0|h[Pacify the Centaur]|h|r"
local function branded(body)
    return "{rt1} Questie: " .. body .. " " .. link .. "! (via Questie Together)"
end
local killLine = branded("Party caught up! 10/10 Galak Wrangler slain for")
local sharedLine = branded("Everyone finished 10/10 Galak Wrangler slain for")
local readyLine = branded("Everyone is ready to turn in")
local function quest(have, ready, kind)
    return {objectives = {{kind = kind or "monster", need = 10, have = have,
        done = have == 10, label = "Galak Wrangler slain"}}, ready = ready == true}
end

local function client(size, selfIndex)
    local ns = {members = {}, units = {}, sent = {}, chat = {}, ready = true, active = true,
        settings = {enabled = true, partycomplete = true, announce = false, toasts = false}}
    local function add(i)
        local unit = #ns.members == 0 and "player" or "party" .. #ns.members
        local m = {key = "Name" .. i .. "-Realm", name = "Name" .. i, unit = unit, guid = "Player-" .. i,
            online = true, status = "live", complete = true, quests = {[id] = quest(10, true)}}
        ns.members[#ns.members + 1], ns.units[unit] = m, m.guid
    end
    add(selfIndex or 1)
    for i = 1, size or 2 do if i ~= (selfIndex or 1) then add(i) end end
    local env = setmetatable({
        Questie = {db = {profile = {}}}, LE_PARTY_CATEGORY_INSTANCE = 2,
        GetTime = function() return now end,
        IsInGroup = function(category) return not ns.solo and (not category or ns.instance) end,
        IsInRaid = function() return ns.raid end,
        UnitInBattleground = function() return ns.pvp end,
        GetNumGroupMembers = function() return ns.size or #ns.members end,
        UnitIsConnected = function(unit) return unit ~= ns.disconnected end,
        UnitGUID = function(unit) return ns.units[unit] end,
        issecretvalue = function(v) return v == "secret" end,
        QuestieLoader = {_modules = {QuestieLink = {GetNativeQuestLinkStringById = function(q)
            assert(q == id or q == 3042)
            return ns.link or link
        end}}},
        Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}},
        C_TooltipInfo = {GetQuestPartyProgress = function(q)
            assert(q == id)
            return {lines = {{type = 1, guid = ns.units.party1},
                {type = 2, numFulfilled = ns.native, numRequired = 10}}}
        end},
        C_ChatInfo = {
            InChatMessagingLockdown = function() return ns.locked end,
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(prefix, packet, channel)
                assert(channel == "PARTY" and prefix == "QTogether1")
                if ns.throttled then return 3 end
                if packet ~= "1?" then
                    assert(packet:match("^1:8:123:%d+$") or packet == "1:8:3042:0")
                    ns.sent[#ns.sent + 1] = packet
                end
                return 0
            end,
        },
        SendChatMessage = function(text, channel)
            assert(channel == "PARTY" and #text <= 255)
            if ns.broken then error("chat unavailable") end
            ns.chat[#ns.chat + 1] = text
        end,
    }, {__index = _G})
    for _, file in ipairs({"QuestieAdapter", "Goals", "ChatLogo", "Announcements", "Sync", "PartyCompletions"}) do
        setfenv(assert(loadfile(file .. ".lua")), env)("QuestieTogether", ns)
    end
    ns.env = env
    ns.transport = ns.Sync:Start()
    ns.Sync:SetRoster(ns.members)
    function ns:scan(new)
        local peer = self.members[#self.members]
        if new then peer.quests[id] = new end
        if self.native then
            peer.status = "questie"
            peer.quests = self.Adapter:NativeQuests(peer, self.members[1].quests)
        end
        if self.reports then
            for i = 2, #self.members do
                local m = self.members[i]
                m.quests = self.Adapter:Fallback(m, self.members[1].quests, {})
                m.status, m.complete = m.quests and "questie" or "waiting", false
            end
        end
        self.rows, self.byID = self.Goals.Build(self.members, self.Adapter)
        self.PartyCompletions:Compare(self.byID)
    end
    function ns:RequestRefresh(full) assert(full) self:scan() end
    function ns:step()
        self.Sync:Tick()
        self.PartyCompletions:Tick(now)
    end
    function ns:run()
        for _ = 1, 18 do now = now + .5 self:step() end
    end
    function ns:receive(sender, msg)
        self.Sync:Receive("QTogether1", msg, "PARTY", sender.members[1].key)
    end
    return ns
end

local function complete(ns)
    ns:scan(quest(9))
    ns:scan(quest(10))
end
local n = client()
n.settings.partycomplete = false
complete(n)
n:run()
assert(not n.sent[1] and not n.chat[1] and n.PartyCompletions:Status():find("Off"))
n.settings.partycomplete = true
n:scan()
n:run()
assert(not n.chat[1], "enabling on a finished quest announced old progress")
local function native(ns, have)
    ns.native = have
    ns:scan()
end

-- A teammate with no QT can supply native counts. Readiness does not
-- follow just because the last reported counter has reached its quota.
n = client()
native(n, 9)
native(n, 10)
n:run()
assert(#n.chat == 1 and n.chat[1] == killLine, n.PartyCompletions:Status())
native(n, 9)
native(n, 10)
n:run()
assert(#n.chat == 1, "corrected count repeated a line")

n = client()
n.settings.partyready = true
complete(n)
n:step()
assert(#n.sent == 1 and #n.chat == 0)
n:scan(quest(10, true))
n:run()
assert(#n.chat == 1 and n.chat[1] == readyLine)
n = client()
n.settings.partyready = true
complete(n)
n:run()
n:scan(quest(10, true))
n:run()
assert(#n.chat == 1 and n.chat[1] == killLine, "late ready flag sent another message")

-- Simultaneous completion, including party sync trailing your own kill.
for _, delayed in ipairs({false, true}) do
    n = client()
    n.settings.personalannounce = true
    n.members[1].quests[id] = quest(9)
    n:scan(quest(9))
    n.members[1].quests[id] = quest(10, true)
    assert(n.PartyCompletions:QueuePersonal(id, 1, 10, "10/10 Galak Wrangler slain"))
    if delayed then n:scan() now = now + .5 end
    n:scan(quest(10, true))
    n:run()
    assert(#n.chat == 1 and n.chat[1] == sharedLine and #n.sent == 1)
end

-- Regular parties only, no stale or ambiguous data, and recheck even
-- after a successful claim. Incoming packets cannot authorize a post.
for _, change in ipairs({
    function(s) s.settings.partycomplete = false end, function(s) s.settings.enabled = false end,
    function(s) s.PartyCompletions:Reset() end, function(s) s.preview = true end,
    function(s) s.raid = true end, function(s) s.instance = true end,
    function(s) s.pvp = true end, function(s) s.solo = true end, function(s) s.locked = true end,
    function(s) s.disconnected = "party1" end, function(s) s.units.party1 = "secret" end,
    function(s) s.units.party1 = "Player-8" end, function(s) s.size = 3 end,
    function(s) s:scan(quest(7)) end, function(s) s.members[2].status = "stale" s:scan() end,
    function(s) s.members[2].quests = {} s:scan() end, function(s) s.link = string.rep("x", 255) end,
    function(s) s.link = "secret" end, function(s) s.broken = true end,
}) do
    n = client()
    complete(n)
    n:step()
    assert(n.sent[1])
    change(n)
    n:run()
    assert(not n.chat[1])
end

-- Questie filters incoming chat on each recipient separately. An explicit
-- QT opt-in still sends if that sender disabled Questie's announcements.
n = client()
n.env.Questie.db.profile.questieShutUp = true
complete(n)
n:run()
assert(#n.chat == 1 and n.chat[1] == killLine)

for _, source in ipairs({"membership", "questie"}) do
    n = client()
    local q = quest(9)
    q.source = source
    n:scan(q)
    q = quest(10)
    q.source = source
    n:scan(q)
    n:run()
    assert(not n.chat[1], "unverified count caused a post")
end
n = client(3)
n.members[2].quests = {}
complete(n)
n:run()
assert(not n.chat[1], "a non-holder was counted")
n = client()
n.throttled = true
complete(n)
n:run()
assert(not n.chat[1], "posted after failed coordination")

-- If Questie's original line already includes the full party count, it
-- covers the catch-up. An individual counter or a subtotal doesn't.
local function chatEvent(client, message, guid)
    client.PartyCompletions:Observe(message, "Friend", "", "", "", "", "", "", "", "", 42, guid)
end

-- In Zul'Farrak only the observer runs QT. Questie supplies two item
-- counters, and the other two party members may have no report at all.
local trollLink = "|cffffff00|Hquest:3042:0|h[Troll Temper]|h|r"
local trollLine = "{rt1} Questie: 2 teammates finished 40/40 for " .. trollLink .. "! (via Questie Together)"
local function temper(have)
    return {{type = "i", id = 9523, fulfilled = have, required = 20, finished = have == 20}}
end
local function observer(size)
    local s = client(size)
    s.settings.partyready = true
    s.members[1].quests = {}
    s.link, s.reports = trollLink, {}
    s.env.IsInInstance = function() return true end
    local modules = s.env.QuestieLoader._modules
    modules.QuestieComms = {remoteQuestLogs = {[3042] = s.reports},
        GetQuest = function(_, q, key) assert(q == 3042) return s.reports[key] end}
    modules.QuestieDB = {
        QueryQuestSingle = function(_, field) if field == "name" then return "Troll Temper" end end,
        GetQuest = function() return {Id = 3042, ObjectiveData = {
            {Type = "item", Id = 9523, Needed = 20, Text = "Troll Temper"}}} end,
    }
    function s:temper(have)
        self.reports[self.members[2].key] = temper(have)
        self:scan()
    end
    if size >= 3 then s.reports[s.members[3].key] = temper(20) end
    return s
end
for _, size in ipairs({3, 5}) do
    n = observer(size)
    n:temper(19)
    assert(n.byID[3042].main.count == "39/40")
    n:temper(20)
    assert(n.byID[3042].main.count == "40/40" and n.byID[3042].partial and not n.byID[3042].ready)
    n:run()
    n:temper(20)
    n:run()
    assert(#n.sent == 1 and #n.chat == 1 and n.chat[1] == trollLine, n.chat[1] or n.PartyCompletions:Status())
end

n = observer(2)
n:temper(19)
n:temper(20)
n:run()
assert(#n.chat == 1 and n.chat[1]:find("1 teammate finished 20/20 for ", 1, true))

for _, change in ipairs({
    function(s) s.settings.partycomplete = false end,
    function(s) s.members[1].complete = false end,
    function(s) s.reports[s.members[3].key] = {} end,
    function(s) s.reports[s.members[3].key] = nil end,
    function(s) s.reports[s.members[3].key][1].id = 42 end,
    function(s) s.reports[s.members[3].key][1].fulfilled = 17 end, -- finished flag alone
}) do
    n = observer(3)
    n:temper(19)
    change(n)
    n:temper(20)
    n:run()
    assert(not n.chat[1], "announced an unconfirmed party count")
end
for _, change in ipairs({
    function(s) s:temper(19) end,
    function(s) s.reports[s.members[3].key] = nil s:scan() end,
    function(s) s.disconnected = "party1" end,
    function(s) chatEvent(s, trollLine, s.units.party1) end,
}) do
    n = observer(3)
    n:temper(19)
    n:temper(20)
    n:step()
    assert(n.sent[1] and not n.chat[1])
    change(n)
    n:run()
    assert(not n.chat[1], "failed to recheck the reported completion")
end
n = observer(3)
n:temper(20)
n:temper(20)
n:run()
assert(not n.sent[1] and not n.chat[1], "announced a pre-existing Questie total")

-- A teammate's earlier finish must not silence our own quest later.
n = client()
n.members[1].quests = {}
n:scan(quest(9))
n:scan(quest(10))
n:run()
assert(n.chat[1] == branded("1 teammate finished 10/10 for"))
n.members[1].quests[id] = quest(9)
n:scan()
n.members[1].quests[id] = quest(10)
n:scan()
n:run()
assert(#n.chat == 2 and n.chat[2] == sharedLine, "our later completion was suppressed")

local function extended(count)
    return "{rt1} Questie: 10/10 Galak Wrangler slain (Party " .. count .. " via Questie Together) for " .. link .. "!"
end
for _, message in ipairs({extended("10/10"), readyLine, killLine, sharedLine,
    "Questie Together: Everyone has finished 10/10 Galak Wrangler slain for " .. link .. "!",
    branded("10/10 Galak Wrangler slain · Party 10/10 for")}) do
    n = client()
    complete(n)
    n:step()
    chatEvent(n, message, n.units.party1)
    n:run()
    assert(not n.chat[1], "another QT party message already covered the completion")
end
n = client()
complete(n)
chatEvent(n, extended("9/10"), n.units.party1)
chatEvent(n, branded("10/10 Galak Wrangler slain · Party 9/10 for"), n.units.party1)
chatEvent(n, branded("10/10 Galak Wrangler slain for"), n.units.party1)
chatEvent(n, extended("10/10"), "Stranger")
chatEvent(n, "secret", n.units.party1)
chatEvent(n, "Questie Together: no link", n.units.party1)
n:run()
assert(n.chat[1] == killLine)

-- No chat based on an old record when the first chunk of a new snapshot
-- arrived while we were waiting for other senders.
n = client()
complete(n)
n:step()
n.Sync:Receive("QTogether1", "1:42:1:1:2:" .. string.rep("1", 200), "PARTY", n.members[2].key)
n:run()
assert(not n.chat[1])

-- A new personal kill should not mask a different objective. Two players
-- need ten of the item each, but the chat label shows the individual quota.
local function both(kills, items)
    local q = quest(kills)
    q.objectives[2] = {kind = "item", have = items, need = 10, done = items == 10, label = "Quest Item"}
    return q
end
n = client()
n.members[1].quests[id] = both(9, 10)
n:scan(both(7, 9))
n.members[1].quests[id] = both(10, 10)
n:scan(both(7, 10))
n:run()
assert(n.sent[1] == "1:8:123:2" and n.chat[1] == branded("Party caught up! 10/10 Quest Item for"))
n:scan(both(10, 10))
n:run()
assert(#n.chat == 2 and n.chat[2] == killLine)

n = client()
n.settings.partyready = true
n.members[1].quests = {}
function n.Adapter:TurnedIn(q) return q == id end
n:scan(quest(9))
n:scan(quest(10, true))
n:run()
assert(n.chat[1] == branded("All remaining players are ready to turn in"))

-- A different member sees themselves first in the roster. Deliver the
-- transport packets in reverse order to exercise concurrent claims.
for size = 3, 5 do
    local clients = {}
    for i = 1, size - 1 do
        local s = client(size, i)
        clients[i] = s
        complete(s)
        s:step()
        assert(s.sent[1])
    end
    for _, s in ipairs(clients) do
        for i = #clients, 1, -1 do s:receive(clients[i], clients[i].sent[1]) end
    end
    for _ = 1, 12 do
        now = now + .5
        for _, s in ipairs(clients) do s:step() end
    end
    assert(#clients[1].chat == 1 and clients[1].chat[1] == killLine)
    for i = 2, #clients do assert(not clients[i].chat[1]) end
end

local a, b = client(3, 1), client(3, 2)
a:scan(quest(9))
complete(b)
b:step()
a:receive(b, b.sent[1])
a:scan(quest(10, true))
a:run()
assert(not a.chat[1] and not a.sent[1], "ignored an earlier claim")
n = client(3)
n:scan(quest(9))
n:receive(b, "1:8:123:0")
n:run()
assert(not n.chat[1] and not n.sent[1])
n.Sync:Receive("QTogether1", "1:8:123:0", "PARTY", "Stranger")
for _, invalid in ipairs({"1:8:123:0:0", "1:8:123:33", "1:8:123:0xyz"}) do n:receive(b, invalid) end
n:scan(quest(10))
n:run()
assert(n.chat[1] == killLine)

-- All players get their own local callback. Their independent personal
-- lines must yield to one party claim even if cross-client delivery lags.
for size = 2, 5 do
    for _, ready in ipairs({true, false}) do
        local clients = {}
        for i = 1, size do
            local s = client(size, i)
            clients[i] = s
            s.settings.personalannounce, s.settings.partyready = true, true
            for _, m in ipairs(s.members) do m.quests[id] = quest(9) end
            s:scan()
            s.members[1].quests[id] = quest(10, ready)
            assert(s.PartyCompletions:QueuePersonal(id, 1, 10, "10/10 Galak Wrangler slain"))
            for _, m in ipairs(s.members) do m.quests[id] = quest(10, ready) end
            s:scan()
            s:step()
            assert(#s.sent == 1 and not s.chat[1])
        end
        for i, s in ipairs(clients) do
            for j = size, 1, -1 do
                if i ~= j then s:receive(clients[j], clients[j].sent[1]) end
            end
        end
        for _ = 1, 18 do
            now = now + .5
            for _, s in ipairs(clients) do s:step() end
        end
        assert(#clients[1].chat == 1 and clients[1].chat[1] == (ready and readyLine or sharedLine))
        for i = 2, size do assert(#clients[i].chat == 0) end
    end
end

-- A personal-only client respects another client's shared claim, but an
-- unrelated or partial personal update must never silence that completion.
local function personalClient()
    local s = client(2, 2)
    s.settings.personalannounce, s.settings.partycomplete = true, false
    s:scan(quest(8))
    assert(s.PartyCompletions:QueuePersonal(id, 1, 10, "10/10 Galak Wrangler slain"))
    return s
end
n = personalClient()
n:receive(client(2, 1), "1:8:123:0")
n:run()
assert(not n.chat[1] and not n.sent[1])
n = personalClient()
chatEvent(n, branded("10/10 Galak Wrangler slain · Party 9/10 for"), n.units.party1)
n:run()
assert(#n.chat == 1 and n.chat[1] == branded("10/10 Galak Wrangler slain for"))
n = personalClient()
n.members[1].quests[id] = {ready = true, objectives = {}}
n:run()
assert(#n.chat == 1 and n.chat[1] == branded("10/10 Galak Wrangler slain for"))
for _, change in ipairs({
    function(s) s.settings.personalannounce = false end, function(s) s.locked = true end,
    function(s) s.members[1].quests[id] = nil end, function(s) s.members[1].quests[id] = quest(9) end,
    function(s) s.preview = true end, function(s) s.instance = true end, function(s) s.raid = true end,
    function(s) s.solo = true end, function(s) s.units.party1 = "Player-42" end,
    function(s) s.link = string.rep("x", 255) end, function(s) s:scan() s.PartyCompletions:Reset() end,
    function(s) s.members[1].quests[id] = {ready = false, objectives = {}} end,
}) do
    n = personalClient()
    change(n)
    n:run()
    assert(not n.chat[1] and not n.sent[1])
end
print("Opt-in party completions, Questie-only peers, late readiness, channel guards and simultaneous senders passed")
