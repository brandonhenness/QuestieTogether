local addon, ns = ...
local Journal = {}
ns.DaylightJournal = Journal

-- Daylight's journal veils the regular map log independently of its tracker.
local PARTY = "Party quests"
local host, buttons, deferred, grouped, inLog, displayed, session
local PIN, BADGE = 15, 18
local decorated = {}
local displayedPins, displayedLast
local highlighted, hoverID

function Journal:Visible()
    local f = host and host.frame
    return f and f:IsShown() or false
end

local function stack()
    local f = host and host.frame
    if f and f:IsVisible() and f.list and host.S.page == "list" then
        return f.list.stack
    end
end

-- Our map button sits above the game's quest pin. Daylight can reveal
-- accepted quests itself, but it doesn't own the teammate-only rows.
function Journal:MapHover(id)
    if highlighted then highlighted:UnlockHighlight(); highlighted = nil end
    hoverID = id
    local s = stack()
    if not s then return end
    if host.MapHover then pcall(host.MapHover, id and {id} or nil) end
    if not id or not buttons then return end
    for _, b in ipairs(buttons) do
        if b.qtgID == id and b.qtgSession == ns.session and b:IsVisible() then
            b:LockHighlight()
            highlighted = b
            if s.Reveal then pcall(s.Reveal, s, b) end
            break
        end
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
            inLog[q.id] = q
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

local function track(layer, row)
    local q = layer:GetParent().quest
    if q and q.id == row.id and row.mine and not ns.preview
        and (not ns.Adapter or ns.Adapter:InLog(row.id) == true) then
        host.Track(q)
    end
end

-- Daylight repositions a pressed title relative to the level, or directly
-- on the row when levels are disabled. Keep both layouts clear of the icon.
local function unlevelled(b, shift)
    local layer = decorated[b]
    if layer and not b.leveled then
        b.title:SetPoint("LEFT", b, "LEFT", b.textX + BADGE, layer.lift + shift)
    end
end

local function controls(b)
    local layer = CreateFrame("Frame", nil, b)
    layer:SetAllPoints()
    layer.journal = true
    layer.focus = ns.MapLog:NewFocus(layer)
    layer.focus:SetSize(BADGE, BADGE)
    if b.quest then
        b:HookScript("OnMouseDown", function(self, button)
            unlevelled(self, -1)
            local active = decorated[self]
            self.qtgMenu = button == "RightButton" and active and not active.zone
                and {id = active.id, session = active.session} or nil
        end)
        b:HookScript("OnMouseUp", function(self) unlevelled(self, 0) end)
    end
    b.qtgControls = layer
    return layer
end

local function fitTag(b)
    if not (b.tag and b.tag:IsShown()) then return end
    local w, sw = b.title:GetWidth(), b.title:GetStringWidth()
    if not (issecretvalue and (issecretvalue(w) or issecretvalue(sw))) and w and sw and w > 0 then
        b.tag:SetPoint("LEFT", b.title, "LEFT", math.min(sw, w) + 5, 0)
    end
end

local function clear(b)
    local layer = decorated[b]
    if not layer then return end
    if b == highlighted then b:UnlockHighlight(); highlighted = nil end
    decorated[b] = nil
    ns.PinButton:Detach(b)
    ns.Spoken:Clear(layer)
    layer:Hide()
    layer.id, layer.session, layer.mine = nil, nil, nil
    if b.quest then
        b.dot:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.level:SetPoint("LEFT", b, "LEFT", layer.levelX, 0)
        if not b.leveled then b.title:SetPoint("LEFT", b, "LEFT", b.textX, 0) end
        b.prog:SetPoint("RIGHT", b, "RIGHT", -6, 0)
        fitTag(b)
    end
end

local function clearAll()
    for b in pairs(decorated) do clear(b) end
end

local function placeTitle(b, layer, right)
    local y = layer.lift
    b.dot:SetPoint("LEFT", b, "LEFT", BADGE + 4, y)
    b.level:SetPoint("LEFT", b, "LEFT", BADGE + layer.levelX, y)
    unlevelled(b, 0)
    b.prog:SetPoint("RIGHT", b, "RIGHT", -right, y)
    fitTag(b)
end

