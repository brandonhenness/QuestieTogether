local _, ns = ...
local Nameplates = {}
ns.Nameplates = Nameplates

-- An icon represents either drops or kill credit. Union the matching objectives
-- per player, keeping an unknown report distinct from a finished objective.
local ABSENT, DONE, UNKNOWN, NEED = 0, 1, 2, 3
local function needs(player, entry)
    if player.pastStep or player.turnedIn then return DONE end
    if not player.verified then return UNKNOWN end
    local q = player.quest
    if not q then return player.state == "Not in log" and ABSENT or UNKNOWN end
    if q.ready then return DONE end
    local obj = q.objectives[entry.index]
    if not obj or obj.kind ~= entry.kind then return UNKNOWN end
    if obj.done then return DONE end
    if not obj.need or not obj.have or obj.need <= 0 then return UNKNOWN end
    return obj.have < obj.need and NEED or DONE
end

local function classify(entries, kind)
    local slots, count, partial = {}, 0, false
    for _, entry in ipairs(entries) do
        local row = entry.kind == kind and ns.byID[entry.id]
        if row then
            for i, player in ipairs(row.players) do
                slots[i] = math.max(slots[i] or ABSENT, needs(player, entry))
            end
        end
    end
    for _, slot in ipairs(slots) do
        if slot == NEED then count = count + 1 end
        if slot == UNKNOWN then partial = true end
    end
    -- The index only contains unfinished objectives. If the only evidence
    -- is a Questie report, keep the gray icon without lighting a player.
    if count == 0 and not partial then return end
    local status = partial and "uncertain" or count == #slots and "all" or
        slots[1] ~= NEED and "others" or count == 1 and "mine" or "some"
    return {color = ns.NameplateColors[status], slots = slots, kind = kind, count = count}
end

local function choose(entries, kind)
    if kind then return classify(entries, kind) end
    -- A teammate may still need a mob after the native icon disappears.
    -- Prefer a personal task, then the task that helps the most players.
    local kill, loot = classify(entries, "monster"), classify(entries, "item")
    if not kill or not loot then return kill or loot end
    local myKill, myLoot = kill.slots[1] == NEED, loot.slots[1] == NEED
    if myKill ~= myLoot then return myKill and kill or loot end
    return kill.count >= loot.count and kill or loot
end

local function restricted(v)
    return issecretvalue and issecretvalue(v)
end

-- The roster and each goal use the same indices: player, party1 ... party4.
-- Read class information once per party refresh, never from an enemy plate.
local classColors = {}
local function classColor(unit)
    local class
    if UnitClassBase then class = UnitClassBase(unit) end
    if restricted(class) then return end
    if not class and UnitClass then class = select(2, UnitClass(unit)) end
    if restricted(class) or type(class) ~= "string" then return end
    local rgb = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, b
    if rgb then r, g, b = rgb.r, rgb.g, rgb.b
    elseif GetClassColor then r, g, b = GetClassColor(class) end
    if restricted(r) or restricted(g) or restricted(b) then return end
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then return {r, g, b} end
end

local function refreshClasses()
    for i = 1, 5 do
        classColors[i] = nil
        local member = ns.members[i]
        if ns.settings.classMarks and member then
            local ok, color = pcall(classColor, member.unit)
            if ok then classColors[i] = color end
        end
    end
end

local function usable(frame)
    if restricted(frame) or (type(frame) ~= "table" and type(frame) ~= "userdata") then return false end
    return not (frame.IsForbidden and frame:IsForbidden())
end

