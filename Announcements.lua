local _, ns = ...
local Announcements = {}
ns.Announcements = Announcements

-- Earlier builds only asked permission to extend a Questie line.
local function legacy()
    local s = ns.settings
    return s.announce and not s.personalannounce and s.partycounts ~= false
end

local function enabled()
    local s = ns.settings
    return ns.ready and s and s.enabled and (s.personalannounce or s.partycomplete or s.partyready or legacy())
end

local function questieEnabled()
    local profile = Questie and Questie.db and Questie.db.profile
    return profile and not profile.questieShutUp and profile.questAnnounceObjectives
        and (profile.questAnnounceChannel == "party" or profile.questAnnounceChannel == "both")
end

-- Use the tracker's item total or shared kill count. Require current WoW
-- counters for every party member, even if QT already has cached reports.
local function partyCount(id, index, required)
    local size = #ns.members
    if size < 2 or size > 5 or GetNumGroupMembers() ~= size then return end
    local counters = ns.Adapter:CurrentPartyObjectives(id, index, required)
    if not counters then return end
    local row = {holders = size, unreported = 0, players = {}}
    for i, m in ipairs(ns.members) do
        local guid = UnitGUID(m.unit)
        if (issecretvalue and issecretvalue(guid)) or not guid or guid ~= m.guid
            or not m.online or not UnitIsConnected(m.unit) then return end
        local list = counters[guid]
        if not list or (i == 1 and list[index].have ~= required) then return end
        counters[guid] = nil -- A second slot with the same GUID is ambiguous.
        row.players[i] = {key = m.key, name = m.name, quest = {objectives = list}}
    end
    return ns.Goals.Summarize(row, index).count
end

local function decorate(id, index, text, need)
    if not ns.active or ns.preview or not questieEnabled() or not IsInGroup() or IsInRaid()
        or IsInGroup(LE_PARTY_CATEGORY_INSTANCE) or (UnitInBattleground and UnitInBattleground("player"))
        or C_ChatInfo.InChatMessagingLockdown() then return end
    local count = partyCount(id, index, need)
    if not count then return end
    local extended = text .. " (Party " .. count .. " via Questie Together)"
    -- Leave room for Questie's longest localized marker and the complete
    -- quest link. Never truncate UTF-8 or change the link to fit the note.
    local link = ns:Module("QuestieLink").GetNativeQuestLinkStringById(id)
    local l10n = ns:Module("l10n")
    if type(link) == "string" and #l10n("%s for %s!", extended, link) + 24 <= 255 then
        return extended
    end
end

-- Questie replaces this prefix locally. Its filter never sees a custom
-- texture path on the wire. Our own filter recognizes only our signature.
local function marker()
    local locale = GetLocale and GetLocale()
    if locale == "ruRU" then return "{звезда} Questie: " end
    if locale == "frFR" then return "{rt1} Questie : " end
    return "{rt1} Questie: "
end

local function formatLine(link, label, count, preview, remaining)
    local prefix = preview and (ns.ChatLogo.texture .. " ") or marker()
    local suffix = ns.ChatLogo.signature
    local line
    if not label then
        line = (remaining and "All remaining players are" or "Everyone is") .. " ready to turn in " .. link
    else
        line = label .. (count and (" · Party " .. count) or "") .. " for " .. link
    end
    local message = prefix .. line .. "!" .. suffix
    if preview or #message <= 255 then return message end
    if count then return formatLine(link, label) end
end

function Announcements:Message(id, label, index, need, remaining)
    local links = ns:Module("QuestieLink")
    if not links then return end
    local link = links.GetNativeQuestLinkStringById(id)
    if (issecretvalue and issecretvalue(link)) or type(link) ~= "string" or link:find("%c")
        or not link:find("|Hquest:" .. id .. ":", 1, true) then return end
    if label and (label == "" or label:find("[|%c]")) then return end
    local count
    if index and ns.settings.partycounts ~= false then
        local ok, verified = pcall(partyCount, id, index, need)
        if ok then count = verified end
    end
    return formatLine(link, label, count, false, remaining)
end

function Announcements:Preview()
    local count = ns.settings.partycounts and "12/16" or nil
    ns:Print("Party chat preview · Only you can see these examples.")
    ns:Print(formatLine("[It Takes Guts]", "Rotflesh Mushroom: 8/8", count, true))
    ns:Print(formatLine("[Pacify the Centaur]", "Everyone finished 10/10 Galak Wrangler slain", nil, true))
    ns:Print(formatLine("[It Takes Guts]", "Party caught up! 8/8 Rotflesh Mushroom", nil, true))
    ns:Print(formatLine("[Troll Temper]", "2 teammates finished 40/40", nil, true))
    ns:Print(formatLine("[Pacify the Centaur]", nil, nil, true))
