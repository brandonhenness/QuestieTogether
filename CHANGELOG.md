# Changelog

## 0.2.3-beta.1 · December 29, 2026

- Fixed the missing **Party quests** section outside Scarlet Monastery. The tracker and map log now include dungeon quests while you're in the courtyard or waiting at the wing portals with **Only Show Local Party Quests** enabled.

## 0.2.2-local.1 · Local build

- **Party quests** now shows Scarlet Monastery quests in the courtyard and outside the wing portals, including quests ready to turn in. The entrance alone never triggers automatic sharing.

## 0.2.2-beta.1 · December 28, 2026

- QT now announces when teammates finish an objective outside your quest log, even if you're the only one running QT. Try `/qtg chatpreview` to see the **Troll Temper** example privately.

## 0.2.1-local.1 · Local build

- Fixed missing party objective announcements for quests outside your log. QT can now announce a final pickup like 40/40 on **Troll Temper** even when your teammates only use Questie.

## 0.2.1-beta.1 · December 28, 2026

- Quest objects now show a single gear. It turns blue while you and a teammate both need the object and returns to gold when only you need it.

## 0.2.0-local.7 · Local build

- Fixed two gears appearing over the same quest object. QT now colors WoW's visible gear blue for shared objectives and draws a fallback only when the game hides its icon.

## 0.2.0-beta.1 · December 27, 2026

- Click a party badge to focus the quest, even if only your teammate has it. Click again to return to your previous quest if it's still available.
- Focused party badges use outlined gold figures and the same glow as turn-ins. Overlapping markers stay in one piece, with the selected badge on top. Party turn-ins show a blue question mark that turns gold on focus.
- Right-click a party badge on the map for **Party progress**. Regular Questie objectives and turn-ins for quests in your log open the usual quest menu.
- Class quests explain who can take them. Fixed missing notifications for a teammate's final pickup and a blank **Questie → Party** settings tab.
- Fixed missing map tooltip details in DaylightUI, incorrect turn-in icons and a quest log badge that flashed when hovering another quest. Removed the area warning from party tooltips and menus.

## 0.2.0-local.6 · Local build

- Overlapping party badges stay in one piece on the world map and OpenMap. The focused gold badge sits above nearby blue badges.

## 0.2.0-local.5 · Local build

- Focused party quests use a shaded gold two-person symbol with a dark outline. The gold circle and glow now match the focused turn-in question mark.

## 0.2.0-local.4 · Local build

- Focused party quests now show two distinct figures on a full-size gold circle. Fixed the extra rim around the selected quest in the zone list.

## 0.2.0-local.3 · Local build

- Party turn-ins now use WoW's outlined question mark, round backing and focus glow in the quest log and tracker, including DaylightUI. The icon is blue until you select it, then it uses WoW's usual gold colors.

## 0.2.0-local.2 · Local build

- Restored blue party badges, shared quest gears and glints. Selecting a quest now fills the badge with gold and shows a dark symbol.
- Party turn-ins use round blue question marks. Teammate-only turn-ins such as Alliance Relations now have a full-size badge in **Party quests** and can be selected from the tracker even after the last objective disappears.

## 0.2.0-local.1 · Local build

Local test builds now have their own numbers. We reserve beta numbers for public releases. This build has the same in-game behavior as `0.1.0-beta.55`.

## 0.1.0-beta.55 · Local build

- Party quest badges and turn-in question marks are now violet. A gold glow marks your current focus on the map, in the log and on the tracker, including in DaylightUI.
- Shared quest objects now have a violet gear and matching glints. Personal gears stay gold and WoW's ground sparkles keep their usual color.

## 0.1.0-beta.54 · Local build

- Restored the final pickup notification when completing an objective removes a teammate's quest from the local list. This includes the tenth Powdered Azurite for Brutal Armor.
- Fixed a brief flash on unrelated quest log badges when hovering a quest on the world map.
- Turn-ins keep their question marks on the map, including when DaylightUI reports a quest ready before the map updates. The **Party quests** summary also shows a question mark for ready quests. Separate objectives that a teammate still needs keep their party badges.

## 0.1.0-beta.53 · Local build

- Focusing a teammate's quest now pauses your previous quest and highlights the teammate's objectives. Click again to restore your previous quest if it's still in your log and you haven't picked another target.
- Party tooltips and **Party progress** now show class requirements. For Brutal Armor, a non-Warrior sees **You · Warrior only**. QT disables **Ask party** for confirmed class mismatches.

## 0.1.0-beta.52 · Local build

- Removed “Outside QT's current area” from quest log tooltips and **Party progress**. The local quest filter still works, and `/qtg status <quest ID>` still explains why a quest is filtered out.

## 0.1.0-beta.51 · Local build

- DaylightUI map badges now clear cached quest titles and restore party details if a disappearing quest row hides the tooltip. You can keep **Party quests**, the quest's zone and the tracker section collapsed.

## 0.1.0-beta.50 · Local build

- Right-click a party badge on the world map to open **Party progress** at the cursor. This also works in OpenMap's stitched view, where Shift-click remains available.
- Right-click a regular Questie objective or turn-in for a quest in your log to open its usual quest menu, including in DaylightUI. Quests only a teammate has use party actions.

## 0.1.0-beta.49 · Local build

