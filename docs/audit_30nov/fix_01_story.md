# Fix 01: story (ST-1 to ST-22, quest flow and fit, line-level findings, MAP-6/7/25, the camera and systems fixers' needs)

Fixer: story seat. Godot was NOT run (another agent runs the game from this tree). Every .gd I edited passed `gdparse`.
`tools/lint.sh` at the end: no LINT line (an earlier run flagged only `core/world/mount/horse.gd`, another fixer's file, since
cleared). Counts went down against the baseline (round-tag comments I touched were reworded). State: DONE (this pass).

## Findings

| # | Status | What changed (file) |
|---|---|---|
| ST-1 | DONE | `long_walk` UNWINDOWED (acts.gd); and the keep's last line `end_5` now starts it (`qs:long_walk`), so the finale runs straight on. |
| ST-2 | DONE | The window is per giver, not per zone (acts.gd WINDOW 1 "each person one thing at a time"; quest_giver.gd `_in_window` keyed on `Chains.giver`). The five long tasks and last_ringer are UNWINDOWED too. |
| ST-3 | DONE | The Third Edict's desk, three steles, vigil, `leaves` and choice pickup moved onto the ward landing (rift_way_layout.json `rift_ward_landing`, south of the ward line z -70.9, off the stair lane); the tracks' last two marks moved to the crag's door and the stair head; the vigil gets `wave_r` 2.6 so its waves rise on the 13.6 x 6.5 m landing (defend.gd now reads a step's `wave_r`). Offered at Act V (`boss:r37_hierarch`): Perrin is on the road east from the Siege Lines, and the edict is read before the Warden (quest_chains_story.gd). |
| ST-4 | DONE | `QuestMarkers.next_bell` = nearest offered/active bell, else the unlock of the nearest (no Marches-first). quest_db/peal, the keep, Brannoc and founders_peal say "asks nothing first", not "nearest". |
| ST-5 | DONE | count_below's two pins -> the Pilgrims' Landing (-77, 206.5), the Ossuary's way in (quest_chains.gd). |
| ST-6 | DONE (my files) | One geography: Hearthward's post is "the forty-first stone", with "the pilgrims' first step" the Order laid there; the real Stair-foot is the Lip of the Rift (realm_discovery subzone kept). Rewritten: Long Walk stop 1, rim_three, quarry_step, bet_letter, tansy_stone, lamp_road, the keep's end_4s, Tansy's cast line; lore_db Hearthward/road/waystone III/summit; the keep's "under the abbey, down the fen" -> "in the Ossuary, south under the Waiting Field"; Wenna's jn_9 no longer names a door in the fen; the opening's line 1; rim_watch, last_mile and last_ringer were on stale pre-Cinder-Way coordinates (some past the ward, one at the world's edge): now the Threshold forecourt, the Descent's landings, the Lip and the ward landing (iorweth_4's cast spot moved to the Lip). Other files: see Needs. |
| ST-7 | DONE | aurel_voice.gd `speaker()` = `CineLibStory.aurel_who()` (the camera fixer's rule: "A voice from the sky" until a great one is down or `rim_edict_3` read); "Her mother's order" -> "The Founder's order" (aurel_voice, wanderer_voice); "I will not call it again" cut. The keep's "their Hierarch" kept: it names the title, not who holds the door. lore_db summit text no longer names Aurel. |
| ST-8 | DONE (my files) | Canon: the Founder's great three (Hope, Patience, Homecoming) are the Fallen Bells by the Rift; the Crowns' rim bells in rim_three are now the Order's watch-bells Laud, Vigil, Ascent; Brannoc's forty for the Stair and the Hierarch's great bell; the Founder's eight for the roads. full_peal "One woke the door"; the_latch no longer says "Mother hung that door"; the Bellfall is "the Order's own bell", not an eighth (lore_db). |
| ST-9 / EN-6 | DONE | Five acts (below): acts.gd ACTS/act()/stages, the Warden after all four with `held` refusal lines naming the prayer and the voice, spine objectives `anchoress` and `crown`, the keep's `next`/`hub`/`others_1`, Brannoc's `vow_1/vow_2`, guide places and banners for every act turn (announced guided or not), ReachState act toasts. |
| ST-10 | DONE | One finale order: the Warden falls -> the sky stops -> after the ending bell (`ending_rung`) the_latch is FOUND on the dais (no trip back up) -> the keep's last talk reads it (`end_4l`) -> ONE card by the latch (THE DOOR IS SHUT/LATCHED/GONE/ON THE LATCH) -> the Long Walk starts -> verdict (latch-aware) -> credit lines -> the one credits screen (NightPanel, once, after `credits_told`). The epilogue card is gone; names_under's epilogue is conversation only and no longer says "That's the whole of it". end_3c no longer says "Nobody else is coming through it". OPENING_AGAIN line 2 and the second-night card no longer assume a latch. |
| ST-11 | SKIPPED | Varying the ten eight-step regional tasks and folding the four door payoffs into their doors is content work that changes step indices of saved tasks and needs play to judge; not safe blind. Partly helped: lantern walks now have lamp-posts. |
| ST-12 | DONE | anchor_vow is a coda after vow_cell (avail `qd:anchor_names,qd:vow_cell|...boss:r37_anchoress`, text rewritten). wf_crown hands over to Lowe: its fight step is now `q:horn_end|boss:r37_hierarch` "Find Cantor Lowe..." (step count kept for saves); horn_end opens in Act IV (`bosses:3`). wf_crown's country now opens in the Crown's own act. |
| ST-13 | DONE | verb_lantern.gd `posts`: a lit lamp lights each lamp-post it passes; a flame that dies is taken again at the last lit post (saved as `lamp_post`); posts on lamp_road x2, oak_memory, cairn_count, lanternwood_debt, quarry_step, rim_three, foundry_tenor, brine_road, arches_keeper, spire_lamps, last_mile (posts on existing lanes' vertices). quest_chains.gd audit fails any leg > WALK_LEG 200 m (all legs checked by script: none over). |
| ST-14 | DONE | Zones/stages: spire_lamps -> crags (Act II), marra_count -> saltmarket, founders_peal -> hearth; `stage:` gates on lamp_road (4), last_ringer (4; Iorweth appears then), long_round (5), salt_barrel (5); aurel_edicts Act V. Found tasks now wait for their act and their `avail` (quest_world.gd `_found`). |
| ST-15 | DONE | Thornwarden first is the act order. Dead "doors" step removed from guide_lines/guide. The keep's Abbot-first line kept: an old save can still reach it. |
| ST-16 | DONE (my files) | One Night kept in watches: Chronicle "Watch n of the night began at the fire", offer tag "(each watch)", the dailies' "every night" -> "every watch". UI's "Night %d." is a Need. |
| ST-17 | PARTLY | drain_beat.gd `staged` (true while the beat holds the tide) for the aura row and cue router to stand down: Need. |
| ST-18 | DONE | No level/ilvl numbers in spine lines; the map note names the act and the checks. |
| ST-19 | DONE (my files) | Pell's malformed say_if (village_talk_db: own start node + `do: met:pell`); names_under text; Maud's candle consistent (news, end_4, end_4m, Long Walk); Hobb grown on the Long Walk; credits line 6 conditional (`past_lines`); OPENING line 1 "nine winters". The Abbot's 1,091: Need (bone_abbot.gd). |
| ST-20 | DONE | "the Watchers' Spire" in the keep's news; wf_lights renamed "Lights on the Sorrow"; Burl's turn-in no longer says "Wat"; the quarry's Wat is Hew. The internal id `hobb` clash and Cobb Lark: SKIPPED (not player-facing / a docs name list). |
| ST-21 | DONE | reach_state.gd pressure: Acts 1.0/1.1/1.25/1.35/1.5; after the Warden 0.8 (latched 0.6, broken 0.7, open 0.9). |
| ST-22 | DONE BY THE CAMERA FIXER | cine_triggers (owed 25 s within 16 m). |
| 4.6 misfits | DONE | salt_barrel 130 -> 200 s, plinth_lamp 90 -> 135 s; ll_gate / founder_peal: their far steps now sit in their own act's country; ds_witchs_price kept (the journey is the point) and its text says so; rim_watch and last_mile off the dais and the world edge. |
| line: quest_book.gd | DONE | day_override comment; `_met_now` reads compound `cond` with `past` (boss/seal/flag/task terms); NAMES falls back to `Chains.GIVER_NAMES`; grant()'s doc moved; quest ash paid through `ItemDB.scaled_ash(a, "quest")` (systems need). |
| line: realm_discovery.gd | DONE | MAP-6: the pit hall maps to the Ossuary region's own centre (`ossuary_point()`). MAP-7: subzone `fen_door` is now "The Sinking Ground / where the crypt's overflow went under three stones" at the fen fire (id kept for saves). |
| line: ui/dialogue.gd | DONE | doc (1-9 keys, the cursor reaches the rest), SOLEMN whole words (dropped hollow / the night / mother / father), Cinzel const, `_sub.visible` only when needed, the leave key from InputSetup (CAM-30). |
| line: story.gd | DONE | a skipped opening still plays the drain; credits after the walk; the 9.5 s ending wait left (reactivity's tween, not mine). |
| line: acts.gd | DONE | errands() counts Hearthward/road tasks only; UNWINDOWED; zones. |
| line: dialogue_db / guide_lines / village_reach_towns | DONE | teach:ward once; no dead "doors"; a step entry for every spine step; "a line in it that it never had". |

From the camera fixer: (1) ST-7 rule shared: DONE. (2) `brannoc_bell` from story.talk() with its exact condition: DONE.
(3) DialogueDB brannoc `reveal` line: DONE (also the box's own opening line, once, when the scene did not play). (4) the
opening shot's skip: DONE (Cine.SKIP_AFTER/SKIP_HOLD, a 0.3 s dip to black, a 0.35 s lift); its frozen wanderer is left.
Its scene table against the acts: fall_*, bell_first, summit_ward, rift_first, aurel_summit, first_fire, maud_door: unchanged
triggers. `latch` now plays on the dais right after the ending bell (the latch is found there). `iorweth_home` comes in Act III or
later (last_ringer opens at stage 4). Town scenes can play before a town's tasks open (Act IV / V). The epilogue cards it did
not build are removed.
From the UI fixer: (1) ui/dialogue.gd: Text Scale (`TextDirector.px(26)` line, `px(23)` choices), the number caps are not
painted on a pad, the foot hint through `Foot.pick` with the live keyboard labels and the pad family's words, the solemn whole-word
test (already done, "the night" dropped): DONE. (2) quest_trail.gd `_quiet()` follows Guidance Marks (`HudPrefs.marks_in_world()`):
DONE. (3) vows.gd's 120 s re-open: core/life/progression/vows.gd is not in core/story (systems' file): Need. The grouped tip texts
in first_hour/feature_tips/guide (no longer shown) were left in place, not deleted.
From the systems fixer: (1) scaled quest ash: DONE (no scarce-item top-up added: an economy call, left to systems).
(2) acts.gd: the Deeper Night opens every stage (`ng() > 0`); the item level is a warning (`gear_warning()`, why_not no longer
refuses for gear); note() names the act; Kindling's 0..4 felled = Acts I..V holds. (3) feature_tips road line, first_hour horse
hint: DONE. (4) vow_voice "bounty" and "seals": DONE (the old two removed).

## Quest unlock trees (as implemented; `->` = opens; every giver offers one at a time; dailies, bells, found tasks exempt)

- Hearthward and the road (Act I, stage 1): keg_thief (keep, conversation) -> edda_tongs (Hild), names_yard (Abel), keg_tab (daily).
  forty_first (Joram, conversation) -> alms_loaf (Nan), tansy_stone, road_clear (daily). alms_loaf -> three_knocks (Nan) ->
  col_boots, bet_letter (+ a boss down). A fire lit -> coal_shrine (Fennick) -> hearth_ash (daily), spire_lamps (Act II) ->
  long_round (Act IV). grisel_weights, rare_head: a boss down. wenna_candle: the Abbot. pell_stitches: the Warden.
- Thornwood and fen (Act I, stage 2): thorn_door (Wyck) -> smoke_oaks, ring_heart, unpaid_toll (Hesk); ring_heart -> forty_days
  -> name_on_roll (Ione; or Act III). slow_way (Harrow, conversation) -> drowned_bell (Brannoc). names_yard -> bead_count -> count_below.
- Holds (Act I): holds_turf -> keeper_wards, bounds_beaten; keeper_wards -> keeper_heart -> keeper_leave -> oak_song (Act II).
- Moor (Act I): moor_cairns -> stumbled, fires, niches, wind; stumbled -> shrine, hennet.
- Act II (stage 3): Waiting Field field_ranks -> last, round, abbot_roll, landing_staves; abbot_roll -> cords -> names. Orchard
  buds -> press -> graft/pippin; graft -> stand. Mere lamps -> chapel -> light -> ferryman -> well_answer -> ferry. Downs:
  shepherd_strays. Crowns: rim_three (Brannoc), spire_lamps.
- Act III (stage 4, both keepers): founders_peal (Brannoc) and the eight bells; Quarry marks -> picks, cutters_pledge -> step;
  Pits slag -> moulds, clapper, pour (-> tenor), chain_count; moulds -> peal. Saltmarket: salt_sweep -> salt_widow, star_lamp,
  spire_coal, salt_barrel (Act IV); salt_widow -> pans_pan, bitter_mother; spire_coal -> bell_spire, brine_road. Anchorholds:
  anchor_names -> seventh_day; vow_cell (Tamsin) -> anchor_vow. lamp_road, last_ringer, marra_count open here.
- Act IV (stage 5, the Anchoress down): Weirford wf_wheel -> wf_watch, wf_lights, wf_crown, wf_upward; wf_watch -> bryn_iron,
  wren_gran; wf_lights -> dorrit_ledger, gwyn_cob; wf_crown -> (Lowe) horn_end. West Reach stand_down -> kings_lamp, cold_light,
  relief; kings_lamp -> fourth_stone, door_kings; fourth_stone -> gorse_eels; cold_light -> lanternwood_debt. Reedholm rh_lamps.
  Fallowmere fm_tithe -> wystan_page; Deep South water_road -> unmade, clapper, charcoal; unmade -> witchs_price -> door_witch ->
  oak_memory; clapper -> door_castellum -> arches_keeper. long_round.
- Act V (stage 6, the Crown down): Lastlight ll_gate -> ll_oil, er_ringers_candle, rim_watch; ll_oil -> last_mile;
  ringers_candle -> halter_bell, inn_slate, nave_fire, rope, door_nave; halter_bell -> cairn_count. aurel_edicts (Perrin).
  crossing_ward (keep).
- After (stage 7): the_latch found on the dais -> still_climbing, full_peal; still_climbing -> names_under. long_walk from the keep.

## The five acts (as implemented)

| Act | Name | Opens with | Countries (stage) | Spine | Ends |
|---|---|---|---|---|---|
| I | The Thorn Door | the keep (1); trust (2) | hearth, road (1); thornwood, fen, holds, moor, glade, chapel, henge (2) | arrive, first_fire, errands, thorn_seal, thornwarden | Thornwarden |
| II | The Crypt's Crown | Thornwarden (3) | ossuary, necropolis, downs, oak, well, orchard, mere, barrows, crags | oss_seal, bone_abbot | Bone Abbot |
| III | The Vow | both keepers (4) | quarry, foundry, stillwater, saltmarket, saltpans, anchorholds | peal (Brannoc's scene), anchoress | Anchoress |
| IV | The Voice | Anchoress (5) | weirford, sorrow, plinth, siege, reedholm, fallowmere, westreach, deepsouth | crown | Speaking Crown |
| V | The Door | Crown (6) | rift, summit, lastlight, eastreach | summit_seal, warden | Ascended Warden (after all four) |
| after | the door shut | Warden (7) | all (and the Deeper Night) | return, walk | the credits |

Gates: Anchoress after both keepers (level 13), Crown after the Anchoress (15), Warden after all four (18); ilvl is a warning.
The summit ward still answers to heart, crown and one bell (its carved text); the dais is what waits for the four.

## Needs from others

- Enemies/arena (core/world/boss_arena.gd): toast `Acts.gear_warning(id)` once when a great one wakes. bone_abbot.gd:223 death
  count should follow the Tally pick (ST-19). The boss emotes that teach mechanics (bone_abbot:577, hierarch_voice:248,
  ascended_warden:646, thornwarden:239) are the audit's writing note.
- UI: ui/night_panel.gd "Night %d." -> "Watch %d." (ST-16) and its header (credits come after the Long Walk now);
  ui/unit_frames.gd :158/:469 and core/audio/cue_router.gd :244-249 skip the aura icon and combat cue while `DrainBeat.staged`
  (ST-17); ui/codex.gd:331-332 the same hall remap as realm_discovery (`ossuary_point()`) and ui/minimap.gd:319
  `RealmLayout.in_ossuary` (MAP-6); ui/quest_offer.gd / the quest log show `ItemDB.scaled_ash(ash, "quest")`.
- World: realm_reaches.gd:45, land_q/reaches_q.gd:49, wayside_texts.gd:84 ("seven bells of the Stair", "the eighth bell") ->
  the Bellfall is the Order's own bell; world/areas/ossuary/oss_deep.gd:20 "from the fen door" comment; realm_layout.gd:205-206
  stale extents; realm_wayfinding.gd header (MAP-25: fen_descent ends at "the Sinking Ground").
- Docs (not mine): docs/STORY.md (shape, five acts, "either order", finale), docs/LORE.md ("abbey raised in the north", the
  summit ward paragraph, bells), docs/r39/story_quests_npcs.md "How to reach everything".
- Systems: core/life/progression/vows.gd:208-213 stop re-opening the vow panel every 120 s (the UI fixer's UI-17).
- Systems: the "scarce things where a task has none" top-up for the ash cut was not added (an economy choice).

## Hooks for cutscenes

- Act turns: `Events.boss_slain` for the four; Brannoc's bell from story.talk() (wired); the first bell (`QuestBook.bells()==1`).
- The latch: on the dais right after the ending bell (`ending_rung`; quest the_latch is found there).
- The finale: the Long Walk's five places (quest_chains_ending PICKUPS lw_*), the verdict node `credits_v`, `credits_told`
  (story.gd then opens the credits screen): a closing shot could precede the credits there.
- Lamp-posts: the progress toast in verb_lantern (no signal of its own).

## Tests to run (code_graph impact on the edited files)

story_test, acts_test, act2_test, r36_world_test, guide_test, quest_test, quests_r33_test, quests_r34_test, quests_r38_test,
quest_verbs_test, escort_defend_test, opening_test, talk_frame_test, cine_lib_test, village_test, towns_test, trail_route_test,
ui_r33_test, sound_rework_test, realm_lore_test, lore_codex_test, layout_r34_test, places_r34_test, hearth_test, boss_test,
arena_gate_test, encounters_test, crypt_r34_test; zz/placement_audit_quests (the moved spots on the Lip/landing/Threshold).
Will need updating (by design): acts_test (stages 5/6/7 are Anchoress/Crown/Warden, not a bell; WINDOW is per giver and 1; the
gear check warns, why_not no longer says "item level"; the Warden waits for all four); act2_test (ReachState.act 6 after the
Warden, pressure on the latch 0.9); r36_world_test (both keepers = act 3); story_test (after a bell: anchoress, crown, then
summit_seal; after ending_told: walk); quest tests that count turn-in ash (now x0.35: quest_test:299, quests_r33_test:252,
quests_r34_test:297, quests_r38_test:421) or expect a task offered at once that now chains (edda_tongs/names_yard after
keg_thief, coal_shrine after a fire, alms_loaf/tansy_stone after forty_first, spire_lamps after coal_shrine (quests_r33_test:309),
bead_count after names_yard, ...).

## What to look at in the game

- The ward landing: the Third Edict's desk, steles, vigil foes (wave_r 2.6), last_mile's cold lamp: all on the landing, none
  behind the ward. The Lip: the last bell's stone, Iorweth, the shoe heap. The Threshold forecourt clues and the Descent marks.
- Lamp-posts: a cold lantern at each post, lit as you pass with a flame; die and walk back to the last lit one.
- After both keepers: Brannoc's scene, then the bell, then the keep and Brannoc pointing at the Anchoress; the dais's refusal lines.
- The ending: the latch found after the bell, one card, the Long Walk from end_5, credits screen after the verdict.
- The Abbot's hall names the Ossuary; the fen fire is "The Sinking Ground"; Hearthward's first gold marks are the keep and Joram only.
