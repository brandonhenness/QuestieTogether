-- Exercise the login path in fresh addon environments. A vendor's release
-- label says nothing about the APIs it supports, even when absent entirely.
local function login(label, api, media)
    local state = {reads = 0, starts = 0, updates = 0}
    local function metadata(_, field)
        if field == "Version" then state.reads = state.reads + 1 return label end
    end
    local events, frame = {}, {}
    function frame:RegisterEvent(event) events[event] = true end
    function frame:SetScript(event, fn) self[event] = fn end
    function state.fire(event, ...)
        assert(events[event], event)
        frame:OnEvent(event, ...)
    end
    local env = setmetatable({
        CreateFrame = function() return frame end, SlashCmdList = {},
        InCombatLockdown = function() return false end,
        Questie = api and {API = api, version = label, Print = function() end},
        QuestieLoader = {_modules = {QuestieDB = {version = label, QueryQuestSingle = function(_, field)
            if field == "name" then return "A shared quest" end
        end}}},
        DaylightUI = {version = label, API = {major = 1, minor = 100, Media = media},
            RegisterPlugin = function(_, _, spec) state.plugin = spec end,
            RegisterModule = function(_, name) state.module = name end},
        GetAddOnMetadata = metadata, C_AddOns = {GetAddOnMetadata = metadata},
    }, {__index = _G})
    env._G = env
    function env.C_AddOns.LoadAddOn(folder)
        assert(folder == "QuestieTogether_DaylightUI")
        setfenv(assert(loadfile(folder .. "/Plugin.lua")), env)(folder, {})
        return true
    end
    local ns = {Alerts = {SetupPlacement = function() end}, Sync = {Start = function() return true end}}
    for _, file in ipairs({"Config", "QuestieAdapter", "Core"}) do
        setfenv(assert(loadfile(file .. ".lua")), env)("QuestieTogether", ns)
    end
    function ns:UpdateRoster() if self.ready then state.starts = state.starts + 1 end end
    function state.register() state.updates = state.updates + 1 end
    if api then api.RegisterForQuestUpdates = state.register end
    state.ns, state.env = ns, env
    state.fire("PLAYER_LOGIN")
    return state
end

for _, value in ipairs({{"12.21.0"}, {"v0.8.19.1"}, {"12.22.0.1.2"}, {"v3.1.0-hotfix.2+forever"},
        {"99.0.0"}, {"@project-version@"}, {"vendor build"}, {""}, {19}, {}}) do
    local state = login(value[1], {isReady = true}, function() error("missing artwork") end)
    assert(state.ns.ready and state.starts == 1 and state.updates == 1)
    assert(state.ns.Adapter:Title(42) == "A shared quest")
    assert(state.plugin and state.plugin.icon == nil and state.module == "QuestieTogether")
    assert(state.reads == 0, "release metadata used at startup")
end

-- A missing API at login and a failed subscription must leave the addon
-- dormant until the database is ready. No reload or successful hook needed.
local state = login(nil, nil)
assert(not state.ns.ready)
local api = {isReady = false, RegisterOnReady = function() error("registration unavailable") end,
    RegisterForQuestUpdates = state.register}
state.env.Questie = {API = api}
state.fire("ADDON_LOADED", "Questie")
state.fire("PLAYER_ENTERING_WORLD")
assert(not state.ns.ready and state.updates == 0)
api.isReady = true
state.fire("QUEST_LOG_UPDATE")
assert(state.ns.ready and state.starts == 1 and state.updates == 1)

-- A pending callback can be lost or delivered late. Recover once without
-- registering a callback on every roster/log event or trusting a stale API.
local pending, registrations = nil, 0
api = {RegisterOnReady = function(fn) pending, registrations = fn, registrations + 1 end}
state = login("dev", api)
state.fire("PLAYER_ENTERING_WORLD")
state.fire("GROUP_ROSTER_UPDATE")
assert(registrations == 1 and not state.ns.ready)
api.isReady = true
state.fire("GROUP_ROSTER_UPDATE")
pending()
state.fire("QUEST_LOG_UPDATE")
assert(state.ns.ready and state.updates == 1 and state.starts == 1)

-- Already ready at login. Do not queue another delayed callback.
state = login("dev", api)
assert(state.ns.ready and state.updates == 1 and registrations == 1)

state = login("dev", {RegisterOnReady = function(fn) pending = fn end})
state.env.Questie.API = {isReady = false, RegisterForQuestUpdates = state.register}
pending()
assert(not state.ns.ready and state.updates == 0)
state.env.Questie.API.isReady = true
state.fire("ADDON_LOADED", "QuestieDB")
assert(state.ns.ready and state.updates == 1)

-- The companion may also be loaded directly by DaylightUI's plugin list.
for _, host in ipairs({{}, {API = {major = 1}}, {API = {major = 2}, RegisterPlugin = function()
    error("incompatible plugin API")
end}}) do
    state.env.DaylightUI = host
    state.env.C_AddOns.LoadAddOn("QuestieTogether_DaylightUI")
end
print("Dependency release labels, delayed readiness and optional plugin compatibility passed")
