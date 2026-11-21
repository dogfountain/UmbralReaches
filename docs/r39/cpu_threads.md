# r39 CPU threads: live checklist

Brief: `docs/r39/briefs/cpu_threads.md`. Branch `cpu-threads` (clone `/Users/luke/UmbralReaches_threads`).

Measuring (Luke, 21 Nov, replaces the brief's smoothness line): every run vsync OFF, uncapped, with `--loading`
(the real loading screen's warm-up first). Compare fps, 1% low, p99, worst, scripts, physics, render CPU, draws
and the GPU-bound share against a same-evening master run made the same way.
Luke (21 Nov): "All gpu and cpu cores should be used": per-instance animation loops go into the shader
(TIME / INSTANCE_CUSTOM), WorkerThreadPool only for real logic.

## Diagnosis

- [x] `--blame` on master at r_spawn_west and r_orchard_save (t_reedholm and r_downs_w_n stopped: the lock was the
  lead's). Scripts 2.3-2.6 ms are a long tail of ~150 processing groups; no one pure-data loop dominates.
  r_spawn_west: folk_actor x34 0.55, folk_stage 0.46, player 0.33, unit_frames 0.33, life_director 0.26,
  telegraph_glow 0.24, villager x49 0.21, combat_state 0.21, light_signatures 0.20, landmark_beacon x18 0.18,
  unkindled_glow x34 0.17, hit_reads 0.16 ms. r_orchard_save: villager x59 0.28, life_director 0.22, compass 0.22,
  ember_post x36 0.16, quest_runner 0.11, folk_actor 0.11 ms.
- [x] What threaded physics allows (Godot 4.7.2 + Jolt, tested in a bare project, `scratchpad/cpu_threads/exp`):
  - `direct_space_state` is null outside the physics window ("Space state is inaccessible right now"); the window is
    `_physics_process`, the `physics_frame` signal, physics-mode timers/tweens and deferred calls queued from inside it.
  - `_ready`, `_process`, idle timers, `process_frame` handlers and deferred calls queued from `_process` are outside it.
  - `move_and_slide` outside it fails ("body_test_motion ... must not be called while the physics space is being
    stepped") and does not move; `RayCast3D.force_raycast_update` fails the same way.
  - A space state object kept from the window still answers outside it but races the step: every cached `_space`
    read later from a frame is a bug under threads.
  - A body added in the window is seen by a query in the same window; a body moved is seen once the transform
    notifications flush (as single-threaded).
  - `PhysicsServer3D` getters from `_process` round-trip to the physics thread (14 us idle; they wait out a step).
- [x] 177 `direct_space_state` sites in game code, ~460 query calls (280 helpers take a space); a call-context pass
  (`scratchpad/cpu_threads/bin/qctx.py`) named the ones reached from `_process`, input, idle timers and deferred calls.

## The tools (core/util)

- `phys.gd` (`Phys`): `threaded()`, `open()` (a query may run now), `space(node)` (null outside the window, no engine
  error; `-- --phys-trace` prints each place that asks there once: PHYS_LATE), `try_space(node)` (the same, quiet, for
  code that keeps an answer), `await Phys.window(tree)`, `await Phys.frame(tree)` (the next frame, then the window: a
  build step that lets the loading screen draw), `Phys.at_tick(method)` (in place of a direct call: now in the window,
  else at the start of the next physics frame, once), `Phys.deferred(method)` (in place of call_deferred), `timer()`.
  Single-threaded every helper answers at once: the old behaviour exactly.
- `phys_late.gd` (`PhysLate`): queries asked by code that draws every frame (a camera boom, an aim ring, a lens) under
  an int key: in the window at once; outside it the answer this key got on the latest tick, and the query (copied as
  asked) is asked again at the start of the next physics frame. `ray`, `shape`, `cast`, `fn` (any query function, e.g. a
  nav's floor_at), `ground` (a walker's floor carried along the slope of its last two answers).

## Sites

Build (the Realm and what it starts):
- [x] `realm.gd`: every step's frame wait is `Phys.frame`, every module ends in the window (`Phys.window`); the
  braziers' spawn points are found at the end of the build.
- [x] In-build waits: `rift/features.gd`, `camp_dress.gd`, `realm_nav.gd` (the bake poll), `village.gd` (build,
  rig wait, restorations), `lava_works.gd` (sliced bank rays).

Runtime, per system (what moved where):
- [x] Player: `player_camera.gd` (every boom query through PhysLate; a trunk's radius asked of the server once),
  `player_casting.gd` (aim ring), `player_targeting.gd` (crosshair ray; the lock flick's pick on the tick),
  `player.gd` (interact / lock on / next target on the tick after the press), `player_locomotion.gd`,
  `player_traversal.gd`, `player_evasion.gd`, `staff_arts.gd`, `grapple.gd`, `character_rig.gd`, `magic_bolt.gd`
  (`Phys.space`), `bolt_pool.gd` (prewarm deferred into the window).
- [x] Horses: `horse.gd` (`ground_late`: the plane of the last tick's ground; footfall surface read on the tick;
  paddock pick and fence ray on the tick), `horse_paddock.gd`, `horse_race.gd` (rivals steer on the tick),
  `stables.gd` (a far whistle brings the horse on the tick).
- [x] Village: `villager.gd` (walks set off on the tick; sidestep, follow and separation probes through PhysLate.fn),
  `village.gd` (leg warm-up on the tick), `village_shop.gd`, `wayfarers.gd` (parties on the tick).
- [x] Folk and wildlife: `folk_actor.gd` (ground ray on the tick), `folk_stage.gd` (built one a tick), `pets.gd`
  (built and grounded on the tick), `life_director.gd` (rats on the tick), `life_beasts.gd` (an animal's own ground
  through PhysLate.fn; rats' floor cells kept), `weather.gd` (roof ray on the tick).
- [x] Foes and encounters: `rares.gd`, `encounters/director.gd`, `staging.gd` (clocks on the physics tick),
  `guardians.gd`, `boss_kit.gd`, `world_events.gd` (clock on the tick; site heights kept), `roam_events.gd`,
  `watch.gd`; gameplay SceneTree timers in core/enemy, core/skills, core/life (progression skills and fx, encounters,
  secrets), boss arenas, raids, lava, story, vitals and bolts are physics timers (`create_timer(t, always, true)`).
- [x] World: `zone.gd` (saved-spawn check), `brazier.gd` (spawn point kept from the window), `ember_post.gd` (seat on
  the tick), `camp_rite.gd` (the lens's clip from the tick), `ambience.gd` (spot calls on the tick),
  `story_readables.gd`, `reach_state.gd`, `quest_markers.gd`, `quest_trail.gd`, `opening_shot.gd`, `photo_mode.gd`,
  `escort.gd` / `defend.gd` / `encounter_kit.gd`, `kindling.gd`, `hud.gd`, `loading_screen.gd` (views grounded in the
  settle phase; the combat set raised on the tick), `sfx.gd` (a one-shot started off the tick gets its occlusion on the
  next one, inside its 14 ms rise), `enemy_audio.gd`.
- [x] The lead's area, two edits only (coordinator, 22 Nov): `night_life/light_signatures.gd` `_ground_step`,
  `night_life/weather_life.gd` `_glints` (`_ys_want` / `_ys_fill`).
- [x] Debug: `perf_watch.gd`, `render_census.gd`, `fight_bench.gd`.
- [x] Tests and harnesses: the tests that query (49) wait in the physics window (`Phys.frame`, physics timers,
  `_process` state machines on the physics tick); `perf_tour.gd`, `perf_moments.gd`, `perf_camps.gd`, `spawn_audit.gd`.

Script work off the main thread / onto the GPU:
- [x] `lava_works.gd`: the banks' distance field on a WorkerThreadPool task (was sliced over ~20 main-thread frames).
- [x] `landmark_beacon.gd` -> `landmark_glow.gdshader`: fade, size and flicker on the GPU, a visibility range culls it
  (no script a frame; 18 beacons).
- [x] `unkindled_glow.gd` -> `unkindled_glow.gdshader`: the flicker on the GPU, lit state by `lit_changed` (34 glints).
- [x] `ember_post.gd`: the fire's state by `lit_changed` only (36 posts were a check a frame for their first minute).
- [x] `nav_assist.gd`: an enemy's path search runs on a WorkerThreadPool task, asked at one think and taken up at the
  next (waited for there: the walk does not depend on the worker's speed); a search was 0.2-25 ms of the physics tick.
- Navigation map and region syncs already run asynchronously (4.7 defaults: navigation/world/map_use_async_iterations,
  region_use_async_iterations); the quest trail's path queries were already on workers.

## Measurements (22 Nov, 01:28-01:42, one machine, back to back)

Plain tour, vsync off, uncapped, `--loading` (the real loading screen and its warm-up first), Balanced, 1600x1000:
master 22446bbb (`scratchpad/cpu_threads/tour_master.log`) against cpu-threads 04be94a7 (`tour_branch.log`).

| | master | cpu-threads |
| --- | --- | --- |
| 48 views, mean fps | 137.3 | 140.1 (+2.1 %, 42 of 48 views faster) |
| mean frame | 7.40 ms | 7.26 ms |
| mean 1% low | 89.1 | 93.4 |
| mean p99 / worst | 9.57 / 16.8 ms | 9.50 / 15.3 ms |
| mean scripts | 1.87 ms | 1.74 ms |
| mean physics (max/s) | 1.39 ms | 2.05 ms (see below) |
| mean render CPU | 2.08 ms | 2.05 ms |
| mean rest (GPU wait + engine) | 3.45 ms | 3.46 ms |
| GPU-bound share (rest / frame) | 47 % | 48 % |
| path, total | 140.8 fps, 1% low 85.6, p99 10.2, worst 22.5 | 145.2 fps, 1% low 90.7, p99 9.9, worst 43.0 (one frame, stuck at the henge foot as on master) |
| summary | lowest 103.5 fps, lowest 1% low 45.4, worst 59.8 ms | lowest 104.5 fps, lowest 1% low 57.0, worst 43.0 ms |
| Realm built / load to realm_done | 19.3 s / 30.1 s | 20.0 s / 31.1 s |
| draws | same (1378 mean) | same |

Heavy views (frame, master > branch): r_spawn_west 9.56 > 9.57 ms, r_orchard_save 9.66 > 9.41, t_reedholm 8.42 >
8.23, r_downs_w_n 8.50 > 8.83; their GPU-bound share 44-50 % before and after: the main thread is still the limit.
The physics column is the worst physics iteration a second; it now also holds the work moved onto the tick (the
camera's, villagers' and beasts' late queries are asked again at the start of each physics frame) and the wait in
sync() for the physics thread, while Jolt's step itself left the main thread: frame time and the 1% lows are the
measure. The branch's first run after the change rebuilt the land and flora caches (they key on the realm scripts'
source): later runs hit them. The threaded runs logged no "Space state is inaccessible", no "being stepped", no
SCRIPT ERROR; `--phys-trace` named one place (the paper doll's rig, in a world of its own: now asked quietly).

## Left

- The zz dev tools that ray the world from rendered frames (85 probes and shot scripts, zz/trailer.gd among them)
  are not converted: under threads their ground and camera rays fail ("Space state is inaccessible"). The tests and
  the perf harnesses are converted; the trailer's shots need the lead's frame QC after the same treatment (its
  `_process` on the tick: with --fixed-fps 60 one tick a frame). Until then run such a tool with an `override.cfg`
  holding `[physics]` `3d/run_on_separate_thread=false`.
- No tests run (by the brief): the 49 converted tests now wait on physics ticks (longer wall time, more game time).
- `--blame` at t_reedholm and r_downs_w_n not run (the lock was needed by the lead).
- Script work: no single pure-data loop dominates (folk_actor is the lead's). Not done: the wildlife glide (per
  animal interpolation into MultiMesh buffers: its node reads would need splitting out to run on workers, or the two
  ticks' poses on the GPU), the villagers' far steps (scene-tree writes), the compass and unit frames (UI drawing).
- Latency the threads bring (each within a physics tick, 16 ms): [interact] / lock on / next target act on the tick
  after the press; the camera boom, aim ring, crosshair and cinematic lenses read queries one or two frames old; a
  villager sets off on its walk a tick later; an enemy takes up its path's corners one think later; a one-shot's
  occlusion lands inside its 14 ms rise.
