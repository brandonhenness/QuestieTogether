local addon, ns = ...
local Markers = {}
ns.ObjectMarkers = Markers

-- Use WoW's Interact cursor directly, including in the target-free preview.
-- The only part of the QT sheet used here is the small white star.
local gear = "Interface\\CURSOR\\Interact"
local stars = "Interface\\AddOns\\" .. addon .. "\\ObjectMarkers.tga"
local blue = {.23, .68, 1}
local glints = {
    {-17, 5, 15, .00}, {14, 10, 17, .55}, {-5, 17, 12, .26},
    {  6,-16, 13, .78}, {18, -7, 12, .33}, {-12,-12, 16, .67},
}

local function animate(f, elapsed)
    f.delta = f.delta + elapsed
    if f.delta < .033 then return end
    f.clock, f.delta = (f.clock + f.delta) % 1.8, 0
    for i, star in ipairs(f.stars) do
        local spec = glints[i]
        local t = (f.clock / 1.8 + spec[4]) % 1
        local shine = math.sin(t * math.pi) ^ 3
        local size = spec[3] * (.4 + .7 * shine)
        star:SetSize(size, size)
        star:SetAlpha(shine)
        star:SetPoint("CENTER", f, "CENTER", spec[1], spec[2] + 14 * (t - .5))
    end
end

local function setGlints(f, on)
    if f.glinting == on then return end
    if on and not f.stars then
        f.stars, f.clock, f.delta = {}, 0, 0
        for i = 1, #glints do
            local star = f:CreateTexture(nil, "OVERLAY")
            star:SetTexture(stars)
            star:SetTexCoord(0, .5, .5, 1)
            star:SetBlendMode("ADD")
            star:SetVertexColor(unpack(blue))
            f.stars[i] = star
        end
    end
    f.glinting = on
    for _, star in ipairs(f.stars) do star:SetShown(on) end
    if on then animate(f, .034) end
end

