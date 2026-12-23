-- Two independent clients exchanging real snapshots and turn-in reports.
local time = 0
local labels = {[1]="Together", [2]="My errand", [887]="Southsea Freebooters",
    [890]="The Missing Shipment", [892]="The Missing Shipment", [888]="Stolen Booty"}
local parents = {[888]={892}, [892]={890}, [890]={887}}
local function quest(id, ready)
    return {title=labels[id], ready=ready or false, objectives={}}
end
local function member(name, unit)
    return {key=name.."-Home", name=name, guid=name, unit=unit, online=true,
        status="live", complete=true, quests={[1]=quest(1)}}
end
local function client(name, other)
    local me, peer = member(name, "player"), member(other, "party1")
    local ns = {active=true, members={me, peer}, log=me.quests, flags={}, settings={
        partySection=true, keepFinishedChains=true, shareTurnIns=true, inline=true, focus=true}}
    local env = setmetatable({
        GetTime=function() return time end,
        UnitGUID=function(unit) return unit == "player" and name or other end,
        C_ChatInfo={
            RegisterAddonMessagePrefix=function() return true end,
            SendAddonMessage=function(prefix, msg, channel)
                ns.other.Sync:Receive(prefix, msg, channel, me.key)
                return true
            end,
        },
        C_QuestLog={
            IsOnQuest=function(id) return ns.log[id] ~= nil end,
            IsQuestFlaggedCompleted=function(id) return ns.flags[id] == true end,
            IsRepeatableQuest=function() return false end,
        },
    }, {__index=_G})
    for _, f in ipairs({"QuestieAdapter", "Goals", "PartyChains", "Sync", "UI", "PartyFocus"}) do
        setfenv(assert(loadfile(f..".lua")), env)("QuestieTogether", ns)
    end
    function ns.Adapter:Title(id) return labels[id] end
    function ns.Adapter:Parents(id) return parents[id] or {} end
    function ns.Adapter:TurnInNPC(id)
        return ({[890]="Wharfmaster Dizzywig", [892]="Gazlowe"})[id]
    end
    function ns:build()
        peer.quests, peer.status, peer.complete, peer.turnedIn = self.Sync:Get(peer.key)
        self.rows, self.byID = self.Goals.Build(self.members, self.Adapter, "catchup", self.pins, self.PartyChains)
    end
    function ns:publish()
        self.Sync:Publish(self.log, true)
        self:build()
    end
    function ns:PeerChanged() self:build() end
    ns.Sync:Start()
    ns.Sync:SetRoster(ns.members)
    ns.PartyChains:SetRoster(ns.members)
    return ns
end
local me, friend
local function tick(n)
    for _=1,n do
        time = time + .5
        me.Sync:Tick()
        friend.Sync:Tick()
    end
end
local function pair()
    me, friend = client("Me", "Mira"), client("Mira", "Me")
    me.other, friend.other = friend, me
    me.log[890], me.log[2], friend.log[888] = quest(890, true), quest(2), quest(888, true)
    friend.flags[890], friend.flags[892], friend.flags[2] = true, true, true
    me:publish()
    friend:publish()
    tick(7)
    assert(me.byID[890].rank == 1 and not me.byID[890].retained)
    assert(not me.PartyChains:Expected("Other-Home", 888))
    assert(friend.PartyChains:Leading(888))
