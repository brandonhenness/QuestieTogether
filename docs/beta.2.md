## Questie Together 0.1.0-beta.2

Beta 2 improves startup and tracker compatibility in **World of Warcraft: Forever**.

- If Questie loads late or misses its startup notification, Questie Together can now start as soon as a game event confirms Questie is ready. You no longer need to reload the UI to recover from a missed notification.
- If DaylightUI cannot attach its tracker or request a redraw, party progress stays on your visible Questie tracker. Hidden trackers stay hidden.
- DaylightUI can still list the settings page if its optional icon is unavailable.

Questie Together checks the features other addons provide. We tested four-part hotfix numbers, development builds and missing version labels. You can keep updating your addons normally.

## Install or update

Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). Extract both folders from **QuestieTogether-0.1.0-beta.2.zip** into `_forever_/Interface/AddOns/` and restart the game. DaylightUI and OpenMap are optional. Existing settings carry over.

Try `/qtg preview` while solo. If party progress is missing, run `/qtg status` while grouped and [report the issue](https://github.com/brandonhenness/QuestieTogether/issues) with the tracker you use and any startup errors.
