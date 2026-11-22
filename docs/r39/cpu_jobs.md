# r39 CPU: the main thread's scripts on every core (live checklist)

Brief: `docs/r39/briefs/cpu_jobs.md`. Branch `cpu-jobs` in `/Users/luke/UmbralReaches_jobs` (from master 57c30a77).
Scratch `<S>` = the session scratchpad `cpu_jobs/`: `run.sh` runs one windowed tour through `camps_perf/gd.sh` (the
machine lock, a watchdog, a 20 MB log cap, the copy of Luke's save), HOME `keep:jobs`; `base/` the diagnosis logs.
Master for the diagnosis and the final measure: a worktree of 57c30a77 at `/Users/luke/UmbralReaches_jobs_master`
(its `.godot` and `art/realm_cache` cloned from the clone's).

Order (brief): diagnose (`--blame` at r_spawn_west, r_orchard_save, t_reedholm, r_downs_w_n and the plain tour, vsync
off, `--loading`), build everything, then measure once. No tests here (the lead runs the one suite).

## State

- [x] diagnosis: r_spawn_west `--blame` on master's code (`base/blame_r_spawn_west.log`)
- [x] diagnosis: r_orchard_save, t_reedholm, r_downs_w_n `--blame` from the master worktree (the first two had run in
      the clone while it was being edited: `base/mixed/`, not used)
- [x] the plain tour on master (`base/tour.log`, 08:47)
- [x] built: FrameJobs (`core/util/frame_jobs.gd`) and its jobs (below)
- [x] built: the plain fixes (below)
- [x] parse check (`tools/parse_all.gd`: 1034 scripts, 0 bad, after the last edit), `tools/lint.sh` clean, a headless
      import for the new script's uid
- [x] measured: master and this branch back to back, the plain tour + `--loading`, vsync off; `--blame` at r_spawn_west
      only (stopped by the lead)
- [ ] tests: not run here (the lead runs the one suite)

## FrameJobs (`core/util/frame_jobs.gd`)

A system with a pure-data step this frame adds two callables: `calc` (maths on its own arrays: no node, no server, no
shared state) and `put` (its writes into the scene). Late in the frame (`process_priority` 900, after everything at the
default priority, before the motion blur's 1000) every calc of the frame runs as one `WorkerThreadPool.add_group_task`,
joined there, then every put runs in the order the jobs came, on the main thread, before the frame is drawn. Each job has
a weight (~5 us units: a rig's easing 1, a person's whole pose 10). A frame goes to the pool when it has two jobs or more
and the work besides its heaviest job weighs 4 or more: the pool takes every job but the heaviest, which the main
thread runs meanwhile instead of idling in the join, on at most as many threads as those jobs and as performance cores
beside the main one (7 of 12 here). The first build sent every frame weighing 8 whole to the pool and waited: its JOBS
lines showed one pose and a few easings slower there (~100 us a frame) than inline (~5 us a weight unit)
(`final/v1/branch_tour.log`). One per night, under the current scene (its meta), made on first use; until it has
run once `of()` answers null and the caller does its step inline as before. Process mode ALWAYS (a job queued under a
pause is written the same frame).

Jobs:
- **The people's bone easing** (`npc_life.gd blend_step`: villagers, the folk, the Keg's dwarves): only the bones whose
  two poses differ are eased (blend_to keeps the mask); the slerps are the calc, the bone writes the put. A rig posed
  since blend_to (`DwarfRig.applied`, counted in apply() and pose()) gets every bone inline, as before; a queued put
  stands aside for a pose written after it.
- **The folk's poses** (`folk_poses.gd pose_calc` / `pose_put`, `folk_actor.gd`): the whole pose (IK, the acts, the
  overlays, the gaze) from the actor's and the rig's script state and the body's transform as the actor took it
  (`_gx`, `_gry`); the put writes the root offset, the bones, the carried light and a strike's sparks, then the
  crossfade and blend_to.
- **The wildlife's glides** (`life_group.gd glide_prep` / `glide_calc` / `glide_put`: herds, birds and their mice,
  flocks, ponds): the rows between two ticks are the calc, the buffers sent to the server the put.
- (Not the wanderer's skin bones: built, then put back inline. `zz/ride_sync_test.gd` reads the rider's pelvis bone in its
  `_process` at priority 100 against the horse of the same frame; written at 900 it would read a frame late.)

## Plain fixes

