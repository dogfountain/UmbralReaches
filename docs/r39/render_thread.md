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
- [x] `ui/glyph_warm.gd` (`GlyphWarm`): every glyph in its size cache ahead of the text.
- [x] `project.godot`: `rendering/driver/threads/thread_model=2`.
- [x] Vfx bursts (the lead, on master before this branch).

## Measure (one A/B at the end, same build, same evening, vsync off, `--loading`)
- [ ] single (`--render-thread safe`) vs separate: load, cover lift, full tour.

## Left
- See the report in the commit log.
