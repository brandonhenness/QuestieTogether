-- A new group can have the quest even after this character handed it in.
local ns = {active = true, settings = {partySection = true, inline = true, focus = true},
    session = {}, transport = true, Sync = {}, members = {}}
local menu, turnedIn
function ns:Module(name)
    if name == "QuestieMenuBuilder" then return {Show = function(entries) menu = entries end} end
end
function ns.Sync:Ask() error("Attempted to ask for a quest already turned in") end
local adapter = {Parents = function() return {} end, TurnedIn = function(_, id) return id == 442 and turnedIn end}
for _, file in ipairs({"Goals", "PartyFocus", "UI"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
for i, name in ipairs({"Me", "Mira", "Kai"}) do
    ns.members[i] = {name = name, key = name, unit = i == 1 and "player" or ("party" .. (i - 1)),
        status = "live", complete = true, quests = {}}
end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, adapter, "shared")
    local extra = ns.PartyFocus:TrackerQuests(ns.rows, ns.byID)
    assert(#extra == 1 and extra[1].id == 442)
    return plain(ns:SampleText(extra[1]))
end
local function request()
    ns:Open(442)
    for _, entry in ipairs(menu) do if entry.text == "Ask party" then return entry end end
    error("Missing sharing action")
end
local function quest(ready)
    return {title = "Assault on Fenris Isle", ready = ready,
        objectives = {{kind = "item", have = ready and 1 or 0, need = 1, label = "Thule's Head"}}}
end
ns.members[2].quests[442] = quest(false)
assert(refresh() == "Mira  ·  0/1 Thule's Head")
local old = request()
assert(not old.disabled)
turnedIn = true
assert(refresh() == "Help Mira  ·  0/1 Thule's Head")
old.func()
local ask = request()
assert(ask.disabled)
ask.func()
GameTooltip = {lines = {}, SetOwner = function() end, Show = function() end, SetText = function() end,
    AddLine = function(self, label) self.lines[#self.lines + 1] = plain(label) end}
ns:ShowTooltip({}, ns.byID[442])
local tip = table.concat(GameTooltip.lines, "\n")
assert(tip:find("You  ·  Already turned in", 1, true) and tip:find("Mira\nThule's Head   0/1", 1, true))
ns.members[3].quests[442] = quest(false)
assert(refresh() == "Help Mira, Kai  ·  0/2 Thule's Head")
ns.members[2].quests[442] = quest(true)
assert(refresh() == "Help Kai  ·  0/1 Thule's Head")
ns.settings.inline = false
assert(refresh() == "Kai has this quest")
ns.settings.inline = true
ns.members[3].quests[442] = quest(true)
assert(refresh() == "Mira, Kai  ·  Ready to turn in")
ns.members[2].quests, ns.members[3].quests = {}, {}
ns.rows, ns.byID = ns.Goals.Build(ns.members, adapter, "shared")
assert(#ns.PartyFocus:TrackerQuests(ns.rows, ns.byID) == 0)
print("Peer-only quest ownership, previous turn-ins and request controls passed")
