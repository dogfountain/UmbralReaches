# r39 brief: use the other cores (physics thread, worker-thread script work)

Luke (21 Nov): "do we make use of all cpus, implement all of those". During a tour Godot uses about 1.5 of the Mac's 12 cores
(8 performance, 4 efficiency). At the heavy views one frame runs, in series on the main thread: scripts 2.0-2.7 ms, physics
1.4-1.6 ms, render CPU 2.1-2.7 ms. The GPU takes about 4.4 ms in parallel. At 120 Hz the budget is 8.3 ms. Every millisecond moved
off the main thread is a vsync made.

## The job

**1. Physics on its own thread** (`physics/3d/run_on_separate_thread = true`, Jolt).
- The game queries `direct_space_state` (intersect_ray, intersect_shape, intersect_point, cast_motion) from `_process`, from
  signals and deferred calls, and at build time. With physics on its own thread those queries are only safe inside
  `_physics_process`; elsewhere they error or block.
- Find every query site and make each one safe without changing what it answers:
  - move it into `_physics_process`, keeping its result for the frames between;
  - or route build-time and one-off queries through a small helper that is safe in either mode;
  - or anything else Godot documents as correct.
- Also cover move_and_slide, body transforms written from `_process`, area overlaps read from `_process`, and
  PhysicsServer3D calls from scripts.
- Measure what the switch buys (physics column, frame time) at the heavy views.

**2. Script work on worker threads.**
- Find the heaviest per-frame GDScript first: `--blame` at r_spawn_west, r_orchard_save, t_reedholm, r_downs_w_n.
- Where a hot loop is pure data (PackedArrays and math, no scene-tree or physics access), run it as a
  `WorkerThreadPool.add_group_task` across the cores and join it before its result is used.
  - Candidates: villager far steps, folk and pets, wildlife flocks and herds, the flora wind or culling loops, any
    per-instance MultiMesh math.
- Keep every scene-tree write on the main thread.
- No visible change, no change in behaviour, deterministic where the tests expect it.

**3. Anything else that keeps a core idle while the main thread waits.** Examples: resource loads on the main thread during
play, navigation map syncs, synchronous `ResourceLoader.load` at runtime. Each one either goes to a worker thread or is
done ahead.

## Not yours
- `core/world/night_life/` and the sky (the lead is on the Living Night).
- The separate render thread switch (the lead).
- Static nodes into RenderingServer instances, and draw merges (the "nodes" agent, in `/Users/luke/UmbralReaches_nodes`).
- If you must touch a file in their area, keep the change minimal and name it in your report.

## Rules
- **Code graph first:**
  - `tools/code_graph.py impact <file>` before every edit, and `who`, `signal`, `group`, `find` instead of guessing.
  - Grep only for what the graph does not index (property writes, `direct_space_state` call sites).
  - List the zz tests `impact` names in your report.
- **Clone:** work only in `/Users/luke/UmbralReaches_threads`, branch `cpu-threads`.
  - Plain commits, never push.
  - **Commits come only from Luke: never a Co-Authored-By line or any AI attribution.**
- **Order:** diagnose, then build EVERYTHING (no runs between fixes), then measure once at the end.
  - **No tests:** no `run_tests.sh`, no `--quick`. The lead runs the one suite.
  - Parse-check with `tools/parse_all.gd` before any windowed run.
- **Godot runs:**
  - Use `scratchpad/camps_perf/gd.sh`, which takes the Godot lock `/tmp/umbral_godot.lock`, adds a watchdog and caps the log at 20 MB.
  - Use the save copy in `scratchpad/camps_perf/saves_src`.
  - Pass `--always-on-top` on windowed runs. Never `pkill`; kill only your own PIDs.
  - Never wait on a `tail -F` or any never-ending process.
- **Measuring:**
  - Throughput: the plain perf tour (scripts, physics, render CPU, draws).
  - Smoothness: `--luke --loading` (vsync on, 144 cap, real loading screen).
  - The plain tour's vsync-off stalls are the machine, not the game.
  - Report against a run of master taken the same evening.
- **Never:** dynamic resolution, rebaking `main.tscn`, cut content, new shadowed lights.
- **Live checklist:** `docs/r39/cpu_threads.md` (diagnosis, every site changed, measurements, what's left).