- Fixed a blank **Questie → Party** tab. Questie can now display and search the **Reset notification position** tooltip without losing the rest of the settings.

## 0.1.0-beta.48 · December 26, 2026

- Party badges now show the quest title and party details together on the first hover. This helps DaylightUI display objective totals, each player's progress and quest chain details in the same tooltip.
- After hovering a party badge on the map, use `/qtg status` to see the last quest ID and how many tooltip lines QT supplied. The count stays available after closing the map.

## 0.1.0-beta.47 · December 24, 2026

- In **Party quests** on the default map and OpenMap, left-click a quest you've accepted to see WoW's normal objectives, description and rewards. Right-click for party actions. Quests only your teammates have still open the party menu with either button.
- Party menus in the map quest log now open at the cursor and stay in place as you scroll, including in DaylightUI's journal.
- DaylightUI's tracker and journal now show blue and gold party badges with **»** when you're catching up. Hover a party badge on the map to find the matching journal entry.
- DaylightUI's **Party quests** summary now shows progress, a tracking checkbox for accepted quests and Spoken controls for voiced quests. Left-click an accepted title for details or right-click for party actions. Each zone keeps its own entries and menus.
- Fixed missing pins when DaylightUI reuses an earlier quest list. A party change clears stale controls, and clicking a teammate's entry during a reorder no longer opens the wrong quest.
- Use `/qtg status` with a quest ID to check its pin, tracker filters and map markers. Pinning a quest leaves your watch list unchanged.

## 0.1.0-beta.46 · December 24, 2026

- Party badges now follow the visible three-dot objective even when the map reports a different zone or hasn't caught up yet. This fixes missing badges on quests such as **Elixir of Pain**. Nearby objectives keep separate badges, and waypoints and turn-ins keep their own icons.

## 0.1.0-beta.45 · December 24, 2026

- In the default map log and OpenMap, click the badge on the left of a party quest to focus it. Use the checkbox on the right to track a quest you've accepted. The pin now sits beside the progress line.
- With Spoken's quest log buttons enabled, **Play** appears for party quests with a recording in your installed voice packs.
- Active local quests in **Party quests** now get the two-person badge even if you're the only holder. **Screecher Spirits** highlights the Vale Screechers in Feralas while you still need spirits.
- A small **»** on a party badge means you're catching up to a teammate. Hover to see who's on each step of the quest chain. Hold **Shift** to expand the chain.
- Nearby quest objects now use WoW's gear without the circular background. The gear turns blue when you and a teammate both need the same objective. With sparkles on, blue glints appear around the shared gear. Ground sparkles keep their usual color.

## 0.1.0-beta.44 · December 24, 2026

- Shared objectives now show the two-person badge over the three dots on the world map and in OpenMap. Click any badge to highlight the remaining locations for that quest. Turn-ins keep their own icon.
- Party badges and extra map and minimap icons clear as the party finishes each objective. When only Logging Rope remains in Warsong Supplies, the other supplies no longer stay marked.
- DaylightUI's map journal keeps every quest in its original zone, even when the entire zone also appears in **Party quests**. Search shows each match once.
- The default map and OpenMap now show **Party quests** in one scrolling list. Click the heading to fold the list and reach your zones.

## 0.1.0-beta.43 · December 22, 2026

- Catch-up tooltips now count earlier quests and show known follow-ups beyond the last step your party holds. Hold **Shift** to reveal the earlier quests with their original step numbers.
- On the Rot and Regret path, the list now includes **Forlorn Necklace** before anyone picks it up. The expanded view starts at **Strange Pylons** and shows all 12 steps.
- When a teammate turns in an intermediate quest, the tooltip names the quest they finished. Extra steps in the tooltip leave tracking, priority and turn-in reports unchanged.

## 0.1.0-beta.42 · December 22, 2026

- Party tooltips use objective names from the game or Questie when a teammate sends only counts and the targets can be matched.
- Each quest in a catch-up chain now uses Questie's title colors and level tags. The player on each step appears beside it, including **You** on a later step.
- Multiple teammates on the same step appear as a count. Hold **Shift** to see their names and ranking details such as distance and average party level. Urgent timers and minimum-level warnings stay visible.

## 0.1.0-beta.41 · December 22, 2026

- Nearby party objectives use your Questie, pfQuest or Custom minimap icons, even with world map icons off. The minimap now checks locations beyond the six world map samples.
- QT checks each map separately, fills in missing icons and removes its extra copy when Questie's returns. It retries when map coordinates load late.
- Hovering a blue badge keeps the glow on the world map. The minimap uses Questie's usual distance, size and edge settings.

## 0.1.0-beta.40 · December 22, 2026

- Party badges now highlight the visible Questie, pfQuest or Custom objective icons. Each glow follows its icon when you zoom in OpenMap. Removed the changing area outlines.
- With Blizzard icons alone or no visible match, only the centered party badge lights up.
- Hovering a quest in the Questie tracker or map log also highlights matching extra world map icons when WoW's badges are off.

## 0.1.0-beta.39 · December 22, 2026

- Hover or focus a party badge to see a tight outline around each nearby group of targets. The map stays visible inside the outlines, and distant camps stay separate.
- QT uses the positions of Questie and pfQuest objective icons when available. For objectives without icons, it uses known locations from QuestieDB or the last recorded objective pin.

