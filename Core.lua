local _, ns = ...
local frame = CreateFrame("Frame")
local ticker, rosterKey, pending, scan, started
local requests = {}
ns.members, ns.rows, ns.byID, ns.pins = {}, {}, {}, {}
ns.active, ns.preview = false, false

function ns:Print(message)
    if Questie and Questie.Print and pcall(Questie.Print, Questie, message) then return end
    print("|cFFFFD200Questie Together|r  " .. message)
end

local function sample()
    local function quest(title, kind, have, need)
        return {title = title, ready = have == need, objectives = {
            {kind = kind, have = have, need = need, done = have == need,
             label = kind == "item" and "Bear Meat" or "Chickens slain"},
        }}
    end
    local function member(key, unit, meat, kills)
        return {name = key, key = key, unit = unit, online = true, status = "live", complete = true,
            quests = {[1] = quest("Supper at the Lodge", "item", meat, 6),
                      [2] = quest("The Runaway Flock", "monster", kills, 5)}}
    end
    local me, ally, friend = member("You", "player", 6, 5), member("Rowan", "party1", 4, 5), member("Mira", "party2", 2, 3)
    me.quests[4], ally.quests[4] = {title = "The Beacon", objectives = {}}, {objectives = {}}
    friend.quests[3] = {title = "Gather Kindling", objectives = {
        {kind = "item", have = 2, need = 4, label = "Kindling"},
    }}
    return {me, ally, friend}
end

local demo = {Parents = function(_, id) return id == 4 and {3} or {} end}

-- Preview IDs deliberately stay out of QuestieDB and the player's quest log.
local function previewDetails()
    local level = UnitLevel and UnitLevel("player") or 40
    if (issecretvalue and issecretvalue(level)) or type(level) ~= "number" or level < 1 then level = 40 end
    for id, offset in ipairs({3, 0, -1, 1}) do
        ns.byID[id].previewLevel = math.max(1, level + offset)
    end
    -- The later step supplies the chain explanation in the comparison menu.
    ns.byID[4].previewHidden = not ns.PartyFocus:IsPinned(4)
end

local function updateDisplays(orderOnly)
    -- Host extensions are independent. A changed host component should not
    -- interrupt the tracker or the party sync session.
    for _, name in ipairs({"PartyPins", "BlizzardPins", "PartyFocus", "MapProgress", "NativeMapTooltip", "DaylightJournal", "MapLog", "Nameplates", "ObjectMarkers"}) do
        local component = ns[name]
        if component and (not orderOnly or name == "DaylightJournal" or name == "MapLog") then
            local ok, err = pcall(component.Refresh, component)
            if not ok then component.lastError = tostring(err) end
        end
    end
end

local function readPeers(mine)
    local cache = {}
    for i = 2, #ns.members do
        local m = ns.members[i]
        local quests, status, complete, turnedIn = ns.Sync:Get(m.key)
        if not m.online then status, quests, complete = "offline", nil, false
        elseif status == "waiting" then
            quests = ns.Adapter:Fallback(m, mine, cache)
            if quests then status = "questie" end
        elseif status == "stale" or status == "incompatible" then
            -- Use only fresh WoW counts while the peer's own log is unusable.
            quests = ns.Adapter:NativeQuests(m, mine, cache)
            if quests then status = "questie" end
        elseif status == "live" and quests then
            -- A log can report a matching count while a folded zone is
            -- still loading. WoW may already confirm a missing shared ID.
            quests = ns.Adapter:Fallback(m, mine, cache, quests, turnedIn)
        end
        m.quests, m.status, m.complete = quests, status, complete
        m.turnedIn = status == "live" and turnedIn or nil
    end
    return cache.itemFinishes
end

