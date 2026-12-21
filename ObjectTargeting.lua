local _, ns = ...
local Targeting = {}
ns.ObjectTargeting = Targeting

-- The general interaction nameplate includes vendors and quest givers.
-- Only the GameObject icon can be requested for a matched quest object.
local interact = "SoftTargetInteract"
local plate = "SoftTargetNameplateInteract"
local icon = "SoftTargetIconGameObject"
local desired = {
    [interact] = "3",
    [plate] = "0",
    [icon] = "1",
}
local owned = {}
local enabled, deferred, loggingOut, matched = false

local function public(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

local function read(key)
    local value = public(C_CVar and C_CVar.GetCVar, key)
    if type(value) == "string" and value ~= "" then return value end
end

local function change(fn, ...)
    local ok, result = pcall(fn, ...)
    return ok and not (issecretvalue and issecretvalue(result)) and result ~= false
end

-- The temporary setters return nothing even when a protected CVar refuses
-- a change. Only take ownership after reading back the requested value.
local function request(key)
    local api = C_CVar
    if not (api and api.SetTempCVar and api.RemoveTempCVar) then
        return "Temporary interaction settings unavailable"
    end
    local value, wanted = read(key), desired[key]
    if not value then return "Cannot read " .. key end
    if value == wanted then return end
    owned[key] = nil
    if not change(api.SetTempCVar, key, wanted) or read(key) ~= wanted then
        return "Cannot set " .. key
    end
    owned[key] = true
end

local function release(key)
    if not owned[key] then return end
    local value = read(key)
    if value and value ~= desired[key] then
        owned[key] = nil -- Another writer took over.
    elseif value and change(C_CVar.RemoveTempCVar, key) then
        owned[key] = nil
    end
    if owned[key] then Targeting.lastError = "Cannot release " .. key end
end

local function stop()
    matched = nil
    release(icon)
    release(interact)
    -- Keep the guard until targeting is back to the player's preference.
    if not owned[interact] then release(plate) end
end

-- Check identity before asking WoW for an anchor. A Creature can share
-- field six with a GameObject. UnitExists can be false for real objects.
function Targeting:Current()
    local ok, guid = pcall(UnitGUID, "softinteract")
    if not ok or (issecretvalue and issecretvalue(guid)) then return "Object identity restricted" end
    if not guid then return "No interaction target" end
    local id = type(guid) == "string" and guid:match("^GameObject%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
    if not id then return "Interaction target is not a ground object" end
    local prefix = "Object " .. id .. "  ·  "
    local mode, questID = ns.ObjectObjectives:Get(tonumber(id))
    if not mode then return prefix .. "No matching unfinished objective" end
    if mode == "party" and not ns.settings.partyObjects then return prefix .. "Party-only markers off" end
    return prefix .. "Quest " .. questID .. (mode == "mine" and "  ·  Gold" or "  ·  Blue"), mode, guid
end

function Targeting:RefreshTarget()
    if not enabled or self.paused or loggingOut or self.lastError then return end
    local _, mode = self:Current()
    local needed = mode ~= nil
    if needed == matched then return end
    if InCombatLockdown() then deferred = true return end
    matched = needed
    if needed then
        self.lastError = request(icon)
        if self.lastError then stop() end
    else
        release(icon)
    end
end

-- Better Fishing manages its own interaction settings while channeling.
-- Match all ranks using the client's localized name for Fishing.
local function fishing(spellID)
    local name = public(UnitChannelInfo, "player")
    if issecretvalue and issecretvalue(spellID) then spellID = nil end
    if spellID == 7620 then return true end
    local lookup = C_Spell and C_Spell.GetSpellName
    name = name or (spellID and public(lookup, spellID))
    return name ~= nil and name == public(lookup, 7620)
end

local function apply()
    local want = enabled and not Targeting.paused and not loggingOut
    deferred, Targeting.lastError = nil, nil
    if not want and not next(owned) then return end
    if not loggingOut and InCombatLockdown() then deferred = true return end
    if not want then stop() return end
    -- Preserve existing keyboard/mouse or always-on targeting. When QT
    -- supplies discovery, guard against a dormant "always show plates"
    -- preference BEFORE enabling targeting, including on the first frame.
    local value = read(interact)
    if value ~= "2" and value ~= "3" then
        Targeting.lastError = request(plate) or request(interact)
        if Targeting.lastError then stop() return end
    end
    matched = nil
    Targeting:RefreshTarget()
end

function Targeting:SetEnabled(on)
    if loggingOut then return end
    if enabled == on then
        if enabled then self:RefreshTarget() end
        return
    end
    enabled = on
    self.paused = enabled and fishing()
    apply()
end

function Targeting:Status()
    local message = "Interact " .. (read("SoftTargetInteract") or "?")
        .. "  ·  Nameplate " .. (read("SoftTargetNameplateInteract") or "?")
        .. "  ·  Object icon " .. (read("SoftTargetIconGameObject") or "?")
    if deferred then return message .. "  ·  Waiting for combat to end" end
    if self.paused then return message .. "  ·  Paused while fishing" end
    return message
end

local events = CreateFrame("Frame")
for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT"}) do
    events:RegisterEvent(event)
end
for _, event in ipairs({"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP"}) do
    if events.RegisterUnitEvent then events:RegisterUnitEvent(event, "player")
    else events:RegisterEvent(event) end
end
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if loggingOut then return end
    if event == "PLAYER_LOGOUT" then
        loggingOut = true
        apply()
    elseif event == "PLAYER_ENTERING_WORLD" or (event == "PLAYER_REGEN_ENABLED" and deferred) then
        Targeting.paused = enabled and fishing()
        apply()
    elseif enabled and not (issecretvalue and issecretvalue(unit)) and unit == "player" then
        if event == "UNIT_SPELLCAST_CHANNEL_START" and fishing(spellID) then
            Targeting.paused = true
            apply()
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" and Targeting.paused then
            Targeting.paused = false
            -- Let other addons restore their settings before applying ours.
            C_Timer.After(0, apply)
        end
    end
end)