-- Only the painted strip follows the frames. Goals, personal credit and
-- class colors keep their original roster indices, with the player at 1.
local displayOrder
local function compactOrder(frames)
    local indices, order = {}, {}
    for i, member in ipairs(ns.members) do indices[member.unit] = i end
    for _, frame in ipairs(frames) do
        if not usable(frame) then return end
        local unit = frame.unit
        if restricted(unit) then return end
        local index = indices[unit]
        -- Edit Mode can fill empty slots with extra copies of the player.
        if index == false then return end
        if index then
            order[#order + 1] = index
            indices[unit] = false
        end
    end
    if #order == #ns.members then return order end
end

local roleRank = {TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4}
local function roleOrder(byName, hideSelf)
    if not UnitGroupRolesAssigned then return end
    local order, ranks, names = {}, {}, {}
    for i, member in ipairs(ns.members) do
        order[i] = i
        if hideSelf and i == 1 then
            ranks[i] = 0 -- Keep a separate first mark when Daylight hides your own tile.
        else
            local role = UnitGroupRolesAssigned(member.unit)
            if restricted(role) or not roleRank[role] then return end
            ranks[i] = roleRank[role]
        end
        if byName then
            local name = UnitName and UnitName(member.unit)
            names[i] = not restricted(name) and name or member.name
        end
    end
    -- Blizzard breaks role ties by name. Daylight uses roster index.
    table.sort(order, function(a, b)
        if ranks[a] ~= ranks[b] then return ranks[a] < ranks[b] end
        if byName and names[a] ~= names[b] then return names[a] < names[b] end
        return a < b
    end)
    return order
end

local function partyOrder()
    if #ns.members < 2 then return end
    -- Daylight can keep Blizzard's party frames running invisibly for controller targeting.
    local api = DaylightUI and DaylightUI.API
    if api and api.GetSetting and api.IsModuleEnabled and api.IsModuleEnabled("UnitFrames") then
        local get = api.GetSetting
        local raid = get("UnitFrames", "raid.showInParty") and get("UnitFrames", "raid.enabled")
        local group = raid and "raid." or "party."
        if raid or get("UnitFrames", "party.enabled") then
            local sort = get("UnitFrames", group .. "sortBy")
            if sort == "role" or sort == "grouprole" then
                return roleOrder(false, get("UnitFrames", group .. "hideSelf"))
            end
            return
        end
    end

    local frame = CompactPartyFrame
    if usable(frame) and frame:IsVisible() then
        local order = frame.memberUnitFrames and compactOrder(frame.memberUnitFrames)
        if order then return order end
        -- The compact frame can be between assignments during a layout change.
        if CRFSort_Role and frame.flowSortFunc == CRFSort_Role then return roleOrder(true) end
    end

    local setting = Enum and Enum.EditModeUnitFrameSetting
    if usable(PartyFrame) and PartyFrame.GetSettingValue and setting and setting.SortPlayersBy
        and Enum.SortPlayersBy and Enum.SortPlayersBy.Role and EditModeManagerFrame
        and EditModeManagerFrame.UseRaidStylePartyFrames and EditModeManagerFrame:UseRaidStylePartyFrames()
        and PartyFrame:GetSettingValue(setting.SortPlayersBy) == Enum.SortPlayersBy.Role then
        return roleOrder(true)
    end
end

local leavingWorld = false
local function profile()
    if leavingWorld or not ns.active or ns.preview or not ns.settings.enabled or not ns.settings.nameplates
        or not next(ns.byID) or not Questie or not Questie.db or not ns:Module("QuestieNameplate")
        or (Questie.IsForever and IsInInstance()) then return end
    return Questie.db.profile
end

local function art(p, kind)
    local loot = kind == "item"
    if p.iconTheme ~= "pfquest" then
        local path = p[loot and "ICON_LOOT" or "ICON_SLAY"]
        if path then return path end
    end
    return Questie.icons and Questie.icons[loot and "loot" or "slay"]
end

local function matches(actual, path)
    if restricted(actual) or not actual or not path then return false end
    if actual == path then return true end
    if type(actual) == "string" and type(path) == "string" then
        return actual:lower():gsub("/", "\\") == path:lower():gsub("/", "\\")
    end
    if type(actual) == "number" and type(path) == "string" and GetFileIDFromPath then
        return actual == GetFileIDFromPath(path)
    end
    return false
end

-- Forever can restrict measurement of a plate and every region anchored to it.
-- Questie records lastIcon on its pooled plates. Its target icon instead uses
-- frame level 11. Identify those without reading any coordinates or dimensions.
local function native(parent, p, target)
    for _, child in ipairs({parent:GetChildren()}) do
        if usable(child) and usable(child.Icon) and not restricted(child.lastIcon) then
            local level = target and child:GetFrameLevel()
            local candidate = target and not restricted(level) and level == 11 or child.lastIcon
            if candidate and child:IsShown() and child.Icon.IsShown and child.Icon:IsShown() then
                local texture = child.Icon
                local value = child.lastIcon or (texture.GetTextureFilePath and texture:GetTextureFilePath())
                if restricted(value) then return child end
                for _, kind in ipairs({"monster", "item"}) do
                    local path = art(p, kind)
                    if matches(value, path) or (texture.GetTexture and matches(texture:GetTexture(), path)) then
                        return child, kind
                    end
                end
                return child
            end
        end
    end
end

local function targetParent()
    -- Keep the fallback attached to the same target frame Questie uses.
    if ElvUF_Target then return ElvUF_Target, "LOW" end
    if PitBull4_Frames_Target then return PitBull4_Frames_Target end
    if AzeriteUnitFrameTarget or GwTargetUnitFrame or InvenUnitFrames_Target then
        return AzeriteUnitFrameTarget or GwTargetUnitFrame or InvenUnitFrames_Target, "LOW"
    end
    local custom = SUFUnittarget or XPerl_Target or EllesmereUIUnitFrames_Target
    if custom then return custom end
    if LUFUnittarget and LUFUnittarget:IsEnabled() then return LUFUnittarget, LUFUnittarget:GetFrameStrata() end
    return TargetFrame
end

local function daylight(token)
    local api = DaylightUI and DaylightUI.API
    if not api or type(api.GetNameplate) ~= "function" then return end
    local ok, plate = pcall(api.GetNameplate, token)
    if ok and usable(plate) and plate.questShownNow and usable(plate.questArt) and plate.questArt:IsShown() then
        local kind = plate.questKindNow
        -- Follow Daylight's cached layout height without measuring the frame.
        local h = plate.laid and plate.laid.h
        local size = not restricted(h) and type(h) == "number" and math.max(10, math.floor(h * 1.1 + 0.5)) or 14
        return plate.questArt, kind == "kill" and "monster" or kind == "loot" and "item" or nil, size
    end
end

local active, unused = {}, {}
local function make()
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    f:EnableMouse(false)
    f.halo = f:CreateTexture(nil, "BACKGROUND")
    f.halo:SetTexture(Questie.icons and Questie.icons.glow or "Interface\\AddOns\\Questie\\Icons\\glow.blp")
    f.halo:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.halo:SetBlendMode("ADD")
    f.symbol = f:CreateTexture(nil, "ARTWORK")
    f.symbol:SetAllPoints(f)
    f.base = f:CreateTexture(nil, "BORDER")
    f.marks, f.badges = {}, {}
    for i = 1, 5 do f.marks[i] = f:CreateTexture(nil, "OVERLAY") end
    return f
end

local function detach(f)
    if not usable(f) then return end
    f:Hide()
    f:ClearAllPoints()
    f:SetParent(UIParent)
    unused[#unused + 1] = f
end

local function release(token)
    local f = active[token]
    if not f then return end
    active[token] = nil
    -- Removal can arrive after the plate has become restricted.
    pcall(detach, f)
end

local function rect(tex, f, x, y, width, height, r, g, b)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
    tex:SetSize(width, height)
    tex:SetColorTexture(r, g, b, 1)
    tex:Show()
end

-- Use Questie's own green ready check and silver quest question mark.
-- Keep them square even when a two-player slot is much wider than tall.
local function badge(f, i, done, width, height)
    local icon = f.badges[i]
    if not icon then
        icon = f:CreateTexture(nil, "OVERLAY", nil, 1)
        icon:SetPoint("CENTER", f.marks[i], "CENTER", 0, 0)
        f.badges[i] = icon
    end
    local art = Questie.icons or {}
    if done then
        icon:SetTexture(art.checkmark or "Interface\\RaidFrame\\ReadyCheck-Ready")
        icon:SetTexCoord(0, 1, 0, 1)
    else
        icon:SetTexture(art.incomplete or "Interface\\AddOns\\Questie\\Icons\\incomplete.blp")
        -- Trim the transparent margins on the sides of the question mark.
        icon:SetTexCoord(.125, .875, .0625, .9375)
    end
    local side = math.min(width, height)
    icon:SetSize(side, side)
    icon:Show()
end

local function paint(f, size, goal)
    local color, slots = goal.color, goal.slots
    f.halo:SetSize(size * 1.5, size * 1.5)
    f.halo:SetVertexColor(color[1], color[2], color[3], .8)

    -- Even the smallest plate needs five distinct marks and four gaps.
    local gap = math.min(3, math.max(1, math.floor(size / 10 + .5)))
    local height = gap + 1
    local width = math.max(3, math.floor((size + 2 * gap - #slots - 1) / #slots + .5))
    local symbols = ns.settings.completionChecks
    if symbols then
        -- Reserve space before anyone finishes so progress never shifts
        -- the strip sideways. Compact the last two party sizes together.
        height = math.max(7, math.min(10, math.floor(size / 3 + .5)))
        width = math.max(#slots >= 4 and 6 or 7, width)
    end
    local full = #slots * (width + 1) + 1
    local left, y = (size - full) / 2, -size - gap
    rect(f.base, f, left, y, full, height + 2, 0.03, 0.03, 0.03)
    local order = displayOrder and #displayOrder == #slots and displayOrder
    for i, mark in ipairs(f.marks) do
        local x = left + 1 + (i - 1) * (width + 1)
        local index = order and order[i] or i
        local slot, class = slots[index], classColors[index]
        if f.badges[i] then f.badges[i]:Hide() end
        if slot == NEED then
            rect(mark, f, x, y - 1, width, height, unpack(class or color))
        elseif symbols and (slot == DONE or slot == UNKNOWN) then
            rect(mark, f, x, y - 1, width, height, .07, .08, .09)
            badge(f, i, slot == DONE, width, height)
        elseif symbols and slot == ABSENT then
            rect(mark, f, x, y - 1, width, height, .20, .21, .23)
        elseif slot == UNKNOWN then
            rect(mark, f, x, y - 1, width, height, 0.55, 0.57, 0.61)
        elseif slot == DONE and class then
            rect(mark, f, x, y - height, width, 1, class[1] * .6, class[2] * .6, class[3] * .6)
        elseif slot == DONE or slot == ABSENT then
            rect(mark, f, x, y - height, width, 1, 0.26, 0.27, 0.29)
        else mark:Hide() end
    end
end

local function draw(token, p)
    local target = token == "target"
    local slot = target and "nameplateTargetFrame" or "nameplate"
    if not p[slot .. "Enabled"] then return end
    local guid = UnitGUID(token)
    if restricted(guid) or type(guid) ~= "string" then return end
    local unit, id = guid:match("^(%a+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if unit ~= "Creature" and unit ~= "Vehicle" then return end
    local entries = ns.MobObjectives:Get(tonumber(id))
    if not entries[1] then return end

    local parent, strata
    if target then parent, strata = targetParent()
    else parent, strata = C_NamePlate.GetNamePlateForUnit(token), "HIGH" end
    if not usable(parent) then return end
    local side, size = target and "RIGHT" or "LEFT", 16 * p[slot .. "Scale"]
    local anchor, kind = native(parent, p, target)
    if not anchor and not target then
        local daySize
        anchor, kind, daySize = daylight(token)
        size = daySize or size
    end
    if anchor and not kind then return end
    local goal = choose(entries, kind)
    if not goal then return end
    local path = art(p, goal.kind)
    if not path then return end
    if size < 6 then return end

    local f = active[token] or table.remove(unused) or make()
    active[token] = f
    f:ClearAllPoints()
    f:SetParent(parent)
    f:SetSize(size, size)
    local layer = anchor and anchor:GetFrameStrata()
    local level = anchor and anchor:GetFrameLevel()
    f:SetFrameStrata(not restricted(layer) and layer or strata or "MEDIUM")
    -- The halo belongs behind the host's original, untinted icon. Fallback
    -- icons use our own ARTWORK layer above the very same glow.
    f:SetFrameLevel(not restricted(level) and level and math.max(0, level - 1) or (target and 12 or 11))
    if anchor then
        f:SetPoint("CENTER", anchor, "CENTER", 0, 0)
        f.symbol:Hide()
    else
        f:SetPoint(side, parent, side, p[slot .. "X"], p[slot .. "Y"])
        f.symbol:SetTexture(path)
        f.symbol:Show()
    end
    paint(f, size, goal)
    f:Show()
    return true
end

-- AceEvent keeps its original method references. Observe unit changes directly,
-- let Questie finish drawing, then update only the affected slots next frame.
local tokens, dirty, scheduled, all, hooked = {}, {}, false, false
local function update(token, p)
    local ok, shown = pcall(draw, token, p)
    if not ok then Nameplates.lastError = tostring(shown) end
    if not ok or not shown then release(token) end
end

local function clear()
    for token in pairs(active) do release(token) end
end

local function flush()
    scheduled = false
    local p = profile()
    if not p then clear()
    elseif all then
        local ok, order = pcall(partyOrder)
        displayOrder = ok and order or nil
        update("target", p)
        for token in pairs(tokens) do update(token, p) end
    else
        for token in pairs(dirty) do update(token, p) end
    end
    all, dirty = false, {}
end

local function queue(token)
    if not ns.active or not ns.settings.nameplates then return end
    if token then dirty[token] = true else all = true end
    if scheduled then return end
    scheduled = true
    C_Timer.After(0, flush)
end

local function redraw() queue() end
local function redrawTarget() queue("target") end
local partyHook, daylightHook
local function hookParty()
    local frame = CompactPartyFrame
    if hooksecurefunc and usable(frame) and partyHook ~= frame and frame.RefreshMembers and not InCombatLockdown()
        and pcall(hooksecurefunc, frame, "RefreshMembers", redraw) then
        partyHook = frame
    end
    local api = DaylightUI and DaylightUI.API
    if api and api.On and api.GetSetting and daylightHook ~= api then
        local ok, handle = pcall(api.On, "SettingChanged", function(scope)
            if scope == "UnitFrames" then redraw() end
        end, "QuestieTogether")
        if ok and handle then daylightHook = api end
    end
end

local function hook()
    local host = ns:Module("QuestieNameplate")
    if not host or hooked or not hooksecurefunc or InCombatLockdown() then return end
    hooked = true
    for _, name in ipairs({"UpdateNameplate", "DrawTargetFrame", "RedrawIcons", "RedrawFrameIcon",
        "HideCurrentFrames", "HideCurrentTargetFrame"}) do
        local target = name == "DrawTargetFrame" or name == "RedrawFrameIcon" or name == "HideCurrentTargetFrame"
        if type(host[name]) == "function" then pcall(hooksecurefunc, host, name, target and redrawTarget or redraw) end
    end
end

function Nameplates:Refresh()
    if not profile() then
        clear()
        ns.MobObjectives:Clear()
        return
    end
    hook()
    hookParty()
    refreshClasses()
    ns.MobObjectives:Refresh()
    queue()
end

local events = CreateFrame("Frame")
for _, name in ipairs({"NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED"}) do
    events:RegisterEvent(name)
end
for _, name in ipairs({"PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "EDIT_MODE_LAYOUTS_UPDATED"}) do
    pcall(events.RegisterEvent, events, name)
end
events:SetScript("OnEvent", function(_, event, token)
    if event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        if restricted(token) or type(token) ~= "string" or not token:match("^nameplate%d+$") then return end
        release(token)
        dirty[token], tokens[token] = nil, nil
        if event == "NAME_PLATE_UNIT_ADDED" then
            tokens[token] = true
            queue(token)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        release("target")
        queue("target")
    elseif event == "PLAYER_LEAVING_WORLD" then
        tokens, dirty, leavingWorld = {}, {}, true
        clear()
    elseif event == "PLAYER_ENTERING_WORLD" then
        leavingWorld = false
        local ok, err = pcall(Nameplates.Refresh, Nameplates)
        if not ok then Nameplates.lastError = tostring(err) end
    elseif ns.active and ns.settings.nameplates then
        hook()
        hookParty()
        queue()
    end
end)
