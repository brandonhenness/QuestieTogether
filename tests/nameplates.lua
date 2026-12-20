local plate, units, token, p, fire, flush, noop, timers = dofile("tools/nameplate_mock.lua")
local host = {UpdateNameplate = noop, HideCurrentFrames = noop, HideCurrentTargetFrame = noop}
local quests = {
    [1] = {Id = 1, ObjectiveData = {{Type = "item", Id = 111}}},
    [2] = {Id = 2, ObjectiveData = {{Type = "monster", Id = 100}}},
    [3] = {Id = 3, ObjectiveData = {{Type = "item", Id = 222}}},
}
local db = {GetQuest = function(id) return quests[id] end}
function db:GetItem(id) return {Id = id, Sources = {{Type = "monster", Id = 100}}} end
QuestieLoader = {_modules = {QuestieDB = db, QuestieNameplate = host}}
local ns = {active = false, members = {}, byID = {}}
for _, file in ipairs({"Config", "QuestieAdapter", "Goals", "MobObjectives", "Nameplates"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
ns.Config:Initialize()
local function refresh()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter)
    ns.Nameplates:Refresh()
    flush()
    assert(not ns.Nameplates.lastError, ns.Nameplates.lastError)
end
local function member(i)
    local name = "Player" .. i
    ns.members[i] = {unit = i == 1 and "player" or ("party" .. (i - 1)),
        name = name, key = name, status = "live", complete = true, quests = {}}
    return ns.members[i]
end
local function task(kind, n)
    return {title = "Test", objectives = {{kind = kind, have = n, need = 5}}}
end
local function loot(n) return task("item", n) end
local function kill(n) return task("monster", n) end

local function check(parent, color, pattern, symbol)
    assert(not ns.Nameplates.lastError, ns.Nameplates.lastError)
    local found
    for _, f in ipairs({parent:GetChildren()}) do
        if f:IsVisible() and f.symbol then assert(not found) found = f end
    end
    if not color then assert(not found, "unexpected marker") return end
    assert(found and not found.mouse, "missing or clickable marker")
    if symbol then assert(found.symbol:IsVisible() and found.symbol:GetTexture() == symbol)
    else assert(not found.symbol:IsVisible(), "unexpected duplicate artwork") end
    local halo = found.halo
    assert(not found.edges and halo:IsVisible() and halo:GetTexture() == Questie.icons.glow)
    assert(halo.layer == "BACKGROUND" and halo.blend == "ADD" and halo.point[2] == found)
    assert(halo.w == found.w * 1.5 and halo.h == halo.w and halo.color[4] < 1)
    for i, c in ipairs(ns.NameplateColors[color]) do assert(halo.color[i] == c, color) end
    for i, mark in ipairs(found.marks) do
        local slot = pattern:sub(i, i)
        if slot ~= "" then assert(mark.w == found.marks[1].w, "every player gets the same width") end
        local badge = found.badges[i]
        if ns.settings.completionChecks and (slot == "D" or slot == "?") then
            assert(badge and badge:IsVisible() and badge.point[2] == mark)
            assert(badge.w == badge.h and badge.w >= 6 and badge.w <= mark.w and badge.h <= mark.h)
            assert(badge:GetTexture() == (slot == "D" and Questie.icons.checkmark or Questie.icons.incomplete))
            assert(badge.texCoord[1] == (slot == "D" and 0 or .125))
        else assert(not badge or not badge:IsVisible(), "stale status icon") end
        if ns.settings.completionChecks and slot ~= "" then
            assert(mark:IsVisible() and mark.h == found.base.h - 2 and mark.point[5] == found.base.point[5] - 1)
            if slot == "-" then assert(mark.color[1] == .20, "no matching quest") end
        elseif slot == "X" then assert(mark:IsVisible() and mark.h > 1 and mark.w >= 3)
        elseif slot == "-" or slot == "D" then assert(mark:IsVisible() and mark.h == 1)
        elseif slot == "?" then
            assert(mark:IsVisible() and mark.h == found.base.h - 2)
            assert(mark.color[1] == .55 and mark.color[2] == .57 and mark.color[3] == .61)
        else assert(not mark:IsVisible()) end
    end
    return found
end

-- Southsea Freebooters -> The Missing Shipment (twice) -> Stolen Booty.
-- A later step can be known even when a friend's log is partial.
local function checkCatchup()
    local old = ns.members
    ns.members = {}
    local me, friend = member(1), member(2)
    local parents = {[888] = {892}, [892] = {890}, [890] = {887}}
    function db.QueryQuestSingle(id, field)
        if field == "preQuestSingle" then return parents[id] end
    end
    quests[887] = {Id = 887, ObjectiveData = {{Type = "monster", Id = 100}, {Type = "monster", Id = 101}}}
    me.quests[887] = {title = "Southsea Freebooters", objectives = {
        {kind = "monster", have = 0, need = 12}, {kind = "monster", have = 0, need = 6}}}
    friend.quests[888] = {title = "Stolen Booty", objectives = {}}
    function UnitClassBase(unit) return unit == "player" and "HUNTER" or "MAGE" end
    RAID_CLASS_COLORS = {MAGE={r=.25, g=.8, b=.95}, HUNTER={r=.67, g=.83, b=.45}}
    for _, complete in ipairs({false, true}) do
        friend.complete = complete
        refresh()
        local row = ns.byID[887]
        assert(row.nextID == 888 and row.holders == 1 and row.finished == 0 and row.main.count == "0/12")
        for _, parent in ipairs({plate, TargetFrame}) do
            check(parent, "mine", "XD", p.ICON_SLAY)
        end
    end
    ns.settings.completionChecks = false
    refresh()
    local line = check(plate, "mine", "XD", p.ICON_SLAY).marks[2]
    assert(line.color[1] == .25 * .6 and line.color[3] == .95 * .6)
    ns.settings.classMarks = false
    refresh()
    assert(check(plate, "mine", "XD", p.ICON_SLAY).marks[2].color[1] == .26)
    ns.settings.classMarks, ns.settings.completionChecks = true, true
    -- A different unfinished kill on the same mob still needs a bright line.
    friend.quests[2] = kill(2)
    refresh()
    assert(check(plate, "all", "XX", p.ICON_SLAY).marks[2].color[1] == .25)
    friend.quests[2] = nil
    -- Stale data and a choice of prerequisites cannot prove completion.
    friend.complete, friend.status = false, "stale"
    refresh()
    check(plate, "uncertain", "X?", p.ICON_SLAY)
    -- A Questie-only report must also be confirmed by the game.
    friend.status = "questie"
    refresh()
    check(plate, "uncertain", "X?", p.ICON_SLAY)
    local log = C_QuestLog
    C_QuestLog = {IsUnitOnQuest = function(unit, id) return unit == "party1" and id == 888 end}
    refresh()
    check(plate, "mine", "XD", p.ICON_SLAY)
    assert(not ns.byID[888].players[2].verified, "membership alone cannot verify counts")
    C_QuestLog = log
    friend.status, parents[890] = "live", {887, 889}
    refresh()
    check(plate, "uncertain", "X?", p.ICON_SLAY)
    friend.turnedIn = {[887] = true}
    refresh()
    check(plate, "mine", "XD", p.ICON_SLAY)
    assert(not ns.byID[887].partial and not ns.byID[887].shared and ns.byID[887].hasTurnIns)
    ns.members, quests[887], db.QueryQuestSingle = old, nil, nil
    UnitClassBase, RAID_CLASS_COLORS = nil, nil
end

-- Start solo with a visible unit. Joining and subsequent progress updates
-- must repaint it even when the unit never leaves nameplate range.
units[token], units.target = true, true
fire("NAME_PLATE_UNIT_ADDED", token)
assert(#timers == 0)
ns.active = true

-- Unworthy Champion requires loot from Klunk. We turned it in before
-- grouping, and the only active counter comes from our friend's Questie.
do
    local id, item, turnedIn = 95425, 269257, true
    local oldGUID, oldLog, oldItem = UnitGUID, C_QuestLog, db.GetItem
    function UnitGUID(unit) if units[unit] then return "Creature-0-1-2-3-260973-00000001" end end
    C_QuestLog = {
        IsQuestFlaggedCompleted = function(q) return q == id and turnedIn end,
        IsOnQuest = function() return false end,
        IsRepeatableQuest = function() return false end,
    }
    quests[id] = {Id = id, ObjectiveData = {{Type = "item", Id = item}}}
    function db:GetItem(key)
        assert(key == item)
        return {Id = key, Sources = {{Type = "monster", Id = 260973}}}
    end
    local me, friend = member(1), member(2)
    local report = {index = 1, type = "i", id = item, fulfilled = 0, required = 1, finished = false}
    local comms = {remoteQuestLogs = {[id] = {[friend.key] = {report}}}}
    function comms:GetQuest(q, key) return self.remoteQuestLogs[q][key] end
    QuestieLoader._modules.QuestieComms = comms
    local function update(pattern)
        friend.quests = ns.Adapter:Fallback(friend, me.quests)
        friend.status, friend.complete = friend.quests and "questie" or "waiting", false
        refresh()
        for _, parent in ipairs({plate, TargetFrame}) do
            check(parent, pattern and "uncertain", pattern, "loot")
        end
    end
    update("D?")
    assert(not ns.byID[id].mine and not ns.byID[id].players[2].verified)
    report.id = item + 1 -- same kind and count, different drop
    update()
    report.id, report.required = item, 0
    update()
    report.required = 1
    report.fulfilled, report.finished = 1, true
    update()
    turnedIn, report.fulfilled, report.finished = false, 0, false
    update("-?")
    comms.remoteQuestLogs[id] = nil
    update()
    UnitGUID, C_QuestLog, db.GetItem = oldGUID, oldLog, oldItem
    QuestieLoader._modules.QuestieComms, quests[id], ns.members = nil, nil, {}
end

-- The same fallback draws a sword for a direct kill. Prefer a verified
-- drop from the same creature, then restore the sword after looting.
do
    local me, friend = member(1), member(2)
    friend.status, friend.complete, friend.quests[2] = "questie", false, kill(0)
    me.quests[1] = loot(1)
    refresh()
    check(plate, "uncertain", "X?", "loot")
    me.quests[1] = loot(5)
    refresh()
    for _, parent in ipairs({plate, TargetFrame}) do check(parent, "uncertain", "-?", p.ICON_SLAY) end
    -- An unreadable local log leaves our kill slot unknown. It must
    -- still yield to another teammate's verified loot objective.
    local ally = member(3)
    me.complete, ally.quests[1] = false, loot(1)
    refresh()
    check(plate, "uncertain", "D?X", "loot")
    me.complete, ns.members[3] = true, nil
    friend.quests[2] = kill(5)
    refresh()
    check(plate)
    check(TargetFrame)
end

local me, amy, bob = member(1), member(2), member(3)
checkCatchup()
me.quests[1], amy.quests[1], bob.quests[1] = loot(0), loot(2), loot(4)
refresh()
local initial = check(plate, "all", "XXX", "loot")
assert(initial.marks[1].color[1] == initial.halo.color[1], "unknown class should use the glow color")
check(TargetFrame, "all", "XXX", "loot")
-- Two synced players plus a Questie-only third slot on a kill objective.
me.quests[2], amy.quests[2], bob.quests[2] = kill(1), kill(2), kill(3)
bob.status, bob.quests[2].source = "questie", "questie"
refresh()
for _, parent in ipairs({plate, TargetFrame}) do
    local marks = check(parent, "uncertain", "XX?", p.ICON_SLAY).marks
    assert(marks[3].point[4] == marks[2].point[4] + marks[2].w + 1)
end
-- Wandering Spirit: our kill is complete, the second player needs it,
-- and the third player's credit is unknown. Reuse the same three slots.
me.quests[1], amy.quests[1], bob.quests[1], me.quests[2] = nil, nil, nil, kill(5)
refresh()
for _, parent in ipairs({plate, TargetFrame}) do check(parent, "uncertain", "DX?", p.ICON_SLAY) end
ns.settings.completionChecks = false
refresh()
check(plate, "uncertain", "DX?", p.ICON_SLAY)
ns.settings.completionChecks = true
me.quests[2], amy.quests[2], bob.quests[2], bob.status = nil, nil, nil, "live"
me.quests[1], amy.quests[1] = loot(0), loot(2)
bob.quests[1] = loot(5)
refresh()
check(plate, "some", "XXD", "loot")
amy.quests[1] = {title = "Test", ready = true, objectives = {}}
refresh()
check(plate, "mine", "XDD", "loot")
me.quests[1], bob.quests[1] = nil, loot(3)
refresh()
check(plate, "others", "-DX", "loot")
for _, status in ipairs({"waiting", "stale", "incompatible", "offline", "questie"}) do
    amy.status = status
    refresh()
    check(plate, "uncertain", "-?X", "loot")
end
-- A GUID-matched in-game count can be used even without a QT handshake.
amy.quests[1] = loot(2)
amy.quests[1].source = "native"
refresh()
check(plate, "others", "-XX", "loot")
bob.quests[1] = loot(5)
refresh()
check(plate, "others", "-XD", "loot")
bob.quests[1] = loot(3)
amy.status, amy.quests[1], amy.complete = "live", nil, false
refresh()
check(plate, "uncertain", "-?X", "loot")
amy.complete = true

-- Two drops from one NPC union by player. A personal kill objective must
-- never turn a teammate-only loot icon green or vice versa.
amy.quests[3], bob.quests[3], me.quests[2] = loot(2), loot(2), kill(4)
refresh()
check(plate, "mine", "X--", p.ICON_SLAY)
local native = CreateFrame("Frame", nil, plate)
native:SetSize(16, 16)
native:SetPoint("LEFT", p.nameplateX, p.nameplateY)
native.Icon = native:CreateTexture(nil, "ARTWORK")
native.Icon:SetTexture("loot")
native.lastIcon = "loot"
local function restrictedMeasurement() error("Can't measure restricted regions") end
native.GetPoint, native.GetWidth, native.GetHeight = restrictedMeasurement, restrictedMeasurement, restrictedMeasurement
local targetIcon = CreateFrame("Frame", nil, TargetFrame)
targetIcon:SetFrameLevel(11)
targetIcon.Icon = targetIcon:CreateTexture(nil, "ARTWORK")
targetIcon.Icon:SetTexture("loot")
targetIcon.GetPoint, targetIcon.GetWidth = restrictedMeasurement, restrictedMeasurement
host:UpdateNameplate()
flush()
check(plate, "others", "-XX")
check(TargetFrame, "others", "-XX")
targetIcon:Hide()
native.lastIcon = "talk"
native.Icon:SetTexture("talk")
host:UpdateNameplate()
flush()
check(plate)
assert(native.Icon:GetTexture() == "talk" and native:IsVisible())
native:Hide()

-- DaylightUI's own quest art is a valid anchor. No duplicate artwork.
local art = CreateFrame("Frame", nil, plate)
art:SetSize(14, 14)
art:SetFrameLevel(8)
art.GetPoint, art.GetWidth = restrictedMeasurement, restrictedMeasurement
local dui = {questShownNow = true, questKindNow = "loot", questArt = art}
DaylightUI = {API = {GetNameplate = function(unit) assert(unit == token) return dui end}}
refresh()
local f = check(plate, "others", "-XX")
assert(f.point[2] == art and f.w == 14 and f:GetFrameLevel() < art:GetFrameLevel())
dui.questKindNow = "use"
refresh()
check(plate)
art:Hide()
DaylightUI = nil
p.iconTheme = "pfquest"
refresh()
check(plate, "mine", "X--", "slay")
me.quests[1], me.quests[2], amy.quests[1] = loot(1), nil, loot(1)
local sue, pat = member(4), member(5)
sue.quests[1], pat.quests[3] = loot(0), loot(0)
refresh()
check(plate, "all", "XXXXX", "loot")

-- Five slots in game order, including a second mage, someone not on
-- the quest and a stale report. Use a very small nameplate and a large target.
do
    local original, scale = ns.members, p.nameplateScale
    ns.members, p.nameplateScale = {}, .4
    for i = 1, 5 do member(i) end
    ns.members[1].quests[1], ns.members[2].quests[1] = loot(1), loot(5)
    ns.members[4].status, ns.members[5].quests[1] = "stale", loot(2)
    local classes = {player="MAGE", party1="MAGE", party2="DRUID", party3="PRIEST", party4="HUNTER"}
    local calls = 0
    function UnitClassBase(unit)
        calls = calls + 1
        return classes[unit]
    end
    RAID_CLASS_COLORS = {MAGE={r=.25, g=.8, b=.95}, DRUID={r=1, g=.49, b=.04}, PRIEST={r=1, g=1, b=1}}
    function GetClassColor(class)
        assert(class == "HUNTER")
        return .67, .83, .45
    end
    local function rgb(mark, r, g, b)
        assert(mark.color[1] == r and mark.color[2] == g and mark.color[3] == b)
    end
    refresh()
    assert(calls == 5, "resolve each class once per roster refresh")
    for _, parent in ipairs({plate, TargetFrame}) do
        local frame = check(parent, "uncertain", "XD-?X", "loot")
        local m = frame.marks
        assert(frame.base.w >= 36 and math.abs(frame.base.point[4] * 2 + frame.base.w - frame.w) < .00001)
        for i = 2, 5 do assert(m[i].point[4] >= m[i-1].point[4] + m[i-1].w + 1) end
        rgb(m[1], .25, .8, .95)
        rgb(m[3], .20, .21, .23)
        rgb(m[5], .67, .83, .45)
    end

    -- The compact party is laid out independently of the party unit indices.
    -- Follow its slots even if role information is unavailable, including
    -- during a layout change with no roster or quest progress updates.
    local compact = CreateFrame("Frame", "CompactPartyFrame", UIParent)
    CompactPartyFrame = compact
    compact.RefreshMembers = noop
    compact.memberUnitFrames = {{unit="party3"}, {unit="party4"}, {unit="player"},
        {unit="party1"}, {unit="party2"}}
    refresh()
    for _, parent in ipairs({plate, TargetFrame}) do
        local marks = check(parent, "uncertain", "?XXD-", "loot").marks
        rgb(marks[2], .67, .83, .45)
        rgb(marks[3], .25, .8, .95)
    end
    assert(ns.members[1].unit == "player" and ns.members[2].unit == "party1")
    compact.memberUnitFrames[1].unit = "player" -- Edit Mode duplicates
    compact:RefreshMembers()
    flush()
    check(plate, "uncertain", "XD-?X", "loot")
    compact.memberUnitFrames[1].unit = "party3"
    compact.memberUnitFrames[2].IsForbidden = function() return true end
    compact:RefreshMembers()
    flush()
    check(plate, "uncertain", "XD-?X", "loot")
    compact.memberUnitFrames[2].IsForbidden = nil
    ns.settings.completionChecks = false
    refresh()
    local lines = check(plate, "uncertain", "?XXD-", "loot").marks
    rgb(lines[4], .25 * .6, .8 * .6, .95 * .6)
    ns.settings.completionChecks, ns.settings.classMarks = true, false
    refresh()
    check(plate, "uncertain", "?XXD-", "loot")
    ns.settings.classMarks = true
    compact:Hide()
    CompactPartyFrame = nil

    -- The hunter moves from party4 to party1. Reused marks must follow.
    ns.members[2], ns.members[5] = ns.members[5], ns.members[2]
    ns.members[2].unit, ns.members[5].unit = "party1", "party4"
    classes.party1, classes.party4 = classes.party4, classes.party1
    refresh()
    local m = check(plate, "uncertain", "XX-?D", "loot").marks
    rgb(m[2], .67, .83, .45)
    ns.settings.classMarks, calls = false, 0
    refresh()
    assert(calls == 0)
    m = check(plate, "uncertain", "XX-?D", "loot").marks
    rgb(m[1], unpack(ns.NameplateColors.uncertain))
    rgb(m[2], unpack(ns.NameplateColors.uncertain))
    ns.settings.completionChecks = false
    refresh()
    m = check(plate, "uncertain", "XX-?D", "loot").marks
    rgb(m[5], .26, .27, .29)
    ns.settings.classMarks, ns.settings.completionChecks = true, true
    ns.members = {ns.members[1], ns.members[2]}
    function UnitClassBase(unit) if unit == "player" then return "secret" end end
    function issecretvalue(value) return value == "secret" end
    function UnitClass(unit) return "Localized", classes[unit] end
    refresh()
    m = check(plate, "all", "XX", "loot").marks
    rgb(m[1], unpack(ns.NameplateColors.all))
    rgb(m[2], .67, .83, .45)
    UnitClassBase, UnitClass, RAID_CLASS_COLORS, GetClassColor, issecretvalue = nil, nil, nil, nil, nil
    ns.members, p.nameplateScale = original, scale
    refresh()
end

-- Role sorting includes you, even when you are neither tank nor healer.
-- Put the two warriors in different roles and reverse two damage dealers
-- in the roster so that alphabetical and index ties give different orders.
do
    local original, oldName = ns.members, UnitName
    ns.members = {}
    local names = {"Hale", "Wren", "Lark", "Tess", "Mira"}
    local roles = {player="DAMAGER", party1="DAMAGER", party2="DAMAGER", party3="TANK", party4="HEALER"}
    local classes = {player="HUNTER", party1="WARLOCK", party2="WARRIOR", party3="WARRIOR", party4="PALADIN"}
    local unitNames = {}
    for i, name in ipairs(names) do
        local m = member(i)
        m.name, m.quests[1], unitNames[m.unit] = name, loot(0), name
    end
    ns.members[2].status = "stale"
    ns.members[3].quests[1] = loot(5)
    function UnitName(unit) return unitNames[unit] or oldName(unit) end
    function UnitGroupRolesAssigned(unit) return roles[unit] end
    function UnitClassBase(unit) return classes[unit] end
    RAID_CLASS_COLORS = {HUNTER={r=.67,g=.83,b=.45}, WARRIOR={r=.78,g=.61,b=.43}, PALADIN={r=.96,g=.55,b=.73}}
    refresh()
    check(plate, "uncertain", "X?DXX", "loot") -- no role sort selected

    local style, sort = true, 0
    Enum = {EditModeUnitFrameSetting = {SortPlayersBy = 14}, SortPlayersBy = {Role = 0, Group = 1}}
    EditModeManagerFrame = {UseRaidStylePartyFrames = function() return style end}
    PartyFrame = {GetSettingValue = function(_, key) assert(key == 14) return sort end}
    fire("EDIT_MODE_LAYOUTS_UPDATED")
    flush()
    for _, parent in ipairs({plate, TargetFrame}) do
        local marks = check(parent, "uncertain", "XXXD?", "loot").marks
        assert(marks[1].color[1] == .78 and marks[2].color[1] == .96 and marks[3].color[1] == .67)
    end
    roles.party3, roles.party4 = "HEALER", "TANK"
    fire("ROLE_CHANGED_INFORM")
    fire("PLAYER_ROLES_ASSIGNED")
    assert(#timers == 1)
    flush()
    assert(check(plate, "uncertain", "XXXD?", "loot").marks[1].color[1] == .96)
    sort = 1
    fire("EDIT_MODE_LAYOUTS_UPDATED")
    flush()
    check(plate, "uncertain", "X?DXX", "loot")
    style, sort = false, 0
    refresh()
    check(plate, "uncertain", "X?DXX", "loot")

    -- Daylight uses roster index for ties. Keep your own mark separately
    -- when your party frames only contain the four other members.
    local changed
    local cfg = {["party.enabled"]=true, ["party.sortBy"]="role", ["party.hideSelf"]=false}
    DaylightUI = {API = {
        GetSetting = function(scope, path) assert(scope == "UnitFrames") return cfg[path] end,
        IsModuleEnabled = function(scope) return scope == "UnitFrames" end,
        On = function(event, fn) assert(event == "SettingChanged" and not changed) changed = fn return {} end,
    }}
    refresh()
    assert(check(plate, "uncertain", "XXX?D", "loot").marks[3].color[1] == .67)
    cfg["party.hideSelf"] = true
    changed("UnitFrames", "party.hideSelf", true)
    flush()
    local marks = check(plate, "uncertain", "XXX?D", "loot").marks
    assert(marks[1].color[1] == .67 and marks[2].color[1] == .96 and marks[3].color[1] == .78)
    cfg["raid.showInParty"], cfg["raid.enabled"], cfg["raid.sortBy"] = true, true, "grouprole"
    refresh()
    assert(check(plate, "uncertain", "XXX?D", "loot").marks[3].color[1] == .67)
    function issecretvalue(value) return value == "secret" end
    roles.party4 = "secret"
    refresh()
    check(plate, "uncertain", "X?DXX", "loot")
    roles.party4, issecretvalue = "TANK", nil
    ns.members[2].status = "live"
    for i = 2, 5 do ns.members[i].quests[1] = loot(5) end
    refresh()
    check(plate, "mine", "DDXDD", "loot")
    check(TargetFrame, "mine", "DDXDD", "loot")
    DaylightUI, EditModeManagerFrame, Enum, PartyFrame = nil, nil, nil, nil
    UnitName, UnitGroupRolesAssigned, UnitClassBase, RAID_CLASS_COLORS = oldName, nil, nil, nil
    ns.members = original
    refresh()
end

-- The two native switches are independent. A queued paint must never
-- outlive the unit, the party, a zoning transition or a disabled preference.
p.nameplateEnabled = false
host:HideCurrentFrames()
flush()
check(plate)
check(TargetFrame, "all", "XXXXX", "loot")
p.nameplateTargetFrameEnabled = false
host:HideCurrentTargetFrame()
flush()
check(TargetFrame)
p.nameplateEnabled, p.nameplateTargetFrameEnabled = true, true
refresh()
local prev = check(plate, "all", "XXXXX", "loot")
fire("NAME_PLATE_UNIT_ADDED", token)
host:UpdateNameplate()
assert(#timers == 1)
units[token] = nil
fire("NAME_PLATE_UNIT_REMOVED", token)
flush()
check(plate)
assert(not prev:IsShown() and prev:GetParent() == UIParent)
units[token] = true
local guid = "Vehicle-0-1-2-3-100-00000001"
function UnitGUID() return guid end
fire("NAME_PLATE_UNIT_ADDED", token)
flush()
check(plate, "all", "XXXXX", "loot")
function issecretvalue(value) return value == "secret" end
for _, value in ipairs({"secret", "Player-1-2", "Creature-0-1-2-3-900-00000001"}) do
    guid = value
    fire("NAME_PLATE_UNIT_ADDED", token)
    fire("PLAYER_TARGET_CHANGED")
    flush()
    check(plate)
    check(TargetFrame)
end
guid = "Creature-0-1-2-3-100-00000001"
plate.IsForbidden = function() return true end
refresh()
check(plate)
plate.IsForbidden = nil
host:UpdateNameplate()
fire("PLAYER_LEAVING_WORLD")
flush()
check(TargetFrame)
function IsInInstance() return true end
fire("PLAYER_ENTERING_WORLD")
fire("NAME_PLATE_UNIT_ADDED", token)
flush()
check(plate)
check(TargetFrame)
function IsInInstance() return false end
fire("PLAYER_ENTERING_WORLD")
flush()
check(plate, "all", "XXXXX", "loot")
for _, change in ipairs({{ns.settings, "nameplates", false}, {ns, "active", false}, {ns, "preview", true}}) do
    local owner, key, value = unpack(change)
    owner[key] = value
    refresh()
    check(plate)
    check(TargetFrame)
    assert(#ns.MobObjectives:Get(100) == 0)
    owner[key] = not value
    refresh()
    check(plate, "all", "XXXXX", "loot")
end
for _, m in ipairs(ns.members) do m.quests = {} end
refresh()
check(plate)
check(TargetFrame)
print("Party nameplate colors, marks, theme, DaylightUI, unit reuse and cleanup passed")
