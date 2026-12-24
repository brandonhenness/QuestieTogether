local _, ns = ...
local MapLog = {}
ns.MapLog = MapLog

-- Forever's QuestScrollFrame.Contents is a VerticalLayoutFrame. A single
-- ordinary layout child scrolls and clips like the other headers. It owns no
-- Blizzard quest IDs, watches, title buttons, POIs or selected quest state.
local section, watched, updating, queued, deferred
local HEADER, ROW = 22, 36
local SOURCE = "QuestieTogetherMapLog"

local function locked()
    return InCombatLockdown and InCombatLockdown()
end

-- This list is a party summary. Blizzard retains the real log entries,
-- including their track, abandon and quest-detail controls under each zone.
local function eligible(row)
    if not row then return false end
    if ns.preview then return not row.previewHidden end
    if not ns.active or row.outOfArea then return false end
    if row.mine then return ns.PartyFocus:ShouldGroup(row) end
    return ns.PartyFocus:IsPeerQuest(row)
end

local function current(button)
    if not button.id or button.session ~= ns.session or not button:IsVisible() then return end
    local row = ns.byID[button.id]
    if eligible(row) and button.mine == row.mine then return row end
end

local function leave(button)
    if GameTooltip and GameTooltip:GetOwner() == button then GameTooltip:Hide() end
    if button.highlighted then
        button.highlighted = nil
        local hover = ns:Module("QuestMapHover")
        if hover and hover.ClearQuest then pcall(hover.ClearQuest, SOURCE) end
    end
end

local function tooltip(button, row)
    ns:ShowTooltip(button, row, tooltip)
    local reason = row.mine and ns.Tracker and ns.Tracker:Exclusion(row)
    if reason and GameTooltip and GameTooltip:GetOwner() == button then
        GameTooltip:AddLine(reason, 1, .82, .35, true)
        GameTooltip:Show()
    end
end

local function enter(button)
    local row = current(button)
    if not row then return end
    if not ns.preview and not locked() then
        local hover = ns:Module("QuestMapHover")
        if hover and hover.HighlightQuest then
            button.highlighted = pcall(hover.HighlightQuest, row.id, SOURCE)
        end
    end
    if not (Questie and Questie.db and Questie.db.profile and Questie.db.profile.enableTooltips == false) then
        tooltip(button, row)
    end
end

local function label(button, font, x, y)
    local text = button:CreateFontString(nil, "ARTWORK", font)
    text:SetPoint("TOPLEFT", button, "TOPLEFT", x, y)
    text:SetPoint("TOPRIGHT", button, "TOPRIGHT", -5, y)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function newRow(parent, i)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -HEADER - (i - 1) * ROW)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -HEADER - (i - 1) * ROW)
    b:SetHeight(ROW)
    b.title = label(b, "GameFontNormalLeft", 20, -3)
    b.detail = label(b, "ObjectiveFont", 28, -19)
    b.detail:SetTextColor(.85, .85, .85)
    b:SetHighlightAtlas("questlog-quest-glow-yellow")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b:SetScript("OnClick", function(self)
        local row = current(self)
        if row and not locked() then ns:Open(row.id, self) end
    end)
    return b
end

local function create(contents)
    local f = CreateFrame("Frame", nil, contents)
    f:Hide()
    -- Blizzard assigns positive indices each draw. Leave that sequence alone.
    f.layoutIndex, f.leftPadding, f.topPadding, f.bottomPadding = -16001, 9, 3, 4
    f.items, f.visible = {}, 0
    -- QuestLogHeaderTemplate uses this same visual with a quest-log click
    -- handler. Here the +/- operates only on this section.
    f.header = CreateFrame("Button", nil, f, "ListHeaderVisualTemplate,ListHeaderCodeTemplate")
    f.header:SetPoint("TOPLEFT")
    f.header:SetPoint("TOPRIGHT")
    f.header:SetHeight(HEADER)
    f.header:SetClickHandler(function()
        if locked() or f ~= section or not f:IsVisible() then return end
        f.collapsed = not f.collapsed
        MapLog:Refresh()
    end)
    return f
end

-- Blizzard's empty-log caption is fixed to the viewport, outside Contents.
-- Leave its shown state to Blizzard and restore its opacity when uncovered.
local function coverCaption(f, caption)
    if caption == f.caption then return end
    if f.caption and f.caption:GetAlpha() == 0 then f.caption:SetAlpha(f.captionAlpha) end
    f.caption = caption
    if caption then
        f.captionAlpha = caption:GetAlpha()
        caption:SetAlpha(0)
    end
end

local function setRowCount(f, visible)
    for i = #f.items + 1, visible do f.items[i] = newRow(f, i) end
    for i = visible + 1, f.visible do
        local b = f.items[i]
        leave(b)
        b.id, b.session, b.mine = nil, nil, nil
        if ns.PinButton then ns.PinButton:Detach(b) end
        b:Hide()
    end
    f.visible = visible
end

local function hide()
    if not section then return end
    coverCaption(section, nil)
    if not section:IsShown() then return end
    section:Hide()
    setRowCount(section, 0)
    local contents = section:GetParent()
    if contents:IsVisible() then
        if locked() then deferred = contents else contents:Layout() end
    end
