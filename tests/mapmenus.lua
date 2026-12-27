-- Right clicks reach the map through Questie's pass-through buttons. The
-- map decides whether the press was a click and invokes handlers in order.
local combat, modified, open, focus, other, inLog, disabled, native, party, daylight
local handlers, frames = {}, {}
WorldMapFrame = {
    IsShown = function() return open end,
    AddCanvasClickHandler = function(_, fn, priority)
        assert(not combat and priority > -1 and priority < 90)
        handlers[#handlers + 1] = fn
    end,
}
function GetMouseFoci() return {focus, other} end
function IsModifierKeyDown() return modified end
function InCombatLockdown() return combat end
function issecretvalue(v) return v == "secret" end
C_QuestLog = {IsQuestDisabledForSession = function() return disabled end}
function QuestMapLogTitleButton_CreateContextMenu(target, parent)
    assert(parent == WorldMapFrame)
    native = target
end
local map = {GetFramesForQuest = function(_, id) return frames[id] or {} end}
local ns = {ready = true, settings = {enabled = true}, byID = {},
    Adapter = {InLog = function() return inLog end},
    DaylightJournal = {OpenMapMenu = function(_, id, pin)
        if daylight then daylight = {id, pin} return true end
    end}}
function ns:Module(name) if name == "QuestieMap" then return map end end
function ns:Open(id, anchor) assert(not anchor); party = id end
for _, file in ipairs({"PartyPins", "BlizzardPins", "MapMenus"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
combat = true
ns.MapMenus:Connect()
assert(#handlers == 0)
combat, open, inLog = false, true, true
ns.MapMenus:Connect()
ns.MapMenus:Connect()
assert(#handlers == 1)
local function click(button)
    native, party = nil, nil
    local handled = handlers[1](WorldMapFrame, button or "RightButton", .2, .4)
    assert(not ns.MapMenus.lastError, ns.MapMenus.lastError)
    if not handled then assert(not native and not party) end
    return handled
end
local pin = {data = {Id = 501, Type = "item"}, texture = {a = 1}, _loaded = true,
    IsVisible = function(self) return not self.invisible end}
frames[501], focus = {QuestieFrame4 = pin}, pin
-- A solo player and a folded zone both have a normal quest log menu.
assert(click() and native.questID == 501 and not party)
local old = native
pin.data = {Id = 502, Type = "complete"}
assert(not click() and old.questID == 501, "A recycled icon changed the menu's quest")
frames[502] = {QuestieFrame4 = pin}
ns.active, ns.byID[502] = true, {mine = true, shared = true}
assert(click() and native.questID == 502 and not party)
daylight = true
assert(click() and not native and not party and daylight[1] == 502 and daylight[2] == pin)
daylight = nil
local journal = ns.DaylightJournal
journal.OpenMapMenu = function() error("incompatible journal") end
assert(click() and native.questID == 502 and journal.lastError:find("incompatible journal"))
ns.DaylightJournal = nil

-- A nearby quest or a different addon's lookalike must not steal zoom.
other, focus = pin, {data = pin.data, _loaded = true, IsVisible = pin.IsVisible}
assert(not click())
focus, other = nil, nil
assert(not click())
focus = pin
InputUtil = {IsGamepadUIEnabled = function() return true end}
assert(not click())
InputUtil = nil
for _, field in ipairs({"miniMapIcon", "hidden", "invisible", "isManualIcon", "_needsUnload"}) do
    pin[field] = true
    assert(not click())
    pin[field] = nil
end
pin.texture.a = 0
assert(not click())
pin.texture.a = 1
pin.data.Type = "available"
assert(not click())
pin.data.Type = "item"
assert(not click("LeftButton") and not click("MiddleButton"))
modified = true
assert(not click())
modified, combat = false, true
assert(not click())
combat, open = false, false
assert(not click())
open, disabled = true, true
assert(not click())
disabled, ns.settings.enabled = false, false
assert(not click())
ns.settings.enabled, ns.preview = true, true
assert(not click())
ns.preview, inLog = false, false
assert(not click(), "The local quest was abandoned")
ns.byID[502] = {mine = false}
assert(click() and not native and party == 502)
inLog = nil
assert(not click(), "Uncertain ownership must not open a menu")
ns.active, inLog = false, false
assert(not click())
print("Questie world map context menus, icon reuse and zoom passthrough passed")
