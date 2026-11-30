# Patcher log (cross-fixer patches + integrator todos), 30 Nov 2026

Rules kept: Godot never run; `gdparse` after every .gd edit; files still owned by the world, visuals and assets fixers are
not touched (their requests are under "Deferred: owner still working" with the patch). Every item was re-checked against
the current code before it was applied.

## Integrator todos (agents.txt)

- tools/fast_tests.txt: added `talk_frame`, `cine_lib`, `weather_audio_fix`. Checked: none loads main.tscn or the Realm
  (grep for main.tscn / Realm / change_scene: none); headers: talk_frame "on a bare stage", weather_audio_fix "headless, no
  world", cine_lib "stand-in anchors" (fix_02_camera.md: "new, world-free, headless").

## fix_13_perf.md patches

Helper: each edit was an exact-text replace with an expected count (a count mismatch stops the edit); `gdparse` after each.

### P1 task ledger sites
- core/audio/cue_bank.gd: applied (+const :18; add :230; wait :246).
- core/audio/score_stems.gd: applied (+const :17; add :36; wait :42).
- core/audio/landmark_voices.gd: applied (+const :16; add :48; wait :54).
- core/audio/interior_beds.gd: applied (+const :20; add :52; wait :65).
- core/util/disk_hygiene.gd: applied (+const; `static var _out`; add binds `_out`; wait then `report = _out[0]`; `_work`
  takes `out_box` and writes `out_box[0] = out`). Doc lines 10-11 (PerfWatch starts/waits it) left as is: P5 (realm.gd) is
  deferred, so PerfWatch still starts it.
- core/enemy/nav_assist.gd: applied (+const; filter uses `TaskLedger.done`; lambda -> `TaskLedger.add(_search.bind(q, r, us), ...)`
  with new `static func _search`; `_collect` done/wait; PREDELETE wait).
- core/life/wildlife/boss_themes.gd: applied (+const; `var scr` deleted; lambda -> `static func _build_job(id, box, m)`;
  both waits via TaskLedger).
