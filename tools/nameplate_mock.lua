-- Simulated WoW frame and event APIs shared by the Lua and installed-host checks.
local frames, timers = {}, {}
local widget = {}
widget.__index = widget
local function noop() end
function CreateFrame(_, name, parent)
    local f = setmetatable({name = name, parent = parent, events = {}, shown = true}, widget)
    frames[#frames + 1] = f
    return f
end
function widget:CreateTexture(_, layer)
    return setmetatable({parent = self, layer = layer, shown = true}, widget)
end
function widget:GetChildren()
    local children = {}
    for _, f in ipairs(frames) do
        if f.parent == self then children[#children + 1] = f end
    end
    return unpack(children)
end
function widget:GetParent() return self.parent end
function widget:SetParent(parent) self.parent = parent end
function widget:SetPoint(point, relative, anchor, x, y)
    if type(relative) == "number" then relative, anchor, x, y = self.parent, point, relative, anchor end
    self.point = {point, relative or self.parent, anchor or point, x or 0, y or 0}
end
function widget:GetPoint() return unpack(self.point or {}) end
function widget:ClearAllPoints() self.point = nil end
function widget:SetAllPoints(frame) self.all = frame or self.parent end
function widget:SetWidth(w) self.w = w end
function widget:SetHeight(h) self.h = h end
function widget:SetSize(w, h) self.w, self.h = w, h end
function widget:GetWidth() return self.w end
function widget:GetHeight() return self.h end
function widget:SetFrameLevel(level) self.level = level end
function widget:GetFrameLevel() return self.level or 0 end
function widget:SetFrameStrata(s) self.strata = s end
function widget:GetFrameStrata() return self.strata or "MEDIUM" end
function widget:SetTexture(value) self.texture = value end
function widget:SetTexCoord(...) self.texCoord = {...} end
function widget:GetTexture() return self.texture end
function widget:SetColorTexture(r, g, b, a) self.color = {r, g, b, a} end
function widget:SetVertexColor(r, g, b, a) self.color = {r, g, b, a} end
function widget:SetBlendMode(mode) self.blend = mode end
function widget:Show() self.shown = true end
function widget:Hide() self.shown = false end
function widget:IsShown() return self.shown end
function widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function widget:RegisterEvent(name) self.events[name] = true end
function widget:SetScript(name, fn) self[name] = fn end
function widget:EnableMouse(value) self.mouse = value end
widget.GetTextureFilePath = widget.GetTexture
function widget:IsForbidden() return false end
function hooksecurefunc(owner, key, hook)
    local original = assert(owner[key])
    owner[key] = function(...)
        local result = {original(...)}
        hook(...)
        return unpack(result)
    end
end
C_Timer = {After = function(delay, fn)
    assert(delay == 0)
    timers[#timers + 1] = fn
end}
local function flush()
    local count = 0
    while #timers > 0 do
        count = count + 1
        assert(count < 20, "nameplate refresh loop")
        table.remove(timers, 1)()
    end
end
local function fire(event, unit)
    for _, f in ipairs(frames) do
        if f.events[event] then f:OnEvent(event, unit) end
    end
end

UIParent = CreateFrame("Frame", "UIParent")
TargetFrame = CreateFrame("Frame", "TargetFrame", UIParent)
local plate = CreateFrame("Frame", "NamePlate1", UIParent)
local units = {}
local token, guid = "nameplate1", "Creature-0-1-2-3-100-00000001"
C_NamePlate = {}
function C_NamePlate.GetNamePlateForUnit(unit) if units[unit] then return plate end end
function C_NamePlate.GetNamePlates() return units[token] and {plate} or {} end
function UnitGUID(unit) if units[unit] then return guid end end
function UnitName(unit) if units[unit] then return "Chicken" end end
function UnitExists(unit) return units[unit] == true end
function UnitCanAttack(_, unit) return UnitExists(unit) end
function IsInInstance() return false end
function InCombatLockdown() return false end
function strsplit(separator, s)
    assert(separator == "-")
    local parts = {}
    for part in s:gmatch("[^-]+") do parts[#parts + 1] = part end
    return unpack(parts)
end
tremove = table.remove

local profile = {
    nameplateEnabled = true, nameplateX = -17, nameplateY = -7, nameplateScale = 1,
    nameplateTargetFrameEnabled = true, nameplateTargetFrameX = -30, nameplateTargetFrameY = 25,
    nameplateTargetFrameScale = 1.7, ICON_SLAY = "Interface\\AddOns\\DaylightUI\\Media\\objective-kill.png",
}
Questie = {IsForever = true, Debug = noop, db = {profile = profile}, ICON_TYPE_SLAY = 1,
    ICON_TYPE_LOOT = 2, icons = {slay = "slay", loot = "loot", glow = "glow",
        checkmark = "ready-check", incomplete = "gray-question"}}
return plate, units, token, profile, fire, flush, noop, timers