-- The client may finish rebuilding its log without another quest event.
-- A permanently partial log should not produce an endless refresh loop.
local retryDelays = {0.5, 1, 2}
local function scanLog(me)
    me.quests, me.complete, me.expected = ns.Adapter:LocalLog(me.quests)
    me.status = "live"
    ns.Sync:Publish(me.quests, me.complete)
    if me.complete then
        me.retries = 0
    elseif not me.retryPending and (me.retries or 0) < #retryDelays then
        me.retries = (me.retries or 0) + 1
        me.retryPending = true
        C_Timer.After(retryDelays[me.retries], function()
            me.retryPending = nil
            if ns.active and ns.members[1] == me and not me.complete then ns:RequestRefresh(true) end
        end)
    end
end

-- Keep pins across area changes. Remove only quests that left the party's
-- logs. The journals use table identity to avoid rebuilding on every update.
local function updatePins(pins)
    local kept, changed = {}, false
    for id in pairs(pins) do
        if ns.byID[id] then
            kept[id] = true
            if not ns.pins[id] then changed = true end
        end
    end
    for id in pairs(ns.pins) do
        if not kept[id] then changed = true break end
    end
    if changed then ns.pins = kept end
end

local function refresh()
    pending = false
    local pins, itemFinishes = ns.pins
    if ns.active then
        local me = ns.members[1]
        if scan or not me.quests then
            scan = false
            scanLog(me)
        end
        itemFinishes = readPeers(me.quests)
        if ns.settings.syncPin then pins = ns.Sync:ResolvePins() end
    elseif not ns.preview then return end

    local old = ns.byID
    ns.rows, ns.byID = ns.Goals.Build(ns.members, ns.preview and demo or ns.Adapter, ns.settings.priority,
        pins, ns.active and ns.PartyChains)
    if ns.active then
        for _, row in ipairs(ns.rows) do ns.Eligibility:DescribeClasses(row) end
    end
    updatePins(pins)
    ns.PartyLocation:Apply(ns.rows)
    ns.Priority:Apply(ns.rows, old)
    if ns.preview then previewDetails() end
    for id, request in pairs(requests) do
        local row = ns.byID[id]
        local player = row and row.players[request.index]
        if not player or not row.mine or player.key ~= request.key or player.status ~= "live" or
            player.quest or request.expires <= GetTime() then
            requests[id] = nil
        else
            row.requested = player.name
            row.reason = player.name .. " asked to share"
            if not row.shared then row.badge = "Requested" end
        end
    end
    if ns.active then
        ns.Alerts:Compare(old, ns.byID, itemFinishes)
        if ns.PartyCompletions then ns.PartyCompletions:Compare(ns.byID) end
    end
    updateDisplays()
    return ns.Tracker:Refresh(ns.rows)
end

function ns:RequestRefresh(localLog)
    if not self.active and not self.preview then return end
    scan = scan or localLog == true
    if pending then return end
    pending = true
    C_Timer.After(0.18, refresh)
end

function ns:PeerChanged()
    self:RequestRefresh()
end

-- A manual refresh can also reach party members running just Questie.
-- Use Questie's own group request and let its handlers update the cache.
local nextQuestieRequest = 0
function ns:Resync()
    if not self.active or not IsInGroup() or IsInRaid() then
        self:Print("Party sync is inactive.")
        return
    end
    local requested = self.Sync:Resync()
    if Questie and Questie.SendMessage and self:Module("QuestieComms") and GetTime() >= nextQuestieRequest
        and not (IsInInstance and IsInInstance()) then
        for i = 2, #self.members do
            local m = self.members[i]
            if m.online and m.status ~= "live" then
                nextQuestieRequest = GetTime() + 15
                requested = pcall(Questie.SendMessage, Questie, "QC_ID_REQUEST_FULL_QUESTLIST") or requested
                break
            end
        end
    end
    self:RequestRefresh(true)
    self:Print(requested and "Requested fresh party progress." or "Refreshing local party information.")
end

-- Requests are displayed locally. The only path from a request to a native
-- offer is the holder pressing the offer button or using the share command.
function ns:OnAsk(key, id)
    if not self.active or not self.byID[id] or not self.byID[id].mine then return end
    for i = 2, #self.members do
        local m = self.members[i]
        if m.key == key then
            requests[id] = {key = key, index = i, expires = GetTime() + 60}
            self.Alerts:Request(self.byID[id], m.name)
            self:RequestRefresh()
            return
        end
    end
