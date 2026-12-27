local _, ns = ...
local Menus = {}
ns.MapMenus = Menus

-- Questie passes RightButton through to the map for zoom and pings.
-- Resolve the actual mouse target at click time, independent of tooltips,
-- nearby objectives in a cluster, and recycled icon frames.
local function mouseTarget()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        return foci and foci[1]
    end
    if GetMouseFocus then return GetMouseFocus() end
end

local function registered(pin, id)
    local map = ns:Module("QuestieMap")
    if not (map and map.GetFramesForQuest) then return false end
    local frames = map:GetFramesForQuest(id)
    if not frames then return false end
    for _, frame in pairs(frames) do
        if frame == pin then return true end
    end
    return false
end

local function normalMenu(map, pin, id)
    if C_QuestLog and C_QuestLog.IsQuestDisabledForSession and C_QuestLog.IsQuestDisabledForSession(id) then return end
    local journal = ns.DaylightJournal
    if journal and journal.OpenMapMenu then
        local ok, opened = pcall(journal.OpenMapMenu, journal, id, pin)
        if ok and opened then return true end
        if not ok then journal.lastError = tostring(opened) end
    end
    if not QuestMapLogTitleButton_CreateContextMenu then return end
    -- The game's menu reads self.questID again when an action is chosen.
    -- Keep that ID stable even if the log is folded or the icon is reused.
    QuestMapLogTitleButton_CreateContextMenu({questID = id}, map)
    return true
end

local function dispatch(map)
    local pin = mouseTarget()
    if (issecretvalue and issecretvalue(pin)) or not pin or (pin.IsForbidden and pin:IsForbidden())
        or not pin:IsVisible() then return end
    if ns.BlizzardPins:OpenHoveredMenu(pin) then return true end
    if pin.miniMapIcon or pin.isManualIcon or pin.hidden or pin._needsUnload or not pin._loaded
        or (pin.texture and pin.texture.a == 0) or (pin.GetEffectiveAlpha and pin:GetEffectiveAlpha() == 0) then return end
    local data = pin.data
    if (issecretvalue and issecretvalue(data)) or type(data) ~= "table"
        or data.Type == "available" or data.Type == "manual" then return end
    local id = data.Id
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" or id <= 0 then return end
    local own = ns.PartyPins:OwnsIcon(pin)
    if not own and not registered(pin, id) then return end
    local inLog = ns.Adapter:InLog(id)
    if not own and inLog then return normalMenu(map, pin, id) end

    -- Supplemental QT objectives and teammates' quests without a personal
    -- log entry have party actions, never personal share/abandon controls.
    local row = ns.active and ns.byID[id]
    if row and (own or (inLog == false and not row.mine)) then
        ns:Open(id)
        return true
    end
end

local function onClick(map, button)
    if button ~= "RightButton" or map ~= WorldMapFrame or not map:IsShown()
        or not ns.settings.enabled or ns.preview or InCombatLockdown()
        or (IsModifierKeyDown and IsModifierKeyDown())
        or (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()) then return false end
    local ok, handled = pcall(dispatch, map)
    if not ok then Menus.lastError = tostring(handled) end
    return ok and handled == true
end

function Menus:Connect()
    local map = WorldMapFrame
    if not map or self.map == map or not map.AddCanvasClickHandler or InCombatLockdown() then return end
    -- After waypoint tools, before OpenMap's zoom handler (priority -1).
    local ok, err = pcall(map.AddCanvasClickHandler, map, onClick, 0)
    if ok then self.map = map else self.lastError = tostring(err) end
end
