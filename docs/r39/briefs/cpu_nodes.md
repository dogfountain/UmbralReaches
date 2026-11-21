# r39 brief: fewer live nodes, fewer draws (CPU)

Luke (21 Nov): "implement all of those", meaning the CPU levers. The night runs about 55,600 nodes. At the heavy views one
frame's main thread spends 2.1-2.7 ms on render CPU and 2.0-2.7 ms on scripts. Draws are 1,900-2,300 at r_spawn_west,
r_orchard_save, t_reedholm and r_downs_w_n. Every node in the tree costs transform propagation, visibility notifications and
renderer bookkeeping, even when it never moves. Every draw costs render CPU.

## The job

**1. Static geometry without nodes.**
- Props, kit pieces, MultiMesh batches, far cards, merged chunks and so on that never move after FinalSeat become bare
  RenderingServer instances (`instance_create2`, `instance_set_transform`, visibility range, `instance_geometry_*`), owned
  by one small holder node per area that frees them when its night is freed.
- `core/world/pipeline_warm.gd` already draws stand-ins this way; follow its pattern.
- Keep everything the nodes did:
  - occlusion and frustum culling;
  - visibility ranges and fade mode (FadeGuard);
  - cast shadow;
  - layers and material overrides;
  - the pipeline sweep's collection (it walks nodes: give it the RIDs);
  - GroundSeat and FinalSeat, then cull_scatter's `WorldLanes.own()`;
  - the placement cache;
  - the tests that count or find these nodes (update those tests, never weaken what they check).
- Collision stays as it is: only the visual nodes go.
- Measure the node count and render CPU before and after.

**2. The remaining draws.**
- `--census` and `--census-split` at the four views. Merge what is still one draw per piece:
  - per material, within a cell;
  - with visibility ranges;
  - LODs where the importer can make them.
- The camps, the abbey, the henge and the far fires were done today (docs/r39/perf_regression.md): start from there.

**3. Nodes that process for nothing.**
- `set_process(false)` / `PROCESS_MODE_DISABLED` on anything idle (far, asleep, finished).
- Timers and tweens that run with nothing to do.
- Any `_process` that only waits for a condition becomes a signal.

## Not yours
- `core/world/night_life/` and the sky (the lead).
- Physics-thread work and worker-thread script work (the "threads" agent, in `/Users/luke/UmbralReaches_threads`).
- If you must touch a file in their area, keep the change minimal and name it in your report.

## Rules
- **Code graph first:**
  - `tools/code_graph.py impact <file>` before every edit, and `who`, `signal`, `group`, `find` instead of guessing.
  - Grep only for what the graph does not index.
  - List the zz tests `impact` names in your report.
- **Clone:** work only in `/Users/luke/UmbralReaches_nodes`, branch `cpu-nodes`.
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
- **Measuring:** every perf run is vsync OFF, uncapped (the plain perf tour), with `--loading` so the real warm-up runs first. Never `--luke` (Luke, 21 Nov). Report against a run of master taken the same evening.
- **Never:** dynamic resolution, rebaking `main.tscn`, cut content or change the look, new shadowed lights.
- **Assets:** in-house only.
- **Live checklist:** `docs/r39/cpu_nodes.md`.
