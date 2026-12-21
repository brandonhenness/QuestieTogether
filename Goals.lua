local _, ns = ...
local Goals = {}
ns.Goals = Goals

local function display(m)
    if m.unit == "player" then return "You" end
    return m.ambiguous and m.key or m.name
end

local states = {waiting = "Waiting", stale = "Stale", offline = "Offline", incompatible = "Incompatible"}
local function participant(m, id, adapter)
    local live = m.status == "live" or m.status == "questie"
    local q = live and m.quests and m.quests[id]
    local turnedIn = not q and m.status == "live" and m.turnedIn and m.turnedIn[id] == true
    -- Our character's history survives disbanding. Reading it locally is
    -- independent of whether we allow QT to report turn-ins to teammates.
    if not q and m.unit == "player" and m.status == "live" and adapter.TurnedIn then
        turnedIn = adapter:TurnedIn(id) == true
    end
    local state = states[m.status] or "Unknown"
    local source = q and q.source or m.status
    if q then
        state = q.ready and "Ready" or source == "membership" and "On quest" or
            source == "questie" and "Reported" or "Active"
    elseif turnedIn then state = "Already turned in"
    -- One unreadable zone need not hide every missing quest in the map
    -- journal. Only our own log has an authoritative per-quest lookup.
    elseif live and (m.complete or (m.unit == "player" and adapter.InLog and adapter:InLog(id) == false)) then
        state = "Not in log"
    end
    return {name = display(m), key = m.key, quest = q, state = state, status = m.status,
        turnedIn = turnedIn, source = source, verified = source == "live" or source == "native"}
end

local function amount(obj)
    if obj and obj.need and obj.need > 0 then
        if obj.done then return obj.need end
        if obj.have then return math.min(obj.need, math.max(0, obj.have)) end
    end
end

function Goals.Value(obj)
    local n = amount(obj)
    if n then return n .. "/" .. obj.need end
    if obj and obj.done then return "Done" end
    return "?"
end

-- Items and kills have a shared numeric target. For events, the displayed
-- units are players with credit, even when the game supplies a 0/1 counter.
function Goals.DisplayCount(o)
    if not o then return 0, 0 end
    if (o.kind == "item" or o.kind == "monster") and type(o.have) == "number"
        and type(o.need) == "number" and o.need > 0 then return o.have, o.need end
    return type(o.finished) == "number" and o.finished or 0, type(o.reporting) == "number" and o.reporting or 0
end

function Goals.CountComplete(have, need)
    return type(have) == "number" and type(need) == "number"
        and need > 0 and have >= need and have < math.huge
end

function Goals.Summarize(row, index)
    local result = {index = index, finished = 0, values = {}}
    local n, total, minimum, who, tied = row.holders - row.unreported, 0, math.huge, nil, false
    result.reporting = n
    local kind, target, flags, uncertain
    for _, p in ipairs(row.players) do
        if p.quest and p.source ~= "membership" then
            local o = p.quest.objectives[index]
            local have = amount(o)
            -- Some clients report the same event as a boolean, others
            -- as 0/1. Keep a bare flag distinct from a missing objective.
            local flag = o and o.kind == "other" and (not o.need or o.need == 0) and type(o.done) == "boolean"
            if o then
                result.label = result.label or o.label
                kind = kind or o.kind
                if flag then flags = true else target = target or o.need end
            end
            if not o or o.kind ~= kind or (not flag and (not have or o.need ~= target)) then uncertain = true end
            local done = o and o.done
            if have then
                done = Goals.CountComplete(have, o.need)
                total = total + have
                if have < minimum then minimum, who, tied = have, p.name, false
                elseif have == minimum then tied = true end
            end
            if done then result.finished = result.finished + 1 end
            result.values[p.key] = {have = have, done = done, text = Goals.Value(o), kind = o and o.kind, need = o and o.need}
        end
    end
    if flags and target and target ~= 1 then uncertain = true end
    local done = result.finished .. "/" .. n .. " done"
    result.label = result.label or ("Objective " .. index)
    result.complete = not uncertain and result.finished == row.holders
    -- An "On quest" line confirms membership only. Avoid presenting the
    -- player's own counter as a party total or filling in the missing counts.
    if row.unreported > 0 and n < 2 then
        result.incomplete, result.kind = true, "other"
        result.badge, result.summary = "On quest", "Party counts unavailable"
        return result
    end
    if not uncertain and (kind == "item" or kind == "monster") then
        result.kind = kind
        result.have = kind == "item" and total or minimum
        result.need = kind == "item" and target * n or target
        result.count = result.have .. "/" .. result.need
        result.badge = result.count
        result.summary = result.count .. "  ·  " .. done
        result.inStep = minimum * n == total
        if not tied and minimum < target and (n > 1 or not row.mine) then
            local remaining = target - minimum
            result.laggard, result.remaining = who, remaining
            if minimum * n < total or n == 1 then
                local gap = who .. (who == "You" and " need " or " needs ") .. remaining
                result.badge = result.badge .. "  " .. gap
                result.summary = result.summary .. "  ·  " .. gap
            end
        end
    else
        -- An event, emote, mismatched stage or missing count is never additive.
        result.kind, result.badge, result.summary = "other", done, done
        if uncertain then
            result.incomplete = true
            result.badge, result.summary = done .. " ?", done .. "  ·  Partial data"
            -- Some quests drop their objective rows once ready. Report the
            -- remaining holder's own counter without filling in absent rows.
            if row.unreported == 0 and row.finished == n - 1 and n > 1 then
                for _, p in ipairs(row.players) do
                    if p.quest and not p.quest.ready then
                        local value = result.values[p.key]
                        if value.have and value.have < value.need and
                            (value.kind == "item" or value.kind == "monster") then
                            local remaining = value.need - value.have
                            result.laggard, result.remaining = p.name, remaining
                            local gap = p.name .. (p.name == "You" and " need " or " needs ") .. remaining
                            result.badge = value.text .. "  " .. gap .. " *"
                            result.summary = row.finished .. "/" .. n .. " ready  ·  " .. gap .. " (" .. value.text .. ")"
                        end
                    end
                end
            end
        end
    end
    -- This fraction covers only readable reports. A full subtotal can be
    -- green while result.complete still waits for other quest holders.
    result.countComplete = not uncertain and Goals.CountComplete(Goals.DisplayCount(result))
    return result
