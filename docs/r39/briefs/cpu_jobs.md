# r39 brief: the main thread's scripts on every core

Luke (22 Nov): "do we make use of all cpus" / "All gpu and cpu cores should be used". Godot runs GDScript and the scene tree on
one main thread. Two other agents are giving physics and the renderer their own threads. This lane takes the main thread's
own script work and spreads it over the 12 cores (8 performance, 4 efficiency) with WorkerThreadPool:
- the maths of a system runs as group tasks;
- its results are written to the scene tree on the main thread.

## The costs (`--blame` at r_spawn_north, 21 Nov, ms of script a frame)
- **motion_blur.gd** 0.45. ui/waypoint.gd 0.40. These first need a plain fix: neither should cost this much a frame.
- **mix_director.gd** 0.37, cue_router.gd 0.23, scape_music.gd 0.19: audio decisions.
- **villager.gd** x48 0.26, folk_actor.gd x34 0.25 (14 awake at Hearthward): routine, move, pose and blend maths
  (npc_life.gd Life: blend_from/blend_to/blend_step, Poses).
- **life_director.gd** 0.21 (the wildlife: hundreds of animals), ossuary.gd 0.23, oss_lift.gd 0.11, gloom_world.gd 0.14.
- **landmark_beacon.gd** x18 0.43 and unkindled_glow.gd x34 0.18: already moved to shaders on master, so check they are 0 now.
- Run `--blame` again first at r_spawn_west, r_orchard_save, t_reedholm and r_downs_w_n on current master: the code moved tonight.

## The job
1. Re-measure (`--blame` and the plain tour, vsync off, `--loading`) on current master.
2. Make every per-frame script that costs over ~0.05 ms either:
   - (a) cheaper: a plain fix, less often, or only on change;
   - (b) a shader on the GPU, for per-instance animation;
   - (c) a parallel job: a pure-data step on PackedArrays run by `WorkerThreadPool.add_group_task`, joined before its results
     are written on the main thread.
   No scene-tree access from a worker. Deterministic where tests expect it. No visible or behavioural change. Animation stays
   smooth (no stepping: Luke's rule).
3. Measure once at the end against master taken the same evening.

## Not yours
- **Physics threading** (agent in /Users/luke/UmbralReaches_phys): core/util/phys*.gd, the villagers' _follow / _walk_to /
  escort paths (core/story/escort.gd), and the zz tools' physics queries.
- **The render thread** (agent in /Users/luke/UmbralReaches_rthread): atmosphere.gd's post-build pass, mesh_chunks.gd, zone.gd,
  area_streamer.gd, perf_watch.gd, zz/perf_tour.gd's sampling, and core/vfx.
- In villager.gd keep to the step, pose and blend sections. The Living Night (core/world/night_life) is done; leave it unless a
  cost there is named by blame.

## Rules
- **Code graph first:** `tools/code_graph.py impact|who|signal|group|find` before every edit, move or delete.
  List the zz tests `impact` names.
- **Clone:** `/Users/luke/UmbralReaches_jobs`, branch `cpu-jobs`. Plain commits, never push.
  **Commits come only from Luke: never a Co-Authored-By line or any AI attribution.**
- **Order:** diagnose, then build EVERYTHING, then measure once. **No tests at all** (Luke: "test only at the end"): the lead
  runs the one suite. Parse-check with tools/parse_all.gd before windowed runs.
- **Godot runs:**
  - Go through /private/tmp/claude-501/-Users-luke-UmbralReaches/10dbc585-c502-4f27-b1e3-a047668e1104/scratchpad/camps_perf/gd.sh
    (the shared lock, watchdog, 20 MB cap), with 90 s between runs.
  - Pass `--always-on-top` on windowed runs. Never pkill. Never wait on `tail -F`.
- **Never:** dynamic resolution, rebaking main.tscn, cut content.
- **Measuring:** vsync off, `--loading`, never `--luke`.
- **Status:** never guess (no "likely"/"probably"): report what the logs and code show.
- **Live checklist:** docs/r39/cpu_jobs.md.
