-- Questie builds a tab offscreen and discards the whole thing on error.
-- Exercise its real translation, control construction, layout and search.
local function noop() end
Questie = {db = {profile = {}}}
local engine = {tabs = {tracker = {}}, ShowFrame = noop, RefreshStates = noop}
local modules = {QuestieOptionsEngine = engine, LibQuestieDB = {}, utf8 = {lower = string.lower}}
QuestieLoader = {_modules = modules}
function QuestieLoader:CreateModule(name)
    modules[name] = {}
    return modules[name]
end
function QuestieLoader:ImportModule(name) return assert(modules[name], name) end
function IsInGroup() return false end
function strtrim(s) return s:match("^%s*(.-)%s*$") end
function wipe(t) for k in pairs(t) do t[k] = nil end end
NineSliceUtil = {ApplyLayoutByName = noop}

local widget = {}
widget.__index = widget
function CreateFrame() return setmetatable({scripts = {}, enabled = true}, widget) end
widget.CreateTexture, widget.CreateFontString = CreateFrame, CreateFrame
for name in ([[
    RegisterForClicks SetAtlas SetVertexColor SetDesaturated SetDisabledTexture GetNormalTexture
    GetCheckedTexture GetDisabledCheckedTexture SetAllPoints SetTexture SetBlendMode SetAlpha
    SetWordWrap SetJustifyH SetJustifyV SetWidth SetTextColor SetFrameLevel SetFontObject
    SetFontString SetHorizTile SetHighlightAtlas HookScript GetRegions IsMenuOpen
]]):gmatch("%S+") do widget[name] = noop end
function widget:SetScript(event, fn) self.scripts[event] = fn end
function widget:SetSize(_, h) self.height = h end
function widget:SetHeight(h) self.height = h end
function widget:GetHeight() return self.height end
function widget:SetPoint(...) self.point = {...} end
function widget:GetPoint() return unpack(self.point) end
function widget:SetText(s) self.text = s end
function widget:GetStringWidth() return #(self.text or "") * 7 end
function widget:GetStringHeight() return 14 end
function widget:GetFrameLevel() return 1 end
function widget:SetShown(on) self.shown = on end
function widget:Hide() self:SetShown(false) end
function widget:IsEnabled() return self.enabled end
function widget:SetEnabled(on) self.enabled = on end
function widget:SetChecked(on) self.checked = on end
function widget:GetChecked() return self.checked end
function widget:SetupMenu(fill) fill(self, {CreateRadio = noop}) end

dofile(QuestieModules .. "/../Localization/l10n.lua")
for _, file in ipairs({"Utils", "Controls", "Layout"}) do
    dofile(QuestieModules .. "/Options/QuestieOptions" .. file .. ".lua")
end
local ns = {RequestRefresh = noop}
assert(loadfile("Config.lua"))("QuestieTogether", ns)
ns.Config:Initialize({})
local page = engine.tabs.questieTogether:Initialize()
local layout = modules.QuestieOptionsLayout
local controls, count = {}, 0
local area = layout.Build(CreateFrame(), page.items, 585, 1, function(control)
    count = count + 1
    controls[control.itemData.title] = control
end)
local height, shown = layout.Place(area, "")
assert(height > 0 and shown == count and shown == 37)
local reset = assert(controls["Reset notification position"])
assert(reset.shown and reset.itemData.tooltip:find("18% from the top", 1, true))
local pins = assert(controls["Sync Party Pins"])
assert(pins.shown and pins.widget:GetChecked())
assert(not layout.MatchesSearch(page, "unrelated search"))
assert(layout.MatchesSearch(page, "18%"))
local _, filtered = layout.Place(area, "18%")
assert(filtered == 2 and controls["Party tools"].shown and reset.shown and not controls.Tracker.shown)
local _, restored = layout.Place(area, "")
assert(restored == count and controls.Tracker.shown and pins.shown)
local focus = assert(controls["Suggest the Next Quest"]).widget
assert(focus:GetChecked())
focus:SetChecked(false)
focus.scripts.OnClick(focus)
assert(ns.settings.focus == false)
