# r39 brief: the renderer on its own thread, adopted

Luke (22 Nov): "Why did you not finish multi cpu". The separate render thread is the biggest multi-core win measured: on
the first 12 views of the plain perf tour (vsync off, `--loading`, Living Night on) mean fps went 144.6 -> 169.7.
r_spawn_west went 112 -> 152, r_orchard_save 112 -> 141, r_downs_w_n 125 -> 158, and the 1% low 110 -> 124.
Run it with `godot --render-thread separate ...` (project setting `rendering/driver/threads/thread_model`). Godot prints it
as experimental. Logs: scratchpad/rthread/base.log and separate.log.

## What the A/B found
- **Load:** with the thread the Realm builds in 30.7 s instead of 16.0 s, and the loading cover lifts at 47.4 s instead of
  30.5 s. This must not regress.
- **Syncs Godot names** (a read from the main thread waits for the renderer: "causing RenderingServer synchronizations"):
  - `multimesh_get_aabb` x1149, `multimesh_instance_get_transform` x243, `multimesh_get_buffer` x30 and `mesh_get_surface` x172,
    all in core/world/atmosphere.gd `_realm_render_pass` / `_span_heavy`;
  - `mesh_get_surface` x62 in core/world/mesh_chunks.gd `split` / `_content_key`;
  - `particles_is_inactive` x343 from core/vfx/vfx.gd burst. The lead fixed this one on master: a pooled burst is shown
    through `RenderingServer.instance_set_visible`, because a GPUParticles3D made visible asks `particles_is_inactive`.
  - `viewport_get_render_info` / `viewport_get_measured_render_time_cpu` every frame, from zz/perf_tour.gd `_sample`
    (920-929). Its log hit 20 MB and its numbers are pessimistic.
- **23 x "ERROR: Condition p_image.is_null() || p_image->is_empty()"** in `_texture_2d_update`, with the thread only: one at
  boot (after FAR_PLUME) and the rest while ui/panel_warm.gd opens the character, loot, shop, dialogue and map panels.
  There's no GDScript backtrace, because the error is raised on the render thread. Suspects: viewports read back
  (ui/world_map.gd `_readback`, portraits, icon bakes), ImageTexture.update with an image fetched before its upload,
  core/npc/dwarf_look.gd get_image on imported textures.

## The job
1. **Load as fast as single-threaded or faster.** Find where the build waits on the render thread:
   - read-backs (merges, MeshMerge, GenCache, chunk splits, AABBs);
   - a full command queue;
   - frame syncs.
   Remove each: keep CPU-side copies where they're built, compute AABBs from source data, and batch.
2. **No sync in play:** a run with `--render-thread separate` logs no "causing RenderingServer synchronizations" outside the
   harness. Fix every game call site.
3. **No texture errors.** Find their source (`--verbose`, or bisect the panel warm) and fix it.
4. **The perf tour:** sample `viewport_get_render_info` / measured times once per window or through a path that does not sync
   every frame, so the numbers are true and the log stays small.
5. Set `rendering/driver/threads/thread_model` to separate in project.godot. Then check:
   - shader warm-up (pipeline_warm, the loading cover) still works;
   - screenshots (photo_mode, zz shots) still read back;
   - SubViewports (world map, portraits) still draw.
6. **Measure once at the end:** the plain perf tour (vsync off, `--loading`), single vs separate on the same build, the same
   evening. Report load times too.

## Not yours
- Physics threading (another agent, in /Users/luke/UmbralReaches_phys, branch physics-thread): core/util/phys*.gd,
  villager follow/escort, the realm build's Phys waits.
- If you must touch a file it may touch (realm.gd, villager.gd), keep the change minimal and name it.

## Rules
- **Code graph first:** `tools/code_graph.py impact|who|signal|group|find` before every edit, move or delete.
  List the zz tests `impact` names.
- **Clone:** `/Users/luke/UmbralReaches_rthread`, branch `render-thread`. Plain commits, never push.
  **Commits come only from Luke: never a Co-Authored-By line or any AI attribution.**
- **Order:** diagnose, then build everything, then measure once. **No tests** (no run_tests.sh): the lead runs the one suite.
  Parse-check with tools/parse_all.gd before windowed runs.
- **Godot runs:**
  - Go through /private/tmp/claude-501/-Users-luke-UmbralReaches/10dbc585-c502-4f27-b1e3-a047668e1104/scratchpad/camps_perf/gd.sh
    (the shared lock, watchdog, 20 MB cap), with 90 s between runs.
  - Pass `--always-on-top` on windowed runs. Never pkill. Never wait on `tail -F`.
- **Never:** dynamic resolution, rebaking main.tscn, cut content.
- **Measuring:** vsync off, `--loading`, never `--luke`.
- **Live checklist:** docs/r39/render_thread.md.