## 0.1.0-beta.38 · December 22, 2026

- The world map and OpenMap now show a centered blue two-person badge at the original objective location. Blizzard's own objective or turn-in keeps the spot until it moves or disappears.
- **Show Quest Object Sparkles** now uses WoW's effect on lootable objects. It works with the gear turned off. The game also applies it to quest givers.
- The gold gear marks only objects you still need. Removed the party-only object setting and command. Party map badges still show where teammates need help.

## 0.1.0-beta.37 · December 22, 2026

- Fixed a flash in Questie's tracker when entering a dungeon or updating an objective. Lines such as **Party total 0/2** now reappear in the same frame as the personal count.

## 0.1.0-beta.36 · December 22, 2026

- **Next for party** and other notes under quest titles now use their own text on the same Questie button. ForeverQuestTint can update its marker without picking up the party note as part of the title.
- `/qtg status` shows the installed versions of Questie Together, Questie and ForeverQuestTint when available. These details stay local.

## 0.1.0-beta.35 · December 22, 2026

- Fixed repeated **Next for party** and progress lines when ForeverQuestTint marks a quest in Questie's tracker. The infinity marker stays beside the quest title.

## 0.1.0-beta.34 · December 22, 2026

- Party tooltips now show one row per player under each shared objective. Full names appear on the left and individual counts line up on the right. Players stay in the same order, even when their counts match or they finish.
- Removed the yellow highlight from individual objective progress lines. The tooltip still identifies the suggested quest, and completed counts stay green.

## 0.1.0-beta.33 · December 22, 2026

This release includes the compact party tooltips from local build 32. See [what changed since Beta 31](docs/beta.33.md).

- Fixed missing final pickup notifications on single-item quests such as **Changing Tastes** when a teammate without QT finishes. If WoW replaces the last counter with a completion line or Questie supplies the final count, the toast can now show `20/20 *` and **+1**. This does not send a chat message or mark the party ready.
- If a pickup also makes everyone ready to turn in, the party bar finishes at the item total. A separate readiness notification still counts players.

## 0.1.0-beta.32 · Local build

- Tracker and party map tooltips list teammates once when the same players need every objective and their counts match. When progress differs, each objective shows who still needs it.
- Lists use short names and an ellipsis for long first names. If two names would look alike, QT keeps both full names. Right-click the quest and open **Party progress** to see everyone's full name and counts.

## 0.1.0-beta.31 · December 21, 2026

This release includes local builds 27 through 30. See [what changed since Beta 26](docs/beta.31.md).

- Settings now apply across characters on the same WoW account. Restart WoW and log in first on the character whose preferences you want to keep. Use `/qtg import` to review a different character's old choices.
- Added optional icons and sparkles on nearby quest objects. Gold means you need the object and blue means only a teammate needs it. Use `/qtg objects preview` to try both styles. The markers leave friendly NPC nameplates alone.
- Added **Party chat** settings for your own objective completions, group completions and turn-in readiness. QT can announce in regular party chat even if Questie's outgoing announcements are off. Use `/qtg chatpreview` to see private examples.
- QT gives a confirmed group result priority over your own line. When several QT users see the same completion, they coordinate one sender. Players using QT see a compass on the new messages. Players using only Questie see its quest icon.
- Older **Add Party Progress** settings keep adding counts to existing Questie messages. To let QT send your personal completion messages independently, enable **Announce Personal Objective Completions** or type `/qtg announce on`. The previous party completion setting carries over to both group options.

## 0.1.0-beta.30 · Local build

- Fixed quest object markers forcing nameplates onto friendly vendors and quest givers. QT now requests an object icon only when WoW selects a quest object you or a teammate still needs.

## 0.1.0-beta.29 · Local build

- QT now shares settings across characters on the same WoW account. Restart WoW and log in first on the character whose preferences you want to keep. This includes chat, automatic quest sharing and acceptance, icons, sparkles and the default UI notification position.
- To use a different character's old setup, log into that character and run `/qtg import`. Review the chat and automatic sharing choices, then use `/qtg import confirm` to replace the shared settings.
- Quest progress and past turn-ins still belong to each character. DaylightUI keeps notification placement in its selected profile.

## 0.1.0-beta.28 · Local build

- Added **Announce Party Completions**. Type `/qtg partycomplete on` on each character you want to use it with. It defaults to off, independently of `/qtg announce` and local notifications.
- If you finish first, QT can post one party chat message when everyone finishes the objective. When the last credit also makes everyone ready to turn in, QT announces readiness instead.
- Participating QT users coordinate a single sender. WoW can confirm counts for Questie-only teammates. Missing counts and cached Questie reports alone never trigger a message.

## 0.1.0-beta.27 · Local build

- Try `/qtg objects preview` for a local sample, then `/qtg objects on` to enable icons and sparkles on WoW's current interaction target. Both effects are optional and off by default.
- A gold gear marks a quest object you need. A blue two-person icon marks an object only teammates need. The matching sparkles can be enabled separately.
- Use `/qtg objects status` if a marker is missing. WoW must still expose a nearby interaction target and its nameplate after you finish.

## 0.1.0-beta.26 · December 20, 2026

- Added **Add Party Progress to Questie Announcements**, off by default. Use `/qtg announce on` to include a count like **Party 12/16 via Questie Together** in Questie's existing party message when you finish a shared objective.
- Questie controls when to announce. QT leaves the message alone if WoW can't verify everyone's progress or the extra text won't fit.

