-- Optional integration check. Questie itself chooses, creates and recycles its
-- icons. Only the game, the current quest and the two players are simulated.
local plate, units, token, profile, fire, flush, noop = dofile("tools/nameplate_mock.lua")
local objective = {questId = 17, Index = 1, Type = "monster", Id = 100, Needed = 5,
    Icon = Questie.ICON_TYPE_SLAY, Update = noop}
local quest = {Id = 17, ObjectiveData = {{Type = "monster", Id = 100}}, Objectives = {objective}}
local modules = {
    QuestieTooltips = {lookupByKey = {m_100 = {["17 1"] = {questId = 17, objective = objective}}}},
    QuestieDB = {GetQuest = function(id) if id == 17 then return quest end end},
}
QuestieLoader = {_modules = modules}
function QuestieLoader:ImportModule(name) return modules[name] end
function QuestieLoader:CreateModule(name) modules[name] = {} return modules[name] end
dofile(QuestieNameplateSource)
local host = modules.QuestieNameplate
-- Questie registers these callbacks before the extension attaches its hooks.
local added, removed, targetChanged = host.NameplateCreated, host.NameplateDestroyed, host.DrawTargetFrame
local ns = {active = true, preview = false, members = {}}
for _, file in ipairs({"Config", "QuestieAdapter", "Goals", "MobObjectives", "Nameplates"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
ns.Config:Initialize()
function UnitClassBase(unit) return unit == "player" and "WARRIOR" or "MAGE" end
RAID_CLASS_COLORS = {WARRIOR={r=.78, g=.61, b=.43}, MAGE={r=.25, g=.8, b=.95}}
for i, name in ipairs({"Me", "Pat"}) do
    ns.members[i] = {unit = i == 1 and "player" or "party1", name = name, key = name .. "-Realm",
        status = "live", complete = true, online = true, quests = {}}
end
local function refresh(mine, theirs)
    for i, have in ipairs({mine, theirs}) do
        ns.members[i].quests[17] = {title = "The Runaway Flock", ready = have == 5,
            objectives = {{kind = "monster", have = have, need = 5, done = have == 5}}}
    end
    objective.Completed = mine == 5
    host:UpdateNameplate()
    ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.Adapter)
    ns.Nameplates:Refresh()
    flush()
    assert(not ns.Nameplates.lastError, ns.Nameplates.lastError)
end
local function showUnits(show)
    units[token], units.target = show, show
    plate.namePlateUnitToken = show and token or nil
    if show then added(host, token) else removed(host, token) end
    fire(show and "NAME_PLATE_UNIT_ADDED" or "NAME_PLATE_UNIT_REMOVED", token)
    targetChanged(host)
    fire("PLAYER_TARGET_CHANGED")
    flush()
end
local function check(state, oldTarget, teammateFirst)
    assert(not ns.Nameplates.lastError, ns.Nameplates.lastError)
    for _, parent in ipairs({plate, TargetFrame}) do
        local native, marker
        for _, f in ipairs({parent:GetChildren()}) do
            if f:IsVisible() and f.Icon then assert(not native) native = f end
            if f:IsVisible() and f.symbol then assert(not marker) marker = f end
        end
        if state == "everyone" or (oldTarget and parent == TargetFrame) then
            assert(native and native.Icon:GetTexture() == profile.ICON_SLAY, "lost Questie's themed icon")
            assert(marker and not marker.symbol:IsVisible(), "expected a glow without a duplicate icon")
            assert(marker:GetFrameLevel() < native:GetFrameLevel(), "glow must sit behind the native icon")
            local point, anchor = marker:GetPoint()
            assert(point == "CENTER" and anchor == native and marker:GetWidth() == native:GetWidth())
        elseif state == "peer" then
            assert(not native and marker and marker.symbol:IsVisible(), "missing party-only icon")
            assert(marker.symbol:GetTexture() == profile.ICON_SLAY, "fallback ignored the icon theme")
            local key = parent == plate and "nameplate" or "nameplateTargetFrame"
            local _, anchor, _, x, y = marker:GetPoint()
            assert(anchor == parent and x == profile[key .. "X"] and y == profile[key .. "Y"])
            assert(marker:GetWidth() == 16 * profile[key .. "Scale"])
        else
            assert(not native and not marker, "lingering quest icon")
        end
        if marker then
            assert(marker.halo:GetWidth() == marker:GetWidth() * 1.5 and marker.halo.blend == "ADD")
            local r, g, b = unpack(marker.halo.color)
            assert(state == "everyone" and g > r and g > b or state == "peer" and b > r and b > g)
            local mine, theirs = teammateFirst and 2 or 1, teammateFirst and 1 or 2
            local me, peer, third = marker.marks[mine], marker.marks[theirs], marker.marks[3]
            assert(marker.mouse == false and me:IsVisible() and peer:IsVisible() and not third:IsVisible())
            assert(peer:GetHeight() >= 7 and me:GetHeight() == peer:GetHeight() and peer.color[1] == .25)
            local badge = marker.badges[mine]
            if state == "peer" then
                assert(badge and badge:IsVisible() and badge:GetTexture() == Questie.icons.checkmark)
                assert(badge.point[2] == me)
            else
                assert(me.color[1] == .78 and not (badge and badge:IsVisible()))
            end
            assert(not (marker.badges[theirs] and marker.badges[theirs]:IsVisible()))
        end
    end
end

refresh(2, 3)
showUnits(true)
check("everyone")
showUnits(false) -- the unit GUID is already unavailable during removal
check()
showUnits(true) -- Questie reuses the frame but creates a fresh Icon texture
check("everyone")
host.SetIconPosition(-22, -3, 1.4)
profile.nameplateTargetFrameScale = 1.1
host:RedrawFrameIcon()
flush()
check("everyone")
-- A tank moves ahead of the player. Empty compact slots have unit tokens too.
CompactPartyFrame = CreateFrame("Frame", "CompactPartyFrame", UIParent)
CompactPartyFrame.memberUnitFrames = {{unit="party1"}, {unit="player"},
    {unit="party2"}, {unit="party3"}, {unit="party4"}}
fire("PLAYER_ROLES_ASSIGNED")
flush()
check("everyone", false, true)
refresh(5, 3)
-- Questie updates plates immediately, but can keep the original target icon
-- until retargeting. In both cases the tank's mark stays lit.
check("peer", true, true)
targetChanged(host)
fire("PLAYER_TARGET_CHANGED")
flush()
check("peer", false, true)
CompactPartyFrame:Hide()
fire("EDIT_MODE_LAYOUTS_UPDATED")
flush()
check("peer")
refresh(5, 5)
check()
showUnits(false)
check()
