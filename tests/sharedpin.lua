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
    me.pin, me.units, me.members = nil, {player = me.guid}, {}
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
    me.pin = me.Sync:ResolvePin()
    return me.pin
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

local function click(me, id)
    me.pin = id
    assert(me.Sync:SetPin(id))
    assert(refresh(me) == id)
end

local a, b, c = client("Ari", 11), client("Bo", 22), client("Chen", 33)
roster(a, b)
roster(b, a)
local function raw(id) return "1:6:" .. ((epoch + math.floor(now)) * 1000 + 1) .. ":" .. id end
receive(b, a, raw(22))
assert(not refresh(b) and b.refreshed == 0) -- not yet live
assert(tick(a) == "1?" and tick(b) == "1?")
receive(a, b, tick(b))
receive(b, a, tick(a))
assert(not refresh(a) and not refresh(b))
assert(not a.Sync:SetPin(0) and not a.Sync:SetPin(99) and not a.Sync:SetPin("secret"))

-- A pins B's quest. The packet never carries names or objective text.
click(a, 22)
local first = tick(a)
assert(first == raw(22) and a.Sync:PinOwner(22) == a.key)
receive(b, a, first)
assert(b.refreshed == 1 and refresh(b) == 22 and b.Sync:PinOwner(22) == a.key)
assert(not b.Sync:PinOwner(11))
receive(b, a, first)
assert(b.refreshed == 1 and not tick(b)) -- duplicate, no echo
click(b, nil)
local clear = tick(b)
assert(clear:match("^1:6:%d+:0$"))
receive(a, b, clear)
receive(b, a, first)
assert(not refresh(a) and not refresh(b) and not tick(a))

-- Simultaneous choices converge by author identity, not by party slot.
now = now + 2
click(a, 11)
click(b, 22)
local left, right = tick(a), tick(b)
assert(left == raw(11) and right == raw(22))
receive(a, b, right)
receive(b, a, left)
receive(a, b, clear)
assert(refresh(a) == 22 and refresh(b) == 22 and a.Sync:PinOwner(22) == b.key)
now = now + 1
click(a, 22)
local last = tick(a)
local before = b.refreshed
receive(b, c, last)
receive(b, a, last, "INSTANCE_CHAT")
b.replaced = "Different"
receive(b, a, last)
b.replaced = nil
for _, message in ipairs({"secret", "1:6:0:11", "1:6:99999999999999:11", raw(123456789),
        raw("000"), raw("-1"), raw("11:1"), raw(999)}) do
    receive(b, a, message)
end
assert(b.refreshed == before and refresh(b) == 22 and b.Sync:PinOwner(22) == b.key)
receive(b, a, last)
assert(refresh(b) == 22 and b.Sync:PinOwner(22) == a.key)

-- C sees A's choice before it sees the only holder, B. B keeps the pin
-- through C's join but does not rebroadcast another player's choice.
now = now + 2
roster(a, c, b)
roster(b, c, a)
roster(c, a, b)
assert(refresh(a) == 22 and refresh(b) == 22)
assert(tick(a) == "1?" and tick(b) == "1?" and tick(c) == "1?")
local logA, repeated = tick(a)
local logB, echo = tick(b)
local logC = tick(c)
assert(repeated == last and not echo)
receive(c, a, logA)
receive(c, a, repeated)
assert(not refresh(c))
receive(c, b, logB)
assert(refresh(c) == 22 and c.Sync:PinOwner(22) == a.key and not tick(c))
receive(a, c, logC)
receive(b, c, logC)
assert(refresh(a) == 22 and refresh(b) == 22)

-- Opt-out and preview neither send nor accept. Re-enable and resync from
-- the author, who publishes exactly the old revision with the full log.
c.settings.syncPin, c.pin = false, 33
c.Sync:ResetPin()
receive(c, a, last)
assert(not c.Sync:SetPin(33) and refresh(c) == 33 and not c.Sync:PinOwner(33) and not tick(c))
c.settings.syncPin, c.pin, c.preview = true, nil, true
receive(c, a, last)
assert(not c.Sync:SetPin(33) and not refresh(c))
c.preview = false
now = now + 9
assert(c.Sync:Resync())
receive(a, c, tick(c))
logA, repeated = tick(a)
assert(repeated == last)
receive(c, a, logA)
receive(c, a, repeated)
assert(refresh(c) == 22)
-- A throttled send retries without exceeding the normal packet budget.
now = now + 1
click(a, 11)
a.throttle = true
local attempted = assert(tick(a))
a.throttle = nil
now = now + 1
assert(not tick(a))
now = now + 4
assert(tick(a) == attempted)
receive(b, a, attempted)
receive(c, a, attempted)
assert(refresh(b) == 11 and refresh(c) == 11)

-- A completed or abandoned goal disappears when the last holder loses
-- it. Reacceptance does not revive an old choice.
a.log = {}
a.Sync:Publish(a.log, true)
assert(not refresh(a))
logA = tick(a)
receive(b, a, logA)
receive(c, a, logA)
assert(not refresh(b) and not refresh(c))
a.log = {[11] = {objectives = {}}}
a.Sync:Publish(a.log, true)
receive(b, a, tick(a))
receive(b, a, attempted)
assert(not refresh(a) and not refresh(b))

now = now + 2
click(a, 22)
receive(b, a, tick(a))
assert(refresh(b) == 22)
roster(b, c) -- author left
assert(not refresh(b) and not b.Sync:PinOwner(22))
roster(a) -- disband, then form a new group with the same people
assert(not a.Sync:SetPin(11))
roster(a, b)
assert(not refresh(a) and tick(a) == "1?")
logA, repeated = tick(a)
assert(logA and not repeated)

-- A formerly verified sender loses authority when their data goes stale.
roster(b, a)
receive(b, a, logA)
refresh(b)
now = now + 2
click(a, 11)
receive(b, a, tick(a))
assert(refresh(b) == 11)
now = now + 131
tick(b)
receive(b, a, raw(22))
assert(not refresh(b) and not b.Sync:PinOwner(11))

-- A fresh choice made during a long log transfer waits for an available
-- slot. Only the latest click is published after the completed snapshot.
local x, y = client("X", 52), client("Y", 90)
for id = 1, 70 do x.log[id] = {objectives = {{kind = "item", have = 3, need = 9}}} end
roster(x, y)
roster(y, x)
refresh(x)
refresh(y)
assert(tick(x) == "1?" and tick(y) == "1?")
local messageCount, published = 0
for i = 1, 12 do
    now = now + .5
    if i == 2 then
        click(x, 52)
        click(x, nil)
        click(x, 51)
    end
    for _, msg in ipairs({tick(x)}) do
        messageCount = messageCount + 1
        if msg:match("^1:6:%d+:%d+$") then
            assert(not published and msg:match(":51$"))
            published = msg
        end
        receive(y, x, msg)
    end
    refresh(y)
end
assert(messageCount > 3 and published and y.pin == 51 and y.Sync:PinOwner(51) == x.key)
-- Updating unrelated quest counts doesn't renew an opted-out author's
-- old priority. The independent pin lease must also be renewed.
x.Sync:ResetPin()
x.settings.syncPin = false
for i = 1, 2 do
    now = now + 66
    receive(y, x, "1:" .. ((epoch + 200 + i) * 1000) .. ":1:1:1:51,0,1.3.9")
    tick(y)
    refresh(y)
end
assert(not y.pin and not y.Sync:PinOwner(51) and y.members[2].status == "live")
print("Shared priority pin ownership, arbitration, resync, opt-out and stale cleanup passed")
