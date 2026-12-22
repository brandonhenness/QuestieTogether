local _, ns = ...
local Rows = {}
ns.QuestieRows = Rows

-- Use the actual title/objective FontString. Questie retains its own fonts,
-- scale, scrolling, hover, click targets, quest items and highlight behavior.
local applied, hooks = {}, setmetatable({}, {__mode = "k"})
local pinnedLines = {}

local function locked()
    return InCombatLockdown and InCombatLockdown()
end

local function plain(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function same(a, b)
    return a and b and math.abs(a - b) < .01
end

-- Questie 12.20 builds fresh display records for each draw. Its sorter sees
-- only visible quests and the renderer uses those same records. Change their
-- grouping after the sort, leaving tracker quests and their real zones intact.
-- Questie's zone buttons accept numeric keys. Zero is not a geographical
-- zone, so Zone Completion will not add a zone bar to this mixed group.
local PARTY = 0
local order, signature, installed = {}, "", false
local skipped = {}
local function markGroup(details)
    if signature == "" or type(details) ~= "table" then return end
    skipped = {}
    for id in pairs(order) do
        local d = details[id]
        if d and d.quest and d.quest.Id == id and d.isShown ~= false then
            d.zoneName = PARTY
        else
            skipped[id] = true
        end
    end
end

-- The item column has now been measured with the correct collapse state.
-- Only reorder IDs Questie actually passed to the renderer. Preserve the
-- selected Questie sort within each priority and throughout the other zones.
local function orderGroup(ids, details)
    if signature == "" or type(ids) ~= "table" or type(details) ~= "table" then return end
    local grouped, other, positions = {}, {}, {}
    for i, id in ipairs(ids) do
        if order[id] and details[id] and details[id].zoneName == PARTY then
            positions[id] = i
            grouped[#grouped + 1] = id
        else
            other[#other + 1] = id
        end
    end
    if #grouped == 0 then return end
    table.sort(grouped, function(a, b)
        if order[a] == order[b] then return positions[a] < positions[b] end
        return order[a] < order[b]
    end)
    for i, id in ipairs(grouped) do ids[i] = id end
    for i, id in ipairs(other) do ids[#grouped + i] = id end
end

local function labelGroup(options)
    if signature == "" or not options or options.key ~= PARTY then return end
    local pool, layout = ns:Module("TrackerLinePool"), ns:Module("TrackerLayout")
    local line = pool.GetCurrentLine()
    if not line or line.mode ~= "zone" or not line.expandZone or line.expandZone.zoneId ~= PARTY then return end
    local collapsed = Questie.db.char.collapsedZones[PARTY]
    line.label:SetText(collapsed and "|cFFC0C0C0Party quests +|r" or "|cFFC0C0C0Party quests|r")
    local width, margins = line.label:GetUnboundedStringWidth(), layout.GetMargins()
    line.expandZone:SetWidth(width)
    layout.UpdateWidth(width + margins.left + margins.right)
    layout.TrackLineWidth(width + margins.left)
end

local function installGrouping()
    if installed then return true end
    local stages = {
        {ns:Module("LineBuilder"), "AddHeader", labelGroup},
        {ns:Module("QuestSection"), "HasVisibleQuestItems", orderGroup},
        {ns:Module("Sorter"), "Sort", markGroup},
    }
    local layout, pool = ns:Module("TrackerLayout"), ns:Module("TrackerLinePool")
    if not (hooksecurefunc and pool and pool.GetCurrentLine and pool.GetHighestIndex and pool.GetLine and layout and layout.GetMargins
        and layout.UpdateWidth and layout.TrackLineWidth) then return false end
    for _, stage in ipairs(stages) do
        local owner, method, action = unpack(stage)
        if not owner or type(owner[method]) ~= "function" then return false end
        local seen = hooks[owner] or {}
        hooks[owner] = seen
        if not seen[method] then
            seen[method] = pcall(hooksecurefunc, owner, method, function(...)
                local ok, err = pcall(action, ...)
                if not ok then Rows.lastError = tostring(err) end
            end)
            if not seen[method] then return false end
        end
    end
    installed = true
    return true
end

-- The party can stay unchanged while Questie finishes loading a folded
-- zone or the player watches a quest. Retry only a formerly missing row
-- that now passes Questie's own visibility checks.
local function newlyVisible()
    if not next(skipped) then return false end
    local data, section = ns:Module("TrackerData"), ns:Module("QuestSection")
    if not (data and data.GetQuest and section and section.IsQuestShown and section.GetShownZoneId) then return false end
    local zone = section.GetShownZoneId()
    for id in pairs(skipped) do
        local quest = data.GetQuest(id)
        if quest and quest.IsComplete and section.IsQuestShown(id, quest, quest:IsComplete(), zone) then return true end
    end
    return false
end

-- A peer row and a native title share the same position in the party's
-- ordered list. Older snapshots still sort by priority and missed credit.
function Rows.Order(row)
    if row.order then return row.order end
    -- Without nearby sorting, compare the normal quest priority inside
    -- each group. Questie's own sort still breaks ties within a priority.
    local group = row.rank == 0 and 0 or (row.deferred and 2 or 1)
    local rank = row.normalRank or row.rank or 3
    return (group * 8 + rank) * 2 + (row.missedCredit and 0 or 1)
end

-- Only the relative order of native IDs affects Questie's own draw. A
-- peer-only goal can move between them without rebuilding any host rows.
-- Preserve ties so Questie's selected sort can still break them.
local function groupKey(ids, priority)
    table.sort(ids, function(a, b)
        if priority[a] == priority[b] then return a < b end
        return priority[a] < priority[b]
    end)
    local previous
    for i, id in ipairs(ids) do
        local position = priority[id]
        ids[i] = (position == previous and "=" or "/") .. id
        previous = position
    end
    return table.concat(ids)
end

function Rows:Group(rows)
    -- Tracker:Refresh or :Hide runs again on PLAYER_REGEN_ENABLED.
    if locked() then return end
    local priority, ids = {}, {}
    for _, row in ipairs(rows or {}) do
        if ns.PartyFocus:ShouldGroup(row) then
            priority[row.id] = Rows.Order(row)
            ids[#ids + 1] = row.id
        end
    end
    local key = groupKey(ids, priority)
    if key == signature then
        if key == "" then return end
        local ok, retry = pcall(newlyVisible)
        if not ok or not retry then return end
    end
    local tracker = ns:Module("QuestieTracker")
    if not tracker or not tracker.Update or not installGrouping() then return end
    order, signature, skipped = priority, key, {}
    -- A peer update can change grouping without changing our quest log.
    -- An ordinary count change only needs the lighter inline refresh.
    local ok, err = pcall(tracker.Update, tracker)
    if not ok then
        -- Retry on the next refresh even if the roster has not changed.
        self.lastError, signature = tostring(err), nil
    end
end

function Rows:PartyHeader()
    if not installed or ns.preview then return end
    local pool = ns:Module("TrackerLinePool")
    local count = pool and pool.GetHighestIndex() or 0
    for i = 1, count do
        local line = pool.GetLine(i)
        if line and line.mode == "zone" and line.expandZone and line.expandZone.zoneId == PARTY then
            local nextLine = i < count and pool.GetLine(i + 1)
            if nextLine and nextLine.mode == "quest" and nextLine.Quest and order[nextLine.Quest.Id] then
                return line, nextLine
            end
            return line
        end
    end
end

-- Questie already reserves the left slots for focus, voice-over, items
-- and expand. Its title ends before the scroll edge (30px right margin,
-- 10px line inset). Use that gutter without resizing or moving the label.
function Rows:TitlePin(line, row, margins, extra)
    if not ns.PinButton then return end
    if not row or not margins then return ns.PinButton:Detach(line) end
    -- A second quest item indents the entire title past the normal right
    -- edge. In that case use the 10px inset before the first native control.
    local doubleItem = line.altButton and line.altButton:IsShown()
    local size = doubleItem and 10 or math.min(14, margins.buttonSize or 14, (margins.right or 0) - (margins.left or 10) - 2)
    if size < 10 then return ns.PinButton:Detach(line) end
    local y = math.min(0, math.floor((size + 2 - (margins.buttonSize or size)) / 2))
    if doubleItem then
        return ns.PinButton:Attach(line, row, line, "TOPRIGHT", "TOPLEFT", 0, y, size)
    end
    return ns.PinButton:Attach(line, row, line.label, "TOPLEFT", "TOPRIGHT", 2 + (extra or 0), y, size)
end

local function clearPins(keep)
    for line, id in pairs(pinnedLines) do
        if not keep or keep[id] ~= line then
            ns.PinButton:Detach(line)
            pinnedLines[line] = nil
        end
    end
end

local function observe(pool)
    if locked() or not hooksecurefunc then return end
    local seen = hooks[pool] or {}
    hooks[pool] = seen
    if not seen.reset and type(pool.ResetLinesForChange) == "function" then
        seen.reset = pcall(hooksecurefunc, pool, "ResetLinesForChange", function()
            -- A new draw reuses the same buttons for unrelated entries. Their
            -- old labels and heights must never be restored on a different row.
            if pool.GetHighestIndex() == 0 then
                applied = {}
                clearPins()
            end
        end)
    end
    if not seen.progress and type(pool.UpdateQuestLines) == "function" then
        seen.progress = pcall(hooksecurefunc, pool, "UpdateQuestLines", function()
            if ns.active then ns:QueueLayout() end
        end)
    end
    if not seen.measure and type(pool.HideUnusedLines) == "function" then
        seen.measure = pcall(hooksecurefunc, pool, "HideUnusedLines", function()
            -- The width slider can call UpdateFormatting without a fresh
            -- draw. This is the last operation before native measurement.
            -- Never let a suffix feed the tracker's auto-width calculation.
            if next(applied) then Rows:Hide(true) end
        end)
    end
end

local function owns(line, record)
    return record and record.quest == line.Quest and record.mode == line.mode and record.label == line.label
end

-- ForeverQuestTint hooks SetText and remembers both the original and marked
-- title. Only trust that pair while the label still shows its exact output.
local function readLabel(line)
    local label = line.label
    local text = plain(label:GetText())
    if line.mode == "quest" and text and text == plain(label.fqtMarked) then
        local base = plain(label.fqtBase)
        if type(base) == "string" then return text, base end
    end
    return text
end

local function restoreText(record)
    -- Let the hook apply the current marker once to Questie's original title.
    record.label:SetText(record.unmarked or record.native)
end

local function restore(line, record)
    applied[line] = nil
    if not owns(line, record) then return false end
    local label = record.label
    local current, unmarked = readLabel(line)
    if record.rendered and (current == record.rendered or unmarked == record.rendered) then restoreText(record) end
    if not record.expanded then return false end
    if locked() then
        -- A second Hide or Refresh after PLAYER_REGEN_ENABLED releases space.
        applied[line] = record
        return false
    end
    if same(label:GetHeight(), record.labelHeight) then label:SetHeight(record.baseLabel) end
    if same(line:GetHeight(), record.lineHeight) then line:SetHeight(record.baseLine) end
    return true
end

local function reflow()
    local pool, tracker = ns:Module("TrackerLinePool"), ns:Module("QuestieTracker")
    if locked() or not (pool and pool.GetCurrentLine and tracker and tracker.UpdateHeight) then return end
    local last = pool.GetCurrentLine()
    local db = Questie and Questie.db
    if not (last and last.mode and db and db.char and db.char.isTrackerExpanded) then return end
    tracker:UpdateHeight()
    -- Questie removes the padding on the very last row each time it measures.
    if applied[last] then applied[last].lineHeight = last:GetHeight() end
end

local function setHeight(line, record, height)
    local lineHeight = same(record.labelHeight, height) and record.lineHeight or
        record.baseLine + height - record.baseLabel
    local changed = not same(lineHeight, line:GetHeight())
    if not same(height, line.label:GetHeight()) then line.label:SetHeight(height) end
    if changed then
        line:SetHeight(lineHeight)
    end
    record.labelHeight, record.lineHeight = line.label:GetHeight(), line:GetHeight()
    record.expanded = height > record.baseLabel
    return changed
end

local function decorate(line, suffix, used)
    if not suffix or suffix == "" then return false end
    local label = line.label
    local current, unmarked = readLabel(line)
    local width = plain(label:GetWidth())
    if not current or current == "" or not width or width < 1 then return false end
    local record = applied[line]
    if not owns(line, record) then
        record = {quest = line.Quest, mode = line.mode, label = label,
            baseLabel = label:GetHeight(), baseLine = line:GetHeight()}
    elseif unmarked and unmarked == record.rendered then
        -- A late hook or settings rescan marked the entire label, party
        -- note included. Rebuild the title before adding the current note.
        restoreText(record)
        current, unmarked = readLabel(line)
        if not current or current == "" then return false end
    end
    -- UpdateQuestLines can write fresh personal counters without a full draw.
    if current ~= record.rendered then record.native, record.unmarked = current, unmarked end
    local inCombat = locked()
    used[line], applied[line] = true, record
    if record.rendered == current and record.suffix == suffix and record.width == width
        and record.inCombat == inCombat and same(label:GetHeight(), record.labelHeight)
        and same(line:GetHeight(), record.lineHeight) then return true, false end

    -- Keep personal credit on the native line at every tracker width. A
    -- deliberate break needs measuring even when both lines fit horizontally.
    record.rendered = record.native .. "|r\n" .. suffix
    if record.unmarked and label.SetFormattedText then
        -- The title already has its marker. Keep the combined text out of
        -- ForeverQuestTint's SetText hook so it won't mark the party note.
        label:SetFormattedText("%s", record.rendered)
    else
        label:SetText(record.rendered)
    end
    if inCombat and (not record.expanded or not label.IsTruncated or label:IsTruncated()) then
        restoreText(record)
        return false
    end
    record.suffix, record.width, record.inCombat = suffix, width, inCombat
    local changed = false
    if not inCombat then
        -- A constrained FontString only measures its visible lines.
        local old = label:GetHeight()
        label:SetHeight(0)
        local ok, measured = pcall(label.GetStringHeight, label)
        label:SetHeight(old)
        if not ok then error(measured) end
        local h = math.max(record.baseLabel, math.ceil(measured) + 1)
        changed = setHeight(line, record, h)
    end
    return true, changed
end

local function update(byID)
    local pool, data = ns:Module("TrackerLinePool"), ns:Module("TrackerData")
    if not (pool and pool.GetHighestIndex and pool.GetLine and data and data.GetQuest) then
        Rows:Hide()
        return 0, {}
    end
    observe(pool)
    local titles, used, displayed, main = {}, {}, {}, {}
    local count, changed = 0, false
    local notes, placed = {}, {}
    for _, row in ipairs(ns.rows or {}) do
        notes[row.id] = ns:CatchupText(row)
    end
    local function apply(line, row, index)
        local catchup = notes[row.id]
        local suffix = ns:PartyText(row, index, catchup ~= nil)
        if catchup and not placed[row.id] then
            suffix = suffix and (suffix .. "\n" .. catchup) or catchup
            placed[row.id] = true
        end
        local shown, resized = decorate(line, suffix, used)
        if shown then
            if not index or not row.main or row.main.index == index then main[row.id] = true end
            displayed[row.id] = true
            count = count + 1
        end
        if resized then changed = true end
    end
    -- Work up from the bottom. The last displayed objective can change as
    -- Questie filters completed objectives, independently of the main goal.
    for i = pool.GetHighestIndex(), 1, -1 do
        local line = pool.GetLine(i)
        local quest = line and line.Quest
        local id = quest and plain(quest.Id)
        local row = id and byID[id]
        -- Achievement objectives can have the same numeric ID as a quest.
        if row and row.mine and not row.outOfArea and data.GetQuest(id) == quest and line:IsShown() and line.label:IsShown() then
            if line.mode == "quest" then
                titles[id] = line
            elseif line.mode == "objective" and not line.label.activeTimer then
                -- Native indices may have holes. Questie's display index is dense.
                local obj = line.Objective
                local index = obj and (plain(obj.NativeIndex) or plain(obj.Index))
                if index and row.objectives[index] then
                    apply(line, row, index)
                elseif notes[id] and not placed[id] then
                    -- A turn-in instruction has no objective index.
                    apply(line, row)
                end
            end
        end
    end
    local layout = ns.PinButton and ns:Module("TrackerLayout")
    local margins = layout and layout.GetMargins and layout.GetMargins()
    local pins = {}
    for id, line in pairs(titles) do
        -- Respect the player's red minus. Questie also auto-folds completed
        -- quests, which should still tell us if someone missed credit.
        local db, row = Questie.db, byID[id]
        local collapsed = db.char and db.char.collapsedQuests and db.char.collapsedQuests[id]
        local mine = row.players and row.players[1].quest
        local automatic = db.profile and db.profile.collapseCompletedQuests and mine and mine.ready
        if not main[id] and (not collapsed or automatic) then apply(line, row) end
        -- The title survives a fold and can have no inline text at all.
        if margins and ns.PartyFocus:ShouldGroup(row) then
            if not locked() and Rows:TitlePin(line, row, margins) then pinnedLines[line] = id end
            pins[id] = line
        end
    end
    clearPins(pins)
    for line, record in pairs(applied) do
        if not used[line] and restore(line, record) then changed = true end
    end
    if changed then reflow() end
    return count, displayed
end

function Rows:Refresh(byID)
    if ns.preview then self:Hide() return 0, {} end
    local ok, count, ids = pcall(update, byID)
    if ok then return count, ids end
    self.lastError = tostring(count)
    self:Hide()
    return 0, {}
end

function Rows:Hide(measuring)
    if not measuring then clearPins() end
    local changed = false
    for line, record in pairs(applied) do
        local ok, resized = pcall(restore, line, record)
        if ok and resized then changed = true end
    end
    if changed and not measuring then pcall(reflow) end
end
