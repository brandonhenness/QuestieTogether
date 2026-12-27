local addon, ns = ...
local Alerts = {}
ns.Alerts = Alerts
local queue, pending, nextToast = {}, {}, 0
local recentFinal, awaitingItem = {}, {}
local SUCCESS_DURATION, ITEM_WAIT = 5, 3

function Alerts:Reset()
    queue, pending, nextToast = {}, {}, 0
    recentFinal, awaitingItem = {}, {}
    if ns.HideToast then ns:HideToast(true) end
end

-- An increase must belong to the same people on the same objective. Only
-- lastPickup below can follow an item across two different report sources.
local function comparable(a, b)
    if not a or a.holders ~= b.holders or #a.players ~= #b.players then return false end
    if not b.shared and b.mine then return false end
    for i, p in ipairs(a.players) do
        local q = b.players[i]
        if p.key ~= q.key or p.status ~= q.status or p.source ~= q.source or (not p.quest) ~= (not q.quest) then return false end
    end
    return true
end

-- The last local objective can be the only reason a teammate's quest
-- appears here. Start from a visible quest, then keep that completion
-- through the batching window even if the quest leaves the local list.
local function canNotify(row, objective)
    return row.shared or not row.outOfArea or (objective and objective.complete)
end

-- Some events have no quota. Their explicit completion flag is one step,
-- distinct from a missing count or a player whose log we cannot read.
local function amount(v)
    if not v then return end
    if v.have and v.need and v.need > 0 then return v.have, v.need end
    if v.kind == "other" and v.done ~= nil and (not v.need or v.need == 0) then return v.done and 1 or 0, 1 end
end

local function gain(a, b)
    local before, need = amount(a)
    local after, target = amount(b)
    if before and after and need == target and a.kind == b.kind then return after - before end
end

-- A player without QT can go from a native 3/4 to Questie's 4/4, or
-- to a single completion row without numbers. Follow only the last
-- missing pickup on a single item quest. Everyone else must be unchanged.
local function lastPickup(prior, row, finishes)
    if not prior or not prior.mine or not prior.shared or prior.unreported > 0 or #prior.objectives ~= 1
        or not row or #row.objectives ~= 1 or #prior.players ~= #row.players then return end
    local old, new = prior.objectives[1], row.objectives[1]
    if old.kind ~= "item" or old.have + 1 ~= old.need then return end
    local index
    for i, p in ipairs(prior.players) do
        local q = row.players[i]
        if p.key ~= q.key or p.turnedIn ~= q.turnedIn then return end
        local v = old.values[p.key]
        if v and v.have < v.need then
            if i == 1 or p.source ~= "native" or p.status ~= "questie" then return end
            index = i
        elseif p.source ~= q.source or p.status ~= q.status or (not p.quest) ~= (not q.quest)
            or (v and gain(v, new.values[p.key]) ~= 0) then return end
    end
    if not index then return end
    local p = row.players[index]
    local before, after = old.values[p.key], new.values[p.key]
    if after then
        local delta = gain(before, after)
        if delta == 1 and new.complete and new.need == old.need then return row end
        if delta ~= 0 or p.source ~= "questie" then return end
    elseif p.quest and p.source ~= "membership" then return end
    if p.status ~= "questie" and p.status ~= "waiting" then return end

    local member = ns.members and ns.members[index]
    local marked = finishes and finishes[row.id]
    if not (marked and member and member.key == p.key and marked[member.guid]) then
        return false -- Wait briefly for the matching numeric report.
    end

    -- Keep the inferred total local to this notification. The tracker,
    -- party chat and turn-in rules still see the original quest reports.
    local report = {id = row.id, title = row.title, mine = true, partial = true,
        holders = prior.holders, unreported = 0, players = {}}
    for i, player in ipairs(prior.players) do report.players[i] = player end
    local item = {kind = "item", have = before.need, need = before.need, done = true}
    report.players[index] = {key = p.key, name = p.name, quest = {objectives = {item}}}
    report.objectives = {ns.Goals.Summarize(report, 1)}
    return report
end