## 0.1.0-beta.25 · December 20, 2026

- Fixed missing sword and bag icons on nameplates and the target frame when only a teammate running Questie reports an unfinished objective. This also works if you turned in the quest before grouping. A gray glow and a question mark indicate unverified progress.

## 0.1.0-beta.24 · December 20, 2026

This release includes local builds 14 through 23. See [what changed since Beta 13](docs/beta.24.md).

- Notifications now show separate **Party** and **You** bars, class-colored contributor names and a gain badge. Turn off **Show Personal Progress** to keep just the party row.
- When you advance both bars, the party bar starts as yours reaches its new count. Each completed bar shimmers and earns its own green check. DaylightUI's motion setting applies throughout.
- Full event counts such as `2/2 *` on **Vorsha the Lasher** now turn green. The asterisk still flags partial information. Quest turn-in readiness requires separate confirmation.
- Use **Test notification** to cycle through six local examples or try `/qtg toast finish` to see both checks in sequence.

## 0.1.0-beta.23 · Local build

- **Party** and **You** now have separate green checks beside their counts. Each new check pops into place with a brief glow as its bar fills. If you finish both rows together, your check appears first and the party check follows a tenth of a second later.
- The portrait keeps the gain badge. Checks you already earned stay still, and DaylightUI users with motion off see the final checks immediately.
- Try `/qtg toast finish` for both checks, `/qtg toast kill` for personal completion or `/qtg toast ready` to watch the party finish after you.

## 0.1.0-beta.22 · Local build

- Added `/qtg toast complete` to preview the last pickup for an objective and `/qtg toast finish` to preview a final kill that makes the party ready to turn in. Both include the **+1** badge. Use `/qtg toast ready` to compare a turn-in update without a new gain.
- **Test notification** now cycles through all six previews in Questie, WoW and DaylightUI settings.

## 0.1.0-beta.21 · Local build

- A thin bright edge follows each moving bar. Only the new progress lights up, then fades to the usual color. When your contribution advances both bars, **You** moves first and **Party** follows a tenth of a second later.
- A single diagonal shimmer crosses a bar when it reaches its goal. The personal effect is softer. Unchanged bars stay still, and turning off DaylightUI motion shows the final counts immediately.
- Try `/qtg toast mine` for your own loot or `/qtg toast` for a teammate's. Both examples are available from **Test notification**.

## 0.1.0-beta.20 · Local build

- The glow now lights the front of the icon border and pulses for the full notification. A transparent center keeps the artwork clear, and the gain badge stays on top.
- Green completions pulse slightly faster than regular progress. DaylightUI's motion setting still lets you keep the light steady.

## 0.1.0-beta.19 · Local build

- The notification icon now has a soft glow that fades to transparent at the edges. It brightens and expands as the party makes progress. Green completion notifications get a second, softer pulse.
- Your own gains also highlight the icon itself. Turning off DaylightUI motion keeps the glow still.

## 0.1.0-beta.18 · Local build

- Added space between the notification icon and text in both skins. Questie's glow is smaller and softer, and the DaylightUI flash stays inside the icon column.

## 0.1.0-beta.17 · Local build

- Kill notifications show who earned credit. A shared kill gets one **+1** badge even if several players earned credit or the party bar stayed put. You can still see who needs more kills in the tracker.
- Green objective completions and **Ready to turn in** use the full line for the result. They omit player names and keep the badge only when an item or kill just counted.

## 0.1.0-beta.16 · Local build

- The **Party** bar is now more than twice as thick as **You**, with a larger count and more room between rows. Both bars keep the same width.
- Item gains appear in a badge on the lower-right corner of the icon. Two simultaneous pickups show one **+2**, even when the quest becomes ready to turn in. Contributor names stay beside the objective in class colors when available.
- Try `/qtg toast` to see Mira's mage color and the **+1** badge. DaylightUI uses its own accent and respects the motion setting.

## 0.1.0-beta.15 · Local build

- Questie and DaylightUI notifications now give **Party** and **You** separate rows. Each count sits beside its own bar. The bars have more space between them, and the white glow at the end of the party bar is gone.
- The completion check stays beside **You**. Try `/qtg toast` to compare a party at `12/18` with your own `2/6`.

## 0.1.0-beta.14 · Local build

- Objective notifications now show a thin personal bar and your count beneath the party total. When you finish, your bar turns green and a checkmark stays beside your count as teammates make progress. **Show Personal Progress** is on by default.
- Your icon briefly lights up when you contribute. Class-colored names identify contributors, and simultaneous pickups share one notification. Quests only a teammate has show just the main bar.
- A full count such as `2/2 *` now turns green for events like **Vorsha the Lasher** as well as items and kills. The asterisk still marks partial data. Turn-in readiness requires separate confirmation.

## 0.1.0-beta.13 · December 18, 2026

- Completed item and kill counts turn green on Questie and DaylightUI trackers, notifications and map tooltips. If three players finish Serpentbloom while two other quest holders have unreadable counts, the toast shows `30/30 *` in green with **3 done, 2 unknown**. Quest readiness still requires confirmation. See the [beta notes](docs/beta.13.md).

