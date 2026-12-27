local addon, ns = ...
local Tracker = {}
ns.Tracker = Tracker
local shown, status, queued, rendering = false, "Inactive", false, false
local usingQuestie = false
local watched = setmetatable({}, {__mode = "k"})

-- Questie draws every local quest, including grouped party entries. Only
-- other players' quests and the solo preview need extra scrolling lines.
local entries, reservation = {}, nil
local folded, roster, serial = {}, nil, 0
local buttonAlpha = {}
local function locked()
    return InCombatLockdown and InCombatLockdown()
end

local function equal(x, y)
    return x and y and math.abs(x - y) < .01
end

local function observe(object, key, script, fn)
    if not object or locked() then return end
    local install = script and object.HookScript or hooksecurefunc
    if not install or not (script or type(object[key]) == "function") then return end
    local hooks = watched[object] or {}
    watched[object] = hooks
    if not hooks[key] then hooks[key] = pcall(install, object, key, fn) end
end

function ns:QueueLayout()
    if queued or rendering then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        if shown then Tracker:Refresh(ns.rows)
        elseif not locked() then Tracker:Hide() end
    end)
end

local function layoutChanged()
    if shown then ns:QueueLayout() end
end

-- Questie replaces objective text during progress updates and removes our
-- notes to measure a full layout. Restore them before this frame is shown,
-- even if a size change already queued a layout for the next frame.
local function nativeRedraw()
    if shown and usingQuestie and not rendering and ns.active then
        Tracker:Refresh(ns.rows, true)
    end
end

local function attachHooks(base, view)
    local tracker = ns:Module("QuestieTracker")
    observe(tracker, "UpdateFormatting", false, nativeRedraw)
    observe(tracker, "UpdateHeight", false, function()
        -- Questie just recalculated these from its own line pool. Do not
        -- subtract a previous reservation from freshly measured dimensions.
        if reservation then reservation.sizes = {} end
        layoutChanged()
    end)
    for _, f in ipairs({base, view}) do
        observe(f, "OnShow", true, layoutChanged)
        observe(f, "OnHide", true, layoutChanged)
        observe(f, "OnSizeChanged", true, layoutChanged)
    end
    local pool = ns:Module("TrackerLinePool")
    observe(pool, "UpdateQuestLines", false, function(id)
        if not shown or not ns.active or (issecretvalue and issecretvalue(id)) then return end
        local row = ns.byID[id]
        if row and row.mine and not row.outOfArea then nativeRedraw() end
    end)
    -- Mirror the host's fade timing without adding an animation ticker.
    local function syncAlpha(field, option)
        return function(value)
            buttonAlpha[field] = value
            if not reservation or not Questie.db.profile[option] then return end
            for _, f in ipairs(entries) do
                if f[field] then f[field]:SetAlpha(value) end
            end
        end
    end
    observe(pool, "SetAllExpandQuestAlpha", false, syncAlpha("expandQuest", "trackerFadeMinMaxButtons"))
    observe(pool, "SetAllQuestFocusAlpha", false, syncAlpha("questFocus", "trackerFadeQuestFocusButtons"))
end

local function leave(f)
    if GameTooltip and GameTooltip:GetOwner() == f then GameTooltip:Hide() end
    if f.highlighted then
        local hover = ns:Module("QuestMapHover")
        if hover and hover.ClearQuest then pcall(hover.ClearQuest, "QuestieTogetherTracker") end
        f.highlighted = nil
    end
end

local function restorePoint(r)
    local a, parent, b, x, y = r.first:GetPoint(1)
    if a == "TOPLEFT" and parent == r.anchor and b == r.relative and equal(x, r.x) and equal(y, r.applied) then
        r.first:SetPoint(a, parent, b, r.x, r.y)
    end
end

local function hideEntry(f)
    leave(f)
    if ns.PinButton then ns.PinButton:Detach(f) end
    f.row = nil
    f:Hide()
end

local function release()
    for _, f in ipairs(entries) do hideEntry(f) end
    local r = reservation
    if not r or locked() then return end
    reservation = nil
    for _, point in pairs(r.points) do restorePoint(point) end
    for frame, size in pairs(r.sizes) do
        if equal(frame:GetHeight(), size.after) then frame:SetHeight(size.before) end
    end
end

