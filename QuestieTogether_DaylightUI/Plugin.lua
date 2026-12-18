-- Give the optional settings page its own DaylightUI plugin listing.
-- Use the same owner as QT's tracker hooks and notification handle.
local addon = ...
local dui = DaylightUI
local api = type(dui) == "table" and dui.API
if type(api) ~= "table" or api.major ~= 1 or type(dui.RegisterPlugin) ~= "function" then return end

-- An optional icon can disappear independently of the settings API.
local icon
if type(api.Media) == "function" then
    local ok, value = pcall(api.Media, "quest-progress.png")
    if ok then icon = value end
end
dui:RegisterPlugin("QuestieTogether", {
    addon = addon, title = "Questie Together", short = "Together",
    needs = {1, 1}, color = "FFD24A",
    icon = icon,
    blurb = "Party progress, notifications and quest sharing in Questie.",
})
