# Sweep fixer S1: core/world/realm (part A), 31 files

Worked in /home/claude/wt_code only. No Godot, no Blender, no git writes. Every edited file passes gdparse; typed-GDScript
pitfalls (Variant into `:=`, `as` on non-objects, duplicate members/consts) checked by hand. `tools/lint.sh`: none of my files
over baseline (its only report is core/world/roam/roam_events.gd, not mine).

## Files

All read in full, every line:
cottage_hearth.gd (140), deep_south_kit.gd (149), dress_zones.gd (289), east_marches_boxes.gd (245, generated),
east_works_boxes.gd (65, generated), east_works_kit.gd (169), final_seat.gd (62), flora_cache.gd (123), flora_fight.gd (226),
flora_layers.gd (528), flora_looks_marches.gd (76), flora_old_undergrowth.gd (15), flora_signature.gd (47, now deleted),
found_blocks.gd (49), grid_mesh.gd (69), ground_detail.gd (397), ground_follow.gd (71), land_cache.gd (104),
landmark_beacon.gd (90), march_wall_parts.gd (152), market_props.gd (99), mill_wheel_spin.gd (12), oak_mound.gd (81),
oss_abbey_data.gd (11, generated), oss_ground_data.gd (9, generated), ossuary_ground.gd (676), path_index.gd (102),
placement_cache.gd (185), placement_log.gd (26), prop_models.gd (111), prop_weather.gd (61).
Checked against their sources where a number depended on it: tools/blender/props_w2/weirford_houses.py hearth(),
tools/blender/r37_east_works.py salt_shed(), tools/blender/oss_ground.py coffin stones, realm_pois_east_marches.gd _plinth(),
reach_towns.gd / reach_towns_plan.gd site names, flora_emit.gd chunk_of(), core/world/atmosphere.gd culling, vfx.gd emitter.

## Findings

Fixed (14):
1. flora_layers.gd:463 (`_clear_feet`): `clear_rects()` (ground_detail's bare earth under every outcrop, talus and stony bed) is
   documented "never trees or stones" but cleared every kind in the buffers, tall trees included (margin 1.5 m). The trees'
   RealmFlora.trees entries and their crowns in the canopy shells stayed: a canopy crown over no trunk beside an outcrop.
   Tall kinds (chunk tag > 0, flora_emit.chunk_of) are now skipped when `with_trees` is false. DONE
2. market_props.gd:78 (`_quad`): normal was (b - a) x (c - a). Godot's front face is clockwise, so that points away from the
   viewer: the trestle's cloth top had a downward normal and its front flap an inward one (the cloth material is double-sided, so
   the faces drew but lit as their undersides: dark cloth on every market table under the moon). Now (c - a) x (b - a). DONE
3. ossuary_ground.gd:432, 570: the coffin stones' and sorting slabs' collision was 0.75 m tall about the origin (top 0.375); the
   model's top is 0.26 (oss_ground.py: slab box centre -0.05, height 0.62). The wanderer stood a hand above the stone with the
   candles at her feet. Now COFFIN_BOX 0.69 tall at y -0.085 (top 0.26, foot -0.43, the plinth's). DONE
4. found_blocks.gd:173: blocks were turned by random quarter turns; the door steps' cells are 1.2 x 2.0, so a quarter-turned block
   laid 2.0 m across a 1.2 m cell (into the next step) and left gaps at the ends. Oblong cells turn by halves only. DONE
5. ground_detail.gd:348: RUIN_WORDS had "arm" (meant for r37w_arm), which matched Fallowmere's farmhouses
   (poi_town_fm_farmhouse_*): a ring of "fallen coping" stones round a lived-in farm. Now "_arm"; lived-in town sites
   (poi_town_*: Lastlight's wall and lamp towers too) and the working salt sheds (poi_shed_*) get no fallen stones. DONE
6. ground_detail.gd:204: the shrine offering ring spaced 4-7 stones at TAU/6: four or five made an open horseshoe, a seventh sat on
   the first. Spaced by the count now. DONE
7. cottage_hearth.gd:51-63: the coal bed (0.05 deep) sat under the house model's hearthstone (0.09 thick, runs 0.35 m into the
   firebox): its front half was buried, only a sliver glowed. Bed 0.14 deep now; the logs sit in it. DONE
8. cottage_hearth.gd:78: the "rising embers" had gravity -0.35 and fell back on the logs within ~0.2 m. +0.3 now, life 1.4. DONE
9. cottage_hearth.gd: every house fire made its own iron/wood/coal materials, log mesh and flame card and baked a 64x64 FastNoise
   image on the main thread; every lit room's lantern (Interiors.room_lights) made its own iron and glass. Shared now. DONE
10. mill_wheel_spin.gd: the wheel is turned from _process while the project runs physics interpolation: an interpolated node moved
    between ticks draws at the tick rate (a stepping wheel). Interpolation off for the turning nodes in _ready. DONE
11. flora_fight.gd:223: a second "off" (Events.respawned after boss_slain) called set_process(false) while the undergrowth's range
    easing (_rk) was mid-way and the warming collection unfinished: the woods stayed part-thinned until the next fight.
    set_process(true) there; _process stops itself when idle. DONE
12. flora_signature.gd: dead. Its only function was removed on 27 Nov (b219c6a); flora_palette.gd replaced it. Nothing loads it
    except flora_cache.gd READS (a salt). File and .uid deleted, READS entry removed. DONE
13. dress_zones.gd: wet_w() ran Pilot.xz() over its OLD table for each wet spot at every splat texel (worker threads); built once in
    _init_once now. `_stamp` recomputed nz as int(size / cell), which can round a row short: nz passed. Doc typo
    "RealmRealmMarch". DONE
14. east_works_kit.gd:124: a missing or part-less salt_stack.glb was looked up (and, if present but empty, loaded and instanced)
    again for every block stack. `_stack_tried` flag (reset in release()). DONE
Also: grid_mesh.gd indices(): a new six-int PackedInt32Array plus an append per cell (568 x 426 terrain cells, 348 x 276 ring)
-> sized once and filled; ossuary_ground.gd:636 ray mask `1` -> Layers.WORLD (same value, named); placement_cache.gd:148 the
comment said floats compare exactly, the code uses is_equal_approx: comment corrected.

Not fixed (8):
- flora_fight.gd: `_far` / `_shells` keep each range "as found" at collection; a far-tree distance setting changed between the
  collection and a fight's end is restored to the old value. NOT DONE (rare; a correct fix needs the job to know which items a
  cancelled thin already scaled; left rather than guess).
