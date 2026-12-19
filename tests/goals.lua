-- Standalone Lua 5.1 fixtures for the party model and local notifications.
local now, toasts = 0, {}
local ns = {settings = {toasts = true}}
local env = setmetatable({GetTime = function() return now end}, {__index = _G})
for _, name in ipairs({"Goals.lua", "Alerts.lua"}) do
    setfenv(assert(loadfile(name)), env)("QuestieTogether", ns)
end
function ns:Toast(card)
    toasts[#toasts + 1] = card
end

local adapter = {parents = {}}
function adapter:Parents(id) return self.parents[id] or {} end
function adapter:Title(id) return "Quest " .. id end

local function quest(...)
    local objectives, ready = {...}, false
    if #objectives > 0 then
        ready = true
        for _, o in ipairs(objectives) do
            if not o.done then ready = false end
        end
    end
    return {objectives = objectives, ready = ready}
end

local function meat(n)
    return {kind = "item", label = "Bear meat", have = n, need = 6, done = n and n >= 6 or false}
end

local function chickens(n)
    return {kind = "monster", label = "Chickens", have = n, need = 5, done = n >= 5}
end

local function party(...)
    local members = {}
    for i, log in ipairs({...}) do
        local name = ({"Me", "Kai", "Mira"})[i]
        members[i] = {
            name = name, key = name .. "-Realm", unit = i == 1 and "player" or "party" .. (i - 1),
            quests = log, status = "live", complete = true,
        }
    end
    return members
end

local function build(members, mode, pins)
    return ns.Goals.Build(members, adapter, mode or "catchup", pins)
end

local function progress(objective, a, b, c)
    local members = party({[10] = quest(objective(a))}, {[10] = quest(objective(b))})
    if c then members[3] = party({}, {}, {[10] = quest(objective(c))})[3] end
    return members
end

local function row(members)
    local _, byID = build(members)
    return byID[10]
end

-- A new party has no in-memory chain or history. A character flag is
-- enough to explain why only a friend needs the quest. Their counts stand alone.
do
    function adapter:TurnedIn(id) return id == 10 end
    local old = row(party({}, {[10] = quest(meat(2))}))
    assert(old.turnedIn and old.players[1].turnedIn and old.players[1].state == "Already turned in")
    assert(not old.mine and not old.shared and old.holders == 1 and old.main.count == "2/6")
    assert(not row(party({[10] = quest(meat(1))}, {})).turnedIn)
    adapter.TurnedIn = nil
end

-- Individual items contribute up to each holder's own requirement.
local members = progress(meat, 6, 4, 2)
local r = row(members)
assert(r.holders == 3 and r.all and r.finished == 1 and not r.ready)
assert(r.main.count == "12/18" and r.main.finished == 1)
assert(r.main.values["Kai-Realm"].text == "4/6" and r.main.values["Mira-Realm"].text == "2/6")
assert(row(progress(meat, 9, 4, 2)).main.count == "12/18")
assert(row(progress(meat, 6, 6, 6)).ready)
members[3].quests = {}
r = row(members)
assert(r.holders == 2 and r.main.count == "10/12" and not r.all and not r.partial)
assert(r.players[3].state == "Not in log")
members[3].complete = false
r = row(members)
assert(r.partial and r.players[3].state == "Unknown")

-- Shared kill credit uses the lowest observed count. Keep personal 5/5.
assert(row(progress(chickens, 3, 3, 3)).main.count == "3/5")
members = progress(chickens, 5, 5, 3)
r = row(members)
assert(r.main.count == "3/5" and r.main.finished == 2 and not r.ready)
assert(r.main.laggard == "Mira" and r.main.remaining == 2)
assert(r.summary:find("2/3 done", 1, true) and r.summary:find("Mira needs 2", 1, true))
assert(r.main.values["Me-Realm"].text == "5/5" and members[1].quests[10].objectives[1].have == 5)
assert(row(progress(chickens, 5, 5, 5)).main.complete)
local hidden = {ready = true, objectives = {}}
local late = row(party({[10] = hidden}, {[10] = hidden}, {[10] = quest(chickens(3))}))
assert(late.main.incomplete and not late.main.count and late.missedCredit)
assert(late.summary:find("2/3 ready", 1, true) and late.summary:find("Mira needs 2", 1, true))
local alone = row(party({}, {}, {[10] = quest(chickens(3))}))
assert(not alone.mine and alone.summary:find("Mira needs 2", 1, true))
members[3].ambiguous = true
assert(row(members).main.laggard == "Mira-Realm")

-- Each objective is independent. Missed kill credit remains visible beside
-- the tracker even when the collection goal is also incomplete.
members = party({[10] = quest(meat(6), chickens(5))},
    {[10] = quest(meat(4), chickens(5))}, {[10] = quest(meat(2), chickens(3))})
r = row(members)
assert(r.main == r.objectives[2] and r.main.count == "3/5")
assert(r.objectives[1].count == "12/18" and r.objectives[2].remaining == 2)
members[3].quests[10] = quest(meat(2), chickens(5))
assert(row(members).main.count == "12/18")
members[3].quests[10] = quest(meat(nil))
r = row(members)
assert(r.objectives[1].incomplete and not r.objectives[1].count)
assert(r.objectives[2].incomplete and r.objectives[2].values["Mira-Realm"].text == "?")
members[3].quests[10] = quest(chickens(2))
assert(row(members).objectives[1].incomplete)
members[3].quests[10] = quest(meat(2))
members[3].quests[10].objectives[1].need = 8
assert(not row(members).objectives[1].count)
r = row(party({[10] = quest({kind = "other", done = true})},
    {[10] = quest({kind = "other", done = false})}))
assert(r.main.finished == 1 and not r.main.count and r.main.values["Me-Realm"].text == "Done")

-- Missing evidence never describes an absent quest. Last-known offline
-- and stale progress must not inflate the current total.
members = progress(meat, 6, 4, 2)
for status, state in pairs({waiting = "Waiting", offline = "Offline", stale = "Stale",
        incompatible = "Incompatible"}) do
    members[3].status = status
    r = row(members)
    assert(r.partial and not r.all and r.main.count == "10/12" and r.players[3].state == state)
end
members[3].status = "questie"
r = row(members)
assert(r.partial and not r.all and r.main.count == "12/18" and r.players[3].state == "Reported")
members[1].quests = {}
r = row(members)
assert(not r.mine and r.shared and r.main.count == "6/12")
assert(#build(party({}, {})) == 0)

-- A verified prerequisite chain 101 -> 102 -> 103 competes with a quest
-- everyone holds. Keep IDs distinct even if the localized titles match.
members = party({[103] = quest(), [200] = quest()}, {[103] = quest(), [200] = quest()},
    {[101] = quest(), [200] = quest()})
members[1].quests[103].title = "The hunt"
members[3].quests[101].title = "The hunt"
adapter.parents = {[103] = {102}, [102] = {101}}
local rows, byID = build(members)
assert(#rows == 3 and rows[1].id == 101 and rows[1].catchup == "Mira")
assert(rows[1].nextID == 103 and byID[103].holders == 2 and not byID[101].mine)
assert(rows[1].explanation == "Mira needs this step before The hunt (103).")
local chain = rows[1].chain
assert(chain.index == 3 and chain.ahead == "you" and #chain.steps == 2)
assert(chain.steps[1].id == 101 and chain.steps[1].showID and chain.steps[2].id == 102)
assert(rows[1].players[1].pastStep and rows[1].players[2].pastStep and not rows[1].players[3].pastStep)
assert(rows[1].holders == 1 and rows[1].finished == 0)
local _, shared = build(members, "shared", 200)
assert(shared[101].players[1].pastStep and shared[101].players[2].pastStep)
members[2].quests[101] = quest(meat(1))
local _, active = build(members)
assert(active[101].players[1].pastStep and not active[101].players[2].pastStep)
members[2].quests[101] = nil
assert(build(members, "shared")[1].id == 200)
assert(build(members, "catchup", 103)[1].id == 103)
assert(build(members, "shared", 101)[1].rank == 0)
assert(build(members, "shared", 999)[1].id == 200)
-- Pinned goals keep the selected mode's order, even when a higher-ranked
-- unpinned quest belongs to everyone. Unknown IDs never create a quest.
do
    local pins = {[103] = true, [101] = true, [999] = true, [200] = false}
    local list, map = build(members, "catchup", pins)
    assert(#list == 3 and list[1] == map[101] and list[2] == map[103] and list[3] == map[200])
    assert(map[101].rank == 0 and map[103].rank == 0 and map[200].rank == 2)
    assert(map[101].reason == "Pinned" and map[103].reason == "Pinned" and map[101].chain)
    list = build(members, "shared", pins)
    assert(list[1].id == 103 and list[2].id == 101 and list[3].id == 200)
    pins[103] = nil
    list = build(members, "shared", pins)
    assert(list[1].id == 101 and list[2].id == 200 and list[3].id == 103)
    assert(build(members, "shared", {})[1].id == 200)
    local tied = party({[77] = quest(), [33] = quest(), [11] = quest()}, {})
    list = build(tied, "shared", {[77] = true, [33] = true})
    assert(list[1].id == 33 and list[2].id == 77 and list[3].id == 11)
end
members[3].status = "questie"
assert(build(members)[1].id == 200)
members[3].status = "live"
adapter.parents[101] = {103}
rows, byID = build(members)
assert(rows[1].id == 200 and not byID[101].catchup and not byID[103].catchup)
assert(not byID[101].chain and not byID[103].chain)
assert(not byID[101].players[1].pastStep and not byID[101].players[2].pastStep)
-- The two Missing Shipment IDs must work even with an intervening quest
-- and an unrelated party member listed before the player on Stolen Booty.
adapter.parents = {[888] = {892}, [892] = {890}, [890] = {887}}
for _, id in ipairs({890, 892}) do
    members = party({[id] = quest()}, {}, {[888] = quest()})
    members[1].quests[id].title = "The Missing Shipment"
    members[3].quests[888].title = "Stolen Booty"
    rows, byID = build(members)
    assert(rows[1].id == id and rows[1].reason == "Required for Stolen Booty")
    assert(rows[1].explanation == "You need this step to join Mira on Stolen Booty.")
    local steps = rows[1].chain.steps
    assert(#steps == (id == 890 and 2 or 1) and steps[1].id == id and steps[#steps].id == 892)
    assert(not rows[1].players[2].pastStep and rows[1].players[3].pastStep)
    members[3].status = "stale"
    assert(not build(members)[1].explanation)
end
-- Handing in a ready quest is still required. Include unfinished parallel
-- prerequisites, collapse diamonds and omit finished or unverified paths.
do
    adapter.parents = {[16]={14,15,17,18,19}, [15]={13}, [14]={13}, [13]={12}, [12]={11}, [17]={10}}
    local group = party({[12]=quest(meat(6))}, {[16]=quest()})
    local flags = {[17]=true, [18]=false}
    function adapter:CompletionFlag(id) return flags[id] end
    local function checkPath(expected)
        local _, map = build(group, "shared")
        local path = map[12].chain.steps
        local ids = {}
        for _, step in ipairs(path) do ids[#ids+1] = step.id end
        assert(table.concat(ids, ",") == expected, table.concat(ids, ","))
        assert(path[1].ready and path[1].active and not path[2].active)
    end
    checkPath("12,13,14,15,18")
    flags[18] = true
    checkPath("12,13,14,15")
    adapter.CompletionFlag = nil
end
adapter.parents = {}

local function update(group)
    local _, current = build(group)
    ns.Alerts:Compare(ns.byID or {}, current)
    ns.byID = current
end

local function tick(seconds)
    now = now + seconds
    ns.Alerts:Tick()
end

local function reset(group)
    ns.Alerts:Reset()
    toasts, ns.byID = {}, {}
    update(group)
    tick(3)
    assert(#toasts == 0)
end

-- Joining, leaving, dropping a quest and correcting a count are silent.
reset(progress(meat, 2, 3))
update(progress(meat, 2, 3, 4))
tick(3)
update(progress(meat, 2, 3))
tick(3)
update(progress(meat, 2, 2))
tick(3)
assert(#toasts == 0)
update(progress(meat, 3, 2))
update(party({[10] = quest(meat(3))}, {}))
tick(3)
assert(#toasts == 0)

-- Corrected progress within the coalescing window must cancel the queued
-- contribution. The next real gain should still produce exactly one toast.
reset(progress(meat, 2, 2, 2))
update(progress(meat, 2, 3, 2))
tick(0.3)
update(progress(meat, 2, 2, 2))
tick(3)
assert(#toasts == 0, "a reverted gain produced a phantom toast")
update(progress(meat, 2, 3, 2))
tick(3)
assert(#toasts == 1 and toasts[1].note == "Kai +1")

-- An incompatible objective or newly stale player resets the baseline.
reset(progress(meat, 2, 2, 2))
update(progress(meat, 2, 3, 2))
update(progress(chickens, 2, 3, 2))
tick(3)
assert(#toasts == 0, "a queued gain was reused for a different objective")
members = progress(chickens, 3, 3, 2)
members[3].status = "stale"
update(members)
update(progress(chickens, 3, 3, 4))
tick(3)
assert(#toasts == 0)

-- Three credits for a single kill coalesce into one notification without
-- adding the credits as if three chickens had died.
reset(progress(chickens, 3, 3, 3))
update(progress(chickens, 4, 3, 3))
tick(0.2)
update(progress(chickens, 4, 4, 3))
tick(0.2)
update(progress(chickens, 4, 4, 4))
assert(#toasts == 0)
tick(0.6)
tick(3)
assert(#toasts == 1 and toasts[1].title == "Quest 10" and toasts[1].kind == "monster")
local text = toasts[1].note
assert(text:find("Kai") and text:find("Mira") and not text:find("+3", 1, true))
assert(toasts[1].count == "4/5" and toasts[1].previous == 3 and toasts[1].have == 4 and toasts[1].need == 5)
update(progress(chickens, 5, 5, 4))
tick(3)
assert(#toasts == 2 and toasts[2].kind == "monster" and toasts[2].note:find("Mira needs 1 more"))
assert(toasts[2].previous == 4 and toasts[2].have == 4 and toasts[2].count == "4/5")
update(progress(chickens, 5, 5, 5))
tick(3)
tick(3)
assert(#toasts == 3 and toasts[3].kind == "ready" and toasts[3].objective == "Ready to turn in")
assert(toasts[3].count == "3/3" and toasts[3].note:find("Mira"))

-- One shared kill can bring both counters to 8/8 before the quest is
-- marked ready. The same rule applies to the last player catching up.
local function wolves(n)
    return {kind = "monster", label = "Wolves slain", have = n, need = 8, done = n == 8}
end
local function kills(a, b, c)
    local group = progress(wolves, a, b, c)
    group[#group].quests[10].ready = false
    return group
end
reset(kills(7, 7))
update(kills(8, 8))
tick(1)
local kill = toasts[1]
assert(#toasts == 1 and kill.kind == "monster" and kill.complete and kill.scope == "Objective complete")
assert(kill.previous == 7 and kill.count == "8/8" and kill.have == 8 and kill.need == 8)
assert(kill.note:find("You") and kill.note:find("Kai") and not kill.note:find("+", 1, true))
assert(not ns.byID[10].ready)
update(progress(wolves, 8, 8))
tick(3)
assert(ns.byID[10].ready and #toasts == 1)

reset(kills(7, 7, 6))
update(kills(8, 8, 7))
tick(1)
assert(#toasts == 1 and toasts[1].count == "7/8" and not toasts[1].complete)
assert(toasts[1].note:find("Mira needs 1 more"))
update(kills(8, 8, 8))
tick(3)
assert(#toasts == 2 and toasts[2].count == "8/8" and toasts[2].complete and toasts[2].note == "Mira")

-- Each player needs one heart. Both counters can arrive
-- before the quest-wide flags, or WoW can provide only the counters.
local function heart(n)
    return {kind = "item", label = "Riptear's Heart", have = n, need = 1, done = n == 1}
end
local function hearts(a, b, source)
    local group = progress(heart, a, b)
    local peer = group[2]
    peer.quests[10].ready = false
    if source and source ~= "live" then
        peer.status, peer.complete = "questie", false
        peer.quests[10].source = source
    end
    return group
end
for _, source in ipairs({"live", "native"}) do
    reset(hearts(0, 0, source))
    if source == "native" then
        update(hearts(1, 0, source))
        tick(.1)
    end
    update(hearts(1, 1, source))
    tick(1)
    local card = toasts[1]
    assert(#toasts == 1 and card.kind == "item" and card.complete and card.scope == "Objective complete")
    assert(card.count == "2/2" and card.objective == "Riptear's Heart" and card.previous == 0)
    assert(card.note:find("You") and card.note:find("Kai") and card.note:find("+2", 1, true))
    assert(not ns.byID[10].ready, "objective completion cannot mark a quest ready")
    if source == "live" then
        tick(1)
        update(progress(heart, 1, 1))
        tick(3)
        assert(ns.byID[10].ready and #toasts == 1, "late turn-in flags duplicated the completed objective")
    end
end

-- The two numeric counters can also arrive before either objective flag.
-- A distinct readiness update after the card expires should still appear.
reset(hearts(0, 0))
local counters = hearts(1, 1)
for _, member in ipairs(counters) do
    local q = member.quests[10]
    q.ready, q.objectives[1].done = false, false
end
update(counters)
tick(1)
assert(#toasts == 1 and toasts[1].complete and toasts[1].count == "2/2")
tick(6)
update(progress(heart, 1, 1))
tick(1)
assert(#toasts == 2 and toasts[2].kind == "ready")

-- If the flags catch up before display, send just the ready notification.
reset(hearts(0, 0))
update(hearts(1, 1))
tick(.1)
update(progress(heart, 1, 1))
tick(1)
tick(3)
assert(#toasts == 1 and toasts[1].kind == "ready")

-- All known holders reported complete, but a cached counter cannot
-- establish verified quest readiness. Keep the distinction on the card.
reset(hearts(0, 0, "questie"))
update(hearts(1, 1, "questie"))
tick(1)
assert(#toasts == 1 and toasts[1].count == "2/2 *" and not toasts[1].complete)
assert(toasts[1].reportedComplete and toasts[1].scope == "Reported complete" and not ns.byID[10].ready)

-- The displayed total can finish while a known holder has no counter.
-- Only the two reporting players get credit, even for shared kills.
local function unreported(objective, n)
    local group = progress(objective, n, n, 0)
    group[3].status, group[3].quests[10] = "questie", {source = "membership", objectives = {}}
    return group
end
for _, case in ipairs({{heart, 1, "2/2 *"}, {wolves, 8, "8/8 *"}}) do
    reset(unreported(case[1], case[2] - 1))
    update(unreported(case[1], case[2]))
    tick(1)
    local row, card = ns.byID[10], toasts[1]
    assert(#toasts == 1 and card.count == case[3] and card.scope == "2 done, 1 unknown")
    assert(card.reportedComplete and not card.complete and not row.ready and not row.main.complete)
    assert(row.holders == 3 and row.main.reporting == 2 and row.main.finished == 2)
end
reset(hearts(0, nil))
update(hearts(1, nil))
tick(1)
assert(#toasts == 0)

-- One objective can finish while the other still needs work. Finishing
-- the remaining objective should still trigger quest readiness.
local function mixed(kills, items)
    return party({[10] = quest(chickens(kills), meat(items))}, {[10] = quest(chickens(5), meat(6))})
end
reset(mixed(4, 5))
update(mixed(5, 5))
tick(1)
assert(#toasts == 1 and toasts[1].kind == "monster" and toasts[1].count == "5/5" and toasts[1].complete)
update(mixed(5, 6))
tick(3)
assert(#toasts == 2 and toasts[2].kind == "ready")

-- Unknown peers limit a full count to the players who reported progress.
local function partial(n)
    local group = progress(chickens, 5, n, 3)
    group[3].status = "stale"
    return group
end
reset(partial(4))
update(partial(5))
tick(3)
assert(#toasts == 1 and toasts[1].kind == "monster" and toasts[1].count == "5/5 *")
assert(toasts[1].objective ~= "Ready to turn in" and not toasts[1].complete)
assert(toasts[1].reportedComplete and toasts[1].scope == "Reported complete")

-- A confirmed non-numeric event can complete a quest without an item gain.
local function event(done)
    return party({[10] = quest({kind = "other", done = true})},
        {[10] = quest({kind = "other", done = done})})
end
reset(event(false))
update(event(true))
tick(3)
assert(#toasts == 1 and toasts[1].kind == "ready" and toasts[1].count == "2/2")

-- Count just the observed gains and honor the player's notification setting.
reset(progress(meat, 1, 1, 1))
update(progress(meat, 1, 2, 1))
update(progress(meat, 1, 3, 1))
tick(1)
assert(#toasts == 1 and toasts[1].note == "Kai +2" and toasts[1].count == "5/18")
assert(toasts[1].kind == "item" and toasts[1].objective == "Bear meat" and toasts[1].index == 1)
assert(not toasts[1].complete)
assert(toasts[1].previous == 3 and toasts[1].have == 5 and toasts[1].need == 18)
update(progress(meat, 2, 3, 1))
tick(1)
assert(#toasts == 1)
ns.Alerts:Reset()
tick(5)
assert(#toasts == 1)
ns.settings.toasts = false
update(progress(meat, 2, 4, 1))
tick(3)
assert(#toasts == 1)
print("Goal and notification tests passed")
