-- The optional QuestieMapSource directory runs these same interactions with
-- the installed MapIconTooltip and TooltipLayout in place of the fixture.
local modules, combat, hooks, shift = {}, true, 0, false
local ns = {active = true, settings = {enabled = true, inline = true, focus = false}}
function ns:Module(name) return modules[name] end
for _, file in ipairs({"Goals", "UI", "MapProgress"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
function InCombatLockdown() return combat end
function hooksecurefunc(owner, key, fn)
    hooks = hooks + 1
    assert(hooks == 1 and key == "Render" and not combat)
    local original = owner[key]
    owner[key] = function(...) original(...) fn(...) end
end
function IsShiftKeyDown() return shift end
local noop = function() end
local function tooltip()
    local t = {lines = {}, draws = 0}
    function t:ClearLines() self.lines = {} self.draws = self.draws + 1 end
    function t:SetOwner(owner) self.owner = owner self:ClearLines() end
    function t:GetOwner() return self.owner end
    function t:IsForbidden() return self.forbidden end
    function t:AddLine(line) self.lines[#self.lines + 1] = line end
    function t:Show() self.shown = true end
    function t:IsShown() return self.shown end
    function t:has(text)
        local count = 0
        for _, line in ipairs(self.lines) do if line:find(text, 1, true) then count = count + 1 end end
        return count == 1
    end
    t.AddDoubleLine, t.SetFrameStrata = t.AddLine, noop
    return t
end
GameTooltip = tooltip()
ns.MapProgress:Refresh() -- Unsupported host
local function icon(id, index, kind, peer)
    local data = {Id = id, ObjectiveIndex = index, Type = kind, ObjectiveData = {
        Type = kind, Index = index, questId = id, IsPartyObjective = peer, Update = noop,
        Description = "Native objective", Collected = 2, Needed = kind == "item" and 6 or 5}}
    return {x = 1, y = 2, AreaID = 3, data = data,
        texture = {a = 1, GetVertexColor = function() return 1, 1, 1, 1 end, SetVertexColor = noop}}
end
local meat, kills, peer = icon(11, 1, "item"), icon(11, 2, "monster"), icon(12, 1, "item", true)
local hovered
local host, layout = {}, {}
modules.MapIconTooltip, modules.TooltipLayout = host, layout
local reports = {Rowan = {{fulfilled = 4, required = 6}}}
modules.QuestieComms = {GetQuest = function() return reports end}
if QuestieMapSource then
    QuestieLoader = {}
    function QuestieLoader:CreateModule(name) return modules[name] end
    function QuestieLoader:ImportModule(name) return modules[name] or {} end
    local now = 0
    function GetTime() now = now + 1 return now end
    function GetCVar(k) return k == "minimapZoom" and "0" or "2" end
    function GetLocale() return "enUS" end
    function GetUnitName() return "Local" end
    function GetClassColor() return 1, 1, 1, "ffcccccc" end
    UnitClassBase = noop
    Questie = {db = {profile = {showQuestIDs = {}}}, Debug = noop}
    WorldMapFrame = {GetMapID = function() return 42 end}
    Minimap = {GetZoom = function() return 0 end, SetZoom = noop}
    C_CurrencyInfo = {}
    modules.HBDPins = {worldmapProvider = {GetMap = function()
        return {EnumeratePinsByTemplate = function()
            local listed = false
            return function() if not listed then listed = true return {icon = hovered} end end
        end}
    end}}
    -- 12.21 enumerates icons directly. Older builds iterate the map's pins.
    function modules.HBDPins.EnumerateWorldMapIcons() return next, {[hovered] = true} end
    modules.QuestieDB = {GetQuest = function() return {} end, GetCreatureLevels = function() return {} end}
    modules.QuestieLib = {AddonPath = "", GetRGBForObjective = function() return "|cFFEEEEEE" end,
        GetColoredQuestName = function(_, id) return "Quest " .. id end, Maxdist = function() return 0 end,
        SortQuestIDsByLevel = function(_, order)
            local keys = {}
            for k in pairs(order) do keys[#keys + 1] = k end
            return keys
        end, ReplaceObjectiveTextProgress = noop}
    modules.QuestiePlayer = {GetPartyMemberByName = function() return {colorHex = "ff00ff00"} end}
    modules.QuestieWaypoints, modules.QuestieFrame = {SetHighlighted = noop}, {ResetHoverHighlights = noop}
    modules.QuestLogCache, modules.ActiveQuests = {TryGetQuest = noop}, {Get = function() return {} end}
    modules.l10n, modules.QuestXP = function(s) return s end, {GetQuestLogRewardXP = noop}
    for _, name in ipairs({"TooltipLayout", "MapIconTooltip"}) do
        assert(loadfile(QuestieMapSource .. "/" .. name .. ".lua"))()
    end
else
    local path
    function layout:Render(tip)
        tip:AddLine(reports and "4/6 Native objective (Rowan)" or "Native objective")
        if shift then tip:AddLine("Creature level") end
    end
    function host.ShowOnTooltip(pin, tip, owner, icons)
        if owner then path = tip end
        tip._owner, tip._showOwner, tip._showData = pin, owner, pin.data
        tip._showIcons, tip._showIconData = icons, {}
        tip:SetOwner(owner or pin)
        tip.questOrder = {[pin.data.Id] = {}}
        for _, other in ipairs(icons or {}) do
            tip._showIconData[other], tip.questOrder[other.data.Id] = other.data, {}
        end
        function tip:_Rebuild() layout:Render(self, {}) end
        tip:_Rebuild()
        tip.ShownAsMapIcon = true
        tip:Show()
    end
    function host.RefreshQuest(id)
        for _, tip in ipairs({GameTooltip, path}) do
            if tip.shown and tip.questOrder[id] then
                host.ShowOnTooltip(tip._owner, tip, tip._showOwner, tip._showIcons)
            end
        end
    end
end

local members = {}
ns.members = members
for i, name in ipairs({"You", "Rowan", "Mira"}) do
    members[i] = {name = name, key = name, status = "live", complete = true, quests = {
        [11] = {title = "Dinner", objectives = {
            {kind = "item", label = "Bear meat", need = 6, have = 8 - 2 * i},
            {kind = "monster", label = "Chickens", need = 5, have = i == 3 and 3 or 5}}},
    }}
end
members[3].quests[12] = {title = "Soup", objectives = {{kind = "item", need = 6, have = 1}}}
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(members, {Parents = function() return {} end}, "shared")
    ns.MapProgress:Refresh()
    assert(not ns.MapProgress.lastError, ns.MapProgress.lastError)
end
local function show(pin, tip, owner, icons)
    hovered = pin
    if modules.HBDPins then modules.HBDPins.activeMinimapPins = {[pin] = true} end
    host.ShowOnTooltip(pin, tip, owner, icons)
    assert(not ns.MapProgress.lastError, ns.MapProgress.lastError)
end
local tip = GameTooltip
refresh()
assert(hooks == 0)
combat = false
refresh()
show(meat, tip)
assert(tip:has("Party total") and tip:has("12/18") and tip:has("Rowan"))
assert(not tip:has("Mira needs") and not tip:has("Chickens"))
local draws = tip.draws
for i = 1, 10 do refresh() end
assert(tip.draws == draws and hooks == 1)
shift = true
tip:ClearLines()
tip:_Rebuild()
assert(tip:has("Party total") and tip:has("12/18"))
shift = false
members[3].quests[11].objectives[1].have = 3
refresh()
assert(tip:has("13/18") and not tip:has("12/18") and tip:has("Rowan"))
ns.settings.inline = false
refresh()
assert(not tip:has("Party total") and tip:has("Rowan"))
ns.settings.inline = true
refresh()
assert(tip:has("Party total"))
kills.miniMapIcon = true
show(kills, tip)
assert(tip:has("Chickens") and tip:has("Mira needs 2 more") and not tip:has("Party total"))
assert(tip:has("Party progress") and tip:has("3/5"))
do
    local previous = members[3].quests[11]
    local obj = members[2].quests[11].objectives[1]
    members[3].quests[11] = {source = "membership", objectives = {}}
    obj.have = 6
    refresh()
    assert(tip:has("|cFF28FF285/5|r") and tip:has(" *") and not tip:has("All 3 done"))
    show(meat, tip)
    assert(tip:has("|cFF28FF2812/12|r") and tip:has(" *") and not tip:has("Party ready"))
    members[3].quests[11], obj.have = previous, 4
    refresh()
    show(kills, tip)
end
ns.preview = true
refresh()
assert(not tip:has("Mira needs 2 more"))
ns.preview = false
tip.shown = false
local path = tooltip()
show(kills, path, {}, {kills, peer, peer})
assert(path:has("Dinner") and path:has("Soup") and path:has("Mira needs 2 more") and path:has("1/6"))
members[3].quests[11].objectives[2].have = 4
refresh()
assert(path:has("Mira needs 1 more") and not path:has("Mira needs 2 more"))
path.shown = false
local gamepad = tooltip()
show(peer, gamepad)
assert(gamepad:has("1/6"))
ns.byID = {}
ns.MapProgress:Refresh()
assert(not gamepad:has("1/6") and gamepad:has("Rowan"))
gamepad.shown = false
local a, b = members[2].quests[11], members[3].quests[11]
members[2].quests[11], members[3].quests[11] = nil, nil
ns.settings.focus = true
ns.rows, ns.byID = ns.Goals.Build(members, {Parents = function(_, id) return id == 12 and {11} or {} end}, "catchup")
show(meat, tip)
assert(tip:has("Required for Soup") and not tip:has("Party total"))
ns.settings.focus = false
ns.MapProgress:Refresh()
assert(not tip:has("Required for Soup"))

-- A past turn-in belongs to the quest, not to each pin or the item total.
refresh()
assert(not tip:has("Already turned in"))
members[3].turnedIn = {[11] = true}
refresh()
assert(tip:has("Already turned in") and tip:has("Mira") and not tip:has("Party total"))
show(meat, path, {}, {kills, meat, peer})
assert(path:has("Dinner") and path:has("Already turned in") and path:has("Soup"))
path.shown = false
ns.settings.inline = false
refresh()
assert(not tip:has("Already turned in"))
ns.settings.inline = true
members[3].status = "stale"
refresh()
assert(not tip:has("Already turned in"))
members[3].status, members[2].quests[11] = "live", a
refresh()
assert(tip:has("Already turned in") and tip:has("10/12"))
members[3].quests[11] = b
refresh()
assert(not tip:has("Already turned in") and tip:has("13/18"))
members[3].turnedIn = nil
for key, value in pairs({IsSourceItem = true, IsRequiredSourceItem = true, Index = 2,
        questId = 13, Needed = 5, Type = "monster"}) do
    local bad = icon(11, 1, "item")
    bad.data.ObjectiveData[key] = value
    show(bad, tip)
    assert(not tip:has("Party total"))
end
show(meat, tip)
local before = tip.draws
meat.data = kills.data
ns.settings.enabled = false
refresh()
assert(tip.draws == before, "reused map icon")
show(kills, tip)
assert(not tip:has("Mira needs 1 more") and hooks == 1)

-- QT supplies a marker when Questie has no party pin or remote counters.
-- The host still owns the description. Count only unfinished teammates.
local function supplemental(id, index, kind)
    local pin = icon(id, index, kind, true)
    local objective = pin.data.ObjectiveData
    objective.QuestieTogether, objective.Needed, objective.Collected = true, nil, nil
    return pin
end
local loot = supplemental(12, 1, "item")
local cached = reports
reports, ns.settings.enabled = nil, true
refresh()
show(loot, tip)
assert(tip:has("Native objective") and tip:has("Mira") and tip:has("1/6") and not tip:has("Party total"))
members[2].quests[12] = {title = "Soup", objectives = {{kind = "item", need = 6, have = 4}}}
refresh()
assert(tip:has("Rowan") and tip:has("4/6") and tip:has("Mira") and tip:has("1/6") and tip:has("5/12"))
members[2].regional = true
reports = {["Rowan-"] = cached.Rowan} -- Forever can include an empty realm suffix
refresh()
assert(tip:has("Rowan") and tip:has("4/6") and tip:has("Mira") and tip:has("5/12"), "duplicate native count")
ns.settings.inline = false
refresh()
assert(tip:has("Rowan") and not tip:has("Mira") and not tip:has("Party total"))
reports, ns.settings.inline = nil, true

-- The player may be ready with no objective rows, or have turned in already.
members[1].quests[11] = {title = "Dinner", ready = true, objectives = {}}
refresh()
local slay = supplemental(11, 2, "monster")
slay.miniMapIcon = true
show(slay, tip)
assert(tip:has("Mira") and tip:has("4/5") and tip:has(" *") and not tip:has("Rowan"))
members[1].quests[11] = nil
members[2].quests[11].objectives[2].have = 2
refresh()
assert(tip:has("Mira") and tip:has("4/5") and tip:has("Rowan") and tip:has("2/5") and not tip:has(" *"))
members[3].status = "stale"
refresh()
assert(not tip:has("Mira") and tip:has("2/5") and tip:has(" *"))
members[2].quests[11].objectives[2].have = 5
refresh()
assert(tip:has("Objective complete") and not tip:has("2/5"))
members[2].quests[11].objectives[2] = nil
refresh()
assert(tip:has("Party quest in progress") and not tip:has("Objective complete"))
members[1].quests[11], members[2].quests[11] = members[2].quests[11], nil
refresh()
show(supplemental(11, 1, "item"), tip)
assert(tip:has("You") and tip:has("4/6"))
members[2].quests[13] = {title = "Visit", objectives = {{kind = "other", done = false}}}
refresh()
show(supplemental(13, 1, "event"), tip)
assert(tip:has("Rowan") and tip:has("needs credit") and not tip:has("0/"))
print("Map and minimap party progress tests passed")
