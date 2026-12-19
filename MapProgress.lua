local _, ns = ...
local MapProgress = {}
ns.MapProgress = MapProgress

-- MapIconTooltip collects a cluster of native player lines, then calls
-- TooltipLayout:Render on each paint (including Shift). Only the hovered
-- icon and explicit patrol-path icons retain their objective indices. Never
-- guess an index from another pin's translated text or its position.
local hooked, visible = nil, setmetatable({}, {__mode = "k"})

local function owns(tip)
    if not tip or (tip.IsForbidden and tip:IsForbidden()) then return false end
    local icon = tip._owner
    return icon and icon.data and icon.data == tip._showData and tip.questOrder
        and tip._Rebuild and tip:GetOwner() == (tip._showOwner or icon)
end

-- A supplemental pin can have only a description in Questie's tooltip.
-- Compare the same indexed reports Questie uses, never the rendered text.
local function allies(row, o, native)
    -- A completed site can remain useful while another step still needs work.
    if o.complete then return "|cFF66EB85Objective complete|r" .. (row.partial and " *" or "") end
    if row.mine and not row.shared then
        local mine = o.values[row.players[1].key]
        if mine and mine.have then return "You  " .. mine.text end
        return "Party quest in progress"
    end
    local comms = ns:Module("QuestieComms")
    local reports = comms and comms.GetQuest and comms:GetQuest(row.id) or {}
    local kind = native.Type == "item" and "item"
        or (native.Type == "monster" or native.Type == "killcredit") and "monster" or "other"
    local details = {}
    for i = 2, #row.players do
        local p, member = row.players[i], ns.members and ns.members[i] or {}
        local obj = p.quest and not p.quest.ready and p.quest.objectives[o.index]
        local v = o.values[p.key]
        local counted = v and v.have and v.have < v.need
        local event = native.Type == "event" and p.source == "live" and obj and not obj.need and not obj.have
        if obj and obj.kind == kind and not obj.done and (counted or event) then
            local remote = reports[p.key] or reports[p.name] or reports[member.qualified]
                or (member.regional and reports[p.name .. "-"])
            local entry = remote and remote[o.index]
            if not remote or (counted and not (entry and entry.fulfilled and entry.required)) then
                details[#details + 1] = "|cFFC0C0C0" .. p.name .. "|r " .. (counted and v.text or "needs credit")
            end
        end
    end
    -- For kills the slowest player's counter already gives the party count.
    -- A combined item total still adds information when several players need it.
    local total = row.shared and o.kind == "item" and o.count and ns:PartyText(row, o.index)
    if total then details[#details + 1] = total end
    if #details > 0 then
        local partial = row.partial or (o.incomplete and native.Type ~= "event")
        return table.concat(details, "  ·  ") .. (partial and not total and " *" or "")
    end
end

local function hint(data, index, row)
    local native = data.ObjectiveData
    local o = row.objectives[index]
    local extra = native and native.QuestieTogether and native.IsPartyObjective
    if not native or native.IsSourceItem or native.IsRequiredSourceItem
        or data.Type == "available" or data.Type == "complete"
        or (native.Index and native.Index ~= index)
        or (native.questId and native.questId ~= row.id)
        or (not row.mine and not native.IsPartyObjective)
        or (row.mine and not row.shared and not row.explanation and not extra) then return end
    if not o then return extra and "Party quest in progress" or nil end
    -- The DB can describe a previous or later stage of a sequenced quest.
    if o.count then
        if native.Type == "item" and o.kind ~= "item" then return end
        if (native.Type == "monster" or native.Type == "killcredit") and o.kind ~= "monster" then return end
        local target = o.kind == "item" and o.need / (o.reporting or row.holders) or o.need
        if native.Needed and native.Needed > 0 and native.Needed ~= target then return end
    end
    -- A full subtotal can still have holders with unreadable counts.
    -- Use the tracker's highlighted fraction and keep its asterisk.
    if o.countComplete and not o.complete then return ns:PartyText(row, index) end
    if extra then return allies(row, o, native) end
    if row.shared and o.kind == "monster" and not o.complete then
        local count = "|cFFC0C0C0Party progress|r " .. o.count
        if o.inStep or (not o.laggard and o.finished == 0) then
            return count .. (row.partial and " *" or "")
        end
        local who = ns:PartyText(row, index)
        return who and count .. "  ·  " .. who or count
    end
    return ns:PartyText(row, index)
end

local function content(tip)
    if not ns.active or ns.preview or not ns.settings.enabled or not ns.settings.inline then return end
    local order = tip.questOrder
    local first = next(order)
    if not first then return end
    local cluster = next(order, first) or next(tip.manualOrder or {})
    local result, seen = {}, {}
    local function add(data)
        local id, index = data.Id, data.ObjectiveIndex
        if issecretvalue and (issecretvalue(id) or issecretvalue(index)) then return end
        if type(id) ~= "number" or type(index) ~= "number" or index < 1 or index > 32
            or not order[id] then return end
        local row = ns.byID[id]
        if not row then return end
        local key = id .. ":" .. index
        if seen[key] then return end
        local line = hint(data, index, row)
        if not line then return end
        seen[key] = true
        -- If several objectives share the same tooltip, label the extra
        -- line so a total can never be mistaken for the last native entry.
        if #row.objectives > 1 and row.objectives[index] then
            local label = row.objectives[index].label
            if data.ObjectiveData.QuestieTogether and label == "Objective " .. index then
                label = data.ObjectiveData.Description or label
            end
            line = label .. "  ·  " .. line
        end
        if cluster then line = row.title .. "  ·  " .. line end
        result[#result + 1] = line
    end
    add(tip._showData)
    for _, icon in ipairs(tip._showIcons or {}) do
        if icon.data and tip._showIconData and tip._showIconData[icon] == icon.data then add(icon.data) end
    end
    -- Completion belongs to the whole quest. Nearby pins in the cluster
    -- can share a quest ID without exposing an objective index.
    for id in pairs(order) do
        local row = ns.byID[id]
        local line = row and row.mine and ns:TurnInText(row)
        if line then
            result[#result + 1] = cluster and (row.title .. "  ·  " .. line) or line
        end
    end
    if #result > 0 then return table.concat(result, "\n") end
end

local function paint(layout, tip)
    if not owns(tip) then return end
    local text = content(tip)
    visible[tip] = text or false
    if not text then return end
    local indent = layout.CreateIndentUI and layout.CreateIndentUI(13.5) or "   "
    for line in text:gmatch("[^\n]+") do
        tip:AddLine(indent .. line, .93, .93, .93, true)
    end
end

local function refresh(host, tip, previous)
    if not owns(tip) or not tip.ShownAsMapIcon or not tip:IsShown() or not next(tip.questOrder) then
        visible[tip] = nil
        return
    end
    if (content(tip) or false) == previous then return end
    -- Let Questie revalidate pooled icons, refresh native member counts
    -- and handle its throttle. A gamepad tooltip has its own row builder.
    if tip == GameTooltip or tip._showOwner then
        local id = next(tip.questOrder)
        host.RefreshQuest(id)
    elseif tip.ClearLines and tip.Show then
        tip:ClearLines()
        tip:_Rebuild()
        tip:Show()
    end
end

function MapProgress:Refresh()
    local host = ns:Module("MapIconTooltip")
    local layout = ns:Module("TooltipLayout")
    if not (host and type(host.RefreshQuest) == "function" and layout
        and type(layout.Render) == "function" and hooksecurefunc) then return end
    if hooked ~= layout then
        if not ns.active or ns.preview or (InCombatLockdown and InCombatLockdown()) then return end
        local ok = pcall(hooksecurefunc, layout, "Render", function(owner, tip)
            local success, message = pcall(paint, owner, tip)
            if not success then MapProgress.lastError = tostring(message) end
        end)
        if not ok then return end
        hooked = layout
        if GameTooltip and GameTooltip.ShownAsMapIcon then visible[GameTooltip] = false end
    end
    for tip, previous in pairs(visible) do
        local ok, message = pcall(refresh, host, tip, previous)
        if not ok then
            visible[tip] = nil
            self.lastError = tostring(message)
        end
    end
end