end

-- Questie supplies the slot here, then calls AnnounceObjectiveToChannel
-- only for an actual completion, after resolving localized grammar. Keep
-- this context only for that synchronous call, even with nested scans.
local context
local function restore(previous, ok, ...)
    context = previous
    if not ok then error((...), 0) end
    return ...
end

local function wrap(original)
    local completed = {}
    return function(self, id, index, text, have, need, ...)
        if enabled() and not (issecretvalue and (issecretvalue(id) or issecretvalue(index)
            or issecretvalue(text) or issecretvalue(have) or issecretvalue(need)))
            and type(id) == "number" and type(index) == "number" and type(need) == "number" and need > 0 then
            -- Questie revisits completed slots whenever it scans the quest.
            local key = id .. ":" .. index
            if have ~= need then
                completed[key] = nil
            elseif type(text) == "string" then
                if legacy() and not completed[key] then
                    completed[key] = true
                    local ok, result = pcall(decorate, id, index, text, need)
                    if not ok then
                        Announcements.lastError = "Could not verify party progress. Kept Questie's original message."
                    elseif result then
                        Announcements.lastError = nil
                        text = result
                    end
                end
                local previous = context
                context = {id = id, index = index, need = need}
                return restore(previous, pcall(original, self, id, index, text, have, need, ...))
            end
        end
        return original(self, id, index, text, have, need, ...)
    end
end

local function echo(id, label)
    local p = Questie.db.profile
    if p.questAnnounceLocally and p.questAnnounceObjectives and not p.questieShutUp then
        local link = ns:Module("QuestieLink"):GetQuestHyperLink(id)
        Questie:Print(ns:Module("l10n")("%s for %s!", label, link or "no quest name"))
    end
end

-- Only take ownership of Questie's single objective line in PARTY.
-- Never change its profile, intercept general chat or touch other notices.
local function route(original)
    return function(self, id, label, ...)
        local slot = context
        if enabled() and slot and ns.PartyCompletions and
            not (issecretvalue and (issecretvalue(id) or issecretvalue(label))) and id == slot.id
            and type(label) == "string" and not slot.handled then
            slot.handled = true
            local fallback
            if not ns.settings.personalannounce and questieEnabled() then
                -- A shared completion may supersede Questie's normal line.
                -- Recheck its own permissions when the short wait ends.
                fallback = function(covered)
                    if covered then pcall(echo, id, label)
                    elseif questieEnabled() then original(self, id, label) end
                end
            end
            local ok, queued = pcall(ns.PartyCompletions.QueuePersonal, ns.PartyCompletions,
                id, slot.index, slot.need, label, fallback)
            if ok and queued then
                if not fallback then pcall(echo, id, label) end
                return
            end
        end
        return original(self, id, label, ...)
    end
end

local host, original, wrapper, channel, routed
function Announcements:Refresh()
    self.lastError = nil
    if not enabled() then
        -- A later addon may have wrapped us. Leave its method in place.
        if host and host.ObjectiveChanged == wrapper and (not routed or host.AnnounceObjectiveToChannel == routed) then
            host.ObjectiveChanged = original
            if routed then host.AnnounceObjectiveToChannel = channel end
            host, original, wrapper, channel, routed = nil, nil, nil, nil, nil
        end
        return
    end
    local module = ns:Module("QuestieAnnounce")
    if not module or type(module.ObjectiveChanged) ~= "function" then
        self.lastError = "Questie's objective announcements are unavailable."
        return self.lastError
    elseif module ~= host then
        host, original = module, module.ObjectiveChanged
        wrapper = wrap(original)
        module.ObjectiveChanged = wrapper
        channel = module.AnnounceObjectiveToChannel
        routed = type(channel) == "function" and route(channel) or nil
        if routed then module.AnnounceObjectiveToChannel = routed end
    end
    if ns.settings.personalannounce and not routed then
        self.lastError = "Questie's objective completion trigger is unavailable."
        return self.lastError
    end
    if legacy() and not questieEnabled() then
        return "In Questie → General → Social Options, turn off Questie ShutUp!, choose Party or Both and enable Objective completed."
    end
end

function Announcements:Status()
    local s = ns.settings
    local mode = s.personalannounce and "On" or "Off"
    if legacy() then
        mode = "Questie counts only. Use /qtg announce on for independent messages or /qtg announce off to disable."
    end
    if not s.enabled then mode = "QT is disabled."
    elseif self.lastError then mode = self.lastError end
    return "Personal objective announcements · " .. mode .. " · Party progress " .. (s.partycounts and "on" or "off")
end
