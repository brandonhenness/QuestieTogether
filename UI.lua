local _, ns = ...
local YELLOW, GREEN, SILVER, WHITE = "|cFFFFFF00", "|cFF28FF28", "|cFFC0C0C0", "|cFFEEEEEE"
ns.PartyDoneColor = GREEN

local function color(hue, text)
    return hue .. text .. "|r"
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function validLevel(n)
    return type(n) == "number" and n > 0 and n < math.huge
end

-- The priority pass may be disabled. Resolve scaling quests for this viewer
-- and never use a preview ID to query the real log or database.
local function questLevel(row)
    if ns.preview then return row.previewLevel end
    local lib = ns:Module("QuestieLib")
    local level = read(lib and lib.GetEffectiveQuestLevel, row.id)
    if validLevel(level) then return level end
    if validLevel(row.questLevel) then return row.questLevel end
    level = read(C_QuestLog and C_QuestLog.GetQuestDifficultyLevel, row.id)
    if validLevel(level) then return level end
    local db = ns:Module("QuestieDB")
    level = read(db and db.QueryQuestSingle, row.id, "questLevel")
    if validLevel(level) then return level end
end

local function coloredTitle(s)
    return type(s) == "string" and s:find("|c%x%x%x%x%x%x%x%x") and not s:find("[Missing name:", 1, true)
end

local function formatTitle(row, level, tooltip, tracker)
    local profile = Questie and Questie.db and Questie.db.profile or {}
    local showLevel = profile.trackerShowQuestLevel ~= false
    if tooltip then showLevel = profile.enableTooltipsQuestLevel ~= false end
    local showID = profile.showQuestIDs and profile.showQuestIDs[tooltip and "tooltip" or "tracker"]
    local lib = ns:Module("QuestieLib")
    if level and not ns.preview then
        -- Questie's tracker uses level-based difficulty even when the client
        -- reports a generic difficulty for a quest outside the player's log.
        local data = tracker and ns:Module("TrackerData")
        if data and data.GetColoredQuestName then
            local db = ns:Module("QuestieDB")
            local display = {Id = row.id, name = row.title, level = level,
                enrichment = {IsRepeatable = read(db and db.IsRepeatable, row.id)}}
            local title = read(data.GetColoredQuestName, display, showLevel, false, showID)
            if coloredTitle(title) then return title end
        end
        local title = read(lib and lib.GetColoredQuestName, lib, row.id, showLevel, false, showID)
        if coloredTitle(title) then return title end
    end
    local text = row.title
    if level and showLevel then
        local tag
        if not ns.preview then tag = read(lib and lib.GetLevelString, lib, row.id, level) end
        text = (type(tag) == "string" and tag or "[" .. level .. "] ") .. text
    end
    if showID and not ns.preview then text = text .. " (" .. row.id .. ")" end
    if level then
        local title = read(lib and lib.PrintDifficultyColor, lib, level, text)
        if coloredTitle(title) then return title end
    end
    return color(YELLOW, text)
end

function ns:QuestTitle(row, tooltip)
    return formatTitle(row, questLevel(row), tooltip)
end

function ns:TrackerTitle(row)
    local level = questLevel(row)
    return formatTitle(row, level, false, true), level
end

-- Match the player's "Objective Color" preference, including Questie's
-- white, minimal, white-to-green and red-to-green modes.
local function objectiveColor(have, need)
    local lib = ns:Module("QuestieLib")
    if lib and lib.GetRGBForObjective and have and need and need > 0 then
        local ok, hue = pcall(lib.GetRGBForObjective, lib, {Collected = have, Needed = need})
        if ok and type(hue) == "string" then return hue end
    end
    return have and have == need and GREEN or WHITE
end

-- The host may use white even at 100%. Highlight only the completed
-- party fraction, leaving personal objectives and the coverage marker alone.
local function partyCount(o)
    return color(o.countComplete and GREEN or objectiveColor(o.have, o.need), o.count)
end

local function personalName(p, index)
    local member = ns.members[index]
    if member and not ns.preview and UnitClass and RAID_CLASS_COLORS then
        local ok, _, token = pcall(UnitClass, member.unit)
        local class = ok and not (issecretvalue and issecretvalue(token)) and token and RAID_CLASS_COLORS[token]
        if class and class.colorStr then return color("|c" .. class.colorStr, p.name) end
    end
    return color(WHITE, p.name)
end

local function suggested()
    for _, row in ipairs(ns.rows) do
        if not row.outOfArea and not row.deferred then return row end
    end
end

function ns:IsPriority(row)
    return self.settings.focus and not row.outOfArea and suggested() == row and
        (row.rank == 0 or row.rank == 1 or (row.shared and not row.ready)
            or (row.category == 1 and (row.band < 5 or row.urgent ~= nil)))
end

