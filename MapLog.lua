local _, ns = ...
local MapLog = {}
ns.MapLog = MapLog

-- Forever's QuestScrollFrame.Contents is a VerticalLayoutFrame. A single
-- ordinary layout child scrolls and clips like the other headers. It shares
-- the game's watch and focus state without claiming a native title button.
local section, watched, updating, queued, deferred, refreshJournal
local zoneBadges, turnIns, hooked = {}, {}, false
local HEADER, ROW = 22, 42
local SOURCE = "QuestieTogetherMapLog"

local function locked()
    return InCombatLockdown and InCombatLockdown()
end

-- Blizzard retains the real log entries and their quest-detail controls.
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
    if row and button.mine == row.mine and (eligible(row) or
        (button.zone and ns.BlizzardPins:CanMark(row))) then return row end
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

local function label(button, font, x, y, right)
    local text = button:CreateFontString(nil, "ARTWORK", font)
    text:SetPoint("TOPLEFT", button, "TOPLEFT", x, y)
    text:SetPoint("TOPRIGHT", button, "TOPRIGHT", -right, y)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

-- A refresh can sort the same button onto another quest during a click.
local function press(self)
    local b = self.ownerRow or self
    self.pressedID, self.pressedSession, self.pressedMine = b.id, b.session, b.mine
end

local function released(self)
    local b = self.ownerRow or self
    local same = not self.pressedID or (self.pressedID == b.id and self.pressedSession == b.session
        and self.pressedMine == b.mine)
    self.pressedID, self.pressedSession, self.pressedMine = nil, nil, nil
    if same and self:IsVisible() and not locked() then return current(b) end
end

local function titleAction(b, mouse)
    if not locked() then b:SetAttribute("clickbutton1", nil) end
    local row = released(b)
    if not row then return end
    if mouse == "RightButton" or ns.preview or not row.mine then
        -- With no anchor Questie opens at the cursor, so the menu stays
        -- put when the log scrolls or reuses this row for another quest.
        ns:Open(row.id)
        return
    end
    if mouse ~= "LeftButton" or ns.Adapter:InLog(row.id) ~= true then return end
    -- Resolve the original title at release. Blizzard recycles these
    -- buttons when the map changes or a zone folds.
    local title = QuestLogQuests_GetQuestButton and QuestLogQuests_GetQuestButton(row.id)
    if title and title.questID == row.id
        and not (title.HasAccessConstraints and title:HasAccessConstraints())
        and not (title.HasAnyForbiddenAspects and title:HasAnyForbiddenAspects(Enum.ForbiddenAspect.ScriptedInput)) then
        b:SetAttribute("clickbutton1", title)
    elseif QuestMapFrame_ShowQuestDetails then
        -- A folded zone may have no title button. Use the same details
        -- pane without closing or reopening the world map.
        QuestMapFrame_ShowQuestDetails(row.id)
    else
        ns:Open(row.id)
    end
end

-- The Daylight journal mounts the same controls on a separate child of
-- its native row. Both logs share press/release validation and tooltips.
function MapLog:NewFocus(b)
    local focus = CreateFrame("Button", nil, b)
    focus.ownerRow = b
    focus:SetSize(24, 24)
    focus:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
    focus.icon = focus:CreateTexture(nil, "ARTWORK")
    focus.icon:SetAllPoints()
    focus:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    focus:SetScript("OnEnter", function() enter(b) end)
    focus:SetScript("OnLeave", function() leave(b) end)
    focus:SetScript("OnHide", function() leave(b) end)
    focus:SetScript("OnMouseDown", press)
    focus:SetScript("OnClick", function(self, mouse)
        local row = released(self)
        if not row then return end
        if mouse == "RightButton" then ns:Open(row.id) return end
        ns.PartyFocus:Toggle(row, "journal")
        if b.journal then ns.DaylightJournal:Refresh() else MapLog:Refresh() end
    end)
    return focus
end

-- nil means this quest has no usable local watch control. An unwatched
-- quest returns false and still gets an empty checkbox.
local function watchState(row)
    local log = C_QuestLog
    if ns.preview or not row.mine or not (log and log.GetQuestWatchType and QuestMapQuestOptions_TrackQuest) then return end
    if ns.Adapter and ns.Adapter:InLog(row.id) == false then return end
    if log.IsQuestDisabledForSession then
        local ok, disabled = pcall(log.IsQuestDisabledForSession, row.id)
        if not ok or (issecretvalue and issecretvalue(disabled)) or disabled then return end
    end
    local ok, value = pcall(log.GetQuestWatchType, row.id)
    if ok and not (issecretvalue and issecretvalue(value)) then return value ~= nil end