end

local function reset()
    requests = {}
    ns.Sharing:Reset()
    ns.Alerts:Reset()
    if ns.PartyCompletions then ns.PartyCompletions:Reset() end
    ns.Tracker:Hide()
    ns.rows, ns.byID, ns.pins = {}, {}, {}
    ns:ClearDetails()
    updateDisplays()
end

local rosterRetryAt, gapSince, zoneCheckAt
local function tick()
    local now = GetTime()
    if rosterRetryAt and now >= rosterRetryAt then ns:UpdateRoster() return end
    if not ns.active then return end
    if zoneCheckAt and now >= zoneCheckAt then
        zoneCheckAt = nil
        ns:UpdateRoster()
        if ns.active then ns.Sync:Resync() end
        return
    end
    ns.Sync:Tick()
    ns.Sharing:Tick()
    ns.Alerts:Tick()
    if not pending and ns.PartyLocation:CourtyardChanged(now) then ns:RequestRefresh() end
    if not pending and ns.PartyCompletions then ns.PartyCompletions:Tick(now) end
    if not pending and ns.Priority:Tick(now) then
        updateDisplays(true)
        ns.Tracker:Refresh(ns.rows)
    end
    if ns.PartyPins then ns.PartyPins:Tick(now) end
    if ns.BlizzardPins then ns.BlizzardPins:Tick(now) end
    for _, request in pairs(requests) do
        if request.expires <= GetTime() then ns:RequestRefresh() break end
    end
end