-- Only the summary gains a second line. Zone entries and search results
-- retain Daylight's compact layout, native watch dot, progress and menus.
local function decorate(b, row, target, zone)
    local layer = decorated[b]
    if layer and (layer.session ~= ns.session or layer.id ~= row.id or layer.mine ~= row.mine) then
        clear(b)
        layer = nil
    end
    local fresh = not layer
    if fresh then
        layer = b.qtgControls or controls(b)
        decorated[b] = layer
        layer.id, layer.mine, layer.session, layer.zone = row.id, row.mine, ns.session, zone
        layer.lift = zone and 0 or (DaylightUI.Style.SIZE.small + 5) / 2
        if b.quest then layer.levelX = select(4, b.level:GetPoint(1)) or 0 end
        local line = b:GetHeight() - 2 * layer.lift
        layer.buttonY = -math.max(0, (line - 14) / 2)
        local y = zone and 0 or -math.max(0, (line - BADGE) / 2)
        layer.focus:ClearAllPoints()
        layer.focus:SetPoint(zone and "LEFT" or "TOPLEFT", layer, zone and "LEFT" or "TOPLEFT", 0, y)
        if layer.watch then layer.watch:Hide() end
        if layer.detail then layer.detail:Hide() end
        layer:Show()
    end
    ns.BlizzardPins:StyleBadge(layer.focus, target == row.id, row, b.quest and b.quest.state == "ready")
    if zone then
        if fresh then placeTitle(b, layer, 6) end
        return
    end
    local play = ns.Spoken:Update(layer, row)
    if play then
        layer.play:ClearAllPoints()
        layer.play:SetPoint("TOPRIGHT", layer, "TOPRIGHT", b.quest and -22 or -4, layer.buttonY)
    end
    if b.quest then
        if host.Track then
            layer.watch = layer.watch or ns.MapLog:NewWatch(layer, track)
            layer.watch:SetPoint("TOPRIGHT", layer, "TOPRIGHT", -4, layer.buttonY)
            layer.watch.check:SetShown(b.quest.watched == true)
            layer.watch:Show()
        end
        if not layer.detail then
            layer.detail = DaylightUI.Style.Text(layer, DaylightUI.Style.SIZE.small, "LEFT")
            layer.detail:SetPoint("BOTTOMLEFT", layer, "BOTTOMLEFT", BADGE + 6, 3)
            layer.detail:SetPoint("BOTTOMRIGHT", layer, "BOTTOMRIGHT", -PIN - 8, 3)
            layer.detail:SetWordWrap(false)
        end
        layer.detail:SetText(ns.MapLog:PartyDetail(row))
        layer.detail:Show()
        if fresh or play ~= layer.voiced then placeTitle(b, layer, play and 40 or 23) end
    else
        b.title:SetPoint("TOPRIGHT", b, "TOPRIGHT", play and -23 or -6, -3)
        if fresh and row.id == hoverID and not ns.preview then
            b:LockHighlight()
            highlighted = b
        end
    end
    layer.voiced = play
    if fresh then ns.PinButton:Attach(b, row, b, "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 2, PIN) end
end

local function refreshControls(s, last, layout)
    local target, shift = ns.PartyFocus:MapTarget(), 0
    for i, b in ipairs(s.pieces) do
        if shift > 0 then
            b.stackY = b.stackY + shift
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", s.child, "TOPLEFT", 0, -b.stackY)
        end
        local row = ns.byID[partyID(b)]
        local zone = i > last
        local ready = b.quest and b.quest.state == "ready"
        if row and (not zone or (not ready and ns.BlizzardPins:CanMark(row))
            or ns.BlizzardPins:CanMarkTurnIn(row, ready)) then
            if layout and b.quest and not zone then
                local extra = DaylightUI.Style.SIZE.small + 5
                b:SetHeight(b:GetHeight() + extra)
                shift = shift + extra
            end
            decorate(b, row, target, zone)
        else
            clear(b)
        end
    end
    if layout and (shift > 0 or buttons) then
        s.y = s.y + shift
        s:End()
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
    b.title = line(style.SIZE.body, BADGE + 4, "TOP", -3)
    b.detail = line(style.SIZE.small, BADGE + 6, "BOTTOM", 3)
    b:SetScript("OnMouseDown", function(self)
        self.pressID, self.pressSession = self.qtgID, self.qtgSession
    end)
    b:SetScript("OnClick", function(self)
        local row = current(self)
        local same = not self.pressID or (self.pressID == self.qtgID and self.pressSession == self.qtgSession)
        self.pressID, self.pressSession = nil, nil
        if same and row and not InCombatLockdown() then ns:Open(row.id) end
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
    return last
end

local function fill(original, lift)
    local s = stack()
    local keep = s and s.Scrolled and s:Scrolled()
    clearAll()
    original(lift)
    displayed, buttons = nil, nil
    if not keep or stack() ~= s or not (s.Section and s.Piece and s.End and s.ScrollTo) then return end
    local at = indexSummary(s)
    if locked() then return end
    if host.S.query ~= "" then
        refreshControls(s, 0)
        return
    end
    local rows, pins = collect()
    displayed, session, displayedPins = {}, ns.session, pins
    for i, row in ipairs(rows) do displayed[i] = row.id end
    local last = #rows > 0 and insertPeers(s, rows, at) or at - 1
    promotePins(s, pins, last)
    displayedLast = last
    refreshControls(s, last, true)
    s:ScrollTo(keep)
end

-- Only the summary uses QT's cursor menu. The original zone copy still
-- opens Daylight's menu, including its track, share and abandon actions.
local function menu(original, q, owner)
    local layer = decorated[owner]
    local press = owner and owner.qtgMenu
    if press then
        owner.qtgMenu = nil
        if not layer or layer.zone or press.id ~= layer.id or press.session ~= layer.session then return end
    end
    if not layer or layer.zone then return original(q, owner) end
    if not InCombatLockdown() and layer.session == ns.session and layer:IsVisible()
        and q and q.id == layer.id and ns.PartyFocus:ShouldGroup(ns.byID[q.id]) then
        ns:Open(q.id)
    end
end

local function sharedTip(b)
    local tip, id = GameTooltip, b and b.quest and b.quest.id
    local row = id and ns.byID[id]
    if not (ns.active and not ns.preview and ns.settings.inline and row and row.mine and (row.shared or row.explanation or row.hasTurnIns or row.levelNote or row.classNote)
        and ns.AddPartySummary and tip and tip:GetOwner() == b and tip:IsShown()) then return end
    ns.AddPartySummary(tip, row)
    local reason = row.shared and ns.Tracker and ns.Tracker:Exclusion(row)
    if reason then tip:AddLine(reason, 1, .82, .35, true) end
    tip:Show()
end

local function getJournal()
    local dui = DaylightUI
    local mod = dui and dui.GetModule and dui:GetModule("Quests")
    return mod and mod.ns and mod.ns.Journal
end

-- A regular map icon uses the original zone entry's menu, even when
-- the same quest also appears under Party quests or its zone is folded.
function Journal:OpenMapMenu(id, pin)
    local j = host or getJournal()
    if not (j and j.Menu and j.frame and j.frame:IsVisible()) then return false end
    local quest = host and inLog and inLog[id]
    if not quest and j.Read then
        -- Solo players can open the map before any party hooks are needed.
        for _, zone in ipairs(j.Read().groups) do
            for _, q in ipairs(zone.quests) do
                if q.id == id then quest = q break end
            end
            if quest then break end
        end
    end
    if not quest then return false end
    j.Menu(quest, pin)
    return true
end

local function connect()
    local dui = DaylightUI
    local api = dui and dui.API
    if not (api and api.major == 1 and api.For and dui.GetModule and dui.Style and dui.Style.Text) then return end
    local j = getJournal()
    if not (j and j.S and j.Read and j.Refresh and j.FillList) then return end
    local view = api.For(addon)
    local hook = view and view.Wrap and view.Wrap(j, "FillList", fill)
    if not hook then return end
    if not view.Wrap(j, "Read", read) then
        if view.Unhook then view.Unhook(hook) end
        return
    end
    host = j
    if j.Menu then view.Wrap(j, "Menu", menu) end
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
        clearAll()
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
    local s = stack()
    if not s then return end
    if host.S.query ~= "" then
        refreshControls(s, 0)
        return
    end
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
    else
        -- Progress changes alone should never reset scrolling or keyboard focus.
        if buttons then
            for i, row in ipairs(rows) do paint(buttons[i], row) end
        end
        refreshControls(s, displayedLast)
    end
end