end

local function schedule()
    if queued or updating or not (ns.active or ns.preview or deferred) then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        MapLog:Refresh()
    end)
end

local function watch(scroll)
    if watched == scroll then return end
    if section and section:GetParent() ~= scroll.Contents then hide() section = nil end
    watched = scroll
    scroll:HookScript("OnShow", schedule)
    scroll:HookScript("OnSizeChanged", schedule)
    scroll:HookScript("OnHide", function(self)
        if watched == self then pcall(hide) end
    end)
    if scroll.SearchBox then scroll.SearchBox:HookScript("OnTextChanged", schedule) end
end

local function populate(f, rows, scroll, width)
    if ns.session ~= f.session then
        f.session, f.collapsed = ns.session, false
    end
    -- The stock log and OpenMap scroll the entire layout, including the
    -- zone headers below us. Only grow the button pool as rows are needed.
    local visible = f.collapsed and 0 or #rows
    local height = HEADER + visible * ROW
    local changed = not f:IsShown() or f:GetHeight() ~= height or f:GetWidth() ~= width
    f:SetSize(width, height)
    f.header:SetHeaderText(ns.preview and "Party quests (Preview)" or ("Party quests (" .. #rows .. ")"))
    f.header:UpdateCollapsedState(f.collapsed)
    f.header.tooltipText = ns.preview and "Sample quests" or
        "Compare party progress or ask for a quest. Use the original entry under its zone to track it."
    -- EmptyText is centered 50px above the middle of the log. Blizzard
    -- can show it after this refresh when the last personal quest goes away.
    local overlaps = visible > 0 and height > scroll:GetHeight() / 2 - 74
    coverCaption(f, overlaps and scroll.EmptyText or nil)
    setRowCount(f, visible)
    for i = 1, visible do
        local b, row = f.items[i], rows[i]
        if row.id ~= b.id or row.mine ~= b.mine or b.session ~= ns.session then leave(b) end
        b.id, b.session, b.mine = row.id, ns.session, row.mine
        b.title:SetText(ns:QuestTitle(row))
        local detail = ns:PartyText(row)
        if not detail and row.mine and row.shared and ns.settings.inline and row.main and row.main.count then
            detail = "Party progress " .. row.main.count
        end
        b.detail:SetText(detail or row.reason)
        if ns.PinButton then ns.PinButton:Attach(b, row, b, "TOPLEFT", "TOPLEFT", 1, -2, 16) end
        b:Show()
        if GameTooltip and GameTooltip:GetOwner() == b then tooltip(b, row) end
    end
    f:Show()
    if changed then scroll.Contents:Layout() end
end

local function update()
    if deferred and not locked() then
        local contents = deferred
        deferred = nil
        if contents:IsVisible() then contents:Layout() end
    end
    if locked() or not (ns.active or ns.preview) or not ns.rows[1] then hide() return end
    if ns.DaylightJournal and ns.DaylightJournal:Visible() then hide() return end
    local panel = QuestMapFrame and QuestMapFrame.QuestsFrame
    local scroll = panel and panel.ScrollFrame or QuestScrollFrame
    local contents = scroll and scroll.Contents
    if not (contents and contents.Layout) then hide() return end
    watch(scroll)
    if not scroll:IsVisible() or (scroll.NoSearchResultsText and scroll.NoSearchResultsText:IsShown())
        or (scroll.SearchBox and scroll.SearchBox:GetText() ~= "") then hide() return end
    local width = math.min(289, math.floor(scroll:GetWidth()) - 15)
    if width < 150 then hide() return end
    local rows, missing = {}, {}
    for _, row in ipairs(ns.rows) do
        if eligible(row) then
            local list = (ns.preview or row.mine or ns.PartyFocus:IsPinned(row.id)) and rows or missing
            list[#list + 1] = row
        end
    end
    for _, row in ipairs(missing) do rows[#rows + 1] = row end
    if #rows == 0 then hide() return end
    section = section or create(contents)
    populate(section, rows, scroll, width)
end

function MapLog:Refresh()
    if updating then return end
    updating = true
    local ok, err = pcall(update)
    if not ok then
        self.lastError = tostring(err)
        pcall(hide)
    end
    updating = false
end

local function sharedTooltip(button, id)
    local tip = GameTooltip
    if not ns.active or ns.preview or not ns.settings.inline or not tip or not tip:IsShown()
        or tip:GetOwner() ~= button or (issecretvalue and issecretvalue(id)) then return end
    local row = ns.byID[id]
    if not (row and row.mine and (row.shared or row.explanation or row.hasTurnIns or row.levelNote) and ns.AddPartySummary) then return end
    ns.AddPartySummary(tip, row)
    tip:Show()
end

-- The map emits this after painting its own tooltip. Never replace OnEnter
-- or ask the game to open quest details for a quest it doesn't own.
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("QuestMapLogTitleButton.OnEnter", function(_, button, id)
        pcall(sharedTooltip, button, id)
    end, MapLog)
end
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" or (not watched and QuestScrollFrame) then schedule() end
end)
