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

local function personalName(p, index, label)
    label = label or p.name
    local member = ns.members[index]
    if member and not ns.preview and UnitClass and RAID_CLASS_COLORS then
        local ok, _, token = pcall(UnitClass, member.unit)
        local class = ok and not (issecretvalue and issecretvalue(token)) and token and RAID_CLASS_COLORS[token]
        if class and class.colorStr then return color("|c" .. class.colorStr, label) end
    end
    return color(WHITE, label)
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
local function progress(row, o, hue, hidden)
    if not o then
        if row.ready then return color(GREEN, "Party ready") end
        if row.finished > 0 then return color(hue, row.finished .. " of " .. row.holders .. " ready") end
        return
    end
    local reporting = o.reporting or row.holders
    if o.count and o.kind == "item" then
        local partial = reporting < row.holders or (row.partial and reporting < #row.players)
        local label = partial and (reporting .. " players  ") or "Party total "
        return color(hue, label) .. partyCount(o)
    end
    if o.kind == "monster" and o.finished > 0 and reporting - o.finished > 1 then
        return color(hue, (reporting - o.finished) .. " players still need kills")
    end
    if o.laggard and o.remaining and (o.kind == "monster" or o.incomplete) then
        local need = o.laggard == "You" and " need " or " needs "
        local unit = ""
        if hidden and o.kind == "monster" then unit = o.remaining == 1 and " kill" or " kills" end
        return color(hue, o.laggard .. need .. o.remaining .. " more" .. unit)
    end
    if o.kind == "monster" then
        if o.complete and not row.partial then return color(GREEN, "All " .. row.holders .. " done") end
        -- Repeating 3/5 under a personal 3/5 adds no information.
        if o.inStep and not row.partial then return end
        return color(hue, "Party progress ") .. partyCount(o)
    end
    if not o.incomplete then return color(o.countComplete and GREEN or hue, o.finished .. " of " .. reporting .. " done") end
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
            detail = progress(row, o, focus and not note and YELLOW or SILVER, index == nil and not self.preview)
        end
    end
    if self.settings.inline and detail and (row.partial or (o and o.incomplete and o.laggard)) then
        detail = detail .. color(SILVER, " *")
    end
    if note and detail then return note .. color(SILVER, "  ·  ") .. detail end
    if note or detail then return note or detail end
    if focus then return color(YELLOW, "Next for party") end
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

local function playerLine(p, row)
    if p.turnedIn then return color(GREEN, "Already turned in") end
    if not p.quest then return p.state end
    if p.source == "membership" then return "On quest  ·  No counts" end
    local counts = {}
    for _, o in ipairs(row.objectives) do
        local v = o.values[p.key]
        if v then
            local label = row.explanation and not row.shared and (o.label .. " ") or ""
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

-- The last quest is the rendezvous, not another prerequisite. Keep it
-- separate from the steps that the player still needs to turn in.
local function addChain(tip, row)
    local chain = row.chain
    tip:AddLine("Quest chain", 1, .82, 0)
    for i, step in ipairs(chain.steps) do
        local text = "   " .. color(SILVER, i .. ".") .. " " .. color(WHITE, step.title)
        if step.showID then text = text .. color(SILVER, " (#" .. step.id .. ")") end
        if step.active then
            text = text .. color(SILVER, "  ·  ") .. (step.ready and color(GREEN, "Ready") or color(YELLOW, "In progress"))
        end
        tip:AddLine(text, .93, .93, .93, true)
        if step.npc then tip:AddLine("       Turn in to " .. step.npc, .75, .75, .75, true) end
    end
    if row.retained then
        tip:AddLine("   " .. color(GREEN, row.explanation), .93, .93, .93, true)
    else
        local join = chain.index == 1 and ("Join " .. chain.ahead) or (row.catchup .. " joins " .. chain.ahead)
        tip:AddLine("   " .. join .. " on " .. color(YELLOW, chain.target), .93, .93, .93, true)
    end
end

-- Counters belong to the objective above the names. A single column of
-- fractions per player is hard to match back to the right objective.
local function counterLine(tip, label, value, hue, each)
    local count = color(hue, value)
    if each then count = color(SILVER, each .. " each  ·  ") .. count end
    if #label > 36 or label:find("\n", 1, true) then
        -- Double lines cannot wrap. Keep a long label with its counter.
        tip:AddLine(count .. "   " .. label, .93, .93, .93, true)
    elseif tip.AddDoubleLine then
        tip:AddDoubleLine(label, count, .93, .93, .93, 1, 1, 1)
    else
        tip:AddLine(label .. "   " .. count, .93, .93, .93, true)
    end
end

-- Keep names intact everywhere outside crowded tooltip lists. Count UTF-8
-- characters before adding colors, so an ellipsis never splits a character.
local function characters(text)
    local _, n = text:gsub("[^\128-\191]", "")
    return n
end

local function shortNames(row)
    local names, used = {}, {}
    for i, p in ipairs(row.players) do
        local first = p.name:match("^%S+") or p.name
        if #first > 10 and characters(first) > 10 then
            local starts = first:gmatch("()[^\128-\191]")
            for _ = 1, 9 do starts() end
            first = first:sub(1, starts() - 1) .. "…"
        end
        names[i] = first
        used[first] = (used[first] or 0) + 1
    end
    -- Include ready players in the collision check. A first name must
    -- identify one person even as the list of unfinished players changes.
    for i, name in ipairs(names) do
        if used[name] > 1 then names[i] = row.players[i].name end
    end
    return names
end

local function unfinished(row, o)
    local pending, each = {}, nil
    if not row.shared or o.complete or o.inStep then return pending end
    for i, p in ipairs(row.players) do
        local v = o.values[p.key]
        local obj = p.quest and p.quest.objectives[o.index]
        if v and not p.quest.ready and not (obj and obj.done) and (not v.have or v.have < v.need) then
            pending[#pending + 1] = {index = i, value = v}
            if #pending == 1 then each = o.count and v.have and v.text
            elseif each ~= v.text then each = nil end
        end
    end
    if #pending > 1 and (o.kind == "item" or each == o.count) then pending.each = each end
    return pending
end

-- Only combine lists when every objective has the same unfinished players
-- and each of those players has the same count on that particular objective.
local function commonList(row, lists)
    if row.partial or #lists < 2 or not lists[1].each then return end
    local first = lists[1]
    for i = 2, #lists do
        local other = lists[i]
        if not other.each or #other ~= #first then return end
        for j, entry in ipairs(other) do
            if entry.index ~= first[j].index then return end
        end
    end
    return first
end

-- Break long lists between players so a count stays with its name.
local function addNames(tip, row, pending, names)
    local parts, width = {}, 0
    local function flush()
        tip:AddLine("   " .. table.concat(parts, ",  "), .75, .75, .75, true)
        parts, width = {}, 0
    end
    for _, entry in ipairs(pending) do
        local i = entry.index
        local name = names[i]
        local suffix = pending.each and "" or " " .. entry.value.text
        local size = characters(name) + #suffix
        if width > 0 and width + size > 36 then flush() end
        parts[#parts + 1] = personalName(row.players[i], i, name) .. suffix
        width = width + size + 3
    end
    flush()
end

local function addObjective(tip, row, o, pending, names, common)
    if o.count then
        local partial = o.reporting < row.holders
        local hue = (o.countComplete or o.complete) and GREEN or partial and SILVER or objectiveColor(o.have, o.need)
        -- Kill progress already shows the shared minimum. Item progress
        -- is a party sum, so retain the individual quota next to it.
        counterLine(tip, o.label, o.count .. (partial and " *" or ""), hue, o.kind == "item" and pending.each)
    elseif not row.shared then
        -- A single player can have a usable counter for a quest event
        -- even when that event has no meaningful party total.
        local _, v = next(o.values)
        counterLine(tip, o.label, v and v.text or "?", o.complete and GREEN or WHITE)
    elseif o.incomplete and o.finished == 0 then
        counterLine(tip, o.label, "Partial", SILVER)
    else
        counterLine(tip, o.label, o.finished .. "/" .. o.reporting .. " done",
            (o.countComplete or o.complete) and GREEN or WHITE)
    end
    if common or #pending == 0 then return end
    if #pending == 1 and pending[1].value.have then
        local who, v = pending[1], pending[1].value
        local name = personalName(row.players[who.index], who.index)
        local detail = name .. (who.index == 1 and " need " or " needs ") .. (v.need - v.have)
        if not o.count or (o.kind == "item" and v.need > 1) then
            detail = detail .. "  (" .. v.text .. ")"
        end
        tip:AddLine("   " .. detail, .75, .75, .75, true)
    else
        addNames(tip, row, pending, names)
    end
end

local function addSummary(tip, row, mode)
    local nativeProgress = mode == "native"
    local singleReporter = mode == "standalone" and row.main and row.shared and row.holders - row.unreported == 1
    if row.chain then
        addChain(tip, row)
        if row.shared and not nativeProgress and not singleReporter then tip:AddLine("Party progress", 1, .82, 0) end
    elseif row.explanation then
        tip:AddLine("   " .. row.explanation, .93, .93, .93, true)
    end
    if not nativeProgress and showObjectives(row) then
        local lists, names = {}
        for i, o in ipairs(row.objectives) do
            lists[i] = unfinished(row, o)
            if #lists[i] > 0 and not names then names = shortNames(row) end
        end
        local common = commonList(row, lists)
        for i, o in ipairs(row.objectives) do addObjective(tip, row, o, lists[i], names, common) end
        if common then
            local label = #lists == 2 and "Still need both objectives" or "Still need all " .. #lists .. " objectives"
            tip:AddLine(label, 1, .82, 0)
            addNames(tip, row, common, names)
        end
    elseif singleReporter then
        -- Membership alone is not a party count. Label the local counters
        -- instead of leaving a row of fractions with no objective names.
        for i, p in ipairs(row.players) do
            if p.quest and p.source ~= "membership" then
                tip:AddLine(i == 1 and "Your progress" or personalName(p, i), 1, .82, 0)
                for _, o in ipairs(row.objectives) do
                    local v = o.values[p.key]
                    if v then counterLine(tip, o.label, v.text, objectiveColor(v.have, v.need)) end
                end
            end
        end
    elseif not nativeProgress and row.mine and row.shared then
        tip:AddLine(sharedWith(row), .93, .93, .93, true)
    end
    local detail = ns.Priority and ns.Priority:Describe(row)
    if detail then tip:AddLine(detail, .8, .8, .8, true) end
    if row.requested then tip:AddLine(row.requested .. " asked to share", 1, .82, 0, true) end
    local hint = not nativeProgress and not singleReporter and coverage(row)
    if hint then tip:AddLine(hint, .75, .75, .75, true) end
end

-- Native tracker and quest log tooltips already have a title and objectives.
function ns.AddPartySummary(tip, row, nativeProgress)
    local history = ns:TurnInText(row, row.finisherIndex)
    if (history or row.levelNote) and not (row.explanation or row.shared or row.requested) then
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

-- Standalone map/party entries and Questie's public party tooltip share
-- one layout. Keep statuses that aren't conveyed by the counters.
local function partyBody(tip, row)
    local allReady = row.ready and row.all and row.shared
    if allReady then
        tip:AddLine("Party ready to turn in", .16, 1, .16)
    elseif row.chain and not row.shared then
        local p = row.players[row.chain.index]
        if p.quest and not p.quest.ready and row.main then
            tip:AddLine("   " .. playerLine(p, row), .93, .93, .93, true)
        end
    elseif not row.explanation and row.main and showObjectives(row) then
        if row.mine and row.shared then
            tip:AddLine(ns:IsPriority(row) and "Next for the party" or "Party progress", 1, .82, 0)
        elseif not row.mine then
            local holders = {}
            for i, p in ipairs(row.players) do
                if p.quest then holders[#holders + 1] = personalName(p, i) end
            end
            tip:AddLine(table.concat(holders, ", "), .93, .93, .93, true)
        end
    end
    addSummary(tip, row, "standalone")
    if allReady then return end
    for i, p in ipairs(row.players) do
        -- The explanation already names the only holder of this step.
        -- Keep useful counts, without repeating their name or "Active".
        if row.explanation and not row.shared and not p.turnedIn then
            if not row.chain and p.quest and (p.quest.ready or row.main) then
                tip:AddLine("   " .. playerLine(p, row), .93, .93, .93, true)
            end
        elseif i ~= row.finisherIndex then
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

function ns:ShowTooltip(frame, row)
    if not row or not GameTooltip then return end
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:SetText(self:QuestTitle(row, true), 1, 1, 0)
    partyBody(GameTooltip, row)
    GameTooltip:Show()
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
    if not (row.shared or row.requested or row.explanation or row.hasTurnIns or row.levelNote) then return end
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
    local detail = ns.Priority and ns.Priority:Describe(row)
    if detail then entries[#entries + 1] = title(detail) end
    if row.explanation then entries[#entries + 1] = title(row.explanation) end
    if row.requested then entries[#entries + 1] = title(row.reason) end
    if showObjectives(row) then
        for _, o in ipairs(row.objectives) do
            entries[#entries + 1] = title(color(WHITE, o.label .. "   " .. o.summary))
        end
    end
    for i, p in ipairs(row.players) do
        entries[#entries + 1] = title(personalName(p, i) .. "   " .. color(SILVER, playerLine(p, row)))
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
            if current.mine or current.turnedIn or not ns.active then return end
            local _, message = ns.Sync:Ask(current.id)
            ns:Print(message)
        end)
        ask.disabled = row.turnedIn or not ns.transport or not ns.members[1].complete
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
