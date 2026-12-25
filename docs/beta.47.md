## Questie Together 0.1.0-beta.47

### Open quest details from Party quests

On the default map, in OpenMap and in DaylightUI's journal, left-click a quest you've accepted under **Party quests** to see its objectives, description and rewards. Right-click for party actions. The menu stays where you opened it while you scroll. If only a teammate has the quest, either click opens party actions.

### Party badges and pins in DaylightUI

The tracker and journal now show blue party badges. Focus a quest to turn its badge gold. A white **»** means you're catching up to a teammate. Hover a map badge to find its entry in the journal.

The journal's **Party quests** summary shows party progress, a tracking checkbox for accepted quests and a pushpin beside the progress line. If you use Spoken, voiced quests get a **Play** button when quest log buttons are enabled. Your original zones keep their quests and menus.

Pins now stay visible when DaylightUI reuses a quest list from before you joined the party. Pinning changes priority and leaves your watch list alone. If a pinned quest is missing from your tracker, check its tracking box in the journal.

### Check a missing marker

Run `/qtg status` to check pin sync and see how many pins are outside your area. For one quest, try `/qtg status 442`, replacing 442 with the quest ID. The report shows pin state, tracker filters and map marker information, including whether Questie is hiding untracked quests.

### Installation

Extract both folders from **QuestieTogether-0.1.0-beta.47.zip** into `_forever_/Interface/AddOns/`. If you're upgrading from Beta 46, use `/reload`. For a fresh install or an upgrade from an earlier version, restart WoW. Run `/qtg status` to check the loaded version.

Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI, OpenMap and Spoken are optional.