- `motion_blur.gd`: uniforms set only on frames the quad is drawn; StringName keys.
- `ui/waypoint.gd`: the tracker, the trail and the wanderer kept once found; NodePath literal for the loading screen.
- `ui/gear_doll.gd`: the paper doll's CharacterRig is PROCESS_MODE_DISABLED while its page is closed (the panels' warm-up
  builds her at the load; she ran every frame unseen: the second `character_rig.gd` in `--blame`).
- `ui/unit_frames.gd`: a layer's signature built only on a frame it is due; the cast bar's state once.
- `folk_actor.gd`: one position write a frame (x/z with the ground's y), the yaw only when it changed as stored
  (float32), the settled ground not at all; the stride cached.
- `villager.gd`: no pose past the range his body and a carried glow are drawn to (`npc_life.gd drawn_r2`, capped at the
  old 150 m); the yaw only when it changed as stored.
- `village.gd _park_step`: the villagers and their saved time in packed arrays (same order, same steps); parked from
  55 m (was 152 m), stepped from here on their own far schedule (every 4th frame, every 16th past 150 m, by instance id)
  with the time saved up, as their own `_process` did while running every frame only to count the time.
- `pets.gd`: the dogs' owners found by id from the stage's list, not by reading every person's id 3-4 times a dog a frame.
- `fire_road.gd blocked_reason`: FoeIndex.around instead of every foe in the Realm (hud_rest every 0.6 s, first_hour 3 s).

## Diagnosis (master 57c30a77, `--blame --loading`, vsync off; ms of script a frame; the tool's noise is ~0.05-0.15 a row)

`base/blame_*.log` (r_spawn_west from the clone before any edit, the other three from the master worktree).

| script | r_spawn_west | r_orchard_save | t_reedholm | r_downs_w_n | mean |
|---|---|---|---|---|---|
| (all scripts) | 2.336 | 2.041 | 2.026 | 1.833 | 2.059 |
| villager.gd | 0.250 | 0.178 | 0.209 | 0.162 | 0.200 |
| character_rig.gd (x2: the wanderer, the paper doll) | 0.136 | 0.161 | 0.206 | 0.155 | 0.165 |
| player.gd | 0.127 | 0.153 | 0.186 | 0.149 | 0.154 |
| folk_actor.gd | 0.298 | 0.016 | 0.126 | (asleep) | 0.110 |
| unit_frames.gd | 0.123 | 0.080 | 0.124 | 0.108 | 0.109 |
| village.gd | 0.113 | 0.108 | 0.135 | 0.063 | 0.105 |
| life_director.gd | 0.149 | 0.087 | 0.074 | 0.084 | 0.099 |
| weather.gd | 0.065 | 0.116 | 0.033 | 0.065 | 0.070 |
| light_director.gd | 0.033 | 0.059 | 0.091 | 0.081 | 0.066 |
| fade_guard.gd | 0.047 | 0.039 | 0.060 | 0.056 | 0.051 |
| pets.gd | 0.113 | 0.063 | -0.042 | 0.009 | 0.036 |

The brief's list (the 21 Nov run at r_spawn_north, without `--loading`: 24 pipeline compiles landed in its blame windows,
1 and 5 in these runs) measured with the cover: motion_blur.gd 0.008 / 0.040 / -0.006 / 0.009, waypoint.gd -0.025 /
0.055 / 0.026 / 0.032, mix_director.gd -0.030 / 0.022 / -0.004 / 0.003, cue_router.gd 0.014 / 0.032 / -0.035 / 0.015,
scape_music.gd ~0 at all four, ossuary.gd -0.035 / 0.066 / 0.011 / 0.001, oss_lift.gd -0.055 / -0.155 / -0.096 / 0.039,
gloom_world.gd 0.034 / -0.002 / 0.004 / -0.014; landmark_beacon.gd and unkindled_glow.gd do not process at all (0).

## Measured (stopped by the lead after the branch tour and one branch blame; no jobs-off tour, three blames not run)

Plain tour, vsync off, `--loading`, back to back: master worktree 09:05 (`<S>/final/v2/master_tour.log`), the branch at
58ca15b7 09:13 (`final/v2/branch_tour.log`, `--jobs-stats`). The last commit (1b478d8c, villager drawn-range gate) is in
neither and was not parse-checked in a run.