end

local function makeRow(id, members, adapter)
    local row = {id = id, players = {}, objectives = {}, holders = 0, finished = 0, partial = false, unreported = 0}
    local slots = 0
    for i, member in ipairs(members) do
        local p = participant(member, id, adapter)
        row.players[i] = p
        if p.quest then
            row.title = row.title or p.quest.title
            row.holders = row.holders + 1
            slots = math.max(slots, #p.quest.objectives)
            if p.quest.ready then row.finished = row.finished + 1 end
            if p.source == "membership" then row.unreported = row.unreported + 1 end
            if not p.verified then row.partial = true end
        elseif p.turnedIn then row.hasTurnIns = true
        elseif p.state ~= "Not in log" then row.partial = true end
    end
    row.mine = row.players[1].quest ~= nil
    row.turnedIn = row.players[1].turnedIn == true
    row.title = row.title or adapter:Title(id)
    row.ready = row.finished == row.holders and not row.partial
    row.shared = row.holders >= 2
    row.all = row.holders == #members and not row.partial
    local main
    for i = 1, slots do
        local o = Goals.Summarize(row, i)
        row.objectives[i] = o
        -- A missed kill stays visible even if an earlier item objective is unfinished.
        if not main or (main.complete and not o.complete) or (o.incomplete and o.laggard) or
            (o.kind == "monster" and o.finished > 0 and not o.complete) then main = o end
    end
    row.main = main
    row.missedCredit = main and ((main.kind == "monster" and main.finished > 0 and main.finished < main.reporting)
        or (main.incomplete and main.laggard ~= nil and row.finished > 0)) or false
    if main then
        row.summary, row.badge = main.summary, main.badge
    else
        row.badge = row.finished .. "/" .. row.holders .. " ready"
        row.summary = row.badge
    end
    if row.partial then
        row.summary, row.badge = row.summary .. "  ·  Limited", row.badge .. " *"
    end
    row.showBadge = row.mine
    if not row.shared and row.mine then
        row.badge = row.partial and "Party ?" or "Only you"
    end
    return row
end

-- Reuse the validated prerequisite graph. Start at the hovered step and
-- stop walking backwards at held or completed quests. For a parallel
-- branch, require evidence that this player actually needs it.
local function remainingSteps(row, later, i, parents, byID, adapter)
    local steps, seen, titles = {}, {}, {}
    local function visit(id)
        if seen[id] ~= nil then return seen[id] end
        local source = byID[id]
        local player = source and source.players[i]
        local quest = player and player.quest
        seen[id] = false
        if not quest then
            if player and (player.turnedIn or player.pastStep) then return false end
            local completed
            if i == 1 and adapter.CompletionFlag then completed = adapter:CompletionFlag(id) end
            if completed then return false end
            local needed = completed == false
            for _, parent in ipairs(parents[id]) do
                if visit(parent) then needed = true end
            end
            if not needed then return false end
        end
        local title = source and source.title or (adapter.Title and adapter:Title(id)) or ("Quest #" .. id)
        titles[title] = (titles[title] or 0) + 1
        steps[#steps + 1] = {id = id, title = title, active = quest ~= nil, ready = quest and quest.ready}
        seen[id] = true
        return true
    end
    visit(row.id)
    for _, parent in ipairs(parents[later.id]) do visit(parent) end
    local labels = {}
    for _, step in ipairs(steps) do
        local repeated = titles[step.title] > 1 or step.title == later.title
        if adapter.TurnInNPC and (repeated or step.ready) then step.npc = adapter:TurnInNPC(step.id) end
        if repeated then
            local key = step.title .. "\n" .. (step.npc or "")
            if labels[key] then labels[key].showID, step.showID = true, true end
            if not step.npc then step.showID = true end
            labels[key] = step
        end
    end
    return steps
end

local function describeStep(row, later, i, ahead)
    -- Several steps can share a title. The later quest belongs to this
    -- particular player and need not be the very next one.
    local target, name = later.title, row.players[i].name
    if target == row.title then target = target .. " (" .. later.id .. ")" end
    row.catchup, row.nextID = name, later.id
    row.chain = {index = i, target = target, ahead = ahead == later.players[1] and "you" or ahead.name}
    if i == 1 then
        row.catchupReason = "Required for " .. target
        row.explanation = "You need this step to join " .. ahead.name .. " on " .. target .. "."
    else
        row.catchupReason = "Help " .. name .. " catch up"
        row.explanation = name .. " needs this step before " .. target .. "."
    end
end

-- Skip cyclic or unbounded metadata before selecting a recommendation.
local function markEarlier(rows, byID, adapter, members)
    local cache = {}
    for _, later in ipairs(rows) do
        local seen, path, earlier, visited = {}, {}, {}, 0
        local function visit(id, depth)
            if path[id] or depth > 24 or visited >= 96 then return false end
            if seen[id] then return true end
            path[id], visited = true, visited + 1
            cache[id] = cache[id] or adapter:Parents(id)
            for _, parent in ipairs(cache[id]) do
                if not visit(parent, depth + 1) then return false end
                if byID[parent] then earlier[parent] = true end
            end
            path[id], seen[id] = nil, true
            return true
        end
        if visit(later.id, 0) and next(earlier) then
            -- For Questie-only peers, verify the later quest with WoW once
            -- per player, regardless of how many prerequisites it has.
            local confirmed = {}
            for i, player in ipairs(later.players) do
                if player.quest and (player.verified or (player.status == "questie" and
                    adapter.ConfirmsQuest and adapter:ConfirmsQuest(members[i].unit, later.id))) then
                    confirmed[#confirmed + 1] = i
                end
            end
            for before in pairs(earlier) do
                local row = byID[before]
                -- A verified later quest proves its required steps even in a
                -- partial log. Record this for every player, without adding
                -- quest holders or objective counts to the earlier row.
                local ahead
                for _, j in ipairs(confirmed) do
                    local prior, laterPlayer = row.players[j], later.players[j]
                    if not prior.quest then
                        prior.pastStep = true
                        if laterPlayer.status == "live" and not ahead then ahead = laterPlayer end
                    end
                end
                if ahead and (not row.nextID or later.id < row.nextID) then
                    for i, p in ipairs(row.players) do
                        if p.quest and not later.players[i].quest and p.status == "live" then
                            describeStep(row, later, i, ahead)
                            break
                        end
                    end
                end
            end
        end
    end
    -- Wait for every player's past steps and the final target to be known.
    for _, row in ipairs(rows) do
        if row.chain then
            row.chain.steps = remainingSteps(row, byID[row.nextID], row.chain.index, cache, byID, adapter)
        end
    end
end

function Goals.Build(members, adapter, priority, pins, chains)
    if type(pins) == "number" then pins = {[pins] = true} end
    local rows, byID = {}, {}
    for _, member in ipairs(members) do
        if member.status == "live" or member.status == "questie" then
            for id in pairs(member.quests or {}) do
                if not byID[id] then
                    local row = makeRow(id, members, adapter)
                    rows[#rows + 1], byID[id] = row, row
                end
            end
        end
    end
    markEarlier(rows, byID, adapter, members)
    if chains then chains:Update(rows, byID, members, adapter) end
    for _, r in ipairs(rows) do
        local rank, reason
        if priority == "catchup" and r.catchup then
            rank, reason = 1, r.catchupReason
        elseif r.retained and not r.shared then rank, reason = 4, r.chainNote
        elseif r.ready then rank, reason = 7, "Ready to turn in"
        elseif r.all then rank, reason = 2, "Shared by everyone"
        elseif r.shared then rank, reason = 3, "Shared quest"
        elseif r.mine then rank, reason = 5, "Your quest"
        else rank, reason = 6, "Party quest" end
        -- Pins form a leading group. Preserve the normal rank so the same
        -- priorities still decide which of several pinned quests comes first.
        r.normalRank = rank
        if pins and pins[r.id] == true then rank, reason = 0, "Pinned" end
        r.rank, r.reason = rank, reason
    end
    table.sort(rows, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.normalRank ~= b.normalRank then return a.normalRank < b.normalRank end
        if a.missedCredit ~= b.missedCredit then return a.missedCredit end
        if a.holders ~= b.holders then return a.holders > b.holders end
        return a.id < b.id
    end)
    return rows, byID
end