## 0.1.0-beta.12 · December 18, 2026

- Pin several quests at once on the Questie or DaylightUI tracker and map quest log. Each gold pin toggles independently. The three dots still select a single navigation target.
- Find all your current pins under **Pinned quests** in `/qtg`, including quests hidden by your area filter.
- **Sync Party Pins** shares changes per quest. Two teammates can pin different quests at the same time. Update everyone to Beta 12 for the full list, or turn off sync for private pins. See the [beta notes](docs/beta.12.md).

## 0.1.0-beta.11 · December 18, 2026

This release includes local builds 4 through 10. See [what changed since Beta 3](docs/beta.11.md).

- Fixed dungeon party totals that missed teammates visible in Questie's tooltip. With five players on Serpentbloom, four at 0/10 and one at 2/10, the tracker now shows **Party total 2/50**.
- Verified WoW counters can fill gaps when a teammate's quest list is missing or delayed. If only three players have readable counts and the others are unknown, the tracker labels the subtotal **3 players 2/30 \***.

## 0.1.0-beta.10 · Local build

- Marks under the sword and bag on nameplates and the target frame follow Blizzard's compact party frames and DaylightUI's role sorting. Your mark moves with your role. If DaylightUI hides your own frame, your mark stays first.

## 0.1.0-beta.9 · Local build

- Wailing Caverns quests now appear in **Party quests** in the entrance cave, including the Cavern of Mists. This works when WoW reports the Kalimdor map before you cross the instance portal. The entrance by itself does not trigger automatic quest offers.

## 0.1.0-beta.8 · Local build

- Click the silver pushpin beside a party quest on the tracker or in the map log to keep it first. Click the gold pin to clear it. The three-dot button controls your own navigation independently.
- Teammates with **Sync Party Pin** enabled share one goal. Anyone can change it, including for quests held by a single teammate. Hover the pin to see who chose the goal. Turn off syncing in tracker settings for a personal pin.
- Questie and DaylightUI keep each player's zone filters, quest watches and navigation target. Older clients ignore the new pin messages.

## 0.1.0-beta.7 · Local build

- While grouped, focusing a quest on the map or tracker pins it at the top of **Party quests**. Clearing focus restores the normal ordering. Pinning an accepted quest from the party menu also updates navigation.
- Click a blue three-dot party marker to focus it. The marker turns gold and its search area stays visible. Click again to clear it. Right-click for party actions, or Shift-click in OpenMap's stitched view.
- Focusing a quest only a teammate holds leaves your personal navigation target and watch list alone. The default map's party list returns to page one when you pin a visible quest.

## 0.1.0-beta.6 · Local build

- Nearby sorting now includes local quests in **Party quests** even when you are the only holder. Standing beside Wenikee Boltbucket with the delivery ready moves it above ordinary objectives. Pins and urgent timers still come first.

## 0.1.0-beta.5 · Local build

- Questie's tracker and QT's party map pins now show one row per objective with the party count on the right. When progress differs, look below that objective for the players who need credit.
- Completed totals turn green. The map footer now reads **Estimated search area**. Questie's original title, sharing shortcut and quest chain details stay available.
- The tracker keeps Questie's original progress lines when the game restricts them, another addon has extended the tooltip or a newer count hasn't synced yet.

## 0.1.0-beta.4 · Local build

- While grouped, quests in your current area now appear in **Party quests** even when you're the only one who has them. This includes Torek's Assault in Ashenvale.
- Questie and DaylightUI keep the original quest controls and tracking filters. A quest appearing in the group does not give other players credit or trigger an automatic offer.

## 0.1.0-beta.3 · December 18, 2026

- Quests only your teammates have now use your character's difficulty colors in both the Questie and DaylightUI trackers, including quests you already turned in.
- DaylightUI respects custom title colors. Questie keeps its special quest colors and level tags. Uncached quests can use their known level even when nearby sorting is off.

## 0.1.0-beta.2 · December 18, 2026

- Recover when Questie loads late or its startup callback is unavailable. QT waits for Questie's ready signal before starting party features.
- Keep party progress on a visible Questie tracker if DaylightUI cannot attach or redraw. DaylightUI settings can load even if the optional icon is unavailable.
- Added checks covering four-part hotfixes, development builds, missing release labels and delayed startup.

## 0.1.0-beta.1 · December 18, 2026

- First public beta for WoW Forever. Track individual drops, missed kill credit and chain progress directly in Questie or DaylightUI.
- See which teammates still need an objective on the map and nameplates. Pin a quest or follow nearby work the group can complete together.
- Automatic sharing and acceptance each require opting in. Use `/qtg preview` to explore the tracker on your own.
- This beta carries forward the alpha.35 gameplay code. GitHub releases now include a validated addon ZIP and a publishing workflow for CurseForge.

## 0.1.0-alpha.35 · December 18, 2026

- Party quests now move down the list when an online teammate is too low to pick one up. Hover to see the player's name and the minimum level. A pin, an urgent timer or an immediate personal hand-in can still take priority.
- QT checks actual character levels even while standing still. The quest returns to normal ordering when the last waiting player reaches the minimum. Existing sharing preferences and prerequisite checks still apply.

## 0.1.0-alpha.34 · December 18, 2026

