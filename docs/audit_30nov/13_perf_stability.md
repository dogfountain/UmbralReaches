# Audit 13: performance, stability and code health (as the player feels them)

Auditor 13 of 13. 30 Nov 2026. I read the code and the logs. I did not run Godot. Engine claims are checked against the engine
source at the build's exact commit (ed1daf0bf, fetched read-only into scratch). Crash frames are resolved against the
shipped binary /home/claude/godot_bin/godot: it is stripped but non-PIE, so each function is named by the error strings it
references. Logs: /tmp/real/run_r3.log (the brief's). Also gdb_place.log and 60 other run_*.log files, read before
/tmp/real was cleaned mid-audit; only run_r3.log still exists to re-check. Items in docs/PROBLEMS.md are cited by line and
extended only with new evidence.

## 1. Verdict

The per-frame code is disciplined: every group scan in a tick is throttled, every MultiMesh has interpolation off, no
timer is bound into its own signal. The failures sit at the edges of the session. **The crash on quit now has a cause I
can name from the engine's own frames:** a WorkerThreadPool task holding a GDScript lambda that nobody waited for. The
pool frees it after GDScript has shut down. Quitting the windowed game has a second, separate failure: the experimental
separate render thread aborts on the way out. Every quit prints 664 engine "BUG" lines, caused by one line in
terrain_tiles.gd. After the cover lifts, minutes of sliced main-thread work run in play (V3 is real). All background
threads queue on 2 of the 8 worker slots. The load profiler charges one stage with other stages' work.

## 2. Findings (most severe first)

### PERF-1 (blocker) Crash on quit: a WorkerThreadPool lambda task never waited on, freed after GDScript is gone
- **Player:** the game crashes as it closes (EXIT 134 or SIGSEGV), often enough that the world tests are a measurement rather than a gate (PROBLEMS.md:92-96, 537-545).
- **Evidence (new):** the gdb backtrace of placement_test after "PLACEMENT TEST PASS" (gdb_place.log). Its frames, named by the strings each function references:
  - #9 0x44a0b01: `unregister_core_types()` (refs "Unregister Types", "Core"), then `memdelete(worker_thread_pool)` (global 0x9107c48).
  - #7/#6 0x497dcd3 / 0x490b26c: `~WorkerThreadPool()` calls `finish()` (refs "Task waiting was never re-claimed: "). That frees every task still in `tasks` (worker_thread_pool.cpp:880-883).
  - #4 0xac1df1: inside modules/gdscript/gdscript_lambda_callable.cpp. A `GDScriptLambdaCallable` drops its `Ref<GDScript>` (gdscript_lambda_callable.h:45).
  - #2 0x9b4c16: `GDScript::~GDScript()` (refs "orphaned lambdas becoming invalid at destruction of script"; gdscript.cpp:1508-1523).
  - #1 0x958700: `GDScript::cancel_pending_functions(false)` (gdscript.cpp:1487-1488). Its first line is `MutexLock(GDScriptLanguage::get_singleton()->mutex)`. The singleton pointer (0x9012a48) is already null because `ScriptServer::finish_languages()` ran at main.cpp:5270, so the mutex address is 0x0+0x1c0. That is the SIGSEGV.

  Only 2 threads remained at the crash: main, and one created before the pool. That fits: the 8 pool threads had already
  been joined. A single task stays in the pool until `wait_for_task_completion` (worker_thread_pool.cpp:412-415). Group
  tasks free themselves (:136-139). So the culprit is a single `add_task()` whose Callable is a lambda that does not use
  `self`.
- **What this rules out:** the nav bake's memory, AudioPrefetch's threaded loads (ResourceLoader's tasks are native and carry
  no script; `ResourceLoader::clear_thread_load_tasks` waits for them before the scene is freed), and the physics race
  (PROBLEMS.md:317-339: that one is a hang).
- **The six sites:** see section 3. The weakest is lava_works.gd:278-281. Its waiter is a coroutine (`while not
  is_task_completed: await process_frame`). A node freed during the await never waits, and the node has no `_exit_tree`
  drain.
- **Fix (S):** route every `add_task` through one ledger (a static list of ids with descriptions). Drain it on the main
  scene's `tree_exiting` and print anything still owed. Give tasks static methods, not lambdas: `Callable(script, "_m")`
  holds only an ObjectID, so even a leaked task cannot outlive the language. Add a drain to lava_works.

### PERF-2 (major) Quitting the windowed game with the separate render thread: an engine refusal, then an abort
- **Player:** the real game's quit, not only the tests', can end in "Aborted".
- **Evidence:** project.godot:80 `driver/threads/thread_model=2`, which the engine itself calls experimental at boot (run_r3.log:3-5).
  - Every /tmp/real log that ran with the separate thread and reached exit (11 of 11: g2, g3, g5, g6, g7, r1, r2, r3, r4, w1, w6) printed "This function (finalize) can only be called from the render thread" (rendering_device.cpp:8862, run_r3.log tail). No single-threaded run printed it (0 of about 35).
  - run_r4 then printed "2 shaders of type SceneForwardClusteredShaderRD were never freed", "Aborted", EXIT 134.
  - In 4.7.2 the render server runs as a WorkerThreadPool task (rendering_server_default.cpp `finish()`, `server_task_id`). The device finalize is refused by its thread guard, and the device is torn down unfinalized.
- **The project's own share:**
  - rd_mirror.gd:68-71 `release()` queues a GDScript lambda on the render thread with no `force_sync()`. It is called from `_exit_tree` (trample_sim.gd:42, cover_sim.gd:221). At quit that lambda can run, or be destroyed, after `finish_languages()`: PERF-1's failure class, on the render thread.
  - robe_sim.gd:659-662 does it right: `call_on_render_thread` then `force_sync`.
- **Fix:** add `force_sync()` in `RdMirror.release()` (S). Decide the shipped `thread_model` (Luke's call). render_thread.md
  measured +12-20 % mean fps for separate; the quit abort is the price. Either end the process yourself once the save is
  written, or ship 1 until a patch release.

### PERF-3 (major) 664 engine "BUG" errors at every quit (2 more in play): terrain_tiles.gd:127 leaves dangling light pairs
- **Player:** the log is buried: 666 of run_r3.log's 670 ERROR lines are "BUG, indexing did not unpair geometries from light". The renderer also keeps pointers to freed lights.
- **Cause, read in the engine:**
  - realm.gd:242 attaches the terrain tiles once the Realm is built. terrain_tiles.gd:126-127 then sets the whole-Realm terrain to `cast_shadow = OFF; layers = 0`. By then the terrain's AABB is paired with every light in the Realm.
  - In Forward+, `instance_set_layer_mask` unpairs geometry only if `geometry_instance_pair_mask` has LIGHT (renderer_scene_cull.cpp:930-935). Forward+ returns VOXEL_GI only (render_forward_clustered.cpp:4978-4980), yet lights are still paired with geometry for shadows (:1873).
  - When each light is later freed, `_instance_unpair` early-returns on `!(light->cull_mask & layer_mask)` (:315-318). Stale entries stay in `light->geometries` (the "BUG" print, :616 and :844) and in the terrain's `geom->lights`.
  - That set is read at :950, :1712 and :4320. Today only `can_cast_shadows` guards those reads: re-enabling the terrain's shadow would walk freed lights.
  - The count matches the lights alive at the attach: 594 to 672 per run, two lines per light.
- **Fix (S):** set `terrain.visible = false` before the layer change and leave it there. A visibility change unpairs
  cleanly (:1046-1062), and the terrain's readers use the mesh, not the drawing.

### PERF-4 (major) All background work shares 2 worker threads of 8
- **Player:** longer loads. The nav bake outlives its 20 s cover wait. Path answers come late while audio synthesises.
- **Evidence:**
  - project.godot:72 `worker_pool/max_threads=8`, no `low_priority_thread_ratio`. The default 0.3 gives `max_low_priority_threads = CLAMP(8*0.3, 1, 7) = 2` (worker_thread_pool.cpp:820; main.cpp:2144-2146).
  - Every single task is low priority (the 2nd argument false or absent): realm_nav.gd:144, cue_bank.gd:203, score_stems.gd:35, landmark_voices.gd:43, interior_beds.gd:42, bell_voice.gd:24, gloom_drone.gd:23, disk_hygiene.gd:30, lava_works.gd:278, nav_assist.gd:246, quest_trail.gd:219, boss_themes.gd:144, world_map.gd:676, minimap.gd:678. So is cover_sim.gd:214's group.
  - RealmNav's `BAKE_WORKERS := 3` (realm_nav.gd:159) bakes 2 at a time, behind the boot's six audio syntheses.
  - The gdb run printed "REALM_NAV bake still running after 20000 ms": the cover held for the full `WAIT_MS` (realm_nav.gd:23, 146-147).
- **Fix (S, then measure):** set `threading/worker_pool/low_priority_thread_ratio` (0.5-0.75), or pass `high_priority`
  for the bake. Set `max_threads=-1` so the pool follows the machine (this also narrows PROBLEMS.md:338).

### PERF-5 (major) After the cover lifts: minutes of sliced main-thread work, done twice
- **Player:** the "hitches for about 30 s after the loading screen" (PROBLEMS.md:28, V3), and lava wrongly banked until the map lands.
- **Evidence:**
  - lava_works.gd:18 `SLICE_US := 2500`: 2.5 ms of rays every frame in play, 30 % of an 8.3 ms 120 fps frame. It maps twice (lava_works.gd:92-93; :65-66 off-Realm).
  - The second pass re-casts every one of the 47,840 cells to find the same answer: "LAVA banks unchanged 184x260 (4612 ms of rays)" in the gdb run, then thrown away at lava_works.gd:270-273.
  - run_r3.log: "LAVA banks mapped 184x260 in 392529 ms" and "CAMP_DRESS ... 607294 ms" (lavapipe, 2 cores).
- **Fix (M):** key the bank mask on the colliders as realm_nav does (`_collider_key`, realm_nav.gd:307) and keep it in
  GenCache. Run the second pass only if a streamed area added colliders. Map under the cover.

### PERF-6 (major, measurement) REALM_PROF charges each stage with other coroutines' work
- **Evidence:** realm.gd:192-197 times the stamp stage from before `await Phys.frame` to after `TerrainStamp.apply`: wall time across awaits.
  - run_r3.log prints "PCLAP camps spawn 52452.4 ms" (188 pawns, spawned in those awaits) between `module_wonders` and `TERRAIN_STAMP`, then "REALM_PROF 55260.9 ms stage: terrain stamp".
  - "stage: tavern 66873 ms" spans the boot diag, the first frame, ENDGAME and the Ossuary's cell split, while the tavern itself logs "DWARF look ready in 503 ms".
  - Budgets written from these lines blame the wrong system.
- **Fix (S):** sum only the synchronous sections, or print a "work" column beside wall time.

### PERF-7 (minor) realm_nav's late path stitches the seams outside the physics window
- realm_nav.gd:176-182 `_land_late` resumes on an idle timer (`create_timer(0.5, true, false, true)`). It then calls `_install` → `_stitch`.
- `_stitch` reads `direct_space_state` (:274) and rays through `RealmLayout.ground` (:290-291).
- With physics threaded (project.godot:62) that is the case core/util/phys.gd:3-8 says the engine refuses. So on the slow boots (a nav miss past 20 s) the seam links can be missing, and paths go 70-180 m round a seam (:257-258).
- Not seen in a log: the cloud runs had physics single-threaded via override.cfg.
- **Fix (S):** `await Phys.window(tree)` before `_install` in `_land_late`.

### PERF-8 (minor) Nine node_added hooks run GDScript for every node added, for the whole session
- fade_guard.gd:42, light_director.gd:92, contact_ao.gd:61, night_air.gd:102, cue_router.gd:92, cover_materials.gd:44, night_life/interior_light.gd:30 (a lambda that also connects a `tree_exiting` lambda per light).
- realm_wayfinding.gd:218 and realm_assets.gd:36 are static Callables, never disconnected, so they outlive the night: the SceneTree persists across `change_scene`.
- The gdb run counted 117,971 nodes. That is about 1 M GDScript calls in the build, plus a weakref and a `call_deferred` per GeometryInstance (fade_guard.gd:48, cover_materials.gd:60). In play, every spawned node pays 9 calls.
- Not measured. **Fix (M):** one dispatcher hooked once, switching on class.

### PERF-9 (minor) The TickPhase rule is broken in 62 places in shipping code
- These timers reset with `= P`, not `TickPhase.next` (a scan of `x -= delta; if x <= 0: x = <number|CONST>`). A `= P` reset drops each tick's overshoot, so timers drift later and merge onto one frame: the umbral-donts "Periodic ticks" rule.
- Examples:
  - brazier.gd:320: it starts at `TickPhase.first` (:43), then resets `= 0.5`, so the spread decays.
  - zone.gd:195, stamina.gd:124, player_vitals.gd:132, landmark_voice.gd:46 (one per landmark).
  - ui/compass.gd:68, ui/minimap.gd:165 and ui/waypoint.gd:74 all start at 0.0 with a 0.25 s period: the same frame from the first.
  - quest_track.gd:66, guide.gd:131, oss_hall.gd:1180, cover_sim.gd:433, cine.gd:406.
- The work in those I read is small (FoeIndex, `has_node`, a distance). tools/lint.sh does not check the rule.
- **Fix (S):** a lint rule, then mechanical edits.

### PERF-10 (minor) The debug folder is load-bearing and reads dev flags every frame for players
- world/main.gd:43 adds PerfWatch (core/debug/perf_watch.gd) to every game.
  - It owns the post-build performance pass (perf_watch.gd:544 `Atmosphere.post_build`: the terrain occluder, flora detail) and DiskHygiene (:545).
  - Its `_process` reads `--calm`, `--snap=`, `--tp3=` and `--no-particles` (:432-460).
  - It truncates user://perf_spikes.log at every boot (:25).
- PROBLEMS.md:141-142 counts the flags. The new point: core/debug cannot be cut from an export without breaking the post-build pass.
- **Fix (S):** call `post_build` from realm.gd's end; add PerfWatch only with `--dev` or a debug build.

### PERF-11 (minor) Nav warnings on every bake: AGENT_HEIGHT 1.8 is not a multiple of CELL_H 0.125
- realm_nav.gd:20 against :18. The engine warns "agent_height is ceiled to cell_height voxel units" from realm_nav.gd:140 once per tile bake (gdb run).
- :18's own comment fixed exactly this for MAX_CLIMB. **Fix (S):** 1.75 or 1.875.

### PERF-12 (minor) The one tool for the crash on quit no longer compiles
- tools/quit_probe.gd:58 reads `RealmNav._task`. RealmNav has `_tasks` (realm_nav.gd:160) and no `_task`: the typed access fails at parse.
- Its list (:58) never covered lava_works, quest_trail, nav_assist or boss_themes.
- **Fix (S):** delete it, or point it at PERF-1's ledger.

### PERF-13 (minor) dwarf_rig.gd:154: abandoning the night skips an in-flight rig batch
- `warm_finish` sets `h.group = -1` before its wait loop (:154-157). So `warm_abandon_all` (on `tree_exiting`, realm.gd:167; dwarf_rig.gd:170-180) sees `-1` and neither waits nor frees that batch.
- Quitting on the loading screen while the Keg's or the village's people build leaks the DwarfRig nodes. That is a candidate for "N ObjectDB instances were leaked at exit" (3 to 228 in the /tmp/real logs; 21 in PROBLEMS.md:96).
- **Fix (S):** clear `h.group` after the wait.

### PERF-14 (minor) Signals emitted that nobody hears (checked: connect, await and string-connect, zz/ included)
- weather_director.gd:19 `began`
- realm_stream.gd:20 `drained`
- enemy_spawner.gd:346 `settled_done`
- story.gd:45 `objectives_changed` (emitted at :119-122)
- long_ledger.gd:22 `rank_gained`
- cine.gd:28-29 `shot_started` and `actor_cue`
- quest_offer.gd:11-13 `accepted`, `turned_in` and `dismissed`
- enemy.gd:241-243 `cast_started`, `cast_ended` and `evaded` (the Events copies are the live ones)
- tally.gd:18 `counted`
- defend.gd:22 `broken`
- escort.gd:17 `fell`
- hearth.gd:34 `xp_changed` (a test only)

Each is a planned listener that never came. Delete them or wire them (S).

### PERF-15 (polish) AreaStreamer streams nothing
- world/main.gd:19 is its one entry: the Ossuary, `load_r 800`, `unload_r 900`, anchored at (-51, 226). It covers the whole 740 x 548 Realm, so the Ossuary is built at boot ("OSSUARY build 6880.3 ms", run_r3.log) and never unloaded.
- area_streamer.gd:32-39 still ticks 4 Hz all session; its hysteresis and synchronous `load()` (:64) are dead paths.

### PERF-16 (polish) Quit order and cost
- Settings (autoload 4) gets WM_CLOSE_REQUEST before Travel (autoload 5).
- settings.gd:286-288 runs `MacHelpers.reap()` first: up to 1.5 s of `lsappinfo` every 40 ms (mac_helpers.gd:124-133) before travel.gd:288-293 saves the game.
- Save first. PROBLEMS.md:143 covers the SIGKILL itself.

### PERF-17 (polish) The code graph misreports groups
- `tools/code_graph.py group` calls fire_flight, lamp, loot_chest, progression, realm_discovery and updraft "looked up, added nowhere".
- All six are added through file-local consts: fire_flight.gd:10, lamp.gd:20/129, loot_chest.gd:23, realm_discovery.gd:30, realm_pois.gd:58/399, and kindling.gd:64 (`SID`).
- AGENTS.md makes agents trust this tool before every change.

### PERF-18 (polish) Uncalled code
Ten shipping functions are named nowhere else outside comments: save_dir.gd:63 `redirected`, world_lanes.gd:189,
summit_raid.gd:348, thorn_henge.gd:337, wonder_kit.gd:450, story.gd:305, cast_fx.gd:71, real_curves.gd:47,
synth_kit.gd:132 and :140. nav_assist.gd:35 `path()` (a synchronous 100k-polygon search) is called only from zz/. On
this measure the code is clean.

### Load-time hot spots (REALM_PROF)
- **Cold, lavapipe, 2 cores, modules land/lore/wonders/flora (run_r3.log, 649 s):**
  - flora 205.6 s. The laps: trees 85.3, under_cells 63.8, emit 9.3, sample 8.4. 49,789 MultiMeshes, 31,576 colliders.
  - land 73.4 s (heights 57.5).
  - gen: flora glb 39.8 s.
  - wonders 38.0 s (sky_chain 28.0).
  - terrain settle 28.5 s.
  - lore 24.3 s (hearthward 7.9).
  - camps spawn 52.5 s for 188 pawns (279 ms each), misfiled under the stamp (PERF-6).
- **Warm, headless, all modules (gdb run, 64.3 s):**
  - nav 20.0 s: the full wait, then the late path.
  - flora 7.0, assets 6.3, life 4.7, wonders 3.1, land 2.3, lore 1.9, realm_wayside 1.9.
  - The heap at nav was 4,801 MB.
- **Worth attacking:** flora's tree and under-cell placement on a miss, the nav bake's cover wait (PERF-4), and the per-pawn spawn.

## 3. The crash on quit: every candidate

| # | Candidate | Where | Drained at exit? | Verdict |
|---|---|---|---|---|
| A | Lambda single task, coroutine waiter | lava_works.gd:278-281 | No: a freed node abandons the await; no `_exit_tree` | Fits the frames. The gdb run's lava printed "unchanged" (no task), so not that run's |
| B | Nav bake lambdas | realm_nav.gd:135-145; `_finish_task` :165-172 on `root.tree_exiting` | Yes, after the current tile (the quit waits for it). `_tasks.clear()` (:134) drops unwaited ids if a 2nd bake starts mid-bake | In flight at the crashing quit; drained as read |
| C | NavAssist path lambda | nav_assist.gd:246-250 | `_collect` :256-268 or PREDELETE :270-273. An agent never freed (an orphaned sleeper) keeps it | Needs the nav landed: not in the gdb run |
| D | QuestTrail leg lambdas | quest_trail.gd:219-220 | `_exit_tree` :238-241 | Needs the nav: not in the gdb run |
| E | Boss theme lambda (captures `scr`) | boss_themes.gd:144-151 | `_exit_tree` :172-177 | Only near an arena |
| F | Gloom drone lambda (static) | gloom_drone.gd:23 | `release()` :28-35 from ambience.gd:325 | Drained |
| G | Method-callable tasks | cue_bank, score_stems, landmark_voices, interior_beds, bell_voice, disk_hygiene, world_map, minimap | A release or `_exit_tree` wait each | Cannot make these frames (no script ref) |
| H | Group tasks | realm_land, ground_map, flora_emit, far_detail, secrets/kit, frame_jobs, dwarf_rig, cover_sim | Waited where posted, except dwarf_rig (PERF-13) | Groups free their own tasks: not these frames |
| I | Threaded loads | travel.gd:126, music_bank.gd:49/60, audio_prefetch.gd:89, lantern_ward, boss_kit, grunt_model, enemy_body, icon_art | The engine waits before the scene is freed | Excluded by the frames |
| J | Render-thread lambdas at teardown | rd_mirror.gd:68 via trample_sim.gd:42 and cover_sim.gd:221 | No force_sync | Windowed only (PERF-2) |
| K | Separate render thread teardown | project.godot:80 | Engine | The windowed abort (run_r4) |
| L | Physics thread race | project.godot:62 | Engine | A hang, not this (PROBLEMS.md:317-339) |

- **Most likely:** for the tests (headless), an un-waited lambda single task, rows A to E: the class is proven by the frames, the row is not. For the windowed game, K together with J.
- **How to confirm (S):** add PERF-1's ledger and print what is still owed at the main scene's `tree_exiting`; one crashing run names the site. In gdb without code: at the SIGSEGV run `frame 2`, take `$rbx` (the GDScript), `x/80gx $rbx`, and follow each pointer to UTF-32 "res://" text (`x/40wc <ptr>`). That names the script.

## 4. What is good

- **Per-frame discipline holds.** Of 17 group or tree walks inside `_process`/`_physics_process`, all 12 shipping ones are behind a timer, a once-flag or a preset change: night_air.gd:190/214, first_hour.gd:35-38, thornwarden.gd:204, step_mist.gd:36-38, ward_rite.gd:25-28, and the rest read.
- **MultiMesh rule: clean.** All 42 `MultiMeshInstance3D.new()` sites set interpolation OFF before `add_child`, and none live in a .tscn.
- **Reference cycles: clean.** No timer or tween is bound into its own signal; sway.gd:169 is ONE_SHOT, as the skill says.
- **Saves are sound.** travel.gd:740-763 and save_dir.gd:156-165 write a temp file and rename it, and keep a backup. settings.gd:167-182 type-checks every field.
- **Phys, PhysLate and RenderRead** answer the threaded servers carefully.
- **FrameJobs** spreads per-frame maths without shared state.
- **robe_sim** frees GPU work on the render thread and syncs.
- **LightGrid** is binned and allocation-light.
- **The audio and story workers** carry stop flags, so a quit never waits for a whole synthesis.

## 5. Not checked

- **Nothing run.** No frame time, hitch, quit time or memory curve here is mine. Every "not measured" cost is a reading of the code.
- **The logs.** Only run_r3.log remains. The 60 other logs and gdb_place.log were deleted from /tmp/real during the audit; their numbers are as read then.
- **PERF-3's count.** That all 664 errors come from the terrain is a mechanism plus a count match, not a breakpoint.
- **The Mac .app's binary** (pack_mac.sh copies only the .pck). So I cannot say whether players see the DEBUG_ENABLED errors, or whether `OS.has_feature("editor")` opens F8.
- **Whether the shipped `art/realm_cache/*.bin`** (export_presets.cfg:48) matches the build's keys. If not, every player's first load is cold.
- **Memory growth.** 127 static containers are written and never cleared in their own file. Most are build caches bounded by kinds, and Realm.release_caches (realm.gd:106-154) clears 31. None was traced for per-event growth.
- **Not read:** camp_dress's slicing; cover_sim, trample_sim, weather_fx, light_director and night_air in full; the merge utilities (mesh_merge 997, multimesh_merge 361, merge_replay 209, merge_shader 108); state_migrate, procmesh, mushroom_mesh; fight_bench and render_census.

## Coverage table

| File | Lines | Read in full | Verdict |
|---|---|---|---|
| autoload/events.gd | 41 | yes | Fine; Enemy duplicates two of its signals locally (PERF-14) |
| autoload/light_grid.gd | 193 | yes | Good; an array plus a sort per call (:112, :123), cheap as measured |
| autoload/input_setup.gd | 408 | yes | Fine; F8 is the only dev key and it is gated (main.gd:83-103) |
| autoload/settings.gd | 408 | yes | Sound parse; reap before save at quit (:286-288) |
| autoload/travel.gd | 771 | partly (1-425, 700-771) | Atomic save good; a timed-out threaded request is never collected (:171-180, harmless) |
| core/util/tick_phase.gd | 25 | yes | Correct; under-used (PERF-9) |
| core/util/slice.gd, groups.gd, layers.gd | 13/22/11 | yes | Fine |
| core/util/frame_pace.gd, profile.gd | 40/44 | yes | Fine |
| core/util/phys.gd | 182 | yes | Good |
| core/util/phys_late.gd | 196 | yes | Good; a query copy per late frame (:44, :59) |
| core/util/frame_jobs.gd | 147 | yes | Good; its main-thread join is safe given PERF-4's cap |
| core/util/render_read.gd | 106 | yes | Good |
| core/util/rd_mirror.gd | 71 | yes | `release()` lacks force_sync (PERF-2) |
| core/util/save_dir.gd | 64 | yes | Good; `redirected` unused |
| core/util/disk_hygiene.gd | 80 | yes | Fine; `report` written from a worker (:75) |
| core/util/mac_helpers.gd | 73 | yes | Blocks quit up to 1.5 s |
| core/util/time_slow.gd | 94 | yes | Fine |
| core/util/mesh_stamp.gd | 57 | yes | Build-only; an array per triangle (:136-138) |
| core/world/fade_guard.gd | 192 | yes | Sound; a node_added hook (PERF-8) |
| core/world/area_streamer.gd | 128 | yes | Streams nothing (PERF-15) |
| core/world/realm/realm.gd | 286 | yes | Stage timers span awaits (PERF-6) |
| core/world/realm/realm_nav.gd | 349 | yes, but 1-16 and 25-59 skimmed | PERF-4, -7, -11; the drain itself is correct |
| core/world/realm/terrain_tiles.gd | 317 | partly (1-70, 110-130) | :127 causes PERF-3 |
| core/world/lava_works.gd | 552 | partly (1-100, 228-300) | PERF-1 row A, PERF-5 |
| core/world/gloom_drone.gd | 78 | yes | Drained; resynthesised every boot (polish) |
| core/enemy/nav_assist.gd | 295 | partly (28-285) | Drained per agent |
| core/story/quest_trail.gd | 416 | partly (195-250) | Drained |
| core/life/wildlife/boss_themes.gd | 671 | partly (125-185) | Drained |
| core/vfx/audio_prefetch.gd | 107 | yes | Drains its loads (:72-77) |
| core/audio/music_bank.gd | 106 | yes | Fine |
| core/anim/robe_sim.gd | 852 | partly (640-742) | Teardown correct |
| core/npc/dwarf_rig.gd | 908 | partly (130-190) | PERF-13 |
| core/debug/perf_watch.gd | 615 | partly (1-40, 425-460, 520-545) | Load-bearing debug (PERF-10) |
| world/main.gd | 132 | partly (1-105) | Wiring; the F8 gate is correct |
| tools/quit_probe.gd | 124 | partly (1-90) | Does not compile (PERF-12) |
| cue_bank, score_stems, landmark_voices, interior_beds, bell_voice | 365/311/235/194/104 | task lines only | Each has a stop flag and a wait |
| All 912 shipping scripts | - | pattern scans, every hit read | TickPhase (62 breaks), MultiMesh (42 clean), cycles (0), per-frame walks (12 guarded), statics (127), signals, groups, functions |