local function addHeight(frame, extra, sizes)
    local prior = sizes and sizes[frame]
    local now = frame:GetHeight()
    local native = prior and equal(now, prior.after) and prior.before or now
    local target = native + extra
    if not equal(now, target) then frame:SetHeight(target) end
    if sizes then sizes[frame] = {before = native, after = frame:GetHeight()} end
end

-- A note below the last native title is part of the newly measured tracker.
-- Only peer rows need a reversible reservation above that baseline.
local function grow(base, view, profile, height, sizes)
    local cap = profile.TrackerHeight
    if not cap or cap <= 0 then cap = GetScreenHeight() * profile.trackerHeightRatio end
    local size = sizes and sizes[base]
    local original = size and equal(base:GetHeight(), size.after) and size.before or base:GetHeight()
    local growth = math.min(height, math.max(0, cap - original))
    addHeight(view.ScrollChildFrame, height, sizes)
    addHeight(base, growth, sizes)
    addHeight(view, growth, sizes)
end

local function fade(fn)
    local ticker = ns:Module("TrackerFadeTicker")
    if ticker and ticker[fn] then ticker[fn]() end
end

local function newEntry(child)
    local frame = CreateFrame("Button", nil, child)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnClick", function(self, button)
        if self.session ~= ns.session then return end
        if self.group and button == "LeftButton" and not locked() then
            folded.header = not folded.header
            ns:QueueLayout()
        else
            ns:Open(self.row and self.row.id, self)
        end
    end)
    frame:SetScript("OnEnter", function(self)
        fade("Unfade")
        if self.row and ns.active and not ns.preview and not locked() then
            local hover = ns:Module("QuestMapHover")
            if hover and hover.HighlightQuest then
                self.highlighted = pcall(hover.HighlightQuest, self.row.id, "QuestieTogetherTracker")
            end
        end
        if self.row and Questie.db.profile.enableTooltips ~= false then ns:ShowTooltip(self, self.row) end
    end)
    frame:SetScript("OnLeave", function(self)
        leave(self)
        fade("Fade")
    end)
    frame:SetScript("OnHide", leave)
    frame.label = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.label:SetJustifyH("LEFT")
    frame.label:SetJustifyV("TOP")
    frame.label:SetPoint("TOPLEFT", frame, "TOPLEFT")
    return frame
end

-- Use Questie's button factories and textures. Their normal click handlers
-- write to the local quest log, so replace those on our private instances
-- before showing them. Sample and party IDs never enter the native line pool.
local function newControl(module, f, click)
    if not (module and type(module.New) == "function") then return end
    serial = serial + 1
    local ok, button = pcall(module.New, "QuestieTogether" .. serial, f)
    if not ok or not button then return end
    button:SetScript("OnClick", function()
        local row = f.row
        if not row or f.session ~= ns.session or ns.byID[row.id] ~= row then return end
        if locked() then ns:Print("Party controls are available after combat.") return end
        click(row)
    end)
    return button
end

local function toggleFold(row)
    folded[row.id] = not folded[row.id] or nil
    ns:QueueLayout()
end

local function toggleFocus(row)
    ns.PartyFocus:Toggle(row)
    ns:QueueLayout()
end

local function controls(f, row, margins, profile)
    if f.expandQuest then f.expandQuest:Hide() end
    if f.questFocus then f.questFocus:Hide() end
    if not row or not margins.buttonSize then return end
    local function place(field, right, fadeEnabled)
        local button = f[field]
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", f, "TOPLEFT", right - margins.quest, 1)
        button:SetSize(margins.buttonSize, margins.buttonSize)
        button:SetAlpha(fadeEnabled and (buttonAlpha[field] or 0) or 1)
        button:Show()
    end
    if margins.expandQuestRight then
        f.expandQuest = f.expandQuest or newControl(ns:Module("ExpandQuestButton"), f, toggleFold)
        if f.expandQuest then
            f.expandQuest:SetMode(folded[row.id] and 0 or 1)
            place("expandQuest", margins.expandQuestRight, profile.trackerFadeMinMaxButtons)
        else
            folded[row.id] = nil
        end
    end
    if profile.trackerShowQuestFocusButtons and margins.focusButtonRight and ns.PartyFocus then
        local factory = ns:Module("QuestFocusButton")
        local textures = factory and factory.TEXTURES
        if not textures then return end
        f.questFocus = f.questFocus or newControl(factory, f, toggleFocus)
        if not f.questFocus then return end
        local state = row.ready and "complete" or "incomplete"
        local icon = textures[state .. (ns.PartyFocus:IsFocused(row) and "Focused" or "")]
        if icon then
            f.questFocus:SetNormalTexture(icon)
            f.questFocus:SetHighlightTexture(icon, "ADD")
            place("questFocus", margins.focusButtonRight, profile.trackerFadeQuestFocusButtons)
            if ns.BlizzardPins then ns.BlizzardPins:TrackerBadge(f.questFocus, row) end
        end
    end
