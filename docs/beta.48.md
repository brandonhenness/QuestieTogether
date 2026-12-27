## Questie Together 0.1.0-beta.48

### Party map tooltips in DaylightUI

Hover a blue or gold party badge to see the quest title, objective totals and each player's progress together. QT now builds the full tooltip before showing it. This addresses a case where DaylightUI's Rich tooltip could show just the title. Hold **Shift** for extra details when available.

### Reporting a missing tooltip

If you still see only a title, hover the badge, close the map and run `/qtg status` while grouped. **Last badge tooltip** shows the quest ID and the number of lines QT supplied on the last hover or progress update. Include that line and your DaylightUI tooltip style when reporting the issue.

### Installation

Extract both folders from **QuestieTogether-0.1.0-beta.48.zip** into `_forever_/Interface/AddOns/`. If you're upgrading from Beta 47, use `/reload`. For a fresh install or an upgrade from an earlier version, restart WoW. Run `/qtg status` to check the loaded version.

Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI, OpenMap and Spoken are optional.
