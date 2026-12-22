## Questie Together 0.1.0-beta.37

### Party tracker flicker in dungeons

Fixed a brief flash in **Party quests** when entering a dungeon or updating an objective. Questie Together now restores the party total in the same frame that Questie redraws your personal count. This keeps the rows below it from jumping.

On **Rot and Regret** in Maraudon, for example, **Party total 0/2** should stay visible below **0/1 Vial of Earth Song Water** while both players still need a vial.

### Manual installation

Extract both folders from **QuestieTogether-0.1.0-beta.37.zip** into `_forever_/Interface/AddOns/` and restart WoW. Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI is optional. Run `/qtg status` to verify the installed version.
