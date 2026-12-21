local addon, ns = ...
local Markers = {}
ns.ObjectMarkers = Markers

-- One interaction plate, one reusable marker. All art and animation belong
-- to QT. Never hide, recolor or move the game's own interaction texture.
local path = "Interface\\AddOns\\" .. addon .. "\\ObjectMarkers.tga"
local colors = {mine = {1, .70, .16}, party = {.19, .63, 1}}
local function tile(frame, layer, col, row)
    local tex = frame:CreateTexture(nil, layer)
    tex:SetTexture(path)
    tex:SetTexCoord(col / 2, (col + 1) / 2, row / 2, (row + 1) / 2)
    return tex
end

-- Offset each glint in space and time. The frame only updates while the
-- sparkle option is visible, including during the short local preview.
local glints = {
    {-19,  6, 17, .00}, { 15,  9, 20, .56}, { -6, 18, 12, .26}, {  6, -18, 14, .77},
    { 20, -7, 13, .34}, {-12,-14, 19, .63}, {  8, 20, 16, .91}, {-25, -5, 11, .16},
}
local function animate(f, elapsed)
    f.delta = f.delta + elapsed
    if f.delta < .033 then return end
    f.clock, f.delta = (f.clock + f.delta) % 12, 0
    for i, star in ipairs(f.stars) do
        local spec = glints[i]
        local t = (f.clock * ((i % 3 + 6) / 12) + spec[4]) % 1
        local shine = math.sin(t * math.pi) ^ 3
        local size = spec[3] * (.45 + .75 * shine)
        star:SetSize(size, size)
        star:SetAlpha(shine)
        star:SetPoint("CENTER", f, "CENTER", spec[1] + 2 * math.sin(6.28 * t), spec[2] + 18 * (t - .5))
    end
end

local function createMarker(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:Hide()
    f:EnableMouse(false)
    f:SetSize(32, 32)
    f.clock, f.delta, f.stars = 0, 0, {}
    f.symbol = tile(f, "ARTWORK", 0, 0)
    f.symbol:SetAllPoints(f)
    f.glow = tile(f, "BACKGROUND", 1, 1)
    f.glow:SetPoint("CENTER")
    f.glow:SetSize(78, 78)
    f.glow:SetBlendMode("ADD")
    f.glow:SetAlpha(.47)
    for i = 1, #glints do
        f.stars[i] = tile(f, "OVERLAY", 0, 1)
        f.stars[i]:SetBlendMode("ADD")
    end
    return f
end

local function paint(f, mode, icons, sparkles)
    local color = colors[mode]
    local left = mode == "party" and .5 or 0
    f.symbol:SetTexCoord(left, left + .5, 0, .5)
    f.symbol:SetShown(icons)
    f.glow:SetShown(sparkles)
    f.glow:SetVertexColor(unpack(color))
    for _, star in ipairs(f.stars) do
        star:SetShown(sparkles)
        star:SetVertexColor(unpack(color))
    end
    f:SetScript("OnUpdate", sparkles and animate or nil)
    if sparkles then animate(f, .034) end
    f:Show()
end

-- Preview has no dependency on target state, quest data, or group membership.
local sample, serial = nil, 0
function Markers:Preview()
    if not sample then
        sample = CreateFrame("Frame", nil, UIParent)
        sample:SetFrameStrata("DIALOG")
        sample:EnableMouse(false)
        sample:SetSize(302, 110)
        sample:SetPoint("CENTER", UIParent, "CENTER", 0, 126)
        local bg = sample:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(sample)
        bg:SetColorTexture(.025, .032, .057, .90)
        for i, mode in ipairs({"mine", "party"}) do
            local x = i == 1 and -73 or 73
            local f = createMarker(sample)
            f:SetPoint("CENTER", sample, "CENTER", x, 10)
            local label = sample:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("BOTTOM", sample, "BOTTOM", x, 11)
            label:SetText(i == 1 and "You need it" or "Party only")
            label:SetTextColor(unpack(colors[mode]))
            sample[mode] = f
        end
    end
    local s = ns.settings
    local both = not s.objectIcons and not s.objectSparkles
    for mode in pairs(colors) do
        paint(sample[mode], mode, both or s.objectIcons, both or s.objectSparkles)
    end
    sample:Show()
    serial = serial + 1
    local current = serial
    C_Timer.After(7, function() if serial == current then sample:Hide() end end)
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
    local status, mode, guid = ns.ObjectTargeting:Current()
    if not mode then return status end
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
    return status, mode, plate, soft, plateUnit, guid
end

local function detach()
    if not attached then return end
    attached, token = nil, nil
    marker:Hide()
    marker:ClearAllPoints()
    marker:SetParent(UIParent)
end

local function draw()
    -- The interaction GUID can become readable after the change event.
    ns.ObjectTargeting:RefreshTarget()
    local _, mode, plate, soft, plateUnit, guid = inspect()
    if not mode then detach() return end
    if attached ~= guid or token ~= plateUnit or marker:GetParent() ~= plate then
        detach()
        marker = marker or createMarker(UIParent)
        attached, token = guid, plateUnit
        marker:SetParent(plate)
        local level = soft:GetFrameLevel()
        if not secret(level) and type(level) == "number" then marker:SetFrameLevel(level + 2) end
        marker:SetPoint("CENTER", soft.Icon, "CENTER", 0, 0)
    end
    paint(marker, mode, ns.settings.objectIcons, ns.settings.objectSparkles)
end

local function redraw()
    queued = nil
    local ok = pcall(draw)
    if not ok then
        pcall(detach)
        Markers.lastError = "Could not access the current interaction marker."
    else Markers.lastError = nil end
end

local function queue()
    if queued or not tracking then return end
    queued = true
    C_Timer.After(.04, redraw) -- Give the client time to assign the new plate.
end

local function update()
    local s = ns.settings
    reason = nil
    if leaving or not ns.ready then reason = "Waiting for the world and Questie"
    elseif not s.enabled or not (s.objectIcons or s.objectSparkles) then reason = "Markers off"
    elseif ns.preview or IsInRaid() or IsInInstance() then reason = "Paused in preview, raids and instances"
    elseif not ns.ObjectObjectives:Refresh() then reason = "No matching quest objects in current logs" end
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
    return "Icons " .. flag(s.objectIcons) .. "  ·  Sparkles " .. flag(s.objectSparkles) ..
        "  ·  Party-only " .. flag(s.partyObjects) .. "\n" .. ns.ObjectTargeting:Status() ..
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
        if sample then sample:Hide() end
        Markers:Refresh()
    elseif event == "PLAYER_ENTERING_WORLD" then
        leaving = false
        Markers:Refresh()
    elseif event == "QUEST_LOG_UPDATE" then
        -- Core already batches quest and peer updates in a party.
        local s = ns.settings
        if not ns.active and s and s.enabled and (s.objectIcons or s.objectSparkles) and not pendingLog then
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
