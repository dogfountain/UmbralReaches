# r39 physics thread: live checklist

Brief: `docs/r39/briefs/physics_thread.md`. Branch `physics-thread` (clone `/Users/luke/UmbralReaches_phys`).
`physics/3d/run_on_separate_thread=true` again (project.godot).

## 1. The follow and escort stalls

- [x] **Joram's walk (quest_test, "Joram reaches the forty-first stone").** Root cause: villager.gd `_follow` probed the
  step it was about to take (floor_at, clear_ex through PhysLate.fn), but threaded the answer is the latest tick's, of
  where he stood one to three frames earlier. So he stepped where the probe would have refused him: into the column of
  whatever stood ahead (south of (-4.4, 44.4)). From inside it every way on (straight, 35 and 70 degrees either side) was
  refused, and he stood 20 cm nearer the waypoint than single-threaded, inside the 5.6 m below which the catch-up never
  fires: stuck for good, then "waiting" once the lead moved on (19.5 m walked, single-threaded 41 m).
  Fix: `PhysLate.probe(key, f, args, miss, at, near)` (an answer counts only while it is of a place within `near` of
  `at`, else `miss`: a key's answer from an earlier walk was taken as this place's), and threaded the follower's probe
  reaches 4 steps ahead (as far as he walks before its answer comes back), the floor eased toward the probed one.
  Single-threaded the probe is the step and answers at once: bit-identical. Threaded he now stops where single-threaded
  does (both are then caught up unseen at the same spot, 5.63 / 5.66 m from the waypoint; walked 40.6 / 40.7 m).
- [x] **The escort (quests_r34_test, "mere_ferry: step 2 (escort) did not move on").** Root cause: escort.gd deferred
  the whole waypoint arrival (`_reached`) to the physics tick because the ambush there rays the ground. The test ticks
  the walker 4000 times with no frame between, so the tick never came and the walker stood at its first waypoint.
  Fix: the waypoint is reached at once (checkpoint, next point, the end of the road, `arrived`); only the ambush waits
  for the window (`_ambush_due`, at once single-threaded; dropped if the walker fell or arrived meanwhile).
  `PhysLate.ground(..., near)`: the escort's floor is never the floor of where it fell.
- [x] `_walk_to` (the network walks) sets off on the tick and waits in "wait": not busy, nothing waits on it for good.
  The walk's sidestep and separation probes keep PhysLate.fn (cpu-jobs owns villager.gd's step section): see Left.

## 2. The build "hang" (crypt_r34_test in the suite)

- [x] Not a hang. The test's 400 s guard was `create_timer(400, true, true, true)` (physics mode, ignoring the time scale:
  made so by the cpu-threads conversion). The engine takes the frame's unscaled delta off such a timer on every physics
  tick, so a slow frame with 8 ticks counts 8 frame-times. In the failing suite the crypt log is 53 s from birth to exit:
  the guard fired 53 s in, mid-build, after "REALM encounters in", and quit. A bare-project test
  (`scratchpad/physics_thread/exp`, 300 ms frames): a 10 s physics timer ignoring the time scale fired at 1.25 s real;
  the process-mode one at 10.5 s.
- [x] Fix: `Phys.secs(tree, s)` (real seconds, then the window). The crypt guard is a process timer again and prints its
  real elapsed time and the build's stage; the `_secs` helpers of combat_r31, life, living_realm, world_react,
  world_sound and world_weather tests and perf_moments / perf_camps take Phys.secs.
- [x] Made impossible: `tools/lint.sh` fails on `create_timer(t, always, true, true)` anywhere (core, ui, world,
  autoload, zz).
- [x] The other suspects read: NavAssist's path task (`NavigationServer3D.query_path` on a worker, taken up at the next
  think) needs nothing of the main thread; the lava banks' task is plain data, polled on process frames; RealmNav's
  bake is polled with Phys.frame and bounded (WAIT_MS); every build await is on `process_frame` / `physics_frame`, which
  cannot be missed.
- [x] encounters_test "the camp refills (1 rose)": the refill raises one pawn a rendered frame; the test waited n+4
  physics frames, which a slow frame runs before its one `_process`. It waits rendered frames, then the window.

## 3. The setting

- [x] `physics/3d/run_on_separate_thread=true`; ARCHITECTURE.md's Physics section (the three traps, the dev tools).

## 4. The zz dev tools

