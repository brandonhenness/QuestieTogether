local addon, ns = ...
local PinButton = {}
ns.PinButton = PinButton

-- One child per pooled title, shared by the Questie and DaylightUI layouts.
-- Keep the binding here so a host never has to own our quest or pin state.
local buttons = {}
local texture = "Interface\\AddOns\\" .. addon .. "\\Pin.tga"

local function sharing()
    return ns.active and not ns.preview and ns.settings.syncPin and ns.transport and ns.Sync
end

local function current(button)
    if not button.id or button.session ~= ns.session or not (ns.active or ns.preview)
        or (button.IsVisible and not button:IsVisible()) then return end
    local row = ns.byID[button.id]
    if row and row.mine == button.mine and not row.outOfArea then return row end
end

local function paint(button)
    local on = button.id and ns.PartyFocus:IsPinned(button.id)
    button.icon:SetTexCoord(on and .5 or 0, on and 1 or .5, 0, 1)
    if button.icon.SetAlpha then button.icon:SetAlpha((on or button.hover) and 1 or .76) end
end

local function tooltip(button)
    local tip = GameTooltip
    if not tip or not current(button) or (Questie and Questie.db and Questie.db.profile
        and Questie.db.profile.enableTooltips == false) then return end
    local on, sync = ns.PartyFocus:IsPinned(button.id), sharing()
    tip:SetOwner(button, "ANCHOR_LEFT")
    tip:SetText(on and "Unpin party goal" or "Pin party goal", 1, .82, 0)
    if on and sync then
        local key = sync:PinOwner(button.id)
        if key then
            for i, member in ipairs(ns.members) do
                if member.key == key then
                    tip:AddLine(i == 1 and "Pinned by you" or ("Pinned by " .. member.name), 1, 1, 1)
                    break
                end
            end
        end
    end
    tip:AddLine(on and "Return this quest to its normal place." or "Keep this quest near the top of Party quests.", 1, 1, 1, true)
    tip:AddLine(sync and "Shared with teammates who sync pins." or "Only you see this pin.", .8, .8, .8, true)
    tip:Show()
end

local function leave(button)
    button.hover = nil
    if GameTooltip and GameTooltip:GetOwner() == button then GameTooltip:Hide() end
    paint(button)
end

-- This is the only local write path, including the Party progress menu.
-- Keep snapshots immutable so the journal and map can detect changes.
function ns:SetPartyPin(row, enabled)
    if not (self.active or self.preview) or not row or self.byID[row.id] ~= row
        or self.PartyFocus:IsPinned(row.id) == enabled then return end
    local pins = {}
    for id in pairs(self.pins or {}) do pins[id] = true end
    pins[row.id] = enabled or nil
    self.pins = pins
    local sync = sharing()
    if sync then sync:SetPin(row.id, enabled) end
    for _, button in pairs(buttons) do
        if button.id == row.id then
            paint(button)
            if button.hover then tooltip(button) end
        end
    end
    self:RequestRefresh()
end

local function create(host)
    local button = CreateFrame("Button", nil, host)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexture(texture)
    if button.RegisterForClicks then button:RegisterForClicks("LeftButtonUp") end
    button:SetScript("OnEnter", function(self)
        self.hover = true
        paint(self)
        tooltip(self)
    end)
    button:SetScript("OnLeave", leave)
    button:SetScript("OnHide", leave)
    -- A teammate can change the pin and reorder the list between mouse
    -- down and release. Never toggle the quest that replaced that row.
    button:SetScript("OnMouseDown", function(self, mouse)
        if mouse == "LeftButton" then
            self.press = {session = self.session, id = self.id, pinned = ns.PartyFocus:IsPinned(self.id)}
        end
    end)
    button:SetScript("OnClick", function(self, mouse)
        if mouse and mouse ~= "LeftButton" then return end
        local press = self.press
        self.press = nil
        local row = current(self)
        if not row then return end
        local pinned = ns.PartyFocus:IsPinned(row.id)
        if press and (press.session ~= self.session or press.id ~= self.id or press.pinned ~= pinned) then return end
        ns:SetPartyPin(row, not pinned)
    end)
    buttons[host] = button
    return button
end

function PinButton:Attach(host, row, anchor, point, relativePoint, x, y, size)
    local button = buttons[host] or create(host)
    button.id, button.mine, button.session = row.id, row.mine, ns.session
    button:ClearAllPoints()
    button:SetSize(size, size)
    button:SetPoint(point, anchor, relativePoint, x, y)
    paint(button)
    button:Show()
    if button.hover then tooltip(button) end
    return button
end

function PinButton:Detach(host)
    local button = buttons[host]
    if not button or not button.id then return end
    button.id, button.mine, button.session = nil, nil, nil
    button:Hide()
end
