-- Spoken's queue and quest-log controls are simulated. A click records
-- only the ID that reached the bound handler.
local combat, scheduled, calls = false, 0, {}
function InCombatLockdown() return combat end
GameTooltip = {
    GetOwner = function(self) return self.owner end,
    Hide = function(self) self.owner = nil end,
}
local mine = {id = 12, title = "My quest", mine = true}
local peer = {id = 13, title = "Mira's quest", mine = false}
local ns = {active = true, session = {}, byID = {[12] = mine, [13] = peer},
    MapLog = {Schedule = function() scheduled = scheduled + 1 end}}
assert(loadfile("Spoken.lua"))("QuestieTogether", ns)
local b = {visible = true}
local function update(row)
    b.id, b.mine, b.session = row.id, row.mine, ns.session
    return ns.Spoken:Update(b, row)
end
assert(not update(mine) and not b.play)

local callbacks, voiced, enabled = {}, {}, false
Spoken = {RegisterCallback = function(_, key, callback)
    assert(not callbacks[key], "Duplicate listener")
    callbacks[key] = callback
end}
local overlay, creates, binds = {}, 0, 0
VoiceOver = {AddonFolder = "AI_VoiceOver", QuestOverlayUI = overlay,
    Enums = {SoundEvent = {QuestAccept = 5}}, DataModules = {}}
function VoiceOver.DataModules:PrepareSound(data)
    assert(data.event == 5)
    return voiced[data.questID]
end
function overlay:ShowsQuestLogButtons() return enabled end
function overlay:MakePlayButton(parent)
    assert(parent == b)
    creates = creates + 1
    local play = {scripts = {}}
    function play:SetScript(key, fn) self.scripts[key] = fn end
    function play:GetScript(key) return self.scripts[key] end
    function play:Hide() self.shown = false end
    function play:Show() self.shown = true end
    function play:IsVisible() return self.shown and parent.visible end
    function play:RegisterForClicks(key) assert(key == "LeftButtonUp") end
    function play:SetPoint(a, p, r, x, y)
        assert(a == "TOPRIGHT" and p == b and r == a and x == -20 and y == -6)
    end
    function play:SetSize(w, h) assert(w == 14 and h == 14) end
    function play:SetBox(atlas, w, h) self.matched = atlas == "QuestLog-icon-ticksquare" and w == 14 and h == 14 end
    function play:SetHitRectInsets(l, r, t, d) assert(l == 1 and r == 1 and t == 1 and d == 1) end
    return play
end
function overlay:BindPlayButton(play, id, title, origin)
    assert(title == ns.byID[id].title and origin:find("QuestieTogether") and not play.soundData)
    binds = binds + 1
    play.questID = id
    play:SetScript("OnClick", function(self)
        calls[#calls + 1] = id
        self.soundData = {questID = id}
    end)
end
function overlay:SetPlayButtonState(play) play.stateFor = play.questID end

assert(not update(mine) and not next(callbacks))
VoiceOver.AddonFolder = "Spoken_Quests"
assert(not update(mine))
callbacks.PART_SWITCHED("gossip")
callbacks.PLAY_BUTTONS_SWITCHED("tracker")
assert(scheduled == 0)
enabled = true
callbacks.PART_SWITCHED("quests")
assert(not update(mine) and creates == 0)
voiced[12], voiced[13] = true, true
callbacks.VOICE_PACKS_LOADED()
callbacks.PLAY_BUTTONS_SWITCHED("quest-log")
assert(scheduled == 3 and update(mine) and update(mine))
local play = b.play
assert(creates == 1 and binds == 1 and play.shown and play.matched and play.stateFor == mine.id)
local old = play.scripts.OnClick
old(play, "LeftButton")
assert(#calls == 1 and calls[1] == mine.id)
GameTooltip.owner = play
play.scripts.OnMouseDown(play, "LeftButton")
assert(update(peer) and not GameTooltip.owner and creates == 1 and binds == 2)
assert(play.stateFor == peer.id and not play.soundData)
old(play, "LeftButton")
play.scripts.OnClick(play, "LeftButton")
assert(#calls == 1, "A recycled row handled a stale click")
play.scripts.OnMouseDown(play, "LeftButton")
play.scripts.OnClick(play, "LeftButton")
assert(#calls == 2 and calls[2] == peer.id)

local click = play.scripts.OnClick
combat = true
click(play, "LeftButton")
combat, b.visible = false, false
click(play, "LeftButton")
b.visible, enabled = true, false
click(play, "LeftButton")
enabled, ns.session = true, {}
click(play, "LeftButton")
assert(#calls == 2 and update(peer) and binds == 3)
ns.preview = true
assert(not update(peer) and not play.shown and not play.questID and not play.soundData)
ns.preview, voiced[13] = false, false
assert(not update(peer))
assert(update(mine))
VoiceOver.DataModules.PrepareSound = function() error("Unavailable") end
assert(not update(mine) and not play.shown and not play.scripts.OnClick)
ns.Spoken:Clear(b)
assert(#calls == 2)
print("Optional Spoken quest-log settings, voice coverage and pooled buttons passed")
