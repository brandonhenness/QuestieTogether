local addon, ns = ...
local Alerts = {}
ns.Alerts = Alerts
local queue, pending, nextToast = {}, {}, 0
local recentFinal = {}
local SUCCESS_DURATION = 5

function Alerts:Reset()
    queue, pending, nextToast = {}, {}, 0
    recentFinal = {}
    if ns.HideToast then ns:HideToast(true) end
end

-- An increase must belong to the same people on the same objective. Switching
-- sources, rejoining, and losing a participant are silent baseline changes.
local function comparable(a, b)
    if not a or not b.shared or a.holders ~= b.holders or #a.players ~= #b.players then return false end
    for i, p in ipairs(a.players) do
        local q = b.players[i]
        if p.key ~= q.key or p.status ~= q.status or p.source ~= q.source or (not p.quest) ~= (not q.quest) then return false end
    end
    return true
end

local function collect(row, o, old)
    if not old or old.kind ~= o.kind or old.need ~= o.need or old.incomplete or o.incomplete then return end
    local key = row.id .. "." .. o.index
    for _, p in ipairs(row.players) do
        local a, b = old.values[p.key], o.values[p.key]
        if a and b and a.have and b.have and b.have > a.have and a.need == b.need and a.kind == b.kind then
            local event = pending[key]
            if not event and #queue < 6 then
                event = {key = key, id = row.id, index = o.index, names = {}, credits = {},
                    previous = old.have or old.finished, at = GetTime() + 0.85}
                queue[#queue + 1], pending[key] = event, event
            end
            if event then
                if not event.credits[p.key] then event.names[#event.names + 1] = p.name end
                event.credits[p.key] = (event.credits[p.key] or 0) + b.have - a.have
            end
        end
    end
end

local function stillValid(event, previous, current)
    local a, b = previous[event.id], current[event.id]
    if not b or not comparable(a, b) then return false end
    if not event.index then return b.ready end
    local old, new = a.objectives[event.index], b.objectives[event.index]
    if not old or not new or new.incomplete or old.kind ~= new.kind or old.need ~= new.need then return false end
    for key in pairs(event.credits) do
        local before, after = old.values[key], new.values[key]
        if not before or not after or not after.have or not before.have or after.have < before.have then return false end
    end
    return true
end

-- Used only to avoid a second toast when readiness or the rest of the
-- roster arrives late. Actual turn-in readiness still comes from row.ready.
local function allObjectivesComplete(row)
    if not row.objectives[1] then return false end
    for _, o in ipairs(row.objectives) do
        if not o.complete or o.incomplete then return false end
    end
    return true
end

function Alerts:Compare(previous, current)
    if not ns.settings.toasts then return end
    for id, expires in pairs(recentFinal) do
        local row = current[id]
        if GetTime() >= expires or not row or not comparable(previous[id], row)
            or not (row.ready or allObjectivesComplete(row)) then recentFinal[id] = nil end
    end
    for i = #queue, 1, -1 do
        local e = queue[i]
        if not stillValid(e, previous, current) then
            if e.key then pending[e.key] = nil end
            table.remove(queue, i)
        end
    end
    for id, row in pairs(current) do
        local prior = previous[id]
        if comparable(prior, row) then
            for i, o in ipairs(row.objectives) do collect(row, o, prior.objectives[i]) end
            if row.ready and not prior.ready and not row.partial then
                -- Promote the last credit instead of showing two completion toasts.
                local found
                for _, event in ipairs(queue) do
                    if event.id == id then found = event end
                end
                if found then found.ready = true
                elseif not recentFinal[id] and #queue < 6 then
                    queue[#queue + 1] = {id = id, ready = true, at = GetTime() + 0.85}
                end
            end
        end
    end
end

-- Keep labels separate from numbers. The fill follows the party total for
-- drops, the lowest confirmed count for kills, and holders for other goals.
local function notification(row, event)
    if event.ready and row.ready then
        local names = {}
        for _, player in ipairs(row.players) do
            if player.quest then names[#names + 1] = player.name end
        end
        return {id = row.id, title = row.title, kind = "ready", objective = "Ready to turn in",
            note = table.concat(names, ", "), short = row.holders .. " players",
            have = row.holders, need = row.holders, count = row.holders .. "/" .. row.holders}
    end
    local o = row.objectives[event.index]
    if not o then return end
    local names = table.concat(event.names, ", ")
    local short = #event.names .. (#event.names == 1 and " player" or " players")
    if o.kind == "item" then
        local credit = 0
        for _, n in pairs(event.credits) do credit = credit + n end
        names, short = names .. " +" .. credit, short .. " +" .. credit
    elseif o.kind == "monster" and o.laggard and o.remaining then
        local gap = o.laggard .. (o.laggard == "You" and " need " or " needs ") .. o.remaining .. " more"
        names, short = names == o.laggard and gap or (names .. "  ·  " .. gap), gap
    end
    local count = o.count or (o.finished .. "/" .. o.reporting)
    if row.partial then count = count .. " *" end
    -- Match the color to the displayed fraction. Keep missing counters
    -- explicit and leave objective completion and turn-in flags untouched.
    local missing = row.holders - o.reporting
    local complete = o.complete and not o.incomplete and not row.partial
    local reportedComplete = row.partial and not o.incomplete and (o.complete or o.countComplete)
    local scope
    if complete then scope = "Objective complete"
    elseif reportedComplete then
        scope = missing > 0 and (o.reporting .. " done, " .. missing .. " unknown") or "Reported complete"
    elseif missing > 0 then scope = o.reporting .. " reporting" end
    return {id = row.id, index = o.index, title = row.title, kind = o.kind, objective = o.label,
        note = names, short = short, count = count, have = o.have or o.finished,
        complete = complete, reportedComplete = reportedComplete, scope = scope,
        shortScope = reportedComplete and (o.reporting .. " done") or nil,
        need = o.need or o.reporting, previous = event.previous}
end

local function successCard(card)
    return card.complete or card.reportedComplete or card.kind == "ready"
end

function Alerts:Tick()
    local event, now = queue[1], GetTime()
    if not event or now < event.at or now < nextToast then return end
    table.remove(queue, 1)
    if event.key then pending[event.key] = nil end
    local row = ns.byID[event.id]
    if not ns.settings.toasts or not row then return end
    local card = notification(row, event)
    if card then
        ns:Toast(card)
        if (card.complete or card.reportedComplete) and allObjectivesComplete(row) then
            recentFinal[row.id] = now + SUCCESS_DURATION
        end
        nextToast = now + 2.5
    end
end

function Alerts:Request(row, name)
    if not ns.settings.toasts then return end
    ns:Toast({id = row.id, title = row.title, kind = "request",
        objective = name .. " asked for this quest", note = "Use /qtg to offer it"})
end

-- A local test works in a real group without replacing the tracker, touching
-- the alert queue, consulting the live quest log or sending a party message.
function Alerts:Preview(kind)
    if not ns.settings.toasts then return ns:Print("Turn on notifications with /qtg toasts on.") end
    local card
    if kind == "ready" then
        card = {title = "The Runaway Flock", kind = "ready", objective = "Ready to turn in",
            note = "You, Rowan, Mira", count = "3/3", have = 3, need = 3}
    elseif kind == "kill" then
        card = {title = "The Runaway Flock", kind = "monster", objective = "Chickens slain",
            note = "Mira needs 2 more", count = "3/5", previous = 3, have = 3, need = 5}
    else
        card = {title = "Supper at the Lodge", kind = "item", objective = "Bear Meat",
            note = "Mira +1", count = "12/18", previous = 11, have = 12, need = 18}
    end
    card.preview = true
    card.note = "Preview  ·  " .. card.note
    ns:Toast(card)
end

-- Reuse two ordinary, mouse-transparent frames. A new alert can arrive
-- while the previous one is fading, particularly when someone asks to share.
local cards, mover = {}, nil
local theme, rejected, listening
local placement = {}
local moverKey = "notifications"
local fullKey = "plugin." .. addon .. "." .. moverKey
local WIDTH, HEIGHT, LEFT, RIGHT = 398, 98, 82, 19
local BAR = WIDTH - LEFT - RIGHT
local fallback = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16, insets = {left = 4, right = 4, top = 4, bottom = 4},
}
local gold, green, blue = {1, .80, .30}, {.44, 1, .56}, {.51, .83, 1}
local symbols = {item = "loot", monster = "slay", other = "event", request = "available", ready = "complete"}
local glyphs = {item = "objective-loot.png", monster = "objective-kill.png", other = "quest-progress.png",
    request = "ui-mail.png", ready = "quest-ready.png"}
local scopes = {item = "Party total", monster = "Party credit", other = "Players done", ready = "Players"}

-- Styling belongs to the DaylightUI core. The player can keep Questie's
-- tracker or disable the optional Quests module and still use this look.
local function daylightAPI()
    local api = type(DaylightUI) == "table" and DaylightUI.API
    if type(api) == "table" and api ~= rejected and api.major == 1
        and type(api.Skin) == "function" and type(api.Text) == "function" and type(api.Bar) == "function"
        and type(api.Colors) == "function" and type(api.Accent) == "function" then return api end
end

local function itemIcon(card)
    if card.kind ~= "item" or card.preview or not card.id then return end
    local db, compat = ns:Module("QuestieDB"), ns:Module("QuestieCompat")
    if not (db and db.GetQuest and compat and compat.GetItemIcon) then return end
    if compat.IsQuestSequenced and compat.IsQuestSequenced(card.id) ~= false then return end
    local q = db.GetQuest(card.id)
    local o = q and q.Id == card.id and q.ObjectiveData and q.ObjectiveData[card.index]
    if o and o.Type == "item" and not o.IsSourceItem and not o.IsRequiredSourceItem
        and type(o.Id) == "number" and o.Id > 0 then
        return compat.GetItemIcon(o.Id)
    end
end

local function setIcon(f, card, tint)
    local api = f.daylight
    if api then f.icon:SetVertexColor(1, 1, 1) end
    local ok, item = pcall(itemIcon, card)
    if ok and not (issecretvalue and issecretvalue(item)) and
        ((type(item) == "number" and item > 0) or (type(item) == "string" and item ~= "")) then
        local size = api and 40 or 46
        f.icon:SetSize(size, size)
        f.icon:SetTexCoord(.07, .93, .07, .93)
        f.icon:SetTexture(item)
    else
        local size = api and 34 or 38
        f.icon:SetSize(size, size)
        f.icon:SetTexCoord(0, 1, 0, 1)
        if api and api.Media then
            local found, file = pcall(api.Media, glyphs[card.kind])
            if found and file and f.icon:SetTexture(file) ~= false then
                f.icon:SetVertexColor(unpack(tint))
                return
            end
        end
        local icons = Questie and Questie.icons
        f.icon:SetTexture(icons and icons[symbols[card.kind]] or "Interface\\Icons\\INV_Misc_Book_09")
    end
end

local function text(f, font, y, h, right)
    local label = f:CreateFontString(nil, "OVERLAY", font)
    local point = right and "TOPRIGHT" or "TOPLEFT"
    label:SetPoint(point, f, point, right and -RIGHT or LEFT, -y)
    label:SetSize(BAR, h)
    label:SetJustifyH(right and "RIGHT" or "LEFT")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    return label
end

local function style(f)
    local profile = Questie and Questie.db and Questie.db.profile or {}
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local function font(label, key, size)
        local face = media and profile[key] and media:Fetch("font", profile[key], true)
        face = face or label:GetFont()
        if face then label:SetFont(face, size, profile.trackerFontOutline or "") end
    end
    font(f.title, "trackerFontQuest", 17)
    font(f.count, "trackerFontQuest", 19)
    font(f.scope, "trackerFontObjective", 11)
    font(f.objective, "trackerFontObjective", 14)
    font(f.note, "trackerFontObjective", 13)
end

local function daylightFrame(f, api)
    -- Skin first so the text inherits the player's window font and shadow.
    assert(api.Skin(f, {window = true}), "DaylightUI could not skin the notification")
    f.daylight = api
    local function label(size, justify)
        local fs = api.Text(f, size, justify)
        fs:SetWordWrap(false)
        fs:SetJustifyV("MIDDLE")
        return fs
    end
    f.title = label("head", "LEFT")
    f.objective = label("body", "LEFT")
    f.note = label("small", "LEFT")
    f.scope = label("small", "RIGHT")
    f.count = label("title", "RIGHT")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.bar = api.Bar(f)
    f.bar:EnableMouse(false)
    f.bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 10)
    f.bar:SetSize(WIDTH - 32, 6)
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetValue(0)
    return f
end

local function build()
    local f = CreateFrame("Frame", nil, UIParent, not theme and BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:Hide()
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false)
    f:SetClampedToScreen(true)
    if theme then return daylightFrame(f, theme) end
    f:SetBackdrop(BACKDROP_TOAST_12_12 or fallback)
    f:SetBackdropColor(.10, .08, .06, 1)

    local function texture(level, x, y, w, h)
        local t = f:CreateTexture(nil, "ARTWORK", nil, level)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
        t:SetSize(w, h)
        return t
    end
    -- Questie's Journey banner occupies only the top left of the texture.
    if Questie and Questie.icons then
        local paper = texture(-6, 5, 5, WIDTH - 10, HEIGHT - 10)
        paper:SetTexture("Interface\\AddOns\\Questie\\Icons\\Journey\\banner.png")
        paper:SetTexCoord(0, 608 / 1024, 0, 138 / 256)
        paper:SetAlpha(.60)
    end

    local glow = Questie and Questie.icons and Questie.icons.glow
    if glow then
        f.halo = texture(-5, 1, 6, 86, 86)
        f.halo:SetTexture(glow)
        f.halo:SetBlendMode("ADD")
        f.halo:SetAlpha(.55)
    end
    texture(-4, 17, 22, 54, 54):SetColorTexture(.04, .025, .01, .96)
    f.rim = texture(-3, 18, 23, 52, 52)
    texture(-2, 20, 25, 48, 48):SetColorTexture(.067, .047, .027, 1)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("CENTER", f.rim, "CENTER")
    local bevel = texture(1, 5, 10, 78, 78)
    bevel:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    bevel:SetAlpha(.85)

    f.title = text(f, "GameFontNormalLarge", 11, 22)
    f.objective = text(f, "GameFontHighlight", 34, 19)
    f.note = text(f, "GameFontHighlight", 54, 17)
    f.scope = text(f, "GameFontHighlightSmall", 34, 14, true)
    f.scope:SetTextColor(.91, .84, .70)
    f.count = text(f, "GameFontNormalLarge", 48, 23, true)
    f.title:SetTextColor(1, .82, .10)
    f.note:SetTextColor(.91, .84, .70)

    f.edge = texture(-3, LEFT - 1, 76, BAR + 2, 9)
    f.track = texture(-2, LEFT, 77, BAR, 7)
    f.track:SetColorTexture(.025, .019, .012, 1)
    f.fill = texture(-1, LEFT, 77, BAR, 7)
    f.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    if glow then
        f.spark = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.spark:SetTexture(glow)
        f.spark:SetSize(16, 18)
        f.spark:SetBlendMode("ADD")
        f.spark:SetPoint("CENTER", f.fill, "RIGHT")
    end
    return f
end

local function stop(f)
    f:SetScript("OnUpdate", nil)
    f:Hide()
    f.card = nil
end

function ns:HideToast(keepEditor)
    for _, f in ipairs(cards) do stop(f) end
    -- Roster changes clear live alerts, but don't end a layout session.
    if mover and not (keepEditor and mover.editor and self.settings.enabled and self.settings.toasts) then
        mover:Hide()
    end
end

local function fill(f, value)
    if f.daylight then
        f.bar:SetValue(value)
    else
        f.fill:SetWidth(math.max(1, value * BAR))
        f.fill:SetShown(value > 0)
        if f.spark then f.spark:SetShown(value > 0) end
    end
end

local function animate(f)
    local t = GetTime() - f.start
    if t >= f.duration then stop(f) return end
    f:SetAlpha(f.still and 1 or math.min(1, f.updating and 1 or t / .16, (f.duration - t) / .48))
    if f.target and not f.filled then
        local p = f.still and 1 or math.min(1, t / .58)
        fill(f, f.target - (f.target - f.from) * (1 - p)^3)
        f.filled = p == 1
    end
end

local function position(f, slot)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local gap = HEIGHT + 6
    local anchor = placement.anchor
    if anchor then
        -- The host owns this frame's position and scale. Follow it even
        -- during a drag, without saving its offsets into the default UI.
        local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local offset = 0
        if slot == 1 then
            local _, y = anchor:GetCenter()
            offset = y and h / scale - y < gap + HEIGHT / 2 and -gap or gap
        end
        f:SetScale(scale)
        f:ClearAllPoints()
        f:SetPoint("CENTER", anchor, "CENTER", 0, offset)
        return
    end
    local scale = math.min(1, (w - 24) / WIDTH, h / 620)
    if scale <= 0 then return end
    local pos = ns.settings.toastPosition
    local x, y = pos and pos.x or .5, pos and pos.y or .18
    -- SetPoint offsets use the toast's own scale. Keep the primary center
    -- where the player placed it, and grow down only when there is no room above.
    w, h = w / scale, h / scale
    x = math.max(WIDTH / 2, math.min(w - WIDTH / 2, x * w))
    y = math.max(HEIGHT / 2, math.min(h - HEIGHT / 2, y * h))
    if slot == 1 then y = y + (y < gap + HEIGHT / 2 and gap or -gap) end
    f:SetScale(scale)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "TOP", x - w / 2, -y)
end

local function reposition()
    local editing = mover and mover:IsShown()
    if editing and not mover.dragging then position(mover, 0) end
    for slot, f in ipairs(cards) do
        if f.card then position(f, editing and 1 or slot - 1) end
    end
end

-- Daylight's font size can vary independently of UI scale. Center each
-- column in the space above the bar and reserve its actual text heights.
local function daylightStyle(f, card)
    local api = f.daylight
    local colors, accent = api.Colors(), {api.Accent()}
    local success, request = successCard(card), card.kind == "request"
    local tone = success and colors.GOOD or accent
    f.still = api.MotionOn and api.MotionOn() == false
    f.title:SetTextColor(unpack(colors.TITLE))
    f.objective:SetTextColor(unpack((success or request) and tone or colors.TEXT))
    f.note:SetTextColor(unpack(colors.LABEL))
    f.scope:SetTextColor(unpack(success and tone or colors.LABEL))
    f.count:SetTextColor(unpack(tone))
    f.bar:SetShown(not request)
    -- Daylight's gradient supplies its own colors. Restore it when the
    -- pooled frame returns to ordinary progress.
    local style = DaylightUI.Style
    if style and style.SetBarGradient and style.SetBarColor then
        if success then
            style.SetBarGradient(f.bar, false)
            style.SetBarColor(f.bar, unpack(tone))
        elseif f.successBar then
            style.SetBarColor(f.bar, 1, 1, 1)
            style.SetBarGradient(f.bar, true)
        end
        f.successBar = success
    end
    setIcon(f, card, tone)

    local center = request and HEIGHT / 2 or (HEIGHT - 16) / 2
    f.icon:ClearAllPoints()
    f.icon:SetPoint("CENTER", f, "TOPLEFT", 36, -center)
    local function lineHeight(label, minimum)
        local _, size = label:GetFont()
        if (issecretvalue and issecretvalue(size)) or type(size) ~= "number" then return minimum end
        return math.max(minimum, math.ceil(size * 1.16))
    end
    local function place(label, right, top, height)
        local anchor = right and "TOPRIGHT" or "TOPLEFT"
        label:ClearAllPoints()
        label:SetPoint(anchor, f, anchor, right and -16 or 70, -top)
        label:SetHeight(height)
    end
    local h1, h2, h3 = lineHeight(f.title, 22), lineHeight(f.objective, 19), lineHeight(f.note, 17)
    local top = center - (h1 + h2 + h3) / 2
    place(f.title, false, top, h1)
    place(f.objective, false, top + h1, h2)
    place(f.note, false, top + h1 + h2, h3)
    local caption, amount = lineHeight(f.scope, 17), lineHeight(f.count, 23)
    top = center - (caption + amount) / 2
    place(f.scope, true, top, caption)
    place(f.count, true, top + caption, amount)
    return WIDTH - 70 - 16
end

local function questieStyle(f, card)
    style(f)
    setIcon(f, card)
    local success, request = successCard(card), card.kind == "request"
    local accent = success and green or request and blue or gold
    f:SetBackdropBorderColor(unpack(accent))
    f.rim:SetColorTexture(unpack(accent))
    if f.halo then f.halo:SetVertexColor(unpack(accent)) end
    f.count:SetTextColor(unpack(accent))
    f.objective:SetTextColor(unpack((success or request) and accent or {1, 1, 1}))
    f.scope:SetTextColor(unpack(success and green or {.91, .84, .70}))
    f.track:SetShown(not request)
    f.edge:SetShown(not request)
    f.fill:Hide()
    if f.spark then f.spark:Hide() end
    if not request then
        f.edge:SetColorTexture(.51, .39, .20, 1)
        f.fill:SetVertexColor(success and .23 or 1, success and .83 or .65, success and .36 or .08)
    end
    return BAR
end

local function paint(f, card)
    local room = f.daylight and daylightStyle(f, card) or questieStyle(f, card)
    f.title:SetText(card.title)
    f.scope:SetWidth(room)
    f.scope:SetText(card.scope or scopes[card.kind] or "")
    if (card.complete or card.reportedComplete) and f.scope:GetUnboundedStringWidth() > 135 then
        f.scope:SetText(card.shortScope or "Complete")
    end
    f.count:SetWidth(room)
    f.count:SetText(card.count or "")
    local width = math.max(f.count:GetUnboundedStringWidth(), f.scope:GetUnboundedStringWidth())
    local counter = card.count and math.min(138, math.ceil(width) + 3) or 0
    f.scope:SetWidth(math.max(1, counter))
    f.count:SetWidth(math.max(1, counter))
    local available = room - counter - (counter > 0 and 10 or 0)
    if f.daylight then f.title:SetWidth(available) end
    f.objective:SetWidth(available)
    f.objective:SetText(card.objective)
    f.note:SetWidth(available)
    f.note:SetText(card.note)
    if card.short and f.note:GetUnboundedStringWidth() > available then f.note:SetText(card.short) end

    f.target, f.filled = nil, false
    if card.kind ~= "request" then
        f.target = card.have / card.need
        f.from = card.previous and math.min(f.target, card.previous / card.need) or 0
    end
end

local function display(card)
    local f = cards[1] or build()
    local editing = mover and mover:IsShown()
    -- On turn-in readiness retire any older bars for this same quest.
    if card.kind == "ready" and card.id then
        for _, old in ipairs(cards) do
            if old.card and old.card.id == card.id and old.card.kind ~= "request" then stop(old) end
        end
    end
    local current = f.card
    if not editing and current and (current.id ~= card.id or current.kind ~= card.kind or current.index ~= card.index) then
        local spare = cards[2] or build()
        cards[2] = f
        position(f, 1)
        f = spare
    end
    cards[1] = f
    f.updating = f.card and card.id and f.card.id == card.id and f.card.kind == card.kind
        and f.card.index == card.index or false
    position(f, editing and 1 or 0)
    paint(f, card)
    f.card, f.start = card, GetTime()
    f.duration = (successCard(card) or card.kind == "request") and SUCCESS_DURATION or 3.8
    animate(f)
    f:SetScript("OnUpdate", animate)
    f:Show()
end

-- Only the persistent placement sample receives mouse input. A live gain,
-- request or expiry cannot replace the frame under the player's cursor.
local function stopDragging(f)
    if not f.dragging then return end
    f.dragging = nil
    f:StopMovingOrSizing()
end

local function savePosition(f)
    if not f.dragging then return end
    stopDragging(f)
    if InCombatLockdown() then f:Hide() return end
    local x, y = f:GetCenter()
    local px, py = UIParent:GetCenter()
    local scale = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if x and y and px and py then
        ns.settings.toastPosition = {
            x = math.min(1, math.max(0, .5 + (x * scale - px) / UIParent:GetWidth())),
            y = math.min(1, math.max(0, .5 + (py - y * scale) / UIParent:GetHeight())),
        }
        if not f.editor then ns:Print("Notification position saved.") end
    end
    if f.editor then reposition() else f:Hide() end
end

local function buildMover()
    local f = build()
    f:SetMovable(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then self:Hide() return end
        self:StartMoving()
        self.dragging = true
    end)
    f:SetScript("OnDragStop", savePosition)
    f:SetScript("OnMouseDown", function(self, button)
        if button ~= "RightButton" or self.dragging then return end
        if self.editor then Alerts:ResetPosition() else self:Hide() end
    end)
    f:SetScript("OnHide", function(self)
        stopDragging(self)
        self.editor = nil
        if cards[1] and cards[1].card then position(cards[1], 0) end
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(self) self:Hide() end)
    return f
end

local moveSample = {kind = "item", preview = true, title = "Party notifications",
    objective = "Drag to move, release to save", note = "Right-click to cancel",
    count = "12/18", have = 12, need = 18}
local editSample = {kind = "item", preview = true, title = "Questie Together",
    objective = "Drag and release to save", note = "Right-click to reset",
    count = "12/18", have = 12, need = 18}
-- The native Daylight handle supplies the label, instructions and input.
local daylightSample = {kind = "item", preview = true, title = "", objective = "", note = "",
    scope = "", have = 12, need = 18}

local function showMover(editor)
    mover = mover or buildMover()
    stopDragging(mover)
    mover.editor = editor
    mover.sample = editor == "daylight" and daylightSample or editor and editSample or moveSample
    mover:EnableMouse(editor ~= "daylight")
    position(mover, 0)
    paint(mover, mover.sample)
    fill(mover, mover.target)
    if cards[2] then stop(cards[2]) end
    if cards[1] and cards[1].card then position(cards[1], 1) end
    mover:Show()
end

-- The core updates its shells and fonts before StyleChanged. Re-measure
-- visible cards without restarting their timers or interrupting a drag.
local function repaint()
    for _, f in ipairs(cards) do
        if f.card then
            paint(f, f.card)
            animate(f)
        end
    end
    if mover and mover:IsShown() then
        paint(mover, mover.sample)
        fill(mover, mover.target)
    end
end

local function selectTheme(api)
    if theme == api then return end
    -- The two skins own different regions. Keep the same frames for ordinary
    -- style changes, but never draw Questie artwork over a Daylight shell.
    ns:HideToast()
    theme, cards, mover = api, {}, nil
    if api and api ~= listening and type(api.On) == "function" then
        local ok = pcall(api.On, "StyleChanged", function()
            if theme ~= api then return end
            local valid, err = pcall(repaint)
            if not valid then rejected, Alerts.lastError = api, tostring(err) end
        end, addon)
        if ok then listening = api end
    end
end

local function present(action, card)
    selectTheme(daylightAPI())
    local ok, err = pcall(action, card)
    if not ok and theme then
        -- If the optional skin is incompatible, retry the same notification
        -- in Questie and avoid creating more failed frames on each update.
        rejected, Alerts.lastError = theme, tostring(err)
        selectTheme(nil)
        ok, err = pcall(action, card)
    end
    if not ok then Alerts.lastError = tostring(err) end
    return ok
end

-- DaylightUI manages a permanent, empty frame. Its native handle owns drag,
-- snapping and scale. Changing skins never replaces the registered frame.
local function daylightDefault()
    local pos = ns.settings.toastPosition
    return {"CENTER", UIParent, "TOP", ((pos and pos.x or .5) - .5) * UIParent:GetWidth(),
        -(pos and pos.y or .18) * UIParent:GetHeight()}
end

local function connectDaylight()
    local api = type(DaylightUI) == "table" and DaylightUI.API
    if not (api and api.major == 1 and api.On and api.IsUnlocked) then return end
    local view = api.For and api.For(addon)
    if view and view.RegisterMover then
        local anchor = CreateFrame("Frame", nil, UIParent)
        anchor:SetSize(WIDTH, HEIGHT)
        anchor:EnableMouse(false)
        if anchor.SetDontSavePosition then anchor:SetDontSavePosition(true) end
        if view.RegisterMover(anchor, moverKey, "Questie Together notifications", daylightDefault) then
            placement.anchor, placement.view = anchor, view
            api.On("FramePlaced", function(key)
                if key == fullKey then reposition() end
            end, addon)
        else
            anchor:Hide()
        end
    end
    placement.unlocked = api.IsUnlocked()
    api.On("UnlockChanged", function()
        placement.unlocked = api.IsUnlocked()
        Alerts:RefreshPlacement()
    end, addon)
end

function Alerts:RefreshPlacement()
    local enabled = ns.settings.enabled and ns.settings.toasts
    local combat = InCombatLockdown()
    local view = placement.view
    if view and view.SuspendMover and not combat and placement.enabled ~= enabled then
        placement.enabled = enabled
        pcall(view.SuspendMover, moverKey, not enabled)
    end
    local editor
    if enabled and not combat then
        if placement.unlocked then
            editor = placement.anchor and "daylight" or "hud"
        elseif placement.hud and not placement.anchor then
            editor = "hud"
        end
    end
    if editor then
        if not mover or not mover:IsShown() or mover.editor ~= editor then present(showMover, editor) end
    elseif mover and mover.editor then
        mover:Hide()
    end
end

-- Listen for HUD Edit Mode even when Blizzard loads its manager on demand.
-- QT saves on drop, independently of Blizzard's native layout Save button.
function Alerts:SetupPlacement()
    if InCombatLockdown() then return end
    if placement.started then return self:RefreshPlacement() end
    placement.started = true
    local ok, err = pcall(connectDaylight)
    if not ok then self.lastError = tostring(err) end
    if not placement.anchor and EventRegistry and EventRegistry.RegisterCallback then
        local function edit(active)
            placement.hud = active
            Alerts:RefreshPlacement()
        end
        EventRegistry:RegisterCallback("EditMode.Enter", function() edit(true) end, self)
        EventRegistry:RegisterCallback("EditMode.Exit", function() edit(false) end, self)
        local manager = EditModeManagerFrame
        if manager and manager.IsEditModeActive then
            local valid, active = pcall(manager.IsEditModeActive, manager)
            placement.hud = valid and active
        end
    end
    self:RefreshPlacement()
end

function Alerts:Move()
    if mover and mover:IsShown() then
        if not mover.editor then mover:Hide() end
        return
    end
    if InCombatLockdown() then return ns:Print("Move notifications after combat.") end
    if not ns.settings.enabled then return ns:Print("Enable party quests with /qtg enabled on.") end
    if not ns.settings.toasts then return ns:Print("Turn on notifications with /qtg toasts on.") end
    if placement.anchor then
        local host = DaylightUI and DaylightUI.Movers
        if host and host.Unlock and pcall(host.Unlock) then return end
        return ns:Print("Use DaylightUI's Unlock Frames to move notifications.")
    end
    if not present(showMover) then ns:Print("Unable to show the notification preview. Check /qtg status.") end
end

function Alerts:ResetPosition()
    if placement.anchor and InCombatLockdown() then return ns:Print("Reset notifications after combat.") end
    ns.settings.toastPosition = nil
    if mover and not mover.editor then mover:Hide() end
    if placement.anchor then
        local host = DaylightUI and DaylightUI.Movers
        if not (host and host.Reset and pcall(host.Reset, fullKey)) then
            return ns:Print("Right-click the notification handle in DaylightUI's Unlock Frames to reset it.")
        end
    end
    reposition()
    ns:Print("Notification position reset.")
end

function ns:Toast(card)
    if not self.settings.toasts then return end
    if not present(display, card) then
        local status = (card.complete or card.reportedComplete) and ("  ·  " .. card.scope) or ""
        self:Print(card.title .. "  ·  " .. card.objective .. "  " .. (card.count or "") .. status .. "  " .. card.note)
    end
end
