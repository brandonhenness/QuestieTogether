-- Both hosts render their own tooltip, outside Questie's icon renderer.
local ns = {active = true, settings = {enabled = true, inline = true}, members = {
    {unit = "player", key = "You", status = "live", quests = {
        [11] = {title = "Parts and Pieces", objectives = {{kind = "item", have = 0, need = 5}}}}},
    {name = "Mira", key = "Mira", status = "live", quests = {}},
}}
for _, file in ipairs({"Goals", "UI", "NativeMapTooltip"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local combat, hooks, secret = true, 0, {}
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function hooksecurefunc(t, method, fn)
    hooks = hooks + 1
    assert(t == GameTooltip and method == "Show" and not combat)
    local original = t[method]
    t[method] = function(...) original(...) fn(...) end
end
local pin = {id = 11, GetQuestID = function(self) return self.id end}
WorldMapFrame = {IsShown = function() return true end}
function WorldMapFrame:EnumeratePinsByTemplate(template)
    assert(template == "QuestPinTemplate")
    return function(_, last) if not last then return pin end end
end
local tip = {lines = {}}
GameTooltip = tip
function tip:HookScript(event, fn) self[event] = fn end
function tip:GetOwner() return self.owner end
function tip:IsShown() return self.shown end
function tip:IsForbidden() return self.forbidden end
function tip:NumLines() return #self.lines end
function tip:AddLine(text) self.lines[#self.lines + 1] = text end
function tip:GetLeftLine(i)
    return {GetText = function() return self.lines[i] end, SetText = function(_, s) self.lines[i] = s end}
end
function tip:Show() self.shown = true end
local title, objective = "[15] Parts and Pieces", "- 0/5 Handful of Complicated Parts"
local function hover(owner)
    if tip.OnTooltipCleared then tip:OnTooltipCleared() end
    tip.owner, tip.lines = owner, {title, objective}
    tip:Show()
end
local function check(expected)
    assert(not ns.NativeMapTooltip.lastError, ns.NativeMapTooltip.lastError)
    assert(tip.lines[1] == title and tip.lines[2] == objective and #tip.lines <= 3)
    local line = tip.lines[3] or ""
    if expected then
        assert(line:find("Already turned in") and line:find("Mira") and not line:find("Party total"))
    else
        assert(line == "")
    end
end
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
    ns.NativeMapTooltip:Refresh()
end
refresh()
assert(hooks == 0)
combat = false
refresh()
hover(pin)
check(false)
ns.members[2].turnedIn = {[11] = true}
refresh()
check(true)
tip:Show()
refresh()
check(true)
ns.settings.inline = false
refresh()
check(false)
ns.settings.inline = true
refresh()
check(true)
tip.lines[3] = "Another addon replaced this line"
ns.active = false
refresh()
assert(tip.lines[3] == "Another addon replaced this line")
ns.active = true
pin.id = secret
hover(pin)
check(false)
pin.GetQuestID, pin.questID = nil, 11
hover(pin)
check(true)
hover({questID = 11})
check(false)
tip.ShownAsMapIcon = true
hover(pin)
check(false)
tip.ShownAsMapIcon, tip.forbidden = nil, true
hover(pin)
check(false)
tip.forbidden = nil
local open = {questMark = {}, data = {id = 11}}
OpenMap = {MapStitch = {GetPinSet = function(key)
    assert(key == "quests")
    return {pins = {open}}
end}}
hover({questMark = {}, data = {id = 11}})
check(false)
hover(open)
check(true)
ns.members[2].status = "stale"
refresh()
check(false)
assert(hooks == 1)
print("Native and OpenMap quest pin turn-in tooltips passed")
