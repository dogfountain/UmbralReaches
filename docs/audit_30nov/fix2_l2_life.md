# Round 2, L2 (life, systems and enemies): log

Worktree: /home/claude/wt_code (fix/round2). Nothing was run in Godot or Blender. Syntax checked with `gdparse` on every file
changed; types checked by hand (no `:=` on a Variant, no `as` on a non-object, no clashing member names). `tools/lint.sh`
passes for my files (its one remaining line, quest_chains_regions.gd round_comments, is L4's).

## Files

Read in full, line by line:
- core/world/interactable.gd (62 -> 80)
- core/player/player_interaction.gd (94)
- core/life/progression/fire_spot.gd (47)
- core/world/camp_spot.gd (35, rewritten)
- core/world/roam/roam_events.gd (335)
- core/world/tavern.gd (622)
- core/world/watch/watch.gd (403)
- core/world/night_life/weather_life.gd (379)
- core/enemy/step_up.gd (70)
- core/world/realm/wonders/r39/wardens_cresset.gd (102)
- core/world/realm/wonders/r39/hermit_caches.gd (164)
- core/life/village/villager_fence.gd (new)

Read in part (only the lines named; the rest not read line by line):
- core/life/progression/kindling.gd: 1-25 and 600-650 (the spot laying). The rest of its 778 lines was not read.
- core/life/village/villager.gd (1442): 1-130, 425-460, 610-680, 700-1060, 1248-1380. Not read: the rest (walking, network, schedule).
- core/enemy/villager_boss_rig.gd: 1-80 (then deleted).
- core/enemy/clip_rig.gd: 1-45, 525-550. anchoress.gd 305-345, hierarch_voice.gd 75-172, bone_abbot.gd and ascended_warden.gd
  only the preload line and the 100-112 comment.
- core/world/realm/wonders/r39/wonder_kit.gd 70-85, wardens_line.gd 95-118, core/audio/landmark_voices.gd 50-65 and 205-235,
  core/npc/dwarf_look.gd 45 (a comment).
- core/npc/keg_scenes.gd 55-200 and core/npc/dwarf_npc.gd 1-260, 516-530 (read for NPC-12; not changed).
- docs/r39/opening_systems.md 27-30.

## Findings

- SYS-9 core/world/interactable.gd: one prompt, two actions. DONE. Interactable has `can_alt()`, `alt_text()`, `alt_interact(by)`
  and `HOLD_ALT` 0.5 s. core/player/player_interaction.gd: a press on a thing with a second action waits; released before 0.5 s
  it is the tap (interact), held 0.5 s it is the second action; walking off it, or a scene locking input, drops it. The prompt
  reads "[E]  Tend the fire · Kindling      hold: Make camp". fire_spot.gd's second action is the camp (camp_spot.gd now holds
  only the rules: `can_camp`, `text`, `begin`, as a RefCounted); kindling.gd no longer lays the separate CampSpot seat 2.4 m
  from the fire (so a lit fire shows two prompts, the fire's and the Ember Road's post, not three). player.gd untouched (998
  lines). Docs opening_systems.md updated.
- fire_spot.gd:30 comment said "resting here"; now "claiming it". DONE.
- NPC-11 roam_events.gd: the found lost pilgrim walks to the nearest Wayfarers haven within 140 m (a fire near a way, a town's
  edge node, a watch post; read from the Wayfarers node's `havens`), stops a step short, warms at a fire (else stands), and is
  freed only out of view (past 95 m, or out of the camera's frustum and past 45 m), at least 6 s after she was found. With no
  haven in reach she walks the old 40 m away from the summit. The event's LAST cut-off no longer applies once she is found (it
  freed her in view). DONE.
- roam_events.gd:259: the pilgrim knelt facing straight up the z axis (`Vector3(0, 0, -104 - z)`), not toward the summit; now
  toward `Endgame.w(0, 0, -104)`. DONE.
- roam_events.gd:165: unused `var _p := p` removed (param renamed `_p`). Two `.call("...")` replaced by typed calls (lint).
- NPC-12 tavern.gd: two gather-hour drinkers (STANDERS, at the bar's foot step at x 15.2 and 18.3, the gaps the regulars and
  their outings leave) lean on the counter as Ostrin does. keg_scenes.gd `busy` (0..1 of six Hearthward folk in at the Keg's
  door) shows one per third; each is shown or hidden only while its spot is out of the camera's view (or the camera is past
  30 m). Hidden ones are PROCESS_MODE_DISABLED (no pose, no body, no prompt area). Their rigs are prewarmed with the rest
  (`warm_start`). Named "Stander0/1" (not "Patron*", which zz/npc_shot.gd finds). DONE. Lastlight's inn: no interior to
  fill (not done; needs an interior).