local function collect(row, o, prior)
    local old = prior.objectives[o.index]
    if not old or old.kind ~= o.kind or old.need ~= o.need or old.incomplete or o.incomplete then return end
    local key = row.id .. "." .. o.index
    -- A delayed Questie packet can confirm a pickup already reported by
    -- the condensed WoW row. It is still only one item.
    if pending[key] and pending[key].baseline then return end
    if recentFinal[row.id] and o.kind == "item" and o.complete and #row.objectives == 1 then return end
    for _, p in ipairs(row.players) do
        local delta = gain(old.values[p.key], o.values[p.key])
        if delta and delta > 0 then
            local event = pending[key]
            if not event and #queue < 6 then
                -- A later update may promote this batch to a ready toast.
                -- Keep both baselines from before the first credit arrived.
                event = {key = key, id = row.id, index = o.index, credits = {},
                    previous = ns.Goals.DisplayCount(old), previousReady = prior.finished, at = GetTime() + 0.85}
                queue[#queue + 1], pending[key] = event, event
            end
            if event then
                event.credits[p.key] = (event.credits[p.key] or 0) + delta
            end
        end
    end
    return pending[key]
end

local function stillValid(event, previous, current, finishes)
    local a, b = previous[event.id], current[event.id]
    if event.baseline then
        event.report = lastPickup(event.baseline, b, finishes)
        return event.report
    end
    if not b or not comparable(a, b) or not canNotify(b, b.objectives[event.index]) then return false end
    if not event.index then return b.ready end
    local old, new = a.objectives[event.index], b.objectives[event.index]
    if not old or not new or new.incomplete or old.kind ~= new.kind or old.need ~= new.need then return false end
    for key in pairs(event.credits) do
        local delta = gain(old.values[key], new.values[key])
        if not delta or delta < 0 then return false end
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

function Alerts:Compare(previous, current, finishes)
    if not ns.settings.toasts then return end
    for id, expires in pairs(recentFinal) do
        local row = current[id]
        if GetTime() >= expires or not row or not comparable(previous[id], row)
            or not (row.ready or allObjectivesComplete(row)) then recentFinal[id] = nil end
    end
    for i = #queue, 1, -1 do
        local e = queue[i]
        if not stillValid(e, previous, current, finishes) then
            if e.key then pending[e.key] = nil end
            table.remove(queue, i)
        end
    end
    local waiting = {}
    for id, row in pairs(current) do
        local prior = previous[id]
        local same = comparable(prior, row)
        local gap = awaitingItem[id]
        if gap and GetTime() >= gap.expires then gap = nil end
        -- Follow the last native pickup through the batching window even
        -- when WoW supplies the full counter first and removes it a tick later.
        local item = row.objectives[1]
        local report, baseline
        if gap or not same or (item and item.kind == "item" and item.complete) then
            baseline = gap and gap.row or prior
            report = lastPickup(baseline, row, finishes)
            if report == false then
                waiting[id] = gap or {row = baseline, expires = GetTime() + ITEM_WAIT}
                -- WoW can drop the numeric row a frame before supplying
                -- its replacement. One fresh read covers a missed event.
                if not gap and C_Timer and C_Timer.After then
                    local check = waiting[id]
                    C_Timer.After(.65, function()
                        if awaitingItem[id] == check then ns:RequestRefresh() end
                    end)
                end
            end
        end
        if report then
            local event = collect(report, report.objectives[1], baseline)
            if event then event.baseline, event.report = baseline, report end
        elseif same and canNotify(prior) then
            for _, o in ipairs(row.objectives) do
                if canNotify(row, o) then collect(row, o, prior) end
            end
            if row.ready and not prior.ready and not row.partial then
                -- Promote the last credit instead of showing two completion toasts.
                local found
                for _, event in ipairs(queue) do
                    if event.id == id then found = event end
                end
                if found then
                    found.ready = true
                elseif canNotify(row) and not recentFinal[id] and #queue < 6 then
                    queue[#queue + 1] = {id = id, ready = true, previousReady = prior.finished, at = GetTime() + 0.85}
                end
            end
        end
    end
    awaitingItem = waiting
end

local function successCard(card)
    return card.kind ~= "request" and ns.Goals.CountComplete(card.have, card.need)
end

-- A kill can advance several counters at once. The largest individual
-- increase is the number of kills we can confirm from these reports.
-- Pickups, on the other hand, are separate contributions to the total.
local function describeGain(card, row, event, o)
    local names = {}
    local finished = successCard(card)
    if not finished then card.contributors = {} end
    for i, p in ipairs(row.players) do
        local credit = event.credits[p.key]
        if credit then
            if o.kind == "item" then
                card.gain = (card.gain or 0) + credit
            elseif o.kind == "monster" then
                card.gain = math.max(card.gain or 0, credit)
            end
            if not finished then
                local member = ns.members and ns.members[i]
                local unit = i == 1 and "player" or (member and member.key == p.key and member.unit)
                names[#names + 1] = p.name
                card.contributors[#names] = {name = p.name, unit = unit}
            end
        end
    end
    local me = row.players[1].key
    local have, need = amount(o.values[me])
    card.localCredit = event.credits[me] ~= nil
    if row.mine and have then
        -- For shared kills our own count can advance while the lowest
        -- party count stays put. Animate from our own previous value.
        card.personal = {have = have, need = need, previous = math.max(0, have - (event.credits[me] or 0))}
    end

    -- Plain chat has no icon badge. Keep its quantity even when the last
    -- credit is promoted to a nameless completion or turn-in notification.
    card.note = table.concat(names, ", ")
    if card.gain then card.note = card.note .. (finished and "+" or " +") .. card.gain end
    if not finished then
        card.short = #names .. (#names == 1 and " player" or " players")
        if card.localCredit then card.short = #names == 1 and "You" or "You and " .. (#names - 1) .. " more" end
    end
end

local function notification(row, event)
    local o = row.objectives[event.index]
    if event.ready and row.ready then
        local card = {id = row.id, title = row.title, kind = "ready", objective = "Ready to turn in",
            note = "", previous = event.previousReady, have = row.holders, need = row.holders,
            count = row.holders .. "/" .. row.holders}
        if o then
            -- A pickup can also make the party ready. Finish the same
            -- item bar (19/20 -> 20/20) instead of switching units to players.
            if o.kind == "item" and o.complete then
                card.previous, card.have, card.need, card.count = event.previous, o.have, o.need, o.count
            end
            describeGain(card, row, event, o)
        elseif row.mine and row.main then
            -- Readiness can arrive without a new credit. Keep a confirmed
            -- personal total, but don't flash the icon or attribute a gain.
            local have, need = amount(row.main.values[row.players[1].key])
            if ns.Goals.CountComplete(have, need) then
                card.personal = {have = have, need = need, previous = have}
            end
        end
        return card
    end
    if not o then return end
    -- Choose the displayed numbers once. Every kind of objective uses
    -- those same numbers for text, fill, success color and duration.
    local have, need = ns.Goals.DisplayCount(o)
    local finished = ns.Goals.CountComplete(have, need)
    local missing = row.holders - o.reporting
    local complete = finished and not row.partial
    local reportedComplete = finished and row.partial
    local scope
    if complete then scope = "Objective complete"
    elseif reportedComplete then
        scope = missing > 0 and (o.reporting .. " done, " .. missing .. " unknown") or "Reported complete"
    elseif missing > 0 then scope = o.reporting .. " reporting" end
    -- Peer snapshots carry counters only. Resolve labels locally with the
    -- same objective checks used by the party tooltip.
    local label = o.label
    if label == "Objective " .. o.index and ns.Adapter and ns.Adapter.ObjectiveLabels then
        label = ns.Adapter:ObjectiveLabels(row)[o.index] or label
    end
    local card = {id = row.id, index = o.index, title = row.title, kind = o.kind, objective = label,
        count = have .. "/" .. need .. (row.partial and " *" or ""), have = have, need = need,
        complete = complete, reportedComplete = reportedComplete, scope = scope,
        shortScope = reportedComplete and (o.reporting .. " done") or nil,
        previous = event.previous}
    describeGain(card, row, event, o)
    return card
end

function Alerts:Tick()
    local event, now = queue[1], GetTime()
    if not event or now < event.at or now < nextToast then return end
    table.remove(queue, 1)
    if event.key then pending[event.key] = nil end
    local row = event.report or ns.byID[event.id]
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
    if kind == "complete" then
        card = {title = "Supper at the Lodge", kind = "item", objective = "Bear Meat",
            scope = "Objective complete", complete = true, count = "18/18", previous = 17, have = 18, need = 18,
            note = "+1", gain = 1, localCredit = true, personal = {previous = 5, have = 6, need = 6}}
    elseif kind == "ready" or kind == "finish" then
        -- Same ready toast, with or without the last kill in this update.
        local finish = kind == "finish"
        card = {title = "The Runaway Flock", kind = "ready", objective = "Ready to turn in",
            count = "3/3", previous = 2, have = 3, need = 3,
            note = finish and "+1" or "", gain = finish and 1 or nil, localCredit = finish,
            personal = {previous = finish and 4 or 5, have = 5, need = 5}}
    elseif kind == "kill" then
        card = {title = "The Runaway Flock", kind = "monster", objective = "Chickens slain",
            note = "You +1", count = "3/5", previous = 3, have = 3, need = 5,
            contributors = {{name = "You", unit = "player"}}, gain = 1,
            personal = {previous = 4, have = 5, need = 5}, localCredit = true}
    else
        local mine = kind == "mine"
        local contributor = mine and {name = "You", unit = "player"} or {name = "Mira", class = "MAGE"}
        card = {title = "Supper at the Lodge", kind = "item", objective = "Bear Meat",
            note = contributor.name .. " +1", count = "12/18", previous = 11, have = 12, need = 18,
            contributors = {contributor}, gain = 1, localCredit = mine,
            personal = {previous = mine and 1 or 2, have = 2, need = 6}}
    end
    card.preview = true
    card.scope = card.scope or "Preview"
    ns:Toast(card)
end

-- Reuse two ordinary, mouse-transparent frames. A new alert can arrive
-- while the previous one is fading, particularly when someone asks to share.
local cards, mover = {}, nil
local theme, rejected, listening
local placement = {}
local moverKey = "notifications"
local fullKey = "plugin." .. addon .. "." .. moverKey
local WIDTH, HEIGHT = 398, 106
local glowTexture = "Interface\\AddOns\\" .. addon .. "\\ToastGlow.tga"
local rimTexture = "Interface\\AddOns\\" .. addon .. "\\ToastRim.tga"
local shimmerTexture = "Interface\\AddOns\\" .. addon .. "\\ToastShimmer.tga"
local GLOW_RISE, PROGRESS_PERIOD, COMPLETE_PERIOD = .28, 1.50, 1.18
local PARTY_HEIGHT, PERSONAL_HEIGHT = 12, 5
local FILL_TIME, GAIN_END, SWEEP_END = .46, .84, .90
local CHECK_COLUMN, CHECK_SIZE, CHECK_PEAK = 28, 16, 21
local CHECK_RISE, CHECK_SETTLE, CHECK_FADE = .12, .34, .40
local fallback = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16, insets = {left = 4, right = 4, top = 4, bottom = 4},
}
local gold, green, blue = {1, .80, .30}, {.44, 1, .56}, {.51, .83, 1}
local symbols = {item = "loot", monster = "slay", other = "event", request = "available", ready = "complete"}
local glyphs = {item = "objective-loot.png", monster = "objective-kill.png", other = "quest-progress.png",
    request = "ui-mail.png", ready = "quest-ready.png"}

-- Styling belongs to the DaylightUI core. The player can keep Questie's
-- tracker or disable the optional Quests module and still use this look.
local function daylightAPI()
    local api = type(DaylightUI) == "table" and DaylightUI.API
    if type(api) == "table" and api ~= rejected and api.major == 1
        and type(api.Skin) == "function" and type(api.Text) == "function" and type(api.Bar) == "function"
        and type(api.Colors) == "function" and type(api.Accent) == "function" then return api end
end

-- Only ask about friendly roster units when a toast is painted. A class
-- may be unavailable during a zone change or hidden by the client.
local function unitColor(api, unit, token)
    -- A preview has a fixed class. Never borrow a real teammate's color.
    if not token and UnitClassBase then token = UnitClassBase(unit) end
    if issecretvalue and issecretvalue(token) then return end
    if not token and UnitClass then token = select(2, UnitClass(unit)) end
    if (issecretvalue and issecretvalue(token)) or type(token) ~= "string" then return end
    if api and api.ClassColor then return api.ClassColor(token) end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return c.r, c.g, c.b end
    if GetClassColor then return GetClassColor(token) end
end

local function classColor(api, unit, token)
    if not unit and not token then return end
    local ok, r, g, b = pcall(unitColor, api, unit, token)
    if not ok or (issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b))) then return end
    if type(r) == "number" and type(g) == "number" and type(b) == "number"
        and r >= 0 and g >= 0 and b >= 0 and r <= 1 and g <= 1 and b <= 1 then return {r, g, b} end
end

local function contributorText(card, api)
    if not card.contributors then return card.note end
    local parts, compact, seen, ambiguous = {}, {}, {}
    for i, entry in ipairs(card.contributors) do
        local name = entry.name
        local first = name:match("^%S+") or name
        if seen[first] then ambiguous = true end
        seen[first] = true
        local rgb = classColor(api, entry.unit, entry.class) or (card.preview and blue)
        if rgb then
            local hue = ("|cff%02x%02x%02x"):format(math.floor(rgb[1]*255+.5),
                math.floor(rgb[2]*255+.5), math.floor(rgb[3]*255+.5))
            name, first = hue .. name .. "|r", hue .. first .. "|r"
        end
        compact[i] = first
        parts[i] = name
    end
    -- At larger font sizes, keep first names only when they stay distinct.
    return table.concat(parts, " · "), not ambiguous and table.concat(compact, ", ")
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

local function text(f, font, right)
    local label = f:CreateFontString(nil, "OVERLAY", font)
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
    local function font(label, key, size, outline)
        local face = media and profile[key] and media:Fetch("font", profile[key], true)
        face = face or label:GetFont()
        if face then label:SetFont(face, size, outline or profile.trackerFontOutline or "") end
    end
    font(f.title, "trackerFontQuest", 17)
    font(f.scope, "trackerFontObjective", 12)
    font(f.objective, "trackerFontObjective", 14)
    font(f.note, "trackerFontObjective", 13)
    font(f.partyTag, "trackerFontObjective", 14)
    font(f.personalTag, "trackerFontObjective", 13)
    font(f.count, "trackerFontObjective", 16)
    font(f.personalLabel, "trackerFontObjective", 13)
    font(f.badge, "trackerFontQuest", 15, "OUTLINE")
end

local function addHighlights(f)
    -- Keep the text column fixed beyond the badge, even while it pops.
    f.badgeRight = f.daylight and 64 or 76
    -- The solid icon and its bevel obscure the brightest part of the
    -- background light. A hollow foreground glow lights just the rim,
    -- below the gain badge. Only local credit highlights the artwork.
    local function glow(file, layer, sublevel, anchor)
        local texture = f:CreateTexture(nil, layer, nil, sublevel)
        if texture:SetTexture(file) == false then texture:SetColorTexture(0, 0, 0, 0) end
        texture:SetBlendMode("ADD")
        texture:SetPoint("CENTER", anchor or f.icon, "CENTER")
        return texture
    end
    f.halo = glow(glowTexture, "ARTWORK", -5)
    f.rimGlow = glow(rimTexture, "OVERLAY", -5)
    local rimSize = f.daylight and 62 or 80
    f.rimGlow:SetSize(rimSize, rimSize)
    f.pulse = glow(glowTexture, "OVERLAY", -4)
    local pulseSize = f.daylight and 56 or 62
    f.pulse:SetSize(pulseSize, pulseSize)
    f.pulse:Hide()

    -- Anchor the center so a check grows in place without moving the count.
    local function check(count)
        local mark = f:CreateTexture(nil, "OVERLAY")
        mark:SetTexture(Questie and Questie.icons and Questie.icons.checkmark or "Interface\\RaidFrame\\ReadyCheck-Ready")
        mark:SetPoint("CENTER", count, "LEFT", -CHECK_COLUMN / 2, 0)
        mark:Hide()
        local light = glow(glowTexture, "OVERLAY", -1, mark)
        light:SetVertexColor(unpack(green))
        light:Hide()
        return mark, light
    end
    f.partyCheck, f.partyCheckGlow = check(f.count)
    f.check, f.checkGlow = check(f.personalLabel)

    -- Keep the quantity above the icon pulse without adding an interactive frame.
    f.badgeEdge = f:CreateTexture(nil, "OVERLAY", nil, -3)
    f.badgeBack = f:CreateTexture(nil, "OVERLAY", nil, -2)
    f.badgeBack:SetPoint("CENTER", f.badgeEdge, "CENTER")
    f.badgeBack:SetColorTexture(.045, .035, .025, 1)
    f.badge:SetPoint("CENTER", f.badgeEdge, "CENTER")
    f.badge:SetTextColor(1, 1, 1)
end

-- Keep the overlays on the native StatusBar in DaylightUI, or on the
-- toast itself when the meter is a pair of Questie textures.
local function barEffects(parent, track, height, check, light)
    local function layer(order)
        local t = parent:CreateTexture(nil, "OVERLAY", nil, order)
        t:SetBlendMode("ADD")
        t:Hide()
        return t
    end
    local fx = {track = track, height = height, check = check, light = light,
        gain = layer(0), edge = layer(1), shimmer = layer(2)}
    fx.gain:SetColorTexture(1, 1, 1, 1)
    fx.edge:SetColorTexture(1, .98, .86, 1)
    fx.shimmer:SetTexture(shimmerTexture)
    return fx
end

local function clearEffects(fx)
    fx.gain:Hide()
    fx.edge:Hide()
    fx.shimmer:Hide()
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
    f.partyTag = label("body", "LEFT")
    f.personalTag = label("small", "LEFT")
    f.count = label("head", "RIGHT")
    f.personalLabel = label("body", "RIGHT")
    f.badge = label("head", "CENTER")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("CENTER", f, "TOPLEFT", 36, -HEIGHT / 2)
    addHighlights(f)
    local function bar()
        local b = api.Bar(f)
        b:EnableMouse(false)
        b:SetMinMaxValues(0, 1)
        b:SetValue(0)
        return b
    end
    f.bar, f.personalBar = bar(), bar()
    f.partyFX = barEffects(f.bar, f.bar, PARTY_HEIGHT, f.partyCheck, f.partyCheckGlow)
    f.personalFX = barEffects(f.personalBar, f.personalBar, PERSONAL_HEIGHT, f.check, f.checkGlow)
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

    local center = HEIGHT / 2
    texture(-4, 17, center - 27, 54, 54):SetColorTexture(.04, .025, .01, .96)
    f.rim = texture(-3, 18, center - 26, 52, 52)
    texture(-2, 20, center - 24, 48, 48):SetColorTexture(.067, .047, .027, 1)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("CENTER", f.rim, "CENTER")
    local bevel = texture(1, 5, center - 39, 78, 78)
    bevel:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    bevel:SetAlpha(.85)

    f.title = text(f, "GameFontNormalLarge")
    f.objective = text(f, "GameFontHighlight")
    f.note = text(f, "GameFontHighlight")
    f.scope = text(f, "GameFontHighlightSmall", true)
    f.partyTag = text(f, "GameFontHighlight")
    f.personalTag = text(f, "GameFontHighlight")
    f.count = text(f, "GameFontHighlight", true)
    f.personalLabel = text(f, "GameFontHighlight", true)
    f.badge = text(f, "GameFontNormalLarge")
    f.badge:SetJustifyH("CENTER")
    addHighlights(f)
    f.title:SetTextColor(1, .82, .10)
    f.note:SetTextColor(.91, .84, .70)

    local function meter()
        local edge = f:CreateTexture(nil, "ARTWORK", nil, -3)
        local track = f:CreateTexture(nil, "ARTWORK", nil, -2)
        local fill = f:CreateTexture(nil, "ARTWORK", nil, -1)
        track:SetColorTexture(.025, .019, .012, 1)
        fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
        return edge, track, fill
    end
    f.edge, f.track, f.fill = meter()
    f.personalEdge, f.personalTrack, f.personalFill = meter()
    f.partyFX = barEffects(f, f.track, PARTY_HEIGHT, f.partyCheck, f.partyCheckGlow)
    f.personalFX = barEffects(f, f.personalTrack, PERSONAL_HEIGHT, f.check, f.checkGlow)
    return f
end

local function stop(f)
    f:SetScript("OnUpdate", nil)
    f:Hide()
    clearEffects(f.partyFX)
    clearEffects(f.personalFX)
    f.card = nil
end

function ns:HideToast(keepEditor)
    for _, f in ipairs(cards) do stop(f) end
    -- Roster changes clear live alerts, but don't end a layout session.
    if mover and not (keepEditor and mover.editor and self.settings.enabled and self.settings.toasts) then
        mover:Hide()
    end
end

local function fill(f, value, personal)
    if f.daylight then
        f.bar:SetValue(value)
        if personal then f.personalBar:SetValue(personal) end
    else
        f.fill:SetWidth(math.max(1, value * f.barWidth))
        f.fill:SetShown(value > 0)
        if personal then
            f.personalFill:SetWidth(math.max(1, personal * f.barWidth))
            f.personalFill:SetShown(personal > 0)
        end
    end
end

local function positionBadge(f, lift)
    local y = HEIGHT / 2 + (f.daylight and 28 or 33)
    local w, h = f.badgeWidth + lift * 2, f.badgeHeight + lift
    f.badgeEdge:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", f.badgeRight, -y + lift)
    f.badgeEdge:SetSize(w, h)
    f.badgeBack:SetSize(w - 2, h - 2)
    f.badge:SetSize(w - 4, h - 2)
    if f.badge.SetTextScale then f.badge:SetTextScale(f.badgeScale * (1 + .04 * lift)) end
end

-- Already earned checks stay visible. Otherwise the moving bar will
-- reveal its own check on the frame it reaches the goal.
local function prepareCheck(fx, from, target, animate)
    fx.check:SetSize(CHECK_SIZE, CHECK_SIZE)
    fx.check:SetShown(target == 1 and (not animate or from == target))
    fx.light:Hide()
end

local function popCheck(mark, light, t)
    local size = CHECK_SIZE
    if t < CHECK_RISE then
        local p = 1 - t / CHECK_RISE
        size = CHECK_PEAK - (CHECK_PEAK - 8) * p * p
    elseif t < CHECK_SETTLE then
        local p = (t - CHECK_RISE) / (CHECK_SETTLE - CHECK_RISE)
        size = CHECK_PEAK - (CHECK_PEAK - CHECK_SIZE) * p * p * (3 - 2 * p)
    end
    mark:SetSize(size, size)
    mark:Show()
    if t < CHECK_FADE then
        local p = t / CHECK_FADE
        local diameter = 18 + 14 * (1 - (1 - p)^2)
        light:SetSize(diameter, diameter)
        light:SetAlpha(.78 * math.min(1, t / CHECK_RISE) * (1 - p * p))
        light:Show()
    else
        light:Hide()
    end
end

local function setHalo(f, strength)
    -- Only expand the back light. Keep the foreground aligned to the
    -- portrait edge and lit even at the low point of each cycle.
    local size = f.daylight and (56 + 6 * strength) or (72 + 8 * strength)
    f.halo:SetSize(size, size)
    f.halo:SetAlpha(f.daylight and (.14 + .42 * strength) or (.35 + .60 * strength))
    f.rimGlow:SetAlpha(f.daylight and (.22 + .50 * strength) or (.28 + .60 * strength))
end

-- Ease up with the badge, then pulse until the toast itself fades out.
-- Elapsed time keeps the phase stable across frame rates and repaints.
local function glowStrength(t, period, delay)
    if t < GLOW_RISE then
        local p = t / GLOW_RISE
        return p * p * (3 - 2 * p)
    end
    -- Keep the portrait bright through the final fill. Shift the entire
    -- downswing with it so a delayed completion never cuts the glow off.
    if period == COMPLETE_PERIOD then
        t = t - delay
        if t <= FILL_TIME then return 1 end
        local low = GLOW_RISE + period / 2
        if t < low then
            return .5 + .5 * math.cos(math.pi * (t - FILL_TIME) / (low - FILL_TIME))
        end
    end
    return .5 + .5 * math.cos(2 * math.pi * (t - GLOW_RISE) / period)
end

local function strip(fx, texture, x, width, alpha)
    texture:SetPoint("TOPLEFT", fx.track, "TOPLEFT", x, 0)
    texture:SetSize(width, fx.height)
    texture:SetAlpha(alpha)
    texture:Show()
end

-- Use the same fraction for the fill and the highlight. The bright lip
-- stays inside the new segment even for very small gains.
local function animateBar(fx, width, from, target, t, personal)
    if not target or from == target then return target end
    if t <= 0 then return from end
    local p = math.min(1, t / FILL_TIME)
    local value = p == 1 and target or from + (target - from) * p * p * (3 - 2 * p)
    if p == 1 and target == 1 then popCheck(fx.check, fx.light, t - FILL_TIME) end
    local start, finish = from * width, value * width
    if t < GAIN_END and finish > start then
        local fade = math.min(1, (GAIN_END - t) / (GAIN_END - FILL_TIME))
        strip(fx, fx.gain, start, finish - start, (personal and .28 or .38) * fade)
    else
        fx.gain:Hide()
    end
    if p < 1 and finish > start then
        local lip = math.min(2, finish - start)
        strip(fx, fx.edge, finish - lip, lip, .82 * math.min(1, (FILL_TIME - t) / .08))
    else
        fx.edge:Hide()
    end

    -- Crop the diagonal beam at the ends instead of squeezing it into
    -- the remaining space. Only a newly completed meter gets this pass.
    if target == 1 and t > FILL_TIME and t < SWEEP_END then
        local beam = math.min(width * .4, personal and 28 or 46)
        local left = (width + beam) * (t - FILL_TIME) / (SWEEP_END - FILL_TIME) - beam
        local x, right = math.max(0, left), math.min(width, left + beam)
        if right > x then
            fx.shimmer:SetTexCoord((x - left) / beam, 1 - (left + beam - right) / beam, 0, 1)
            strip(fx, fx.shimmer, x, right - x, personal and .44 or .76)
        end
    else
        fx.shimmer:Hide()
    end
    return value
end

local function animate(f)
    local t = GetTime() - f.start
    if t >= f.duration then stop(f) return end
    f:SetAlpha(f.still and 1 or math.min(1, f.updating and 1 or t / .16, (f.duration - t) / .48))
    if f.glowPeriod then setHalo(f, glowStrength(t, f.glowPeriod, f.partyDelay)) end
    if f.target and (not f.filled or f.effectsActive) then
        local party, personal = f.target, f.personalTarget
        if f.effectsActive then
            personal = animateBar(f.personalFX, f.barWidth, f.personalFrom, personal, t, true)
            party = animateBar(f.partyFX, f.barWidth, f.from, party, t - f.partyDelay, false)
            f.effectsActive = t < SWEEP_END + f.partyDelay
        end
        if f.filled then return end
        fill(f, party, personal)
        local p = f.still and 1 or math.min(1, t / .58)
        if f.popping then
            f.popping = t < .32
            positionBadge(f, f.popping and 3 * math.sin(math.pi * t / .32) or 0)
        end
        if f.highlight then
            local pulse = math.sin(p * math.pi)
            f.pulse:SetAlpha(.24 * pulse)
            f.pulse:SetShown(p < 1)
        end
        -- The portrait pulse can end while the second bar is still moving.
        f.filled = p == 1 and party == f.target and personal == f.personalTarget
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

local function daylightStyle(f, card, dual)
    local api = f.daylight
    local colors, accent = api.Colors(), {api.Accent()}
    local success, request = successCard(card), card.kind == "request"
    local tone = success and colors.GOOD or accent
    f.halo:SetVertexColor(unpack(tone))
    f.rimGlow:SetVertexColor(unpack(tone))
    f.pulse:SetVertexColor(unpack(tone))
    f.partyCheckGlow:SetVertexColor(unpack(colors.GOOD))
    f.checkGlow:SetVertexColor(unpack(colors.GOOD))
    f.title:SetTextColor(unpack(colors.TITLE))
    f.objective:SetTextColor(unpack((success or request) and tone or colors.TEXT))
    f.note:SetTextColor(unpack(colors.LABEL))
    f.scope:SetTextColor(unpack(success and tone or colors.LABEL))
    f.count:SetTextColor(unpack(tone))
    f.partyTag:SetTextColor(unpack(tone))
    f.badgeEdge:SetColorTexture(unpack(tone))
    f.bar:SetShown(not request)
    f.personalBar:SetShown(dual)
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
    elseif f.bar.SetStatusBarColor then
        f.bar:SetStatusBarColor(unpack(tone))
    end
    setIcon(f, card, tone)
end

local function questieStyle(f, card, dual)
    style(f)
    setIcon(f, card)
    local success, request = successCard(card), card.kind == "request"
    local accent = success and green or request and blue or gold
    f:SetBackdropBorderColor(unpack(accent))
    f.rim:SetColorTexture(unpack(accent))
    f.halo:SetVertexColor(unpack(accent))
    f.rimGlow:SetVertexColor(unpack(accent))
    f.pulse:SetVertexColor(unpack(accent))
    f.partyTag:SetTextColor(unpack(accent))
    f.count:SetTextColor(unpack(accent))
    f.badgeEdge:SetColorTexture(unpack(accent))
    f.objective:SetTextColor(unpack((success or request) and accent or {1, 1, 1}))
    f.scope:SetTextColor(unpack(success and green or {.91, .84, .70}))
    f.track:SetShown(not request)
    f.edge:SetShown(not request)
    f.personalEdge:SetShown(dual)
    f.personalTrack:SetShown(dual)
    f.personalFill:Hide()
    f.fill:Hide()
    if not request then
        f.edge:SetColorTexture(accent[1] * .5, accent[2] * .5, accent[3] * .5, 1)
        f.fill:SetVertexColor(success and .23 or 1, success and .83 or .65, success and .36 or .08)
    end
end

local function personalStyle(f, card, personal)
    f.personalTag:SetShown(personal ~= nil)
    f.personalLabel:SetShown(personal ~= nil)
    f.personalTarget, f.personalFrom, f.justDone = nil, nil, false
    f.pulse:Hide()
    f.highlight = card.localCredit and not f.still
    if not personal then return end

    local good = f.daylight and f.daylight.Colors().GOOD or green
    local done = ns.Goals.CountComplete(personal.have, personal.need)
    local tone = done and good or classColor(f.daylight, "player") or blue
    f.personalTarget = math.min(1, personal.have / personal.need)
    f.personalFrom = math.min(f.personalTarget, personal.previous / personal.need)
    f.justDone = done and f.personalFrom < 1
    if f.justDone then f.pulse:SetVertexColor(unpack(good)) end
    if f.daylight then
        local style = DaylightUI.Style
        if style and style.SetBarGradient and style.SetBarColor then
            style.SetBarGradient(f.personalBar, false)
            style.SetBarColor(f.personalBar, unpack(tone))
        elseif f.personalBar.SetStatusBarColor then
            f.personalBar:SetStatusBarColor(unpack(tone))
        end
    else
        f.personalEdge:SetColorTexture(tone[1] * .5, tone[2] * .5, tone[3] * .5, 1)
        f.personalFill:SetVertexColor(unpack(tone))
    end
    f.personalTag:SetTextColor(unpack(tone))
    f.personalLabel:SetTextColor(unpack(tone))
end

local function place(f, region, x, y, width, height)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
    region:SetSize(math.max(1, width), height)
end

local function measure(label)
    return math.ceil(label:GetUnboundedStringWidth()) + 1
end

-- Reserve the finished count's width from the first gain. Keep suffixes
-- such as the partial-data asterisk when measuring 9/10 * as 10/10 *.
local function setCount(label, text)
    local full = text:gsub("^%d+/(%d+)", "%1/%1")
    label:SetText(full)
    local width = measure(label)
    if full == text then return width end
    label:SetText(text)
    return math.max(width, measure(label))
end

-- Daylight's font scale can change while the toast is visible.
local function lineHeight(label, minimum)
    local _, size = label:GetFont()
    if (issecretvalue and issecretvalue(size)) or type(size) ~= "number" then return minimum end
    return math.max(minimum, math.ceil(size))
end

local function gainBadge(f, card)
    local visible = card.gain ~= nil and card.gain > 0
    f.badge:SetShown(visible)
    f.badgeEdge:SetShown(visible)
    f.badgeBack:SetShown(visible)
    f.popping = visible and not f.still
    if not visible then return end

    -- Reused frames may still have a wide gain or an animation in progress.
    -- Fit large totals inside the icon column even at Daylight's largest size.
    if f.badge.SetTextScale then f.badge:SetTextScale(1) end
    f.badge:SetText("+" .. card.gain)
    local natural = measure(f.badge)
    local width = math.min(natural, f.daylight and 42 or 52)
    f.badgeScale = width / natural
    f.badgeWidth, f.badgeHeight = math.max(28, width + 10), lineHeight(f.badge, 16) + 5
    positionBadge(f, 0)
end

local function header(f, card, left, room, top, titleH, detailH, noteH)
    f.title:SetText(card.title)
    f.scope:SetText(card.scope or "")
    local caption = card.scope ~= nil and card.scope ~= ""
    f.scope:SetShown(caption)
    if caption and (card.complete or not card.preview) and successCard(card) then
        local width = measure(f.scope)
        if width > 135 or measure(f.title) + width + 10 > room then
            f.scope:SetText(card.shortScope or "Complete")
        end
    end
    local w = caption and measure(f.scope) or 0
    place(f, f.title, left, top, room - (caption and w + 10 or 0), titleH)
    if caption then place(f, f.scope, left + room - w, top, w, titleH) end

    top = top + titleH
    f.objective:SetText(card.objective)
    if successCard(card) then
        f.note:SetText("")
        f.note:Hide()
        place(f, f.objective, left, top, room, detailH)
        return
    end

    -- Keep names beside the objective even if personal progress is disabled.
    f.note:Show()
    local inline = noteH == 0
    local reserve = inline and math.min(measure(f.objective), math.floor(room * .46)) + 10 or 0
    local available = room - reserve
    local note, compact = contributorText(card, f.daylight)
    f.note:SetText(note)
    if compact and measure(f.note) > available then f.note:SetText(compact) end
    if card.short and measure(f.note) > available then f.note:SetText(card.short) end
    f.note:SetJustifyH(inline and "RIGHT" or "LEFT")
    if inline then
        local credit = math.min(available, measure(f.note))
        place(f, f.objective, left, top, room - credit - 10, detailH)
        place(f, f.note, left + room - credit, top, credit, detailH)
    else
        place(f, f.objective, left, top, room, detailH)
        place(f, f.note, left, top + detailH, room, noteH)
    end
end

local function layout(f, card, dual)
    local left, right = f.badgeRight + 14, WIDTH - (f.daylight and 16 or 19)
    local room = right - left
    local titleH, detailH = lineHeight(f.title, 21), lineHeight(f.objective, 19)
    local noteH = (dual or card.contributors or successCard(card)) and 0 or lineHeight(f.note, 17)
    local rowH = lineHeight(f.count, 22)
    local rows = card.kind == "request" and 0 or dual and 2 or 1
    local gap = rows > 0 and 4 or 0
    local top = math.floor((HEIGHT - titleH - detailH - noteH - gap - rows * rowH) / 2)
    header(f, card, left, room, top, titleH, detailH, noteH)

    f.partyTag:SetText("Party")
    f.personalTag:SetText("You")
    local countW = setCount(f.count, card.count or "")
    f.partyTag:SetShown(card.count ~= nil)
    f.count:SetShown(card.count ~= nil)
    if rows == 0 then return end

    -- Both checks occupy the same column, including when neither is lit.
    local labelW = math.max(measure(f.partyTag), measure(f.personalTag))
    if dual then
        local mine = card.personal
        countW = math.max(countW, setCount(f.personalLabel, mine.have .. "/" .. mine.need))
    end
    local barX = left + labelW + 8
    -- Even an unusually large synced total must leave a visible track.
    countW = math.min(math.max(30, countW), right - barX - CHECK_COLUMN - 48)
    f.barWidth = right - countW - CHECK_COLUMN - barX
    local function row(y, tag, count, thickness, bar, edge, track, fill)
        place(f, tag, left, y, measure(tag), rowH)
        place(f, count, right - countW, y, countW, rowH)
        local barY = y + math.floor((rowH - thickness + 1) / 2)
        if bar then
            place(f, bar, barX, barY, f.barWidth, thickness)
        else
            place(f, edge, barX - 1, barY - 1, f.barWidth + 2, thickness + 2)
            place(f, track, barX, barY, f.barWidth, thickness)
            place(f, fill, barX, barY, 1, thickness)
        end
    end
    local y = top + titleH + detailH + noteH + gap
    row(y, f.partyTag, f.count, PARTY_HEIGHT, f.bar, f.edge, f.track, f.fill)
    if dual then
        row(y + rowH, f.personalTag, f.personalLabel, PERSONAL_HEIGHT, f.personalBar, f.personalEdge, f.personalTrack, f.personalFill)
    end
end

local function paint(f, card, refresh)
    local personal = card.personal
    if ns.settings.personalProgress == false then personal = nil end
    local dual = personal ~= nil
    -- A settings change can settle an active animation. Never rewind the
    -- same toast if motion or the personal row is then switched back on.
    f.still = (refresh and f.still) or (f.daylight and f.daylight.MotionOn and f.daylight.MotionOn() == false)
    if f.daylight then daylightStyle(f, card, dual) else questieStyle(f, card, dual) end
    personalStyle(f, card, personal)
    gainBadge(f, card)
    layout(f, card, dual)

    -- Reset pooled cards and static layout samples, including when the
    -- player disables DaylightUI motion while a notification is visible.
    setHalo(f, 0)
    clearEffects(f.partyFX)
    clearEffects(f.personalFX)
    f.effectsActive = false
    if not refresh or f.still then f.partyDelay = 0 end
    f.target, f.filled, f.glowPeriod = nil, false, nil
    if card.kind ~= "request" and card.need and card.need > 0 then
        f.target = math.min(1, card.have / card.need)
        f.from = card.previous and math.min(f.target, card.previous / card.need) or f.target
        if not f.still and not f.sample then
            local partyGain = f.from < f.target
            local personalGain = dual and f.personalFrom < f.personalTarget
            f.effectsActive = partyGain or personalGain
            -- Only a local gain on both visible rows is sequential. Start
            -- Party when You lands, even on a gain that doesn't earn a check.
            if not refresh and card.localCredit and personalGain and partyGain then f.partyDelay = FILL_TIME end
            f.glowPeriod = successCard(card) and COMPLETE_PERIOD or PROGRESS_PERIOD
        end
    end
    prepareCheck(f.partyFX, f.from, f.target, f.effectsActive)
    prepareCheck(f.personalFX, f.personalFrom, f.personalTarget, f.effectsActive)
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
            paint(f, f.card, true)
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

function Alerts:RefreshProgress()
    if cards[1] or mover then present(repaint) end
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

-- QT's position is shared. DaylightUI owns its separate profile placement.
function Alerts:ApplyPosition(position)
    ns.settings.toastPosition = position
    if not placement.anchor then reposition() end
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
        local note = card.note and card.note ~= "" and ("  " .. card.note) or ""
        self:Print(card.title .. "  ·  " .. card.objective .. "  " .. (card.count or "") .. status .. note)
    end
end