function ns:UpdateRoster(event)
    if self.ready and self.MapMenus then self.MapMenus:Connect() end
    local grouped = self.ready and self.settings.enabled and IsInGroup() and not IsInRaid()
    local members = grouped and self.Adapter:Roster() or {}
    if self.preview and not IsInGroup() then return end
    if self.preview then
        self.preview = false
        rosterKey = nil
    end
    local now = GetTime()
    if grouped then
        if not ticker then ticker = C_Timer.NewTicker(0.5, tick) end
        if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" or event == "UNIT_CONNECTION" then
            -- Native party progress can lag behind the zone transition.
            zoneCheckAt = now + 1.5
        end
    else
        zoneCheckAt = nil
        if ticker then ticker:Cancel() ticker = nil end
    end
    local ids, missing, disconnected = {}, grouped and #members < 2, false
    for i, m in ipairs(members) do
        local old = self.members[i]
        if m.online and UnitGUID and not m.guid then missing = true end
        if not m.online and old and old.online and old.key == m.key and event ~= "UNIT_CONNECTION" then
            disconnected = true
        end
        ids[#ids + 1] = m.key .. "/" .. (m.guid or "?") .. (m.online and "+" or "-")
    end
    -- Zone crossings can briefly make valid party slots unreadable. Pause
    -- sharing and transport until we can compare identities. Keep the pins
    -- and snapshots only through a short gap, then retry at a lower rate.
    if missing or disconnected then
        gapSince = gapSince or now
        if now - gapSince < 2 and rosterKey and #self.members > 0 then
            if self.active then self.Sharing:Reset() end
            if self.PartyCompletions then self.PartyCompletions:Reset() end
            self.active, rosterRetryAt = false, now + 0.5
            return
        end
    end
    if missing then
        members, ids = {}, {}
        rosterRetryAt = now + (now - gapSince < 2 and 0.5 or 5)
    else
        if gapSince and grouped then self.Sync:Resync() end
        gapSince, rosterRetryAt = nil, nil
    end
    local key = table.concat(ids, ",")
    if rosterKey ~= key then
        reset()
        rosterKey = key
    elseif members[1] then
        -- The next scan can verify IDs that vanished during the transition.
        local me, old = members[1], self.members[1]
        me.quests, me.complete, me.status, me.expected = old.quests, old.complete, old.status, old.expected
    end
    self.members, self.active = members, #members > 1
    self.PartyChains:SetRoster(members)
    self.Sync:SetRoster(members)
    if self.active then self:RequestRefresh(true)
    elseif self.ObjectMarkers then self.ObjectMarkers:Refresh() end
end

function ns:Preview()
    if self.preview then
        self.preview, self.members = false, {}
        reset()
        return
    end
    if IsInGroup() then self:Print("Preview is available while solo.") return end
    reset()
    self.preview, self.members = true, sample()
    if not refresh() then self:Open() end
    if self.settings.toasts then self.Alerts:Preview() end
    self:Print("Use /qtg preview again to end the preview.")
end

function ns:Offer(id)
    if self.preview then self:Print("Sharing is disabled in preview.") return end
    local ok, message = self.Sharing:Share(id)
    if ok then requests[id] = nil self:RequestRefresh() end
    self:Print(message)
end

local function peerStatus(m)
    if m.unit == "player" then
        if not m.quests or ns.preview then return "You" end
        local found = 0
        for _ in pairs(m.quests) do found = found + 1 end
        return "You  ·  " .. found .. "/" .. (m.expected or "?") .. " quests read"
            .. (m.complete and "" or "  ·  Partial log")
    end
    if m.status == "live" then return m.complete and "QT synced" or "QT synced  ·  Partial log" end
    if m.status == "waiting" then return "No QT reply yet" end
    if m.status ~= "questie" then return m.status or "Waiting" end
    local counts = {native = 0, questie = 0, membership = 0}
    for _, quest in pairs(m.quests or {}) do
        local source = quest.source or "questie"
        counts[source] = counts[source] + 1
    end
    local parts = {"No QT sync"}
    if counts.native > 0 then parts[#parts + 1] = counts.native .. " from WoW" end
    if counts.questie > 0 then parts[#parts + 1] = counts.questie .. " from Questie" end
    if counts.membership > 0 then parts[#parts + 1] = counts.membership .. " without counts" end
    return table.concat(parts, "  ·  ")
end

-- Read versions only for local troubleshooting. A release label never
-- determines whether a tracker feature is available.
local function trackerVersions()
    local metadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if not metadata then return end
    local versions = {}
    for _, addon in ipairs({"QuestieTogether", "Questie", "ForeverQuestTint", "DaylightUI"}) do
        local ok, version = pcall(metadata, addon, "Version")
        if ok and not (issecretvalue and issecretvalue(version)) and type(version) == "string" and version ~= "" then
            versions[#versions + 1] = addon .. " " .. version
        end
    end
    if versions[1] then ns:Print(table.concat(versions, "  ·  ")) end
end

function ns:Status(id)
    if id and id > 0 and id < 100000000 and id == math.floor(id) then
        local row = self.byID[id]
        if not self.active then return self:Print("Join a party to check quest visibility.") end
        if not row then return self:Print("Quest " .. id .. " is missing from the current party data.") end
        local area = self.PartyLocation.zone
        self:Print(row.title .. " (" .. id .. ")  ·  " .. row.holders .. " on quest"
            .. (self.PartyFocus:IsPinned(id) and "  ·  Pinned" or "  ·  Not pinned")
            .. (area and ("  ·  Area " .. area) or "")
            .. (row.entranceQuest and "  ·  Dungeon entrance" or ""))
        local detail = self.Priority:Describe(row)
        if detail then self:Print(detail) end
        for _, player in ipairs(row.players) do
            self:Print(player.name .. "  ·  " .. player.state .. "  ·  " .. player.source)
        end
        if self.settings.partyPins then
            self:Print("Extra Questie markers  ·  " .. self.PartyPins:QuestStatus(row))
            self:Print(self.BlizzardPins:Status() .. (self.BlizzardPins:CanMark(row)
                and "  ·  This quest's dots can show a party badge" or "  ·  No eligible personal dots"))
        else
            self:Print("Show Extra Party Quest Icons is off.")
        end
        if not row.mine then
            if row.outOfArea then return self:Print("Outside the current party area.") end
            if row.turnedIn then return self:Print("Already turned in. Showing teammates who still have it.") end
            if self.PartyFocus:IsPeerQuest(row) then return self:Print("Held by a teammate. No personal quest slot used.") end
            return self:Print("Waiting for your quest log to finish loading.")
        end
        local reason = self.Tracker:Exclusion(row, true)
        self:Print("Party tracker  ·  " .. (reason or "Eligible"))
        return
    end
    local state = self.ready and "Questie ready" or "Waiting for Questie and QuestieDB"
    if not self.settings.enabled then state = "Disabled" end
    trackerVersions()
    self:Print(state .. "  ·  " .. self.Tracker:Status() .. "  ·  " .. #self.rows .. " quests")
    if self.active and self.settings.localPartyQuests then
        local total, here, helping = 0, 0, 0
        for _, row in ipairs(self.rows) do
            if row.mine and row.shared then
                total = total + 1
                if not row.outOfArea then here = here + 1 end
            elseif self.PartyFocus:IsPeerQuest(row) then
                helping = helping + 1
            end
        end
        self:Print(self.PartyLocation.zone and (here .. "/" .. total .. " shared quests in this area  ·  " .. helping .. " held only by teammates")
            or "Area unavailable  ·  Showing all party quests")
    end
    self:Print("QT messages  ·  " .. self.Sync:Status())
    if self.active then
        local total, outside = 0, 0
        for questID in pairs(self.pins) do
            total = total + 1
            if self.byID[questID] and self.byID[questID].outOfArea then outside = outside + 1 end
        end
        self:Print("Party pins  ·  " .. total .. " pinned"
            .. (outside > 0 and ("  ·  " .. outside .. " outside the current area") or "")
            .. "  ·  Sync Party Pins " .. (self.settings.syncPin and "on" or "off"))
    end
    if self.active and self.settings.partyPins and self.PartyPins and self.PartyPins.status then
        self:Print(self.PartyPins.status)
    end
    if self.active and self.settings.partyPins and self.BlizzardPins then
        self:Print(self.BlizzardPins:Status())
    end
    self:Print(self.settings.priority .. " first  ·  Offers " .. (self.settings.autoShare and "on" or "off") ..
        "  ·  Accept " .. (self.Sharing:QuestieAccepts() and "handled by Questie" or (self.settings.autoAccept and "on" or "off")))
    if self.active and (self.settings.autoShare or self.settings.autoAccept) and self.Exchange.status then
        self:Print("Automatic sharing  ·  " .. self.Exchange.status)
    end
    for _, name in ipairs({"PartyFocus", "PartyLocation", "Priority", "PartyPins", "BlizzardPins", "MapProgress", "NativeMapTooltip", "MapMenus", "DaylightJournal", "MapLog", "Nameplates", "ObjectMarkers", "ObjectTargeting", "Tracker", "QuestieRows", "Alerts", "Announcements", "PartyCompletions", "ChatLogo", "Config"}) do
        local component = self[name]
        if component and component.lastError then self:Print(name .. "  ·  " .. component.lastError) end
    end
    for _, m in ipairs(self.members) do
        self:Print((m.ambiguous and m.key or m.name) .. "  ·  " .. peerStatus(m))
    end
end

local function setupPlacement()
    local ok, err = pcall(ns.Alerts.SetupPlacement, ns.Alerts)
    if not ok then ns.Alerts.lastError = tostring(err) end
end

local function questieReady()
    ns.ready = true
    if ns.ChatLogo then ns.ChatLogo:Initialize() end
    if ns.Announcements then ns.Announcements:Refresh() end
    ns:UpdateRoster()
end

local function start()
    if started then return end
    started = true
    ns.Config:Initialize(QuestieTogetherAccountDB, QuestieTogetherDB)
    SLASH_QUESTIETOGETHER1, SLASH_QUESTIETOGETHER2 = "/qtg", "/questietogether"
    SlashCmdList.QUESTIETOGETHER = function(message) ns.Config:Command(message) end
    if not pcall(ns.Config.Register, ns.Config) then ns:Print("Settings unavailable. Use /qtg help.") end
    setupPlacement()
    ns.transport = ns.Sync:Start()
    if not ns.Adapter:Connect(questieReady) then
        ns:Print("Waiting for Questie. Check that Questie and QuestieDB are enabled.")
    end
end

local function onEvent(_, event, ...)
    if event == "PLAYER_LOGIN" then start() return end
    if not started then return end
    if event == "MODIFIER_STATE_CHANGED" then
        local key = ...
        if not (issecretvalue and issecretvalue(key)) and (key == "LSHIFT" or key == "RSHIFT") then
            ns:TooltipModifierChanged()
        end
        return
    end
    -- A late API or missed callback can recover on normal game events.
    -- No polling or extra quest scans while the database is loading.
    if event == "ADDON_LOADED" then
        local name = ...
        if not ns.ready and (name == "Questie" or name == "QuestieDB") then ns.Adapter:Connect(questieReady) end
        if ns.ready and ns.MapMenus and WorldMapFrame and not ns.MapMenus.map then ns.MapMenus:Connect() end
        return
    end
    if not ns.ready and (event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" or event == "QUEST_LOG_UPDATE") then
        ns.Adapter:Connect(questieReady)
        if ns.ready then return end -- questieReady already refreshed the roster.
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if ns.Config.pendingDaylight then ns.Config:Register() end
        setupPlacement()
    end
    if event == "UNIT_NAME_UPDATE" then
        local unit = ...
        if unit == "player" or (unit and unit:match("^party%d$")) then ns:UpdateRoster() end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" or event == "UNIT_CONNECTION"
        or event == "ZONE_CHANGED_NEW_AREA"
        or event == "PLAYER_REGEN_ENABLED" then
        ns:UpdateRoster(event)
    elseif ns.active then
        if event == "SUPER_TRACKING_CHANGED" then
            ns.PartyFocus:SuperChanged()
        elseif event == "CVAR_UPDATE" then
            local key = ...
            if issecretvalue and issecretvalue(key) then return end
            if type(key) == "string" and key:lower() == "questpoi" and ns.BlizzardPins then
                ns.BlizzardPins:Refresh()
            end
        elseif event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" then
            if ns.PartyCompletions then ns.PartyCompletions:Observe(...) end
        elseif event == "CHAT_MSG_ADDON" then
            local prefix = ...
            if issecretvalue and issecretvalue(prefix) then return end
            if prefix == "questie" or prefix == "QuestieV1" then ns:RequestRefresh()
            elseif prefix == ns.Sync.prefix then ns.Sync:Receive(...) end
        elseif event == "UNIT_QUEST_LOG_CHANGED" then
            local unit = ...
            ns:RequestRefresh(not (issecretvalue and issecretvalue(unit)) and unit == "player")
        elseif event == "QUEST_WATCH_LIST_CHANGED" then
            ns:RequestRefresh(true)
        elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
            ns:RequestRefresh()
        else
            if event ~= "QUEST_LOG_UPDATE" then ns.Sharing:Event(event, ...) end
            if event ~= "QUEST_DETAIL" and event ~= "QUEST_FINISHED" then ns:RequestRefresh(true) end
        end
    end
end

frame:SetScript("OnEvent", onEvent)
for _, event in ipairs({"PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION",
    "UNIT_NAME_UPDATE", "PLAYER_REGEN_ENABLED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_DETAIL",
    "QUEST_FINISHED", "UNIT_QUEST_LOG_CHANGED", "QUEST_WATCH_LIST_CHANGED", "CHAT_MSG_ADDON", "CVAR_UPDATE",
    "SUPER_TRACKING_CHANGED", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "MODIFIER_STATE_CHANGED"}) do
    frame:RegisterEvent(event)
end
