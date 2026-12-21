local addon, ns = ...
local ChatLogo = {
    texture = "|TInterface\\AddOns\\" .. addon .. "\\ChatLogo.tga:0|t",
    signature = " (via Questie Together)",
}
ns.ChatLogo = ChatLogo

-- Questie's own filter can run before or after ours. Only replace the
-- opening marker, never a quest link, objective text or the chat sender.
local prefixes = {
    "{rt1} Questie: ", "{rt1} Questie : ", "{звезда} Questie: ",
    "|TInterface\\Addons\\Questie\\Icons\\questie.png:0|t ",
}
function ChatLogo:Body(message)
    if (issecretvalue and issecretvalue(message)) or type(message) ~= "string"
        or message:sub(-#self.signature) ~= self.signature then return end
    -- Questie's chat filter can already have converted the native quest
    -- link into a clickable Questie link with the sender's GUID.
    if not (message:find("|Hquest:%d+:[^|]+|h.-|h") or message:find("|Hquestie:%d+:[^|]+|h.-|h")) then return end
    for _, prefix in ipairs(prefixes) do
        if message:sub(1, #prefix) == prefix then
            return message:sub(#prefix + 1, -#self.signature - 1)
        end
    end
end

local function filter(_, _, message, author, ...)
    if not (ns.settings and ns.settings.enabled) or (issecretvalue and issecretvalue(author)) then return end
    -- Keep the original marker for Questie's own incoming mute filter.
    local profile = Questie and Questie.db and Questie.db.profile
    if not profile or profile.questieShutUp then return end
    local body = ChatLogo:Body(message)
    if body then return false, ChatLogo.texture .. " " .. body .. ChatLogo.signature, author, ... end
end

local installed = {}
local function register(add, event, retry)
    if installed[event] then return end
    local ok, err = pcall(add, event, filter)
    if ok then
        installed[event] = true
    elseif not retry and C_Timer and C_Timer.After and type(err) == "string"
        and err:find("CreateSecureFiltersArray", 1, true) then
        -- The chat frame may still be starting up. Retry just this event once.
        installed[event] = true
        C_Timer.After(.1, function()
            installed[event] = nil
            register(add, event, true)
        end)
    end
end

function ChatLogo:Initialize()
    local compat = ns:Module("QuestieCompat")
    if not compat or type(compat.AddMessageEventFilter) ~= "function" then return end
    register(compat.AddMessageEventFilter, "CHAT_MSG_PARTY")
    register(compat.AddMessageEventFilter, "CHAT_MSG_PARTY_LEADER")
end