- Added **Prioritize Nearby Quests**, on by default in Questie, WoW and DaylightUI settings. Both trackers use the same order. Pins stay first, followed by urgent timers, immediate personal hand-ins and nearby party work.
- Check each holder's unfinished objectives, including remaining kills and drops after your own turn-in. Hover for estimated yardage. Movement updates use cached locations and send no extra party messages.
- Use average party level, known group size requirements, missed credit and nearly finished objectives to choose between tasks. The existing catch-up and shared preferences still apply. Turn off nearby ordering to restore the previous behavior.

## 0.1.0-alpha.33 · December 18, 2026

- Show teammates' local quests in the Questie and DaylightUI trackers and map journals, including quests you handed in during an earlier session. See who still needs credit and their progress. Prior completions use no quest slots and no longer offer **Ask party**.
- Extended **Auto-Share Local Quests** to cover existing logs, new members, area changes and new pickups. **Auto-Accept Party Quests** is independent. Existing preferences carry over and both options default to off.
- Coordinate one sender per quest in fully synced private parties. Each member needs an updated QT client and at least one sharing option enabled. Questie-only and mixed groups keep manual sharing.
- Check eligibility on each receiving character. Pause during combat and open dialogs, wait for responses, and avoid repeating declined or abandoned offers. Run `/qtg status` to check automatic sharing.

## 0.1.0-alpha.32 · December 18, 2026

- Fixed the default WoW and OpenMap **Party quests** summary skipping shared quests already in your log. It lists eligible accepted quests first and preserves the original zone entries for tracking and quest actions.
- Recheck missing shared quests against WoW's party membership data, even when a teammate's sync appeared complete. Reported counts and turn-ins take precedence. The tracker retries a skipped quest when Questie finishes loading it or its tracking filters allow it again.
- Check the accepted quest's local zone heading and known delivery destinations when Questie files a quest elsewhere. Keep dungeon work separate from the outdoor entrance.
- Added tracking hints in the party summary and a per-quest check such as `/qtg status 442` for **Assault on Fenris Isle**. The check reports the current party data and tracker filters.

## 0.1.0-alpha.31 · December 18, 2026

- Renamed **Fill Missing Party Map Icons** to **Show Extra Party Quest Icons**. The same saved switch controls all QT map additions across WoW, Questie and DaylightUI settings.
- Added Blizzard-style party badges and estimated search areas on the world map and OpenMap. They follow WoW's **Quest Objectives** setting independently of Questie's icon theme and map switches. Both layers can appear together.
- Kept known objective locations while another player still needs the quest, including after an early turn-in. QT leaves native markers alone and labels finished objectives on its own Questie tooltips.
- Added separate Blizzard and Questie map information to `/qtg status`.

## 0.1.0-alpha.30 · December 18, 2026

- Fixed a timing bug that could remove another quest's markers during a Questie redraw. QT now keeps its extra markers separate from Questie's frame pool and quest list. It removes only its own markers.
- Limited extra markers to the **Questie**, **pfQuest** and **Custom** objective icon themes. Switching to Blizzard or disabling icons cancels pending draws. The world map and minimap switches work independently.
- Kept personal objectives above overlapping party markers and fixed focus cleanup. QT now checks Questie's tracking and focus filters before adding markers, including multi-target kills.

## 0.1.0-alpha.29 · December 18, 2026

- Fixed shared quests disappearing from DaylightUI's tracker when their zone or **Ready to turn in** heading was folded. **Party quests** has its own fold. DaylightUI's watch, area and combat filters still apply.
- Moved **Party quests** to the top of DaylightUI's journal. Accepted shared quests, pins and catch-up steps keep their normal controls. Quests only your teammates have follow in the same section and take no log slots.
- Fixed local item quests dropping out of the party list when Questie knew the drop source but hadn't populated the objective's map markers.
- Added DaylightUI tracker details to `/qtg status`, including the party count, collapsed headings and active filters.

## 0.1.0-alpha.28 · December 16, 2026

- Fixed full objective counts staying gold when a dungeon group had missing quest logs or cached Questie counts. Once all known holders report completion, the toast turns green and says **Reported complete**. The asterisk stays visible for limited data.
- A known holder with missing credit still prevents a green toast. **Ready to turn in** still requires verified readiness.

## 0.1.0-alpha.27 · December 16, 2026

- Added **Fill Missing Party Map Icons** to Questie, Blizzard and DaylightUI settings. It defaults to on. Unfinished objectives from QT peers can now appear on the map and minimap even when the peer untracks the quest or you finish first.
- QT reuses Questie's icons, spawn data and focus controls. It can recover missing multi-target kills and item sources, shows teammates' progress on hover and removes its markers when native ones arrive. Use `/qtg status` to check coverage.
- Verified that the alpha.26 green completion fix also covers shared kills at `8/8` and a late player catching up. Added regression tests for both cases.

## 0.1.0-alpha.26 · December 16, 2026

- Fixed simultaneous pickups showing the normal progress color at a confirmed `2/2`. Questie and DaylightUI now show **Objective complete** in green even if quest readiness arrives later.
- A turn-in update that arrives while the final objective notification is visible no longer triggers a second notification. Partial or cached totals marked with an asterisk keep the normal progress color.

## 0.1.0-alpha.25 · December 16, 2026

