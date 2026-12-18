local addon, ns = ...
local Daylight = {}
ns.Daylight = Daylight

-- Extend Daylight's layout data. The host still measures, paints, clips,
-- pools and animates every row, and owns all secure item buttons.
local native, api, selected, rows, byID, extras, detail
local partyOrder = {}
local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function text(s)
    if issecretvalue and issecretvalue(s) then return end
    if type(s) == "string" and s ~= "" then
        -- Inherit the player's Daylight font and objective colors.
        return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
end

local function measureLine(measure, label, size, width)
    local h = measure(label, size, math.max(1, width))
    if issecretvalue and issecretvalue(h) then h = nil end
    return math.max(size + native.Layout.LEADING, math.ceil(h or 0))
end

local function annotate(b, row, o, measure)
    local layout = native.Layout
    local size, width = o.sizes.objective, o.width - layout.OBJ_X
    local extra, mainVisible, lines = 0, false, {}
    local catchup = ns:CatchupText(row)
    local function addHint(key, label, bottom)
        local party = text(label)
        if not party then return end
        local h = measureLine(measure, party, size, width)
        lines[#lines + 1] = {key = "qtg:party:" .. key, kind = "qtg",
            text = party, h = h, y = bottom + layout.LINE_GAP}
        extra = extra + layout.LINE_GAP + h
    end
    local function addProgress(index, bottom)
        addHint(index or "main", ns:PartyText(row, index, catchup ~= nil), bottom)
    end
    for i, source in ipairs(b.lines) do
        local line = copy(source)
        lines[#lines + 1], line.y = line, line.y + extra
        -- Keep the original label, count and any progress bar together. A
        -- separate line gets the full objective width and its own pool key.
        local nextLine = b.lines[i + 1]
        local obj = line.kind == "obj" and line.obj
        if line.kind == "bar" then obj = b.lines[i - 1] and b.lines[i - 1].obj end
        if nextLine and nextLine.kind == "bar" then obj = nil end
        if obj and type(obj.index) == "number" and text(obj.text) then
            if row.main and obj.index == row.main.index then mainVisible = true end
            local padding = line.kind == "bar" and (layout.BAR_BOTTOM or 0) or 0
            addProgress(obj.index, line.y + line.h + padding)
        end
    end
    -- A hand-in, hidden completed objective or folded title can have no
    -- personal objective left even though someone else still needs credit.
    if not mainVisible then addProgress(nil, b.h - b.gap + extra) end
    -- A prerequisite applies to the whole quest, including any objectives
    -- after the main one. Append it once, clear of the last progress bar.
    if catchup then addHint("chain", catchup, b.h - b.gap + extra) end
    b.lines, b.h = lines, b.h + extra
    return extra
end

local function channel(n)
    return not (issecretvalue and issecretvalue(n)) and type(n) == "number" and n >= 0 and n <= 1
end

local function usable(c)
    return not (issecretvalue and issecretvalue(c)) and type(c) == "table"
        and not (issecrettable and issecrettable(c))
end

local function difficulty(row, level)
    local npc = DaylightUI.Npc
    local data = type(npc) == "table" and npc.Data
    local id
    if not ns.preview then id = row.id end
    if id and level and type(HaveQuestData) == "function" then
        local ok, cached = pcall(HaveQuestData, id)
        if not ok or (issecretvalue and issecretvalue(cached)) or not cached then id = nil end
    end
    -- Forever can rate every uncached ID as yellow, even for easy quests.
    -- Ask Questie for its level estimate without querying that ID.
    if not id and level then
        local lib = ns:Module("QuestieLib")
        if lib and type(lib.GetDifficultyColorPercent) == "function" then
            local ok, r, g, b = pcall(lib.GetDifficultyColorPercent, lib, level)
            if ok and channel(r) and channel(g) and channel(b) then return {r, g, b} end
        end
    end
    if type(data) == "table" and type(data.QuestColor) == "function" then
        local ok, rgb = pcall(data.QuestColor, id, level)
        if ok and usable(rgb) and channel(rgb[1]) and channel(rgb[2]) and channel(rgb[3]) then
            return {rgb[1], rgb[2], rgb[3]}
        end
    end
    if level and type(GetQuestDifficultyColor) == "function" then
        local ok, c = pcall(GetQuestDifficultyColor, level)
        if ok and usable(c) and channel(c.r) and channel(c.g) and channel(c.b) then return {c.r, c.g, c.b} end
    end
end

-- A distinct pool key prevents a preview or a peer-only goal from ever
-- masquerading as a local quest, map target, achievement or secure item.
local function insertGoal(out, y, row, o, measure)
    if ns.preview and row.previewHidden then return 0 end
    local l = native.Layout
    local detail = text(ns:SampleText(row))
    local label, level = ns:TrackerTitle(row)
    local title = (ns.preview and "Preview  ·  " or "") .. text(label)
    local titleH = measureLine(measure, title, o.sizes.title, o.width - l.TITLE_X)
    local lines = {{key = "title", kind = "title", text = title, y = 0, h = titleH}}
    local h = titleH
    if detail then
        local height = measureLine(measure, detail, o.sizes.objective, o.width - l.OBJ_X)
        lines[2] = {key = "qtg:party", kind = "qtg", text = detail, h = height, y = h + l.LINE_GAP}
        h = h + l.LINE_GAP + height
    end
    local gap = o.compact and l.QUEST_GAP.compact or l.QUEST_GAP.normal
    -- Without a quest color record Daylight paints the title as a header.
    -- Leave out id and state so it never acts like an accepted quest.
    out[#out + 1] = {key = "qtg:" .. row.id, kind = "qtg", qtgID = row.id, lines = lines,
        quest = {diff = difficulty(row, level)}, h = h + gap, y = y, gap = gap}
    return h + gap
end

-- Use a real Daylight header. Its normal click toggles folds[id], and the
-- block stays out of Daylight's draggable zone list and saved zone order.
local function partyHeader(o, measure, count)
    local l, id = native.Layout, "qtg:party"
    local h = measureLine(measure, "PARTY QUESTS", o.sizes.header, o.width - 30)
    return {key = "section:" .. id, id = id, kind = "header", label = "Party quests",
        count = tostring(count), folded = o.folds and o.folds[id] == true, textH = h,
        h = l.HEADER_TOP + h + l.HEADER_PAD + l.HEADER_LINE + l.HEADER_GAP}
end

local function grouping(o)
    if ns.preview or not ns.active or ns.settings.partySection == false or o.fightOnly
        or (o.folds and o.folds.quests) or not native.Layout.HEADER_TOP then return end
    -- Like Daylight's own sort, hold the last order through combat. The host
    -- still checks WouldMoveItems against the final positions before painting.
    if not o.frozen then
        partyOrder = {}
        for i, row in ipairs(rows) do
            if ns.PartyFocus:IsPeerQuest(row) or ns.PartyFocus:ShouldGroup(row) then
                partyOrder[row.id] = row.order or i
            end
        end
    end
    return next(partyOrder) ~= nil
end

-- A zone or Ready fold normally prevents Daylight from building its rows
-- at all. Request the native rows for potential transfers in this pass only.
-- Daylight still decides which watched quests match its area and combat filters.
local function openSources(snap, o)
    local folds = o.folds
    if not folds then return o end
    local opened
    for _, g in ipairs(snap.groups) do
        local key = "zone:" .. g.name
        if (o.zoneNames and folds[key]) or (o.readyLast and folds.ready) then
            for _, q in ipairs(g.quests) do
                if partyOrder[q.id] then
                    opened = opened or copy(folds)
                    opened[key], opened.ready = nil, nil
                    break
                end
            end
        end
    end
    if opened then o = copy(o); o.folds = opened end
    return o
end

-- Move native blocks with their frame keys, secure item buttons and timers.
-- Restore the source folds, hiding any remaining personal rows under them.
local function group(blocks, height, o, measure)
    local party, remove, gaps, header, top = {}, {}, {}, nil, nil
    local bottom = 0
    for _, b in ipairs(blocks) do
        gaps[b], bottom = b.y - bottom, b.y + b.h
        if b.kind == "zone" or b.key == "section:ready" then
            header = b
            local key = b.kind == "zone" and b.key or "ready"
            if o.folds and o.folds[key] then b.folded = true end
        elseif b.kind == "header" then
            header = nil
            if b.key == "section:quests" and not b.folded then top = b end
        elseif top and b.kind == "quest" and b.quest and b.quest.popup then
            top = b -- keep the game's pop-ups above all tracked quests
        else
            local id = b.qtgID
            if b.kind == "quest" and b.quest and b.gap and b.quest.state ~= "failed"
                and b.key == "quest:" .. b.quest.id then id = b.quest.id end
            if top and id and partyOrder[id] then
                party[#party + 1], remove[b] = b, true
                if header and tonumber(header.count) then
                    local left = tonumber(header.count) - 1
                    header.count = header.kind == "zone" and left or tostring(left)
                    if left == 0 then remove[header] = true end
                end
            elseif header and header.folded and b.kind == "quest" then
                remove[b] = true
            end
        end
    end
    if not next(remove) then return blocks, height end
    table.sort(party, function(a, b)
        return partyOrder[a.qtgID or a.quest.id] < partyOrder[b.qtgID or b.quest.id]
    end)
    local out, y = {}, 0
    local function push(b, gap)
        b.y = y + (gap or 0)
        out[#out + 1], y = b, b.y + b.h
    end
    for _, b in ipairs(blocks) do
        if not remove[b] then push(b, gaps[b]) end
        if b == top and #party > 0 then
            local section = partyHeader(o, measure, #party)
            push(section)
            if not section.folded then
                for _, goal in ipairs(party) do push(goal) end
            end
        end
    end
    return out, y + (height - bottom), #party
end

-- Report what made it into the host's layout, not the larger set of goals
-- received from the group. No character names or quest titles are needed.
local function describe(o, grouped, count)
    if ns.preview then return "preview" end
    if not ns.active then return end
    if ns.settings.partySection == false then return "party section off" end
    if o.fightOnly then return "combat focus" end
    local folds = o.folds or {}
    if folds.quests then return "Quests folded" end
    if not native.Layout.HEADER_TOP then return "party layout unavailable" end
    if count and count > 0 then
        return count .. (count == 1 and " party quest" or " party quests")
            .. (folds["qtg:party"] and ", folded" or "")
    end
    if o.frozen then return "combat order held" end
    if not grouped then
        return ns.settings.localPartyQuests and "no eligible party quests here" or "no eligible party quests"
    end
    if o.filter == "zone" then return "0 party quests, Daylight zone filter" end
    return "no tracked party quests"
end

local function build(original, snap, options, measure)
    if not rows or not rows[1] or type(measure) ~= "function" then return original(snap, options, measure) end
    detail = "layout incomplete"
    local goals = ns.PartyFocus:TrackerQuests(rows, byID)
    local add = extras and not options.fightOnly and goals[1]
    local grouped = grouping(options)
    local o = grouped and openSources(snap, options) or options
    -- Daylight can receive a watch event before our party snapshot catches
    -- up. The host owns newly accepted quests even under a folded zone.
    local accepted = {}
    if add and not ns.preview then
        for _, group in ipairs(snap.groups) do
            for _, q in ipairs(group.quests) do accepted[q.id] = true end
        end
    end
    if add and not o.emptyHeader then o = copy(o); o.emptyHeader = true end
    local blocks, height, ready = original(snap, o, measure)
    local out, shift = {}, 0
    for _, block in ipairs(blocks) do
        local b = copy(block)
        b.y = b.y + shift
        out[#out + 1] = b
        if add and b.key == "section:quests" and not b.folded then
            local y = b.y + b.h
            for _, goal in ipairs(goals) do
                -- A new peer can arrive while combat freezes Daylight's
                -- order. Do not leak it above a folded party header.
                if not accepted[goal.id] and (not grouped or partyOrder[goal.id]) then
                    local delta = insertGoal(out, y, goal, o, measure)
                    y, shift = y + delta, shift + delta
                end
            end
        elseif not ns.preview and b.kind == "quest" and b.quest and b.gap
            and b.quest.state ~= "failed" and b.key == "quest:" .. b.quest.id then
            local row = byID[b.quest.id]
            if row and row.mine and not row.outOfArea then shift = shift + annotate(b, row, o, measure) end
        end
    end
    height = height + shift
    local count
    if grouped then out, height, count = group(out, height, options, measure) end
    detail = describe(options, grouped, count)
    return out, height, ready
end

local function current(f)
    return byID and f.block and byID[f.block.qtgID]
end

local function attach(original, f)
    if f.kind ~= "qtg" then return original(f) end
    f:SetScript("OnClick", function(frame)
        local row = current(frame)
        if row then ns:Open(row.id, frame) end
    end)
    f:SetScript("OnEnter", function(frame)
        local row = current(frame)
        if row then ns:ShowTooltip(frame, row) end
    end)
    f:SetScript("OnLeave", function(frame)
        if GameTooltip and GameTooltip:GetOwner() == frame then GameTooltip:Hide() end
    end)
end

-- QuestTip also paints the journal. Only extend OnEnter, after the tracker
-- has shown its own quest tooltip and populated its objective lines.
local function trackerTip(f)
    local b, tip = f and f.block, GameTooltip
    if not (byID and ns.active and not ns.preview and ns.settings.inline and ns.AddPartySummary
        and b and b.kind == "quest" and b.quest and not b.quest.popup and tip) then return end
    local row = byID[b.quest.id]
    if not (row and row.mine and (row.chain or row.hasTurnIns or row.levelNote)) then return end
    if (tip.IsForbidden and tip:IsForbidden()) or tip:GetOwner() ~= f or not tip:IsShown() then return end
    if DaylightUI.Get and not DaylightUI:Get("Quests", "rowTips") then return end
    ns.AddPartySummary(tip, row)
    tip:Show()
end

local function queue()
    local t = native and native.Tracker
    if t and t.built and not t.zoneDrag then t.Queue(false, true) end
end

function Daylight:Selected()
    local dui = DaylightUI
    local a = dui and dui.API
    if type(a) ~= "table" or type(dui.GetModule) ~= "function" then return false end
    if a ~= api and type(a.On) == "function" then
        api = a
        pcall(a.On, "SettingChanged", function(scope)
            if scope == "Quests" and ns.QueueLayout then ns:QueueLayout() end
        end, addon)
    end
    if type(a.IsModuleEnabled) == "function" then
        local ok, enabled = pcall(a.IsModuleEnabled, "Quests")
        if not ok or not enabled then return false end
    end
    local ok, mod = pcall(dui.GetModule, dui, "Quests")
    selected = ok and mod and mod.ns
    local tracker = selected and selected.Tracker
    if not tracker or type(tracker.Wanted) ~= "function" then return false end
    local valid, wanted = pcall(tracker.Wanted)
    return valid and wanted == true
end

local function connect()
    local a, n = DaylightUI.API, selected
    if a.major ~= 1 or type(a.For) ~= "function" or type(n.Layout) ~= "table" or not n.Rows
        or type(n.Layout.Build) ~= "function" or type(n.Tracker.Queue) ~= "function"
        or not n.Layout.OBJ_X or not n.Layout.LINE_GAP or not n.Layout.LEADING then return false end
    if native then return native == selected end
    local me = a.For(addon)
    if not me or type(me.Wrap) ~= "function" or not me.Wrap(n.Layout, "Build", build) then return false end
    native = n
    if n.Clicks and n.Clicks.Attach and n.Layout.QUEST_GAP and n.Layout.TITLE_X then
        extras = me.Wrap(n.Clicks, "Attach", attach)
    end
    if n.Clicks and n.Clicks.OnEnter and type(me.Hook) == "function" then
        me.Hook(n.Clicks, "OnEnter", trackerTip)
    end
    if type(me.AddQuestMenu) == "function" then
        me.AddQuestMenu("party", {
            label = "Party progress",
            show = function(q) return not ns.preview and byID and byID[q.questID] ~= nil or false end,
            onClick = function(q)
                if not ns.preview and byID and byID[q.questID] then
                    ns:Open(q.questID, a.GetQuestRow and a.GetQuestRow(q.questID))
                end
            end,
        })
    end
    return true
end

function Daylight:Refresh(ordered, map)
    if not self:Selected() then self:Hide(); return end
    if not connect() then self:Hide(); return "DaylightUI layout unavailable" end
    rows, byID = ordered, map
    queue()
    return "DaylightUI tracker"
end

function Daylight:Status()
    return detail and ("DaylightUI tracker (" .. detail .. ")") or "DaylightUI tracker"
end

-- The journal includes every accepted quest. The tracker's "all" mode
-- includes only watches, so one quest can be absent from a populated group.
function Daylight:Exclusion(id)
    local tracker = native and native.Tracker
    if not tracker or not tracker.built then return "DaylightUI tracker unavailable" end
    local folds = tracker.Folds and tracker.Folds()
    if folds and (folds.quests or folds["qtg:party"]) then return "DaylightUI party list folded" end
    if tracker.Shown and tracker.Shown(id) == false then
        if tracker.ZoneOnly and tracker.ZoneOnly() and C_QuestLog and C_QuestLog.GetQuestWatchType
            and C_QuestLog.GetQuestWatchType(id) ~= nil then return "DaylightUI zone filter" end
        return "Untracked in DaylightUI"
    end
    if tracker.frames and not tracker.frames["quest:" .. id] then return "Outside the current DaylightUI layout" end
end

function Daylight:Hide(skipQueue)
    if not rows then return end
    rows, byID, partyOrder, detail = nil, nil, {}, nil
    if not skipQueue then queue() end
end