end
local function check(id, remaining)
    local row = me.byID[id]
    assert(row.mine and row.retained and row.holders == 1 and not row.shared and me.PartyFocus:ShouldGroup(row))
    assert(me.rows[1].id == 1 and me.rows[2] == row and row.rank == 4)
    assert(not me.byID[2].retained and not me.PartyFocus:ShouldGroup(me.byID[2]))
    assert(#row.chain.steps == remaining and row.chain.steps[1].id == id and row.chain.steps[remaining].id == 888)
    assert(me:CatchupText(row):find("Finish chain · Stolen Booty", 1, true))
    local tip = {lines={}}
    function tip:AddLine(text) self.lines[#self.lines+1] = text end
    me.AddPartySummary(tip, row)
    local text = table.concat(tip.lines, "\n")
    assert(text:find("Mira has finished this chain.", 1, true) and not text:find("Join Mira"))
    assert(not text:find("Already turned in") and not text:find("Party total"))
    assert(me:TurnInText(row):find("Mira", 1, true), "map pin keeps its own turn-in line")
    assert(not me.byID[888] or id == 888, "no invented final quest")
end

pair()
-- Removal precedes the completion flag. Never use the ready counter as proof.
friend.log[888] = nil
friend:publish()
tick(2)
assert(not me.byID[890].retained)
friend.flags[888] = true
tick(5)
check(890, 3)
-- An additional follow-up is just context. Only the confirmed hand-in
-- gets credit and neither the history nor the future expands sync scope.
do
    local db = {
        GetNextQuestInChain = function(id) if id == 888 then return 999 end end,
        QueryQuestSingle = function(id, key)
            if key == "name" then return id == 999 and "A later quest" or labels[id] end
        end,
    }
    local saved = me.Module
    function me:Module(key) if key == "QuestieDB" then return db end end
    parents[999] = {888}
    local tip = {lines = {}}
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    me.AddPartySummary(tip, me.byID[890])
    local text = table.concat(tip.lines, "\n")
    assert(text:find("1 earlier step", 1, true) and text:find("A later quest", 1, true))
    assert(text:find("Mira turned in Stolen Booty.", 1, true) and not text:find("finished this chain"))
    assert(not me.PartyChains:Expected("Mira-Home", 999) and not me.byID[999])
    assert(#me.byID[890].chain.steps == 3)
    me.Module, parents[999] = saved, nil
end
me.settings.keepFinishedChains = false
me:build()
assert(not me.byID[890].retained and not me.PartyFocus:ShouldGroup(me.byID[890]))
me.settings.keepFinishedChains = true
me.pins = {[890] = true}
me:build()
assert(me.rows[1].rank == 0 and me.rows[1].retained)
me.pins = {}
friend.settings.shareTurnIns = false
tick(2)
assert(not me.byID[890].retained)
friend.settings.shareTurnIns = true
tick(2)
check(890, 3)
for _, id in ipairs({890, 892, 888}) do
    me.log[id] = nil
    if id == 890 then
        me:publish()
        tick(2)
        assert(not me.byID[id])
    end
    me.flags[id] = true
    me:publish()
    tick(8)
    assert(not me.byID[id])
    local nextID = ({[890]=892, [892]=888})[id]
    if nextID then
        me.log[nextID] = quest(nextID)
        me:publish()
        tick(7)
        check(nextID, nextID == 892 and 2 or 1)
    end
end
assert(not me.PartyChains:Expected("Mira-Home", 888))

-- Neither remote abandonment nor an unrelated completed quest is a goal.
pair()
friend.log[888] = nil
friend:publish()
tick(18)
assert(not me.byID[890].retained and me.byID[890].hasTurnIns and not me.byID[2].retained)
friend.log[888] = quest(888)
friend:publish()
tick(5)
assert(me.byID[890].rank == 1)
friend.log[888], friend.flags[888] = nil, true
friend:publish()
tick(1)
check(890, 3)
-- A local abandonment ends the chain even on reacquisition.
me.log[890] = nil
me:publish()
tick(6)
me.log[890] = quest(890)
me:publish()
tick(6)
assert(not me.byID[890].retained)

pair()
friend.log[888], friend.flags[888] = nil, true
friend:publish()
tick(6)
check(890, 3)
me.PartyChains:SetRoster({me.members[1], member("Third", "party1"), me.members[2]})
assert(me.PartyChains:Expected("Mira-Home", 888))
me.PartyChains:SetRoster({})
me:build()
assert(not me.byID[890].retained)
print("Party chains, delayed turn-in reports, step changes and cleanup passed")