- east_works_boxes.gd SALT_SHED_BOXES: the plinth's top is 0.7 m at the cart door with no step (STEP_MAX 0.45): the shed can only
  be jumped into. Reads as a loading dock at cart height, which is right for a salt store, so left. Generated file: a step would
  go in tools/blender/r37_east_works.py (Blender) if Luke wants it walkable.
- prop_weather.gd bake(): rebuilding each surface with add_surface_from_arrays drops the imported mesh's LODs (ArrayMesh has no
  LOD getter in GDScript). Props that are not committed with `lods` draw full detail at range. NOT DONE (needs the import side:
  generate LODs after the bake, or weather in the shader). Not measured.
- ossuary_ground.gd _candle_light / CountLight are built by hand, not through Interiors.light / LightPolicy (no flicker, the default
  volumetric fog energy). Whether LightPolicy.apply_all reaches them after the build I did not trace far enough to say. NOT DONE.
- ground_detail.gd BURN_WORDS "pit" puts char and ash round the Ossuary quarry (oss_pit). May be intended (a charnel pit); Luke's
  call. NOT DONE.
- deep_south_kit.gd add(): a Node3D host per batched piece that holds only the collision body (extra node per piece). Harmless.
- march_wall_parts.gd town_stair: the solid steps top out at 7/8 of the wall walk (the landing). Documented as "a few big steps
  nobody can climb"; left.
- flora_layers.gd _put(): the cheap `tall` test runs after the transform and the clash checks; moving it changes the random
  stream and so every layer's layout. Left.

## Needs from others

- docs (owner of docs/): docs/r39/world_landmarks.md:59 and docs/world_aaa/spread_log.md:33 name `flora_signature.gd`, now
  deleted; the region flowers are flora_palette.gd (REGION table, line ~77). Replace the file name in both.
- Integrator: delete nothing else; the deletion is core/world/realm/flora_signature.gd and its .uid.

## Tests to run

Every edit invalidates the land cache (land_cache.gd hashes all of core/world/realm/), the flora cache (flora_layers,
ground_detail in READS) and the placement cache (code hash): the first run rebuilds them.
- flora_r34_test, wayside_test (flora_layers / flora_cache), placement_cache_test, placement_test
- world_poi_test, places_r34_test, realm_lore_test (ossuary_ground), static_draws_test, interp_audit_test, lamps_test
- zz/props_w2_shots.gd (cottage hearth, windowed), zz/realm_flora_check.gd (dress_zones), zz/density_map.gd / density_shots.gd
- the wider list `tools/code_graph.py impact core/world/realm/flora_layers.gd` prints (102 tests) on the full run.

## What to look at in the game

- A Weirford house with a lit window: the hearth's coals glow across the whole firebox, embers rise up the flue.
- Weirford's mill: the wheel turns smoothly, no stepping.
- Weirford square / Saltmarket yard trestle tables: the cloth is lit like the table, not dark.
- The Lamplighters' Spire footing, the three steps at its door: the blocks run along each step, no overhang into the next.
- The Lych Way coffin stones and the Sorting Ground slabs: stand on one; feet on the stone, among the candles.
- Woods with outcrops (Lanternwood, Southwood edges): no tree crown hanging over an outcrop with no trunk.
- Fallowmere's farmhouses: no ring of fallen stones round them. A shrine's offering ring closes.
- After a boss falls and you then die/respawn: the undergrowth comes back to full range.
