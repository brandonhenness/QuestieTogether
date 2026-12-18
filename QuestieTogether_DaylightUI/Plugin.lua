-- Give the optional settings page its own DaylightUI plugin listing.
-- Use the same owner as QT's tracker hooks and notification handle.
local addon = ...
DaylightUI:RegisterPlugin("QuestieTogether", {
    addon = addon, title = "Questie Together", short = "Together",
    needs = {1, 1}, color = "FFD24A",
    icon = DaylightUI.API.Media and DaylightUI.API.Media("quest-progress.png"),
    blurb = "Party progress, notifications and quest sharing in Questie.",
})
