local addon, ns = ...
local Spoken = {}
ns.Spoken = Spoken

-- Spoken scans Blizzard's title pool. Our summary needs its own buttons,
-- without taking the ones already bound to the original zone entries.
local listening
local function refresh()
    ns.MapLog:Schedule()
end

local function available(id)
    local core, voice = _G.Spoken, _G.VoiceOver
    if not (core and voice and voice.AddonFolder == "Spoken_Quests") then return end
    if listening ~= core and core.RegisterCallback then
        listening = core
        pcall(core.RegisterCallback, core, "VOICE_PACKS_LOADED", refresh)
        pcall(core.RegisterCallback, core, "PART_SWITCHED", function(part)
            if part == "quests" then refresh() end
        end)
        pcall(core.RegisterCallback, core, "PLAY_BUTTONS_SWITCHED", function(place)
            if place == "quest-log" then refresh() end
        end)
    end
    local overlay = voice.QuestOverlayUI
    if overlay and overlay.MakePlayButton and overlay.BindPlayButton and overlay.SetPlayButtonState
        and overlay:ShowsQuestLogButtons()
        and voice.DataModules:PrepareSound({event = voice.Enums.SoundEvent.QuestAccept, questID = id}) then
        return overlay
    end
end

function Spoken:Clear(b)
    local play = b.play
    if not play then return end
    if GameTooltip and GameTooltip:GetOwner() == play then GameTooltip:Hide() end
    play:Hide()
    play:SetScript("OnClick", nil)
    play.questID, play.soundData, play.qtgSession, play.qtgTitle = nil, nil, nil, nil
end

local function current(b, id)
    if not ns.active or ns.preview or b.session ~= ns.session or b.id ~= id or InCombatLockdown() then return end
    local row = ns.byID[id]
    if row and row.mine == b.mine and not row.outOfArea then return row end
end

local function update(b, row)
    local overlay = available(row.id)
    if not overlay then return end
    local play = b.play
    if not play then
        play = overlay:MakePlayButton(b)
        if not (play and play.Hide and play.SetScript) then return end
        b.play = play
        play:SetSize(14, 14)
        if play.SetBox then pcall(play.SetBox, play, "QuestLog-icon-ticksquare", 14, 14) end
        play:SetHitRectInsets(1, 1, 1, 1)
        play:SetPoint("TOPRIGHT", b, "TOPRIGHT", -20, -6)
        play:RegisterForClicks("LeftButtonUp")
        play:SetScript("OnMouseDown", function(self, mouse)
            if mouse == "LeftButton" then self.qtgPress = self:GetScript("OnClick") end
        end)
    end
    if play.questID ~= row.id or play.qtgSession ~= ns.session or play.qtgTitle ~= row.title then
        Spoken:Clear(b)
        local id, session = row.id, ns.session
        overlay:BindPlayButton(play, id, row.title, addon .. " party quest log")
        local native = play:GetScript("OnClick")
        if not native then return end
        -- Spoken owns play, stop, replay and queue updates. Guard its
        -- handler against a resort or party change during a click.
        local function click(self, mouse, down)
            if self:GetScript("OnClick") ~= click or (mouse and mouse ~= "LeftButton") then return end
            local press = self.qtgPress
            self.qtgPress = nil
            if (press and press ~= click) or session ~= ns.session or self.questID ~= id
                or not self:IsVisible() or not current(b, id) then return end
            local ok, live = pcall(available, id)
            if ok and live == overlay then pcall(native, self, mouse, down) end
        end
        play:SetScript("OnClick", click)
        play.questID, play.qtgSession, play.qtgTitle = id, session, row.title
    end
    overlay:SetPlayButtonState(play)
    play:Show()
    return true
end

function Spoken:Update(b, row)
    if row and current(b, row.id) == row then
        local ok, shown = pcall(update, b, row)
        if ok and shown then return true end
    end
    self:Clear(b)
    return false
end
