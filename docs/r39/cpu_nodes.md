# r39 CPU: fewer live nodes, fewer draws (live checklist)

Brief: `docs/r39/briefs/cpu_nodes.md`. Branch `cpu-nodes` in `/Users/luke/UmbralReaches_nodes` (from master 22446bbb).
Scratch `<S>` = the session scratchpad `cpu_nodes/`: `run.sh` runs one windowed tour in the clone through
`camps_perf/gd.sh` (the machine lock, a watchdog, a 20 MB log cap, the copy of Luke's save), HOME `keep:nodes`;
`parse.sh` the parse check; `base/` the diagnosis logs.

Order (brief): diagnose (census, census-split, a node census at the four views), build everything with no runs between,
then measure once (the plain tour with `--loading`, vsync off, against master run the same evening). No tests here (the
lead runs the one suite).

## State

- [x] diagnosis: `--census --nodes` at r_spawn_west, r_orchard_save, t_reedholm, r_downs_w_n (`base/census.log`)
- [x] diagnosis: the census-split of the heavy parts (the perf-regression lane's of 21 Nov, the same code: my own run
      gave way to the lead's queued runs)
- [x] built: static geometry as bare RenderingServer instances (`core/world/static_draws.gd`, F1)
- [x] built: the remaining per-piece draws merged where nothing seen changes (F2, F3; the flora's are not: below)
- [x] built: nothing processes for nothing (F4-F6), and two costs the conversion brought (F7, F8)
- [x] parse check (1030 scripts, 0 bad), `tools/lint.sh` clean, a headless import for the new class and uids
- [x] the look: A/B frames at eight views, master and branch (`--shots=`)
- [x] measured once: master and this branch back to back, the plain tour + `--loading`, vsync off (`final/`)
- [x] the repeat of the four views on the final code (F7, F8 built after the measured run), both builds alternating
- [ ] tests: not run here (the lead runs the one suite); new `zz/static_draws_test` in the fast tier

## Diagnosis

### Nodes (`base/census.log`, `--nodes` at the first view: zz/node_census.gd)

50,572 nodes under the night at the first view (55,567 at the tour's end, after the path's spawns). By class: 13,619
MultiMeshInstance3D, 11,157 MeshInstance3D, 11,130 Node3D, 6,225 CollisionShape3D, 2,439 StaticBody3D, 1,127 Area3D,
1,045 AudioStreamPlayer3D, 713 OmniLight3D, 532 GPUParticles3D, 496 Skeleton3D.

"Still" geometry (a mesh or MultiMesh with no script on it or on any node above it inside its top-level part): 16,044
(4,262 meshes, 11,782 MultiMeshes). By part: RealmFlora 10,514 of its 13,847 nodes (the chunks' batches; 1,049 chunk
containers), RealmPois 2,324, RealmWayfinding 600 (the edge rocks), RealmLore 486, SiteDress 293, RealmRift 205,
Secrets 183, CampDress 168, SummitAltar 143, the wonders' parts ~600.

Processing (flags as set, the first census; `can_process` counted from the second): GPUParticles3D 532 and Skeleton3D
496 internal, then the foes' physics (husk 52, wretch 44, gaunt 36...), villager 46, ember_post 36, folk_actor 34,
unkindled_glow 34, landmark_beacon 18, magic_bolt 12.

### The set_process gotcha (the lead's note, 21 Nov)

A script with `_process` / `_physics_process` gets processing switched back on at NOTIFICATION_READY, so a
`set_process(false)` made before the node enters the tree is lost. Every `set_process(` / `set_physics_process(` call in
core, world, ui and autoload was mapped to its function: all are in `_ready` (after READY's switch: they hold), in
`_process` itself, or in functions called in play on nodes already in the tree (lamp `_set_lit` from `_ready`, horse
`mount`, courier `_lose`, grunt_skin `_park`, village `_park_step`, gear_doll `set_active`...). folk_actor.gd was the one
case (fixed on master by the lead); no other site.

### Draws (the perf-regression lane's census-split of 21 Nov, `perf_regression/base/census_split.log` and `census_deep.log`)

The flora is the largest group by far: 267 / 549 / 454 / 813 draws at r_spawn_west / r_orchard_save / r_downs_w_n /
t_reedholm (one draw per chunk, species and part: undergrowth 24 m chunks, trees 32 m, near and far halves). Then the
places: RealmPois/ReachTowns (134 at Reedholm, Lastlight 102 from the barrows), RealmLore/Hearthward 76, the towns and
Weirford 45-53, R37South/MarchWall 39-51, PilgrimsRoad 41-48, RealmWayfinding (the edge rocks) 35-57, Lamps 41-68,
Village 63-67, the camp kits ~20-27 each, the wonders' kits (WardensTower, TitanGate, ChainSpan...) 12-24 each.

## Fixes

- [x] **F1 static geometry without nodes** (`core/world/static_draws.gd`, run at the end of `Atmosphere.post_build`, after
      the merges): every mesh and MultiMesh with no script on it or above it inside its top-level part, held by no
      script (MeshMerge._drop_held, the SessionState statics), not animated, not hidden, in no group the game looks up,
      not a name the game finds in play, becomes a bare RenderingServer instance under a `StaticDraws` holder on the
      parent it had (so a tween, a lambda or a streamer that moves, hides or frees any node above it does the same to
      the instance); the flora's whole batch set goes under one holder on RealmFlora and its emptied chunk containers go
      too. Held means a script's variable or any loaded script's static variable (two levels deep), so a builder's list
      of the pieces it swaps in play keeps them nodes; the Secrets part (its sites move lids, gates, grates and plugs
      from lambdas and timers no variable shows) is left whole. A mesh whose only children are its collision
      bodies (the edge rocks, glTF -col pieces) has them hung beside it first (the collision is unchanged). Kept: the
      transform, layers, shadow, ranges and fade (FadeGuard's last word, applied before the copy), LOD bias, cull margin,
      custom box, transparency, sorting, the occlusion and GI flags, materials (override, overlay, per surface) and
      instance uniforms; the holder follows its parent's visibility and transform and frees its instances with itself.
      The pipeline sweep reads the holders' records (`pipeline_warm.gd _consider_draws`); the flora's detail level, the
      boss fights' thinning and the Warden's withering reach the batches as `StaticDraws.Draw` proxies; PauseScope
      counts a holder as scenery; the perf tour's census and `--attrib` see the proxies. Headless (the tests) nothing
      changes: post_build does nothing there. `--no-static-draws` turns it off (A/B). New test: `zz/static_draws_test`
      (fast tier).
- [x] **F2 more merge roots** (`atmosphere.gd merge_roots`): every top-level part that is a plain Node3D with no script
      (the wonders' kits, the deep halls, the caves, the docks, the towers, the ground marks...) is a merge root beside
      MERGE_ROOTS; the flora, the living (Wildlife, Village, Wayfarers, NightLife, Watches...), the camps' dress (baked
      already) and the player are not.
- [x] **F3 MultiMeshes merged by cell** (`core/util/multimesh_merge.gd`, after the mesh merge): batches of one mesh with
      the same material, shadow, layers, range, flags and format whose boxes' centres share a cell (the mesh merge's
      cell rules) become one batch, instances unchanged in place. Not for materials that would draw differently (a node
      position, an instance id, blending, instance uniforms).
- [x] **F4 still particles** (`core/world/particle_still.gd`): every looping GPU particle system in the scenery (no
      script, not a one-shot, under nothing that moves, not in a living part) ran an engine notification each frame and
      each physics tick only to hand the renderer its own velocity (zero: it never moves): switched off once the night
      is built. The renderer simulates and draws it as before; the engine's own `set_emitting(false)` does the same.
      (First built as a range sleep, `PROCESS_MODE_DISABLED` past each system's draw range: the check run showed 244
      systems still processing with it, most of them fires with no range; this covers them all and needs no tick.)
- [x] **F5 the ember posts** (`ember_post.gd`): the first minute's re-seats are one-shot engine timers every 2 s, not a
      `_process` each frame (36 posts for ~60 s after the build, into the first views).
- [x] **F6 the unkindled glints** (`unkindled_glow.gd`): past the glint's own draw range it naps like a hidden one
      (its flicker is not drawn there).

- [x] **F7 the fade guard's list** (`fade_guard.gd`): a freed mesh left its round-robin list by `remove_at`, a shift of
      the whole list (~25k) each; the post-build pass frees thousands, so the first seconds of play paid it 40 times a
      frame. Now swap-removed, and StaticDraws purges the list in one pass when it is done (`FadeGuard.purge`). Built after
      the measured run (it may be part of the first view's reading there): the repeat measures it.
- [x] **F8 the boss fights' warm collection** (`flora_fight.gd`): the woods' one holder draws ~10k batches; the warming's
      sliced walk took the holder in one step. Its Draws are now looked at 64 at a time in the same
      1.5 ms slices (one step would be one long frame).

## The check run (`check/branch_census.log`: `--census --nodes --merge-why` at the four views, this branch)

- The post-build pass: the mesh merge 4,597 -> 4,000 (as before), the new MultiMesh merge 1,028 -> 957 batches, then
  StaticDraws: 15,411 meshes and MultiMeshes drawn without their nodes under 468 holders, 400 emptied chunk containers
  and 84 hidden cut originals freed, 620 collision bodies hung beside their meshes (~4.3 s under the loading cover);
  left as nodes: 409 top-level parts held back (scripted or moving: the braziers, lamps, village, Ossuary, foes...),
  125 hidden, 8 held by scripts, 3 looked up by name. Particle still: 435 systems.
- Nodes at the first view: 50,572 -> 35,431 (-15,141, -30 %); MultiMeshInstance3D 13,619 -> 1,846, MeshInstance3D
  11,157 -> 7,372. At the tour's end: 36,776 (55,567 in the deployed run's, 52,218 in the diagnosis run's).
- Processing that can run: internal 374 -> 210 (GPUParticles3D 532 flagged, 244 live with the first range-sleep
  build, 0 still ones now), ember_post 36 -> 0, unkindled_glow 34 -> 4.
- Draws (census totals): 1631 -> 1616, 1602 -> 1597, 1667 -> 1660, 1706 -> 1699: the merges' new roots and the
  MultiMesh merge take 5-15 draws a view; the rest is the flora (242-745 rows a view) and the places' own (below).

## The look (`--shots=` at eight views, master's build and this branch, the frame at each window's end; looked at, then deleted)

r_spawn_west, r_orchard_save, t_reedholm, r_downs_w_n, r_thorn_deep, t_lastlight, r37_marches, fr_kings_barrows: the
same frames but for what moves (villagers, birds, moths, fireflies, the narration line). The flora's thinning and far
swaps, the places, the rocks, the wonders and the far land draw as before.

## Measurement (`final/`: master 22446bbb in a worktree beside the clone, then this branch, back to back, 01:13-01:26)

The plain tour, vsync off, uncapped, `--loading` (the real loading screen and its warm-up first), `--nodes`, the same
HOME and save copy; then master's census at the four views (the branch's is the check run, the same code).

| view | fps | 1% low | p99 ms | worst ms | scripts ms | physics ms | render-cpu ms | draws |
|---|---|---|---|---|---|---|---|---|
| r_spawn_west | 110.1 -> 103.8 | 68.5 -> 80.0 | 11.8 -> 12.3 | 18.8 -> 12.9 | 2.54 -> 2.65 | 1.68 -> 1.40 | 2.53 -> 2.70 | 2170 -> 2158 |
| r_orchard_save | 109.2 -> 107.1 | 72.7 -> 81.6 | 11.7 -> 11.7 | 16.6 -> 13.5 | 2.29 -> 2.31 | 1.60 -> 1.33 | 2.41 -> 2.47 | 1977 -> 1967 |
| t_reedholm | 118.6 -> 121.4 | 96.4 -> 74.9 | 10.2 -> 9.8 | 10.6 -> 25.9 | 1.99 -> 1.89 | 1.42 -> 1.11 | 2.54 -> 2.49 | 2025 -> 1942 |
| r_downs_w_n | 114.4 -> 117.5 | 76.9 -> 73.6 | 11.1 -> 11.0 | 17.9 -> 19.3 | 2.14 -> 1.96 | 1.44 -> 1.21 | 2.39 -> 2.28 | 1903 -> 1893 |
| all 48 views (mean) | 138.0 -> 141.4 | 94.2 -> 101.1 | 9.6 -> 9.2 | 15.9 -> 14.6 | 1.86 -> 1.77 | 1.38 -> 1.12 | 2.08 -> 2.02 | 1378 -> 1326 |
| the path | 141.2 -> 145.1 | 91.7 -> 95.7 | 10.0 -> 9.8 | 37.1 -> 22.6 | 1.89 -> 1.75 | 1.46 -> 1.18 | 1.99 -> 1.95 | 1014 -> 989 |

Nodes: 51,613 -> 36,071 at the start of play (-15,542, -30 %), 55,925 -> 40,232 at the tour's end. Live processing at
the start of play (the census's `can_process` count): GPUParticles3D 652 -> 218 (the rest are the loading screen's warm
set under the harness's own root, the village's and the living parts'), ember_post 36 -> 0, unkindled_glow 34 -> 4.
Census draws at the four views (master's census -> the check run): 1627 -> 1616, 1604 -> 1597, 1667 -> 1660,
1706 -> 1699; the merges took 3,742 -> 3,214 meshes on master and 4,597 -> 4,000 here (the new roots), and 1,028 ->
957 MultiMeshes. Memory: static 1591 -> 1602 MB, video 2283 -> 2252 MB at the end.

Read: over the 48 views and the path every column moves the right way: physics -0.26 ms (the particles' internal
physics ticks), scripts -0.09 to -0.14, render CPU -0.04 to -0.06, draws -25 to -52, fps +3.4 / +3.9, 1% low +6.9 /
+4.0, the path's worst frame 37 -> 23 ms. The first view after the load (r_spawn_west) reads the other way on scripts
and render CPU (+0.11, +0.17) with a better 1% low; the run-to-run spread of a first view is that size (perf regression
lane: the same code moves 0.3 ms there). t_reedholm's window caught one 25.9 ms frame (its 1% low): see the repeat.

### The repeat (`final/*_four*.log`, 02:31-02:41: master, branch, master, branch; `--loading --points-only --seconds=8
--hitches=20` at the four views, 90 s between runs; the final code, F7 and F8 in)

| view (mean of two runs each) | fps | 1% low | p99 ms | worst ms | scripts ms | physics ms | render-cpu ms | draws |
|---|---|---|---|---|---|---|---|---|
| r_spawn_west | 103.5 -> 106.3 | 78.3 -> 80.4 | 12.1 -> 12.1 | 15.0 -> 13.9 | 2.71 -> 2.62 | 1.65 -> 1.44 | 2.71 -> 2.64 | 2175 -> 2164 |
| r_orchard_save | 112.0 -> 113.7 | 80.4 -> 82.8 | 12.0 -> 11.3 | 13.8 -> 14.1 | 2.18 -> 2.08 | 1.52 -> 1.23 | 2.31 -> 2.25 | 1970 -> 1968 |
| t_reedholm | 130.1 -> 130.2 | 103.2 -> 103.7 | 9.4 -> 9.4 | 10.1 -> 10.2 | 1.92 -> 1.86 | 1.36 -> 1.12 | 2.12 -> 2.11 | 2015 -> 2007 |
| r_downs_w_n | 132.4 -> 131.8 | 92.5 -> 105.3 | 9.4 -> 9.4 | 24.9 -> 9.9 | 1.75 -> 1.69 | 1.32 -> 1.04 | 2.02 -> 2.02 | 1901 -> 1895 |

At every view: scripts -0.06 to -0.10 ms, physics -0.21 to -0.29 ms, render CPU 0 to -0.07 ms, draws -2 to -11. Master's
own two first views read 2.53 and 2.69 ms of render CPU (the measured tour, the repeat): the measured tour's +0.17 at
r_spawn_west was the spread of a first view. No frame over 20 ms in either branch run (one master run caught a 39.8 ms
frame at r_downs_w_n); t_reedholm's 25.9 ms frame in the measured tour did not come back. The fade guard's purge took
20,191 freed meshes off its list at once.

## Not done, and why

- **The flora's draws** (267-813 at the four views, the largest group): each undergrowth batch thins plant by plant from
  its chunk's origin (realm_foliage.gdshader `NODE_POSITION_WORLD`), each tree batch swaps and fades from its chunk's
  origin by the engine's range. Merging chunks moves every one of those edges: a visible change. The no-change way is
  each instance carrying its chunk's origin in custom data and the shader reading it, with the merged batch's range
  pushed out by its pieces' offsets; that is a new instance format for every flora material (pipelines compiled again
  at first sight: the stutter Luke ranks first), the clearing and withering editors' strides, and the flora cache's
  buffers. Left for a lane of its own, with the pipeline sweep warming the new format.
- **Scripted parts** (Zone's braziers, the lamps, the village, the Ossuary's area, the gathering spots, the henge):
  their meshes stand under scripts that can hide, move or find their pieces by path; the held-variable scan does not
  see a `get_node("Bowl")`. Not converted (7,372 meshes and 1,846 MultiMeshes remain nodes, most of them there); a
  script-by-script review could add them (lamp.gd holds its body and glow containers, so its pieces would need it to
  stop holding them).
- **The Secrets part** (183 still meshes): its sites move lids, gates, grates, plugs and walks from lambdas and timers
  that capture the pieces; no variable shows them, so the part is left whole (SKIP_PARTS), and out of the MultiMesh merge.
- **The places' own draws** (ReachTowns 135 at Reedholm, Weirford 50, the March Wall 42-53, Hearthward 47-68...): the
  merge rules (material, range, cell, 3,000 triangles) already bake what draws the same; the rest differ by material,
  range or LOD, or are lamps and fires under scripts. The new roots and the MultiMesh merge took 5-15 draws a view.
- **Skeleton3D's internal processing** (113-115 live): the characters near (villagers, foes, horses); a skeleton applies
  its pose there.
- **Diagnostics that walk nodes**: `--casters`, `--why-under`, PerfWatch's draw list and core/debug/render_census list
  nodes only; run them with `--no-static-draws` to see the converted pieces as nodes (the census, `--census-split` and
  `--attrib` see the Draws).
- **Headless**: the conversion, the merges and the still particles run only windowed (post_build does nothing headless,
  as before), so the suite sees the built tree it always saw; `zz/static_draws_test` drives the conversion headless.
