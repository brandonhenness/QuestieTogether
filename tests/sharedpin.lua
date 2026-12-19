-- Independent clients. Deliver the pin, quest snapshots and roster changes
-- in different orders, including a quest only a third teammate has.
local now, epoch = 10, 1800000000
local function client(name, id)
    local ns = {key = name .. "-Realm", guid = "Player-" .. name, log = {[id] = {objectives = {}}},
        active = true, settings = {syncPin = true}, refreshed = 0, sent = {}}
    local env = setmetatable({
        GetTime = function() return now end,
        GetServerTime = function() return epoch + math.floor(now) end,
        IsInGroup = function() return true end,
        IsInRaid = function() return ns.raid end,
        UnitGUID = function(unit) return ns.replaced or ns.units[unit] end,
        issecretvalue = function(v) return v == "secret" end,
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function() return true end,
            SendAddonMessage = function(prefix, message, channel)
                assert(prefix == "QTogether1" and channel == "PARTY")
                ns.sent[#ns.sent + 1] = message
                if ns.throttle then return 3 end
                return 0
            end,
        },
    }, {__index = _G})
    function ns:PeerChanged() end
    function ns:RequestRefresh(scan) assert(not scan); self.refreshed = self.refreshed + 1 end
    setfenv(assert(loadfile("Sync.lua")), env)("QuestieTogether", ns)
    assert(ns.Sync:Start())
    return ns
end

local function roster(me, ...)
    me.pins, me.units, me.members = {}, {player = me.guid}, {}
    for i, other in ipairs({me, ...}) do
        local unit = i == 1 and "player" or "party" .. (i - 1)
        me.units[unit] = other.guid
        me.members[i] = {key = other.key, guid = other.guid, unit = unit, online = true}
    end
    me.Sync:SetRoster(me.members)
    me.Sync:Publish(me.log, true)
end

local function refresh(me)
    for i, m in ipairs(me.members) do
        if i == 1 then m.quests, m.status, m.complete = me.log, "live", true
        else m.quests, m.status, m.complete = me.Sync:Get(m.key) end
    end
    me.pins = me.Sync:ResolvePins()
    return me.pins
end

