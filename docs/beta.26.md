## Questie Together 0.1.0-beta.26

**Show party progress in Questie's existing completion message.** If you collect your eighth Rotflesh Mushroom while your friend has four, the party sees one line.

> Questie: Rotflesh Mushroom: 8/8 (Party 12/16 via Questie Together) for [It Takes Guts]!

Item counts add up across the party. Kill counts show the lowest progress so you can tell how many more kills the group needs. Friends can see the message even if they don't have Questie Together.

### Turn it on

This option is **off by default**.

1. Open **Questie → General → Social Options**. Choose **Party** or **Both** under **Channels to announce in**, enable **Objective completed** and leave **Questie ShutUp!** off.
2. Type `/qtg announce on` or check **Add Party Progress to Questie Announcements** under **Questie Together → Notifications**.

QT leaves the original message unchanged if WoW can't verify everyone's counts, the extra text won't fit or Questie is announcing in raid or instance chat. Use `/qtg announce off` to remove the party count without changing Questie's settings.

### Install or update

Existing settings carry over. For a manual install, extract both folders from **QuestieTogether-0.1.0-beta.26.zip** into `_forever_/Interface/AddOns/` and restart the game. Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI is optional.
