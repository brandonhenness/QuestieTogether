local _, ns = ...
local Announcements = {}
ns.Announcements = Announcements

local function enabled()
    return ns.ready and ns.settings and ns.settings.enabled and ns.settings.announce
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

-- This is the last point where Questie supplies the native objective index.
-- Leave its grammar, completion trigger, deduplication and chat send intact.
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
            elseif not completed[key] and type(text) == "string" then
                completed[key] = true
                local ok, result = pcall(decorate, id, index, text, need)
                if not ok then
                    Announcements.lastError = "Could not verify party progress. Kept Questie's original message."
                elseif result then
                    Announcements.lastError = nil
                    text = result
                end
            end
        end
        return original(self, id, index, text, have, need, ...)
    end
end

local host, original, wrapper
function Announcements:Refresh()
    self.lastError = nil
    if not enabled() then
        -- A later addon may have wrapped us. Leave its method in place.
        if host and host.ObjectiveChanged == wrapper then
            host.ObjectiveChanged = original
            host, original, wrapper = nil, nil, nil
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
    end
    if not questieEnabled() then
        return "In Questie → General → Social Options, turn off Questie ShutUp!, choose Party or Both and enable Objective completed."
    end
end
