# Fix 2, L4: quest variety (ST-11)

Worked only in /home/claude/wt_code. Godot was not run. Every edited .gd passes `gdparse` (all of core/story checked), and
`tools/lint.sh` prints no LINT line.

## Files

- core/story/quest_chains_regions.gd, quest_chains_regions2.gd, quest_chains_regions3.gd: read in full. Reshaped (a script
  reordered the step dicts and remapped pickups, `alt` keys and `qat:` starts; prose is hand-written).
- core/story/quest_chains_favours2.gd: read in full. Reshaped.
- core/story/quest_chains_doors.gd: read in full. The payoffs are folded in.
- core/story/quest_chains_door_payoffs.gd (+ .uid): read in full, then DELETED (its content now lives in quest_chains_doors.gd).
- core/story/quest_chains_added.gd: PayoffQ removed from FILES.
- core/story/quest_book.gd: start() stamps `"v"` (the task's `shape`); doc line for "v". Read lines 1-190 and 536-640.
- core/story/quest_migrate.gd: NEW, the versioned migration.
- core/util/state_migrate.gd: one preload and one call (QuestMigrate.run). Nobody else owns it; I edited it only to hook the call in.
- zz/quest_migrate_test.gd and .tscn: NEW.
- Also read: quest_runner.gd (step kinds), verb_kit.gd, verb_world.gd (header), quest_chains.gd (audit, step_text), the save path in
  autoload/travel.gd (load_game, lines 434-500), ui/quest_offer.gd and ui/quest_log.gd (where `outcome` is read), dialogue_db.gd audit.

## Findings

| # | Status | What |
|---|---|---|
| ST-11a | DONE | Each of the ten regional tasks has its own shape now (table below). No two share a step sequence. New steps use the verbs that already exist (order, vigil, defend, slay); I added no new verb. The lantern legs are unchanged, and all of them have posts under the 200 m audit. |
| ST-11b | DONE | The four door payoffs are folded into their door tasks. Each door now runs visit, clues, **the choice**, the night (kept *after* the choice, so the threshold "remembers what you chose"), **the door's answer** (the old payoff conversation, now `<door>_answer` with a pickup on step 4: take it or leave it, which adds `_take`/`_leave` to the pick), then the turn-in. The rewards are joined (44 ash, three items). The `leaves`, `alt` and `outcome` fields cover all nine picks per door. An outcome is the door's words followed by the answer's. |
| ST-11c | DONE | The seven favours2 tasks no longer share one skeleton (table). The old `visit` step only said "go to where the clues are", so it is gone everywhere. In its place each task has its own middle: cart-ruts to follow, a dusk watch at the ford, a weir drawn in the eels' order, the column counted, a kneeling vigil. |
| ST-11d | DONE | Turn-in lines copied from a template ("Tell Hesper / Ardel / Penn / Jory / Elspeth / Coyle / Isolde / Brannoc / Ebba what the count came to") now say what was asked. Every regional task's place conversation used to open with the same sentence ("You have read the place, walked the way and kept the light..."); each now has its own opening line. Lanternwood's cut landing slate is kept inside that line. |
| ST-11e | DONE | Save migration (below) and a test that can fail. |
| ST-11f | NOT DONE | "Give the thinnest short tasks a reason to exist" (64 tasks have three steps or fewer). Each one needs new prose, new places that pass the placement audit, and play to judge. I did not do this blind across 64 tasks: the seven favours were the batch I could do properly. Next candidates: the slay+turnin bounties (14) and collect+turnin (6) in quest_chains.gd. |
| text | DONE | oak_memory's offer text ("follow the burners' trail ... read the hall") and last_mile's ("read what the pilgrims left at the Crossing's foot") described steps that are now gone. Both are rewritten. rim_watch's offer text mentions the watch it now has. File headers updated (dated 30 Nov). |

### Shapes (C clues, T tracks, F find, W lantern walk, V vigil, D defend, O order, S slay, P place, U turn-in)

| task | old steps | new steps | migration rule (old step -> new step; counts carry only to the same kind) |
|---|---|---|---|
| lanternwood_debt | C T F W C V P U | C T F W P U (the walk out of the wood is the task; the landing's slate is in the choice) | 0,1,2,3,4,4,4,5 |
| cairn_count | same 8 | C **O** T F W P U (stones set on the first cairns in the count's order: one, two, nine) | 0,2,3,4,5,5,5,6 |
| oak_memory | same 8 | T **V** F W C P U (the night is sat at the oak's hall door before its fire is taken; the farmhouse is read at home) | 0,0,2,3,4,5,5,6 |
| brine_road | same 8 | C T **D** F W P U (hold the Salt Ship's stern-lantern while it takes) | 0,1,3,4,5,5,5,6 |
| arches_keeper | same 8 | C T F W V P U (the night kept at the beacon; the Masons' Yard cut) | 0,1,2,3,4,4,5,6 |
| rim_three | same 8 | C T F W C P U (Brannoc's forty read at the stone; no night) | 0,1,2,3,4,5,5,6 |
| quarry_step | same 8 | C T **S** F W P U (put down 4 hollowed cutters on the last bench) | 0,1,3,4,5,5,5,6 |
| foundry_tenor | same 8 | T F W C V P U (straight to the Pits; the two fires read and kept at the forge) | 0,0,1,2,3,4,5,6 |
| rim_watch | same 8 | C **V** T F W P U (the last watch stood at the Threshold, then the walk) | 0,2,3,4,5,5,5,6 |
| last_mile | same 8 | T F W C P U (the mile walked in the dark first; read at Isolde's tower) | 0,0,1,2,3,4,4,5 |
| bet_letter | F visit C P U | F C P U | 0,1,1,2,3 |
| dorrit_ledger | same 5 | F **T** C P U (the tenth sack's cart-ruts) | 0,2,2,3,4 |
| gwyn_cob | same 5 | F C **V** P U (dusk at the ford) | 0,1,1,3,4 |
| tansy_stone | same 5 | C F P U (Tansy's road is read before the stone is fetched) | 1,2,2,2,3 (never sends a player with the pebble back for it) |
| marra_count | same 5 | C **T** P U (the column counted east; the tally-board find cut) | 0,0,0,2,3 |
| gorse_eels | same 5 | F C **O** P U (the weir's stakes drawn in the eels' order) | 0,1,1,3,4 |
| wystan_page | same 5 | C **V** F P U (kneel at dusk where he knelt, then take the page) | 0,0,0,3,4 (a page in hand is fetched again from the desk, 30 m) |
| wr_door_kings, ds_door_castellum, ds_door_witch, er_door_nave | visit C V P U | visit C P V P(answer) U | under way 0,1,2,2,3 |
| *_after (the four payoffs) | V P U | folded into the door | door done + payoff done -> door done, pick `<pick>_take/_leave`; door done + payoff at 0/1/2 -> the door task re-opens at 3/4/5 (the pick is joined at 2; the offered gear `rw` and the watch's seconds carry); door done, no payoff -> stays done; every `*_after` entry is removed |

### Migration (core/story/quest_migrate.gd)

- Saves store a task as `Travel.story.quests[id] = {s, d, p, f, n, ...}` (quest_book.gd). Travel.load_game calls
  StateMigrate.run, which now calls QuestMigrate.run(story).
- Versioning is per task: a reshaped task's data has `"shape": 2`, and QuestBook.start writes it as `"v"`. An entry with no `"v"`
  (or a lower one) was begun on the old shape and is moved once, then marked. So a save from this build is never touched, and a
  second load moves nothing. This also does not depend on the order in which `save_ver` and new games are set.
- Counts ("n", "o", "left", "lamp_post") carry only when the new step is the same kind (a lamp-post keeps its step number).
  Found clues ("f") always stay. A finished task stays finished and gets the new length.
- Known cost: a payoff that was under way re-opens its door task, so the joined reward is paid again on top of the door reward
  already paid (at most 44 ash and three items, once per old save). I accepted this rather than add reward bookkeeping to complete().

## Needs from others

- Docs (not mine): docs/r39/story_depth.md:51 describes quest_chains_door_payoffs.gd. It should say the payoffs are folded into
  quest_chains_doors.gd (the choice, the night after it, the door's answer, one turn-in). docs/STORY.md "the regions' long tasks"
  and docs/QUEST_DEPTH.md should note that the regional and favour tasks no longer share a template (shapes in the table above).
- Integrator: add zz/quest_migrate_test to tools/fast_tests.txt (it is world-free). Godot will make the new files' .uid on import.
- S4: nothing needed. I edited no file on s4_story_life.txt. village_bark_db.gd reads only picks and `qd:` of these tasks, and
  those are unchanged, so it needs no edit.

## Tests to run

- zz/quest_migrate_test (new). It builds the old-shape entry at every old step, plus done, for all 17 reshaped tasks and the four
  doors with their payoffs in every state. It checks bounds, never moving back past where the player stood, place, walk and
  turn-in landing on the same kind, counts carrying only to the same kind, idempotence, done tasks, joined door picks known to
  outcome/leaves/alt, fresh tasks marked and untouched, and the StateMigrate hook. It also fails if any two of the ten (or of the
  seven) share a skeleton again.
- quest_verbs_test, quest_test, quests_r33_test, quests_r34_test, quests_r38_test (Chains.audit and DialogueDB.audit; r34 walks
  every task through its steps, including the new order/vigil/defend/slay steps and the door answer's filtered choices).
- placement_audit_quests (the new spots, below). Also story_test, village_test, persist_test, storage_save_test, save_recover_test,
  slots_test (they reach state_migrate.gd).
- No existing test named these tasks or the payoffs (grep of zz/), so I expect none to need updating. That is not confirmed: no
  test was run.

## What to look at in the game (new spots: placed from nearby quest spots, never checked in a run)

- The Counting Cairn (495, 355): three cairns to set stones on (order one, two, nine).
- The Hollow King's hall door (252.5, 489.5): the oak's night.
- The Salt Ship's stern (320, 259.5): the defend. Check that the ship's deck or its foot is standing ground.
- The quarry's last bench (-193.5, -192.5): the slay target.
- The Pilgrims' Threshold chapel (450.6, -37.4): the rim watch's vigil, in the Rift forecourt.
- Weirford: the cart-ruts from the mill to the weir-track bend (-301.5, 83.5) -> (-295.5, 62.5). The marks are interpolated in a
  straight line, so check they are on the track and not in the water. Dusk at the ford (-273, -11).
- The east road (389, 92) -> (416, 87): Marra's column (also interpolated). The weir's stakes (-519.5..-514.5, 532..534) at
  Reedholm. Wystan's kneeling-place (-248.8, 437).
- A door: choose, keep the night, then read the door's answer on the step (take or leave) and hand in once.