- ui/world_map.gd, ui/minimap.gd: DEFERRED (world fixer's files), see "Deferred".

### P2 threaded loads
- autoload/travel.gd: applied (+const; `TaskLedger.load_request(path)`; `TaskLedger.load_get(path)` in `_threaded_scene`).
- core/audio/music_bank.gd: applied (+const; two requests, two gets).
- ui/icons/icon_art.gd: applied (+const; request and get).
- cache warms -> `TaskLedger.warm(...)`: core/skills/lantern_ward.gd (prefetch), core/enemy/boss_kit.gd (3 sites in `warm`),
  core/enemy/grunt_model.gd, core/enemy/enemy_body.gd: applied (+const each). Checked: none of these paths is ever
  collected with load_threaded_get by its site (grep).
- core/vfx/audio_prefetch.gd: DEFERRED (core/vfx/** is the visuals fixer's).

### P3 node_added hooks -> NodeHooks.watch
- core/weather/cover_materials.gd (GeometryInstance3D), core/world/contact_ao.gd (CollisionShape3D), core/audio/cue_router.gd
  (CampRite script filter), core/world/night_life/interior_light.gd (Light3D; lambda body unchanged): applied, +const each.
  Each call is in `_ready` (NodeHooks.watch asserts the owner is in the tree).
- fade_guard.gd, light_director.gd, night_air.gd (visuals), realm_wayfinding.gd, realm_assets.gd (world): DEFERRED.

### P4 TickPhase resets
- Applied (`t = TickPhase.next(t, P)`, const added where missing; each site checked to sit under its `if t <= 0` test):
  cine.gd; ascended_warden.gd x5 (NOT :246 `_star_p_t = 4.0`, the phase-start set, which my first pass changed and I
  reverted); bone_abbot.gd x2; boss_frame.gd; burrower.gd x2; shade.gd; thornwarden.gd x2; loot_bag.gd; cinder_scar.gd;
  ward_aura.gd x2; breath_vent.gd; secrets/director.gd; nova_wake.gd (const after the doc block: it had no consts);
  shade_knife.gd; tether_chain.gd x2; tether_drag.gd; umbral_well.gd x3; defend.gd; escort.gd; guide.gd x3;
  quest_track.gd; quest_trail.gd; cover_sim.gd; weather_fx.gd; contact_ao.gd; henge_raid.gd; horse.gd `_surf_age`;
  horse_race.gd x2; light_moths.gd; mystery_lights.gd x2; weather_life.gd; roam_events.gd; glyph_warm.gd;
  text_director.gd; ui/waypoint.gd (+ `_load_t = TickPhase.first(self, 0.25)` in `_ready`, as the log asks).
- horse.gd `_tack_t = 1.0`: NO LONGER APPLIES (no `_tack_t` in horse.gd now; the NPC fixer reworked it).
- core/world/zone.gd `_eye_t`, landmarks/landmark_voice.gd `_t`: ALREADY DONE by their owners (zone.gd:29/197,
  landmark_voice.gd:40/54/56).
- ui/compass.gd, ui/minimap.gd, world/areas/ossuary/oss_hall.gd x2, oss_lift.gd: DEFERRED (world fixer). These are the
  only tick resets lint still counts (tick_resets=5).

### P5 realm.gd, P6 main.gd, P7 area_streamer.gd
- DEFERRED all three together: realm.gd is under core/world/realm/** and area_streamer.gd is core/world/area*.gd (world
  fixer). P6 (main.gd's PerfWatch gate) must land with or after P5 (fix_13_perf.md PERF-10: else the post-build pass is
  lost), and P6's Ossuary `"keep": true` only means something with P7, so world/main.gd was left untouched too.

### P8 quit order
- autoload/settings.gd `_notification`: applied (flush on both; `MacHelpers.reap()` only on EXIT_TREE).
- autoload/travel.gd: applied (+`const MacHelpers`; `if what == NOTIFICATION_WM_CLOSE_REQUEST: MacHelpers.reap()` after
  the save block). mac_helpers.gd `_done` makes the second call a no-op (checked :11-18).

### P9 core/npc/dwarf_rig.gd `warm_finish`
- applied as written (one finisher via `h.finishing`; the group id stays until waited; returns if warm_abandon_all took it).

### P10 unheard signals (each re-checked: `tools/code_graph.py signal <name>` plus a grep for string/attribute connects)
- applied (declaration and every emit deleted): weather_director.gd `began` (2 emits); enemy_spawner.gd `settled_done`;
  long_ledger.gd `rank_gained`; quest_offer.gd `accepted`, `turned_in` (and its now-unused `var c`), `dismissed`;
  enemy.gd `cast_started`, `cast_ended`, `evaded` (the Events copies stay); tally.gd `counted`; defend.gd `broken`;
  escort.gd `fell`; story.gd `objectives_changed` (the brazier_kindled lambda keeps its `_lit[...] = true`; the
  seal_broken and item_gained connects that only emitted it are gone; the emits in set_flag, after a close and in
  `_on_boss` are gone).
- zz/guide_walk.gd:353 emitted `story.emit_signal("objectives_changed")` (a capture harness; nothing listened): the two
  lines removed with the signal (`story` is still used below it).
- core/cine/cine.gd `shot_started`, `actor_cue`: NOT deleted (judgement, flag for Luke/the camera fixer): the camera fixer
  documents both as the hooks for a faces runtime (cine.gd:30 "HOOKS ... and the actor_cue signal", cine_actor.gd:14-15),
  and fix_02_camera.md asks the arena to use `shot_started`. Unheard today, kept as API.

### P11 uncalled functions (zero references re-checked by grep over .gd/.py/.sh/.tscn/.md)
- core/audio/synth_kit.gd `lowpass`, `highpass` and the header line: deleted.
- core/world/summit_raid.gd `edge_points` (+ its name in the header's Room API line): deleted.
- core/world/world_lanes.gd `_on_runtime_lane`: deleted; the `_hits` doc comment that named it now says "within `reach`
  of a runtime lane (extra_lanes)".
- core/world/thorn_henge.gd `_realm_head_dir`: NOT deleted (judgement): REALM_HEAD_DIR's comment (thorn_henge.gd:27-29)
  says to re-run that search if the hill is reshaped; it is the tool that made the constant.
- core/vfx/cast_fx.gd `swipe`, core/vfx/real/real_curves.gd `anticipation`: DEFERRED (visuals fixer's core/vfx/**).

## Other integrator todos (agents.txt)

- AGENTS.md:5 Realm size: applied ("740 x 548 m (spread on 24 Nov to 1110 x 822 m: realm_layout.gd BOUNDS)"; checked
  realm_layout.gd:14 `BOUNDS := Rect2(-555.0, -241.5, 1110.0, 822.0)`).
- docs/PROBLEMS.md:485 (stale landmark models): applied. Checked art/models/landmarks/: falling_mountain(+_far),
  moonbridge(+_far, +_ring) exist; hermit_camp.glb (falling_mountain.gd:103) is the only one missing.
- tools/audio/: weather_beds2.py and brazier_loop_orig.wav moved there from audit_reports/fix09_tools (folder and its
  __pycache__ removed). Paths inside: ROOT is argv[1] and BRAZIER_SRC is beside the script, so only the usage line changed
  (`python3 tools/audio/weather_beds2.py .`); `py_compile` passes. Added tools/audio/.gdignore so the editor does not
  import the source wav as a game asset (export already excludes tools/*). weather_sounds.gd:16 already names this path.
- skill_book.gd:96 + ward_aura.gd:53 (the Ward boost clock, fix_11_systems.md "Follow-ups" (2) SKIPPED note): applied
  together. skill_book reads `player.now()` (wall clock only if a book has no Player parent); ward_aura writes
  `book.player.now() + 0.25` (inside its `book.player != null` guard). ui/unit_frames.gd:469 `_left()` already takes
  either clock. zz/skill_test.gd:447 compared boost_until with the wall clock: changed to `book.player.now()` (cited).
- core/world/fire_flight.gd:128 (CAM-29): applied: the fade deepens from the ember-dark to full black (alpha 1) by the
  cut, so the teleport lands under black; the fade-out (:160-162) is unchanged.
- core/world/world_events.gd:249: applied `clampi(..., 0, Tiers.top())` (tiers.gd:175; director.gd:386 does the same).
- Great Elk and white hart off the cut deer body: applied. New `hart(cm, s, elk)` (+ `_antler_branch`, `_antler_palm`) in
  core/life/wildlife/life_pet_mesh.gd, lofted the farm-stock way, in the deer's FRAME (hips, knees, head pivot) so
  life_kit.gd's RIG["stag"]/RIG["elk"] gait numbers still fit; life_kit.gd `_build` "stag" -> `Pet.hart(cm, 1.0, false)`,
  "elk" -> `Pet.hart(cm, ELK_S, true)`, and both moved to the PET_SRC cache key (the cache rebuilds them once).
  Checked first: DECISIONS.md:34 / living_realm.md:27 ("No new ground beasts: the deer were cut for their look");
  life_director.gd:433-435 (herds off since 14 Nov, "the elk stay"). No wolf, no new kind. "deer" itself still builds
  Beast.deer (only under `--deer` for the filming tools; such a herd's lead "stag" now gets the hart body).
  NOT SEEN: built blind (Godot off limits). Look with zz/beast_studio.gd / zz/life_shots.gd (kinds stag, elk).

## zz tests updated for intended design changes (only the asserts the change touches; each carries a comment citing the log)

- zz/combat_r31_test.gd:203: sweep 1.2 -> 1.5 (StaffArts.CHAIN[0][1] is 1.5; fix_04_wanderer.md "Tests to run").
- zz/skill_test.gd:800: Toll 2.0 +- 0.6 -> 5.0 +- 1.5 (SkillPeal.DMG 2.5 x the Toll's 2.0, skill_peal.gd:24/59; the margin
  scaled with the number; fix_04).
- zz/skill_test.gd:447: boost_until read against `book.player.now()` (the clock pair above).
- zz/r30_design_test.gd: (a) :104-107 the Player-as-striker hit now SCATTERS the shade (shade.gd:540-546), so it asserts
  `_dying`; light is checked on a fresh Shade (fix_05_enemies.md "Needs from others"). (b) the Ward drain checks: SYS-4's
  cap (lantern_ward.gd:55 `drain_cap(p)`, ~9 at a 24 s recovery) now stops the 3 s drain under the old "9 < x < 14", and
  the 7 s check reads `drain_cap(p)` instead of DRAIN_CAP 25 (fix_04 "Asked by other fixers" SYS-4). Not named by a
  fixer log; found while editing the file, from the code.
- zz/raids_r34_test.gd: (a) the Thornspeaker block -> Call of the Stones raises Briarlings (meta display_name "Briarling",
  summoned_by "thornwarden": boss_kit.gd:462/784, thornwarden.gd:426) and a 4.0 blow takes 4.0; the old "speaker dead,
  full damage again" check went with it (EN-8). (b) the boss-title check first waits (<= 15 s) while `Cine.scene_up()`
  (CAM-29: the card waits for the intro's hand-back). (c) the walk-out spot is turned 90/-90/180 degrees round the henge if
  it stands in a fire's light (`LightGrid.is_fire`), since BossArena._tick_rest (boss_arena.gd:631-643) now resets a held
  fight there. (b) and (c) are guards for cases fix_05 could not verify; neither changes what is asserted.
- zz/combat_qa_test.gd:78: `ward_emote` dropped from the warded-cue check (EN-12).
- zz/char_screen_test.gd:130-132: open_book(4) no longer opens a Journal map page (codex.gd:116-121 opens the world map):
  now `open_at("count")` -> ["count", "count"] and `open_book(3)` -> ["journal", "places"] (fix_10_ui.md; checked
  character_screen.gd:44-46 and codex.gd:49 PAGE_IDS).
- zz/guide_walk.gd:353 (a capture harness): the `objectives_changed` emit removed with the signal (P10).
- zz/acts_test.gd (fix_01 "Tests to run"): a bell no longer moves the stage (stays 4); the Anchoress -> 5, the Crown -> 6,
  the Warden -> 7; WINDOW is per giver (new helper `_most_per_giver`; "one handed in" now checks no task under way is
  offered again and one at most per giver); level 5 without gear: why_not "" and `gear_warning` names item level 6; the
  Warden's held lines for the Anchoress ("Anchorholds") and the Crown ("Siege Lines") before "level 18"; note() checked
  for "level 5" and "item level 6" separately (its sentence changed).
- zz/act2_test.gd: ReachState.act() 6 after the Warden (was 4/5); pressure on the latch 0.9 (reach_state.gd:100).
- zz/r36_world_test.gd:266: both keepers down = act 3 (was 2).
- zz/story_test.gd: after a bell -> anchoress -> crown -> summit_seal; after ending_told -> ["walk"], and empty only
  with credits_told; the live ending's "no objectives left" -> ["walk"] (quest_db.gd OBJECTIVES).
- zz/quest_test.gd:299, quests_r33_test.gd:252, quests_r34_test.gd:297, quests_r38_test.gd:421: turn-in ash compared
  with `ItemDB.scaled_ash(<table ash>, "quest")` (quest_book.gd:477-480).
- chained offers: zz/quest_test.gd runs `_keg_thief` before `_edda` and `_names` (both avail qd:keg_thief now);
  zz/quests_r33_test.gd: hearth_ash's next-day offer and spire_lamps' offer (both avail qd:coal_shrine) are checked with
  coal_shrine marked handed in for that one check (new helpers `_chain_done` / `_chain_undo`; the coal task is still
  played for real later in `_carry`). quest_verbs_test starts bead_count with Book.start (no offer check): no change.
- Economy/system tests (fix_11_systems.md section 4 "Expected to fail until their numbers are updated"), each value read
  from the current code first:
  - zz/encounters_test.gd `_tiers`: a felled Thornwarden deepens its own country (the henge's tier rises; Hearthward stays
    0, the Rift 4; tiers.gd BOSS_COUNTRY/country_depth); "ng": Hearthward reads 3 (night_depth: the Warden's 1 + 2 a cycle).
  - zz/hearth_test.gd: tier I raised at `kindled_override = 3`; Roaring/Blazing at 15 fires with two great ones down
    (hearth_db.gd TIERS need kindled:3/8/15,bosses:2); the bells' `walk_targets` / `walk` checks removed (SYS-7: gone,
    hearth.gd has neither); the "that fire reaches further" check kept.
  - zz/hearth_tithe_test.gd:65: away from a fire the rest tithe says "Only at a kindled fire." (hearth.gd:436-439).
  - zz/progression_test.gd: prices Hearth-Warmth I 15, Bolt I 20, Oath I 30, Will I 25 (upgrade_db.gd:30/36/48/163);
    55 ash given after the 30-kill check keeps the walk's shape (20 left after the oath: too poor for Will); spent
    15+20+30+25; charms laid = spots with `at` not yet found (new helper `_open_spots`; kindling.gd:659-662).
  - zz/skill_test.gd: 105 ash given before forging the two cores (Prism 45 + Lodestar 60, upgrade_db.gd:141/144).
  - zz/secrets_test.gd:109 the Founder's coffer 12 ash (pages.gd:152); :272 an elite guardian >= 10 (pages.gd:160).
  - zz/gear_test.gd: ash set to 200 before raising a Hallowed girdle to +4 (116 now, gear_db.gd:316-322); the bell set's
    four is +20 % Lash, +2 m Peal, -5 % cd (gear_db.gd:117-118), no longer "every 2nd bolt": checked by lash_power and
    peal_reach, and the swap-out by the 2 m of reach going; the vestment raises wounds_max (gear_db.gd:45 wounds_add).
  - zz/world_r33_test.gd: the flight is given its toll first (fire_road.gd:107-110 refuses an empty hand).
  - zz/secret_expansion_test.gd: the Abbot's coffer 24 ash (pages.gd:163, was 60); the Sexton's Weighing >= 12
    (deep_sexton, pages.gd:162, paid at oss_deep.gd:1120; was 30).
  - NOT changed (no assert found that the change breaks, on reading): loot_r33_test, spell_staging_test,
    wanderer_power_test, gloom_tick_test; star_crater/sky_chain_quest/upward_falls_quest have no grave_ash assert
    (grep). Run them.

## After the visuals fixer finished (its files freed by the coordinator)

perf patches that had been deferred to the visuals fixer, now applied:
- P3 core/world/fade_guard.gd (GeometryInstance3D), core/world/light_director.gd (Light3D), core/world/night_air.gd
  (CollisionShape3D; its `_exit_tree` disconnect -> `NodeHooks.unwatch(self)`): applied, +const each, all in `_ready`.
- P2 core/vfx/audio_prefetch.gd: applied (+const; the request and both gets).
- P11 core/vfx/cast_fx.gd `swipe`, core/vfx/real/real_curves.gd `anticipation`: deleted (no caller: grep); the comment in
  core/player/character_rig.gd:1533 that named CastFx.swipe trimmed.
- P4 core/world/zone.gd `_eye_t`: already done (see P4).

fix_08_visuals.md "Needs from others" (the ones in free files):
- project.godot: `limits/time/time_rollover_secs=86400` under [rendering] (LL-11/40/46); a `taa_on` float in
  [shader_globals] (0.0), written by core/world/zone.gd `_apply_aa()` (1 when aa_mode is 3: TAA, or FSR 2 below 1:1 -
  zone.gd:422-426 use FSR 2 only for aa_mode 3). No shader reads `taa_on` yet: LL-52's per-frame flora dither offset is
  NOT done (flora shaders; needs a look in a windowed run).
- zz/free_shots.gd:275: the ground material is switched to world/realm/realm_ground_debug.gdshader before dbg_skip /
  dbg_view are set (LL-39).
- zz/perf_tour.gd:1410 -> `LightingQuality.moon_atlas()`; the deprecated `LightPolicy.MOON_ATLAS` alias deleted
  (no other reader: grep .gd/.py/.sh).
- `FadeGuard.FAR_CAP` alias: KEPT. Its one reader is core/world/realm/camp_dress.gd:132 (the world fixer's): see Deferred.
- core/world/realm/terrain_tiles.gd: LL-27 applied (stale "740 x 548 m" / "569 x 427 cells" header text corrected; the
  far twin now copies `lod_bias` like the near tile). LL-26 (geomorph instead of the FADE_SELF pair and the skirt): NOT
  done. It rewrites the ground's vertex stage and the twin mesh; built blind it could break the whole ground, and nothing
  here can render it. Left for a session that can run the game windowed.
- core/world/props_w2/w2_cloth.gdshader: the sky fill as w2_surface's (LL-62): shaded away from `moon_dir_w` (two-sided:
  by the facing side's normal) and scaled by the sky's light; three global uniforms declared (none declared by its two
  includes: checked).
- core/npc/dwarf.gdshader:120 (LL-73): the fixed cool fresnel -> `cl_moon_side(NORMAL, VIEW, VIEW_MATRIX, moon_rim)`
  (char_look.gdshaderinc, already included; dwarf_look.gd keeps moon_rim 0.35 outdoors, 0 indoors). `cl_moon_rim` was
  already deleted by the visuals fixer.
- world/main.tscn (LL-65), a text edit of two lines, no rebake: Zone/Terrain's `material_override` (terrain.tres) and its
  ext_resource line removed, `visible = false` added. Checked: realm_land.gd:91-97 only samples the old node's MESH
  (`_sample_old`) and then hides and renames it; terrain.tres has no other user (grep .gd/.tscn/.tres); no run skips the
  Realm build (grep "no-realm": none). Effect: the old terrain shader is never loaded or drawn.
- Already done by the visuals fixer (checked): weather_post.gdshader LL-68 (:72-80).
- Not done (not in the coordinator's list; flag): wind.gdshaderinc LL-51, canopy_shell LL-31, w2_glow/w2_glass LL-63,
  brazier.gd LL-32 (fix_11 reports POOL_PAST done), the unused uniforms of LL-2.

WX-16 (fix_09 "Needs from others": ward-chime callers -> `Sfx.chime(meaning, ...)`, sfx.gd:58/78), applied in free files:
boss_arena.gd x2, summit_raid.gd, boss_kit.gd x2, tollman.gd ("boss"); reliquary.gd ("loot"); fire_flight.gd x2
("fire"); ward_seal.gd x2 ("seal"); lantern_ward.gd ("ward"; its now-unused SFX_CHIME const removed). Already done by
owners: charm_pickup, core_pickup, kindling.gd, growth.gd (fix_11), horse.gd (fix_03). Deferred: loot_chest.gd,
wardens_cresset.gd (see Deferred).

## After the world fixer finished (its files freed by the coordinator)

perf patches that had been deferred to the world fixer, now applied:
- P1 ui/world_map.gd: `_task` add/done/wait and `_exit_tree` waits via TaskLedger; the world fixer's new `_mips` task (a
  lambda, not in the perf log) also through the ledger, its work a static `mip_all` moved to ui/world_map_util.gd (kept
  world_map.gd under the 1000-line ceiling: 996). ui/minimap.gd: add/done/wait and `_exit_tree` wait.
- P3 core/world/realm/realm_wayfinding.gd -> `NodeHooks.watch(root, Brazier, ...)`, once per night (root meta
  `wayfinding_watch`: cold_glows may run more than once); realm_assets.gd -> `NodeHooks.watch(root, &"Node3D", ..., true)`,
  once per night (meta `assets_watch`), `static var _watching` deleted.
- P4 ui/compass.gd, ui/minimap.gd (`_load_t` next + `first` in `_ready`), oss_hall.gd x2, oss_lift.gd. Lint now counts
  tick_resets=0.
- P5 core/world/realm/realm.gd: `prof_own` + `own_add`, cleared in build and reset_registries; own times around Tavern.build,
  SummitDress.dress, the settle's synchronous part, cull scatter; REALM_PROF prints own/wall; after `realm_done`:
  `Atmosphere.post_build(root)`, `DiskHygiene.start()`, `tree_exiting -> DiskHygiene.wait` (once).
- P6 world/main.gd: PerfWatch made only when `PerfWatch.wanted()` (editor build, --dev, measurement flags); the Ossuary's
  AREAS row `"keep": true`. Landed after P5, as the log requires.
- P7 core/world/area_streamer.gd: `_all_kept()` stops the 4 Hz look; ALSO (my addition, needed for `keep` to mean
  anything) a kept area is never unloaded in `_sync`. Respawn syncs still run (Events.respawned).
- camp_dress.gd:132 -> `StreamingQuality.far_cap()`; `FadeGuard.FAR_CAP` alias then deleted (no reader left: grep).
- loot_chest.gd chime -> `Sfx.chime("loot", ...)`. Its dead GEAR_SRC: already gone (only a comment names it).

fix_06_world.md "Needs from others" (final list) and the other fixers' world-side asks:
- ui/hud_prefs.gd (MAP-4): `track.foes` / `track.chests` default false (new TRACK_DEFAULT used by the var, reset() and
  load's fallback; a saved choice still wins). No test relied on them on (grep).
- ui/codex.gd:340-341 (MAP-6): the pit hall maps to `RealmDiscovery.ossuary_point()` (preload const; the old (-8, 168)).
  Dropping the standalone book's "map" tab (:22): NOT done (it shifts every tab index and open_book(4)'s meaning; MAP-23).
- core/story/wayfarer.gd: WayMark nodes join `way_mark` (MAP-22).
- realm_discovery.gd `_spot` (MAP-28): an id -> spot dict, built on demand, cleared in `_collect_spots`.
- quest_chains_favours.gd:70,77 "at" -> (-43.0, 30.5); village_cast_story.gd:16 Ione's first spot -> (-48.5, 30.0).
- core/weather/wind.gdshaderinc:52,75 -> `flora_keep(org.xz)` (includes flora_hash.gdshaderinc, which has its own guard;
  no other shader defines those names: grep). Every tree's sway phase changes (a new hash), the motion does not.
- explore_sites.gd:7 comment "8 m" -> "20 m or wider (:194)".
- tools/fast_tests.txt += water_walk (its header: "World-free"; it loads no scene: grep). floor_water_test is a world
  test: it runs in the full tier by itself (run_tests.sh runs every zz/*_test.tscn).
- docs/r39/compass.md range table -> compass_feed.gd RULES (and a row for way marks).
- docs/PROBLEMS.md:485: done earlier (above).
- realm_reaches.gd:44-45, land_q/reaches_q.gd:48-49, lore/wayside_texts.gd:78/84, realm_pois_east_reach.gd:5/27: the Bellfall
  is the Order's own bell, not "the eighth" / "the seven bells of the Stair" (ST-8; lore_db.gd:585 is the canon). The
  Shut-Out Bell is still the Founder's eighth (quest_chains_regions.gd:186): untouched.
- Already done by the world fixer (checked): compass marks_on_compass (UI-10), minimap/compass Text Scale (UI-5),
  discovery_banner Cine.scene_up (CAM-20), world_map_travel's reach = Kindling.FIRE_REACH (SYS-9), minimap in_ossuary,
  oss_deep's "fen door" comment, realm_wayfinding's MAP-25 header.

Other fixers' needs, in finished owners' files:
- boss_arena.gd (fix_01): `Acts.gear_warning(boss_id)` toasted once when a great one wakes (new `_gear_warned`).
- ui/night_panel.gd (ST-16): "Night %d." -> "Watch %d." (both lines), header: credits after the Long Walk's verdict.
- ST-17: ui/unit_frames.gd drops the Gloom Tide aura and cue_router.gd the tide's cue while `DrainBeat.staged` (the
  ambience duck stays).
- quest_offer.gd `pay_line` shows `ItemDB.scaled_ash(ash, "quest")` (the quest log uses the same function).
- moon_course.gd (NPC-5): the night clock advances whether or not the Living Night is on (the eclipse hold kept).
- night_warm.gd: the hen, goat and pig bodies and folk_stage's coal/flame materials are shown behind the cover; COVERED text.
- Player `view_yaw()` / `view_pitch()`; enemy.gd x2, gaunt.gd, boss_frame.gd x7 read them instead of `_yaw` / `_pitch`.
- Enemy `ai_state()` / `is_alert()`; score_director.gd and threat_cues.gd's `match` use them (WX-19, UI). threat_cues'
  other private reads (`_state_t`, `_cur_windup`) left.
- elite_penitent.gd:29 (EN-5): steps in while `_siege_t > 0.0` too. boss_themes.gd header: five great ones.
- zz/combat_strip.gd (EN-11): `--tuned` sets Acts.force = 1.
- player_camera.gd `_pass_t` on TickPhase (L-11), keeping its early look for an empty list.
- autoload/settings.gd SUB_BUSES UI -> Master (matches default_bus_layout.tres bus/8); ui/stingers comments; settings_menu
  Music/Stingers slider texts (WX-17/23).
- F4 render scale (UI-19): only in editor builds or with --dev (as F8, main.gd `_dev_keys`); KEY_F4 in RESERVED_KEYS.
- ui/gear_widgets.gd PAD_KEYS + "Enter": "A" (UI-32).
- zz/life_census.gd: skips the story's plain-Node member of group "wayfarer" (fix_03).
- Already done by owners (checked): talk_camera setting, MenuGate.blocked(self, true), dialogue keys and Text Scale and
  whole-word solemn, aurel_who, Brannoc's bell scene, quest_trail Guidance Marks, staff_up_close, gloom_world gear_energy,
  the Nova/Shade texts, enemy_status ng_dmg, vow_voice bounty/seals, ui_sound and hud_rest headers, feature_tips' road line.
- NOT done (open; each is a design or a larger UI change, not a patch): photo_mode pad look/shutter (UI-22, CAM-29);
  opening_shot skip prompt via Foot (no "Hold [E]" text found now: may be done); objective_line ink (UI-26); profile.gd
  endings surviving an erase (UI-16); input_setup `event_name` layout-aware, `_replace` keeping stick axes, release_mouse
  (UI-2/13/21); hotbar Text Scale (UI-5); growth footer Foot.page, gear_panel pad Sort, shop one-press (UI-2/32/35);
  horse_panel palette (UI-26); interactable second action at a fire (SYS-9); codex dead region-banner code; roam_events
  lost pilgrim walk-off, tavern standing drinkers, watch swordplay (NPC-11/12/14); settings_menu Living Night tooltip;
  zone builders' `door = true` (WX-15); weather_life breath vapour/eave drips (WX-22); clip authoring (Blender);
  villager_boss_rig fold; water awareness for chasers (EN-14); ST-11 task template variety (with save migration);
  credits "Night %d"; the "every 2nd tick" LL-52 flora dither.

## Coordinator's quick-tier failures (30 Nov, after its import + `--quick` run)
- acts_test (Hearthward offered []): the TEST predated the chains. In a fresh state Hearthward offers only the keep's
  errand, which is unwindowed (acts.gd UNWINDOWED), and every other Hearthward task follows it (edda_tongs/keg_tab
  qd:keg_thief, coal_shrine kindled:1, hearth_ash qd:coal_shrine; favours later). Checked against quest_chains*.gd. The
  test now asserts that opening, then hands the errand in with a fire lit before the per-giver checks (and returns if
  nothing is offered instead of indexing []). Code unchanged.
- story_test "the Crossing line": the keep's "next" lines were rewritten for the five acts (dialogue_db.gd:97-110: after
  the peal "The door heard your bell..." points at the Anchoress); the TEST predated it: it now looks for that line.
- ui_r33_test XP strip: ui/xp_bar.gd `_read()` reads only the Hearth's `xp_info()` now (the UI fixer dropped the four
  player-property probes on purpose, its header says so); the TEST's FakePlayer fed the old probe. Added a FakeHearth in
  group "hearth" with the same numbers (level 4, 340 / 900). unit_frames casts the group's node `as Hearth`, so the fake
  is ignored there.
- Lint: ui/codex.gd calls 6 > 5 came from my `load(...).call("ossuary_point")`: now a preload const and a direct call.
  ui/world_map.gd 1003 -> 996 (helper moved to world_map_util.gd). oss_hall.gd 1251 -> 1218: the hall's lathed bell mesh
  and bronze moved to oss_bone_meshes.gd (`hall_bell()`, `hall_bronze()`). `tools/lint.sh`: passes (exit 0), tick_resets=0,
  calls=491 has_method=208 private_get=37 round_comments=832.

## Deferred: owner still working (the assets fixer: landmarks/, wonders/ except caves.gd and deep_halls.gd)
- core/world/realm/wonders/r39/wardens_cresset.gd:58 (WX-16): `Sfx.play("res://art/audio/ward_chime.wav", global_position, -4.0)`
  -> `Sfx.chime("fire", global_position, -4.0)`.
- core/world/realm/wonders/r39/hermit_caches.gd:51-53 (MAP-27): reject a spot whose slope sample `sp.y - sp.x > 0.8` as "slope".
- core/world/realm/landmarks/falling_mountain.gd:100-104 (MAP-11): the coordinator sent it to the assets fixer.

## Tests to run (nothing was run here: Godot was off limits)
1. `godot --headless --path . --import --quit` (tools/audio/.gdignore is new; main.tscn lost an ext_resource; project.godot
   gained a shader global and time_rollover_secs).
2. `tools/run_tests.sh --quick` (now also talk_frame, cine_lib, weather_audio_fix, water_walk).
3. The tests edited here: acts act2 story r36_world quest quests_r33 quests_r34 quests_r38 encounters hearth hearth_tithe
   progression skill secrets secret_expansion gear world_r33 combat_r31 combat_qa r30_design raids_r34 char_screen ui_r33.
4. Reached by the code changed here (TaskLedger/NodeHooks sites, TickPhase sites, Player/Enemy accessors, realm.gd,
   main.gd, area_streamer, boss_arena, settings/travel, the shaders): the full `tools/run_tests.sh`. Most at risk:
   placement (x6 for the quit crash, fix_13_perf.md "How to confirm the crash is gone"), rebuild (a second night: the
   NodeHooks watches end with the night; the root metas), boss_test, arena_gate_test, crypt_r34_test, sound_rework_test,
   world_sound_test, critD_sound_test, world_react_test, nav_test, nav_reach_test, life_test, living_realm_test,
   night_life_test (night_warm's new kinds and COVERED text), interp_audit_test, world_map_test, ui_r33_test, rebind_test
   (RESERVED_KEYS + F4), robust_test, persist_test, village_test, towns_test, quest_verbs_test, layout_r34_test,
   places_r34_test, wayside_test, world_poi_test, placement_cache_test, palette_test, lamps_test, cover_test.
5. `tools/lint.sh` (passes now, exit 0).
6. Windowed looks: the Great Elk and the white hart (zz/beast_studio.gd, zz/life_shots.gd: built blind), the old
   Terrain hidden at boot (no flash of the old ground under the cover), wave-2 cloth fill (w2_cloth), villagers' moon rim
   (dwarf.gdshader), the fire flight's landing under black, tree sway (wind hash), `godot --path . res://zz/combat_strip.tscn
   -- --tuned ...`.

## Memory/notes
- Nothing new learned about Luke beyond the briefs and AGENTS.md.
