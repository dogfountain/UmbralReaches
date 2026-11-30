# fix2_s5_world_misc (sweep S5, 30 Nov)

Worktree /home/claude/wt_code. No Godot, no Blender, no commits. Every changed .gd checked with gdparse and by hand for
the typed-GDScript traps in the brief; tools/lint.sh run: nothing new from my files (its one rise, roam_events.gd, is not mine).
Shader includes read by eye (none changed).
One engine fact I checked before I relied on it: a visibility range is measured from the camera to the centre of the instance's
AABB (godot-docs tutorials/3d/visibility_ranges.rst: "center of the instance's AABB"). And PlaneMesh FACE_Y puts UV.y = 1 at
local +z (Godot 4.4 primitive_meshes.cpp, PlaneMesh::_create_mesh_array).

## Files

All 49 read in full, except core/util/mushroom_mesh.gd (lines 1-40, then deleted: nothing in any build calls it, see F12).
- core/anim/cloth_push.gdshaderinc, robe_sim.gdshaderinc (the wanderer's cloth: read, not changed: owner rule)
- core/debug/check.gd, main_harness.gd, render_census.gd
- core/enemy/grunt_pbr_body.gdshaderinc
- core/face/face_data.gd, face_director.gd, hand_rig.gd
- core/util/merge_replay.gd, merge_shader.gd, multimesh_merge.gd, mushroom_mesh.gd (partial, deleted), procmesh.gd
- core/weather/weather_mote.gdshaderinc
- core/world/chain_lift.gd, footing.gd, glimmers.gd, gothic.gd, land_as_built.gd, lit_glass.gd, lore_scrap.gd, mage_statue.gd,
  mesh_chunks.gd, particle_still.gd, pause_scope.gd, post_cache.gd, seat_props.gd, session_state.gd, static_draws.gd,
  stone_bodies.gd, stream_warm.gd, surface_detail.gd, weather_light.gd
- core/world/night_life/arena_light.gd, fire_bats.gd, fog_banks.gd, hit_reads.gd, kindling_surge.gd, night_fx.gd,
  telegraph_glow.gd, vfx_library.gd
- core/world/reactive/cloth_wind.gdshaderinc, footprints.gd, reactive_quality.gd, reactive_world.gd, ripples.gd,
  ripples.gdshaderinc, trample.gdshaderinc
Also read to check callers (not changed): night_registry.gd (put/keys), light_signatures.gd _discover, brazier.gd
interact/_set_lit, night_air.gd _read_light, gloom_world.gd _fog, footprint.gdshader, fight_bench.gd A/B, realm.gd
_STATIC_CACHES, world/main.gd _spawn_glimmers.

## Findings

Fixed: 19. Not fixed: 8.

F1 core/world/night_life/fire_bats.gd:28-30 [player-visible] DONE. The bats' 160 m range was a visibility range on the one
  MultiMesh whose custom AABB is the whole world (centre (0, 100, 0)); Godot measures that from the AABB's centre, so the bats
  showed only with the camera near the Realm's middle and never at most fires. Also: the first 20 lit fires found (registry
  order) took the slots for good, a fire that went out kept its bats, and the 4 s scan reset with `= 4.0`. Now each scan
  picks the 20 lit fires nearest the camera within 160 m and rewrites the instances only when that set changes (each fire's
  bats seeded by its row, so they keep their flight); visibility range removed; TickPhase.first/next.
F2 core/world/night_life/arena_light.gd:62,184-189 [player-visible] DONE. The night's fog colour and emission were read once at
  load and written back at the end of every boss fight: a Gloom fog colour (gloom_world.gd _fog) or a weather's emission set
  since was undone when the arena let go (gloom_world only rewrites on a level change, so it stayed wrong). `_apply` now
  adopts any value it did not write itself as the new base. Also `"radius" in _arena` on a freed arena (guarded) and the unused
  `_gone` var (removed).
F3 core/world/night_life/kindling_surge.gd:30-33 [player-visible] DONE. A kindled brazier's registry row stayed COLD until
  light_signatures' next look (every 6 s), so its far card "surged to twice its brightness" in the unkindled pale blue and
  decayed at the cold rate. The row is put as FIRE (the same key, place and gain light_signatures uses) at the kindling.
F4 core/world/reactive/footprints.gd:153 lay_ghost [player-visible] DONE. The ghost mist's prints used +fwd for the basis z where
  lay() uses -fwd (footprint.gdshader flips p.y: local -z is forward): every ghost print was heel first and mirrored (a left
  boot drawn as a right), walking against its own trail. Same basis as lay() now.