local function createMarker(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:Hide()
    f:EnableMouse(false)
    f:SetSize(32, 32)
    f.symbol = f:CreateTexture(nil, "ARTWORK")
    f.symbol:SetTexture(gear)
    f.symbol:SetAllPoints(f)
    f.glinting = false
    return f
end

local function paint(f, shared, sparkles, watch)
    f.symbol:SetShown(not f.native)
    if not f.native then
        f.symbol:SetDesaturated(shared)
        if shared then f.symbol:SetVertexColor(unpack(blue))
        else f.symbol:SetVertexColor(1, 1, 1) end
    end
    setGlints(f, shared and sparkles)
    f:SetScript("OnUpdate", watch or (f.glinting and animate or nil))
    f:Show()
end

-- Preview has no dependency on target state, quest data, or group membership.
local sample, serial = nil, 0
local function hidePreview()
    if not sample then return end
    setGlints(sample.shared, false)
    sample.shared:SetScript("OnUpdate", nil)
    sample:Hide()
end

function Markers:Preview()
    if not sample then
        sample = CreateFrame("Frame", nil, UIParent)
        sample:SetFrameStrata("DIALOG")
        sample:EnableMouse(false)
        sample:SetSize(292, 110)
        sample:SetPoint("CENTER", UIParent, "CENTER", 0, 126)
        local bg = sample:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(sample)
        bg:SetColorTexture(.025, .032, .057, .90)
        for i, key in ipairs({"mine", "shared"}) do
            local x = i == 1 and -71 or 71
            sample[key] = createMarker(sample)
            sample[key]:SetPoint("CENTER", sample, "CENTER", x, 10)
            local label = sample:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("BOTTOM", sample, "BOTTOM", x, 11)
            label:SetText(i == 1 and "You need it" or "You + teammate")
            if i == 1 then label:SetTextColor(1, .70, .16)
            else label:SetTextColor(unpack(blue)) end
        end
    end
    paint(sample.mine, false, false)
    paint(sample.shared, true, true)
    sample:Show()
    serial = serial + 1
    local current = serial
    C_Timer.After(7, function() if serial == current then hidePreview() end end)
end

local unit = "softinteract"
local marker, attached, token, queued, leaving, tracking, reason
local function secret(value)
    return issecretvalue and issecretvalue(value)
end
local function usable(frame)
    return not secret(frame) and frame and not (frame.IsForbidden and frame:IsForbidden())
end

-- Some layouts expose only the numbered nameplate token. Consult the
-- visible plates only for a known quest object without a direct lookup.
local function plateFor(guid)
    local direct = C_NamePlate.GetNamePlateForUnit(unit)
    if secret(direct) then return end
    if direct or not C_NamePlate.GetNamePlates then return direct end
    for _, plate in pairs(C_NamePlate.GetNamePlates()) do
        if usable(plate) and plate.GetUnit then
            local name = plate:GetUnit()
            if not secret(name) and name then
                local other = UnitGUID(name)
                if not secret(other) and other == guid then return plate end
            end
        end
    end
end

-- A plate is pooled and can be reassigned to another spawn of the same
-- object. Match the entire GUID before attaching.
local function inspect()
    if not tracking then return reason or "Markers off" end
    if ns.ObjectTargeting.paused then return "Paused while fishing" end
    local status, guid, shared = ns.ObjectTargeting:Current()
    if not guid then return status end
    local prefix = status .. "  ·  "
    local plate = plateFor(guid)
    if not usable(plate) or not plate:IsVisible() then return prefix .. "No visible nameplate" end
    local frame = plate.UnitFrame
    if not usable(frame) then return prefix .. "Interaction frame unavailable" end
    local plateUnit = plate.GetUnit and plate:GetUnit() or frame.unit
    if secret(plateUnit) then return prefix .. "Nameplate restricted" end
    if plateUnit then
        local other = UnitGUID(plateUnit)
        if secret(other) or other ~= guid then return prefix .. "Nameplate changed" end
    end
    local soft = frame.SoftTargetFrame
    if not usable(soft) or not usable(soft.Icon) then return prefix .. "Interaction anchor unavailable" end
    return status, plate, soft, plateUnit, guid, shared
end

-- Blizzard reuses the interaction texture for other objects and NPCs.
-- Save its original tint once and release it before the plate changes.
local tinted
local function vertexColor(icon)
    local r, g, b, a = icon:GetVertexColor()
    if secret(r) or secret(g) or secret(b) or secret(a) then return end
    if r and g and b and a then return r, g, b, a end
end

local function restoreTint()
    local saved = tinted
    tinted = nil
    if not saved or not usable(saved.icon) then return end
    local icon = saved.icon
    -- Leave later color changes alone. Allow for 8-bit color rounding.
    local r, g, b, a = vertexColor(icon)
    if r and math.abs(r - blue[1]) <= 1/255 and math.abs(g - blue[2]) <= 1/255 and b == blue[3] then
        icon:SetVertexColor(saved.r, saved.g, saved.b, a)
    end
    local amount = icon:GetDesaturation()
    if not secret(amount) and amount == 1 then icon:SetDesaturation(saved.amount) end
end

local function tint(icon)
    if tinted and tinted.icon == icon then return end
    restoreTint()
    if not (icon and icon.GetVertexColor and icon.GetDesaturation and icon.SetDesaturation) then return end
    local r, g, b, a = vertexColor(icon)
    local amount = icon:GetDesaturation()
    if not r or secret(amount) or not amount then return end
    tinted = {icon = icon, r = r, g = g, b = b, amount = amount}
    icon:SetDesaturation(1)
    icon:SetVertexColor(blue[1], blue[2], blue[3], a)
end

local function detach()
    pcall(restoreTint)
    if not attached then return end
    attached, token = nil, nil
    marker:Hide()
    marker:SetScript("OnUpdate", nil)
    marker.source, marker.native = nil, nil
    setGlints(marker, false)
    marker:ClearAllPoints()
    marker:SetParent(UIParent)
end

-- The game can show its cursor after our first draw without changing
-- targets. Only watch this one texture, even with sparkles disabled.
local redraw
local function watchIcon(f, elapsed)
    local ok, visible = pcall(f.source.IsVisible, f.source)
    if not ok or secret(visible) then detach() return end
    if visible ~= f.native then redraw() end
    if f.glinting then animate(f, elapsed) end
end

local function draw()
    -- The interaction GUID can become readable after the change event.
    ns.ObjectTargeting:RefreshTarget()
    local _, plate, soft, plateUnit, guid, shared = inspect()
    if not plate then detach() return end
    if attached ~= guid or token ~= plateUnit or marker:GetParent() ~= plate then
        detach()
        marker = marker or createMarker(UIParent)
        attached, token = guid, plateUnit
        marker:SetParent(plate)
        local level = soft:GetFrameLevel()
        if not secret(level) and type(level) == "number" then marker:SetFrameLevel(level + 2) end
    end
    -- Use the native gear when present. Only the glints need an overlay.
    local icon = soft.Icon
    local visible = icon:IsVisible()
    if secret(visible) then detach() return end
    marker.source, marker.native = icon, visible
    marker:ClearAllPoints()
    if visible then marker:SetAllPoints(icon)
    else marker:SetPoint("CENTER", icon, "CENTER", 0, 0) end
    tint(visible and shared and icon or nil)
    paint(marker, shared, ns.settings.objectSparkles, watchIcon)
end

redraw = function()
    local ok = pcall(draw)
    if not ok then
        pcall(detach)
        Markers.lastError = "Could not access the current interaction marker."
    else Markers.lastError = nil end
end

local function queue()
    if queued or not tracking then return end
    queued = true
    C_Timer.After(.04, function() -- Give the client time to assign the new plate.
        queued = nil
        redraw()
    end)
end

local function update()
    local s = ns.settings
    reason = nil
    if leaving or not ns.ready then reason = "Waiting for the world and Questie"
    elseif not s.enabled or not s.objectIcons then reason = "Object icons off"
    elseif ns.preview or IsInRaid() or IsInInstance() then reason = "Paused in preview, raids and instances"
    elseif not ns.ObjectObjectives:Refresh() then reason = "No unfinished quest objects in your log" end
    local wasTracking = tracking
    tracking = not reason
    ns.ObjectTargeting:SetEnabled(tracking)
    if tracking then queue()
    elseif wasTracking or Markers.lastError then
        Markers.lastError = nil
        ns.ObjectObjectives:Clear()
        detach()
    end
end

function Markers:Refresh()
    if not pcall(update) then
        tracking, reason = false, "Quest object data unavailable"
        self.lastError = reason
        pcall(detach)
        ns.ObjectObjectives:Clear()
        ns.ObjectTargeting:SetEnabled(false)
    end
end

function Markers:Status()
    local s = ns.settings
    local ok, state = pcall(inspect)
    local function flag(v) return v and "on" or "off" end
    local sparkles = ns.ObjectSparkles and ns.ObjectSparkles:Status() or flag(s.objectSparkles)
    return "Icons " .. flag(s.objectIcons) .. "  ·  World sparkles " .. sparkles ..
        "\n" .. ns.ObjectTargeting:Status() ..
        "\n" .. (ns.ObjectTargeting.lastError or self.lastError or (ok and state) or "Target restricted")
end

local events, pendingLog = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "PLAYER_REGEN_ENABLED"}) do
    events:RegisterEvent(event)
end
for _, event in ipairs({"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP"}) do
    if events.RegisterUnitEvent then events:RegisterUnitEvent(event, "player")
    else events:RegisterEvent(event) end
end
events:SetScript("OnEvent", function(_, event, value)
    if event == "PLAYER_LEAVING_WORLD" then
        leaving = true
        hidePreview()
        Markers:Refresh()
    elseif event == "PLAYER_ENTERING_WORLD" then
        leaving = false
        Markers:Refresh()
    elseif event == "QUEST_LOG_UPDATE" then
        -- Core already batches quest and peer updates in a party.
        local s = ns.settings
        if not ns.active and s and s.enabled and s.objectIcons and not pendingLog then
            pendingLog = true
            C_Timer.After(.18, function()
                pendingLog = nil
                if not ns.active then Markers:Refresh() end
            end)
        end
    elseif tracking then
        if event == "PLAYER_SOFT_INTERACT_CHANGED" then
            pcall(detach)
            ns.ObjectTargeting:RefreshTarget()
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            if not attached or (not secret(value) and token and value ~= token) then return end
            pcall(detach)
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if secret(value) or value ~= "player" then return end
            if ns.ObjectTargeting.paused then pcall(detach) end
        end
        queue()
    end
end)
