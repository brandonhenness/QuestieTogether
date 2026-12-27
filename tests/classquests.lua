-- Brutal Armor is a Horde Warrior quest. A missing entry remains a real
-- non-holder for the party log even if the tooltip can explain why.
local ns = {active = true, session = {}, transport = true, settings = {partySection = true}, Sync = {}}
local menu, mask, class = nil, 1, 8
local modules = {
    QuestieDB = {classKeys = {ALL_CLASSES = 2047}, QueryQuestSingle = function(id, key)
        if id == 1838 and key == "requiredClasses" then return mask end
    end},
    QuestieLib = {GetClassString = function(_, value)
        return ({[1] = "|cFFC79C6EWarrior|r", [3] = "Warrior, Paladin"})[value]
    end},
    QuestieMenuBuilder = {Show = function(entries) menu = entries end},
}
function ns:Module(name) return modules[name] end
function ns.Sync:Ask() error("Requested a quest for an incompatible class") end
function UnitClass(unit) return nil, nil, unit == "player" and class or 1 end
function issecretvalue(v) return v == "secret" end
for _, name in ipairs({"Goals", "Eligibility", "UI", "PartyFocus"}) do
    assert(loadfile(name .. ".lua"))("QuestieTogether", ns)
end
local me = {name = "Rae", key = "Rae", unit = "player", complete = true, status = "live", quests = {}}
local peer = {name = "Mira", key = "Mira", unit = "party1", complete = true, status = "live",
    quests = {[1838] = {title = "Brutal Armor", objectives = {
        {kind = "item", label = "Iron Bar", have = 0, need = 15}}}}}
ns.members = {me, peer}
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
GameTooltip = {SetOwner = function(t) t.lines = {} end, Show = function() end,
    AddLine = function(t, line) table.insert(t.lines, plain(line)) end}
local function render()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, {Parents = function() return {} end}, "shared")
    local row = ns.byID[1838]
    ns.Eligibility:DescribeClasses(row)
    ns:ShowTooltip({}, row)
    ns:Open(1838)
    local lines, ask = {}, nil
    for _, e in ipairs(menu) do
        if e.text then table.insert(lines, plain(e.text)) end
        if e.text == "Ask party" then ask = e end
    end
    return table.concat(GameTooltip.lines, "\n"), table.concat(lines, "\n"), ask, row
end
local tip, text, blocked, row = render()
assert(tip:find("You  ·  Warrior only", 1, true) and tip:find("0/15") and not tip:find("Not in log"))
assert(text:find("Warrior only") and not text:find("Not in log") and blocked.disabled)
assert(row.players[1].state == "Not in log" and ns.PartyFocus:IsPeerQuest(row))
blocked.func()
class = 1
local allowed
tip, text, allowed = render()
assert(tip:find("Class quest  ·  Warrior", 1, true) and tip:find("Not in log") and not allowed.disabled)
mask, class = 3, 2
tip, text, allowed = render()
assert(tip:find("Warrior, Paladin") and not allowed.disabled)
class = 8
tip, text, blocked = render()
assert(tip:find("Warrior, Paladin only") and blocked.disabled)
class = "secret"
tip, text, allowed = render()
assert(tip:find("Not in log") and not allowed.disabled)
class, mask = 8, 1
render()
allowed.func() -- a menu captured before the current class check
me.turnedIn = {[1838] = true}
tip, text, blocked = render()
assert(tip:find("Already turned in") and not tip:find("Warrior only") and blocked.disabled)
me.turnedIn = nil
for _, value in ipairs({0, 2047, "secret", -1, 1.5}) do
    mask = value
    tip, text, allowed = render()
    assert(not tip:find("Class quest") and tip:find("Not in log") and not allowed.disabled)
end
mask = 1
modules.QuestieDB.QueryQuestSingle = function() error("data loading") end
tip, text, allowed = render()
assert(tip:find("Not in log") and not allowed.disabled)
print("Class-specific quest labels and party requests passed")
