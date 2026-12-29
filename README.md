<img align="right" width="100" height="100" src="branding/questie-together-compass.png" alt="Gold and blue quest markers inside a silver compass">

# Questie Together

**See who still needs credit in Questie's tracker, on the map and beside a mob's health bar.** Your own objective stays on the first line. A short party update appears underneath. Hover a quest for a summary or right-click it and choose **Party progress** to compare players, pin a goal or share the quest. Questie keeps its own fonts, colors, shortcuts, item buttons and normal zone sorting.

**[Download 0.2.3-beta.1](https://github.com/brandonhenness/QuestieTogether/releases/tag/v0.2.3-beta.1)** for World of Warcraft: Forever (interface `16001`). [CurseForge](https://www.curseforge.com/wow/addons/questie-together) users can choose the Beta channel once the file is approved. See the [beta notes](docs/0.2.3-beta.1.md) and [testing checklist](docs/testing.md). Please [report problems](https://github.com/brandonhenness/QuestieTogether/issues) with the quest ID and tracker you use.

## Installation

1. Enable [Questie](https://www.curseforge.com/wow/addons/questie) and [QuestieDB](https://www.curseforge.com/wow/addons/questiedb) for WoW Forever. You can update them normally. DaylightUI and OpenMap are optional.
2. Extract `QuestieTogether-0.2.3-beta.1.zip` into `_forever_/Interface/AddOns/`. The folders `QuestieTogether` and `QuestieTogether_DaylightUI` should sit side by side. Restart the game and enable **Questie Together**. If you're upgrading from Beta 26, log in first on the character whose preferences you want to keep. The bundled settings plugin loads only with DaylightUI.
3. Open **Esc → Settings → AddOns → Questie Together**. While solo, choose **Party tools → Solo tracker preview** to try the tracker and map. Use the same button again or join a party to exit. Preview never sends data or offers.
4. Have your friends install the same version for full comparisons. Join a party of two to five.

## Settings

**QT shares one set of preferences across characters on the same WoW account.** Changes take effect immediately and carry over when you switch characters. Quest progress, turn-ins and party sessions stay separate. QT keeps its own settings even if you switch Questie profiles.

**When upgrading**, restart WoW and log in first on the character whose QT settings you want to keep. The first login copies that character's preferences, including announcements, auto-share, auto-accept, quest object markers and notification placement. A character with no previous settings starts the account with QT's defaults. Later logins use the shared settings.

If you started on the wrong character, log in on the one you prefer. Type `/qtg import` to check its old announcement and automatic sharing choices. Type `/qtg import confirm` to replace **all shared QT preferences** with that character's old setup. The original character settings remain available.

All three menus edit the same settings.

| Interface | Where to go |
| --- | --- |
| WoW | **Esc → Settings → AddOns → Questie Together** |
| Questie | **Questie → Party** |
| DaylightUI | **General → Plugins → Questie Together → Open** |

Use **Test notification** repeatedly to cycle through six examples of loot, kill credit, objective completion and turn-in readiness. **Party tools** lets you preview the tracker, compare quests, refresh progress or print sync status in chat. Automatic sharing and acceptance are off by default.

[DaylightUI](https://github.com/dayightt/DaylightUI) is optional. Its settings page works with the core alone. Enable **Questie Together (DaylightUI Plugin)** in the AddOns list if you want that page. The optional DaylightUI Quests module keeps its own controls and styling. [Questie Zone Completion](https://github.com/brandonhenness/QuestieZoneCompletion) is also optional.

## Tracker controls and map

- **Party quests** appears above the regular zones by default. Click the heading to fold or expand the group. While grouped, your tracked quests in the current area appear here even if you're the only one who has them. Only confirmed quest holders count toward party totals. Pinned goals and relevant catch-up steps can also appear here. Each quest appears once on the tracker, and leaving the party restores your normal groups. Questie and DaylightUI keep their tracking filters.
- **Quests only your teammates have** also appear here. QT names the players who need help, even if you finished the quest months ago. Their entries use no personal log slots. Once you accept a quest, your normal Questie or DaylightUI tracking settings apply. Questie-only players can provide a partial list. Install QT on everyone for full logs.
- **Questie → Party → Tracker → Group Shared Quests at the Top** controls grouping separately from the progress lines. Use `/qtg section off` to keep your shared quests under their usual zones on the tracker.
- **Only Show Local Party Quests** is on by default. The tracker and map's **Party quests** sections follow your character. A quest qualifies if Questie places it in your zone or dungeon, or knows of an unfinished objective or ready turn-in there. Scarlet Monastery quests also appear in the courtyard and outside the wing portals. Wailing Caverns quests appear in the entrance cave, including the Cavern of Mists. Browsing a map or seeing an entrance icon leaves the filter unchanged. If Questie cannot identify your current area, all areas are shown until it can.
- Your other personal quests stay under their usual headings. Distant pins return when you enter their area. Use **`/qtg` → All party quests** for every area, including quests without a known location. Uncheck **Questie → Party → Tracker → Only Show Local Party Quests** to include shared quests and teammates' quests from other areas. Each player chooses independently.
- **Quest titles** use your character's level to show difficulty, even for quests only a teammate has. Questie keeps its level tags and special quest colors. DaylightUI follows your choice of difficulty colors or a single custom title color. Questie's red **−** folds a party entry. Click **+** to expand it. Folding lasts for the current party or preview.
- **Pin several party goals** by clicking the silver pushpin beside each title in **Party quests** on the tracker or in the map's quest log. Hover a gold pin to see who pinned it. Click it to unpin that quest. You can also use **Party progress ? Pin party goal** or review all your pins in `/qtg` under **Pinned quests**, including those outside your current area.
- **Sync Party Pins** is on by default. With Beta 12 or later, teammates can pin different quests simultaneously, including quests only one player has. Anyone can unpin an individual quest. The latest change wins for that quest. Navigation, watches and area filters stay personal. Turn off **Questie ? Party ? Tracker ? Sync Party Pins** to pin privately. Switching modes clears your current pins. Earlier versions with pin support can display only one.
- **Personal focus** is separate from party pins. Click a blue party badge on the map or tracker to focus a quest. The selected badge fills with gold. Focusing a teammate's quest pauses your previous quest and highlights the teammate's objectives. WoW's quest arrow requires a quest in your own log. Click the gold badge again to restore your previous quest if it's still in your log and you haven't picked another target.
- **Class quests** show the required class in party tooltips and **Party progress**. For example, a non-Warrior looking at Brutal Armor sees **You · Warrior only**. QT disables **Ask party** when it can confirm your class doesn't qualify. Other quest requirements still apply.
- **World map menus** match the quest log. Right-click a party badge for **Party progress**. OpenMap's stitched view also accepts Shift-click. Right-click a regular Questie objective or turn-in for a quest in your log to open its usual menu in WoW or DaylightUI. Quests only a teammate has use party actions.
- **Catching up** adds a small white **»** to your blue party badge on the map, in the map log and on DaylightUI's tracker. Hover to see your step and your teammates' steps in the existing quest chain. Hold **Shift** for the full chain. The mark disappears when you catch up.
- **Map and minimap** objective icons show party progress on hover. Start and turn-in icons keep their usual tooltips. Preview never places markers.
- **Party tooltips** on the Questie tracker and blue party map badges show the party count beside each objective. QT looks up missing objective names in the game and Questie. Under each shared objective, each player has a separate row with their name on the left and their count on the right. Hold **Shift** to expand teammates grouped on the same quest chain step. The order stays the same when players tie or finish. Completed counts turn green. If Questie's figures are newer or protected, the tracker keeps its original lines.
- **Suggest the Next Quest** labels the suggested quest **Next for the party** in the tooltip. Objective progress lines use the same colors across the quest. Use `/qtg focus off` to hide the suggestion and keep the tracker order.
- **DaylightUI journal** keeps every accepted quest in its original zone, with its usual menu. In **Party quests**, click the badge to focus a quest, the checkbox to track it or the pushpin beside the progress line to change its priority. Left-click an accepted title for details. Right-click for party actions. A teammate-only title opens party actions with either click. Hovering a party badge on the map reveals its journal entry. Search lists each match once under its zone.
- **DaylightUI tracker** shows blue badges beside active quests in **Party quests** and a blue question mark for party turn-ins. The journal can show pinned quests even if the tracker's watch list or area filter leaves them out. To put an accepted quest on your watch list, check its box in the journal or Shift-click its title. You can fold a zone or **Ready to turn in** without hiding the party group.
- **Default map quest log and OpenMap** list eligible quests under **Party quests**, including untracked ones. Left-click a title in your log to see objectives, description and rewards. Use **Back** to return to the list. Right-click a title or badge for party actions. The menu stays where you opened it while you scroll. For quests only a teammate has, either mouse button on the title opens the menu. Click the badge to focus a quest, use the checkbox to track it or pin a goal beside its progress line. Scroll down or fold the heading to reach your original zone entries.
- **Spoken** is optional. With its quest log play buttons enabled, quests with a recording in your installed voice packs have a **Play** button beside the title. Play, stop and replay use Spoken's queue.

If a shared quest is missing from the tracker, hover its party entry in the map log or check **Party progress**. The tracker follows your watch list and the host's filters. In DaylightUI, Shift-click the quest in the journal to track it. If OpenMap only zooms to a quest, track it in the quest log so OpenMap can select it for navigation. For a specific quest, run `/qtg status 442` while grouped, replacing 442 with the quest ID. This shows who is on the quest, the source of each report and any detected filter. WoW can confirm a missing entry even when a teammate's synced quest list appeared complete. QT never fills in an unknown count with zero.

### Party quest icons and highlights

**Show Extra Party Quest Icons** is under **Settings → AddOns → Questie Together → Tracker and map**. This switch covers all map icons and highlights added by QT. It defaults to on and keeps your previous choice. Turn it off to remove QT's additions without changing your own map settings or other addons' markers.

| When the switch is on | What QT adds |
| --- | --- |
| Only WoW's **Quest Objectives** is on | Centered blue two-person badges on the world map |
| Only Questie's party objective icons are on | Questie, pfQuest or Custom markers on the enabled world map and minimap |
| Both are on | Blue badges that highlight matching Questie, pfQuest or Custom objective icons |
| Both are off | Nothing |

For both layers, first pick an **Objective Icon Theme** under **Questie → Icons**, enable icons and objectives, and check **Questie → General → Social Options → Show party members' tracked quest objectives**. Then check **Quest Objectives** in WoW. Choosing a Questie or pfQuest preset can turn that WoW setting off.

On the world map, in OpenMap and under the quest log's zone headings, the two-person badge replaces the three dots for shared objectives. It also marks active local quests listed under **Party quests** even when you're the only holder. Click a badge to turn all badges for that quest gold. Click again to clear the selection. Waypoints keep their usual icons.

QT removes each objective's markers once nobody in the party needs it. If **Logging Rope** is the last item anyone needs for **Warsong Supplies**, only the rope stays marked. A blue version of WoW's outlined question mark identifies a party turn-in on the map, in the log and on the tracker. This includes shared quests, catch-up steps and pinned party goals. Selecting the turn-in restores WoW's gold colors and glow. Ordinary personal turn-ins keep their usual color. If Mira still needs two kills, her targets keep their party badges.

Hover the badge to see party progress and highlight the visible icons for unfinished objectives. Click to keep the quest selected. The glow follows each icon as you zoom in OpenMap. If there are no matching icons, only the centered badge lights up. Blizzard and OpenMap still draw your own quest areas.

With the badges off, hover a party quest in the Questie tracker or the map quest log. Questie's hover effect also lights up the matching world map icons added by QT.

For nearby party objectives, turn on **Questie → Icons → Minimap Options → Enable Minimap Icons**. With OpenMap MiniMap, keep **Other Addons' Icons** enabled. The minimap follows your Questie, pfQuest or Custom theme, icon size, distance fading and edge settings. It works with world map icons off. Hovering a blue badge leaves minimap icons unchanged.

Run `/qtg status` while grouped to check each layer. If a party badge shows only a title, hover it, then check **Last badge tooltip** in that report for the quest ID and line count. Use `/qtg status 442` with your quest ID to see whether it's pinned, whether its three dots qualify for a party badge and what Questie filters apply. DaylightUI can enable **Questie → Icons → Hide icons of untracked quests**. If that hides a quest's objective icons, track the quest or turn off that setting. Pinning changes priority and leaves your watches alone.

QT uses local map data and respects Questie's tracking, focus, phase and icon limits when adding Questie markers. With Questie-only teammates, tracking and visibility reports also affect the data available. Membership alone cannot locate a target. **Only Show Local Party Quests** filters the list and still lets you browse the map.

## Past turn-ins

Your character's WoW completion flags work across groups and sessions. If you turned in **Assault on Fenris Isle** and a new teammate needs Thule's Head, you can see **Help Mira · 0/1**. Hover for your **Already turned in** status. You contribute nothing to her quota and cannot accidentally ask for the quest again. This works even with **Report Past Turn-ins** off.

With **Show Party Progress** enabled, hover a quest's map objective, tracker title or quest log entry. If Mira has already finished **Parts and Pieces**, you'll see **Already turned in · Mira** under the objectives. Your personal 0/5 stays unchanged. A teammate who is still holding the completed quest is ready to turn it in and continues to count toward shared progress.

Seeing another player's past turn-ins requires Questie Together alpha.19 or later on both clients. **Settings → AddOns → Questie Together → Quest sharing → Report Past Turn-ins** is on by default. Turn it off to stop sending your matches while continuing to see other players' reports. The same setting is in Questie and DaylightUI.

Turn-in reports cover quests active in the party and the specific goal of a catch-up chain observed in this group while a teammate still holds an earlier step. Repeatable, daily, weekly and monthly quests are excluded. A missing line means there's no confirmation. Questie alone, a quest disappearing from a log or a character being offline cannot establish a turn-in.

## Party notifications

Type **`/qtg toast mine`** to preview your own loot or **`/qtg toast`** for a teammate's loot. Use **`/qtg toast kill`** to see your personal checkmark while a teammate still needs kills. You can try these while solo or grouped. Only you see the samples.

| Completion preview | What you'll see |
|---|---|
| `/qtg toast complete` | Your final Bear Meat pickup finishes the objective at 18/18. The loot icon keeps the **+1** badge. |
| `/qtg toast finish` | Your last chicken kill gets all three players ready to turn in. The question mark shows **+1**. |
| `/qtg toast ready` | All three players are ready to turn in. No new credit arrived, so the question mark has no badge. |

The newest notification starts centered horizontally, 18% down from the top of the screen. You can move it outside combat, even while solo. Leave **Show Progress Notifications** enabled.

- **DaylightUI** — Open **Unlock Frames** and drag **Questie Together notifications**. Scroll to resize, right-click to reset and lock frames when done. DaylightUI saves changes in your active profile. A new profile starts at your existing QT position.
- **Default UI** — Open **Esc → Edit Mode** and drag the **Questie Together** sample. Each drop saves immediately for all characters, independently of Blizzard's Save and Revert buttons. Right-click the sample to restore the 18% default. Close Edit Mode when done.

**Move notifications** in the party menu and **`/qtg move`** remain available as shortcuts. On the default UI, the shortcut opens a one-time sample that closes on release or cancels on right-click.

**DaylightUI** automatically styles live notifications, samples and the draggable preview when its compatible core is enabled. They follow your DaylightUI window style, text settings, accent, progress bars and motion preference. You can keep Questie's tracker and leave DaylightUI's Quests module disabled. With DaylightUI absent or incompatible, notifications use Questie's parchment and fonts.

Progress notifications show who just earned credit, in class colors when available. The badge on the icon counts the gain. If you and a friend each loot one item together, you see **+2**. If you both get credit for the same kill, you see **+1**. When several kill updates arrive together, the badge uses the largest increase for any one player. Check the tracker to see who still needs kills.

Live notifications let clicks pass through. The icon border pulses throughout the notification, a little faster on green completions. When you contribute, the icon itself also lights up briefly.

A bright edge traces each gain and the new section briefly lights up. When you advance both bars, **You** moves to its new count first. **Party** starts moving as soon as **You** gets there. If only one bar changes, it moves immediately.

Each bar shimmers and displays a green check when it reaches its goal. Try `/qtg toast finish` to see your check pop as the party bar starts moving, followed by the party check when that bar fills. Earlier checks stay still. Turning off DaylightUI motion shows the final progress and checks immediately.

- **Party** is the thicker bar. It shows the sum of item pickups, the lowest confirmed kill count or the number of players who have completed an event. The count sits to the right of the bar.
- **You** shows your own progress in your class color. If you finish your 20 Wrathtail Heads while a friend has 12, you see **✓ 20/20** and the party shows **32/40**. Your check stays in place as your friend collects the remaining heads. The party gets its own check at **40/40**.
- **Show Personal Progress** is enabled by default under **Questie → Party → Tracker** and **Questie Together → Notifications** in the WoW and DaylightUI settings. Turn it off to hide your bar, count and checkmark. Quests only your teammates have show just the main bar.

Green notifications leave out player names. When everyone holding the quest finishes an objective, the notification says **Objective complete** (**Complete** when space is tight). If everyone is already confirmed ready, it says **Ready to turn in**. Both keep the badge for the final kill or pickup. A final pickup keeps the party bar in items even when it also makes everyone ready. A separate readiness update counts players and has no new gain to show.

On a quest with one item objective, WoW can replace a teammate's counter with the completion line that Questie shows on hover. If that teammate was one item short and everyone else's counts stay the same, QT can use that line or Questie's final count for a local notification. For example, **Changing Tastes** can go from `19/20` to `20/20 *` with a **+1** badge when the last player has no QT. This notification leaves the tracker, party chat and turn-in status unchanged. A missing count alone gives no credit.

An asterisk marks partial or cached information. Green means everyone included in the displayed count finished that objective. Two reported completions on **Vorsha the Lasher** give a green `2/2 *` even in a five-player group. If three players each collect ten Serpentbloom and two other quest holders have unreadable counts, the notification shows a green `30/30 *` and **3 done, 2 unknown** (**3 done** at larger font sizes). If QT can't tell whether the other players have the quest, it says **Reported complete**. **Ready to turn in** still requires verified quest readiness.

Up to two notifications can appear at once. Use **Questie → Party → Tracker → Show Progress Notifications** or `/qtg toasts off` to dismiss and mute them.

## Party chat announcements

Open **Settings → AddOns → Questie Together → Party chat** or use the commands below. Try **Preview Chat Messages** (`/qtg chatpreview`) to see examples privately, even while grouped. Preview leaves your settings alone.

The three announcement switches start **off** on a new account. Each switch lets QT send that type of message on all your characters, even with Questie's outgoing announcements disabled. QT uses regular party chat only. The messages include a clickable quest link and show QT's compass to QT users. Players with Questie alone see its usual quest icon. Each recipient's chat filters still apply.

### When you finish an objective

Turn on **Announce Personal Objective Completions** with `/qtg announce on`. QT replaces your matching Questie party line and leaves your other Questie notices and private prints alone. If you finish collecting mushrooms with a friend at 4/8, the party can see this line.

> Rotflesh Mushroom: 8/8 · Party 12/16 for [It Takes Guts]! (via Questie Together)

**Include Party Progress** is on by default. Items add up across the party. Kills show the lowest count. If WoW can't verify every count or the total won't fit, QT omits the extra count. Use `/qtg partycounts off` to hide it.

### When everyone finishes

Turn on **Announce Party Objective Completions** with `/qtg partycomplete on`. QT users coordinate one sender when everyone finishes together or a teammate catches up.

> Party caught up! 10/10 Galak Wrangler slain for [Pacify the Centaur]! (via Questie Together)

This also works when you're helping with a quest outside your log and you're the only one running QT. If two teammates using Questie go from a combined `39/40` to `40/40`, QT reports how many teammates finished. It counts only the players reporting that quest.

> 2 teammates finished 40/40 for [Troll Temper]! (via Questie Together)

Turn on **Announce Party Ready to Turn In** with `/qtg partyready on`. When everyone is ready, this line takes priority over the final objective and personal lines.

> Everyone is ready to turn in [Pacify the Centaur]! (via Questie Together)

QT waits briefly to combine simultaneous updates. For quests in your log, WoW can supply objective counts for teammates using Questie alone. Outside your log, QT must see the same players' counters reach the goal and confirm the total again before posting. An already full count when you join or enable announcements stays silent. Readiness still needs explicit confirmation from the group. Other players' own Questie settings control their messages.

**Upgrading from Beta 30 or earlier** keeps the old counts-only option until you use `/qtg announce on` or `/qtg announce off`. Turning off QT's personal messages restores Questie's original behavior. The previous **Announce Party Completions** preference carries over to both group switches. You can change either independently.

## Nearby quest objects

Choose either effect under **Settings → AddOns → Questie Together → Tracker and map**, or type `/qtg objects on` to enable both. They start off and keep your previous choices when you upgrade.

- **Show Quest Object Icons** puts WoW's gold gear above the nearby object you're facing if you still need it. The gear turns **blue** when a teammate also needs that objective, based on live QT or WoW counts. It returns to gold when you're the last one who needs it or shared progress is unconfirmed. Once you finish, the gear disappears.
- **Show Quest Object Sparkles** adds blue glints around the shared gear when icons are on. WoW's own ground sparkles keep their usual color and work even with icons off, without a nameplate or interaction target. WoW also applies this effect to quest givers. QT leaves outlines and Self Highlight alone. After disabling sparkles you may need to restart WoW for the effect to disappear.

Only the gear temporarily enables Interact targeting. It pauses while fishing, in instances and in raids. Your normal nameplate settings, key bindings and interaction range stay unchanged. Changes can wait until combat ends.

## Nameplates and the target frame

The glow behind the sword or bag shows **who still needs that kill or drop**. Read up to five marks from left to right in the order of Blizzard's compact party frames. With role sorting on, the tank comes first, then the healer, damage dealers and anyone without an assigned role. Your mark follows your own frame.

DaylightUI's role sorting also works. If DaylightUI hides your own party frame, your mark stays on the left and your teammates follow in role order. With standard party frames or when the order is unavailable, your mark comes first, followed by party slots 1–4.

- **Solid class color** means the player still needs credit.
- **Green check** means the player finished the objective.
- **Silver question mark** means progress is unknown.
- **Dark gray** means the player has no matching quest.

When you're catching up on **Southsea Freebooters**, a friend confirmed on **Stolen Booty** gets a green check for the earlier kills. Questie Together checks the required steps between the quests. For friends using Questie alone, WoW must confirm their later quest. These marks leave the quest totals unchanged.

Under **Settings → AddOns → Questie Together → Tracker and map**, turn off **Show Checks and Question Marks** to restore the previous thin lines for completed and absent players and thick gray lines for unknown progress. **Use Class Colors for Party Marks** is independent. Turn it off to match active marks to the glow. Both settings are on by default.

| Glow | Who still needs the kill or drop |
| --- | --- |
| Gold | Only you |
| Blue | One or more teammates, after you finish or if you lack the quest |
| Green | Everyone in the party |
| Violet | You and some teammates |
| Gray | Someone has reported an unfinished objective, but at least one player's progress is unconfirmed |

At 5/5, 5/5 and 3/5 chicken kills, the first two players see blue with the late player's mark lit. The late player sees gold. The party cue clears after the last two kills. If a mob also drops a quest item, its loot icon tracks that item separately. Several objectives of the same kind still light each player's mark just once.

If you turned in **Unworthy Champion** before grouping and your teammate's Questie reports that they still need the drop from Klunk, you'll see a bag on his nameplate and the target frame. Your mark shows a green check. A gray glow and a question mark on your teammate's mark mean that their last Questie report may be out of date. A quest name alone can't identify an unfinished objective.

Enable the desired icons in **Questie → Nameplates**. **Questie → Party → Tracker → Color Nameplate and Target Icons** is on by default. It follows Questie's position, scale and theme. The cues need a real party outside instances on Forever. Direct Questie Together updates and matching in-game counts can light each mark. Ambiguous sources and noncombat icons are left alone.

## Reading a goal

| Quest | Individual counts | What the party sees |
| --- | --- | --- |
| Gather six bear meat | 6/6, 4/6, 2/6 | **Party total 12/18**. Six more units are needed across two people. |
| Get five chicken kills | 5/5, 5/5, 3/5 | **Mira needs 2 more**. Hover to see 3/5 for the group and 2/3 players done. |
| Complete an event | Two players finished | The number of holders with confirmed completion. No invented item or kill total. |

If Questie hides a completed objective, the remaining party progress appears under the quest title. When everyone has the same kill count, the tracker skips the repeated number. If several players still need kills after someone finishes, the tracker shows how many. Right-click and choose **Party progress** for each player's count.

Use **`/qtg`** to browse **Shared quests**, **Different progress** or **All party quests**, including quests held only by other players. Pinning lasts for the current roster. Local notifications combine nearby contributions to the same objective. Party chat announcements have a separate setting.

## How Party quests are ordered

**Prioritize Nearby Quests** is on by default under **Settings → AddOns → Questie Together → Tracker and map**. Questie and DaylightUI use the same rules. Each player sees the order from their own position. Your location and level stay local to QT.

1. Visible **pinned quests** stay together at the top. The remaining rules order quests within the pinned group and again within the unpinned group.
2. A party quest in your log with **two minutes or less left** comes next, earliest deadline first. QT reads only timers WoW associates with a quest ID.
3. A **turn-in or delivery you can make within 30 yards** takes priority over ordinary work. This includes local quests only you have. For example, walking up to Wenikee Boltbucket with the Broken Samophlange moves her quest ahead of nearby objectives.
4. **Minimum pickup level** comes before distance. If an online teammate is too low to accept an unfinished quest, it moves below other party work and loses its next-quest suggestion. Hover to see who needs to level up. You can still pin it.
5. QT compares unfinished objectives and ready hand-ins in ranges up to **60, 150, 350 and 800 yards**. If you have finished a kill or drop, it still counts while a teammate needs it. Farther and unmapped targets use the remaining party priorities.
6. **Difficulty** helps break ties. QT averages known effective levels for online players, excluding dead teammates and anyone confirmed over 100 yards away. A quest five levels above that average or short of WoW's recommended group size drops one range. A three-level gap or facing an elite alone matters within a range. Hand-ins are exempt. These estimates never hide quests or change sharing eligibility.
7. At similar distances and difficulty, **Quest Priority** favors required catch-up steps by default. **Shared by everyone first** removes that boost. Quests everyone holds precede other shared quests, retained chains, local quests only you hold, teammate-only work and remaining ready hand-ins. Within a group, missed credit, more quest holders and goals with every unfinished count at least 80% complete break ties. Quest ID settles any remaining ties.

For example, if a level 24 player has a quest requiring level 22 and Mira is level 20, the tooltip says **Mira needs level 22 to accept this quest.** QT checks each character's actual level about every five seconds outside combat. At level 22 the quest returns to normal priority. Sharing still depends on the group's settings and the other quest requirements. QT skips this delay for a player with unknown progress, a known past turn-in or an incompatible class or race.

Hold **Shift** while hovering a party quest or use `/qtg status 442` for estimated yardage and difficulty details. Urgent timers and minimum-level warnings stay visible without Shift. QT measures straight-line distance to known Questie locations. A spawn may be empty, and terrain can change the actual route. Dungeon entrances never stand in for enemies inside. If the game withholds your position, QT uses the other priorities.

Movement checks run about every two seconds outside combat. A small margin at range boundaries keeps the list stable. Turn **Prioritize Nearby Quests** off to use the standard party order, including Questie's chosen sort within equal priorities for your accepted quests. The minimum pickup level still applies.

### Catching up

Hover a catch-up quest in the tracker, map quest log or on a blue party badge to see **Quest chain**. Each step uses Questie's level tags and difficulty colors. **On this step** shows who currently holds that quest. Look for **You** beside your step. **Ready** means the player can turn in that quest.

The list starts at the earliest step your party holds and includes known follow-ups. Hold **Shift** to see earlier steps, individual names and ranking details. For example, if a teammate is on **Rot and Regret** and you're on **Not on Squealing Terms**, you'll see **7 earlier steps**, then steps 8–12 ending with **Forlorn Necklace**. Shift reveals all 12, starting with **Strange Pylons**. QT stops extending the list when Questie's links are missing or ambiguous.

For example, reaching **Stolen Booty** from **Southsea Freebooters** requires two quests named **The Missing Shipment**. Turn in the first to Wharfmaster Dizzywig and the second to Gazlowe. When Questie cannot distinguish identical titles by turn-in NPC, the tooltip uses quest IDs.

### When a teammate finishes first

**Keep Finished Party Chains** is on by default in **Settings → AddOns → Questie Together → Tracker and map**. If your friend turns in **Stolen Booty** while you're still on **The Missing Shipment**, your current tracked step stays under **Party quests**. Look for **Finish chain · Stolen Booty** and hover to see who finished. The next step appears when you accept and track it.

Both players need alpha.21 or later while the catch-up is active. Your friend must have **Report Past Turn-ins** enabled. Finishing, abandoning or leaving the group clears the chain. It is held in memory, so reloading the UI also clears it. A chain finished before the addon saw it cannot be reconstructed from unrelated past turn-ins.

## When only you have Questie Together

For quests you share, Questie Together reads the same party progress that WoW supplies to Questie's tracker tooltip, including inside dungeons. It checks the player's identity and each objective's requirement before using the counts. For example, if all five players have **Serpentbloom** and one has picked up two plants, the tracker shows **Party total 2/50**. If WoW only confirms who has a quest, the tracker shows **Shared with Mira** once for that quest. Hover or open **Party progress** for details.

An **\*** marks incomplete information or a cached Questie report, which may lag. If three out of four quest holders have counts, **3 players 11/24 \*** covers those three. Missing players never contribute zeroes. **Not in log** requires a complete synced log for teammates. For your own character, WoW can also confirm an individual quest is missing. **Ready** means the player can turn in the quest. For complete log comparisons, earlier steps and direct requests, have your friends enable Questie Together too.

After a zone change, the addon rechecks the party and your log automatically. **`/qtg status`** shows how many of your quests were read. For example, **37/37 quests read** means the addon found all 37 quests. **Partial log** marks an incomplete scan. The remaining lines show teammates' sync status and the counts available from WoW or Questie. **No QT sync** means no direct snapshot was received from that player. **`/qtg resync`** refreshes the local log and asks for updates from Questie Together and, when needed outside instances, Questie itself.

## Sharing and requests

Select a quest and click **Offer to party** to use the game's normal group-wide offer. WoW decides who can accept. If a synced player has a quest missing from your log, **Ask party** sends a rate-limited request to compatible peers. A holder can open `/qtg` to review the request and offer the quest manually. A request alone never sends or accepts a quest.

**For automatic sharing with friends**, install alpha.33 or later on everyone. In **Settings → AddOns → Questie Together → Quest sharing**, each person chooses their own options. The same controls appear in Questie's Party tab and DaylightUI. Both default to off. Updating keeps your previous choices.

| Auto-Share Local Quests | Auto-Accept Party Quests | What QT does |
| --- | --- | --- |
| On | On | Offer your eligible quests and accept coordinated offers |
| On | Off | Offer your quests and let you review incoming offers |
| Off | On | Accept coordinated offers without sending any of your own |
| Off | Off | Keep the party on manual sharing |

WoW sends offers to the whole group. QT waits for everyone to be online, fully synced and opted in with at least one switch. A Questie-only player, older QT client or opted-out member keeps the group on manual sharing. Matchmade instance groups, raids and battlegrounds are excluded. Private parties can coordinate local dungeon quests.

- **Timing.** QT checks existing logs when you group or change areas and picks up new quests as you play. The sender and eligible recipients must have a known local match even when displaying all zones. Each recipient checks their log, level, quest history and Questie requirements. A full log or missing prerequisite can be checked again later.
- **Pacing.** Holders choose one sender. QT waits for agreement and a short pause, then sends one native offer. It allows at least four seconds between automatic offers and waits for the requesting players' logs to update or a 15-second timeout. Open dialogs and combat pause the group. A decline or timeout ends that attempt. Manual offers retain a separate queue of up to five.
- **Control.** Hold Shift at pickup to skip sharing that quest, or during an offer to review it. Use `/qtg stop` to pause outgoing offers for the group. Toggle Auto-Share off and on to resume. Use `/qtg status` to check the current wait.
- **Game limits.** QT only accepts a matching live offer from the verified sender after rechecking eligibility. Manual shares, NPC or item dialogs, escort confirmations, known PvP and repeatable quests stay manual in QT. Questie's own auto-accept takes precedence and can act independently. WoW has the final say on range and shareability. QT never turns in or abandons quests, chooses rewards or automates gossip.

## Commands

| Command | Action |
| --- | --- |
| `/qtg` or `/questietogether` | Open the Party quests menu |
| `/qtg import` | Review this character's old chat and automatic sharing settings before replacing the shared preferences |
| `/qtg preview` | Toggle solo sample data |
| `/qtg toast`, `/qtg toast mine`, `/qtg toast kill` | Preview a teammate's loot, your loot or kill credit |
| `/qtg toast complete`, `/qtg toast finish`, `/qtg toast ready` | Preview a completed objective or a turn-in with or without a final gain |
| `/qtg move` | Open DaylightUI's Unlock Frames or a one-time draggable sample |
| `/qtg reset` | Restore the 18% default and reset the notification handle in the active DaylightUI profile if present |
| `/qtg toasts off` or `/qtg toasts on` | Mute or restore party notifications |
| `/qtg announce on`, `off` or `status` | Announce your personal objective completions in party chat |
| `/qtg partycomplete on`, `off` or `status` | Announce confirmed group objective completions |
| `/qtg partyready on`, `off` or `status` | Announce when everyone can turn in a quest |
| `/qtg partycounts on`, `off` or `status` | Include verified party counts on personal lines |
| `/qtg chatpreview` | Show chat samples privately |
| `/qtg objects preview` | Preview the gold gear and the shared blue gear with glints for seven seconds without changing settings |
| `/qtg objects on` or `/qtg objects off` | Enable or disable both quest object icons and sparkles |
| `/qtg icons on` or `/qtg sparkles on` | Enable one effect independently. Use `off` to disable it. |
| `/qtg objects status` | Check world sparkles, targeting settings, object identity and whether the gear can attach |
| `/qtg options` | Open Questie's Party tab, with Blizzard's AddOns settings as a fallback |
| `/qtg priority catchup` or `/qtg priority shared` | Change the next-step recommendation |
| `/qtg nearby off` or `/qtg nearby on` | Switch between standard and nearby ordering. Both consider the minimum pickup level. |
| `/qtg section off` or `/qtg section on` | Keep your shared quests in their usual zones or group them at the top |
| `/qtg nameplates off` or `/qtg nameplates on` | Hide or show party cues on nameplates and the target frame |
| `/qtg share 123` | Offer quest ID 123 to the party |
| `/qtg stop` | Cancel queued offers and pause outgoing automatic offers for this group. Already sent offers cannot be recalled. |
| `/qtg status` or `/qtg resync` | Check addon versions, tracker and peer state or request a fresh snapshot |
| `/qtg status 442` | Inspect the party and tracker filters for one quest ID |
| `/qtg autoshare on` or `/qtg autoaccept on` | Opt into the named automation. Use `off` to disable it. |
| `/qtg enabled off` | Stop party exchange, automation and tracker additions. Restore with `on`. |
| `/qtg help` | List commands, including the `toasts`, `inline` and `focus` toggles |

## Data and compatibility

When enabled and grouped, the addon exchanges quest IDs, readiness, objective types and counts, sync control data and explicit quest requests via the current party or instance party addon channel. **Sync Party Pins** sends revision numbers, quest IDs and whether each quest is pinned. **Report Past Turn-ins** also sends matching completed quest IDs to that channel. Automatic sharing exchanges proposed quest IDs, the selected sender's party position and readiness responses on the party channel. Other addons in the group can read these messages. The payload excludes quest text, character names, inventory, coordinates and the full completion history. QT saves shared preferences in `QuestieTogetherAccountDB` and reads the old character settings from `QuestieTogetherDB` for migration and recovery. The addon does not operate in raids.

QT checks the functions each integration provides. A new, unusual or missing addon version label alone cannot disable it. Questie checks its own database and tells QT when it is ready. If `/qtg status` keeps showing “Waiting for Questie and QuestieDB”, check that both addons are enabled and look for any startup error from Questie.

DaylightUI's plugin API version is independent of its addon version. QT uses compatible API 1.x features. If the DaylightUI tracker cannot attach, QT can still use an already visible Questie tracker. The addon respects your tracker visibility settings.

With either group announcement enabled, QT uses a quest ID and objective number on the party addon channel to coordinate a sender. Party chat can include the objective, count and quest link. QT checks for matching completion messages without saving chat text.

This beta has English interface text. Localized quest names come from the client and Questie. A peer-only objective can appear as “Objective 1” until local wording is available.

## Development

Test builds use `-local.N`. Public betas use a separate `-beta.N` counter. Run `/qtg status` to see which build is loaded. See [local builds and public betas](docs/releasing.md#local-builds-and-public-betas) for examples.

From the repository root, with Python 3.12 or newer, run

```shell
python -m pip install --target .lua-deps lupa==2.8
python tools/test.py
python tools/package.py
```

To exercise the actual Questie buttons, level formatting and map tooltip code with simulated WoW frames, use `python tools/test.py --questie "path/to/Interface/AddOns/Questie"` with a trusted local installation.

The build writes a runtime-only ZIP to `dist/`. CI tests pushes and pull requests. Publishing a GitHub release runs validation and uploads the verified ZIP to CurseForge. See the [release guide](docs/releasing.md), [product goal](PROJECT_BRIEF.md), [research and sources](docs/research.md), [test matrix](docs/testing.md) and [changelog](CHANGELOG.md). Licensed under [GPL-3.0-only](LICENSE).