- Added green checks for completed objectives and silver question marks for unknown progress under nameplate and target icons. Solid class colors show who still needs credit. Dark gray marks indicate no matching quest.
- **Show Checks and Question Marks** is enabled by default. Turn it off to restore the previous lines. Both styles support up to five players in party order.

## 0.1.0-alpha.24 · December 16, 2026

- All party marks under the sword or bag now have equal width on nameplates and the target frame. A thick gray line means progress is unknown. A thin gray line means no matching quest when class colors are enabled.

## 0.1.0-alpha.23 · December 16, 2026

- Added **Only Show Local Party Quests**, enabled by default. The tracker, map journal and next quest suggestion follow the player's current zone or dungeon. Normal Questie headings still hold your other accepted quests.
- A nearby open objective or turn-in can qualify a quest filed elsewhere. Dungeon entrances alone do not qualify. Traveling preserves pins and party progress.
- Use **All party quests** in `/qtg` to see every area or `/qtg status` to check how many shared quests match your location.

## 0.1.0-alpha.22 · December 16, 2026

- Fixed a collapsed zone heading hiding the map's **Party quests** section. The scanner checks the quest count and can verify individual missing quests even during a partial scan.
- Recheck shared quests after travel and retry temporary gaps in the quest log or party roster. WoW can confirm a shared quest omitted by an incomplete teammate update. Counts from a direct update still take precedence.
- Added the number of quests read from your own log to `/qtg status`.

## 0.1.0-alpha.21 · December 16, 2026

- Added **Keep Finished Party Chains**, enabled by default. When a friend turns in a quest you were catching up to, your current tracked step stays below active shared quests. The tooltip lists the remaining steps and names the friend who finished.
- Following a chain requires two updated clients and a confirmed turn-in from the friend. Questie Together remembers the chain only during the current party session. Finishing or abandoning the chain clears it.

## 0.1.0-alpha.20 · December 16, 2026

- The **Quest chain** tooltip now lists the remaining prerequisites in order and shows which quest you'll join your friend on. Ready quests stay on the list until turn-in.
- Repeated titles show their turn-in NPCs when Questie has a single destination. Quest IDs distinguish steps when the NPCs are missing or identical.
- DaylightUI's tracker now shows the same chain and confirmed past turn-ins on hover.

## 0.1.0-alpha.19 · December 16, 2026

- Hover a map objective, tracker quest or map log entry to see who has already turned it in. This works with Questie, Blizzard map pins, OpenMap and the DaylightUI journal. Confirmed turn-ins also use the dim completed mark on nameplates.
- Both players need this update for past turn-ins. **Report Past Turn-ins** is on by default. Only confirmed matches for active party quests are sent. Repeating quests are excluded. Older versions keep their usual progress sync.

## 0.1.0-alpha.18 · December 16, 2026

- Fixed catch-up marks on nameplates and the target frame. A teammate on a verified later quest now gets a dim class-colored line for required earlier steps, even with a partial quest log.
- For friends using Questie alone, the addon checks with WoW before using a reported later quest. Another unfinished objective for the same mob and icon still lights that player's line.

## 0.1.0-alpha.17 · December 16, 2026

- Replaced the square border around bag and sword icons with a soft glow behind Questie's artwork on nameplates and the target frame.
- Party marks now use class colors by default, with a bright line for needed credit and a thin, dim line for completed credit. Up to five marks stay separated at small icon sizes. Your mark is on the left, followed by party slots 1–4.
- Turn off **Use Class Colors for Party Marks** in WoW, Questie or DaylightUI to restore the original mark colors.

## 0.1.0-alpha.16 · December 16, 2026

- Added **Settings → AddOns → Questie Together** alongside Questie's **Party** tab.
- Added **General → Plugins → Questie Together → Open** in DaylightUI. The optional settings plugin comes in the same ZIP and works with DaylightUI's core alone.
- All three menus use the same per-character preferences. New controls cover tracker and notification previews, notification placement, the party quest list, refresh, sync status and canceling queued offers.

## 0.1.0-alpha.15 · December 16, 2026

- Added **Questie Together notifications** to DaylightUI's **Unlock Frames**. Drag, snap, resize and reset the toast with DaylightUI's own controls. DaylightUI saves the result in the active profile.
- Added a draggable toast to the default HUD **Edit Mode**. Each drop saves the position for this character. Right-click the sample to reset it.
- Both editors work while solo. Live alerts remain click-through, and a roster change leaves the editor open.

## 0.1.0-alpha.14 · December 16, 2026

- Moved **Required for …** below the last visible objective in Questie and DaylightUI. Per-objective progress stays with the relevant count.
- Moved **Not on quest** rows below the objective list in Questie's tracker tooltip. The player colors, share shortcut and Quest chain section stay intact. Protected tooltip rows keep their native order.

## 0.1.0-alpha.13 · December 15, 2026

- Earlier steps in the tracker now name the later quest, for example **Required for Stolen Booty**. A teammate's quest without counts says who has it.
- Tracker and quest log tooltips explain the chain in one sentence. When only one player has the earlier quest, the tooltip skips redundant party totals and keeps any objective counts with their labels.
- Added the recommendation to matching Questie map objectives and the chain explanation to the optional DaylightUI journal.

## 0.1.0-alpha.12 · December 15, 2026

