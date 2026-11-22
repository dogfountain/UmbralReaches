# r39 the renderer on its own thread: live checklist

Brief: `docs/r39/briefs/render_thread.md`. Clone `/Users/luke/UmbralReaches_rthread`, branch `render-thread`.

## Diagnosis
- [x] How Godot 4.7.2 names a wait: `MAIN_THREAD_SYNC_CHECK` warns only once five frames running waited. The perf tour
      read `viewport_get_render_info` every frame, so in the A/B log every other wait printed too: that log is a census of
      every wait in the load and the first 12 views.
- [x] The load "regression" of the first A/B was the other way round: `rthread/base.log` (single) was the cold-cache run
      (land heights 6.7 s, nav 3.4 s rebuilt): Realm built 30.7 s, cover lifted at 47.4 s. `separate.log` built in 16.0 s
      and lifted at 30.5 s; the warm single run of that evening (`final_safe.log`) built in 16.6 s and lifted at 33.6 s.
- [x] The texture errors are Godot's own race (issue #122206, open in 4.7.2): the text server hands a font atlas's Image to
      the render thread's upload queue and keeps writing glyphs into the same Image; a write during the upload copies the
      buffer (copy-on-write), and the render thread sees it empty for that moment. The upload is dropped.

## Fixes
- [x] `core/util/render_read.gd` (`RenderRead`): reads on the render thread, answered a frame later; `Stats` for a
      viewport's counters; `drawn()` for screenshots.
- [x] perf tour: `_sample`, `_hitch_log`, the hitch line, the census read `RenderRead.Stats` (no wait a frame).
- [x] `atmosphere.gd` post-build pass: every MultiMesh box / buffer and every heavy mesh's LODs and arrays in one call.
- [x] `mesh_chunks.gd`: `split` and `split_multimesh` take what was read.
- [x] `multimesh_merge.gd`, `mesh_merge.gd` (prefetch), `static_draws.gd` (instance uniforms): one call each.
- [x] `area_streamer.gd`: the Ossuary's cell split reads on the render thread.
- [x] `perf_watch.gd`: the spike log and `--fps-log` read render times without waiting.
- [x] screenshots: `photo_mode.gd` and the zz shots await `RenderRead.drawn()`.
- [x] `ui/glyph_warm.gd` (`GlyphWarm`): every glyph in its size cache ahead of the text (off without the thread).
- [x] `project.godot`: `rendering/driver/threads/thread_model=2`.
- [x] Vfx bursts (the lead, on master before this branch); a bolt's trail and the cast burst through their instances.
- [x] `MeshMerge._object_vars` reads a script's own property list; StaticDraws skips a part freed while it waited.

## Measure (same build, 22 Nov evening, vsync off, `--loading`, home keep:rthread, the clone's warm cache)
Logs: `scratchpad/render_thread/ab_single2.log` (`--render-thread safe`) and `ab_separate2.log` (`--render-thread separate`);
the first pair (`ab_single.log`, `ab_separate.log`) was one GlyphWarm fix earlier (the single run then paid GlyphWarm's
1.1 s on its main thread).

| | single | separate |
| --- | --- | --- |
| Realm built | 16.1 s | 17.1 s (first pair: 18.3 / 15.9) |
| cover lifted (wall) | 30.1 s | 29.7 s (first pair: 33.5 / 28.8) |
| PERF load | 27.6 s | 27.2 s (first pair: 31.0 / 26.3) |
| first 12 views, mean fps | 145.4 | 173.7 (+19.5%) |
| all 48 views, mean fps | 150.6 | 168.4 (+11.9%); first pair 151.5 -> 168.2 |
| mean 1% low | 118.3 | 132.6 (first pair 120.0 -> 139.3) |
| path total fps | 155.6 | 146.1 (first pair 156.6 -> 173.3) |
| sync warnings | 0 | 7, all under the cover (camp dress, the map bake) |
| texture errors | 0 | 9, all under the cover (boot 1, warm 1, panel warm 7); 0 in play (first pair 15, 3 in play) |

The far-reaches views and the path were slower in the second separate run only: from the panel that opens by itself after
t_hearthward (every run) that run drew ~50 more canvas draws to the end and had one 148 ms frame at fr_greyfell; the first
separate run had neither (fr_* within -6%, path +10.7%). Not traced.

## Left
- Texture errors under the cover (9): a size's first draw before GlyphWarm knows it (the panel warm's gear and pack, the
  boot's first frame). GlyphWarm fills the size within 0.5 s, and the new glyphs should upload that atlas again (not
  checked on screen). Godot #122206 is the real fix (the text server should hand the render thread a copy).
- One-off waits in play (each costs that frame its overlap, no worse than single-threaded): a staged foe rising with
  particles (staging.gd `_extras`, and `e.visible` on any foe with a GPUParticles3D), the Rift Step's end showing the
  body (player_traversal.gd), the first spawn of each variant/elite material (ShaderMaterial.duplicate asks the shader's
  parameters), the first cast (the burst made visible once).
- Build-time reads under the cover (wayside_build, prop_models, reach_towns, deep_south_kit, oss_kit.append_mesh,
  upward_falls, final_seat, world_lanes, kit_batches, flora_emit, summit_dress, camp dress's part_format): each waits once;
  the build is no slower for them (the render thread idles then).
- The second separate run built the Realm 1.2 s slower than the first (17.1 s vs 15.9 s: 69 seeds sliced beside the build
  against 38 in one slice; not told apart from run-to-run spread). Its cover still lifted before the single run's.
