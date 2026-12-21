## Questie Together 0.1.0-beta.31

**See what your party still needs and announce when everyone is ready.** This update includes the changes since Beta 26.

### Before your first login

QT now shares preferences across characters on the same WoW account. **Restart WoW and log in first on the character whose settings you want to keep.** This includes announcements, auto-share and auto-accept. Quest progress and turn-ins stay separate.

If you started on the wrong character, log in on the one you prefer. Use `/qtg import` to review its old choices, then `/qtg import confirm` to replace the shared preferences.

### Party chat

Use `/qtg chatpreview` to see private examples. Under **Settings → AddOns → Questie Together → Party chat**, choose which messages QT can send in regular party chat. The three announcement options start off on a new account and work even when Questie's outgoing announcements are disabled.

- Use `/qtg announce on` to replace your matching Questie line with a **personal objective announcement**. You can include verified party progress, such as **Rotflesh Mushroom 8/8 · Party 12/16**. If you previously enabled counts on Questie's messages, that behavior continues until you change the personal announcement setting.
- Use `/qtg partycomplete on` to announce **party objectives** when everyone finishes together or a teammate catches up.
- Use `/qtg partyready on` to announce when everyone is **ready to turn in**. This line takes priority when the last objective also makes everyone ready. QT users coordinate one sender for a shared completion.

QT users see a compass beside the new messages. Friends with Questie alone see their usual quest icon. If you tested a local build with party completions enabled, both group options carry over.

### Nearby quest objects

Try `/qtg objects preview`, then `/qtg objects on` to enable icons and sparkles outdoors. A gold gear means you need the object. A blue two-person icon means only a teammate needs it. You can switch the icons and sparkles on separately.

WoW selects one nearby object at a time. Face it and move closer. Use `/qtg objects status` if a marker is missing. QT leaves friendly NPC nameplates alone.

### Manual installation

Extract both folders from **QuestieTogether-0.1.0-beta.31.zip** into `_forever_/Interface/AddOns/` and restart WoW. Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb). DaylightUI is optional.
