-- Run from the addon root with Lua 5.1. Each client has independent transport
-- state and the test explicitly delivers, drops, reorders or replays packets.
local now, grouped, raid, instance = 0, true, false, false
local sender = {key = "Ari Ash-Realm", guid = "1", online = true, unit = "party1"}
local receiver = {key = "Bo-Realm", guid = "2", online = true}
local guest = {key = "Ari Ash-Other", guid = "3", online = true, ambiguous = true}
local prefix = "QTogether1"

local function client(me, them, registration)
    local ns = {sent = {}, changes = {}, requests = {}, registered = 0, attempts = 0}
    local env = setmetatable({
        GetTime = function() return now end,
        GetServerTime = function() return 1797318000 + math.floor(now) end,
        LE_PARTY_CATEGORY_INSTANCE = 2,
        IsInGroup = function(category) return grouped and (not category or instance) end,
        IsInRaid = function() return raid end,
        UnitGUID = function() return ns.replacement or "1" end,
        issecretvalue = function(v) return v == "secret" end,
        Enum = {SendAddonMessageResult = {AddonMessageThrottle = 3}},
        Ambiguate = function(name, mode)
            assert(mode == "none")
            if name == "error" then error("restricted") end
            if name == "unknown" then return "secret" end
            -- Even an over-eager normalizer cannot authorize another realm.
            return name:match("^([^-]+)") or name
        end,
        UnitIsUnit = function(name, slot) return slot == "party1" and name == ns.confirmed end,
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function(p)
                assert(p == prefix)
                ns.registered = ns.registered + 1
                if registration ~= nil then return registration end
                return 0
            end,
            SendAddonMessage = function(p, msg, channel)
                ns.attempts = ns.attempts + 1
                if ns.crash then error("sensitive " .. msg) end
                if ns.throttle then return 3 end
                ns.sent[#ns.sent + 1] = {prefix = p, msg = msg, channel = channel}
                return 0
            end,
        },
    }, {__index = _G})
    function ns:PeerChanged(key) self.changes[#self.changes + 1] = key end
    function ns:OnAsk(key, id) self.requests[#self.requests + 1] = {key = key, id = id} end
    setfenv(assert(loadfile("Sync.lua")), env)("QuestieTogether", ns)
    ns.Sync:Start()
    ns.Sync:Start()
    assert(ns.registered == 1)
    ns.Sync:SetRoster({me, them})
    return ns
end

local function tick(ns)
    now = now + 0.5
    ns.sent = {}
    ns.Sync:Tick()
    assert(#ns.sent <= 2)
    for _, msg in ipairs(ns.sent) do
        assert(msg.prefix == prefix and msg.channel == (instance and "INSTANCE_CHAT" or "PARTY"))
        assert(#msg.msg <= 240 and msg.msg:match("^[%d%.,;:%?%-]+$"))
    end
    return ns.sent
end

local function state(ns, member, status, complete)
    local quests, actual, full = ns.Sync:Get(member.key)
    assert(actual == status, actual .. " should be " .. status)
    assert(full == (complete == true))
    return quests
end

local function entry(have)
    return {ready = have == 6, title = "Never transmit this", objectives = {
        {kind = "item", have = have, need = 6, done = have == 6, label = "Private"},
        {kind = "monster", have = 5, need = 5, done = true},
        {kind = "other", done = true},
    }}
end

local a, b = client(sender, receiver), client(receiver, sender, true)
local function receive(msg, key)
    b.Sync:Receive(prefix, msg, "PARTY", key or sender.key)
end

local log = {[123] = entry(0), [1234] = entry(6)}
a.Sync:Publish(log, true)
assert(tick(a)[1].msg == "1?")
local snapshot = tick(a)[1].msg
assert(snapshot:find(":1:1:1:", 1, true))
assert(a.Sync:Status():find("2 sent") and a.Sync:Status():find("0 received"))
-- Wrong prefix, channel, sender, realm, local player and secret values.
b.Sync:Receive("Other", snapshot, "PARTY", sender.key)
b.Sync:Receive(prefix, snapshot, "RAID", sender.key)
b.Sync:Receive(prefix, snapshot, "INSTANCE_CHAT", sender.key)
receive(snapshot, guest.key)
receive(snapshot, receiver.key)
receive(snapshot, "Ari")
receive(snapshot, "unknown")
receive(snapshot, "error")
receive("secret")
b.replacement = "different player"
receive(snapshot)
b.replacement = nil
assert(not state(b, sender, "waiting") and #b.changes == 0)
assert(b.Sync:Status():find("0 received"))
receive(snapshot, "Ari Ash")
local first = state(b, sender, "live", true)
assert(first[1234].ready and not first[123].ready)
assert(first[123].objectives[1].have == 0 and first[123].objectives[1].kind == "item")
assert(first[123].objectives[2].done and first[123].objectives[2].kind == "monster")
assert(first[123].objectives[3].done and first[123].objectives[3].have == nil)
receive(snapshot)
assert(#b.changes == 1 and b.changes[1] == sender.key)
assert(b.Sync:Status():find("1 received"))
a.Sync:SetRoster({sender, receiver})
a.Sync:Publish(log, true)
assert(#tick(a) == 0)
assert(a.Sync:Status():find("2 sent"))

-- Forever may return an empty normalized realm. The roster key can be
-- just "First Last", or end in a dash on older clients. The player's
-- own echo and same first name with another surname are never a match.
local localPlayer = {key = "Ari Moss", name = "Ari Moss", regional = true, online = true}
for _, peerKey in ipairs({"Ari Ash", "Ari Ash-"}) do
    local peer = {key = peerKey, name = "Ari Ash", qualified = "Ari Ash-Region", regional = true,
        guid = "1", online = true, unit = "party1"}
    local regional = client(localPlayer, peer)
    local function message(from, data)
        regional.Sync:Receive(prefix, data or "1?", "PARTY", from)
    end
    for _, bad in ipairs({"Ari", "Ari Moss", "Ari Moss-", "Ari Ash-Other", "Ari Ash-Region-Extra", "secret"}) do
        message(bad)
    end
    assert(regional.Sync:Status():find("0 received"))
    message("Ari Ash", snapshot)
    assert(state(regional, peer, "live", true)[1234].ready)
    message("Ari Ash-")
    message("Ari Ash-Region")
    regional.confirmed = "Ari Ash-RegionWithDifferentSpelling"
    message(regional.confirmed)
    assert(regional.Sync:Status():find("4 received"))
    regional.replacement = "reused"
    message("Ari Ash")
    message(regional.confirmed)
    assert(regional.Sync:Status():find("4 received"))
    regional.replacement = nil
    -- Name collisions block even a trusted source of qualified aliases.
    local collision = {key = "Ari Ash-Third", name = "Ari Ash", regional = true, online = true,
        qualified = peer.qualified, ambiguous = true}
    peer.ambiguous = true
    regional.Sync:SetRoster({localPlayer, peer, collision})
    message("Ari Ash")
    message(peer.qualified)
    message(regional.confirmed)
    assert(regional.Sync:Status():find("0 received"))
    regional.Sync:SetRoster({})
    assert(regional.Sync:Status() == "No party channel")
end

-- Changes within a tick coalesce and keep unaffected quest IDs intact.
log[123] = entry(1)
a.Sync:Publish(log, true)
log[123] = entry(2)
a.Sync:Publish(log, true)
local delta = tick(a)[1].msg
assert(delta:find(":3:1:1:", 1, true) and not delta:find("1234,", 1, true))
receive(delta)
local second = state(b, sender, "live", true)
assert(second[123].objectives[1].have == 2 and second[1234].ready)
assert(first[123].objectives[1].have == 0)
receive(snapshot)
assert(#b.changes == 2)

-- Lost updates never silently advance a partial view to "in sync".
log[123] = entry(3)
a.Sync:Publish(log, true)
tick(a)
log[123] = entry(4)
a.Sync:Publish(log, true)
receive(tick(a)[1].msg)
assert(state(b, sender, "stale") == second)
assert(tick(b)[1].msg == "1?")
a.Sync:Receive(prefix, "1?", "PARTY", receiver.key)
now = now + 8
receive(tick(a)[1].msg)
assert(state(b, sender, "live", true)[123].objectives[1].have == 4)
assert(a.Sync:Resync() and tick(a)[1].msg == "1?")

-- Out-of-order chunks stage privately. No half-log or duplicate notifications.
local many = {}
for i = 1, 80 do many[i] = entry(i % 7) end
a.Sync:Publish(many, false)
local chunks = {}
for i = 1, 20 do
    local packets = tick(a)
    if #packets == 0 then break end
    for _, packet in ipairs(packets) do chunks[#chunks + 1] = packet.msg end
end
assert(#chunks > 3)
local before = #b.changes
for i = #chunks, 2, -1 do receive(chunks[i]) end
receive(chunks[2])
assert(#b.changes == before and state(b, sender, "live", true)[123])
receive(chunks[1])
local partial = state(b, sender, "live")
assert(partial[1] and partial[80] and not partial[123] and #b.changes == before + 1)
a.Sync:Publish({}, true)
receive(tick(a)[1].msg)
assert(next(state(b, sender, "live", true)) == nil)

-- Truncation must not turn omitted IDs into an authoritative absence.
local oversized = {}
for i = 1, 101 do oversized[i] = {objectives = {}} end
a.Sync:Publish(oversized, true)
for i = 1, 3 do
    for _, packet in ipairs(tick(a)) do receive(packet.msg) end
end
local size = 0
for _ in pairs(state(b, sender, "live")) do size = size + 1 end
assert(size == 100)

-- Reject invalid bounds, duplicate IDs and malformed fields.
before = #b.changes
for _, payload in ipairs({"0,1", "1,0;1,1", "1,2", "1,0,", "1,00", "1,0,1..2",
    "1,0,1.1.123456789", "1,0,0.1.2", "1,0,1.-1.3", "1,0;;", "1,0,1.0.2|x",
    "1,0" .. string.rep(",1.1.1", 33), string.rep("0", 250)}) do
    receive("1:1797319000000:1:1:1:" .. payload)
end
receive("1:1797319000000:1:0:1:1,1")
receive("1:1797319000000:1:1:65:1,1")
assert(#b.changes == before)
receive("1:1797319000000:1:2:2:1,1")
now = now + 31
tick(b)
assert(state(b, sender, "stale"))
receive("1:1797319000001:1:1:1:1,1")
assert(state(b, sender, "live", true)[1].ready)
now = now + 131
tick(b)
assert(state(b, sender, "stale")[1].ready)
now = now + 110
tick(b)
assert(not state(b, sender, "stale"))
receive("2?")
assert(not state(b, sender, "incompatible"))

-- Reconnect, ambiguous unqualified names, roster changes and disband.
sender.online = false
b.Sync:SetRoster({receiver, sender})
receive(snapshot)
assert(not state(b, sender, "offline"))
sender.online, sender.ambiguous = true, true
b.Sync:SetRoster({receiver, sender, guest})
receive(snapshot, "Ari Ash")
assert(not state(b, sender, "waiting"))
receive(snapshot, guest.key)
assert(state(b, guest, "live", true)[1234])
b.Sync:SetRoster({receiver, sender})
assert(not state(b, guest, "waiting"))
b.Sync:SetRoster({})
assert(not b.Sync:Resync() and #tick(b) == 0)

-- A request only prompts a verified holder. The requester and recipient
-- each limit the whole peer interaction independently of the quest ID.
local asker, holder = client(sender, receiver), client(receiver, sender)
local function askPacket(msg, key)
    holder.Sync:Receive(prefix, msg, "PARTY", key or sender.key)
end
local function ask(id, expected)
    local ok, message = asker.Sync:Ask(id)
    assert(ok == expected and type(message) == "string" and #message > 0)
end
local ownLog, theirLog = {[11] = entry(1)}, {[11] = entry(2), [12] = entry(3), [13] = entry(4)}
asker.Sync:Publish(ownLog, true)
holder.Sync:Publish(theirLog, true)
ask(12, false)
askPacket("1:4:12")
assert(#holder.requests == 0)
tick(asker)
tick(holder)
local ownSnapshot, theirSnapshot = tick(asker)[1].msg, tick(holder)[1].msg
ask(12, false)
asker.Sync:Receive(prefix, theirSnapshot, "PARTY", receiver.key)
asker.Adapter = {TurnedIn = function(_, id) return id == 12 end}
ask(12, false)
asker.Adapter = nil
askPacket(ownSnapshot)
local attempts = holder.attempts
for _, msg in ipairs({"1:4:0", "1:4:0012", "1:4:12:13", "1:4:11", "1:4:999", "1:4:123456789",
    "1:4:-12", "1:4:12.0", "1:4:", "1:4:quest", "2:4:12"}) do askPacket(msg) end
askPacket("1:4:12", guest.key)
holder.Sync:Receive(prefix, "1:4:12", "WHISPER", sender.key)
holder.replacement = "another player"
askPacket("1:4:12")
holder.replacement = nil
assert(#holder.requests == 0)
for _, id in ipairs({0, 12.5, "12", "secret", 123456789, 11, 999}) do ask(id, false) end
asker.Sync:Publish(ownLog, false)
ask(12, false)
asker.Sync:Publish(ownLog, true)
asker.preview = true
ask(12, false)
asker.preview = false
ask(12, true)
local packet = asker.sent[#asker.sent]
assert(packet.prefix == prefix and packet.msg == "1:4:12" and packet.channel == "PARTY")
askPacket(packet.msg)
askPacket(packet.msg)
assert(#holder.requests == 1 and holder.requests[1].key == sender.key and holder.requests[1].id == 12)
assert(holder.attempts == attempts and #holder.changes == 1)
holder.Sync:SetRoster({receiver, sender, guest})
askPacket(ownSnapshot, guest.key)
askPacket(packet.msg, guest.key)
assert(#holder.requests == 2 and holder.requests[2].key == guest.key)
now = now + 9.9
ask(13, false)
askPacket("1:4:13")
assert(#holder.requests == 2)
now = now + 0.2
ask(13, true)
askPacket(asker.sent[#asker.sent].msg)
assert(#holder.requests == 3 and holder.requests[3].id == 13)

-- A partial snapshot cannot establish that the sender lacks the quest.
-- Stale data is rejected even before the next periodic expiry pass.
now = now + 11
askPacket("1:1797321000000:2:1:1:")
askPacket("1:4:12")
assert(#holder.requests == 3)
askPacket("1:1797321000001:1:1:1:")
holder.Sync:Publish({}, true)
askPacket("1:4:12")
holder.Sync:Publish(theirLog, true)
asker.throttle = true
ask(12, false)
asker.throttle = false
ask(12, false)
now = now + 131
askPacket("1:4:12")
ask(12, false)
assert(#holder.requests == 3 and holder.attempts == attempts)
asker.Sync:SetRoster({})
ask(12, false)

-- Two updated clients. A report covers only the intersection of one
-- character's completed flags with current quest IDs in the peer log.
do
    local friend, me = client(sender, receiver), client(receiver, sender)
    local checked = {}
    friend.settings = {shareTurnIns = true}
    friend.Adapter = {TurnedIn = function(_, id)
        checked[id] = true
        return id ~= 13
    end}
    local mine, theirs = {[11] = entry(0), [12] = entry(0), [13] = entry(0)}, {[12] = entry(6)}
    friend.Sync:Publish(theirs, true)
    me.Sync:Publish(mine, true)
    local function deliver(from, to, key)
        local list = tick(from)
        for _, packet in ipairs(list) do to.Sync:Receive(prefix, packet.msg, "PARTY", key) end
        return list
    end
    local function reports()
        local _, _, _, matches = me.Sync:Get(sender.key)
        return matches or {}
    end
    for i = 1, 2 do
        deliver(friend, me, sender.key)
        deliver(me, friend, receiver.key)
    end
    local msg = deliver(friend, me, sender.key)[1].msg
    assert(msg:match("^1:%d+:5:1:1:11$") and checked[11] and not checked[12] and checked[13])
    assert(reports()[11] and not reports()[12] and not reports()[13])
    assert(#tick(friend) == 0)
    theirs[12] = entry(3)
    friend.Sync:Publish(theirs, true)
    assert(deliver(friend, me, sender.key)[1].msg:find(":3:1:1:", 1, true))
    assert(state(me, sender, "live", true)[12].objectives[1].have == 3 and reports()[11])
    local rev = tonumber(msg:match("^1:(%d+):"))
    for _, bad in ipairs({"11,11", "11,", "013", "0", "123456789", "11;13", "11.13", "11,,13"}) do
        me.Sync:Receive(prefix, "1:" .. (rev+1) .. ":5:1:1:" .. bad, "PARTY", sender.key)
        assert(reports()[11] and not reports()[13])
    end
    friend.settings.shareTurnIns = false
    assert(deliver(friend, me, sender.key)[1].msg:match(":5:1:1:$") and not next(reports()))
    me.Sync:Receive(prefix, msg, "PARTY", sender.key)
    assert(not next(reports()), "old reports must not undo an opt-out")
    friend.settings.shareTurnIns = true
    for id = 100001, 100079 do mine[id] = {objectives = {}} end
    me.Sync:Publish(mine, true)
    for i = 1, 4 do deliver(me, friend, receiver.key) end
    local packets = {}
    for i = 1, 4 do
        for _, packet in ipairs(tick(friend)) do
            if packet.msg:match("^1:%d+:5:") then packets[#packets+1] = packet.msg end
        end
    end
    assert(#packets >= 3)
    for i = #packets, 2, -1 do me.Sync:Receive(prefix, packets[i], "PARTY", sender.key) end
    assert(not next(reports()))
    me.Sync:Receive(prefix, packets[1], "PARTY", sender.key)
    assert(reports()[11] and reports()[100079] and not reports()[13])
    -- A later active quest wins, and stale reports cannot survive a gap.
    theirs[11] = entry(2)
    friend.Sync:Publish(theirs, true)
    deliver(friend, me, sender.key)
    assert(not reports()[11] and reports()[100079])
    now = now + 131
    tick(me)
    assert(not next(reports()))
    me.Sync:SetRoster({})
    assert(not next(reports()))
end

-- The chat API can fail, throttle or lose the party between roster updates.
local denied = client(sender, receiver, 3)
denied.Sync:Publish(log, true)
assert(#tick(denied) == 0 and denied.Sync:Status() == "Sync unavailable")
local broken = client(sender, receiver)
broken.crash = true
tick(broken)
assert(broken.Sync:Status():find("1 failed %(API error%)") and not broken.Sync:Status():find("sensitive"))
instance = true
local c = client(sender, receiver, 1)
c.Sync:Publish(log, true)
assert(tick(c)[1].channel == "INSTANCE_CHAT")
c.throttle = true
assert(#tick(c) == 0)
assert(c.Sync:Status():find("INSTANCE_CHAT") and c.Sync:Status():find("1 failed %(AddonMessageThrottle%)"))
c.throttle = false
assert(#tick(c) == 0 and c.attempts == 2)
now = now + 5
assert(tick(c)[1].msg:find(":1:1:1:", 1, true))
now = now + 61
assert(tick(c)[1].msg:find(":1:1:1:", 1, true))
c.preview = true
c.Sync:Resync()
assert(#tick(c) == 0)
c.preview = false
raid = true
c.Sync:Resync()
assert(#tick(c) == 0)
grouped, raid = false, false
assert(#tick(c) == 0)
print("sync tests passed")