-- Questie already shows personal credit. Give the next line one job, and
-- leave the per-player fractions and completion ratio in the tooltip/menu.
local function progress(row, o, hidden)
    if not o then
        if row.ready then return color(GREEN, "Party ready") end
        if row.finished > 0 then return color(SILVER, row.finished .. " of " .. row.holders .. " ready") end
        return
    end
    local reporting = o.reporting or row.holders
    if o.count and o.kind == "item" then
        local partial = reporting < row.holders or (row.partial and reporting < #row.players)
        local label = partial and (reporting .. " players  ") or "Party total "
        return color(SILVER, label) .. partyCount(o)
    end
    if o.kind == "monster" and o.finished > 0 and reporting - o.finished > 1 then
        return color(SILVER, (reporting - o.finished) .. " players still need kills")
    end
    if o.laggard and o.remaining and (o.kind == "monster" or o.incomplete) then
        local need = o.laggard == "You" and " need " or " needs "
        local unit = ""
        if hidden and o.kind == "monster" then unit = o.remaining == 1 and " kill" or " kills" end
        return color(SILVER, o.laggard .. need .. o.remaining .. " more" .. unit)
    end
    if o.kind == "monster" then
        if o.complete and not row.partial then return color(GREEN, "All " .. row.holders .. " done") end
        -- Repeating 3/5 under a personal 3/5 adds no information.
        if o.inStep and not row.partial then return end
        return color(SILVER, "Party progress ") .. partyCount(o)
    end
    if not o.incomplete then return color(o.countComplete and GREEN or SILVER, o.finished .. " of " .. reporting .. " done") end
end

local function sharedWith(row)
    if row.holders > 2 then return "Shared with " .. (row.holders - 1) .. " teammates" end
    for i = 2, #row.players do
        local p = row.players[i]
        if p.quest then return "Shared with " .. p.name end
    end
end

local function peerStep(row, o, focus)
    -- A peer-only row has no personal objective above it. Name the players
    -- who still need the displayed step, excluding people ready to hand in.
    local holders, pending, value = {}, {}, nil
    for i = 2, #row.players do
        local p = row.players[i]
        if p.quest then
            holders[#holders + 1] = p.name
            local v = o and o.values[p.key]
            local obj = o and p.quest.objectives[o.index]
            if not p.quest.ready and not (obj and obj.done) and not (v and v.have and v.have == v.need) then
                pending[#pending + 1] = p.name
                value = v
            end
        end
    end
    local players = #pending > 0 and pending or holders
    local names = table.concat(players, ", ")
    local hue = focus and YELLOW or SILVER
    local owner = names .. (#players == 1 and " has this quest" or " have this quest")
    if not ns.settings.inline then return color(hue, owner) end
    local catchup = focus and row.rank == 1
    local helping = catchup or (row.turnedIn and #pending > 0)
    local who = helping and ("Help " .. names) or names
    local detail
    if row.finished == row.holders then
        detail = "Ready to turn in"
    elseif o then
        -- When only one player is left, show their own count.
        local count
        if #pending == 1 then count = value and value.have and value.text
        elseif #pending == #holders or o.kind == "monster" then count = o.count end
        if count then
            detail = count
            if o.label ~= "Objective " .. o.index then detail = detail .. " " .. o.label end
        end
    end
    if detail then return color(hue, who) .. color(SILVER, "  ·  " .. detail) end
    if catchup then return color(hue, row.reason) end
    if helping then return color(hue, who) end
    return color(hue, owner)
end

-- Trackers can place this quest-wide note after the last visible objective.
-- Map pins and single-line previews still use the combined text.
function ns:CatchupText(row)
    if row.retained and self.settings.inline and not row.requested and row.rank ~= 0 then
        return color(SILVER, row.chainNote)
    end
    if row.mine and row.rank == 1 and not row.requested and self:IsPriority(row) then
        return color(YELLOW, row.reason)
    end
end

function ns:PartyText(row, index, suppressCatchup)
    if not row then return end
    local o = index and row.objectives[index] or row.main
    if index and not row.objectives[index] then return end
    local primary = index == nil or o == row.main
    local focus = not suppressCatchup and self:IsPriority(row) and primary
    local note
    if row.requested and primary then
        note = color(YELLOW, row.requested .. " asked to share")
    elseif row.retained and not suppressCatchup and primary and row.rank ~= 0 then
        note = self:CatchupText(row)
    elseif focus and (row.rank == 0 or (row.rank == 1 and (row.mine or (index and row.shared) or not self.settings.inline))) then
        note = color(YELLOW, row.reason)
    end
    local detail
    if not row.mine and not index and not (note and row.rank == 1 and not self.settings.inline) then
        detail = peerStep(row, o, focus)
    elseif self.settings.inline and (row.shared or not row.mine) then
        if row.mine and row.shared and ((o and o.incomplete and not o.laggard)
            or (not o and row.unreported and row.unreported > 0)) then
            -- Questie can give us one line per ingredient. A single hint on
            -- the main objective is enough when we only know who has it.
            if primary and not note then return color(SILVER, sharedWith(row)) end
        elseif not row.mine and not row.shared then
            detail = peerStep(row, o, focus)
        else
            detail = progress(row, o, index == nil and not self.preview)
        end
    end
    if self.settings.inline and detail and (row.partial or (o and o.incomplete and o.laggard)) then
        detail = detail .. color(SILVER, " *")
    end
    if note and detail then return note .. color(SILVER, "  ·  ") .. detail end
    if note or detail then return note or detail end
    if focus and not index then return color(YELLOW, "Next for party") end
end

function ns:SampleText(row)
    local o = row.main
    local v = o and o.values[row.players[1].key]
    local personal = v and color(objectiveColor(v.have, v.need), v.text .. " " .. o.label)
    local party = self:PartyText(row, nil)
    if personal and party then return personal .. "\n" .. party end
    return personal or party or row.explanation or row.reason
end

-- One line per quest, even when the map shows several of its objectives.
function ns:TurnInText(row, skipIndex)
    if not row.hasTurnIns then return end
    local names = {}
    for i, p in ipairs(row.players) do
        if p.turnedIn and i ~= skipIndex then
            names[#names + 1] = personalName(p, i)
        end
    end
    if #names > 0 then return color(GREEN, "Already turned in") .. "  ·  " .. table.concat(names, ", ") end
end

-- Synced counters carry slot numbers. Resolve missing wording only when
-- displaying a tooltip or menu, without changing any player's snapshot.
local function objectiveLabels(row)
    if not ns.preview and ns.Adapter and ns.Adapter.ObjectiveLabels then
        return ns.Adapter:ObjectiveLabels(row)
    end
end

local function playerLine(p, row, labels)
    if p.turnedIn then return color(GREEN, "Already turned in") end
    if not p.quest then return p.classReason or p.state end
    if p.source == "membership" then return "On quest  ·  No counts" end
    local counts = {}
    for _, o in ipairs(row.objectives) do
        local v = o.values[p.key]
        if v then
            local label = row.explanation and not row.shared and ((labels and labels[o.index] or o.label) .. " ") or ""
            counts[#counts + 1] = label .. color(objectiveColor(v.have, v.need), v.text)
        end
    end
    if #counts == 0 or p.quest.ready then
        counts[#counts + 1] = p.quest.ready and color(GREEN, "Ready") or p.state
    elseif p.source == "questie" then
        counts[#counts + 1] = "*"
    end
    return table.concat(counts, "   ")
end

local function coverage(row)
    if not row.partial then return end
    if row.unreported and row.unreported > 0 then
        if row.unreported == row.holders - 1 and row.mine then
            return "Teammate counts unavailable. Questie Together can sync them."
        end
        return "* Totals include only players with counts."
    end
    local unknown = false
    for _, p in ipairs(row.players) do
        if p.quest and p.source == "questie" then return "* Counts reported by Questie can lag." end
        if not p.quest and not p.turnedIn and not p.pastStep and p.state ~= "Not in log" then unknown = true end
    end
    if row.chain and not unknown then return end
    return "* Progress is unknown for some party members."
end

local function showObjectives(row)
    if row.explanation and not row.shared then return false end
    return not row.unreported or row.unreported == 0 or row.holders - row.unreported >= 2
end

local function expanded()
    return not not read(IsShiftKeyDown)
end

-- Membership comes from the active quest on each step, independently
-- of whose prerequisites were used to find the route.
local function occupants(source, details)
    if not source then return end
    local names, ready = {}, 0
    for i, p in ipairs(source.players) do
        if p.quest then
            local name = personalName(p, i)
            if p.quest.ready then
                ready = ready + 1
                if details then name = name .. color(GREEN, " (Ready)") end
            end
            names[#names + 1] = name
        end
    end
    if not names[1] then return end
    local peers = #names - (source.mine and 1 or 0)
    local text = table.concat(names, ", ")
    if not details then
        if peers > 1 then
            text = (source.mine and (names[1] .. " + ") or "") .. color(WHITE, peers .. " teammates")
        end
        if ready > 0 then
            text = text .. color(GREEN, ready == #names and " (Ready)" or (" (" .. ready .. " ready)"))
        end
    end
    return text, peers > 1
end

-- Follow occupied destinations first. A retained route already includes
-- its last step, even when nobody in the party still holds that quest.
local function partyRoute(row)
    local steps, seen = {}, {}
    local function add(step)
        if seen[step.id] then return end
        seen[step.id] = true
        steps[#steps + 1] = step
    end
    while row and not seen[row.id] do
        if not row.chain then add(row) break end
        for _, step in ipairs(row.chain.steps) do add(step) end
        if row.retained then return steps, row end
        row = ns.byID[row.nextID]
    end
    return steps
end

local function addChain(tip, row, details)
    local steps, retained = partyRoute(row)
    local earlier, later = 0, 0
    if ns.Adapter and ns.Adapter.ChainContext then
        steps, earlier, later = ns.Adapter:ChainContext(steps)
    end
    -- A teammate may be further back than the quest being hovered.
    -- Never collapse an occupied step or renumber the route on Shift.
    local hidden = 0
    if not details then
        for i = 1, earlier do
            if ns.byID[steps[i].id] then break end
            hidden = i
        end
    end
    if tip.AddDoubleLine then
        tip:AddDoubleLine("Quest chain", "On this step", 1, .82, 0, .75, .75, .75)
    else
        tip:AddLine("Quest chain", 1, .82, 0)
    end
    if hidden > 0 then
        tip:AddLine("   " .. hidden .. (hidden == 1 and " earlier step" or " earlier steps"), .75, .75, .75)
    end
    local grouped = false
    local profile = Questie and Questie.db and Questie.db.profile
    local titles = {}
    for i = hidden + 1, #steps do
        local title = steps[i].title
        titles[title] = (titles[title] or 0) + 1
    end
    for number = hidden + 1, #steps do
        local step = steps[number]
        local source = step.id == row.id and row or ns.byID[step.id]
        local title = ns:QuestTitle(source or step, true)
        local repeated = titles[step.title] > 1 and not step.npc
        if (step.showID or repeated) and not (profile and profile.showQuestIDs and profile.showQuestIDs.tooltip) then
            title = title .. color(SILVER, " (#" .. step.id .. ")")
        end
        local left = "   " .. color(SILVER, number .. ".") .. " " .. title
        local right, many = occupants(source, details)
        grouped = grouped or many
        if right and tip.AddDoubleLine and not (many and details) and #step.title <= 36 then
            tip:AddDoubleLine(left, right, .93, .93, .93, 1, 1, 1)
        elseif right and (many and details or #step.title > 36) then
            tip:AddLine(left, .93, .93, .93, true)
            tip:AddLine("       " .. right, .93, .93, .93, true)
        else
            tip:AddLine(left .. (right and (color(SILVER, "  ·  ") .. right) or ""), .93, .93, .93, true)
        end
        if step.npc then tip:AddLine("       Turn in to " .. step.npc, .75, .75, .75, true) end
    end
    if retained then
        local text = retained.explanation
        if later > 0 then
            text = retained.players[retained.finisherIndex].name .. " turned in " .. retained.chain.target .. "."
        end
        tip:AddLine("   " .. color(GREEN, text), .93, .93, .93, true)
    end
    return grouped, hidden > 0
end

local function counterLine(tip, label, value, hue)
    local count = color(hue, value)
    if #label > 36 or label:find("\n", 1, true) then
        -- Double lines cannot wrap. Keep a long label with its counter.
        tip:AddLine(count .. "   " .. label, .93, .93, .93, true)
    elseif tip.AddDoubleLine then
        tip:AddDoubleLine(label, count, .93, .93, .93, 1, 1, 1)
    else
        tip:AddLine(label .. "   " .. count, .93, .93, .93, true)
    end
end

-- Keep the roster in the same order under every objective, including
-- players with equal counts and players who already have credit.
local function addObjective(tip, row, o, names, labels)
    local label = labels and labels[o.index] or o.label
    if o.count then
        local partial = o.reporting < row.holders
        local hue = (o.countComplete or o.complete) and GREEN or partial and SILVER or objectiveColor(o.have, o.need)
        counterLine(tip, label, o.count .. (partial and " *" or ""), hue)
    elseif not row.shared then
        -- A single player can have a usable counter for a quest event
        -- even when that event has no meaningful party total.
        local _, v = next(o.values)
        counterLine(tip, label, v and v.text or "?", o.complete and GREEN or WHITE)
    elseif o.incomplete and o.finished == 0 then
        counterLine(tip, label, "Partial", SILVER)
    else
        counterLine(tip, label, o.finished .. "/" .. o.reporting .. " done",
            (o.countComplete or o.complete) and GREEN or WHITE)
    end
    if not names then return end
    for i, p in ipairs(row.players) do
        local v = o.values[p.key]
        if v then
            local name = names[i]
            local count = color(v.done and GREEN or SILVER, v.text)
            if tip.AddDoubleLine then
                tip:AddDoubleLine("   " .. name, count, .75, .75, .75, 1, 1, 1)
            else
                -- Single-column hosts can still align counts at the left edge.
                tip:AddLine("   " .. count .. "   " .. name, .75, .75, .75, false)
            end
        end
    end
end

local function addSummary(tip, row, mode)
    local nativeProgress = mode == "native"
    local singleReporter = mode == "standalone" and row.main and row.shared and row.holders - row.unreported == 1
    local details, grouped, earlier = expanded(), false, false
    local labels = not nativeProgress and objectiveLabels(row)
    if row.explanation and not row.chain then
        tip:AddLine("   " .. row.explanation, .93, .93, .93, true)
    end
    if row.chain and mode == "standalone" and not row.shared then
        local i = row.chain.index
        local p = row.players[i]
        if p.quest and not p.quest.ready and row.main then
            local heading = i == 1 and "Your progress" or (personalName(p, i) .. "'s progress")
            tip:AddLine(heading, 1, .82, 0, true)
            for _, o in ipairs(row.objectives) do addObjective(tip, row, o, nil, labels) end
        end
    elseif not nativeProgress and showObjectives(row) then
        if row.chain and row.main then tip:AddLine("Party progress", 1, .82, 0) end
        local names
        if row.shared and (not row.chain or details or (row.mine and row.holders == 2)) then
            names = {}
            for i, p in ipairs(row.players) do
                if p.quest then names[i] = personalName(p, i) end
            end
        end
        for _, o in ipairs(row.objectives) do addObjective(tip, row, o, names, labels) end
    elseif singleReporter then
        -- Membership alone is not a party count. Label the local counters
        -- instead of leaving a row of fractions with no objective names.
        for i, p in ipairs(row.players) do
            if p.quest and p.source ~= "membership" then
                tip:AddLine(i == 1 and "Your progress" or personalName(p, i), 1, .82, 0)
                for _, o in ipairs(row.objectives) do
                    local v = o.values[p.key]
                    if v then counterLine(tip, labels and labels[o.index] or o.label, v.text, objectiveColor(v.have, v.need)) end
                end
            end
        end
    elseif not nativeProgress and row.mine and row.shared and not row.chain then
        tip:AddLine(sharedWith(row), .93, .93, .93, true)
    end
    if row.chain then grouped, earlier = addChain(tip, row, details) end
    local detail = ns.Priority and ns.Priority:Describe(row, not details)
    if detail then tip:AddLine(detail, .8, .8, .8, true) end
    if row.requested then tip:AddLine(row.requested .. " asked to share", 1, .82, 0, true) end
    local hint = not nativeProgress and not singleReporter and coverage(row)
    if hint then tip:AddLine(hint, .75, .75, .75, true) end
    if earlier then
        tip:AddLine("Shift for full chain and details", .65, .65, .65)
    elseif mode == "standalone" and not details and (grouped or (row.order and not row.outOfArea
        and row.category ~= 2 and (row.distance or (row.risk or 0) > 0))) then
        tip:AddLine("Shift for details", .65, .65, .65)
    end
end

-- Native tracker and quest log tooltips already have a title and objectives.
function ns.AddPartySummary(tip, row, nativeProgress)
    local history = ns:TurnInText(row, row.finisherIndex)
    if row.classNote then tip:AddLine(row.classNote, 1, .82, 0, true) end
    if (history or row.levelNote or row.classNote) and not (row.explanation or row.shared or row.requested) then
        if row.levelNote then tip:AddLine("   " .. row.levelNote, .8, .8, .8, true) end
        if history then tip:AddLine("   " .. history, .93, .93, .93, true) end
        return
    end
    if not nativeProgress or row.explanation then
        tip:AddLine(" ")
        if not row.chain then tip:AddLine(row.explanation and not row.shared and "Quest chain" or "Party progress", 1, .82, 0) end
    end
    addSummary(tip, row, nativeProgress and "native")
    if history then tip:AddLine("   " .. history, .93, .93, .93, true) end
end

-- Standalone tooltips and menus name a blocked player's requirement
-- directly. A separate heading is useful only if no such line is shown.
local function classHeading(row)
    if not row.classNote then return end
    for _, p in ipairs(row.players) do
        if p.classReason then return end
    end
    return row.classNote
end

-- Standalone map/party entries and Questie's public party tooltip share
-- one layout. Keep statuses that aren't conveyed by the counters.
local function partyBody(tip, row)
    local allReady = row.ready and row.all and row.shared
    local class = row.explanation and row.classNote or classHeading(row)
    if class then tip:AddLine(class, 1, .82, 0, true) end
    if row.chain and row.turnedIn then
        tip:AddLine("You already turned this in.", .16, 1, .16)
    end
    if allReady then
        tip:AddLine("Party ready to turn in", .16, 1, .16)
    elseif not row.explanation and row.main and showObjectives(row) then
        if row.shared then
            tip:AddLine(row.mine and ns:IsPriority(row) and "Next for the party" or "Party progress", 1, .82, 0)
        elseif not row.mine then
            for i, p in ipairs(row.players) do
                if p.quest then tip:AddLine(personalName(p, i), .93, .93, .93) end
            end
        end
    end
    addSummary(tip, row, "standalone")
    if allReady or (row.chain and not expanded()) then return end
    for i, p in ipairs(row.players) do
        -- The explanation already names the only holder of this step.
        -- Keep useful counts, without repeating their name or "Active".
        if row.explanation and not row.shared and not p.turnedIn then
            if not row.chain and p.quest and (p.quest.ready or row.main) then
                tip:AddLine("   " .. playerLine(p, row), .93, .93, .93, true)
            end
        elseif i ~= row.finisherIndex and not (row.chain and (i == 1 or (p.quest and p.source ~= "membership"))) then
            local state
            if not p.quest and (p.turnedIn or not row.explanation) then
                state = playerLine(p, row)
            elseif p.quest and p.quest.ready then
                state = color(GREEN, "Ready to turn in")
            elseif p.quest and (not row.main or p.source == "membership") then
                state = playerLine(p, row)
            end
            if state then tip:AddLine("   " .. personalName(p, i) .. "  ·  " .. state, .75, .75, .75, true) end
        end
    end
end

local partyTip
function ns:ShowTooltip(frame, row, refresh)
    local tip = GameTooltip
    if not row or not tip then return end
    tip:SetOwner(frame, "ANCHOR_LEFT")
    -- A folded journal may have no row tooltip between a native map title
    -- and our badge. Explicitly discard the previous owner's cached card
    -- before supplying our own lines to DaylightUI's Rich renderer.
    if tip.ClearLines then tip:ClearLines() end
    -- SetText can show the title before the counters exist. Like DaylightUI's
    -- own map pins, build the whole tooltip before its first Show.
    tip:AddLine(self:QuestTitle(row, true), 1, 1, 0)
    partyBody(tip, row)
    tip:Show()
    partyTip = {owner = frame, id = row.id, session = self.session, preview = self.preview,
        details = expanded(), refresh = refresh}
end

-- Redraw only tooltips we opened ourselves. Native hosts own their
-- repaint cycle and may have protected lines we must not replace.
function ns:TooltipModifierChanged()
    local last, tip = partyTip, GameTooltip
    if not last or last.session ~= self.session or last.preview ~= self.preview
        or not (self.active or self.preview) or last.details == expanded() then return end
    if not tip or (tip.IsForbidden and tip:IsForbidden()) or not tip:IsShown() or tip:GetOwner() ~= last.owner then return end
    local data = tip.GetTooltipData and tip:GetTooltipData()
    if (issecretvalue and issecretvalue(data)) or data ~= nil then return end
    local row = self.byID[last.id]
    if not row then return end
    if last.refresh then last.refresh(last.owner, row) else self:ShowTooltip(last.owner, row) end
end

local function plainLabel(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""):match("^%s*(.-)%s*$"))
end

-- Inspect the whole tooltip before moving any lines. A right column could
-- belong to another addon and must stay beside its original left column.
local function trackerLines(tip)
    local lines = {}
    for i = 1, tip:NumLines() do
        local right = tip.GetRightLine and tip:GetRightLine(i) or _G["QuestieTrackerQuestTooltipTextRight" .. i]
        if right and (not right.IsShown or right:IsShown()) then
            local text = right:GetText()
            if (issecretvalue and issecretvalue(text)) or (text and text ~= "") then return end
        end
        local field = tip.GetLeftLine and tip:GetLeftLine(i) or _G["QuestieTrackerQuestTooltipTextLeft" .. i]
        if not field and i == 1 then return lines end -- Append-only host.
        local text = field and read(field.GetText, field)
        if type(text) ~= "string" then return end
        local label, name = text:match("^%s+(.+)|r %((.+)|r%)$")
        lines[i] = {field = field, text = text, label = label and plainLabel(label), name = name and plainLabel(name)}
    end
    return lines
end

-- Questie interleaves each player's first objective, then their second.
-- Move "Not on quest" below the objectives, before the share shortcut.
local function orderPartyLines(lines)
    local missing = plainLabel(QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST or "Not on quest")
    local fields, active, absent = {}, {}, {}
    local hasProgress = false
    for i = 2, #lines do
        local line = lines[i]
        local field, text, label = line.field, line.text, line.label
        if not label then break end
        if not field.SetText then return true end
        if label == missing or label == "Not on quest" then
            absent[#absent + 1] = text
        else
            hasProgress = true
            if #absent > 0 then active[#active + 1] = text end
        end
        if #absent > 0 then fields[#fields + 1] = field end
    end
    -- Only write after checking the entire block, starting at the first gap.
    if #active > 0 then
        for i, field in ipairs(fields) do
            field:SetText(active[i] or absent[i - #active])
        end
    end
    return hasProgress
end

-- Only replace Questie's manually rendered party lines when every public
-- counter agrees with the snapshot. A newer native report, another addon's
-- text or a different tooltip layout must survive the next Show unchanged.
local function trackerLayout(lines, row)
    if not row.shared or not row.main or #lines < 3 or row.unreported > 0 then return end
    local expected, seen = {}, {}
    for i, p in ipairs(row.players) do
        local m = ns.members[i]
        if not m or m.ambiguous or m.key ~= p.key then return end
        expected[m.name] = p
        expected[m.key] = p
        if m.qualified then expected[m.qualified] = p end
    end
    local shortcut
    local missing = plainLabel(QUEST_PROGRESS_TOOLTIP_QUEST_NOT_ON_QUEST or "Not on quest")
    for i = 2, #lines do
        local line = lines[i]
        if i == #lines and plainLabel(line.text):match("^%(.+%)$") then
            shortcut = line.text
        else
            local label, p = line.label, expected[line.name]
            if not p then return end
            local index = (seen[p] or 0) + 1
            seen[p] = index
            if not p.quest then
                if index ~= 1 or label ~= missing then return end
            elseif p.quest.ready then
                local translate = ns:Module("l10n")
                if index ~= 1 or label ~= (translate and translate("Quest Complete!") or "Quest Complete!") then return end
            else
                local o = row.objectives[index]
                local v = o and o.values[p.key]
                if not v or not v.have or not o.count then return end
                local goal = plainLabel(o.label)
                if label ~= v.text .. " " .. goal and label ~= goal .. ": " .. v.text
                    and label ~= goal .. " " .. v.text then return end
            end
        end
    end
    for _, p in ipairs(row.players) do
        if p.quest and seen[p] ~= (p.quest.ready and 1 or #row.objectives) then return end
    end
    return lines[1].text, shortcut
end

-- Questie repaints this tooltip on a timer. Add the summary once per paint.
local lastTip, writing, stamp, hooks = nil, false, nil, {}
local function enrich(tip)
    if writing or not ns.active or not ns.settings.inline or (tip.IsForbidden and tip:IsForbidden())
        or not tip:IsShown() then return end
    local owner = tip:GetOwner()
    local q = owner and owner.Quest
    local data = ns:Module("TrackerData")
    if not q or not data or not data.GetQuest or data.GetQuest(q.Id) ~= q then return end
    local row = ns.byID[q.Id]
    if not row or not row.mine then return end
    if stamp and stamp.owner == owner and stamp.row == row and stamp.size == tip:NumLines() then return end
    -- SetQuestPartyProgress owns secure tooltip data. Don't inspect its text.
    if tip.GetTooltipData then
        local native = tip:GetTooltipData()
        if (issecretvalue and issecretvalue(native)) or native ~= nil then return end
    end
    local lines = trackerLines(tip)
    if not lines then return end
    local title, shortcut, nativeProgress
    if tip.SetText then title, shortcut = trackerLayout(lines, row) end
    if not title then nativeProgress = orderPartyLines(lines) end
    if not (row.shared or row.requested or row.explanation or row.hasTurnIns or row.levelNote or row.classNote) then return end
    writing = true
    local rendered = pcall(function()
        if title then
            tip:SetText(title)
            partyBody(tip, row)
            if shortcut then tip:AddLine(shortcut) end
        else
            ns.AddPartySummary(tip, row, nativeProgress)
        end
        stamp = {owner = owner, row = row, size = tip:NumLines()}
        tip:Show()
    end)
    if not rendered and title then
        -- An incompatible tooltip method must not leave a title-only frame.
        pcall(function()
            tip:SetText(title)
            for i = 2, #lines do tip:AddLine(lines[i].text, .93, .93, .93, false) end
            tip:Show()
        end)
    end
    writing = false
end

local function observeTooltip()
    local tip = QuestieTrackerQuestTooltip
    if not tip or not tip.GetOwner or not tip.NumLines then return end
    if lastTip ~= tip then
        lastTip = tip
        hooksecurefunc(tip, "Show", function() pcall(enrich, tip) end)
        if tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipCleared", function() stamp = nil end) end
    end
    pcall(enrich, tip)
end

local function title(text) return {isTitle = true, text = text} end
local function divider() return {isDivider = true} end

local function command(row, text, run)
    local token, id = ns.session, row.id
    return {text = text, func = function()
        local current = ns.byID[id]
        if ns.session == token and current and (ns.preview or ns.active) then run(current) end
    end}
end

local function actions(row)
    local entries = {title(ns:QuestTitle(row))}
    local class = classHeading(row)
    if class then entries[#entries + 1] = title(class) end
    local labels = objectiveLabels(row)
    local detail = ns.Priority and ns.Priority:Describe(row, not expanded())
    if detail then entries[#entries + 1] = title(detail) end
    if row.explanation then entries[#entries + 1] = title(row.explanation) end
    if row.requested then entries[#entries + 1] = title(row.reason) end
    if showObjectives(row) then
        for _, o in ipairs(row.objectives) do
            entries[#entries + 1] = title(color(WHITE, (labels and labels[o.index] or o.label) .. "   " .. o.summary))
        end
    end
    for i, p in ipairs(row.players) do
        entries[#entries + 1] = title(personalName(p, i) .. "   " .. color(SILVER, playerLine(p, row, labels)))
    end
    local hint = coverage(row)
    if hint then entries[#entries + 1] = title(color(SILVER, hint)) end
    if ns.active and row.mine and row.shared and ns.Tracker and ns.Tracker.Exclusion then
        local reason = ns.Tracker:Exclusion(row)
        if reason then entries[#entries + 1] = title(color(SILVER, reason)) end
    end
    entries[#entries + 1] = divider()
    if ns.PartyFocus and (ns.preview or not row.mine) then
        local focused = ns.PartyFocus:IsFocused(row)
        local label = ns.preview and "Focus preview quest" or "Focus on map"
        entries[#entries + 1] = command(row, focused and "Clear party focus" or label, function(current)
            if ns.preview or not current.mine then ns.PartyFocus:Toggle(current) end
        end)
    end
    local pinned = ns.PartyFocus:IsPinned(row.id)
    entries[#entries + 1] = command(row, pinned and "Unpin party goal" or "Pin party goal", function(current)
        if current.mine == row.mine then ns:SetPartyPin(current, not pinned) end
    end)
    if ns.active and row.mine then
        entries[#entries + 1] = command(row, "Offer to party", function(current)
            if current.mine and ns.active then ns:Offer(current.id) end
        end)
    elseif ns.active and not row.mine then
        local ask = command(row, "Ask party", function(current)
            if current.mine or current.turnedIn or current.players[1].classReason or not ns.active then return end
            local _, message = ns.Sync:Ask(current.id)
            ns:Print(message)
        end)
        ask.disabled = row.turnedIn or row.players[1].classReason ~= nil or not ns.transport or not ns.members[1].complete
        entries[#entries + 1] = ask
    end
    return entries
end

local function different(row)
    if row.partial or row.holders < #row.players or (row.finished > 0 and not row.ready) then return true end
    for _, o in ipairs(row.objectives) do
        if o.incomplete then return true end
        local last
        for _, v in pairs(o.values) do
            if last and last ~= v.text then return true end
            last = v.text
        end
    end
end

-- Group long lists by range instead of chaining menus off the screen.
local function list(filter)
    local entries = {}
    for _, row in ipairs(ns.rows) do
        if not filter or filter(row) then
            local label = ns:QuestTitle(row)
            if row.requested then label = label .. "  (requested)" end
            if ns.PartyFocus:IsPinned(row.id) then label = label .. "  (pinned)" end
            if row.main and row.main.count then label = label .. "   " .. color(SILVER, row.main.count) end
            entries[#entries + 1] = command(row, label, function(current)
                local session, id = ns.session, current.id
                C_Timer.After(0, function()
                    if ns.session == session and ns.byID[id] then ns:Open(id) end
                end)
            end)
        end
    end
    if #entries == 0 then entries[1] = title("No matching quests") end
    if #entries <= 12 then return entries end
    local ranges = {}
    for i = 1, #entries, 12 do
        local last = math.min(i + 11, #entries)
        ranges[#ranges + 1] = {text = i .. " - " .. last, menuList = {unpack(entries, i, last)}}
    end
    return ranges
end

local function allQuests()
    local menus = {title(ns.preview and "Party quests (Preview)" or "Party quests")}
    local row = suggested()
    for _, r in ipairs(ns.rows) do if r.requested then row = r break end end
    if row then
        local label = ns:QuestTitle(row)
        if row.rank == 1 and row.mine and not row.requested then
            label = label .. "  ·  " .. row.reason
        else
            label = row.reason .. "  " .. label
        end
        menus[#menus + 1] = {text = label, menuList = actions(row)}
        menus[#menus + 1] = divider()
    end
    if next(ns.pins) then
        menus[#menus + 1] = {text = "Pinned quests", menuList = list(function(r) return ns.PartyFocus:IsPinned(r.id) end)}
    end
    menus[#menus + 1] = {text = "Shared quests", menuList = list(function(r) return r.shared end)}
    menus[#menus + 1] = {text = "Different progress", menuList = list(different)}
    menus[#menus + 1] = {text = "All party quests", menuList = list()}
    menus[#menus + 1] = divider()
    menus[#menus + 1] = {text = "Prioritize earlier steps", checked = function() return ns.settings.priority == "catchup" end,
        func = function() ns.Config:Set("priority", ns.settings.priority == "catchup" and "shared" or "catchup") end}
    if ns.preview then
        menus[#menus + 1] = {text = "End preview", func = function() if ns.preview then ns:Preview() end end}
    else
        menus[#menus + 1] = {text = "Refresh party progress", func = function() ns.Config:Command("resync") end}
        menus[#menus + 1] = {text = "Stop sharing", func = function() ns.Config:Command("stop") end}
    end
    menus[#menus + 1] = {text = "Move notifications", disabled = not ns.settings.toasts,
        func = function() ns.Alerts:Move() end}
    menus[#menus + 1] = {text = "Party settings", func = function() ns.Config:Open() end}
    return menus
end

local function overview()
    local session = ns.session
    return {text = "Party quests", func = function()
        C_Timer.After(0, function() if ns.session == session then ns:Open() end end)
    end}
end

local function addPartyMenu(menu, quest)
    if not ns.active or not quest or type(menu) ~= "table" then return end
    local row = ns.byID[quest.Id]
    if not row or not row.mine then return end
    local items = actions(row)
    items[#items + 1] = overview()
    menu[#menu + 1] = {text = "Party progress", menuList = items}
end

function ns:ConnectMenus()
    if not hooksecurefunc or InCombatLockdown() then return end
    local function hook(module, method, callback)
        local owner = self:Module(module)
        if owner and type(owner[method]) == "function" and not hooks[owner] then
            hooks[owner] = pcall(hooksecurefunc, owner, method, function(...) pcall(callback, ...) end)
        end
    end
    hook("TrackerMenu", "addLinkToChatOption", addPartyMenu)
    hook("TrackerQuestTooltip", "Show", observeTooltip)
end

function ns:Open(id, anchor)
    if not self.active and not self.preview then
        self:Print("Join a party or try /qtg preview. Use /qtg options for party settings.")
        return
    end
    local row = id and self.byID[id]
    local builder = self:Module("QuestieMenuBuilder")
    if builder and type(builder.Show) == "function" then
        local entries = row and actions(row) or allQuests()
        if row then entries[#entries + 1] = overview() end
        if pcall(builder.Show, entries, anchor, "TOPRIGHT", "TOPLEFT") then return end
    end
    -- An unsupported host must never spawn a replacement tracker.
    for _, r in ipairs(row and {row} or self.rows) do
        self:Print(r.title .. "  " .. r.summary)
    end
end

function ns:ClearDetails()
    stamp = nil
    self.session = {}
end
