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
- [ ] diagnosis: r_orchard_save, t_reedholm, r_downs_w_n `--blame` and the plain tour from the master worktree (the
      first two had run in the clone while it was being edited: `base/mixed/`, not used)
- [x] built: FrameJobs (`core/util/frame_jobs.gd`) and its jobs (below)
- [x] built: the plain fixes (below)
- [ ] parse check (`tools/parse_all.gd`), `tools/lint.sh`, a headless import for the new script's uid
- [ ] measured once: master and this branch, the plain tour + `--loading`, vsync off; `--blame` at the four views
- [ ] tests: not run here (the lead runs the one suite)

## FrameJobs (`core/util/frame_jobs.gd`)

A system with a pure-data step this frame adds two callables: `calc` (maths on its own arrays: no node, no server, no
shared state) and `put` (its writes into the scene). Late in the frame (`process_priority` 900, after everything at the
default priority, before the motion blur's 1000) every calc of the frame runs as one `WorkerThreadPool.add_group_task`,
joined there, then every put runs in the order the jobs came, on the main thread, before the frame is drawn. A frame whose
jobs weigh under 8 (~30 us of maths: a rig's easing 1, the wanderer's bones 3, a person's pose 10) runs them on the main
thread (a group task's wake-up and join cost more). One per night, under the current scene (its meta), made on first use; until it has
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

## Diagnosis

(the four views' `--blame`, master: to fill)

## Measured

(to fill)