| view | fps | 1% low | worst ms | scripts ms | physics ms | render-cpu ms |
|---|---|---|---|---|---|---|
| r_spawn_west | 111.0 -> 114.9 | 83.6 -> 65.1 | 12.3 -> 31.8 | 2.40 -> 2.24 | 2.61 -> 2.34 | 2.56 -> 2.48 |
| r_orchard_save | 114.6 -> 116.8 | 82.1 -> 85.2 | 15.9 -> 12.9 | 2.12 -> 1.94 | 2.39 -> 2.53 | 2.35 -> 2.36 |
| t_reedholm | 102.4 -> 97.2 | 80.7 -> 30.6 | 12.7 -> 81.4 | 2.33 -> 2.35 | 3.64 -> 3.12 | 2.90 -> 3.08 |
| r_downs_w_n | 124.6 -> 127.2 | 92.8 -> 94.0 | 13.0 -> 12.5 | 1.83 -> 1.69 | 2.62 -> 2.30 | 2.28 -> 2.25 |
| all 48 views (mean) | 140.2 -> 139.2 | 103.2 -> 98.9 | 15.7 -> 20.5 | 1.75 -> 1.70 | 2.22 -> 2.51 | 2.02 -> 2.07 |
| path (TOTAL) | 141.3 -> 143.2 | 82.6 -> 94.4 | 68.3 -> 34.9 | 1.78 -> 1.70 | 2.26 -> 2.23 | 1.94 -> 1.98 |

Spread between the two master tours of the morning (08:47 `base/tour.log` vs 09:05): all-view mean 141.3 vs 140.2 fps,
scripts 1.69 vs 1.75 ms; Reedholm alone 109.6 vs 102.4 fps. The branch's one 81.4 ms frame at Reedholm is not named
(no `--hitches` in the plain tour); the first branch build's tour (`final/v1/branch_tour.log`, 08:55, every frame
weighing 8 sent whole to the pool) had Reedholm 107.5 fps, worst 12.0 ms, and all-view scripts 1.62 ms.

FrameJobs (`--jobs-stats`, the whole tour): 85 % of frames had jobs, 53 % of those went to the pool, 6.1 jobs and
weight 7.8 a frame with jobs, 39.5 us a frame in FrameJobs including the puts (v1: 43.0 us).

`--blame` at r_spawn_west on the branch (58ca15b7, `final/v2/blame_r_spawn_west.log`): frame_jobs.gd **-0.165 ms**
(switching it off, every step inline, costs 0.165 ms more there); character_rig.gd 0.136 -> 0.017 (the paper doll);
village.gd 0.113 -> 0.072; unit_frames.gd 0.123 -> 0.094; villager.gd 0.250 -> 0.378 (the per-frame drawn-range ask:
fixed in 1b478d8c, not measured); folk_actor.gd 0.298 -> 0.295; life_director.gd 0.149 -> 0.261; pets.gd 0.113 -> 0.150.
That run is noisy (light_moths.gd 0.487, hit_reads.gd 0.366, fog_banks.gd 0.200, none touched here) and its load hit
static_draws.gd:373's SCRIPT ERROR (a freed part read after the pass's awaits; 0 meshes converted, ~15k more nodes):
the same error is in other lanes' logs today (render_thread/diag1.log, physics_thread/tour_branch.log), not this
branch's. The Reedholm branch blame was stopped at 09:33 to make that fix and not run again.

## Left

- **The villagers' own pose** (villager.gd `_pose`, the largest of villager.gd's cost near Hearthward) stays on the main
  thread: it reads nodes all through (the wanderer's, the visitor's and the visited's positions, the body's and the rig's
  global transforms, the guide's pointing in villager_point.gd with its metas, `_head`'s scan of the people passing
  through villager_near.gd), plays the babble (Voice.chatter) and asks villager_fidgets.gd's wave, which draws from the
  global RNG. A job would need all of it snapshot on the main thread first, and villager.gd is at its 1414-line cap.
  The folk's poses (no such reads but the gaze and the feet's turn) are the ones moved.
- **The foes' rigs** (clip_rig.gd, beast_rig.gd, villager_boss_rig.gd, grunt_skin.gd: each interpolates its bones every
  frame between two ticks) are the next FrameJobs candidates for fights; not in the blame at these four calm views.
- **The wanderer's rig** (character_rig.gd `_apply_bones`): built as a job, put back (ride_sync_test reads the rider's
  pelvis bone at priority 100, against the horse of the same frame).
- **weather.gd** (0.07 mean), **light_director.gd** (0.066: a sliced sweep of every light, dictionary lookups a light),
  **fade_guard.gd** (0.051: 40 meshes re-checked a frame by design), **player.gd** (0.154: the controller) are over 0.05 and
  untouched here.
