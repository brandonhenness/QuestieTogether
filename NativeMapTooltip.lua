local _, ns = ...
local NativeMapTooltip = {}
ns.NativeMapTooltip = NativeMapTooltip

-- Blizzard's numbered pins and OpenMap's off-zone pins build GameTooltip
-- themselves. Match the owner's identity in an active quest pin pool. A
-- questID field alone also matches log buttons, offers and unrelated addons.
local function questID(owner)
    if OpenMap and OpenMap.MapStitch and owner.questMark then
        local stitch = OpenMap.MapStitch
        local set = stitch.GetPinSet and stitch.GetPinSet("quests")
        if set and set.pins then
            for _, pin in ipairs(set.pins) do
                if pin == owner then return pin.data and pin.data.id end
            end
        end
    end
    local map = WorldMapFrame
    if not (map and map.EnumeratePinsByTemplate and map:IsShown()) then return end
    if not owner.GetQuestID and type(owner.questID) ~= "number" then return end
    for pin in map:EnumeratePinsByTemplate("QuestPinTemplate") do
        if pin == owner then
            if pin.GetQuestID then return pin:GetQuestID() end
            return pin.questID
        end
    end
end

local hooked, writing, stamp

local function paint(tip)
    local enabled = ns.active and not ns.preview and ns.settings.enabled and ns.settings.inline
    if not enabled and not stamp then return end
    if (tip.IsForbidden and tip:IsForbidden()) or tip.ShownAsMapIcon or not tip:IsShown() then return end
    local owner = tip:GetOwner()
    if (issecretvalue and issecretvalue(owner)) or not owner or (owner.IsForbidden and owner:IsForbidden()) then return end
    local id = questID(owner)
    if (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
    local row = enabled and ns.byID[id]
    local text = row and row.mine and row.hasTurnIns and ns:TurnInText(row)
    text = text and ("   " .. text) or ""

    -- Party sync may arrive while the mouse stays still. Update only the
    -- line we added, leaving the game's title and objectives intact.
    if stamp and stamp.owner == owner and stamp.id == id and stamp.index <= tip:NumLines() then
        if stamp.text == text then return end
        local field = tip.GetLeftLine and tip:GetLeftLine(stamp.index) or _G["GameTooltipTextLeft" .. stamp.index]
        if not (field and field.GetText and field.SetText) then return end
        local current = field:GetText()
        if (issecretvalue and issecretvalue(current)) or (current or "") ~= stamp.text then return end
        field:SetText(text)
        stamp.text = text
    elseif text ~= "" then
        tip:AddLine(text, .93, .93, .93, true)
        stamp = {owner = owner, id = id, index = tip:NumLines(), text = text}
    else
        return
    end
    tip:Show()
end

local function update(tip)
    if writing or tip ~= hooked then return end
    writing = true
    local ok, err = pcall(paint, tip)
    writing = false
    if not ok then NativeMapTooltip.lastError = tostring(err) end
end

function NativeMapTooltip:Refresh()
    local tip = GameTooltip
    if not (tip and tip.HookScript and hooksecurefunc) then return end
    if hooked ~= tip then
        if not ns.active or ns.preview or (InCombatLockdown and InCombatLockdown()) then return end
        tip:HookScript("OnTooltipCleared", function() stamp = nil end)
        hooksecurefunc(tip, "Show", update)
        hooked, stamp = tip, nil
    end
    update(tip)
end