local function tick(me)
    me.sent = {}
    me.Sync:Tick()
    assert(#me.sent <= 2)
    for _, msg in ipairs(me.sent) do assert(#msg <= 240 and msg:match("^[%d%.,;:%?%-]+$")) end
    return unpack(me.sent)
end

local function receive(me, other, message, channel)
    me.Sync:Receive("QTogether1", message, channel or "PARTY", other.key)
end

local function click(me, id, on)
    assert(me.Sync:SetPin(id, on))
    assert((refresh(me)[id] == true) == on)
end

local function expect(me, ...)
    local expected = {}
    for _, id in ipairs({...}) do expected[id] = true end
    local pins = refresh(me)
    for id in pairs(expected) do assert(pins[id] == true, me.key .. " missing " .. id) end
    for id in pairs(pins) do assert(expected[id], me.key .. " unexpected " .. id) end
end

local function stamp() return (epoch + math.floor(now)) * 1000 + 1 end
local function legacy(value, rev) return "1:6:" .. (rev or stamp()) .. ":" .. value end
local function header(log) return "1:7:" .. assert(log:match("^1:(%d+):")) .. ":" end
local function initial(me)
    assert(tick(me) == "1?")
    return assert(tick(me))
end

local a, b, c = client("Ari", 11), client("Bo", 22), client("Chen", 33)
roster(a, b)
roster(b, a)
local logA, logB = initial(a), initial(b)
receive(b, a, legacy(22))
receive(b, a, header(logA) .. stamp() .. ",22,1")
expect(b) -- A must have a live log in this session
assert(b.refreshed == 0)
receive(a, b, logB)
receive(b, a, logA)
expect(a)
expect(b)
assert(not a.Sync:SetPin(0, true) and not a.Sync:SetPin(99, true) and not a.Sync:SetPin("secret", true))
assert(not a.Sync:SetPin(11, nil) and not a.Sync:SetPin(11, "secret"))

-- Simultaneous choices of different quests survive. Both players pinned
-- someone else's quest. The legacy copy may arrive first or last.
click(a, 22, true)
click(b, 11, true)
local left, leftOld = tick(a)
local right, rightOld = tick(b)
assert(left == header(logA) .. stamp() .. ",22,1" and leftOld == legacy(22))
assert(right == header(logB) .. stamp() .. ",11,1" and rightOld == legacy(11))
receive(a, b, right)
receive(a, b, rightOld)
receive(b, a, leftOld)
receive(b, a, left)
for _, me in ipairs({a, b}) do
    expect(me, 11, 22)
    assert(me.Sync:PinOwner(22) == a.key and me.Sync:PinOwner(11) == b.key)
    assert(me.refreshed == 1 and not tick(me))
end
receive(b, a, left)
assert(b.refreshed == 1) -- duplicates renew only, no echo

-- One player unpins the other's quest. A delayed old "on" and the
-- compatibility clear must not remove or revive unrelated choices.
now = now + 1
click(b, 22, false)
local clear, clearOld = tick(b)
assert(clear == header(logB) .. stamp() .. ",22,0" and clearOld == legacy(0))
receive(a, b, clearOld)
expect(a, 11, 22)
receive(a, b, clear)
receive(b, a, left)
receive(a, b, rightOld)
expect(a, 11)
expect(b, 11)
assert(not a.Sync:PinOwner(22) and a.Sync:PinOwner(11) == b.key and not tick(a))

-- Same-quest simultaneous changes converge by author GUID. A later click
-- overrides that result even within the same second.
now = now + 1
click(a, 22, false)
click(b, 22, true)
left, right = tick(a), tick(b)
receive(b, a, left)
receive(a, b, right)
expect(a, 11, 22)
expect(b, 11, 22)
assert(a.Sync:PinOwner(22) == b.key)
click(a, 22, false)
now = now + 1
local last, oldClear = tick(a)
assert(last:match(",22,0$") and oldClear:match(":0$"))
local before = b.refreshed
receive(b, c, last)
receive(b, a, last, "INSTANCE_CHAT")
b.replaced = "Different"
receive(b, a, last)
b.replaced = nil
local prefix = header(logA)
local good = stamp() .. ",22,0"
for _, message in ipairs({"secret", "1:7:1:" .. good, "1:7:99999999999999:" .. good, prefix .. "0,22,0",
        prefix .. "99999999999999,22,0", prefix .. stamp() .. ",123456789,1",
        prefix .. stamp() .. ",022,0", prefix .. stamp() .. ",0,0", prefix .. stamp() .. ",22,2",
        prefix .. good .. ";", prefix .. good .. ";bogus", prefix .. good .. ";" .. good,
        prefix .. stamp() .. ",999,1", prefix .. string.rep(good .. ";", 20) .. good}) do
    receive(b, a, message)
end
assert(b.refreshed == before)
expect(b, 11, 22)
receive(b, a, last)
expect(b, 11)
assert(b.Sync:PinOwner(11) == b.key)

-- Coalesce rapid toggles per ID, not per sender. A newer packet for 11
-- cannot cause the late arrival for 22 to be dropped.
now = now + 2
click(a, 22, true)
click(a, 11, false)
click(a, 11, true)
local both, oldBoth = tick(a)
assert(both:match(",11,1;%d+,22,1$") and oldBoth:match(":11$"))
now = now + 1
click(a, 11, false)
local nextOne = tick(a)
receive(b, a, nextOne)
receive(b, a, both)
expect(a, 22)
expect(b, 22)
now = now + 1
click(a, 11, true)
receive(b, a, (tick(a)))
expect(b, 11, 22)

-- A late joiner receives A's choices before B's quest log. The second
-- pin is pending until its sole holder appears. Hover is read-only.
now = now + 2
roster(a, c, b)
roster(b, c, a)
roster(c, a, b)
expect(a, 11, 22)
expect(b, 11, 22)
local replay, echo
logA, replay = initial(a)
logB, echo = initial(b)
local logC = initial(c)
assert(replay:match(",11,1") and replay:match(",22,1") and not echo)
receive(c, a, logA)
expect(c)
receive(c, a, replay)
expect(c, 11)
receive(c, b, logB)
assert(not c.Sync:PinOwner(22))
expect(c, 11, 22)
assert(c.Sync:PinOwner(22) == a.key and not c.Sync:PinOwner("secret") and not tick(c))
receive(a, c, logC)
receive(b, c, logC)
expect(a, 11, 22)
expect(b, 11, 22)
assert(tick(a):match("^1:6:%d+:11$")) -- deferred mirror after a full tick

-- Opt-out and preview neither send nor accept. A normal resync replays
-- the original choice revisions against a fresh quest-log revision.
c.settings.syncPin, c.pins = false, {[33] = true}
c.Sync:ResetPin()
receive(c, a, replay)
assert(not c.Sync:SetPin(33, true) and not c.Sync:PinOwner(33) and not tick(c))
expect(c, 33)
c.settings.syncPin, c.pins, c.preview = true, {}, true
receive(c, a, replay)
assert(not c.Sync:SetPin(33, true))
expect(c)
c.preview = false
now = now + 9
assert(c.Sync:Resync())
receive(a, c, tick(c))
local logAgain, repeatPins = tick(a)
assert(repeatPins:find(header(logAgain), 1, true) == 1)
for record in replay:sub(#header(logA) + 1):gmatch("[^;]+") do assert(repeatPins:find(record, 1, true)) end
receive(c, a, logAgain)
receive(c, a, repeatPins)
expect(c, 11, 22)

-- A throttled send retries without exceeding the normal packet budget.
now = now + 1
click(a, 33, true)
a.throttle = true
local attempted = assert(tick(a))
a.throttle = nil
now = now + 1
assert(not tick(a))
now = now + 4
assert(tick(a) == attempted)
receive(b, a, logAgain)
receive(b, a, attempted)
receive(c, a, attempted)
expect(b, 11, 22, 33)
expect(c, 11, 22, 33)

-- A completed or abandoned goal disappears independently. Reacceptance
-- must not revive the old choice, even if a delayed copy arrives.
a.log = {}
a.Sync:Publish(a.log, true)
expect(a, 22, 33)
logA = tick(a)
receive(b, a, logA)
receive(c, a, logA)
expect(b, 22, 33)
expect(c, 22, 33)
a.log = {[11] = {objectives = {}}}
a.Sync:Publish(a.log, true)
receive(b, a, (tick(a)))
receive(b, a, repeatPins)
expect(a, 22, 33)
expect(b, 22, 33)

-- Departure retires just that author's pins. Disband resets the session
-- even if the same players immediately re-form the party.
now = now + 2
click(b, 11, true)
roster(b, c)
expect(b)
assert(not b.Sync:PinOwner(22))
roster(a)
assert(not a.Sync:SetPin(11, true))
roster(a, b)
expect(a)
local repeated
logA, repeated = initial(a)
assert(logA and not repeated)
roster(b)
roster(b, a)
receive(b, a, logA)
receive(b, a, replay)
expect(b)

-- Legacy single-slot moves and zero only affect this legacy author.
-- Delayed clears cannot unpin another player's winning action.
local d, e = client("Dana", 44), client("Era", 55)
roster(d, e)
roster(e, d)
local logD, logE = initial(d), initial(e)
receive(d, e, logE)
expect(d)
click(d, 44, true)
receive(d, e, legacy(0))
expect(d, 44)
now = now + 1
local early = legacy(55)
receive(d, e, early)
expect(d, 44, 55)
assert(d.Sync:PinOwner(55) == e.key)
now = now + 1
receive(d, e, legacy(0))
receive(d, e, early)
expect(d, 44)
now = now + 1
receive(d, e, legacy(55))
click(d, 55, true)
now = now + 1
receive(d, e, legacy(0))
expect(d, 44, 55)
assert(d.Sync:PinOwner(55) == d.key)
now = now + 1
receive(d, e, legacy(44))
now = now + 1
receive(d, e, legacy(55))
expect(d, 55)
assert(d.Sync:PinOwner(55) == e.key)
-- Once this sender uses mode 7, their compatibility frames cannot erase
-- or recreate an independent pin even if delayed and carrying a newer stamp.
receive(d, e, header(logE) .. stamp() .. ",55,1")
receive(d, e, legacy(0, stamp() + 1))
receive(d, e, legacy(44, stamp() + 2))
expect(d, 55)

-- Even several mirrors overtaking their mode 7 counterparts may only
-- temporarily look like a Beta 11 slot move. Recover both original pins.
local h, j = client("Hazel", 88), client("Jay", 99)
roster(h, j)
roster(j, h)
local logJ = initial(j)
receive(h, j, logJ)
expect(h)
receive(h, j, legacy(88))
receive(h, j, legacy(99, stamp() + 1))
receive(h, j, legacy(0, stamp() + 2))
expect(h)
receive(h, j, header(logJ) .. stamp() .. ",88,1")
receive(h, j, header(logJ) .. (stamp() + 1) .. ",99,1")
expect(h, 88, 99)
receive(h, j, header(logJ) .. (stamp() + 2) .. ",88,0")
expect(h, 99)
-- The other author leaves. Our own choice remains through a normal
-- party change, and an unrelated replacement cannot keep their pin.
click(h, 88, true)
roster(h, j, d)
expect(h, 88, 99)
roster(h, d)
expect(h, 88)

-- Lease expiry is independent of unrelated pins and quest snapshots.
local f, g = client("Fox", 66), client("Gale", 77)
roster(f, g)
roster(g, f)
local logF, logG = initial(f), initial(g)
receive(f, g, logG)
expect(f)
local first = stamp() .. ",66,1"
local second = (stamp() + 1) .. ",77,1"
receive(f, g, header(logG) .. first .. ";" .. second)
expect(f, 66, 77)
for i = 1, 2 do
    now = now + 66
    local heartbeat = "1:" .. stamp() .. ":1:1:1:77,0"
    receive(f, g, heartbeat)
    receive(f, g, header(heartbeat) .. second)
    tick(f)
end
expect(f, 77)
assert(not f.Sync:PinOwner(66) and f.Sync:PinOwner(77) == g.key)
now = now + 131
tick(f)
receive(f, g, header(logG) .. first)
expect(f)

-- A long transfer with 70 pins has multiple packets. Only the latest
-- choice for each quest is delivered, all within the per-tick budget.
local x, y = client("X", 52), client("Y", 90)
for id = 1, 70 do x.log[id] = {objectives = {{kind = "item", have = 3, need = 9}}} end
roster(x, y)
roster(y, x)
expect(x)
expect(y)
assert(tick(x) == "1?" and tick(y) == "1?")
local packetCount, mirrors, expected = 0, 0, {}
for i = 1, 24 do
    now = now + .5
    if i == 2 then
        for id = 1, 70 do
            click(x, id, true)
            if id ~= 52 then expected[#expected + 1] = id end
        end
        click(x, 52, false)
    end
    for _, msg in ipairs({tick(x)}) do
        if msg:match("^1:7:") then
            packetCount = packetCount + 1
            assert(not msg:match(",52,1"))
        elseif msg:match("^1:6:") then
            mirrors = mirrors + 1
            assert(msg:match(":0$"))
        end
        receive(y, x, msg)
    end
    refresh(y)
end
assert(packetCount > 1 and mirrors == 1)
expect(y, unpack(expected))

-- Pending third-party pins are independent too. A clear may precede the
-- matching pin, and an unconfirmed ID is dropped after thirty seconds.
local u, v, w = client("Uma", 3), client("Vik", 4), client("Wren", 5)
w.log[6], w.log[7] = {objectives = {}}, {objectives = {}}
roster(u, v, w)
roster(v, u, w)
roster(w, u, v)
local logV, logW = initial(v), initial(w)
receive(u, v, logV)
expect(u)
receive(u, v, header(logV) .. stamp() .. ",5,1")
now = now + 31
receive(u, v, header(logV) .. (stamp() + 1) .. ",6,0")
receive(u, v, header(logV) .. stamp() .. ",6,1;" .. (stamp() + 2) .. ",7,1")
receive(u, w, logW)
expect(u, 7)
assert(u.Sync:PinOwner(7) == v.key)

-- Long-running sessions recycle retired history without displacing a
-- currently held pin. Exercise more than two whole parties' worth of IDs.
click(u, 3, true)
for id = 100, 1210 do
    u.log[id] = {objectives = {}}
    assert(u.Sync:SetPin(id, true))
    u.log[id] = nil
    refresh(u)
end
expect(u, 3, 7)
click(u, 4, true)
expect(u, 3, 4, 7)

-- Quest revisions 6 and 7 and their turn-in reports share prefixes with
-- pin messages. Neither dispatcher may steal the other's packets.
roster(u)
roster(u, v)
receive(u, v, "1:6:1:1:1:4,0")
receive(u, v, "1:6:5:1:1:3")
local quests, status, complete, turnedIn = u.Sync:Get(v.key)
assert(status == "live" and complete and quests[4] and turnedIn[3])
receive(u, v, "1:7:3:1:1:4,1")
receive(u, v, "1:7:5:1:1:")
quests, status, complete, turnedIn = u.Sync:Get(v.key)
assert(quests[4].ready and not turnedIn)
print("Independent party pin arbitration, recovery, compatibility and expiry passed")
