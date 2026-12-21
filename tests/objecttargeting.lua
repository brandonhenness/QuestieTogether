-- Keep the saved preference and the current temporary value distinct.
local interact, plate, icon = "SoftTargetInteract", "SoftTargetNameplateInteract", "SoftTargetIconGameObject"
local expected = {[interact] = "3", [plate] = "0", [icon] = "1"}
local saved, temporary = {[interact] = "1", [plate] = "0", [icon] = "0"}, {}
local reads, writes, removals, unexpected = 0, 0, 0, 0
local combat, channel, blocked, failed, unavailable, secret = false, nil, nil, nil, nil, {}
local frame, timers = {events = {}}, {}
function CreateFrame() return frame end
function frame:RegisterEvent(event) self.events[event] = true end
function frame:SetScript(event, fn) self[event] = fn end
local function fire(event, ...)
    assert(frame.events[event])
    frame:OnEvent(event, ...)
end
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function UnitChannelInfo(unit) if unit == "player" then return channel end end
C_Spell = {GetSpellName = function(id) if id == 7620 then return "Pêche" end end}
C_Timer = {After = function(delay, fn) assert(delay == 0) timers[#timers+1] = fn end}
local function forbidden() unexpected = unexpected + 1 end
local function checkGuard()
    if temporary[interact] == "3" and (temporary[plate] or saved[plate]) ~= "0" then forbidden() end
end
SetCVar, SetBinding, SetOverrideBinding = forbidden, forbidden, forbidden
local api = {
    SetCVar = forbidden,
    GetCVar = function(key)
        reads = reads + 1
        if key == unavailable then return secret end
        return temporary[key] or saved[key]
    end,
    SetTempCVar = function(key, value)
        if not expected[key] or expected[key] ~= value or combat then forbidden() return end
        writes = writes + 1
        if writes == failed then error("interrupted") end
        if key ~= blocked then temporary[key] = value end
        checkGuard()
    end,
    RemoveTempCVar = function(key)
        if not expected[key] or combat then forbidden() return end
        removals = removals + 1
        if key == blocked then return false end
        temporary[key] = nil
        checkGuard()
    end,
}
C_CVar = api
local mushroom, vendor = "GameObject-0-A-B-C-630588-X", "Creature-0-A-B-C-630588-Y"
local current, owner = mushroom, "mine"
function UnitGUID(unit)
    assert(unit == "softinteract")
    if current == "error" then error("restricted") end
    return current
end
local ns = {settings = {partyObjects = true}, ObjectObjectives = {}}
function ns.ObjectObjectives:Get(id)
    if id == 630588 then return owner, 95261 end
end
assert(loadfile("ObjectTargeting.lua"))("QuestieTogether", ns)
local target = ns.ObjectTargeting
local function active()
    assert(not target.lastError, target.lastError)
    for key, value in pairs(expected) do assert(api.GetCVar(key) == value, key) end
end

fire("PLAYER_ENTERING_WORLD")
target:SetEnabled(false)
assert(reads == 0 and writes == 0 and removals == 0)
saved[plate], temporary[icon] = "1", "1"
target:SetEnabled(true)
active()
assert(target:Status():find("Interact 3"))
local before = reads
target:SetEnabled(true)
assert(reads == before and writes == 2 and temporary[plate] == "0")
target:SetEnabled(false)
assert(removals == 2 and temporary[icon] == "1" and api.GetCVar(plate) == "1")
-- Do not mask a preference already active independently of QT.
for _, mode in ipairs({"2", "3"}) do
    saved[interact] = mode
    target:SetEnabled(true)
    assert(not temporary[plate] and api.GetCVar(plate) == "1" and api.GetCVar(interact) == mode)
    target:SetEnabled(false)
    assert(writes == 2 and removals == 2)
end
saved[interact] = "1"
saved[plate], temporary[icon] = "0", nil
target:SetEnabled(true)
active()
-- The player can finish one objective while still tracking another.
owner = nil
target:SetEnabled(true)
assert(not temporary[icon] and temporary[interact] == "3")
owner = "party"
target:SetEnabled(true)
active()
ns.settings.partyObjects = false
target:SetEnabled(true)
assert(not temporary[icon])
ns.settings.partyObjects = true
target:SetEnabled(true)
active()
current = "error"
target:RefreshTarget()
assert(not temporary[icon] and not target.lastError)
current = mushroom
target:RefreshTarget()
active()
temporary[interact] = "2"
target:SetEnabled(false)
assert(temporary[interact] == "2" and not temporary[plate] and not temporary[icon])
temporary[interact] = nil

-- A blocked setup must not leave half the controls enabled, or later
-- undo a value set by another addon.
C_CVar = nil
target:SetEnabled(true)
assert(target.lastError and target:Status():find("?"))
C_CVar, unavailable = api, plate
fire("PLAYER_ENTERING_WORLD")
assert(target.lastError and not next(temporary))
unavailable, failed = nil, writes + 2
fire("PLAYER_ENTERING_WORLD")
assert(target.lastError and not next(temporary))
blocked = icon
fire("PLAYER_ENTERING_WORLD")
assert(target.lastError and not next(temporary))
temporary[icon], blocked = "1", nil
target:SetEnabled(false)
assert(temporary[icon] == "1")
temporary[icon] = nil

-- Never expose dormant NPC plates, including during setup or teardown.
saved[plate], current, blocked = "1", vendor, plate
target:SetEnabled(true)
assert(target.lastError and not next(temporary))
blocked = nil
fire("PLAYER_ENTERING_WORLD")
assert(temporary[plate] == "0" and temporary[interact] == "3" and not temporary[icon])
blocked = interact
target:SetEnabled(false)
assert(target.lastError and temporary[plate] == "0" and temporary[interact] == "3")
blocked = nil
fire("PLAYER_ENTERING_WORLD")
assert(not next(temporary) and not target.lastError)
current = mushroom

-- A pending change is superseded by the latest preference.
combat = true
target:SetEnabled(true)
assert(target:Status():find("combat") and not next(temporary))
target:SetEnabled(false)
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(not next(temporary))
combat = true
target:SetEnabled(true)
combat = false
fire("PLAYER_REGEN_ENABLED")
active()
-- A combat-delayed change must look at the current target on exit.
combat, current = true, vendor
target:RefreshTarget()
assert(temporary[plate] == "0" and target:Status():find("combat"))
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(temporary[plate] == "0" and not temporary[icon])
combat, current = true, mushroom
target:RefreshTarget()
current, combat = vendor, false
fire("PLAYER_REGEN_ENABLED")
assert(not temporary[icon] and temporary[plate] == "0")
current = mushroom
target:RefreshTarget()
active()
combat = true
target:SetEnabled(false)
active()
combat, blocked = false, plate
fire("PLAYER_REGEN_ENABLED")
assert(target.lastError and temporary[plate] and not temporary[icon] and not temporary[interact])
blocked = nil
fire("PLAYER_ENTERING_WORLD")
assert(not next(temporary) and not target.lastError)

-- Better Fishing changes shared preferences during a cast and restores
-- them on channel stop. Resume the following frame, unless logging out.
target:SetEnabled(true)
fire("UNIT_SPELLCAST_CHANNEL_START", "party1", "cast", 7620)
fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", secret)
active()
channel = "Pêche"
fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7731)
assert(target.paused and not next(temporary))
saved[interact] = "3"
channel = nil
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7731)
assert(not next(temporary) and #timers == 1)
saved[interact] = "1"
table.remove(timers, 1)()
active()
assert(not target.paused)
fire("UNIT_SPELLCAST_CHANNEL_START", "player", "cast", 7620)
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast", 7620)
fire("PLAYER_ENTERING_WORLD")
active()
fire("PLAYER_LOGOUT")
table.remove(timers, 1)()
assert(not next(temporary) and unexpected == 0 and saved[interact] == "1")
print("Temporary object targeting, ownership, combat, fishing and logout passed")