- tavern.gd:345 comment "two trestle tables" (there are four). DONE.
- NPC-14 watch.gd: the Watch fights with a sword: new core/life/village/villager_fence.gd (procedural, on the villager rig):
  `fence` (a guard with the point weaving at the foe, the left fist out; each 1.7 s cycle a forehand cut from over the right
  shoulder down across the body, every other cycle a drawn-back thrust with a step in; the body twists and crouches into the
  blow, which lands at 0.62 of the cycle, the same beat watch.gd strikes on) and `downed` (beaten to one knee, the sword
  planted point down and leaned on, the left hand on the ground, head hung, breathing hard). villager.gd: two acts in the pose
  match (+9 lines), "fence" in WORK and LEGS_ACTS, "downed" in LOW. watch.gd: hold "fence" not "chop" (no more wood-chop
  sound and chips from village.chop on every cut), "downed" not the prayer "kneel", an air swish (StaffSfx "swish", -8 dB)
  on each cut. DONE with procedural poses. What would need a clip: a real cut-and-parry set with footwork, a hit react, and a
  fall to the ground and a get-up; the villager rig has no clips at all (Blender work).
- watch.gd:128, 336, 355, 359: a country's hardier watch (HP x `ReachState.watch_hp_mult`) lost the extra on a hold and a rise
  (`minf(HP, ...)`, `= HP`). Now `_hp_max`. DONE.
- WX-15: `WK.acoustic(..., door := false)` (wonder_kit.gd) passes `door` to AcousticZones; the Wardens' towers register with
  `door = true` (wardens_line.gd and landmark_voices.gd's own registration of the same towers: each tower has the plank door,
  wonder_towers.py `ward_door`). Checked the others: caves, deep halls (dungeon_kit `zone`), the Hollow King's hollow, the
  Sleeper's heart-hall (its mouth is "the wound", wonder_sleeper.py) and the salt ship's hold have no door: left false. DONE.
- WX-22 weather_life.gd: breath vapour now in any cold (frost or sleet front, WxState.ice, snowfall, blizzard and
  freezing_sleet weights), not indoors; eave drips go on for 90 s after the rain, thinning (they stopped with the rain), and each
  drip near the camera has a small plink where it lands; the steam puff on a fire in rain now has a sizzle. Both sounds are
  made in code once (short 16-bit streams, `_wav`), played through Sfx's pool at 16-18 m. Header updated. DONE.
- villager_boss_rig.gd fold: FX_CODE moved into clip_rig.gd; the always-false `is VillagerBossRig` branches removed from
  anchoress.gd and hierarch_voice.gd; the preloads removed from bone_abbot.gd and ascended_warden.gd; villager_boss_rig.gd and
  its .uid deleted (code_graph `who` showed only those five; no uid:// reference; no zz test or tool). DONE.
- EN-14 step_up.gd `ledge`: water deeper than 0.8 m over the floor ahead, and deeper than where the foe stands, is a lip a
  chasing foe stops at (one already in water can walk out). The water map is realm_land.gd's, used only once the Realm has
  loaded it (`ResourceLoader.has_cached`), so the enemy chain still preloads no realm builder. Bosses are exempt as before.
  DONE.
- WX-16 wardens_cresset.gd:58: `Sfx.chime("fire", global_position, -4.0)` (signature `chime(meaning, at, volume_db, pitch)`).
  DONE.
- MAP-27 hermit_caches.gd: a spot whose span `sp.y - sp.x > 0.8` is rejected as "slope". The plan key hashes this script, so
  the stored picks are re-searched. DONE.
- hermit_caches.gd header: "a cold hearth ring with a small fire" and the ring's "chest under it" (it is 4.5 m out, outside the
  ring); both texts fixed. DONE.