end

function MapLog:NewWatch(b, track)
    local box = CreateFrame("Button", nil, b)
    box.ownerRow = b
    box:SetSize(14, 14)
    box:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -6)
    local square = box:CreateTexture(nil, "BACKGROUND")
    square:SetAtlas("questlog-icon-ticksquare", true)
    square:SetPoint("CENTER")
    box.check = box:CreateTexture(nil, "ARTWORK")
    box.check:SetAtlas("questlog-icon-checkmark-yellow", true)
    box.check:SetPoint("CENTER", box, "CENTER", 1, 1)
    box:SetHighlightAtlas("questlog-icon-ticksquare")
    box:RegisterForClicks("LeftButtonUp")
    box:SetScript("OnMouseDown", press)
    box:SetScript("OnClick", function(self)
        local row = released(self)
        if not row then return end
        if track then return track(b, row) end
        if watchState(row) == nil then return end
        -- This is the same toggle as the native log, including watch limits.
        QuestMapQuestOptions_TrackQuest(row.id)
        MapLog:Refresh()
    end)
    return box
end

local function newRow(parent, i)
    -- Let Blizzard forward the left click outside combat without making
    -- the scrolling list or its parents protected frames.
    local b = CreateFrame("Button", nil, parent, "InsecureActionButtonTemplate")
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -HEADER - (i - 1) * ROW)
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -HEADER - (i - 1) * ROW)
    b:SetHeight(ROW)
    b.title = label(b, "GameFontNormalLeft", 28, -5, 5)
    b.detail = label(b, "ObjectiveFont", 36, -23, 22)
    b.focus = MapLog:NewFocus(b)
    b.detail:SetTextColor(.85, .85, .85)
    b:SetHighlightAtlas("questlog-quest-glow-yellow")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b:SetScript("OnMouseDown", press)
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "click")
    b:SetScript("PreClick", titleAction)
    b:SetScript("PostClick", function(self)
        if not locked() then self:SetAttribute("clickbutton1", nil) end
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
        ns.Spoken:Clear(b)
        b:Hide()
    end
    f.visible = visible
end

-- A zone's POI is pooled separately from its title. Overlay only active
-- three-dot buttons. Blizzard still receives hovers and navigation clicks.
local function zoneBadge(poi)
    local layer = zoneBadges[poi]
    if not layer then
        layer = CreateFrame("Frame", nil, poi)
        layer:SetSize(24, 24)
        layer:SetPoint("CENTER")
        layer:SetFrameLevel(poi:GetFrameLevel() + 3)
        -- Follow the existing rim exactly when the game selects this POI.
        layer.qtgRing = poi.NormalTexture
        layer.icon = layer:CreateTexture(nil, "ARTWORK")
        layer.icon:SetAllPoints()
        -- A pooled button can reappear for a different quest before the
        -- next refresh, including a turn-in that must keep its native art.
        layer:SetScript("OnHide", function(self) self:Hide() end)
        zoneBadges[poi] = layer
    end
    return layer
end

local function updateZones(contents, target)
    local pool = contents and contents.buttonPool
    local styles = POIButtonUtil and POIButtonUtil.Style
    local keep = {}
    if pool and pool.EnumerateActive and styles and not ns.preview then
        for poi in pool:EnumerateActive() do
            local id = poi.GetQuestID and poi:GetQuestID()
            if not (issecretvalue and issecretvalue(id)) and id and poi:IsShown() and poi.GetStyle then
                local style, row = poi:GetStyle(), ns.byID[id]
                if style and style == styles.QuestInProgress and ns.BlizzardPins:CanMark(row) then
                    local layer = zoneBadge(poi)
                    ns.BlizzardPins:StyleBadge(layer, target == id, row)
                    layer:Show()
                    keep[layer] = true
                elseif style and style == styles.QuestComplete and ns.BlizzardPins:CanMarkTurnIn(row) then
                    local layer = ns.BlizzardPins:TurnInLayer(turnIns, poi, target == id)
                    if layer then keep[layer] = true end
                end
            end
        end
    end
    for _, layer in pairs(zoneBadges) do if not keep[layer] then layer:Hide() end end
    for _, layer in pairs(turnIns) do if not keep[layer] then layer:Hide() end end
end

local function hide()
    if not section then return end
    updateZones(nil)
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
        if refreshJournal then
            refreshJournal = nil
            local journal = ns.DaylightJournal
            if journal and journal.Refresh then
                local ok, err = pcall(journal.Refresh, journal)
                if not ok then journal.lastError = tostring(err) end
            end
        end
        MapLog:Refresh()
    end)