F5 core/world/static_draws.gd:892 _has_inst DONE. Instance uniforms were found only in the shader's own text, not in its
  includes (cloth_push, robe_sim and grunt_pbr_body declare theirs there): a still mesh wearing such a shader would be drawn
  without node with every instance uniform at its default. `_code_has_inst` follows `#include` (depth 4). No such mesh is
  converted today as far as I can see (those shaders are on characters); this closes the trap.
F6 core/world/static_draws.gd:881 `_inst_cache` DONE. Keyed by shader instance id and never cleared (StaticDraws.forget had no
  caller): a later night's shader can reuse an id and get the old answer. reset_night calls StaticDraws.forget().
F7 core/world/session_state.gd reset_night DONE. Lazily made engine objects kept in statics past the night (the class of leak
  realm.gd _STATIC_CACHES already handles for other files): Footing._cache (every seated prop's Mesh), LitGlass._mats,
  FogBanks._tex, VfxLibrary._col_tex, MergeShader._flat_cache (every Shader the merges read). Cleared in reset_night.
F8 core/util/merge_shader.gd:52 _flatten DONE. `#elif` pushed a second stack entry its `#endif` never popped (realm_ground's tier
  chain at :103-109 left one behind for the rest of the file). It continues its #if's entry now.
F9 core/util/merge_replay.gd:69 run DONE. A plan whose piece arrays lacked a key failed with a dictionary error after earlier
  sources had already been taken out of the tree. Every key is checked before anything changes; refused cleanly otherwise.
F10 core/world/night_life/telegraph_glow.gd:106 DONE. Idle between fights it set the tell light's energy and visibility every
  frame; returns at once when the light is already off.
F11 core/world/glimmers.gd:35-36 DONE. `SeatProps.seat(self)` and `WorldLanes.cull_scatter(self)` ran on the Glimmers node, which
  holds lights (and, shards on, one MeshInstance): both look only at MultiMeshes and "Hero*" meshes, so they did nothing but
  rebuild the lanes' site bounds. Removed. `set_process` off when no glimmer light was made (it looped an empty list every frame).
F12 core/world/seat_props.gd, core/util/mushroom_mesh.gd DONE. Dead code: `seat()` and everything under it (glow-cap, grass and
  pebble cells, the "Hero*" toadstools rebuilt by mushroom_mesh.gd, `pieces`, `_HeightField`, `_plant`, `_terrain`) was reached
  only from F11's call and matched nothing in any build (docs/r39/polish.md A6 says the same of the toadstool). seat_props.gd
  keeps what final_seat.gd and the ground probes use (island_of, _clone_mm, _commit, _stride, _xf_at, _put_xf): 393 -> 95
  lines. mushroom_mesh.gd and its .uid deleted (no other reference but docs).
F13 core/world/weather_light.gd:1-5 DONE. The header said the table ran only until WxState.light landed; night_air.gd runs
  `derive` every frame for the fog medium. Header corrected; a kind at weight 0 is skipped (identical result, most kinds are 0).
F14 core/world/chain_lift.gd:149 DONE. Two node lookups by name every physics tick; the chains are held. (ChainLift is not in
  the game any more: only zz/interp_audit_test builds one; world_r30/crypt_r34 tests check it is absent.)
F15 core/face/face_director.gd:43,55 DONE. Random first phase and `_acc = 0.0` reset broke the periodic-ticks rule:
  TickPhase.first / carry.
F16 core/world/mesh_chunks.gd:236 DONE (comment). Said a MultiMesh's visibility range is measured to the node origin; it is the
  AABB centre (docs). The split itself was right.
F17 core/world/night_life/fog_banks.gd:2,7 DONE (text). "Twelve" banks; N is 8.
F18 core/debug/render_census.gd:229 DONE (comment): "90-frame windows" are 60, and which window is "on" is now stated (the A/B
  sign convention matches fight_bench's CPU A/B; I checked, it was not swapped). core/debug/main_harness.gd:242 an orphan
  "Demo" section header with no code: removed.
F19 core/world/reactive/ripples.gd:31 DONE (comment). Said a running ring is never cut off; it is when every slot is live.
  footprints.gd puff(): kind 5 (snow) was missing from its doc line.

N1 core/face/* (face_director, face_data, hand_rig) NOT DONE: a dormant system. FaceRig.attach has no caller (also in the camera
  audit, 02), so no face or hand rig is ever made; only dialogue.gd's FaceBus.clear_talker runs. Wiring it needs face models
  with the ARKit blend shapes and finger bones (art) and Luke's decision. The code itself read sound (hand_rig's spring and
  undo logic, the director's K-nearest ranking).
N2 core/world/gothic.gd NOT DONE (header corrected only). Nothing calls Gothic.raise: the old stair's window rig is dead code, and
  ARCHITECTURE.md:15 still lists Gothic in main.gd's _ready. Deleting it is Luke's call (umbral-donts: "Gothic is lights only").
N3 core/world/glimmers.gd _light_existing_caps NOT DONE. Lights up to six "cap*"/"glowcap*"/"nightcap*" MultiMeshes with
  coloured glimmer lights; Luke said the world has no glowing mushrooms (16 Nov). I found no builder that names a MultiMesh so
  in the code, but could not prove none exists at runtime without a run. If none does it is a scan of every MultiMesh in the
  world for nothing; if one does it puts coloured lights on mushrooms. Needs a windowed run (count "glimmer" lights).
N4 core/world/post_cache.gd:97 _scan_models NOT DONE (unverified). The key lists .glb/.gltf files by name; in an exported pack the
  sources may be listed as ".glb.import" (or not at all), which would leave models out of the key there. The op-by-op mesh
  checks still guard a replay. I did not verify what DirAccess lists in a 4.7 export; needs an export run.
N5 core/world/mage_statue.gd:84 NOT DONE (small). The orb's light and bob run every frame all night for one statue at the
  summit; left (one node, a few writes).
N6 core/world/glimmers.gd:107 NOT DONE. The shards' merged mesh (shards are off) has a 28 m visibility range measured from the
  merged mesh's centre over a 60 x 110 m area, the same mistake as F1. Off in the live night; noted for whoever turns it on.
N7 core/util/procmesh.gd std_mat/glow_mat NOT DONE. A new material per call (38 call sites); glow_mat ignores alpha (callers set
  transparency themselves; checked gear_drop, spit_orb). Caching would change shared-material semantics for callers that
  then edit theirs: not safe in a sweep.
N8 core/anim/*.gdshaderinc NOT DONE by rule: the wanderer's cloth (never rewrite the wanderer). Read: the B-spline weights and
  derivatives are correct; nothing found that a player would see.

## Needs from others

- ARCHITECTURE.md:15: drop "Gothic" from `main.gd _ready`'s list (world/main.gd does not call Gothic.raise; core/world/gothic.gd is
  unwired, see N2). Owner: whoever keeps ARCHITECTURE.md.
- core/world/realm/realm.gd:116 `_STATIC_CACHES` lists "res://core/world/gothic.gd": ["_gobo"]: harmless, but if Luke deletes
  gothic.gd (N2) that line must go with it or release_caches loads a missing script (it skips null, so no crash).
- .cursor/skills/umbral-nights/SKILL.md and umbral-donts mention `glimmers._scatter_shards` (still there) and nothing about
  SeatProps.seat: no change needed. docs/THE_NIGHT.md:2898 and docs/world_aaa/blender_conversion.md:57,231,237 name
  mushroom_mesh.gd, now deleted: a docs owner may strike those mentions.
- core/world/roam/roam_events.gd: tools/lint.sh reports `calls 5 > baseline 4` in the worktree (not my file; someone in this
  round added a string `.call("...")`).

## Tests to run

session_state_test, static_draws_test, night_life_test, night_light_test, cover_test (footprints), interp_audit_test (ChainLift),
voice_test (face_director), camp_tables_test and fog_tier_test (merge_shader / merge_replay), placement_test and world_react_test
(seat_props, via final_seat), ripple_probe if it is run; then the full `tools/run_tests.sh` (session_state and glimmers reach
65+ tests through world/main.gd).

## What to look at in the game

- Bats: stand by any lit brazier away from the Realm's centre (Saltmarket, the Marches): four bats should circle above it; walk
  160 m away and they go to nearer fires. Before, they appeared only near world (0, 0).
- Kindle an unlit brazier and look at it from a far hill: the far card should flare warm orange, not pale blue, and settle in ~6 s.
- Fight a boss with the Gloom high (or in a fog-bank weather), then win: the fog's colour should return to the Gloom's/weather's,
  not to the clear night's.
- A ghost mist (cover_sim ghost trail) near the wanderer: the pale prints should point the way the trail walks, left and right
  boots alternating correctly.
