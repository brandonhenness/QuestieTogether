# Questie Together

## Product goal

Build a WoW Forever extension that lets a party answer three questions from Questie's tracker. What should we do next? Who still needs credit? Can we get the others onto this quest? Keep the player's own quest counts, map, item buttons, shortcuts and sorting intact. Put progress in Questie's existing objective text. Use its tooltip, right-click menu and settings for everything else. Support the optional DaylightUI Quests tracker with the same underlying party data. Use the [research findings](docs/research.md) to guide development.

The first deliverable is an installable alpha for parties of two to five, with reproducible local tests. The release bar includes actual multiplayer and layout checks in [the test plan](docs/testing.md). Track those separately from mock results.

## A play session

1. Start solo with no new permanent UI. A player can preview a fictional party, try the priority modes and see a sample notification without sending anything.
2. Group up. Exchange current quest IDs and objective counters privately over the party addon channel. Label peers that have limited, stale or unavailable data. Keep a player's quest log, history and chat private outside the current party.
3. Keep personal credit first and put a short party update underneath. Hover for a summary. Right-click a tracked quest and choose **Party progress** to compare members, inspect objectives, pin a quest or offer it. If the current player finishes early and Questie hides the objective, use the quest title to show who still needs credit.
4. Show who advanced a shared objective without flooding chat. A simultaneous party kill can update three individual counters and generate one notification. A late join, a reload or a departing player must never look like a contribution.
5. Default to helping a player on a verified earlier step. Let a group switch to prioritizing quests all members have. A manual pin takes precedence. Never reorder Questie itself. Explain whose step this is and which later quest it precedes.
6. Ask the party for a missing quest or offer a quest to the group. Allow a player to enable sharing newly learned quests, accepting incoming party offers, both, or neither. The default is manual. Keep the game's checks and selection intact. A share is an offer to the party. A packet from another addon cannot authorize acceptance.
7. On disband, clear peers, pending shares, pins and notifications. Share display and behavior preferences across the account. Each character keeps its own quests and completion history.

## Progress contract

Use a quest ID and objective index with matching type and target. Never join quests by title, translate a title into an ID, infer range from missing credit, or allocate imaginary credit from combat or loot events. List each active quest once in the party menu, including quests held only by peers.

| Evidence | Output and pass condition |
| --- | --- |
| Bear meat at 6, 4, 2 of 6 | **12/18**, 1 of 3 done. The other two need 2 and 4. Even a reported 9 on the first player counts only as 6. |
| Three players at 3 of 5 chickens | **3/5**, not 9 kills. One shared credit advances each member to 4/5. |
| Chickens at 5, 5, 3 | Show **Mira needs 2 more** under the personal 5/5. The tooltip and menu show group progress of 3/5 and 2/3 done. Keep the hint visible until Mira catches up or leaves. |
| One member joins late | Include their observed credit when it arrives. Change the target silently. Until then indicate incomplete coverage. |
| Mixed kill and collection | Aggregate separately. The main line calls out a missed kill even when another item is still needed. Show every objective in detail. |
| Events, emotes, different requirements or blank rows | Show confirmed completions and per-member information. Avoid arithmetic on incompatible counts. |
| Empty log, offline, stale, unfamiliar protocol, or Questie alone | Distinguish confirmed absence from unavailable information. Questie-only evidence is limited. Never claim a whole party is done on partial evidence. |
| Party member leaves or loses items | Recalculate immediately. Do not count a denominator change or correction as a contribution. |
| Turn-in or abandonment | Remove the active entry. A ready quest is still in the log. Disappearance alone cannot establish historical completion. |

## Engineering milestones

### 1. Integration and reliable comparisons

- Verify the Forever interface and inspect the installed Questie and QuestieDB builds. Use Questie's public readiness and update callbacks. Isolate guarded internal reads. Avoid copying an upstream database or modifying its configuration.
- Use one model for Questie, DaylightUI, tooltips, quest menus and alerts. Keep source observations separate from derived values. Preserve names with surnames and distinguish identical names across realms.
- Bound packet sizes, rate, reassembly, session state and retries. Check senders and protocol revisions. Discard old updates, recover after a gap, and expire stale data. Do no periodic work while solo. Expose a local status command and manual resync.
- Preserve existing click targets. Inherit tracker fonts, objective colors, level tags, focus and collapse controls. Respect hidden trackers, collapsed categories, scrolling, scaled interfaces, combat, recycled rows and Questie Zone Completion. Fall back to the party menu if a tracker interface changes.
- Extend Questie's map and minimap objective tooltips with party totals. Fill gaps with Questie's own icons for known unfinished objectives, then release them when native markers take over. Preserve map filters, the player's selected quest and the party icon limit. Keep missing quests in a separate section of the map log and transfer them to the native list on acceptance. Support the optional DaylightUI journal.

### 2. Group decisions and automation

- Use Questie's required predecessors to connect different active steps. For A → B → C, show A when a friend has A and others have C. Do not assert a required path through mutually exclusive choices, optional breadcrumbs, unsupported metadata or cycles. Avoid implying that the next quest is immediately available.
- Support per-member and per-objective inspection, a shared filter, difference spotting, pinning and quiet contribution and completion alerts. Use readable labels in addition to color. Keep the interface usable with sound off.
- Offer a bounded, cancellable native share queue. Check the log and current party again before sending. Respect cooldowns and manual overrides, avoid resending incoming party quests, and defer during combat. When Questie already accepts quests, give it control. Skip unverifiable offers and unclassified high-risk cases. No auto turn-in, automated reward choices or dialogue skipping.
- Add a Party tab to Questie's settings, an in-tracker preview, concise install instructions and a validated package containing only runtime files and the license.

### 3. Multiplayer beta gate

Run the matrix on actual Forever clients with mixed versions, a missing peer, a full log, an unshareable quest, a delayed join and a disconnected member. Check recorded counts against each client's log. Verify a complete quest, a quest that reopens, and a branch with no safe recommendation. Test both trackers with Zone Completion. Check a long party session for duplicate controls, excessive addon messages and taint or Lua errors. Record versions, evidence and unresolved gaps before promoting the build.

### 4. Extensions to evaluate after field testing

- **Offer feedback.** Where metadata supports it, give the starter and zone when sharing fails. Add selective zone or dungeon batches with per-response feedback and cancellation.
- **Coordination.** Add current-area filters, optional following of a consenting leader's pin, shared turn-in stops through Questie's existing map controls, and a tooltip for a party member's needed drops. Avoid competing map pins or a second route planner.
- **Trading and recap.** Suggest surplus only when tradeability, bag count and reservations for all active quests are verified. Keep transfers manual. Offer an opt-in session recap with confirmed turn-ins, avoiding persistent identity history by default.
- **Polish and distribution.** Check localized strings, large fonts, optional subtle audio, alternate layouts and accessibility. Verify supported versions before expanding beyond Forever. Add tag-only external distribution after real client validation and project setup.

These follow-ups are candidates for later releases. The first build's behavior and limitations are documented in [README.md](README.md).
