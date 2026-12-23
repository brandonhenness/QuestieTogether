local _, ns = ...
local Sparkles = {}
ns.ObjectSparkles = Sparkles

-- WoW draws this effect on the world models. It works without a soft
-- target and shares one switch with quest givers. Leave outlines alone.
local key = "outlineModeShowLootEffectWhenDisabled"
local lowerKey = key:lower()
local restore, deferred, yielded, pending, preset, logout

local function read()
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if not get then return end
    local ok, value = pcall(get, key)
    if ok and not (issecretvalue and issecretvalue(value)) and value ~= nil then
        return tostring(value)
    end
end

local function wanted()
    return not logout and ns.settings and ns.settings.enabled and ns.settings.objectSparkles
end

local function enable(previous)
    -- Prefer a session override. Some clients only expose the regular
    -- setter for this graphics option. Restore only a verified change.
    local api = C_CVar
    if api and api.SetTempCVar and api.RemoveTempCVar then
        if pcall(api.SetTempCVar, key, "1") and read() == "1" then
            return function() return api.RemoveTempCVar(key) end
        end
    end
    local set = api and api.SetCVar or SetCVar
    if set and read() == previous and pcall(set, key, "1") and read() == "1" then
        return function() return set(key, previous) end
    end
end

function Sparkles:Refresh()
    local on = wanted()
    deferred, self.lastError = nil, nil
    if not on then
        pending, preset, yielded = nil, nil, nil
        if not restore then return end
    elseif yielded then return end
    if not logout and InCombatLockdown() then deferred = true return end
    local value = read()
    if value ~= "0" and value ~= "1" then
        self.lastError = "World sparkle setting unavailable"
    elseif on then
        if value == "1" then return end
        restore = enable(value)
        if not restore then self.lastError = "Could not enable world sparkles" end
    elseif value ~= "1" then
        restore = nil
    else
        local ok, result = pcall(restore)
        if ok and result ~= false then restore = nil
        else self.lastError = "Could not restore the world sparkle setting" end
    end
end

function Sparkles:Status()
    if deferred then return "Waiting for combat to end" end
    if self.lastError then return self.lastError end
    if yielded then return "Changed outside QT" end
    return wanted() and "on" or "off"
end

-- A graphics preset changes multiple CVars in a burst. Recheck once
-- after it settles. Respect an individual change for this session.
local events = CreateFrame("Frame")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGOUT" then
        logout = true
        Sparkles:Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if deferred then Sparkles:Refresh() end
    elseif wanted() and not yielded and not (issecretvalue and issecretvalue(name)) and type(name) == "string" then
        name = name:lower()
        if name == "graphicsquality" or name == "raidgraphicsquality" then preset = true
        elseif name ~= lowerKey then return end
        if pending then return end
        local ticket = {}
        pending = ticket
        C_Timer.After(1, function()
            if pending ~= ticket then return end
            pending = nil
            if preset then
                preset = nil
                Sparkles:Refresh()
            elseif read() == "0" then
                restore, yielded = nil, true
            end
        end)
    end
end)
