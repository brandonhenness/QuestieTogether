-- Real QT index, settings, target manager and display. All WoW frames,
-- temporary settings, GameObject identities and timers are isolated here.
local ns, frames, queue, messages = {ready = true}, {}, {}, {}
local function noop() end
function ns:RequestRefresh()
    -- As in Core, a setting change in a party also refreshes the display.
    if self.active then self.ObjectMarkers:Refresh() end
end
function ns:Print(s) messages[#messages+1] = s end
local function runTimers()
    while #queue > 0 do table.remove(queue, 1)() end
end
C_Timer = {After = function(_, fn) queue[#queue + 1] = fn end}
local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] then f:OnEvent(event, ...) end
    end
end
local function region()
    local t = {shown=true, events={}, EnableMouse=noop, SetFrameStrata=noop, SetFrameLevel=noop,
        SetColorTexture=noop, SetText=noop}
    function t:SetPoint(...) self.point = {...} end
    function t:SetAllPoints(anchor) self.anchor = anchor end
    function t:ClearAllPoints() self.point, self.anchor = nil, nil end
    function t:GetParent() return self.parent end
    function t:SetParent(p) self.parent = p end
    function t:IsVisible() return self.shown end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    function t:SetShown(v) self.shown = v end
    function t:SetAlpha(v) self.alpha = v end
    function t:SetBlendMode(v) self.blend = v end
    function t:SetDesaturated(v) self.desaturated = v end
    function t:SetVertexColor(r,g,b,a) self.r, self.g, self.b, self.a = r,g,b,a or 1 end
    function t:GetVertexColor() return self.r or 1, self.g or 1, self.b or 1, self.a or 1 end
    function t:SetDesaturation(value) self.desaturation = value end
    function t:GetDesaturation() return self.desaturation or 0 end
    t.SetTextColor = t.SetVertexColor
    function t:SetSize(x,y) self.width, self.height = x,y end
    function t:SetTexture(tex) self.tex = tex end
    function t:SetTexCoord(...) self.coords = {...} end
    function t:SetScript(key,fn) self[key] = fn end
    function t:RegisterEvent(key) self.events[key] = true end
    return t
end
UIParent = region()
function CreateFrame(_, _, parent)
    local f = region()
    f.CreateTexture, f.parent = region, parent
    function f:CreateFontString()
        self.labels = self.labels or {}
        local label = region()
        self.labels[#self.labels + 1] = label
        return label
    end
    frames[#frames+1] = f
    return f
end
local id, objectID = 95261, 630588
local secret, instance, grouped, forbidden = {}, false, false, false
function issecretvalue(v) return v == secret end
function InCombatLockdown() return false end
function IsInRaid() return false end
function IsInInstance() return instance end
function IsInGroup() return grouped end
local saved, overrides, writes = {nameplateShowFriendlyNPCs="0"}, {}, 0
local worldKey, worldEffect = "outlineModeShowLootEffectWhenDisabled"
local unexpected
local function change(k,v)
    if k == worldKey then worldEffect = v return end
    if k ~= "SoftTargetInteract" and k ~= "SoftTargetIconGameObject" then unexpected = k end
    overrides[k], writes = v, writes + 1
end
C_CVar = {
    GetCVar = function(k)
        if k == worldKey then return worldEffect or "0" end
        return overrides[k] or saved[k] or "0"
    end,
    SetTempCVar = change,
    RemoveTempCVar = function(k) change(k,nil) end,
}
local function targeting(matched)
    assert(C_CVar.GetCVar("SoftTargetInteract") == "3", "Keep discovering nearby objects")
    local value = matched and "1" or nil
    assert(not overrides.SoftTargetNameplateInteract, "Never force the general interaction plate")
    assert(overrides.SoftTargetIconGameObject == value, "Request an icon only for a needed object")
    assert(not overrides.nameplateShowFriendlyNPCs and not overrides.SoftTargetIconInteract)
end
local function guid(uid) return "GameObject-0-One-?-%-630588-" .. uid end
local vendor, giver = "Creature-0-1-2-3-123-X", "Creature-0-1-2-3-630588-X"
local target, displayed = vendor, vendor
local function face(value)
    local old = target
    target, displayed = value, value
    fire("PLAYER_SOFT_INTERACT_CHANGED", old, value)
end
function UnitGUID(unit)
    if unit == "softinteract" then return target end
    if unit == "nameplate1" then return displayed end
end
local soft = {GetFrameLevel=function() return 5 end, Icon=region()}
soft.Icon:Hide()
local plate = {UnitFrame={SoftTargetFrame=soft}, GetUnit=function() return "nameplate1" end,
    IsVisible=function() return true end, IsForbidden=function() return forbidden end}
local available
C_NamePlate = {GetNamePlateForUnit=function(unit)
    assert(unit == "softinteract")
    if available then return plate end
end}
local db = {GetQuest=function(q)
    assert(q == id)
    return {Id=q, ObjectiveData={{Type="item", Id=268632},{Type="item",Id=268664}}}
end}
function db:GetItem(item)
    if item == 268664 then return {Id=item,Sources={{Type="object",Id=objectID}}} end
end
local remote = {{type="i",id=268632,fulfilled=12,required=15},{type="i",id=268664,fulfilled=5,required=8}}
local comms = {remoteQuestLogs={[id]={}}}
function comms:GetQuest(q, key) if q == id and key == "Pat" then return remote end end
QuestieLoader = {_modules={QuestieDB=db,QuestieComms=comms}}
for _, file in ipairs({"Config","QuestieAdapter","Goals","ObjectObjectives","ObjectTargeting","ObjectSparkles","ObjectMarkers"}) do
    assert(loadfile(file .. ".lua"))("QuestieTogether", ns)
end
local markers, config = ns.ObjectMarkers, ns.Config
config:Initialize()
local me = {key="Me",name="Me",unit="player",status="live",online=true,complete=true,quests={}}
local peer = {key="Pat",name="Pat",unit="party1",status="questie",online=true}
ns.members = {me,peer}
local count = {kind="item",have=7,need=8}
local quest = {title="It Takes Guts",objectives={{kind="item",have=12,need=15},count}}
me.quests[id] = quest
local scans = 0
function ns.Adapter:LocalLog() scans = scans + 1 return me.quests end
local function refresh()
    if peer.status == "questie" then peer.quests = ns.Adapter:Fallback(peer, me.quests) end
    ns.rows,ns.byID = ns.Goals.Build(ns.members,ns.Adapter)
    markers:Refresh()
    runTimers()
end
local function blue(texture)
    return texture.r == .23 and texture.g == .68 and texture.b == 1
end
local function checkGear(f, shared, glints)
    local gear = f.symbol
    assert(f.shown and gear.tex == "Interface\\CURSOR\\Interact" and not gear.coords)
    local native = f.parent == plate and soft.Icon.shown
    assert(gear.shown == not native, "Exactly one interaction gear should be visible")
    if native then
        if shared then assert(blue(soft.Icon) and soft.Icon:GetDesaturation() == 1)
        else assert(not blue(soft.Icon)) end
    else
        assert(gear.desaturated == shared and gear.b == 1)
        if shared then assert(blue(gear))
        else assert(gear.r == 1 and gear.g == 1) end
    end
    assert(f.glinting == glints)
    if glints then
        local star = f.stars[1]
        for _, glint in ipairs(f.stars) do
            assert(glint.shown and glint.blend == "ADD" and blue(glint))
        end
        assert(star.tex == "Interface\\AddOns\\QuestieTogether\\ObjectMarkers.tga")
        assert(star.coords[1] == 0 and star.coords[3] == .5 and star.coords[4] == 1)
        local alpha = star.alpha
        f:OnUpdate(.1)
        assert(star.alpha ~= alpha)
    elseif f.stars then
        for _, star in ipairs(f.stars) do assert(not star.shown) end
    end
    assert(not soft.Icon.tex and not soft.Icon.coords, "Replaced the game's cursor art")
end
fire("PLAYER_ENTERING_WORLD")
assert(writes == 0 and scans == 0)
config:Command("sparkles on")
fire("QUEST_LOG_UPDATE")
runTimers()
assert(worldEffect == "1" and scans == 0 and writes == 0)
local beforePreview = #frames
config:Command("objects preview")
local preview = frames[beforePreview + 1]
assert(#frames == beforePreview + 3 and preview.mine.point[4] < 0 and preview.shared.point[4] > 0)
checkGear(preview.mine, false, false)
checkGear(preview.shared, true, true)
assert(preview.labels[1].r == 1 and preview.labels[1].g == .70 and blue(preview.labels[2]))
config:Command("objects preview")
table.remove(queue, 1)()
assert(preview.shown and preview.shared.OnUpdate and #frames == beforePreview + 3)
runTimers()
assert(not preview.shown and not preview.shared.OnUpdate and not ns.settings.objectIcons and writes == 0)
config:Command("objects on")
runTimers()
assert(scans > 0 and writes == 1, "A vendor must not receive an interaction plate")
targeting(false)
face(giver)
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
runTimers()
assert(writes == 1, "Friendly NPC changes must leave plate preferences alone")
-- Request the mushroom's icon even before WoW makes a plate available.
face(guid(1))
runTimers()
targeting(true)
assert(writes == 2 and markers:Status():find("No visible nameplate"))
available = true
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
runTimers()
local f = frames[#frames]
assert(f.parent == plate and f.point[2] == soft.Icon)
checkGear(f, false, false)
local firstScans = scans
local function leaveObject(value)
    local before = writes
    face(value)
    targeting(false) -- release immediately, before the queued redraw
    assert(not f.shown and not f.point and not f.anchor and not f.OnUpdate and writes == before + 1)
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    runTimers()
    assert(not f.shown and writes == before + 1)
    face(guid(1))
    runTimers()
    targeting(true)
    assert(f.shown and writes == before + 2)
end
assert(writes == 2, "Creating the plate should not rewrite its settings")
leaveObject(vendor)
leaveObject(giver) -- even a creature with the mushroom's numeric ID
leaveObject(nil)
leaveObject(secret)
leaveObject("GameObject-0-1-2-3-268664-X")
-- A stale timer must not request an icon after quickly looking away.
face(vendor)
face(guid(1))
face(giver)
targeting(false)
local settled = writes
runTimers()
assert(not f.shown and writes == settled)
face(guid(1))
runTimers()
targeting(true)
assert(f.shown and firstScans == scans)
-- Plate recycling across two identical mushroom spawns.
target = guid(2)
fire("PLAYER_SOFT_INTERACT_CHANGED")
assert(not f.shown and not f.point)
runTimers()
assert(not f.shown)
displayed = target
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
runTimers()
assert(f.shown and f.parent == plate and frames[#frames] == f and firstScans == scans)
target,displayed,forbidden = guid(3),guid(3),true
fire("PLAYER_SOFT_INTERACT_CHANGED")
runTimers()
assert(not f.shown)
forbidden = false
fire("PLAYER_SOFT_INTERACT_CHANGED")
runTimers()
assert(f.shown)
-- A solo player reaching 8/8 should stop requesting targeting overrides.
count.have = 8
fire("QUEST_LOG_UPDATE")
fire("QUEST_LOG_UPDATE")
runTimers()
assert(not f.shown and not next(overrides) and scans == firstScans+1)
grouped,ns.active = true,true
local whenFinished = writes
refresh()
assert(peer.quests[id].objectives[2].have == 5)
assert(not f.shown and not next(overrides) and writes == whenFinished and worldEffect == "1")
count.have = 7
refresh()
targeting(true)
leaveObject(vendor)
assert(scans == firstScans+1)
checkGear(f, false, false)
config:Command("objects status")
assert(messages[#messages]:find("630588") and messages[#messages]:find("Gold"))
-- A live count can turn the same gear blue without a new target or new
-- interaction settings. Finishing the other slot doesn't affect mushrooms.
local beforeProgress = writes
local other, mushrooms = {kind="item",have=12,need=15}, {kind="item",have=5,need=8}
peer.status, peer.quests = "live", {[id]={objectives={other,mushrooms}}}
soft.Icon:SetVertexColor(.8, .7, .6, .75)
soft.Icon:SetDesaturation(.25)
local function restored(icon)
    local r,g,b,a = icon:GetVertexColor()
    assert(r == .8 and g == .7 and b == .6 and a == .75 and icon:GetDesaturation() == .25,
        "A reused nameplate kept the shared gear tint")
end
soft.Icon:Show()
refresh()
assert(f.anchor == soft.Icon and not f.point and soft.Icon.shown)
checkGear(f, true, true)
assert(soft.Icon.a == .75)
config:Command("objects status")
assert(messages[#messages]:find("Blue") and messages[#messages]:find("shared"))
local stars = f.stars
-- A layout can replace the texture without changing the target or plate.
-- Leave a later tint from another addon intact when the texture is released.
local original = soft.Icon
soft.Icon = region()
refresh()
restored(original)
checkGear(f, true, true)
local replacement = soft.Icon
replacement:SetVertexColor(.4, .7, .2, .9)
replacement:SetDesaturation(.4)
soft.Icon = original
refresh()
assert(replacement.r == .4 and replacement.g == .7 and replacement.b == .2 and replacement.a == .9)
assert(replacement:GetDesaturation() == .4)
checkGear(f, true, true)
other.have = 15
refresh()
checkGear(f, true, true)
other.have, mushrooms.have = 12, 8
refresh()
checkGear(f, false, false)
restored(soft.Icon)
soft.Icon:Hide()
mushrooms.have = 7
refresh()
checkGear(f, true, true)
assert(not f.anchor and f.point[2] == soft.Icon and f.stars == stars and writes == beforeProgress)
config:Command("sparkles off")
runTimers()
checkGear(f, true, false)
assert(not worldEffect)
-- Blizzard may assign its cursor after QT paints the fallback. There
-- isn't always another target change or party update to notify us.
soft.Icon:Show()
f:OnUpdate(.1)
checkGear(f, true, false)
soft.Icon:Hide()
f:OnUpdate(.1)
restored(soft.Icon)
checkGear(f, true, false)
soft.Icon:Show()
f:OnUpdate(.1)
checkGear(f, true, false)
config:Command("sparkles on")
runTimers()
checkGear(f, true, true)
face(vendor)
restored(soft.Icon)
-- A protected tint must never cause a second gear to appear.
local readColor = soft.Icon.GetVertexColor
function soft.Icon:GetVertexColor() return secret, secret, secret, secret end
face(guid(1))
runTimers()
assert(f.shown and not f.symbol.shown and soft.Icon.shown and not markers.lastError)
soft.Icon.GetVertexColor = readColor
restored(soft.Icon)
refresh()
checkGear(f, true, true)
leaveObject(vendor)
checkGear(f, true, true)
config:Command("icons off")
runTimers()
restored(soft.Icon)
assert(worldEffect == "1" and not f.shown and not f.OnUpdate and not next(overrides))
config:Command("objects on")
runTimers()
checkGear(f, true, true)
fire("UNIT_SPELLCAST_CHANNEL_START","player","cast",7620)
runTimers()
restored(soft.Icon)
assert(not f.shown and not f.OnUpdate and not next(overrides))
fire("UNIT_SPELLCAST_CHANNEL_STOP","player","cast",7620)
runTimers()
assert(f.shown)
-- WoW can drop the interaction plate when we finish. Release the gear
-- and targeting even if that removal event has not arrived yet.
count.have = 8
refresh()
restored(soft.Icon)
assert(not f.shown and not f.point and not f.OnUpdate and not next(overrides))
whenFinished = writes
me.quests = {}
refresh()
assert(not f.shown and not next(overrides) and writes == whenFinished)
me.quests[id],count.have = quest,7
refresh()
checkGear(f, true, true)
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
restored(soft.Icon)
available = false
runTimers()
assert(not f.shown)
-- A host can expose a plate by its numbered token only.
C_NamePlate.GetNamePlates = function() return {plate} end
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
runTimers()
assert(f.shown)
C_NamePlate.GetNamePlates = nil
available,instance = true,true
refresh()
assert(not f.shown and not next(overrides))
instance = false
refresh()
assert(f.shown)
fire("PLAYER_LEAVING_WORLD")
runTimers()
assert(not f.shown and not next(overrides))
fire("PLAYER_ENTERING_WORLD")
config:Command("objects off")
runTimers()
assert(not f.shown and not next(overrides) and not worldEffect)
-- Leave a player's existing interaction and friendly plate preferences intact.
saved.SoftTargetInteract, saved.SoftTargetIconInteract = "3", "1"
saved.SoftTargetNameplateInteract, saved.nameplateShowFriendlyNPCs = "1", "1"
local before = writes
config:Command("objects on")
runTimers()
assert(f.shown and writes == before + 1 and overrides.SoftTargetIconGameObject == "1")
face(vendor)
runTimers()
targeting(false)
assert(not f.shown and writes == before + 2)
config:Command("objects off")
runTimers()
assert(not next(overrides) and C_CVar.GetCVar("SoftTargetNameplateInteract") == "1")
assert(C_CVar.GetCVar("nameplateShowFriendlyNPCs") == "1" and writes == before + 2)
assert(not unexpected, unexpected)
print("Native gear, shared glints, same-target updates, preview, fishing and cleanup passed")