end

function MapLog:Schedule()
    -- Spoken settings and late voice packs can change without a quest event.
    refreshJournal = true
    schedule()
end

-- Entering or leaving any map pin rebuilds every zone POI. Recheck the
-- recycled buttons before this frame paints, or three dots flash through
-- unrelated badges. Keep the full layout refresh out of Blizzard's redraw.
local function afterLogUpdate()
    schedule()
    if updating or locked() or not ns.active or not section or not section:IsVisible() then return end
    local ok, err = pcall(updateZones, section:GetParent(), ns.PartyFocus:MapTarget())
    if not ok then MapLog.lastError = tostring(err) end
end

local function watch(scroll)
    if watched == scroll then return end
    if section and section:GetParent() ~= scroll.Contents then hide() section = nil end
    watched = scroll
    if not hooked and hooksecurefunc and QuestLogQuests_Update then
        hooked = pcall(hooksecurefunc, "QuestLogQuests_Update", afterLogUpdate)
    end
    scroll:HookScript("OnShow", schedule)
    scroll:HookScript("OnSizeChanged", schedule)
    scroll:HookScript("OnHide", function(self)
        if watched == self then pcall(hide) end
    end)
    if scroll.SearchBox then scroll.SearchBox:HookScript("OnTextChanged", schedule) end
end

function MapLog:PartyDetail(row)
    local detail = ns:PartyText(row)
    if not detail and row.mine and row.shared and ns.settings.inline and row.main and row.main.count then
        detail = "Party progress " .. row.main.count
    end
    return detail or row.reason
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
        "Left-click a quest you have for details. Right-click for party actions. Click a badge to focus a quest."
    -- EmptyText is centered 50px above the middle of the log. Blizzard
    -- can show it after this refresh when the last personal quest goes away.
    local overlaps = visible > 0 and height > scroll:GetHeight() / 2 - 74
    coverCaption(f, overlaps and scroll.EmptyText or nil)
    setRowCount(f, visible)
    local target = ns.PartyFocus:MapTarget()
    for i = 1, visible do
        local b, row = f.items[i], rows[i]
        if row.id ~= b.id or row.mine ~= b.mine or b.session ~= ns.session then leave(b) end
        b.id, b.session, b.mine = row.id, ns.session, row.mine
        ns.BlizzardPins:StyleBadge(b.focus, target == row.id, row)
        local checked = watchState(row)
        if checked ~= nil then
            b.watch = b.watch or MapLog:NewWatch(b)
            b.watch.check:SetShown(checked)
            b.watch:Show()
        elseif b.watch then b.watch:Hide() end
        local play = ns.Spoken:Update(b, row)
        local right = play and 40 or checked ~= nil and 21 or 5
        b.title:SetPoint("TOPRIGHT", b, "TOPRIGHT", -right, -5)
        b.title:SetText(ns:QuestTitle(row))
        b.detail:SetText(MapLog:PartyDetail(row))
        if ns.PinButton then b.pin = ns.PinButton:Attach(b, row, b, "TOPRIGHT", "TOPRIGHT", 0, -23, 16) end
        b:Show()
        if GameTooltip and GameTooltip:GetOwner() == b then tooltip(b, row) end
    end
    f:Show()
    if changed then scroll.Contents:Layout() end
    updateZones(scroll.Contents, target)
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
    if not (row and row.mine and (row.shared or row.explanation or row.hasTurnIns or row.levelNote or row.classNote) and ns.AddPartySummary) then return end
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
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("SUPER_TRACKING_CHANGED")
events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "CVAR_UPDATE" and ((issecretvalue and issecretvalue(name))
        or type(name) ~= "string" or name:lower() ~= "questpoi") then return end
    if event ~= "ADDON_LOADED" or (not watched and QuestScrollFrame)
        or name == "DaylightUI_Quests" or name == "Spoken_Quests" or name == "Spoken" then MapLog:Schedule() end
end)