- [x] Every zz tool that queries the world was read (86 files):
  - per-frame shot and probe state machines: `_process` -> `Phys.drive(_frame_step, delta)` (at once single-threaded;
    threaded on the next tick with the frames' time added up): boss_intro_shots, camp_shots, creature_shots,
    crossing_shots, density_map, density_shots, flora_path_still, free_shots, ground_probe, ground_shots,
    grounded_shots, keg_seq, lamps_probe, lamps_shots, life_reach_shots, life_shots, map_survey, progression_shot,
    r37_west_shots, realm_flora_shots, realm_lore_shots, scale_pilot_shots, secrets_shot, skill_shots, skill_ui_shot,
    survey, tree_fade_shots, world_poi_shots, world_shots, trailer (its kits run inside its step);
  - coroutines: `Phys.frame` for process-frame waits, `Phys.window` after idle timers and drawn frames, or at the start
    of a run started deferred: cam_gate, combat_strip, encounters_shots, horse_ride_cap, map_audit_probe,
    map_audit_shots, oss_shots, oss_walk, play_capture, player_parts, probe_point, quest_shot, raids_r34_shots,
    script_cost, smoke_census, town_probe, zone_fit_probe;
  - frame-time and smoothness samplers keep their frame; their one-off rays go on `Phys.at_tick`: char_cost, npc_perf,
    perf_look, perf_lines, life_walk_perf, gloom_shots, smooth_probe, first_minutes; their per-frame probes read
    PhysLate: horse_ride_cap (the lens), horse_feel_probe (hoof heights, PhysLate.ground);
  - already in the window (no change): ambush_probe, audit, combat_shots, critA_color_shot, encounters_probe,
    move_shots, path_bench, play_bot_brain, realm_flora_check, realm_land_check, realm_probe, realm_sweep, realm_walks,
    secret_probe, secrets_probe, sight_probe, spawn_point_probe, trav_realm, village_probe, visual_probe.
- [x] perf_tour.gd untouched (it was converted in cpu-threads).
- [ ] The trailer's shots: frame QC by the lead (its step now runs on the tick; one tick a frame under Movie Maker).

## Runs (before "test only at the end", 22 Nov)

Threaded, in this clone, through the lock:
- alone-ish (quest_test + quests_r34_test together, 06:48): both clean (were: 6 and 2 failures every time);
- single-threaded control (override.cfg, quest_test, 06:51): clean; Joram's trace matches the threaded one;
- loaded (8 at once: crypt_r34_test x3, encounters_test x2, quest_test, quests_r34_test x2, 06:54-06:56): all 8 clean.
Then the coordinator: no more tests; the lead runs the one suite.

## Measurement (22 Nov, same evening, one machine)

Plain tour (`zz/perf_tour.tscn -- --loading`), vsync off, uncapped, Balanced, 1600x1000, through the lock, home
`keep:phystour`. Master: this clone with `physics/3d/run_on_separate_thread=false` in a temporary override.cfg (master has
only docs commits past this branch's base 9408bc25, and every change here answers bit-identically single-threaded), 07:32
(`scratchpad/physics_thread/tour_master.log`). Branch: threaded, 6ad4fa64, 08:06 (`tour_branch2.log`).

| | master (single-threaded) | branch (threaded) |
| --- | --- | --- |
| 48 views, mean fps | 152.9 | 155.3 (+1.6 %, 46 of 48 views faster) |
| mean frame | 6.65 ms | 6.54 ms |
| mean 1% low | 120.8 | 125.7 |
| mean p99 / worst | 8.08 / 9.25 ms | 7.83 / 8.74 ms |
| mean scripts | 1.64 ms | 1.55 ms |
| mean physics (max/s) | 2.02 ms | 1.97 ms |
| mean render CPU / rest (GPU wait + engine) | 1.91 / 3.10 ms | 1.91 / 3.09 ms |
| GPU-bound share | 47 % | 47 % |
| draws (mean) | 1325 | 1326 |
| path, total | 157.9 fps, 1% low 105.3, p99 9.1, worst 21.3 | 160.3 fps, 1% low 108.9, p99 8.8, worst 10.8 |
| summary | lowest 110.6 fps, lowest 1% low 85.7, worst 21.3 ms | lowest 115.5 fps, lowest 1% low 87.1, worst 13.4 ms |
| heavy views (frame) | r_spawn_west 9.04, r_orchard_save 8.70, t_reedholm 7.72, r_downs_w_n 7.62 ms | 8.66, 8.43, 7.55, 7.41 ms |
| load to realm_done / built | 28.3 / 16.4 s | 29.8 / 17.6 s (not comparable: see below) |

- The threaded tour logged no "Space state is inaccessible", no "being stepped", no SCRIPT ERROR, no PHYS_LATE.
- Load: the placement cache keys on the source of every script under core/world and core/life, so the branch run after
  the StaticDraws edit missed `wayside_plan` and `terrain_settle` (master hit them): ~1.2 s of the build. The
  cpu-threads pair, both warm, was 19.3 / 20.0 s.
- The first threaded tour (07:16, `tour_branch.log`) is void: a SCRIPT ERROR in static_draws.gd `convert_world` (a part
  of the night freed during the pass's slices, its name read off the freed node) ended the conversion, 15k still meshes
  stayed nodes (40k -> 56k nodes) and it read 151.1 fps. Fixed (6ad4fa64: the freed part is skipped); the race is a
  timing one, not the thread's own, and the guard holds either way.

## Left

- villager.gd `_walk`'s sidestep and `_separated`'s push still read PhysLate.fn: a key's answer from an earlier blockage
  elsewhere can steer the first frame of a sidestep (it is pulled back on the next answers; never a stall). The same
  `PhysLate.probe` would settle it; left for whoever holds villager.gd's step section (cpu-jobs).
- quest_test's forty-first stone route passes waypoint (-5, 39) only by the catch-up teleport, single-threaded and
  threaded alike, 3-6 cm over its 5.6 m threshold: a pre-existing knife edge in the test's route.
- The dev tools were converted and parse; none was run (by the brief's rules). The trailer needs the lead's frame QC.
- The threaded build waits a physics frame at each step (Phys.frame): the cpu-threads pair measured it at +0.7 s of
  load; not re-measured warm here.
- After "test only at the end": the edits since the runs (villager.gd narrowed to _follow, the dev tools, the lint rule,
  the StaticDraws guard) are untested; the lead's suite covers them.
