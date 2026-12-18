local _, ns = ...
local Chains = {}
ns.PartyChains = Chains

-- Only remember goals we actually saw in a live catch-up relationship.
-- No quest log entries, objective counts or player references survive a
-- rebuild. The two directions are independent of our display preference.
local following, leading = {}, {}

function Chains:SetRoster(members)
    local current = {}
    for i = 2, #members do
        local m = members[i]
        current[m.key] = m.guid or true
    end
    for _, routes in ipairs({following, leading}) do
        for id, route in pairs(routes) do
            for key, guid in pairs(route.peers) do
                if current[key] ~= guid then route.peers[key] = nil end
            end
            if not next(route.peers) then routes[id] = nil end
        end
    end
end

local function observe(row, goal, members)
    local mine = row.chain.index == 1
    if not mine and not goal.mine then return end
    local routes = mine and following or leading
    local route = routes[goal.id] or {id = goal.id, title = goal.title, peers = {}, ids = {}}
    routes[goal.id] = route
    local owners = mine and goal.players or row.players
    for i = 2, #owners do
        local p = owners[i]
        if p.status == "live" and p.quest then route.peers[p.key] = members[i].guid or true end
    end
    for _, step in ipairs(row.chain.steps) do route.ids[step.id] = true end
    if mine then
        route.current, route.missing = row.id, nil
        route.steps = row.chain.steps
        -- If the same friend has moved to a later destination, use that
        -- newer route instead of reviving an intermediate hand-in.
        for id, previous in pairs(following) do
            if route.ids[id] then
                for key in pairs(route.peers) do previous.peers[key] = nil end
                if not next(previous.peers) then following[id] = nil end
            end
        end
    end
end

-- Mode 5 normally applies only to a quest the recipient currently holds.
-- The one additional case is a previously observed catch-up destination.
function Chains:Expected(key, id)
    local route = following[id]
    return route and route.peers[key] ~= nil
end

function Chains:Leading(id)
    return leading[id] ~= nil
end

function Chains:ReportGoals(peer, check)
    for id, route in pairs(leading) do
        if route.peers[peer.key] then
            for step in pairs(route.ids) do
                if peer.quests[step] then check(id) break end
            end
        end
    end
end

local function finisher(route, members)
    for i = 2, #members do
        local m = members[i]
        if route.peers[m.key] and m.status == "live" and m.turnedIn and m.turnedIn[route.id]
            and not (m.quests and m.quests[route.id]) then
            return i
        end
    end
end

-- Keep the chain across the gap between a hand-in and accepting the next
-- quest. A confirmed abandonment ends it, even if that step is taken again.
local function advance(route, me, adapter)
    local log = me.quests
    if not log[route.id] and adapter:CompletionFlag(route.id) == true then return false end
    if route.current and log[route.current] and route.missing then
        -- The same step was abandoned and picked up again.
        return false
    end
    if route.current and not log[route.current] then
        local id = route.current
        local done = adapter:CompletionFlag(id)
        if done then
            route.current, route.missing = nil, nil
        elseif done == false and (me.complete or adapter:InLog(id) == false) then
            -- The log can update just before the completion flag. Nothing
            -- is displayed while the step is absent.
            route.missing = route.missing or GetTime()
            if GetTime() - route.missing >= 7 then return false end
        end
    end
    if log[route.id] then
        route.current, route.missing = route.id, nil
    elseif not route.current then
        for _, step in ipairs(route.steps) do
            if log[step.id] then route.current = step.id break end
        end
    end
    return true
end

local function retain(route, row, i, members, adapter)
    local name = row.players[i].name
    local steps, log = {}, members[1].quests
    local function add(step)
        local q = log[step.id]
        if not q and adapter:CompletionFlag(step.id) == true then return end
        steps[#steps + 1] = {id = step.id, title = step.title, showID = step.showID,
            active = q ~= nil, ready = q and q.ready,
            npc = step.npc or (q and q.ready and adapter:TurnInNPC(step.id))}
    end
    if row.id ~= route.id then
        for _, step in ipairs(route.steps) do add(step) end
    end
    add(route)
    row.retained, row.finisherIndex = true, i
    row.chain = {index = 1, target = route.title, ahead = name, steps = steps}
    row.explanation = name .. " has finished this chain."
    row.chainNote = "Finish chain · " .. route.title
    if not row.players[i].quest then row.players[i].pastStep = true end
end

function Chains:Update(rows, byID, members, adapter)
    for _, row in ipairs(rows) do
        if row.chain then observe(row, byID[row.nextID], members) end
    end
    for id, route in pairs(following) do
        if not advance(route, members[1], adapter) then
            following[id] = nil
        elseif ns.settings.keepFinishedChains then
            local row = byID[route.current]
            if row and row.mine and (not row.chain or (row.retained and id < row.retainedID)) then
                local i = finisher(route, members)
                if i then
                    row.retainedID = id
                    retain(route, row, i, members, adapter)
                end
            end
        end
    end
end
