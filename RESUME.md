# Resume (Luke away on holiday, 27 Nov 2026)

Hand this file to a fresh Claude Code session opened in `~/Developer/UmbralReaches`. Read `AGENTS.md` first (every house rule;
commits only under Luke's identity, never a `Co-Authored-By` or "Generated with" line; use `tools/code_graph.py` before edits).

## Where things stand

- **We work on the Godot game now** (Luke, 27 Nov), not the Unity port. The Unity port is frozen: everything merged into
  `main` of `dogfountain/UmbralReachesUnity` (head `73cec59`, the only branch; unfinished work-in-progress included, not
  rebuilt or tested after that last merge). Its local checkout is `~/Developer/UmbralReachesUnity` on `main`.
- **Godot `master`** is at `e5c7a691` plus this commit (this file, the model check tools and report, three `.uid` files).
- **Blender 4.5.17 LTS** is installed at `/Applications/Blender.app` (official, notarised; the pipeline needs 4.4+).
- `/Applications/Umbral Reaches.app` (this game's export) has the **Metal Performance HUD** on (`MTL_HUD_ENABLED=1` in its
  Info.plist `LSEnvironment`, re-signed ad hoc). The original Info.plist is at `~/Developer/.umbral-godot-Info.plist.bak`.
  A fresh export into /Applications drops it; add it back the same way.

## Luke's open problems (to fix next)

1. **Shadows under trees glitch.** Next to a tree it is light; under it, unnaturally dark; deeper in the forest there is no fade,
   just a switch to darkness.
2. **Transparent holes in most models**, e.g. the Bone Abbot boss area (the Ossuary: rect (-107, 206, 114, 43) and its blobs,
   `core/world/realm/realm_layout.gd`, `ossuary_ground.gd`, `world/areas/ossuary`) and the landmarks across the world.
3. **Hitches for about 30 s after the loading screen**, although the pipeline warm-up (`core/world/pipeline_warm.gd`,
   `stream_warm.gd`, `ui/loading_screen.gd`) runs behind the cover.

## What was found so far (nothing fixed yet; no code changed)

- **Model check** (`docs/model_check_2026-11-27.md`, rerunnable with `tools/blender/check_models.py` + `glb_materials.py`): the
  GLBs are sound as files (no inside-out meshes, no mirrored nodes). 439 of 453 are built from **open, double-sided pieces**
  (974 of the 1,122 materials are `doubleSided`). So if anything in the game draws them single-sided (back-face culling), every
  open piece shows as a hole from behind: the likeliest mechanism for problem 2. Small real defects to fix in the Blender
  sources: flipped faces in 16 files (r37e_spire, the Weirford buildings, lamps, wonder_hollow_king, wonder_cave_0, gothic_bay,
  the old wanderer_gen_parts) and zero-area faces in 32.
- Ruled out so far for the holes: `core/util/mesh_merge.gd` flips winding for mirrored transforms (~line 434); the weather cover
  (`core/weather/cover_materials.gd`) copies each material's own cull mode. Still to check: `core/world/atmosphere.gd`
  `_cull_geometry` (sets `VISIBILITY_RANGE_FADE_SELF`, which dithers inside its fade band), any material replacement that loses
  `cull_disabled` (props_w2 / r37 dressing, `merge_replay.gd` cached merges, LOD generation collapsing thin walls, occlusion).
  A still of the Abbot's hall showed the pillars hollow/see-through: `godot --path . res://zz/free_shots.tscn -- --out=DIR
  --stand=oss_hall:-80:230:2:20:4:90` (the Lantern of the Dead looked solid from outside: `--stand=oss_lantern:-90:201.5:3:14:4:200`).
- Shadows: the moon/light setup is in `core/world/light_policy.gd`, `lighting_quality.gd`, `light_director.gd`, `night_air.gd`
  (canopy haze, forest weight eased at 0.35/s), `atmosphere.gd`. Not diagnosed yet. A forest walk needs a spot really under
  trees (my first stills near fr_southwood (157.5, 282) landed on open ground).
- Hitches: `core/debug/perf_watch.gd` has `--hitch-log` (each frame over 18 ms, split into physics / idle scripts / pre-draw /
  draw). Not measured yet.

## Found on 27 Nov, second session (read from the code; NOT yet seen in the running game)

- **Problem 2, the holes: a cause is in the code, and a fix is written but unseen.** The game throws away the models' own glTF
  materials and redraws their geometry with its own tiling materials, and those cull back faces: `WestKit.mat()` (and `prop_mat`,
  `lit_mat`, which copy it; `StoneProps.mat` and `PropModels.commit` draw with them), `OssKit.commit()` for the modelled parts
  `append_mesh()` puts in a kit surface (the masonry modules of `ossuary_kit.glb`: the Abbot's hall), and
  `w2_surface.gdshader` / `w2_glow.gdshader` (`cull_back`). All 538 materials in `art/models/props`, `props_w2`, `r37*.glb` and
  `ossuary_kit.glb` say `doubleSided`. The fix draws them two-sided: `WestKit.OPEN_CULL`, `OssKit.open_mat()` for the `#m`
  surfaces only (the kit's own closed boxes keep their material), `cull_disabled` in the two shaders.
  Still to do on the Mac: the same two stills as above (`oss_hall`, `oss_lantern`) before and after; a landmark outside; the frame
  cost (two-sided draws shade more: `perf_tour --attrib`, and the macOS build has no depth pre-pass); `tools/run_tests.sh`.
  Only the parser has seen the two scripts and Godot has loaded the two shaders; nothing was run in a built world.
- **Problem 3, the hitches: two places to measure first** (`--hitch-log`). (1) `ui/loading_screen.gd` "steady" lifts the cover after
  12 s whatever is still running, so its `_phase_t < 25.0` wait for `post_done` can never be reached; the phases before it are
  capped at 8 s and 20 s the same way. (2) `RealmStream.start_pumping()` begins building the far wayside on the main thread the
  moment the cover lifts (1.2 ms a tick; a step cannot be cut short; `STREAM drained` prints its worst step and its overruns).
  Nothing changed here: the caps are deliberate and need the hitch log before they move.
- **Problem 1, the shadows: not diagnosed.** What the code sets: the moon's shadow reaches 22 / 28 / 44 m by quality and fades over
  its last fifth (`LightPolicy.MOON_FAR`, `fade_start` 0.8), at opacity 0.97 with SSAO off and ambient near 0.125, on a 1024 map
  at the lowest filter with split blending off; the forest's darkness is a separate haze that follows the tree count
  (`night_air.gd`, eased at 0.35/s). A walk into a wood with `--moon-far=120` would show whether the "switch" is the shadow's reach.
- **Also changed, from reading the code (tests not yet run on them):** `Travel.go` clears the light zones after the new night takes
  over, not before the load (a failed load left the old night with no safe light); `use_slot` resets `_wrote_ok` (a slot's `.bak`
  is its own); the cinematics' focus pull is per second, not per frame; the loading cover holds to 25 s while the post-build pass
  or the lava's map is still at work (12 s before, busy or not); twelve functions nothing called are gone (239 lines; a sweep of
  every shipping script found no unreferenced script except `core/face/face_rig.gd`, which is waiting for its models).
- **CI has run no test since 25 Nov**: the import step alone passes the job's 15 minutes (runs cancelled). `.github/workflows/tests.yml`
  now caches the LFS objects and `.godot` and allows 60 minutes; not yet run on GitHub.
- **Test time**: picking tests by `tools/code_graph.py impact` does not help (a UI leaf reaches 83 of 95 tests, because 65 tests each
  boot the whole night). The time is in those 65 boots; one process that boots the night once and runs them in turn is the fix.

## How to continue

Run the diagnosis again: one investigator per problem, each reproducing it in the real game (windowed, `HOME=$(mktemp -d)`,
a timeout, one Godot instance each), then a skeptic who tries to refute the cause, before any fix. Look at every still yourself.
Then fix, check in the game with stills and the hitch log, run `tools/run_tests.sh --quick` (and the full `tools/run_tests.sh`
before merging), commit and push.

## Standing rules from Luke (this session)

- **Keep at least 10 GB of RAM available** at all times; watch it during heavy runs (Godot, Blender, several agents).
- At most 3 agents at once; Sonnet by default; Opus has done badly on animation.
- Before describing any behaviour Luke asks for, find it in this game first; port or fix what is there, don't invent.
- "Show me the game" means stills from the real running game, not an editor shortcut.
- Commit and push every finished piece; keep the Mac clean (no stray builds, captures or caches outside ignored folders).
