-- No Questie, nameplates, interaction targets or DaylightUI. Only the
-- client's loot effect may be changed, even with the gear switched off.
local key = "outlineModeShowLootEffectWhenDisabled"
local saved, temporary, writes, combat = "0", nil, 0, false
local timers, listeners, ns = {}, {}, {}
function CreateFrame()
    return {
        RegisterEvent = function(_, event) listeners[event] = true end,
        SetScript = function(self, name, fn) self[name] = fn; listeners.frame = self end,
    }
end
local function event(name, ...)
    assert(listeners[name])
    listeners.frame:OnEvent(name, ...)
end
function InCombatLockdown() return combat end
C_Timer = {After = function(delay, fn)
    assert(delay == 1)
    timers[#timers + 1] = fn
end}
local function settle()
    for _ = 1, 6 do
        if not timers[1] then return end
        table.remove(timers, 1)()
    end
    error("Sparkle changes never settled")
end
local function check(name)
    assert(name == key, "Touched an unrelated setting")
end
function GetCVar(name) check(name); return temporary or saved end
function SetCVar(name, value)
    check(name)
    saved, writes = value, writes + 1
    event("CVAR_UPDATE", name, value)
end
C_CVar = {
    GetCVar = GetCVar,
    SetTempCVar = function(name, value)
        check(name)
        temporary, writes = value, writes + 1
        event("CVAR_UPDATE", name, value)
    end,
    RemoveTempCVar = function(name)
        check(name)
        temporary, writes = nil, writes + 1
        event("CVAR_UPDATE", name, saved)
    end,
}
function ns:RequestRefresh() end
function ns:UpdateRoster() end
ns.Alerts = {Reset = function() end, RefreshPlacement = function() end}
assert(loadfile("Config.lua"))("QuestieTogether", ns)
assert(loadfile("ObjectSparkles.lua"))("QuestieTogether", ns)
local cfg, effect = ns.Config, ns.ObjectSparkles
local function toggle(on)
    cfg:Command(on and "sparkles on" or "sparkles off")
    assert(ns.settings.objectSparkles == on and not ns.settings.objectIcons)
end
cfg:Initialize()
assert(writes == 0 and effect:Status() == "off")
toggle(true)
settle()
assert(temporary == "1" and saved == "0" and effect:Status() == "on")
effect:Refresh()
assert(writes == 1)
toggle(false)
assert(not temporary and writes == 2)

-- A user or another addon already providing the effect keeps it.
saved = "1"
cfg:Initialize({objectSparkles = true})
toggle(false)
assert(saved == "1" and writes == 2)
saved, combat = "0", true
toggle(true)
assert(effect:Status():find("combat") and writes == 2)
toggle(false)
combat = false
event("PLAYER_REGEN_ENABLED")
assert(writes == 2)
cfg:Initialize({objectSparkles = true})
assert(temporary == "1" and writes == 3)
combat = true
cfg:Set("enabled", false)
assert(writes == 3)
combat = false
event("PLAYER_REGEN_ENABLED")
assert(not temporary and writes == 4)
cfg:Set("enabled", true)
settle()
assert(temporary == "1" and writes == 5)

-- A preset reset is retried once. An individual setting change wins.
temporary = nil
event("CVAR_UPDATE", key:lower())
event("CVAR_UPDATE", "graphicsQuality")
event("CVAR_UPDATE", "RAIDgraphicsQuality")
assert(#timers == 1)
settle()
assert(temporary == "1" and writes == 6)
temporary = nil
event("CVAR_UPDATE", key)
settle()
event("CVAR_UPDATE", "graphicsQuality")
settle()
assert(not temporary and writes == 6 and effect:Status():find("outside QT"))
toggle(false)
toggle(true)
event("CVAR_UPDATE", "graphicsQuality")
toggle(false)
settle()
assert(not temporary and writes == 8)

-- Older clients may have only the normal graphics setter. Restore its
-- original value on disable or logout and never overwrite a later change.
C_CVar = nil
toggle(true)
assert(saved == "1")
toggle(false)
assert(saved == "0")
toggle(true)
saved = "0"
local before = writes
toggle(false)
assert(saved == "0" and writes == before)
local set = SetCVar
SetCVar = function() error("protected") end
toggle(true)
assert(effect:Status():find("Could not enable") and saved == "0")
toggle(false)
SetCVar = set
toggle(true)
event("PLAYER_LOGOUT")
settle()
assert(saved == "0")
print("Native world sparkles, graphics changes, combat and setting ownership passed")