end

local function setFont(label, mode, profile, pool)
    -- Use a live font when possible. A tracker with all quests collapsed
    -- has no objective line, so fall back to Questie's shared media choice.
    for i = 1, pool.GetHighestIndex() do
        local line = pool.GetLine(i)
        if line.mode == mode and line.label then
            local font, size, flags = line.label:GetFont()
            if font then label:SetFont(font, size, flags) return end
        end
    end
    local field = mode:sub(1, 1):upper() .. mode:sub(2)
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local face = media and media:Fetch("font", profile["trackerFont" .. field])
    if face then label:SetFont(face, profile["trackerFontSize" .. field], profile.trackerFontOutline) end
end

-- Questie's lines form a chain. Reserve space only between complete quests
-- so ordinary peer errands don't displace a pinned or shared native goal.
-- Keep Questie's own sort within each priority and its item buttons intact.
local function gaps(pool, child, header, ids)
    local slots, last = {}, nil
    for i = 1, pool.GetHighestIndex() do
        local line = pool.GetLine(i)
        local id = line.mode == "quest" and line.Quest and line.Quest.Id
        if not ns.preview and not (issecretvalue and issecretvalue(id)) and id then
            -- Questie may have drawn a newly accepted quest before QT's
            -- snapshot. Never draw a peer copy alongside that native row.
            ids[id] = true
        else
            id = nil
        end
        if header and line == header then
            last = header
        elseif last then
            local row = id and ns.byID[id]
            if row and ns.PartyFocus:ShouldGroup(row) then
                slots[#slots + 1] = {anchor = last, first = line, order = ns.QuestieRows.Order(row)}
            elseif line.mode ~= "objective" then
                slots[#slots + 1] = {anchor = last, first = line}
                last = nil
            end
            if last then last = line end
        end
    end
    if not header then
        slots[1] = {anchor = child, first = pool.GetCurrentLine() and pool.GetFirstLine()}
    elseif last then
        slots[#slots + 1] = {anchor = last}
    end
    return slots
end

local function prepare(slot, child, margins)
    local first = slot.first
    slot.relative = slot.anchor == child and "TOPLEFT" or "BOTTOMLEFT"
    if not first then
        slot.x, slot.y = slot.anchor == child and (margins.left or 10) or 0, 0
        return true
    end
    if first:GetNumPoints() ~= 1 then return false end
    local a, parent, b, x, y = first:GetPoint(1)
    if a ~= "TOPLEFT" or parent ~= slot.anchor or b ~= slot.relative or not x or not y then return false end
    local old = reservation.points[first]
    slot.x, slot.y = x, y
    if old and old.anchor == parent and old.relative == b and equal(old.x, x) and equal(old.applied, y) then
        slot.y = old.y
    end
    slot.applied = y
    return true
end

local function section(base, view, profile, rows, ids)
    local extra = ns.PartyFocus:TrackerQuests(rows, ns.byID)
    local header, nextLine = ns.QuestieRows:PartyHeader()
    if roster ~= ns.session then roster, folded = ns.session, {} end
    for id in pairs(folded) do if id ~= "header" and not ns.byID[id] then folded[id] = nil end end
    -- A native header owns the fold for both the real and peer-only entries.
    if not extra[1] or (header and not nextLine) then release() return header ~= nil end
    if locked() then return header ~= nil end
    local child = view.ScrollChildFrame
    local pool, layout = ns:Module("TrackerLinePool"), ns:Module("TrackerLayout")
    if not (child and pool and pool.GetFirstLine and pool.GetCurrentLine and layout and layout.GetMargins) then
        release()
        return false
    end
    if reservation and reservation.child ~= child then
        release()
        entries = {}
    end
    local slots = gaps(pool, child, header, ids)
    if not slots[1] then release() return header ~= nil end
    local start = 1
    for _, row in ipairs(extra) do
        if not row.previewHidden and not ids[row.id] then
            local position = ns.QuestieRows.Order(row)
            while slots[start].order and slots[start].order <= position do start = start + 1 end
            local slot = slots[start]
            slot.rows = slot.rows or {}
            slot.rows[#slot.rows + 1] = row
        end
    end
    if not slots[start].rows then release() return header ~= nil end
    reservation = reservation or {child = child, sizes = {}, points = {}}
    local r = reservation
    local margins = layout.GetMargins()
    for _, slot in ipairs(slots) do
        if slot.rows and not prepare(slot, child, margins) then release() return header ~= nil end
    end
    local width = child:GetWidth() - (header and (margins.left or 10) or slots[1].x) - margins.right
    if width < margins.objective + 45 then release() return false end
    local height, count, points = 0, 0, {}
    local current, offset
    local function add(mode, text, inset, pad, row)
        count = count + 1
        local f = entries[count] or newEntry(child)
        entries[count] = f
        local label = f.label
        if f.row and (not row or f.row.id ~= row.id or f.session ~= ns.session) then leave(f) end
        f.row, f.session = row, ns.session
        f.group = mode == "zone" and not ns.preview
        setFont(label, mode, profile, pool)
        label:SetWidth(width - inset)
        label:SetHeight(0)
        label:SetText(text)
        local h = math.ceil(label:GetStringHeight())
        f:SetSize(width - inset, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", current.anchor, current.relative, current.x + inset, current.y - offset)
        local title = mode == "quest" and row or nil
        controls(f, title, margins, profile)
        -- Peer labels in a native section have one extra left inset in
        -- their width calculation. Align the pins in the same right gutter.
        ns.QuestieRows:TitlePin(f, title, margins, header and (margins.left or 10))
        f:Show()
        offset = offset + h + pad
    end
    for _, slot in ipairs(slots) do
        if slot.rows then
            current, offset = slot, 0
            if not header then
                local suffix = ns.preview and " (Preview)" or (folded.header and " +" or "")
                add("zone", "|cFFC0C0C0Party quests" .. suffix .. "|r", 0, 4)
            end
            for _, row in ipairs(slot.rows) do
                if not header and folded.header and not ns.preview then break end
                local gap = (profile.trackerQuestPadding or 2) + 2
                add("quest", ns:TrackerTitle(row), margins.quest, folded[row.id] and gap or 4, row)
                if not folded[row.id] then
                    add("objective", ns:SampleText(row), margins.objective, gap, row)
                end
            end
            height = height + offset
            if slot.first then points[slot.first] = slot end
            slot.rows, slot.target = nil, slot.y - offset
        end
    end
    for i = count + 1, #entries do hideEntry(entries[i]) end
    for first, old in pairs(r.points) do if not points[first] then restorePoint(old) end end
    r.points = points
    for first, slot in pairs(points) do
        if not equal(slot.applied, slot.target) then
            first:SetPoint("TOPLEFT", slot.anchor, slot.relative, slot.x, slot.target)
            slot.applied = slot.target
        end
    end
    grow(base, view, profile, height, r.sizes)
    return true
end

local function selectTracker(rows)
    ns:ConnectMenus()
    -- A selected Daylight tracker may still be loading or missing a hook.
    -- Release Questie's own rows only once Daylight can take them over.
    local ok, daylight = pcall(ns.Daylight.Refresh, ns.Daylight, rows, ns.byID)
    ns.Daylight.lastError = not ok and tostring(daylight) or nil
    if not ok then
        ns.Daylight:Hide(true) -- do not call a failing layout queue again
        daylight = "DaylightUI layout unavailable"
    elseif daylight == "DaylightUI tracker" then
        ns.QuestieRows:Hide()
        release()
        ns.QuestieRows:Group(nil)
        status = daylight
        return false
    end
    return true, daylight
end

local function render(rows, repaint)
    -- A host paint already has a current line pool. Selecting a tracker or
    -- regrouping here can start another native draw inside the first one.
    local daylight
    if not repaint then
        usingQuestie, daylight = selectTracker(rows)
        if not usingQuestie then return true end
    end
    local baseModule, quest = ns:Module("TrackerBaseFrame"), ns:Module("TrackerQuestFrame")
    local base, view = baseModule and baseModule.baseFrame, quest and quest.questFrame
    local db = Questie and Questie.db
    if not repaint then
        attachHooks(base, view)
        ns.QuestieRows:Group(rows)
    end
    if not (base and view and db and db.char and db.profile and db.char.isTrackerExpanded
        and db.profile.trackerEnabled and base:IsVisible() and view:IsVisible()) then
        ns.QuestieRows:Hide()
        release()
        status = daylight or "Questie tracker hidden or unavailable"
        return false
    end
    if baseModule.isSizing or baseModule.isMoving then return false end
    local count, ids, tail = 0, {}
    if ns.preview then ns.QuestieRows:Hide()
    else count, ids, tail = ns.QuestieRows:Refresh(ns.byID) end
    if tail and tail > 0 and view.ScrollChildFrame then grow(base, view, db.profile, tail) end
    local extra = section(base, view, db.profile, rows, ids)
    status = "Questie tracker (" .. count .. " inline" .. (extra and ", party section" or "") .. ")"
    return extra or count > 0
end

function Tracker:Hide()
    shown, usingQuestie, rendering = false, false, true
    ns.QuestieRows:Hide()
    pcall(release)
    ns.QuestieRows:Group(nil)
    pcall(ns.Daylight.Hide, ns.Daylight)
    status, rendering = "Inactive", false
end

function Tracker:Refresh(rows, repaint)
    if not (rows and rows[1] and (ns.active or ns.preview)) then self:Hide() return false end
    shown, rendering = true, true
    local ok, visible = pcall(render, rows, repaint)
    rendering = false
    if not ok then
        self:Hide()
        self.lastError, status = tostring(visible), "Tracker layout unavailable"
        return false
    end
    return visible
end

function Tracker:Status()
    if status == "DaylightUI tracker" and ns.Daylight.Status then return ns.Daylight:Status() end
    return status
end

-- Explain the host's actual filters without changing watches, sorting the
-- tracker again or inferring visibility from the size of the party group.
local function exclusion(row)
    if status == "DaylightUI tracker" then return ns.Daylight:Exclusion(row.id) end
    if status == "DaylightUI layout unavailable" then return status end
    local char = Questie and Questie.db and Questie.db.char
    if char and char.collapsedZones and char.collapsedZones[0] then return "Party quests folded" end
    local data, section = ns:Module("TrackerData"), ns:Module("QuestSection")
    if not (data and data.GetQuest) then return "Questie tracker unavailable" end
    local quest = data.GetQuest(row.id)
    if not quest then return "Missing from Questie's tracker data" end
    local tracker = ns:Module("QuestieTracker")
    if tracker and tracker.IsTrackedByQuestie and tracker.IsTrackedByQuestie(row.id) == false then
        return "Untracked in Questie"
    end
    if section and section.IsQuestShown and quest.IsComplete then
        local complete = quest:IsComplete()
        if not section.IsQuestShown(row.id, quest, complete, nil) then
            return (complete == 1 or quest.isComplete) and "Questie hides completed quests" or "Questie tracking filter"
        end
        local zone = section.GetShownZoneId and section.GetShownZoneId()
        if zone and not section.IsQuestShown(row.id, quest, complete, zone) then return "Questie zone filter" end
    end
    if status == "Questie tracker hidden or unavailable" then return status end
end

function Tracker:Exclusion(row, forStatus)
    if not (ns.active and row and row.mine) then return end
    if not ns.settings.partySection then return "Party grouping is off" end
    -- Area filtering is diagnostic only. Stop here before checking membership.
    if row.outOfArea then return forStatus and "Outside QT's current area" or nil end
    if not ns.PartyFocus:ShouldGroup(row) then return "No teammate confirmed on this quest" end
    local ok, reason = pcall(exclusion, row)
    if ok then return reason end
    return "Tracker filters unavailable"
end

local frame = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "ADDON_LOADED"}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_REGEN_ENABLED" or (shown and (event ~= "ADDON_LOADED" or name == "DaylightUI_Quests" or name == addon)) then
        ns:QueueLayout()
    end
end)
