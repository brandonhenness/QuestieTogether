## Questie Together 0.1.0-beta.13

**Completed party counts now turn green even when some players’ progress is unavailable.** This applies to item pickups and kills on the Questie and DaylightUI trackers, notifications and map tooltips.

For example, when three players each collect ten Serpentbloom, the last pickup turns `29/30 *` into a green `30/30 *`. If two other quest holders have unreadable counts, the notification says **3 done, 2 unknown** or **3 done** at larger font sizes.

The asterisk still marks partial or cached information. If a fourth player starts reporting 4/10, the tracker goes back to the normal progress color at `34/40 *`. **Ready to turn in** still requires confirmation.

### Install or update

Each player who wants the corrected colors should update to Beta 13. Existing settings carry over.

For a manual install, extract both folders from **QuestieTogether-0.1.0-beta.13.zip** into `_forever_/Interface/AddOns/` and restart the game. Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI is optional.
