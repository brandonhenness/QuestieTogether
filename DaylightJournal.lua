local addon, ns = ...
local Journal = {}
ns.DaylightJournal = Journal

-- Daylight's journal veils the regular map log independently of its tracker.
local PARTY = "Party quests"
local host, buttons, deferred, grouped, inLog, displayed, session
local PIN, pinRows = 15, {}
local displayedPins

function Journal:Visible()
    local f = host and host.frame
    return f and f:IsShown() or false
end

local function stack()
    local f = host and host.frame
    if f and f:IsVisible() and f.list and host.S.page == "list" and host.S.query == "" then
        return f.list.stack
    end
end

-- Group only real journal entries. Daylight keeps its quest objects, sort
-- order, counts, watches, zone actions, controller bindings and search.
local function eligible()
    local ids = {}
    for _, row in ipairs(ns.rows) do
        if ns.PartyFocus:ShouldGroup(row) then ids[row.id] = true end
    end
    return ids
end

-- Daylight filters the cached journal on each keystroke without a new Read.
-- Hide the summary during search so results appear only in their own zones.
local NO_QUESTS = {}
local partyView = {
    __index = function(group, key)
        if key == "quests" then return host.S.query == "" and group.members or NO_QUESTS end
    end,
}

local function read(original, ...)
    local data = original(...)
    grouped, inLog = eligible(), {}
    local members = {}
    for _, zone in ipairs(data.groups) do
        for _, q in ipairs(zone.quests) do
            inLog[q.id] = true
            if grouped[q.id] then members[#members + 1] = q end
        end
    end
    -- Share quest objects with the original zones so watches and zone
    -- actions stay in sync, even when every quest in a zone qualifies.
    if #members > 0 then
        table.insert(data.groups, 1, setmetatable({name = PARTY, members = members}, partyView))
    end
    return data
end

local function changed()
    if not grouped then return true end
    local ids = eligible()
    for id in pairs(ids) do if not grouped[id] then return true end end
    for id in pairs(grouped) do if not ids[id] then return true end end
    return false
end

local function wanted(row)
    if not row then return false end
    if ns.preview then return not row.previewHidden end
    -- A watch/log event may precede QT's next party snapshot.
    return ns.active and not (inLog and inLog[row.id]) and ns.PartyFocus:IsPeerQuest(row)
end

local function current(b)
    local row = ns.byID[b.qtgID]
    if b.qtgSession == ns.session and b:IsVisible() and wanted(row) then return row end
end

local function leave(b)
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end

-- Daylight anchors the party mark and the title to its progress counter.
-- Move that one anchor inwards, leaving its watch dot and level untouched.
-- Reset it before Daylight reuses this piece for an ordinary quest.
local function clearPins()
    for b in pairs(pinRows) do
        ns.PinButton:Detach(b)
        if b.prog then b.prog:SetPoint("RIGHT", b, "RIGHT", -6, 0) end
        pinRows[b] = nil
    end
end

-- Daylight uses stack keys to animate folds. Give the summary its own
-- keys and leave the native quest keys and controls in the zones alone.
local function indexSummary(s)
    local pieces = s.pieces
    if not pieces[1] or pieces[1].zone ~= PARTY then return 1 end
    local at = 2
    while pieces[at] and pieces[at].quest do
        pieces[at].stackKey = "qtg:" .. pieces[at].quest.id
        at = at + 1
    end
    return at
end

local function partyID(b)
    return b.qtgID or (b.quest and b.quest.id)
end

local function showPins(s, last)
    if not ns.PinButton then return end
    for i = 2, last do
        local b = s.pieces[i]
        local id = partyID(b)
        local row = id and ns.byID[id]
        if row and (b.qtgID or b.prog) then
            if b.prog then
                b.prog:SetPoint("RIGHT", b, "RIGHT", -PIN - 8, 0)
                -- Refit the trailing quest-type tag if a long title clipped.
                if b.tag and b.tag:IsShown() then
                    local w, sw = b.title:GetWidth(), b.title:GetStringWidth()
                    if not (issecretvalue and (issecretvalue(w) or issecretvalue(sw))) and w and sw and w > 0 and sw > w then
                        b.tag:SetPoint("LEFT", b.title, "LEFT", w + 5, 0)
                    end
                end
            end
            pinRows[b] = true
            ns.PinButton:Attach(b, row, b, "RIGHT", "RIGHT", -4, 0, PIN)
        end
    end
end

-- Move pinned entries in tracker order. The remaining entries retain
-- Daylight's order. Both kinds of quest have zero gap inside this section.
local function promotePins(s, pins, last)
    if not pins[1] then return end
    local pieces, found, rest = s.pieces, {}, {}
    for i = 2, last do
        local id = partyID(pieces[i])
        if not id then break end
        if ns.PartyFocus:IsPinned(id) then found[id] = pieces[i]
        else rest[#rest + 1] = pieces[i] end
    end
    if not next(found) then return end
    -- Keep stack offsets used by keyboard/controller navigation in sync.
    local at, y = 2, pieces[2].stackY
    local function place(b)
        pieces[at] = b
        if b.stackY ~= y then
            b.stackY = y
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", s.child, "TOPLEFT", 0, -y)
        end
        at, y = at + 1, y + b:GetHeight()
    end
    for _, id in ipairs(pins) do if found[id] then place(found[id]) end end
    for _, b in ipairs(rest) do place(b) end
end

local function make(parent)
    -- A private pool kind and fields keep these out of the controller's
    -- accepted-quest actions (Track, Abandon) and normal zone fold logic.
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hi = b:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints(b)
    hi:SetColorTexture(1, 1, 1, .06)
    local style = DaylightUI.Style
    local function line(size, inset, anchor, dy)
        local text = style.Text(b, size, "LEFT")
        text:SetPoint(anchor .. "LEFT", b, anchor .. "LEFT", inset, dy)
        text:SetPoint(anchor .. "RIGHT", b, anchor .. "RIGHT", -PIN - 8, dy)
        text:SetWordWrap(false)
        return text
    end
    b.title = line(style.SIZE.body, 6, "TOP", -3)
    b.detail = line(style.SIZE.small, 14, "BOTTOM", 3)
    b:SetScript("OnClick", function(self)
        local row = current(self)
        if row and not InCombatLockdown() then ns:Open(row.id, self) end
    end)
    b:SetScript("OnEnter", function(self)
        local row = current(self)
        if row then ns:ShowTooltip(self, row) end
    end)
    b:SetScript("OnHide", leave)
    b:SetScript("OnLeave", leave)
    return b
end

local function paint(b, row)
    b.qtgID, b.qtgSession = row.id, ns.session
    b.title:SetText(ns:QuestTitle(row))
    b.detail:SetText(ns:PartyText(row) or row.reason)
    if GameTooltip and GameTooltip:GetOwner() == b then ns:ShowTooltip(b, row) end
end

local function collect()
    local list, pins = {}, {}
    for _, row in ipairs(ns.rows) do
        local peer = wanted(row)
        if peer then list[#list + 1] = row end
        if (peer or (grouped and grouped[row.id])) and ns.PartyFocus:IsPinned(row.id) then
            pins[#pins + 1] = row.id
        end
    end
    return list, pins
end

local function locked()
    if not InCombatLockdown() then return false end
    if not deferred and DaylightUI.AfterCombat then
        deferred = true
        DaylightUI.AfterCombat(function()
            deferred = nil
            Journal:Refresh()
        end, addon .. ":journal")
    end
    return true
end

-- Daylight's Stack appends pieces. Insert peer-only buttons after the
-- accepted party rows, ahead of the first ordinary zone. Move the tail as
-- a unit, including its saved offsets used by Reveal and controller focus.
local function insertPeers(s, rows, at)
    local pieces = s.pieces
    local first = pieces[1]
    local header = first and first.zone == PARTY and first
    if header and header.chevAt and header.chevAt ~= 0 then
        local count = tonumber(header.count:GetText()) or 0
        header.count:SetText(tostring(count + #rows))
        return at - 1
    end

    local empty = DaylightUI.L and DaylightUI.L["No quests yet."]
    if empty and #pieces == 1 and first.stackKey == "text:" .. empty then
        s:Begin()
        pieces = s.pieces
    end
    local tail, height = {}, s.y
    for i = at, #pieces do
        tail[#tail + 1], pieces[i] = pieces[i], nil
    end
    local prev = pieces[at - 1]
    s.y = prev and prev.stackY + prev:GetHeight() or 0
    if not header then
        s:Section(ns.preview and "Party quests (Preview)" or PARTY, {value = tostring(#rows)})
    end
    local size = DaylightUI.Style.SIZE
    buttons = {}
    for i, row in ipairs(rows) do
        local b = s:Piece("qtgParty", make, size.body + size.small + 10, 0, "qtg:" .. row.id)
        buttons[i] = b
        paint(b, row)
    end
    local last = #pieces
    if tail[1] then
        local shift = s.y + 8 - tail[1].stackY -- Daylight's gap between journal zones
        for _, b in ipairs(tail) do
            b.stackY = b.stackY + shift
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", s.child, "TOPLEFT", 0, -b.stackY)
            pieces[#pieces + 1] = b
        end
        s.y = height + shift
    end
    s:End()
    return last
end

local function fill(original, lift)
    local s = stack()
    local keep = s and s.Scrolled and s:Scrolled()
    clearPins()
    original(lift)
    displayed, buttons = nil, nil
    if not keep or stack() ~= s or not (s.Section and s.Piece and s.End and s.ScrollTo) then return end
    local at = indexSummary(s)
    if locked() then return end
    local rows, pins = collect()
    displayed, session, displayedPins = {}, ns.session, pins
    for i, row in ipairs(rows) do displayed[i] = row.id end
    local last = #rows > 0 and insertPeers(s, rows, at) or at - 1
    promotePins(s, pins, last)
    showPins(s, last)
    s:ScrollTo(keep)
end

local function sharedTip(b)
    local tip, id = GameTooltip, b and b.quest and b.quest.id
    local row = id and ns.byID[id]
    if not (ns.active and not ns.preview and ns.settings.inline and row and row.mine and (row.shared or row.explanation or row.hasTurnIns or row.levelNote)
        and ns.AddPartySummary and tip and tip:GetOwner() == b and tip:IsShown()) then return end
    ns.AddPartySummary(tip, row)
    local reason = row.shared and ns.Tracker and ns.Tracker:Exclusion(row)
    if reason then tip:AddLine(reason, 1, .82, .35, true) end
    tip:Show()
end

local function connect()
    local dui = DaylightUI
    local api = dui and dui.API
    if not (api and api.major == 1 and api.For and dui.GetModule and dui.Style and dui.Style.Text) then return end
    local mod = dui:GetModule("Quests")
    local j = mod and mod.ns and mod.ns.Journal
    if not (j and j.S and j.Read and j.Refresh and j.FillList) then return end
    local view = api.For(addon)
    local hook = view and view.Wrap and view.Wrap(j, "FillList", fill)
    if not hook then return end
    if not view.Wrap(j, "Read", read) then
        if view.Unhook then view.Unhook(hook) end
        return
    end
    host = j
    if view.Hook then
        if j.Tip then view.Hook(j, "Tip", sharedTip) end
        if j.Apply then
            view.Hook(j, "Apply", function()
                if ns.MapLog then ns.MapLog:Refresh() end
            end)
        end
    end
end

function Journal:Refresh()
    if not host and not ns.rows[1] then return end
    if not host then connect() end
    if not (host and host.frame and host.frame:IsVisible()) then
        clearPins()
        displayed = nil
        return
    end
    if locked() then return end
    -- Re-read if the set of accepted party quests changes. Daylight keeps
    -- the selected quest open when its details are being viewed.
    if changed() then
        host.Refresh(false)
        return
    end
    if not stack() then return end
    local rows, pins = collect()
    local rebuild = not displayed or #rows ~= #displayed or session ~= ns.session or #pins ~= #displayedPins
    if not rebuild then
        for i, id in ipairs(pins) do
            if displayedPins[i] ~= id then rebuild = true; break end
        end
    end
    if not rebuild then
        for i, row in ipairs(rows) do
            if displayed[i] ~= row.id then rebuild = true; break end
        end
    end
    if rebuild then
        host.FillList(false)
    elseif buttons then
        -- Progress changes alone should never reset scrolling or keyboard focus.
        for i, row in ipairs(rows) do paint(buttons[i], row) end
    end
end