- NOT DONE: core/npc/keg_scenes.gd:191-194 resets its half-second poll with `_poll = 0.5`, not TickPhase (BRIEF rule). Not
  changed: I read only lines 55-200 of it. Fix: `_poll = TickPhase.first(self, 0.5)` in `_ready`, `_poll = TickPhase.next(_poll,
  0.5)` at :194, with `const TickPhase := preload("res://core/util/tick_phase.gd")`.

## Needs from others

- core/audio/cue_router.gd `_poll_room` (~:316-332, audio owner): walking from a zone with a door straight into a zone without
  one (z != "" and not _room_door, had_door true) plays nothing; and the open plays whenever `_room_door` is true even when the
  last zone had one. Replace the two branches with `if _room_door and not had_door: door_open ... elif had_door and not
  _room_door: door_close ...`.
- ui/hud.gd (L1): a prompt with a second action now reads "[E]  <first>      hold: <second>" (player_interaction.gd). It would
  read better as a second key cap with "Hold" and a fill ring while the key is held (`Interactable.HOLD_ALT` 0.5 s; the held
  thing is `player.interaction._hold`, its time `_hold_t`; a public accessor can be added on request).
- docs (anyone): docs/r39/combat_fix.md, boss_rework_plan.md, animation_smoothing.md, cpu_jobs.md and
  world_aaa/blender_conversion.md still name villager_boss_rig.gd (removed; its overlay shader is ClipRig.FX_CODE).
- Blender (Luke's call): clips for the Watch (cut/parry set, hit react, fall and get-up) to replace villager_fence.gd's poses.

## Tests to run

- `tools/run_tests.sh --quick`, then: progression_test (FireSpot interact), r36_world_test (roam events incl. pilgrim, the Watch,
  `_try_interact` on a horse: no second action there), story_test (the Keg's patrons, DwarfRig warm), quest_test,
  village_test, life_test, living_realm_test, night_life_test (weather_life), world_weather_test, world_sound_test,
  sound_rework_test and weather_audio_fix_test (AcousticZones door), boss_test, crypt_r34_test, enemies_r31/r33/r34_test,
  enemy_ai_test, nav_test, nav_reach_test, water_walk_test (EN-14), raids_r34_test, combat_r31_test, combat_qa_test,
  secret_expansion_test and realm_lore_test (wonders), interp_audit_test, session_state_test, placement (realm rebuild: the
  hermit plan is re-searched).
- No zz test needed editing for these changes (checked: no test uses CampSpot, "chop"/"kneel" on the Watch, VillagerBossRig,
  or the pilgrim's freeing time).
- `tools/lint.sh`.

## What to look at in the game

- Any lit fire: one prompt "Tend the fire · Kindling ... hold: Make camp"; tap opens the Kindling, hold 0.5 s starts the camp.
- A lost pilgrim (roam event "A living voice"): reach her, follow her: she walks to the nearest fire and warms there; she is gone
  only when you look away or leave.
- The Kindled Keg in the gather hour (village night phase GATHER): one or two drinkers leaning at the bar between Ostrin and the
  ends; they appear only while you are not looking at that spot.
- A Watch post under assault: cuts and thrusts, a swish per cut, a downed watchman on one knee leaning on his sword.
- A Wardens' tower: walking in through the door creaks; a cave does not.
- Frost, sleet or a blizzard: breath puffs. After rain under a lit window: drips with plinks for a minute and a half.
- A foe chasing you to a deep mere's edge stops at the shore.
