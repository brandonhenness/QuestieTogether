-- A whole addon session in manifest order. Mock the game, not the modules.
local time, queue, sent, frames = 0, {}, {}, {}
local grouped, raid, online, personal = false, false, true, 6
local function noop() end
local function advance(dt)
    local finish = time + dt
    local loops = 0
    repeat
        loops = loops + 1
        assert(loops < 1000, "unbounded timer")
        table.sort(queue, function(a, b) return a.at < b.at end)
        if not queue[1] or queue[1].at > finish then break end
        local task = table.remove(queue, 1)
        time = task.at
        if not task.cancelled then
            task.fn()
            if task.interval then task.at = time + task.interval queue[#queue + 1] = task end
        end
    until false
    time = finish
end
function GetTime() return time end
function UnitLevel(unit) assert(unit == "player") return 38 end
C_Timer = {
    After = function(n, fn) queue[#queue + 1] = {fn = fn, at = time + n} end,
    NewTicker = function(n, fn)
        local t = {fn = fn, at = time + n, interval = n, Cancel = function(self) self.cancelled = true end}
        queue[#queue + 1] = t
        return t
    end,
}
local function region()
    local r = {shown = true, SetPoint = noop, SetSize = noop, SetJustifyH = noop, SetJustifyV = noop, SetTextColor = noop,
        SetWordWrap = noop, SetColorTexture = noop, SetWidth = noop, SetHeight = noop, SetAllPoints = noop,
        SetShadowOffset = noop, SetShadowColor = noop, SetTexCoord = noop, SetVertexColor = noop,
        SetBlendMode = noop, SetAlpha = noop, ClearAllPoints = noop}
    function r:SetTexture(texture) self.texture = texture end
    function r:SetText(str) self.text = str end
    function r:SetFont(face, size, flags) self.font = {face, size, flags} return true end
    function r:GetFont() return unpack(self.font or {STANDARD_TEXT_FONT, 12, ""}) end
    function r:GetUnboundedStringWidth()
        local text = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return #text * 6
    end
    function r:SetShown(value) self.shown = value end
    function r:Show() self:SetShown(true) end
    function r:Hide() self:SetShown(false) end
    return r
end
STANDARD_TEXT_FONT, BackdropTemplateMixin = "Fonts\\FRIZQT__.TTF", {}
UIParent = {GetWidth = function() return 1600 end, GetHeight = function() return 900 end}
UISpecialFrames, SlashCmdList = {}, {}
GameTooltip = {SetOwner = function(self, f) self.owner = f end, GetOwner = function(self) return self.owner end,
    SetText = noop, AddLine = noop, AddDoubleLine = noop, Show = noop, Hide = function(self) self.owner = nil end}
function CreateFrame(kind, name, parent, template)
    local f = {shown = true, events = {}, kind = kind, name = name, parent = parent, template = template,
        CreateTexture = region, CreateFontString = region, SetSize = noop, SetPoint = noop, SetFrameStrata = noop,
        SetMovable = noop, SetClampedToScreen = noop, EnableMouseWheel = noop, SetScale = noop,
        RegisterForDrag = noop, SetAlpha = noop, ClearAllPoints = noop, SetBackdropColor = noop, SetBackdropBorderColor = noop}
    function f:SetBackdrop(value) self.backdrop = value end
    function f:EnableMouse(value) self.mouse = value end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(e, fn) self[e] = fn end
    function f:SetEnabled(value) self.enabled = value end
    function f:SetShown(value) if value then self:Show() else self:Hide() end end
    function f:IsShown() return self.shown end
    function f:Show() self.shown = true end
    function f:Hide()
        if not self.shown then return end
        self.shown = false
        if self.OnHide then self:OnHide() end
    end
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
local function fire(event, ...)
    for _, f in ipairs(frames) do if f.events[event] then f:OnEvent(event, ...) end end
end
local proxies = {}
Settings = {
    VarType = {Boolean = "boolean", String = "string"},
    RegisterVerticalLayoutCategory = function() return {GetID = function() return 8 end} end,
    RegisterAddOnCategory = noop, CreateCheckbox = noop, CreateDropdown = noop,
    RegisterProxySetting = function(_, key, _, _, _, getter, setter)
        proxies[key] = {get = getter, set = setter, NotifyUpdate = noop}
        return proxies[key]
    end,
    OpenToCategory = function(id) assert(id == 8) end,
}
function InCombatLockdown() return false end
function IsInGroup() return grouped end
function IsInRaid() return raid end
function GetNumGroupMembers() return grouped and 3 or 0 end
function GetUnitName(unit) return ({player = "Ivy Leaf", party1 = "Rowan Moss", party2 = "Mira Vale"})[unit] end
function UnitGUID(unit) return "Player-" .. unit end
function GetNormalizedRealmName() return "Home" end
function UnitIsConnected(unit) return unit ~= "party2" or online end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(p, packet, channel)
        assert(p == "QTogether1" and channel == "PARTY" and grouped and not raid)
        sent[#sent + 1] = packet
        return 0
    end,
}
C_QuestLog = {
    GetNumQuestLogEntries = function() return 2, 2 end,
    GetInfo = function(i) return {questID = i, title = i == 1 and "Bear meat" or "Chickens"} end,
    GetQuestObjectives = function(id)
        return {{type = id == 1 and "item" or "monster", numFulfilled = id == 1 and personal or 5,
            numRequired = id == 1 and 6 or 5, text = id == 1 and "Bear meat" or "Chickens"}}
    end,
    IsComplete = function(id) return id == 2 or personal >= 6 end,
}
Questie = {API = {RegisterOnReady = function(fn) fn() end}, db = {profile = {autoAccept = {enabled = false}}}}
local menu, messages = nil, {}
UIErrorsFrame = {AddMessage = function(_, text) messages[#messages + 1] = text end}
QuestieLoader = {_modules = {
    QuestieMenuBuilder = {Show = function(entries) menu = entries end},
    QuestieCompat = {ActionStatus_DisplayMessage = function(text, always)
        assert(always)
        messages[#messages + 1] = text
    end},
}}
local function entry(items, what)
    for _, e in ipairs(items) do if e.text and e.text:find(what, 1, true) then return e end end
end
QuestieTogetherDB = {priority = "bad", autoShare = "true", side = "right", players = {unwanted = "data"}}
local uiEvents = {}
EventRegistry = {RegisterCallback = function(_, event, callback, owner)
    uiEvents[event] = function(...) callback(owner, ...) end
end}
local ns = {}
for file in io.lines("QuestieTogether.toc") do
    file = file:match("^([%a]+%.lua)%s*$")
    if file then assert(loadfile(file))("QuestieTogether", ns) end
end
fire("PLAYER_LOGIN")
local command = SlashCmdList.QUESTIETOGETHER
assert(ns.ready and ns.transport and not ns.active)
assert(QuestieTogetherAccountDB == ns.settings and ns.settings.inline and not ns.settings.side and not ns.settings.players)
assert(QuestieTogetherDB ~= ns.settings and QuestieTogetherDB.priority == "bad")
assert(not ns.settings.autoShare and not ns.settings.autoAccept and ns.settings.priority == "catchup")
assert(proxies.QuestieTogether_enabled.get())
-- The layout control is usable immediately after login, even when solo.
uiEvents["EditMode.Enter"]()
local editCard = frames[#frames]
assert(editCard.editor == "hud" and editCard:IsShown() and editCard.mouse)
uiEvents["EditMode.Exit"]()
assert(not editCard:IsShown())
command("options")
command("preview")
assert(not QuestieTogetherDetails and #UISpecialFrames == 0)
assert(ns.preview and not ns.active and ns.rows[1].id == 3)
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function visibleToast(title, count, note)
    for _, f in ipairs(frames) do
        if f.parent == UIParent and f:IsShown() and f.title
            and (not title or plain(f.title.text) == title) and (not count or plain(f.count.text or "") == count)
            and (not note or f.note.text:find(note, 1, true)) then
            assert(f.kind == "Frame" and not f.name and f.template == "BackdropTemplate" and f.backdrop)
            assert(f.mouse == false and f.OnUpdate, "Toasts must be temporary and click-through")
            return f
        end
    end
end
local function sampleToast()
    local f = assert(visibleToast("Supper at the Lodge", "12/18"))
    assert(f.objective.text:find("Bear Meat") and f.note.text:match("^|c%x%x%x%x%x%x%x%xMira|r$"))
    assert(f.badge.shown and f.badge.text == "+1" and f.card.note == "Mira +1")
    assert(f.scope.text == "Preview" and not f.note.text:find("Preview"))
    assert(f.partyTag.shown and f.partyTag.text == "Party" and f.personalTag.shown and f.personalTag.text == "You")
    assert(f.personalLabel.text == "2/6" and not f.check.shown)
    assert(#messages == 0, "The toast should replace the center-screen message")
    return f
end
assert(plain(ns:QuestTitle(ns.byID[3])) == "[37] Gather Kindling")
assert(plain(ns:QuestTitle(ns.byID[2])) == "[38] The Runaway Flock")
assert(plain(ns:SampleText(ns.byID[3])) == "Help Mira  ·  2/4 Kindling")
assert(plain(ns:SampleText(ns.byID[2])) == "5/5 Chickens slain\nMira needs 2 more")
assert(plain(ns:SampleText(ns.byID[1])) == "6/6 Bear Meat\nParty total 12/18")
assert(ns.byID[4].previewHidden and entry(entry(menu, "All party quests").menuList, "The Beacon"))
assert(entry(menu, "End preview") and not entry(menu, "Offer to party"))
assert(entry(menu, "Shared quests").menuList[1].text:find("Runaway Flock"))
sampleToast()
entry(menu, "Prioritize earlier steps").func()
advance(1)
assert(ns.settings.priority == "shared" and ns.rows[1].id == 2)
ns:Open(2)
assert(entry(menu, "Mira needs 2") and not entry(menu, "Offer to party"))
entry(menu, "Focus preview quest").func()
advance(.4)
assert(ns.PartyFocus:FocusedID() == 2)
entry(menu, "Pin party goal").func()
advance(1)
assert(ns.pins[2])
ns:Open(4)
entry(menu, "Pin party goal").func()
advance(.3)
assert(ns.pins[2] and ns.pins[4] and not ns.byID[4].previewHidden)
assert(ns.rows[1].rank == 0 and ns.rows[2].rank == 0 and ns.rows[3].rank ~= 0)
assert(ns.PartyFocus:FocusedID() == 2)
command("")
assert(#entry(menu, "Pinned quests").menuList == 2)
assert(#entry(menu, "Shared quests").menuList == 3)
assert(#entry(menu, "Different progress").menuList == 4)
entry(menu, "End preview").func()
assert(not visibleToast(), "Ending preview must remove the sample immediately")
advance(10)
assert(not ns.preview and not next(ns.pins) and not ns.active and #ns.members == 0 and #sent == 0)
assert(not ns.PartyFocus:FocusedID() and not ns.MapLog.lastError and not ns.MapProgress.lastError)
command("preview")
sampleToast()
grouped = true
fire("GROUP_ROSTER_UPDATE")
assert(not visibleToast(), "Grouping must clear the preview")
advance(1.2)
assert(ns.active and not ns.preview and #ns.rows == 2)
assert(ns.byID[1].partial and #sent == 2 and sent[1] == "1?")
local function packet(sender, message) fire("CHAT_MSG_ADDON", "QTogether1", message, "PARTY", sender) end
packet("Rowan Moss", "1:200:1:1:1:1,0,1.4.6;2,1,5.5.5")
packet("Mira Vale", "1:100:1:1:1:1,0,1.2.6;2,0,2.3.5")
advance(.3)
assert(ns.byID[1].main.count == "12/18" and ns.byID[2].main.count == "3/5")
assert(ns.byID[2].summary:find("Mira Vale needs 2", 1, true))
command("")
assert(#entry(menu, "Shared quests").menuList == 2)
local first = entry(menu, "Shared by everyone").menuList
assert(entry(first, "Offer to party") and entry(first, "Mira Vale needs 2"))
assert(plain(ns:PartyText(ns.byID[2], 1)) == "Mira Vale needs 2 more")
assert(plain(ns:PartyText(ns.byID[2])) == "Mira Vale needs 2 more kills")
assert(entry(first, "2/3 done") and entry(first, "3/5"))
assert(ns:PartyText(ns.byID[1], 1):find("12/18"))
-- A click in the default map, OpenMap or DaylightUI changes Blizzard's
-- super-tracked quest. Follow it through the event and a full QT redraw.
do
    local selected, calls, writes, before = 0, 0, 0, #sent
    local api = Questie.API
    Questie.db.char = {}
    Questie.db.profile.trackerFollowSuperTracking = false
    local function selectQuest(id)
        selected = id
        fire("SUPER_TRACKING_CHANGED")
    end
    C_SuperTrack = {GetSuperTrackedQuestID = function() return selected end,
        SetSuperTrackedQuestID = function(id) writes = writes + 1; selectQuest(id) end}
    function api.SetFocusQuest(id)
        assert(ns.byID[id].mine)
        calls = calls + 1
        Questie.db.char.TrackerFocus = id
        if selected ~= id then selectQuest(id) end
        return true
    end
    function api.ClearFocusQuest()
        calls = calls + 1
        if selected == Questie.db.char.TrackerFocus then selectQuest(0) end
        Questie.db.char.TrackerFocus = nil
        return true
    end
    local function checkFocus(id, ...)
        advance(.3)
        assert(ns.PartyFocus:FocusedID() == id)
        assert(Questie.db.char.TrackerFocus == id and selected == (id or 0))
        local expected = {...}
        for _, qid in ipairs(expected) do assert(ns.pins[qid] and ns.byID[qid].rank == 0) end
        for i, row in ipairs(ns.rows) do assert((row.rank == 0) == (i <= #expected)) end
        if #expected == 0 then assert(not next(ns.pins)) end
    end
    selectQuest(1)
    checkFocus(1)
    selectQuest(1)
    checkFocus(1)
    assert(calls == 1 and writes == 0, "A repeated map event issued another focus request")
    local secret = issecretvalue
    issecretvalue = function(value) return value == "protected" end
    selectQuest("protected")
    advance(.3)
    assert(not next(ns.pins) and ns.PartyFocus:FocusedID() == 1 and calls == 1 and writes == 0)
    issecretvalue = secret
    selectQuest(0)
    selectQuest(2)
    checkFocus(2)
    assert(calls == 2, "Switching quests must not apply the intermediate clear")
    assert(#sent == before, "Navigation must not transmit a party pin")
    ns:Open(1)
    entry(menu, "Pin party goal").func()
    checkFocus(2, 1)
    advance(.8)
    local stamp = tonumber(assert(sent[#sent]:match("^1:6:(%d+):1$")))
    assert(#sent == before + 2 and sent[before + 1]:match("^1:7:") and calls == 2 and writes == 0)
    selectQuest(0)
    checkFocus(nil, 1)
    selectQuest(2)
    checkFocus(2, 1)
    ns:Open(1)
    local removeFirst = entry(menu, "Unpin party goal")
    packet("Rowan Moss", "1:7:200:" .. (stamp + 1) .. ",2,1")
    checkFocus(2, 1, 2)
    assert(ns.Sync:PinOwner(1) == ns.members[1].key and ns.Sync:PinOwner(2) == ns.members[2].key)
    local both = ns.pins
    fire("UNIT_QUEST_LOG_CHANGED", "party1")
    checkFocus(2, 1, 2)
    assert(ns.pins == both, "Unchanged pins must not invalidate journal layout")
    command("")
    assert(#entry(menu, "Pinned quests").menuList == 2)
    removeFirst.func()
    checkFocus(2, 2)
    removeFirst.func() -- an old menu action cannot toggle the pin back on
    checkFocus(2, 2)
    assert(not ns.pins[1] and ns.Sync:PinOwner(2) == ns.members[2].key)
    ns:Open(2)
    entry(menu, "Unpin party goal").func()
    checkFocus(2)
    advance(1.5)
    assert(sent[#sent]:match("^1:6:%d+:0$"))
    local afterPins = #sent
    assert(calls == 4 and writes == 0)
    selectQuest(0)
    checkFocus(nil)
    assert(calls == 5 and writes == 0)
    assert(Questie.db.profile.trackerFollowSuperTracking == false)

    -- The tracker has already selected this quest. Don't ask it to do
    -- the work twice, and don't make game calls in combat.
    local unlocked = InCombatLockdown
    InCombatLockdown = function() return true end
    Questie.db.char.TrackerFocus = 1
    selectQuest(1)
    advance(.2)
    assert(not next(ns.pins) and calls == 5)
    InCombatLockdown = unlocked
    fire("PLAYER_REGEN_ENABLED")
    advance(.4)
    checkFocus(1)
    assert(calls == 5)
    Questie.db.char.TrackerFocus = nil
    selectQuest(0)
    checkFocus(nil)
    -- With no Questie map data QT can still point Blizzard's arrow at an
    -- accepted quest without adding a watch or moving the party goal.
    selectQuest(2)
    checkFocus(2)
    api.SetFocusQuest = function() return false end
    selectQuest(1)
    advance(.3)
    assert(not next(ns.pins) and ns.PartyFocus:FocusedID() == 1 and selected == 1 and not Questie.db.char.TrackerFocus)
    selectQuest(0)
    checkFocus(nil)
    ns.PartyFocus:Toggle(ns.byID[1], true)
    advance(.3)
    assert(not next(ns.pins) and ns.PartyFocus:FocusedID() == 1 and selected == 1 and writes == 1)
    ns.PartyFocus:Toggle(ns.byID[1], true)
    advance(.3)
    assert(not next(ns.pins) and selected == 0 and writes == 2 and #sent == afterPins)
    -- Private pins never go out, even when sync is turned on again.
    proxies.QuestieTogether_syncPin.set(false)
    ns:SetPartyPin(ns.byID[1], true)
    ns:SetPartyPin(ns.byID[2], true)
    packet("Mira Vale", "1:7:100:" .. (stamp + 100) .. ",2,0")
    advance(1)
    checkFocus(nil, 1, 2)
    ns:SetPartyPin(ns.byID[2], false)
    checkFocus(nil, 1)
    assert(#sent == afterPins and writes == 2)
    proxies.QuestieTogether_syncPin.set(true)
    advance(1.2)
    checkFocus(nil)
    for i = afterPins + 1, #sent do assert(not sent[i]:match("^1:[67]:")) end
    C_SuperTrack, api.SetFocusQuest, api.ClearFocusQuest, Questie.db.char = nil, nil, nil, nil
    Questie.db.profile.trackerFollowSuperTracking = nil
end
-- A local sample can be viewed during a real session without changing
-- the party, triggering an offer or sending a fresh snapshot.
local traffic, liveRows = #sent, ns.rows
command("toast")
local sample = sampleToast()
local started = sample.start
proxies.QuestieTogether_personalProgress.set(false)
assert(not sample.personalTag.shown and not sample.personalLabel.shown and not sample.personalTrack.shown)
assert(sample.partyTag.shown and plain(sample.note.text) == "Mira" and sample.count.text == "12/18")
assert(sample.badge.shown and sample.badge.text == "+1")
proxies.QuestieTogether_personalProgress.set(true)
assert(sampleToast() == sample and sample.start == started and sample.personalTrack.shown)
command("toast complete")
local objective = assert(visibleToast("Supper at the Lodge", "18/18"))
assert(objective.card.preview and objective.card.complete and objective.scope.text == "Objective complete")
assert(objective.badge.shown and not objective.check.shown and not objective.partyCheck.shown)
assert(objective.personalLabel.text == "6/6")
command("toast finish")
local final = assert(visibleToast("The Runaway Flock", "3/3"))
assert(final.card.preview and final.objective.text == "Ready to turn in")
assert(final.badge.shown and not final.check.shown and not final.partyCheck.shown and final.personalLabel.text == "5/5")
command("toast ready")
assert(visibleToast("The Runaway Flock", "3/3") == final and not final.badge.shown and final.check.shown)
assert(not final.checkGlow.shown and not final.partyCheck.shown)
assert(#sent == traffic and ns.active and not ns.preview and ns.rows == liveRows)
command("toasts off")
assert(not ns.settings.toasts and not visibleToast())
command("toast")
assert(not visibleToast() and #sent == traffic)
command("toasts on")
assert(ns.settings.toasts and not visibleToast() and #sent == traffic)
local originalToast, count = ns.Toast, 0
function ns:Toast(...)
    count = count + 1
    originalToast(self, ...)
end
packet("Mira Vale", "1:101:3:1:1:2,0,2.4.5")
advance(1.7)
ns:Open(2)
assert(count == 1 and entry(menu, "Mira Vale needs 1"))
local progress = assert(visibleToast("Chickens", "4/5"))
assert(progress.note.shown and plain(progress.note.text) == "Mira Vale")
assert(progress.badge.shown and progress.badge.text == "+1" and progress.card.note == "Mira Vale +1")
assert(progress.scope.text == "" and progress.partyTag.text == "Party" and progress.personalTag.text == "You")
assert(progress.personalLabel.text == "5/5" and progress.check.shown and not progress.partyCheck.shown and not ns.byID[2].ready)
personal = 4
fire("QUEST_LOG_UPDATE")
fire("QUEST_LOG_UPDATE")
advance(.75)
assert(ns.byID[1].main.count == "10/18")
-- A request changes the details, never the shared count or log selection.
packet("Rowan Moss", "1:201:1:1:1:1,0,1.4.6;3,0,1.1.5")
advance(.4)
packet("Rowan Moss", "1:4:2")
advance(.4)
assert(count == 2, "one progress alert and one request")
local request = assert(visibleToast("Chickens", nil, "/qtg"))
assert(request.objective.text:find("Rowan Moss") and not request.badge.shown)
assert(not request.check.shown and not request.partyCheck.shown)
assert(not request.partyTag.shown and not request.personalTag.shown and not request.track.shown and not request.personalTrack.shown)
assert(ns.byID[2].requested == "Rowan Moss" and ns.byID[2].badge:find("4/5"))
command("")
assert(entry(menu, "Rowan Moss asked to share"))
ns:Open(3)
local ask = entry(menu, "Ask party")
assert(ask and not ask.disabled and entry(menu, "Focus on map"))
ask.func()
assert(sent[#sent] == "1:4:3")
-- Confirm a previous turn-in without changing the quest totals or
-- counting the previous holder as a current quest participant.
packet("Rowan Moss", "1:301:5:1:1:2")
advance(.3)
assert(ns.byID[2].hasTurnIns and ns.byID[2].players[2].turnedIn and ns.byID[2].holders == 2)
assert(ns.byID[2].main.count == "4/5" and count == 2)
assert(plain(ns:TurnInText(ns.byID[2])) == "Already turned in  ·  Rowan Moss")
packet("Rowan Moss", "1:302:5:1:1:")
advance(.3)
assert(not ns.byID[2].hasTurnIns)
online = false
fire("UNIT_CONNECTION", "party2")
assert(not visibleToast(), "Roster changes must dismiss active notifications")
entry(menu, "Pin party goal").func()
assert(not next(ns.pins))
advance(.3)
assert(ns.byID[1].partial and ns.byID[1].main.count == "8/12")
assert(ns.byID[2].players[3].state == "Offline")
proxies.QuestieTogether_enabled.set(false)
assert(not ns.active and #ns.members == 0 and not next(ns.byID))
local before = #sent
advance(15)
assert(#sent == before)
command("enabled on")
advance(1)
assert(ns.active)
raid = true
fire("GROUP_ROSTER_UPDATE")
advance(10)
assert(not ns.active and #ns.rows == 0 and #queue == 0 and count == 2)
assert(#messages == 0 and not visibleToast())
for _, f in ipairs(frames) do
    assert(f.kind == "Frame" and (f.parent == UIParent and f.title and not f:IsShown()
        or not f.parent and not f.label), "Unexpected independent UI")
end

-- A four-person Forever group with only one QT installation. The game can
-- report membership, numeric party counts, or a mix across the same party.
raid, online, Questie.IsForever = false, true, true
function GetNumGroupMembers() return 4 end
function GetNormalizedRealmName() return "" end
function GetUnitName(unit)
    return ({player = "Ivy Leaf", party1 = "Rowan Moss", party2 = "Mira Vale", party3 = "Pat Ash"})[unit]
end
function C_QuestLog.GetQuestObjectives(id)
    if id == 2 then return {{type = "monster", numFulfilled = 5, numRequired = 5}} end
    return {{type = "item", numFulfilled = 8, numRequired = 8, text = "Sweetberry"},
        {type = "item", numFulfilled = 0, numRequired = 12, text = "Riverweed"}}
end
function C_QuestLog.IsUnitOnQuest() return true end
local chat, asks, reads, showing = {}, 0, 0, 0
function Questie:Print(s) chat[#chat + 1] = s end
function Questie:SendMessage(action)
    assert(action == "QC_ID_REQUEST_FULL_QUESTLIST")
    asks = asks + 1
end
local comms = {remoteQuestLogs = {}}
function comms:GetQuest(id, name) return self.remoteQuestLogs[id][name] end
QuestieLoader._modules.QuestieComms = comms
Enum = {TooltipDataLineType = {QuestPlayer = 1, QuestObjective = 2}}
C_TooltipInfo = {GetQuestPartyProgress = function(id)
    reads = reads + 1
    local lines = {}
    for i = 1, showing do
        lines[#lines + 1] = {type = 1, guid = UnitGUID("party" .. i)}
        if id == 1 then
            lines[#lines + 1] = {type = 2, numFulfilled = i, numRequired = 8}
            lines[#lines + 1] = {type = 2, numFulfilled = 4, numRequired = 12}
        else
            lines[#lines + 1] = {type = 2, numFulfilled = i == 2 and 3 or 5, numRequired = 5}
        end
    end
    return {lines = lines}
end}
fire("GROUP_ROSTER_UPDATE")
advance(.4)
assert(ns.members[2].key == "Rowan Moss" and reads == 2)
assert(plain(ns:PartyText(ns.byID[1], 1)) == "Shared with 3 teammates")
assert(ns.PartyFocus:ShouldGroup(ns.byID[1]), "WoW party membership alone should qualify")
assert(not ns:PartyText(ns.byID[1], 2) and not ns.byID[1].main.count)
ns:Open(1)
assert(entry(menu, "On quest") and entry(menu, "Teammate counts unavailable"))
local versions = {QuestieTogether = "0.1.0-beta.36", Questie = "12.22.0", ForeverQuestTint = "0.7.6"}
C_AddOns = {GetAddOnMetadata = function(name, key)
    if key == "Version" then return versions[name] end
end}
command("status")
assert(table.concat(chat, " "):find("QuestieTogether 0.1.0-beta.36  ·  Questie 12.22.0  ·  ForeverQuestTint 0.7.6", 1, true))
assert(not table.concat(chat, " "):find("DaylightUI"))
versions.DaylightUI = "3.1"
command("status")
assert(table.concat(chat, " "):find("DaylightUI 3.1", 1, true))
C_AddOns = nil
assert(table.concat(chat, " "):find("No QT sync  ·  2 without counts", 1, true))
command("resync")
command("resync")
assert(asks == 1)
showing = 2
advance(.4)
local partial = ns.byID[1]
assert(partial.partial and not partial.ready and partial.unreported == 1)
assert(plain(ns:PartyText(partial, 1)) == "3 players  11/24 *")
assert(plain(ns:PartyText(partial, 2)) == "3 players  8/36 *")
showing = 3
fire("UNIT_QUEST_LOG_CHANGED", "party3")
advance(.4)
assert(plain(ns:PartyText(ns.byID[1], 1)) == "Party total 14/32")
assert(plain(ns:PartyText(ns.byID[1], 2)) == "Party total 12/48")
assert(plain(ns:PartyText(ns.byID[2], 1)) == "Mira Vale needs 2 more")
command("status")
assert(table.concat(chat, " "):find("No QT sync  ·  2 from WoW", 1, true))
-- Cache and native snapshots yield to a direct synced player independently.
packet("Rowan Moss", "1:400:1:1:1:1,0,1.7.8,1.8.12;2,1,5.5.5")
advance(.4)
assert(ns.byID[1].main.count == "20/32" and ns.members[2].status == "live")
assert(ns.byID[1].players[3].source == "native")
-- Zone transitions can fire a roster event before WoW repopulates a unit.
-- No second event is required to resume. Never use the old roster to act.
local session = ns.session
packet("Rowan Moss", "1:7:400:" .. math.floor(GetTime()*1000) .. ",1,1")
advance(1.3)
assert(ns.Sync:PinOwner(1) == ns.members[2].key)
local function questStatus(id)
    local first = #chat + 1
    command("status " .. id)
    return table.concat(chat, "\n", first)
end
assert(questStatus(1):find("  ·  Pinned", 1, true))
for _, api in ipairs({"GetUnitName", "UnitGUID", "GetNumGroupMembers", "UnitIsConnected"}) do
    local saved, traffic = _G[api], #sent
    _G[api] = function(unit, ...)
        if api == "GetNumGroupMembers" then return 0 end
        if unit == "party1" then return nil end
        return saved(unit, ...)
    end
    fire("GROUP_ROSTER_UPDATE")
    packet("Rowan Moss", "1:401:1:1:1:1,0,1.0.8")
    advance(.7)
    assert(not ns.active and not ns.Sharing:Share(1) and #sent == traffic)
    _G[api] = saved
    advance(1.3)
    assert(ns.active and ns.session == session and ns.pins[1], api)
    assert(ns.byID[1].main.count == "20/32" and ns.members[2].status == "live", api)
end
-- A flight from the Barrens to Orgrimmar can leave native fallback data
-- empty on arrival. Read it again after the game catches up.
showing = 0
local previousLog = ns.members[1].quests
fire("ZONE_CHANGED_NEW_AREA")
assert(previousLog and ns.members[1].quests == previousLog)
advance(.4)
assert(ns.byID[1].unreported == 2)
showing = 3
advance(2)
assert(ns.byID[1].main.count == "20/32" and ns.session == session)
-- Follow the player across zones without losing an off-zone pin or the
-- independent party comparison. Switching the setting updates immediately.
local here = 1637
local modules = QuestieLoader._modules
modules.ZoneDB = {}
modules.QuestiePlayer = {GetCurrentZoneId = function() return here end}
modules.QuestieDB = {QueryQuestSingle = function(id, key)
    if key == "zoneOrSort" then return id == 1 and 17 or 1637 end
end}
fire("ZONE_CHANGED")
advance(.4)
assert(ns.byID[1].outOfArea and ns.PartyFocus:ShouldGroup(ns.byID[2]) and ns:IsPriority(ns.byID[2]))
-- Area filtering belongs in diagnostics. The hover hint and Party progress
-- menu must not mistake a filtered shared quest for a missing teammate.
assert(questStatus(1):find("Outside QT's current area", 1, true))
assert(not ns.Tracker:Exclusion(ns.byID[1]))
ns:Open(1)
assert(entry(menu, "Unpin party goal") and not entry(menu, "Outside QT's current area"))
command("status")
assert(table.concat(chat, " "):find("1/2 shared quests in this area", 1, true))
assert(table.concat(chat, " "):find("1 pinned  ·  1 outside the current area  ·  Sync Party Pins on", 1, true))
command("")
assert(#entry(menu, "All party quests").menuList == 2 and ns.pins[1])
proxies.QuestieTogether_localPartyQuests.set(false)
advance(.4)
assert(ns.PartyFocus:ShouldGroup(ns.byID[1]) and ns:IsPriority(ns.byID[1]))
proxies.QuestieTogether_localPartyQuests.set(true)
here = 17
fire("ZONE_CHANGED_NEW_AREA")
advance(2.4)
assert(ns.pins[1] and ns.session == session and ns.byID[2].outOfArea and ns:IsPriority(ns.byID[1]))
-- Crossing the cave boundary can change only the subzone, without a new
-- quest, roster event or instance loading screen.
local previousZone = modules.QuestieDB.QueryQuestSingle
modules.QuestieDB.QueryQuestSingle = function(id, key)
    if id == 2 and key == "zoneOrSort" then return 718 end
    return previousZone(id, key)
end
local previousInstance = IsInInstance
function IsInInstance() return false end
function GetRealZoneText() return "The Wailing Caverns" end
function GetSubZoneText() return "Cavern of Mists" end
here = 10073
fire("ZONE_CHANGED_INDOORS")
advance(.4)
assert(ns.PartyFocus:ShouldGroup(ns.byID[2]) and not ns.byID[2].localQuest)
assert(ns.byID[1].outOfArea and ns.pins[1])
command("status 2")
assert(table.concat(chat, " "):find("Dungeon entrance"))
here, GetRealZoneText, GetSubZoneText, IsInInstance = 17, nil, nil, previousInstance
fire("ZONE_CHANGED")
advance(.4)
assert(ns.byID[2].outOfArea and not ns.byID[2].entranceQuest and ns:IsPriority(ns.byID[1]))
-- The player can walk between the monastery and the meeting stone while
-- WoW reports Tirisfal throughout. The optional sort is independent.
do
    local previousMap, previousNearby = C_Map, ns.settings.nearby
    local pos = {x = .8214, y = .3922}
    here, ns.settings.nearby = 85, false
    function IsInInstance() return false end
    C_Map = {GetPlayerMapPosition = function(id, unit) assert(id == 1420 and unit == "player") return pos end}
    modules.QuestieDB.QueryQuestSingle = function(id, key)
        if id == 2 and key == "zoneOrSort" then return 796 end
        return previousZone(id, key)
    end
    fire("ZONE_CHANGED")
    advance(.4)
    assert(ns.byID[2].outOfArea)
    pos = {x = .8492, y = .309}
    advance(1.8)
    assert(ns.PartyFocus:ShouldGroup(ns.byID[2]) and ns.byID[2].entranceQuest)
    assert(not ns.byID[2].localQuest and ns.pins[1] and ns.byID[1].outOfArea)
    assert(questStatus(2):find("Dungeon entrance", 1, true))
    pos = {x = .8214, y = .3922}
    advance(1.8)
    assert(ns.byID[2].outOfArea and not ns.byID[2].entranceQuest and ns.session == session)
    here, C_Map, IsInInstance, ns.settings.nearby = 17, previousMap, previousInstance, previousNearby
end
modules.ZoneDB, modules.QuestiePlayer, modules.QuestieDB = nil, nil, nil
-- An incomplete scan retried without another event must settle, even
-- after a zone crossing. A permanent hole must not start a busy loop.
local originalInfo, scans = C_QuestLog.GetInfo, 0
local function partialInfo(i)
    if i == 1 then
        scans = scans + 1
        return originalInfo(i)
    end
end
C_QuestLog.GetInfo = partialInfo
fire("QUEST_LOG_UPDATE")
advance(.3)
command("status")
assert(not ns.members[1].complete and table.concat(chat, " "):find("1/2 quests read  ·  Partial log", 1, true))
C_QuestLog.GetInfo = originalInfo
advance(1.2)
assert(ns.members[1].complete and ns.byID[2].shared)
C_QuestLog.GetInfo = partialInfo
scans = 0
fire("QUEST_LOG_UPDATE")
advance(12)
assert(scans == 4 and not ns.members[1].complete)
C_QuestLog.GetInfo = originalInfo
fire("QUEST_LOG_UPDATE")
advance(.4)
-- Replacing the author loses only their pin while the rest of the party stays.
ns:SetPartyPin(ns.byID[2], true)
advance(1.3)
assert(ns.pins[1] and ns.pins[2])
local guid = UnitGUID
function UnitGUID(unit) if unit ~= "party1" then return guid(unit) end end
fire("GROUP_ROSTER_UPDATE")
function UnitGUID(unit) return unit == "party1" and "Player-new" or guid(unit) end
advance(1.3)
assert(ns.active and ns.session ~= session and not ns.pins[1] and ns.pins[2] and ns.members[2].status ~= "live")
-- A longer interruption clears cached rows, then recovers without an
-- unrelated quest log change. Leaving during another gap cancels retries.
local getName = GetUnitName
GetUnitName = noop
fire("GROUP_ROSTER_UPDATE")
advance(3)
assert(not ns.active and not next(ns.byID) and #ns.members == 0)
GetUnitName = getName
advance(6)
assert(ns.active and ns.byID[1].main.count == "14/32")
GetUnitName = noop
fire("GROUP_ROSTER_UPDATE")
grouped = false
fire("GROUP_ROSTER_UPDATE")
advance(2)
assert(not ns.active and not next(ns.byID) and #queue == 0)

-- Quest 442 started in a folded Silverpine header. An initial snapshot can
-- look complete but omit it. WoW can confirm the other holder independently.
grouped, C_TooltipInfo, GetUnitName = true, nil, getName
function GetNumGroupMembers() return 2 end
local holding, loaded = true, false
function C_QuestLog.GetNumQuestLogEntries() return loaded and 2 or 1, loaded and 1 or 0 end
function C_QuestLog.GetInfo(index)
    if index == 1 then return {isHeader = true, title = "Silverpine Forest", isCollapsed = true} end
    if index == 2 and loaded then return {questID = 442, title = "Assault on Fenris Isle", isCollapsed = true} end
end
function C_QuestLog.GetQuestObjectives()
    return {{type = "item", numFulfilled = 0, numRequired = 1, text = "0/1 Thule's Head"}}
end
function C_QuestLog.IsComplete() return false end
function C_QuestLog.IsUnitOnQuest(unit, id) return holding and unit == "party1" and id == 442 end
modules.QuestiePlayer = {GetCurrentZoneId = function() return 130 end}
modules.ZoneDB = {}
modules.QuestieDB = {QueryQuestSingle = function(id, field)
    if id == 442 and field == "zoneOrSort" then return 130 end
end}
fire("GROUP_ROSTER_UPDATE")
advance(.5)
assert(not ns.byID[442])
loaded = true
fire("UNIT_QUEST_LOG_CHANGED", "player")
packet("Rowan Moss", "1:800:1:1:1:99,0,1.0.6")
advance(.5)
local fenris = assert(ns.byID[442])
assert(fenris.shared and fenris.mine and ns.PartyFocus:ShouldGroup(fenris))
assert(fenris.players[2].source == "membership" and not fenris.main.count)
assert(not ns.Sync:Get("Rowan Moss")[442], "Inferred membership entered the peer snapshot")
holding = false
fire("UNIT_QUEST_LOG_CHANGED", "party1")
advance(.4)
assert(not ns.byID[442].shared and ns.PartyFocus:ShouldGroup(ns.byID[442]))
packet("Rowan Moss", "1:801:3:1:1:442,0,1.0.1")
advance(.4)
assert(ns.byID[442].main.count == "0/2" and ns.PartyFocus:ShouldGroup(ns.byID[442]))
local tracked = false
modules.TrackerData = {GetQuest = function(id) if id == 442 then return {Id = id} end end}
modules.QuestieTracker = {IsTrackedByQuestie = function(id) return id == 442 and tracked end}
do
    local original = Questie.db.profile
    Questie.db.profile = {enabled = true, iconTheme = "questie", enableObjectives = true, enableMapIcons = true,
        showPartyQuestObjectives = true, hideUntrackedQuestsMapIcons = true}
    modules.QuestieQuest = {ShouldShowQuestNotes = function(_, id) return id == 442 and tracked end}
    C_CVar = {GetCVar = function(key) if key == "questPOI" then return "1" end end}
    local result = questStatus(442)
    assert(result:find("Assault on Fenris Isle") and result:find("Not pinned") and result:find("Untracked in Questie"))
    assert(result:find("Extra Questie markers") and result:find("Track this quest") and result:find("Hide icons of untracked quests"))
    assert(result:find("Blizzard party map") and result:find("dots can show a party badge"))
    assert(not tracked and Questie.db.profile.hideUntrackedQuestsMapIcons)
    C_CVar.GetCVar = function() return "0" end
    assert(questStatus(442):find("Quest Objectives off"))
    ns.settings.partyPins = false
    result = questStatus(442)
    assert(result:find("Show Extra Party Quest Icons is off") and not result:find("Track this quest"))
    ns.settings.partyPins = true
    Questie.db.profile, modules.QuestieQuest, C_CVar = original, nil, nil
end
tracked = true
fire("QUEST_WATCH_LIST_CHANGED", 442, true)
advance(.4)
command("status 442")
assert(not chat[#chat]:find("Untracked"))
-- Walking around Silverpine should only change the recommendation.
-- No quest events, log scan or new sync messages on a movement tick.
local x, calls = 500, 0
modules.ZoneDB.GetUiMapIdByAreaId = function(_, id) return id end
modules.HBD = {GetPlayerWorldPosition = function() return x, 0, 0 end,
    GetWorldCoordinatesFromZone = function(_, xx, yy) return xx * 1000, yy * 1000, 0 end}
modules.QuestieDB.GetQuest = function(id)
    return {Id = id, Objectives = {{Coordinates = {[130] = {{id == 442 and 50 or 10, 0}}}}}}
end
function C_QuestLog.IsOnQuest(id) return id == 442 end
fire("ZONE_CHANGED")
advance(.8)
assert(ns.rows[1].id == 442 and ns.byID[99].distance == 400)
local beforeMove, original = #sent, C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = function() calls = calls + 1 return original() end
-- Changing a modifier should refresh the open party tooltip in place.
-- It must never trigger a new party scan or target a different tooltip.
do
    local shift, lines, anchor = false, {}, {}
    local gameTip = GameTooltip
    function IsShiftKeyDown() return shift end
    GameTooltip = {
        SetOwner = function(self, owner) self.owner, lines = owner, {} end,
        GetOwner = gameTip.GetOwner, Show = noop,
        IsShown = function() return true end,
        SetText = function(_, text) lines = {text} end,
        AddLine = function(_, text) lines[#lines+1] = text end,
    }
    ns:ShowTooltip(anchor, ns.byID[99])
    local compact = table.concat(lines, "\n")
    assert(not compact:find("400 yd"))
    shift = true
    fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    assert(table.concat(lines, "\n") == compact)
    fire("MODIFIER_STATE_CHANGED", "RSHIFT", 1)
    assert(table.concat(lines, "\n"):find("400 yd", 1, true))
    shift = false
    fire("MODIFIER_STATE_CHANGED", "RSHIFT", 0)
    assert(table.concat(lines, "\n") == compact)
    GameTooltip, IsShiftKeyDown = gameTip, nil
end
x = 100
advance(3)
assert(ns.rows[1].id == 99 and ns:IsPriority(ns.byID[99]))
assert(#sent == beforeMove and calls == 0)
proxies.QuestieTogether_nearby.set(false)
advance(.4)
assert(ns.rows[1].id == 442 and not ns.rows[1].order)
grouped = false
fire("GROUP_ROSTER_UPDATE")
advance(3)
assert(not ns.active and not next(ns.byID) and #queue == 0)

-- Wailing Caverns. One synced teammate, one cached Questie report and two
-- players known only to the same party progress API Questie's hover uses.
do
    local id, inside, visible, reads = 962, true, true, 0
    local names = {player="Ivy Leaf", party1="Rowan Moss", party2="Mira Vale", party3="Pat Ash", party4="Kai Pine"}
    function GetNumGroupMembers() return 5 end
    function GetUnitName(unit) return names[unit] end
    function IsInInstance() return inside, inside and "party" or "none" end
    function C_QuestLog.GetNumQuestLogEntries() return 1, 1 end
    function C_QuestLog.GetInfo(i) if i == 1 then return {questID=id, title="Serpentbloom"} end end
    function C_QuestLog.GetQuestObjectives()
        return {{type="item", numFulfilled=0, numRequired=10, text="0/10 Serpentbloom"}}
    end
    function C_QuestLog.IsOnQuest(qid) return qid == id end
    function C_QuestLog.IsUnitOnQuest() return false end
    comms.remoteQuestLogs = {[id] = {["Mira Vale"] = {{type="i", fulfilled=2, required=10}}}}
    C_TooltipInfo = {GetQuestPartyProgress = function(qid, omitTitle, ignorePlayer)
        assert(qid == id and omitTitle and not ignorePlayer)
        reads = reads + 1
        if not visible then return end
        local lines = {}
        for _, unit in ipairs({"player", "party1", "party2", "party3", "party4"}) do
            lines[#lines + 1] = {type=1, guid=UnitGUID(unit), leftText=names[unit]}
            lines[#lines + 1] = {type=2, numFulfilled=unit == "party4" and 2 or 0, numRequired=10}
        end
        return {lines=lines}
    end}
    grouped = true
    fire("GROUP_ROSTER_UPDATE")
    packet("Rowan Moss", "1:901:1:1:1:962,0,1.0.10")
    advance(.4)
    local function check(expected)
        local row = assert(ns.byID[id])
        local actual = plain(ns:PartyText(row, 1))
        assert(actual == expected, "Serpentbloom showed " .. actual .. " instead of " .. expected)
        return row
    end
    local row = check("Party total 2/50")
    assert(reads == 1 and row.holders == 5 and row.main.reporting == 5 and not row.partial)
    assert(row.players[2].source == "live" and row.players[3].source == "native")
    assert(row.main.values["Mira Vale"].have == 0 and row.main.values["Kai Pine"].have == 2)
    -- The same reports are valid outside the portal, even if membership lags.
    inside = false
    fire("UNIT_QUEST_LOG_CHANGED", "party4")
    advance(.4)
    check("Party total 2/50")
    assert(reads == 2)
    -- Do not retain old tooltip data or assume the other two have zero.
    inside, visible = true, false
    fire("UNIT_QUEST_LOG_CHANGED", "party4")
    advance(.4)
    assert(check("3 players  2/30 *").holders == 3)
    -- A lost QT revision must never be used as a current count. A new
    -- Blizzard report can still supply that player's own objective.
    visible = true
    packet("Rowan Moss", "1:903:3:1:1:962,0,1.9.10")
    advance(.4)
    assert(check("Party total 2/50").players[2].source == "native")
    assert(select(2, ns.Sync:Get("Rowan Moss")) == "stale")
    grouped = false
    fire("GROUP_ROSTER_UPDATE")
    advance(3)
    assert(not ns.active and not next(ns.byID) and #queue == 0)
end

-- Changing Tastes. The healer has no QT. Inside a dungeon their last
-- numeric report can be replaced by a single status line from WoW.
do
    local id, title, item = 95697, "Changing Tastes", "Thicket Raptor Meat"
    local healer
    function IsInInstance() return true, "party" end
    function C_QuestLog.GetInfo(i) if i == 1 then return {questID=id, title=title} end end
    function C_QuestLog.GetQuestObjectives()
        return {{type="item", numFulfilled=4, numRequired=4, finished=true, text=item}}
    end
    function C_QuestLog.IsComplete(qid) return qid == id end
    function C_QuestLog.IsOnQuest(qid) return qid == id end
    comms.remoteQuestLogs = {}
    C_TooltipInfo = {GetQuestPartyProgress = function(qid)
        assert(qid == id)
        return {lines={{type=1, guid=UnitGUID("party4")}, healer}}
    end}
    QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST = "Quête en cours"
    for _, finish in ipairs({
        {type=2, completed=true, leftText="Ready to turn in"},
        {type=2, leftText=QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST},
        {type=2}, -- A missing counter alone cannot establish the last pickup.
    }) do
        local before = count
        healer = {type=2, numFulfilled=2, numRequired=4}
        grouped = true
        fire("GROUP_ROSTER_UPDATE")
        for i = 1, 3 do packet(GetUnitName("party" .. i), "1:950:1:1:1:95697,1,4.4.4") end
        advance(.5)
        assert(ns.byID[id].main.count == "18/20" and ns.byID[id].players[5].source == "native")
        healer.numFulfilled = 3
        fire("UNIT_QUEST_LOG_CHANGED", "party4")
        advance(3)
        local f = assert(visibleToast(title, "19/20"))
        assert(f.personalLabel.text == "4/4" and count == before + 1)
        -- The localized status arrives just after an empty read. There is
        -- no further quest event, so the one follow-up read must find it.
        local delayed = finish.leftText == QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST
        healer = delayed and {type=2} or finish
        fire("UNIT_QUEST_LOG_CHANGED", "party4")
        if delayed then advance(.4) healer = finish end
        advance(3)
        assert(not ns.byID[id].ready and ns.byID[id].holders == 4)
        if finish.leftText then
            assert(visibleToast(title, "20/20 *") == f)
            assert(f.card.reportedComplete and f.card.previous == 19 and f.card.objective == item)
            assert(f.badge.shown and f.badge.text == "+1" and f.personalLabel.text == "4/4")
        end
        fire("UNIT_QUEST_LOG_CHANGED", "party4")
        advance(4)
        assert(count == before + (finish.leftText and 2 or 1), "missing, duplicate or unconfirmed final pickup")
        grouped = false
        fire("GROUP_ROSTER_UPDATE")
        advance(3)
        assert(not visibleToast() and not ns.active and #queue == 0)
    end
    QUEST_PROGRESS_TOOLTIP_QUEST_ON_QUEST = nil
end

-- Vorsha in a five-player pickup group. Two QT reports, one Questie
-- membership with a spurious 0/0 completion flag and two unreadable logs.
-- Run real quest scans and protocol messages through to the displayed card.
do
    local id, done = 6641, false
    function IsInInstance() return false, "none" end
    function C_QuestLog.GetInfo(i) if i == 1 then return {questID=id, title="Vorsha the Lasher"} end end
    function C_QuestLog.GetQuestObjectives()
        return {{type="event", numFulfilled=0, numRequired=0, finished=done, text="Defeat Vorsha"}}
    end
    function C_QuestLog.IsComplete() return done end
    function C_QuestLog.IsOnQuest(qid) return qid == id end
    C_TooltipInfo = nil
    comms.remoteQuestLogs = {[id] = {["Mira Vale"] = {{type="o", fulfilled=0, required=0, finished=true}}}}
    grouped = true
    fire("GROUP_ROSTER_UPDATE")
    packet("Rowan Moss", "1:1001:1:1:1:6641,0,3.-.-")
    advance(.5)
    assert(ns.byID[id].holders == 3 and ns.byID[id].unreported == 1 and ns.byID[id].main.reporting == 2)
    assert(ns.byID[id].main.finished == 0 and not visibleToast())
    done = true
    fire("QUEST_LOG_UPDATE")
    advance(1.7)
    local f = assert(visibleToast("Vorsha the Lasher", "1/2 *", "You"))
    advance(.5)
    f:OnUpdate()
    assert(f.card.kind == "other" and f.card.localCredit and f.check.shown and f.duration < 5)
    assert(not f.partyCheck.shown and not f.badge.shown)
    packet("Rowan Moss", "1:1002:3:1:1:6641,1,6.-.-")
    advance(3)
    assert(visibleToast("Vorsha the Lasher", "2/2 *") == f)
    assert(not f.note.shown and f.note.text == "" and not f.badge.shown)
    assert(not f.card.contributors and f.card.note == "")
    assert(not f.card.localCredit and f.card.reportedComplete and f.duration == 5)
    advance(.5)
    f:OnUpdate()
    assert(f.partyCheck.shown and not f.checkGlow.shown)
    assert(f.check.shown and f.personalTag.text == "You" and f.personalLabel.text == "1/1" and not ns.byID[id].ready)
    assert(ns:PartyText(ns.byID[id], 1):find("|cFF28FF282 of 2 done|r", 1, true))
    grouped = false
    fire("GROUP_ROSTER_UPDATE")
    advance(3)
    assert(not visibleToast() and not ns.active and #queue == 0)
end

-- Rejoin with Vorsha already done locally. Opting in must not announce
-- past credit. Only the teammate's final update should produce party chat.
do
    local party = {}
    LE_PARTY_CATEGORY_INSTANCE = 2
    function IsInGroup(category) return grouped and category ~= LE_PARTY_CATEGORY_INSTANCE end
    function GetNumGroupMembers() return grouped and 2 or 0 end
    function C_ChatInfo.InChatMessagingLockdown() return false end
    function C_ChatInfo.SendChatMessage(text, channel)
        assert(channel == "PARTY" and grouped and not raid)
        party[#party + 1] = text
    end
    local link = "|cffffff00|Hquest:6641:0|h[Vorsha the Lasher]|h|r"
    modules.QuestieLink = {GetNativeQuestLinkStringById = function(id)
        assert(id == 6641)
        return link
    end}
    grouped = true
    fire("GROUP_ROSTER_UPDATE")
    packet("Rowan Moss", "1:1101:1:1:1:6641,0,3.-.-")
    advance(.5)
    assert(not ns.settings.partycomplete and not ns.settings.partyready and ns.byID[6641].finished == 1)
    -- A preview in a real party is still private and leaves all opt-ins off.
    local originalPrint = ns.Print
    for _, counts in ipairs({"off", "on"}) do
        local lines = {}
        ns.Print = function(_, text) lines[#lines + 1] = text end
        command("partycounts " .. counts)
        lines = {}
        local sentBefore = #sent
        command("chatpreview")
        assert(#lines == 6 and lines[1]:find("Only you"))
        assert(lines[5]:find("2 teammates finished 40/40 for [Troll Temper]", 1, true))
        for i = 2, #lines do
            assert(lines[i]:find(ns.ChatLogo.texture, 1, true) and lines[i]:find(ns.ChatLogo.signature, 1, true))
        end
        assert((lines[2]:find("Party 12/16", 1, true) ~= nil) == (counts == "on"))
        assert(#party == 0 and #sent == sentBefore)
        assert(not ns.settings.personalannounce and not ns.settings.partycomplete and not ns.settings.partyready)
    end
    ns.Print = originalPrint
    command("partyready on")
    advance(2)
    assert(ns.settings.partyready and not ns.settings.partycomplete and not ns.settings.personalannounce and #party == 0)
    packet("Rowan Moss", "1:1102:3:1:1:6641,1,6.-.-")
    advance(3)
    assert(party[1] == "{rt1} Questie: Everyone is ready to turn in " .. link .. "! (via Questie Together)", party[1])
    fire("QUEST_LOG_UPDATE")
    advance(3)
    command("partyready off")
    assert(not ns.settings.partyready and #party == 1)
    grouped = false
    fire("GROUP_ROSTER_UPDATE")
    advance(3)
    assert(not ns.active and #queue == 0)
end
print("Manifest, settings, UI and multiplayer session passed")