- Added automatic DaylightUI styling to progress, turn-in and share notifications, including previews and the draggable sample. Fonts, accents and motion settings follow DaylightUI's core even with its Quests module disabled.
- Preserved the existing Questie appearance when DaylightUI is unavailable or incompatible. Both styles use the same saved position and 18% default.

## 0.1.0-alpha.11 · December 15, 2026

- Set the default center of the newest notification to 18% from the top. Existing custom positions are preserved.

## 0.1.0-alpha.10 · December 15, 2026

- Moved the default notification center to 15% from the top. Saved positions stay in place until you use `/qtg reset`.

## 0.1.0-alpha.9 · December 15, 2026

- Centered the newest notification 25% down from the top of the screen by default. A second notification stacks below it when the top edge is too close.
- Added **Move notifications** in the party menu and `/qtg move`. Drag the sample to save a position for this character. Live notifications stay click-through. Use `/qtg reset` to restore the default position.

## 0.1.0-alpha.8 · December 15, 2026

- Replaced plain status text with framed, click-through notifications above screen center. The cards use Questie's fonts, Journey artwork and objective icons, with the actual item icon when available.
- Added animated party progress, a missed-credit reminder, green turn-in confirmations and blue share requests. Nearby gains on the same objective still combine.
- Added `/qtg toast`, `/qtg toast kill` and `/qtg toast ready` for local previews while solo or grouped.

## 0.1.0-alpha.7 · December 15, 2026

- Grouped shared tracked quests above the normal zones under one collapsible **Party quests** heading in Questie and DaylightUI. WoW or Questie can confirm a shared quest even if only one player uses Questie Together.
- Kept the original quest rows, levels, item buttons, focus controls and progress lines. Pinned teammate quests and catch-up steps use the same heading.
- Enabled grouping by default. Use `/qtg section off` to return to normal zones while keeping party progress visible.

## 0.1.0-alpha.6 · December 15, 2026

- Added WoW party objective counts when teammates have no direct Questie Together connection. If only quest membership is known, one **Shared with** line replaces repeated warnings. Partial totals identify how many players contributed counts.
- Corrected direct party sync on Forever when the client supplies an empty realm name. Added source and message diagnostics to `/qtg status`. Manual resync can now request a Questie refresh.
- Removed restricted frame measurements from nameplate and target markers. Matching WoW counts now support the colored marks.

## 0.1.0-alpha.5 · December 15, 2026

- Added color borders and per-player marks to Questie's kill and loot icons on nameplates and the target frame. A matching symbol remains visible when only teammates still need credit.
- Kept personal drops separate from kill credit on the same creature. Limited reports show gray when a confirmed player still needs credit.
- Added the color key and a toggle under **Questie → Party → Tracker** and the command `/qtg nameplates off`. The feature follows Questie's icon controls and stays off in solo preview and Forever instances.
- Added tests for objective sources, recycled plates, partial party data, DaylightUI quest art and Questie's own nameplate code. Live party testing is still pending.

## 0.1.0-alpha.4 · December 14, 2026

- Added Questie's level formatting, difficulty colors, focus button and red minimize/expand controls to preview and party-only tracker entries. Existing accepted quests keep their usual controls.
- Added map and minimap objective hover totals, missing-credit hints and map focus for party-only quests with tracked markers.
- Added a collapsible, paged **Party quests** section to the map quest log and progress summaries to existing shared quest tooltips. Added support for DaylightUI's optional journal.
- Isolated sample levels and focus from real quest IDs and personal focus. Added an optional local Questie test mode. Live gameplay checks are still pending.

## 0.1.0-alpha.3 · December 14, 2026

- Separated personal credit and party progress into two lines in Questie and DaylightUI. Item totals say **Party total**. A missed kill shows who needs more credit. Hover or right-click for all the numbers.
- Stopped repeating matching kill counts and naming a single player when several are tied for the least credit.
- Matched the preview to Questie's count-first objective style. Kept the three actionable examples in the tracker and moved the later chain step to the menu.
- Added checks for the narrow tracker, long names, changing row heights, tied credit and DaylightUI progress bars.

## 0.1.0-alpha.2 · December 14, 2026

- Moved party counts onto Questie's existing objective lines. The quest title carries the group count when the main objective is hidden. Removed floating badges, the suggestion card and the comparison window.
- Added summaries to Questie's tooltip and **Party progress** to its right-click menu. The **Party** tab in Questie now holds the display, priority and sharing settings.
- Moved the solo preview and suggested quests missing from your log inside the tracker. Progress alerts use the game's status messages through Questie.
- Added inline progress and party actions to the optional DaylightUI tracker. Preserved the previous visibility preference and retired the badge position setting.
- Added tests for native menus, settings, layout changes, row reuse and restoration. Live game checks remain open.

## 0.1.0-alpha.1 · December 14, 2026

First local alpha for WoW Forever.

- Added party badges, a suggested quest and a comparison panel for Questie and the optional DaylightUI Quests tracker.
- Added independent item quotas, shared kill progress, per-member counters, late-player indicators and grouped local notifications.
- Added chain catch-up and shared-first ordering, pinning, filters and solo preview.
- Added party sync, limited Questie-only fallback, manual requests and offers, independently selectable automatic sharing and acceptance, and diagnostics.
- Added Lua 5.1 tests and reproducible ZIP packaging.

Live multiplayer and layout verification is pending. This build has not been published.
