# Model audit, 1 Dec 2026

Luke: "the ship model is broken" (the Salt Ship in the Drowned Nave's reach: see-through, faceted planking and a flat glowing
rectangle on the deck), then "inspect every single model's parts". Every GLB under `art/models` (556) was measured and drawn,
the cause was fixed in the export pipeline, the damaged files were rebuilt, and every file was measured and drawn again.
No game test was run (Luke's rule); Blender 4.5.17 headless only.

## How

`tools/blender/model_audit.py` (one GLB per Blender process). Per mesh part: triangles; open and non-manifold edges; winding
seams; inverted faces (a closed piece pointing into its own volume, or faces against its consistent winding); degenerate and
sliver triangles (longest edge^2 / 2 area > 20); floating islands (a small piece nothing else comes within 2 cm of); the ray
scan (14 directions, 96 x 96 rays each, hole_scan.py's rules: the first hit a face seen from behind; cards, cloth and flames are
two-sided and not counted); COLOR_0 / COLOR_1 read from the glTF (the game reads COLOR_0); UVs, materials; parts far outside
the model's core. Sheets: `shots/model_audit/<name>.png` (after), `shots/model_audit/before/` (before): front, back, left /
right, top, 3/4 below; back faces magenta, open edges yellow. Numbers: the `.json` beside each sheet.

Verdicts (a file can carry several): **INVERTED** (inverted faces >= 8 and >= 0.3 % of its triangles), **CUT-DAMAGED** (meshes
under their pre-cut count in `reduce_baseline.json` by > 1.3x with slivers >= 4 % or back faces >= 1.5 %), **WHITE** (a flat
white COLOR_0 beside a real COLOR_1), **OPEN** (>= 1.5 % of rays see a back face), **FLOATING** (a detached small piece),
**CLEAN**. Slivers alone are not a fault: authored bevel strips are long and thin (the restored tavern-class files read 30 %+).

| Verdict | Before (any) | After (any) | Before (worst) | After (worst) |
|---|---|---|---|---|
| INVERTED | 28 | 6 | 28 | 6 |
| CUT-DAMAGED | 251 | 44 | 238 | 43 |
| WHITE | 14 | 3 | 2 | 0 |
| OPEN | 217 | 57 | 15 | 25 |
| FLOATING | 216 | 80 | 58 | 51 |
| CLEAN | 215 | 431 | 215 | 431 |

## The cause, fixed at the root

- **The export hook's cut** (`reduce_lib.install_export_hook`, run by `tools/blender/run.sh`): static models (hard surface,
  architecture, props) are now exported **as authored**; only skinned bodies are still cut (UMBRAL_REDUCE). `_LOD1/_LOD2` and
  `__far` meshes carry distance. `reduce_glb.py` refuses static files.
- **The colour slot** (W53 again: 14 files): the hook's `reduce_lib.fix_colour_slots` makes the built colour layer active AND
  the render colour before every export, so COLOR_0 is the tone (checked: the rebuilt lamps carry one COLOR_0, the tone).

## Repairs

- **Un-cut, 243 files** (`tools/blender/uncut_glb.py`, new): each mesh still under its pre-cut count gets its authored
  geometry from the newest git version that had it (the build script's own output before the hook cut it), spliced into the
  current file (`glb_splice.py`: nodes, materials, colliders, extras untouched; primitives now paired by order when a later
  dedupe renamed materials). Sculpted rock is left cut (mossy_platform's 112 boulders would be 880k triangles whole).
- **Colour slot, 11 files**: COLOR_0 and COLOR_1 swapped where COLOR_0 was flat white (uncut_glb.py's second pass).
- **Winding, 82 files** (`tools/blender/fix_faces.py`, extended): seams welded before judging, closed pieces built inside out
  turned right side out; `--outside` (static only) turns open pieces, and single faces, that the 14 directions only see from
  behind. Reverted on 6 files where it made things worse (sky_chain_anchor's cliff backdrop, the four titan_warden halves,
  camp_rack).
- **Rebuilt from source**: the six lamps (`props_lamps.py`: whole, COLOR_0 right; the free-standing niche's open back closed
  in the script) and `way_lanterns.glb` (`props_w2/way_lanterns.py`).
- **The Salt Ship** (`props_w2/salt_ship.glb`): the hull's timber back from 10,248 to 29,272 triangles (the cut had turned the
  plank boxes into open strips: 12,196 open edges -> 0), the salt drifts and iron likewise; back-face rays 7.8 % -> 0.04 %.
  The flat glowing rectangle is not in the model's damage: the stern windows (`ShipWin__w2e_window`, three 1.4 x 1.1 m glow
  slabs) were never cut and sit in their frames on the sheet; the other candidate is the game's fire card at the sternpost
  (`salt_ship.gd` `k.fire`), to be seen in game.

## What is left, and why

- **Exceptions**: interiors seen from inside (wonder_cave_0-6, ossuary_pit_hall: their shells face in by design); skinned
  bodies (grunts, bosses, horses, aaa/*) keep the cut by policy; other agents' files (flora, life, star_crater_*, dwarves,
  ossuary_bones, the Wardens' keeps); the wanderer and shade (never rewritten); gothic_bay (rejected, unplaced); sculpted rock
  (mossy_platform, summit_pillar, rock_a/b).
- **Still part-cut** (meshes whose primitive count changed since, so neither splice pairing applies): reach_towns (16 meshes),
  r37_south_wall (9), r37e_hamlet (3), r37e_cells (2), oss_abbey (2). Their scripts (`reach_towns.py`, `r37_south.py`,
  `r37_east.py`) also rewrite game box tables (`*_boxes.gd`), so they were not rerun here.
- **Authored open geometry** (back faces 2-25 %, from the build scripts): lore tablets (a wrongly wound cap on the back),
  vista_southwood, vista_bell_far, vista_caps, rift_way, sky_chain_anchor's backdrop, hidden_clue_blaze's flag (cloth, drawn
  two-sided), cart beds seen from below. Every material in the game is drawn two-sided (`OPEN_CULL`, `w2_surface`), so these
  draw, shaded from behind; they need their scripts fixed.

## Every GLB, worst first (after; back-face % with before in brackets)

| # | GLB | Tris (near) | Back-face % | Inverted | Slivers % | Open edges | Floating | Cut x | Verdict before | Verdict after | Fix | Source | Placed by |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `wonder_cave_0.glb` | 1399 | 99.8 (99.8) | 0 | 3.9 | 228 | 4 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 2 | `wonder_cave_5.glb` | 1398 | 99.5 (99.5) | 0 | 2.2 | 221 | 5 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 3 | `wonder_cave_2.glb` | 1399 | 99.9 (99.9) | 0 | 2.7 | 220 | 4 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 4 | `wonder_cave_1.glb` | 1399 | 99.9 (99.9) | 0 | 1.9 | 218 | 4 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 5 | `wonder_cave_3.glb` | 1399 | 99.9 (99.9) | 0 | 2.6 | 247 | 3 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 6 | `wonder_cave_4.glb` | 1399 | 99.8 (99.8) | 0 | 2.2 | 222 | 3 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 7 | `wonder_cave_6.glb` | 1399 | 99.8 (99.8) | 0 | 1.9 | 199 | 3 | 10.0 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION interior cave (seen from inside; organic rock, cut kept) | `wonder_caves.py` | - |
| 8 | `ossuary_pit_hall.glb` | 67649 | 62.3 (65.7) | 1272 | 12.3 | 24633 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | INVERTED | un-cut (authored geometry back); EXCEPTION interior hall: inward shells by design | `ossuary_pit_hall.py` | `oss_hall.gd` |
| 9 | `aaa/husk.glb` | 2987 | 1.9 (1.9) | 288 | 12.5 | 295 | 0 | 6.4 | INVERTED/CUT-DAMAGED | INVERTED/CUT-DAMAGED | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `biped_flesh.py`, `grunt_build.py` | `family_voices.gd`, `boot_diag.gd` |
| 10 | `wonders/sky_chain_anchor.glb` | 74262 | 25.6 (27.9) | 0 | 4.1 | 1962 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend; face-out mend REVERTED (made it worse) | `reduce_lib.py`, `wonder_sky_chain.py` | `sky_chain.gd` |
| 11 | `props/hidden_clue_blaze.glb` | 160 | 22.9 (23.3) | 0 | 7.5 | 50 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | `easy/hidden_clues.py` | `hidden_finds.gd` |
| 12 | `gothic_bay.glb` | 11753 | 6.7 (6.7) | 0 | 5.0 | 16531 | 17 | 7.9 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION rejected asset, not placed | `gothic_bay.py` | - |
| 13 | `wonders/star_crater_heart.glb` | 376 | 7.4 (7.4) | 0 | 0.0 | 364 | 0 | 2.1 | WHITE/CUT-DAMAGED/OPEN | WHITE/CUT-DAMAGED/OPEN | EXCEPTION another agent (Star Crater glass) | `wonder_star_crater.py` | `star_crater.gd` |
| 14 | `wonders/star_crater_shards.glb` | 2076 | 1.8 (1.8) | 0 | 0.0 | 1634 | 8 | 7.9 | WHITE/CUT-DAMAGED/OPEN/FLOATING | WHITE/CUT-DAMAGED/OPEN/FLOATING | EXCEPTION another agent (Star Crater glass) | `wonder_star_crater.py` | `weather_litter.gd`, `star_crater.gd` |
| 15 | `rock_a.glb` | 40 | 11.0 (11.0) | 0 | 5.0 | 44 | 1 | 7.1 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding + face-out mend; EXCEPTION sculpted rock keeps the cut (880k whole on mossy_platform) | `props_stones.py` | `weather_litter.gd` |
| 16 | `rock_b.glb` | 40 | 10.2 (10.2) | 0 | 7.5 | 50 | 0 | 7.1 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding + face-out mend; EXCEPTION sculpted rock keeps the cut (880k whole on mossy_platform) | `props_stones.py` | `mesh_merge.gd`, `weather_litter.gd` |
| 17 | `wonders/star_crater_ridge.glb` | 1180 | 4.6 (4.6) | 0 | 0.0 | 1594 | 2 | 4.6 | WHITE/CUT-DAMAGED/OPEN/FLOATING | WHITE/CUT-DAMAGED/OPEN/FLOATING | EXCEPTION another agent (Star Crater glass) | `wonder_star_crater.py` | `star_crater.gd` |
| 18 | `rift_way.glb` | 94779 | 11.8 (16.0) | 0 | 3.3 | 31173 | 12 | 1.3 | CUT-DAMAGED/OPEN/FLOATING | OPEN/FLOATING | un-cut (authored geometry back); winding + face-out mend | `rift_kit.py` | `quest_chains_story.gd`, `crossing.gd` |
| 19 | `bosses/vb_thornwarden.glb` | 19952 | 3.7 (6.7) | 0 | 0.4 | 13330 | 12 | 2.9 | INVERTED/CUT-DAMAGED/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `aaa_bosses/thornwarden.py`, `vb_thornwarden.py` | `boss_kit.gd`, `thornwarden.gd` |
| 20 | `props/camp_rack.glb` | 309 | 9.9 (9.9) | 0 | 25.9 | 3 | 0 | 1.0 | OPEN | OPEN | winding + face-out mend; face-out mend REVERTED (made it worse) | `props_camp.py` | `room_props.gd`, `camp_dress.gd` |
| 21 | `reach_towns.glb` | 30083 | 1.3 (1.3) | 0 | 4.6 | 8108 | 10 | 1.7 | WHITE/FLOATING | CUT-DAMAGED/FLOATING | un-cut (authored geometry back); colour slot swapped | `reach_town_lib.py`, `reach_towns.py` | `cine_lib_story.gd`, `cine_triggers.gd` |
| 22 | `flora/ground_lily.glb` | 368 | 0.7 (0.7) | 161 | 0.0 | 56 | 0 | 0.0 | INVERTED | INVERTED | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 23 | `flora/sapling_2.glb` | 696 | 0.0 (0.0) | 0 | 32.0 | 628 | 20 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 24 | `props/lore_tablet_leaning.glb` | 178 | 13.4 (22.5) | 0 | 9.6 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `room_props.gd`, `realm_waymarks.gd` |
| 25 | `flora/pine_3.glb` | 1394 | 0.0 (0.0) | 0 | 29.5 | 1582 | 71 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 26 | `flora/cypress_0.glb` | 1104 | 0.0 (0.0) | 0 | 28.8 | 1284 | 65 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 27 | `bosses/vb_ascended_warden.glb` | 7254 | 5.9 (6.1) | 0 | 5.9 | 1054 | 0 | 10.0 | INVERTED/CUT-DAMAGED | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `aaa_bosses/ascended_warden.py`, `vb_ascended_warden.py` | `ascended_warden.gd`, `boss_kit.gd` |
| 28 | `flora/snag_3.glb` | 526 | 0.0 (0.0) | 0 | 27.9 | 324 | 16 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 29 | `r37e_cells.glb` | 842 | 0.2 (0.2) | 0 | 6.2 | 370 | 8 | 1.6 | CUT-DAMAGED/FLOATING | CUT-DAMAGED/FLOATING | un-cut (authored geometry back); winding + face-out mend | `r37_east.py` | `realm_pois_east_marches.gd` |
| 30 | `r37_south_wall.glb` | 17289 | 0.4 (2.8) | 0 | 8.9 | 9924 | 6 | 1.8 | WHITE/CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/FLOATING | un-cut (authored geometry back); colour slot swapped | `r37_south.py` | `south_marches_kit.gd` |
| 31 | `wonders/star_crater_case.glb` | 482 | 3.7 (3.7) | 0 | 10.2 | 812 | 0 | 7.0 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | EXCEPTION another agent (Star Crater glass) | `wonder_star_crater.py` | `site_star_crater.gd` |
| 32 | `flora/cypress_1.glb` | 818 | 0.0 (0.0) | 0 | 25.9 | 944 | 18 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 33 | `aaa/bulwark.glb` | 2207 | 4.7 (13.4) | 0 | 4.7 | 1415 | 1 | 8.9 | INVERTED/CUT-DAMAGED/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `biped_armour.py`, `grunt_build.py` | `family_voices.gd`, `boss_look.gd` |
| 34 | `grunt_husk.glb` | 3259 | 6.3 (6.3) | 0 | 1.2 | 2277 | 0 | 10.2 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 35 | `flora/willow_0.glb` | 2253 | 0.0 (0.0) | 0 | 24.9 | 2743 | 188 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 36 | `grunt_quiller.glb` | 3032 | 4.8 (4.8) | 0 | 5.1 | 2450 | 0 | 10.1 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 37 | `flora/fruit_0.glb` | 414 | 0.0 (0.0) | 0 | 24.4 | 342 | 20 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 38 | `flora/willow_1.glb` | 2105 | 0.0 (0.0) | 0 | 24.3 | 2563 | 176 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 39 | `r37e_hamlet.glb` | 2947 | 0.0 (0.0) | 0 | 11.1 | 2557 | 4 | 1.5 | CUT-DAMAGED/FLOATING | CUT-DAMAGED/FLOATING | un-cut (authored geometry back) | `r37_east.py` | `realm_pois_east_marches.gd`, `realm_pois_east_saltmarket.gd` |
| 40 | `flora/ground_mushroom.glb` | 1040 | 0.7 (0.7) | 122 | 0.0 | 112 | 0 | 0.0 | INVERTED | INVERTED | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 41 | `horse_garron.glb` | 1462 | 3.8 (4.6) | 0 | 3.6 | 1094 | 2 | 10.1 | INVERTED/CUT-DAMAGED/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `horse_db.gd` |
| 42 | `flora/pine_0.glb` | 1416 | 0.0 (0.0) | 0 | 23.6 | 1536 | 78 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 43 | `flora/fruit_1.glb` | 392 | 0.1 (0.1) | 0 | 23.2 | 340 | 12 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 44 | `horse_draught.glb` | 1489 | 3.5 (3.6) | 0 | 4.0 | 1123 | 2 | 10.1 | INVERTED/CUT-DAMAGED/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `horse_db.gd` |
| 45 | `flora/pine_2.glb` | 1324 | 0.0 (0.0) | 0 | 23.3 | 1504 | 85 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 46 | `props/lore_tablet_weathered.glb` | 169 | 10.0 (22.3) | 0 | 13.0 | 17 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `wayside_build.gd` |
| 47 | `horse_fenpony.glb` | 1449 | 3.4 (3.5) | 0 | 3.4 | 1067 | 2 | 10.1 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `horse_db.gd` |
| 48 | `grunt_chanter.glb` | 3357 | 4.8 (4.8) | 0 | 3.0 | 2210 | 0 | 9.8 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 49 | `aaa/pilgrim.glb` | 2014 | 4.4 (5.5) | 0 | 3.7 | 192 | 0 | 8.6 | INVERTED/CUT-DAMAGED | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `biped_robed.py`, `grunt_build.py` | `cine_lib_story.gd`, `boss_look.gd` |
| 50 | `life/elk.glb` | 6798 | 0.2 (0.2) | 28 | 0.0 | 0 | 5 | 0.0 | INVERTED/FLOATING | INVERTED/FLOATING | EXCEPTION another agent (wild animals) | `wild_animals.py` | `life_beast_mesh.gd`, `life_beasts.gd` |
| 51 | `grunt_pilgrim.glb` | 3304 | 4.0 (5.2) | 0 | 3.9 | 2412 | 0 | 9.9 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 52 | `grunt_gaunt.glb` | 4129 | 4.4 (4.4) | 0 | 2.0 | 2169 | 0 | 11.9 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 53 | `vista_southwood.glb` | 9024 | 11.4 (14.0) | 0 | 5.5 | 1752 | 0 | 1.0 | OPEN/FLOATING | OPEN | un-cut (authored geometry back); winding + face-out mend | `vista_southwood.py` | `realm_pois_deep_south.gd` |
| 54 | `flora/yew_0.glb` | 1301 | 0.0 (0.0) | 0 | 19.3 | 1241 | 87 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 55 | `vista_bell_far.glb` | 182 | 13.1 (18.4) | 0 | 0.0 | 14 | 0 | 1.0 | OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | `vista_bell.py` | `realm_pois_east_reach.gd` |
| 56 | `grunt_tollman.glb` | 3341 | 3.9 (3.9) | 0 | 1.8 | 2241 | 0 | 10.0 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 57 | `bosses/vb_bone_abbot.glb` | 9985 | 2.5 (2.5) | 4 | 3.4 | 807 | 1 | 10.1 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | EXCEPTION skinned body: keeps the cut by policy | `aaa_bosses/bone_abbot.py`, `vb_bone_abbot.py` | `bone_abbot.gd`, `boss_kit.gd` |
| 58 | `flora/ground_tallgrass.glb` | 102 | 0.0 (0.0) | 0 | 17.6 | 180 | 12 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 59 | `grunt_bulwark.glb` | 6111 | 3.3 (3.3) | 0 | 2.5 | 5463 | 0 | 5.2 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 60 | `aaa/gaunt.glb` | 2396 | 2.2 (2.2) | 0 | 3.6 | 246 | 1 | 8.2 | CUT-DAMAGED/OPEN/FLOATING | CUT-DAMAGED/OPEN/FLOATING | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | `bake_kind.py`, `biped_flesh.py` | `family_voices.gd`, `boot_diag.gd` |
| 61 | `mossy_platform.glb` | 100057 | 0.0 (2.0) | 0 | 11.9 | 5313 | 0 | 7.8 | CUT-DAMAGED/OPEN | CUT-DAMAGED | un-cut (authored geometry back); EXCEPTION sculpted rock keeps the cut (880k whole on mossy_platform) | none | `summit_dress.gd` |
| 62 | `horse_palfrey.glb` | 1392 | 2.7 (2.7) | 0 | 3.8 | 910 | 0 | 10.1 | INVERTED/CUT-DAMAGED | CUT-DAMAGED/OPEN | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `horse_db.gd` |
| 63 | `landmarks/hermit_camp.glb` | 616 | 1.2 (1.2) | 0 | 13.3 | 366 | 43 | 0.0 | FLOATING | FLOATING |  | `landmark_hermit_camp.py` | `falling_mountain.gd`, `landmark_kit.gd` |
| 64 | `cottages/cottage_reed_far.glb` | 60 | 0.0 (0.0) | 0 | 26.7 | 44 | 5 | 1.0 | FLOATING | FLOATING |  | none | - |
| 65 | `flora/yew_1.glb` | 1261 | 0.0 (0.0) | 0 | 16.7 | 1213 | 89 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 66 | `grunt_wretch.glb` | 2516 | 1.2 (1.2) | 0 | 6.0 | 1846 | 0 | 10.3 | INVERTED/CUT-DAMAGED | CUT-DAMAGED | winding mend (skinned); EXCEPTION skinned body: keeps the cut by policy | none | `grunt_model.gd` |
| 67 | `flora/ground_reeds.glb` | 56 | 0.0 (0.0) | 0 | 14.3 | 96 | 12 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 68 | `flora/pine_1.glb` | 1386 | 0.0 (0.0) | 0 | 14.1 | 1530 | 71 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 69 | `flora/willow_2.glb` | 1119 | 0.0 (0.0) | 0 | 13.8 | 1075 | 108 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | `realm_flora.gd` |
| 70 | `wretch_head.glb` | 240 | 0.0 (0.0) | 0 | 7.5 | 0 | 0 | 3.2 | CUT-DAMAGED | CUT-DAMAGED |  | none | `boot_diag.gd` |
| 71 | `flora/snag_1.glb` | 431 | 0.0 (0.0) | 0 | 22.3 | 217 | 5 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 72 | `flora/windtree_1.glb` | 654 | 0.1 (0.1) | 0 | 29.8 | 744 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 73 | `flora/windtree_0.glb` | 720 | 0.1 (0.1) | 0 | 29.7 | 816 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 74 | `props/bar_counter.glb` | 182 | 0.6 (9.6) | 0 | 33.0 | 10 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_square.py` | `realm_pois_west_marches.gd`, `tavern.gd` |
| 75 | `bosses/vb_speaking_crown.glb` | 8796 | 0.9 (0.9) | 0 | 4.1 | 468 | 0 | 10.0 | CUT-DAMAGED | CUT-DAMAGED | EXCEPTION skinned body: keeps the cut by policy | `aaa_bosses/speaking_crown.py`, `vb_speaking_crown.py` | `boss_kit.gd`, `hierarch_voice.gd` |
| 76 | `titan_warden_hierarch_l.glb` | 1651 | 3.0 (3.0) | 0 | 2.7 | 1885 | 19 | 0.4 | OPEN/FLOATING | OPEN/FLOATING | winding + face-out mend; face-out mend REVERTED (made it worse) | none | - |
| 77 | `ossuary_bones.glb` | 342 | 1.6 (1.6) | 0 | 1.8 | 100 | 0 | 3.7 | CUT-DAMAGED/OPEN | CUT-DAMAGED/OPEN | EXCEPTION another agent (bones) | `ossuary_bones.py` | `oss_bone_meshes.gd`, `oss_kit.gd` |
| 78 | `titan_warden_hierarch_r.glb` | 1724 | 3.0 (3.0) | 0 | 2.6 | 1902 | 19 | 0.4 | OPEN/FLOATING | OPEN/FLOATING | winding + face-out mend; face-out mend REVERTED (made it worse) | none | - |
| 79 | `props/sig_notice_board.glb` | 152 | 0.4 (0.4) | 0 | 57.9 | 56 | 0 | 1.1 | CLEAN | CLEAN |  | none | `roadside_tableaux.gd` |
| 80 | `flora/snag_2.glb` | 495 | 0.0 (0.0) | 0 | 25.1 | 217 | 3 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | `realm_flora.gd`, `scorch.gd` |
| 81 | `summit_pillar.glb` | 7541 | 0.0 (4.5) | 0 | 5.7 | 3 | 0 | 8.8 | CUT-DAMAGED/OPEN | CUT-DAMAGED | un-cut (authored geometry back); EXCEPTION sculpted rock keeps the cut (880k whole on mossy_platform) | none | `summit_dress.gd` |
| 82 | `flora/snag_0.glb` | 383 | 0.1 (0.1) | 0 | 20.1 | 221 | 5 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 83 | `life/hare.glb` | 5798 | 0.0 (0.0) | 26 | 0.0 | 0 | 0 | 0.0 | INVERTED | INVERTED | EXCEPTION another agent (wild animals) | `wild_animals.py` | `input_setup.gd`, `settings.gd` |
| 84 | `aaa/tollman.glb` | 2220 | 0.5 (0.5) | 0 | 4.1 | 1008 | 0 | 8.6 | CUT-DAMAGED | CUT-DAMAGED | EXCEPTION skinned body: keeps the cut by policy | `biped_robed.py`, `grunt_build.py` | `family_voices.gd`, `boss_look.gd` |
| 85 | `props/lore_plinth_cap.glb` | 108 | 0.0 (0.9) | 0 | 45.4 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `lore_models.gd` |
| 86 | `props/camp_watch.glb` | 972 | 0.0 (3.2) | 0 | 36.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_camp.py` | `camp_dress.gd` |
| 87 | `props/postern_gate.glb` | 654 | 0.0 (0.0) | 0 | 40.4 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `secret_fittings.py` | `site_fen.gd` |
| 88 | `props/sig_pikes.glb` | 140 | 0.0 (0.0) | 0 | 50.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 89 | `props_w2/weirford_smithy.glb` | 14514 | 0.0 (3.0) | 0 | 33.7 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 90 | `props/tavern_rushes.glb` | 980 | 0.0 (0.0) | 0 | 62.2 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 91 | `props/sig_bark_rack.glb` | 144 | 0.0 (10.6) | 0 | 36.1 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `deep_halls.gd` |
| 92 | `staff.glb` | 6904 | 0.0 (0.0) | 0 | 42.4 | 629 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `aaa/anim_review.py`, `aaa/wanderer_anim.py` | `input_setup.gd`, `settings.gd` |
| 93 | `props/sig_fish_rack.glb` | 244 | 0.0 (0.0) | 0 | 35.2 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 94 | `props/lean_to_frame.glb` | 496 | 0.0 (0.0) | 0 | 42.3 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 95 | `flora/ground_bramble.glb` | 280 | 0.0 (0.0) | 0 | 68.2 | 168 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 96 | `props/works_quarry.glb` | 318 | 0.0 (1.1) | 0 | 34.3 | 0 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `props_works.py` | `realm_pois_doubled_realm.gd`, `wayside_kit.gd` |
| 97 | `props/sig_snare.glb` | 32 | 0.0 (0.0) | 0 | 31.2 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 98 | `props/tavern_duckboard.glb` | 1380 | 0.0 (0.0) | 0 | 33.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 99 | `props_w2/weirford_inn.glb` | 34786 | 0.0 (3.9) | 0 | 32.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 100 | `r37_palisade.glb` | 1686 | 0.0 (0.5) | 0 | 31.6 | 284 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_west_marches.gd` |
| 101 | `props/prop_sarcophagus.glb` | 164 | 0.0 (0.0) | 0 | 51.2 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 102 | `props/prop_cobweb.glb` | 528 | 0.0 (0.0) | 0 | 53.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 103 | `props_w2/chain_span_toll.glb` | 6384 | 0.0 (2.2) | 0 | 30.1 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_w2/chain_span.py` | `chain_span.gd` |
| 104 | `flora/ground_scaffold.glb` | 884 | 0.0 (0.0) | 0 | 32.6 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 105 | `menhir.glb` | 720 | 0.0 (0.0) | 0 | 30.4 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `rocks/rock_families.py` | `boot_diag.gd`, `site_glade.gd` |
| 106 | `stone_frame.glb` | 1540 | 0.0 (4.5) | 0 | 31.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `mirror.gd`, `realm_assets.gd` |
| 107 | `props/well_boards.glb` | 668 | 0.0 (0.0) | 0 | 40.7 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 108 | `props/lore_plinth_base.glb` | 108 | 0.0 (1.1) | 0 | 49.1 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `lore_models.gd` |
| 109 | `props/sig_reed_fence.glb` | 600 | 0.0 (17.3) | 0 | 66.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 110 | `titan_warden_anchorhold_l.glb` | 1699 | 3.0 (3.0) | 0 | 0.7 | 1961 | 29 | 0.4 | OPEN/FLOATING | OPEN/FLOATING | winding + face-out mend; face-out mend REVERTED (made it worse) | none | - |
| 111 | `titan_warden_anchorhold_r.glb` | 1719 | 3.0 (3.0) | 0 | 0.7 | 1977 | 29 | 0.5 | OPEN/FLOATING | OPEN/FLOATING | winding + face-out mend; face-out mend REVERTED (made it worse) | none | - |
| 112 | `props/ruin_drowned.glb` | 1688 | 0.3 (3.1) | 0 | 28.9 | 8 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_ruins.py` | `site_west_marches.gd`, `realm_pois_west_marches.gd` |
| 113 | `props/prop_cupboard.glb` | 586 | 0.9 (4.0) | 0 | 26.6 | 4 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd`, `deep_halls.gd` |
| 114 | `dwarf_bartender.glb` | 610 | 0.0 (0.0) | 0 | 4.1 | 20 | 0 | 8.2 | CUT-DAMAGED | CUT-DAMAGED | EXCEPTION another agent (dwarves) | none | - |
| 115 | `props/punt.glb` | 496 | 0.0 (0.0) | 0 | 28.2 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd`, `village_reach_towns.gd` |
| 116 | `props/prop_altar_cloth.glb` | 228 | 0.0 (0.0) | 0 | 28.1 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 117 | `flora/birch_2.glb` | 1182 | 0.0 (0.0) | 0 | 24.4 | 1364 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 118 | `props/camp_tent.glb` | 248 | 0.0 (0.0) | 0 | 25.8 | 0 | 0 | 1.0 | CLEAN | CLEAN | winding + face-out mend | `props_camp.py` | `camp_dress.gd`, `explore_sites.gd` |
| 119 | `orchard_mother_tree.glb` | 5694 | 1.0 (1.0) | 0 | 2.7 | 722 | 13 | 0.0 | FLOATING | FLOATING |  | `orchard_mother_tree.py` | `realm_pois_doubled_realm.gd` |
| 120 | `hand_lantern.glb` | 1716 | 2.2 (4.4) | 0 | 19.1 | 52 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `boot_diag.gd`, `lantern_piece.gd` |
| 121 | `lantern.glb` | 4332 | 0.4 (2.2) | 0 | 22.3 | 44 | 1 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | FLOATING | un-cut (authored geometry back); winding + face-out mend | `aaa/anim_lib.py`, `aaa/anim_review.py` | `cloth_springs.gd`, `robe_sim.gd` |
| 122 | `flora/sapling_1.glb` | 190 | 0.0 (0.0) | 0 | 25.3 | 222 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 123 | `r37e_saltworks.glb` | 1500 | 0.0 (0.1) | 0 | 25.1 | 546 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_east.py` | `realm_pois_east_marches.gd`, `realm_pois_east_works.gd` |
| 124 | `flora/ground_deadbush.glb` | 96 | 0.0 (0.0) | 0 | 25.0 | 96 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 125 | `props/lore_lectern_book.glb` | 256 | 0.0 (0.0) | 0 | 25.0 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `room_props.gd`, `lore_kit.gd` |
| 126 | `props/crypt_grate.glb` | 874 | 0.0 (0.0) | 0 | 24.7 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `secret_fittings.py` | `site_fen.gd` |
| 127 | `flora/fruit_2.glb` | 528 | 0.0 (0.0) | 0 | 24.6 | 552 | 0 | 0.0 | CLEAN | CLEAN |  | none | `realm_flora.gd` |
| 128 | `props/ember_post.glb` | 532 | 3.6 (3.7) | 0 | 13.5 | 76 | 0 | 1.0 | WHITE/CUT-DAMAGED/OPEN/FLOATING | OPEN | REBUILT from source (whole, COLOR_0 right) | `props_lamps.py` | `brazier.gd`, `ember_post.gd` |
| 129 | `props/rite_lamp.glb` | 362 | 0.0 (0.0) | 0 | 24.3 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `secret_fittings.py` | `site_fen.gd` |
| 130 | `props/lore_tuft_c.glb` | 384 | 0.7 (10.6) | 0 | 21.9 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 131 | `vista_cairn_tower_far.glb` | 140 | 0.5 (0.5) | 0 | 21.4 | 84 | 0 | 1.3 | CLEAN | CLEAN |  | `vista_cairn_tower.py` | `realm_pois_east_reach.gd` |
| 132 | `tavern_shell.glb` | 26664 | 0.6 (0.6) | 0 | 20.8 | 8994 | 0 | 1.0 | CLEAN | CLEAN |  | `reduce_lib.py`, `tavern_shell.py` | `tavern.gd` |
| 133 | `props/hk_house.glb` | 2265 | 1.9 (10.1) | 0 | 16.6 | 507 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | OPEN | un-cut (authored geometry back); winding + face-out mend | `hollow_king_props.py` | `hollow_king.gd` |
| 134 | `props/lore_tuft_a.glb` | 272 | 0.0 (6.0) | 0 | 22.4 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 135 | `props/hk_flight_r.glb` | 645 | 0.0 (7.5) | 0 | 22.2 | 33 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 136 | `props/hk_flight_l.glb` | 645 | 0.0 (7.7) | 0 | 22.2 | 33 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 137 | `flora/birch_0.glb` | 982 | 0.0 (0.0) | 0 | 20.0 | 1186 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | `realm_flora.gd` |
| 138 | `props/works_winch.glb` | 3862 | 0.0 (4.6) | 0 | 21.9 | 20 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_works.py` | `realm_pois_doubled_realm.gd` |
| 139 | `props/site_kindling_b.glb` | 660 | 0.0 (7.0) | 0 | 21.7 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd` |
| 140 | `props/lore_tuft_b.glb` | 328 | 0.7 (7.8) | 0 | 19.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 141 | `props/site_hay_b.glb` | 1352 | 0.0 (8.8) | 0 | 21.1 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd` |
| 142 | `props/hk_wire.glb` | 76 | 0.0 (0.0) | 0 | 21.1 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | `hollow_king_props.py` | `hollow_king.gd` |
| 143 | `wonder_hollow_king.glb` | 79986 | 0.2 (0.5) | 50 | 0.3 | 232 | 31 | 1.0 | FLOATING | FLOATING | un-cut (authored geometry back) | `wonder_hollow_king.py` | `hollow_king.gd` |
| 144 | `props/market_stall_c.glb` | 1438 | 0.0 (1.2) | 0 | 20.9 | 415 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_market.py` | `folk_stage.gd`, `hearthward_square.gd` |
| 145 | `flora/oak_1.glb` | 1673 | 0.0 (0.0) | 0 | 16.9 | 1795 | 2 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | `flora/flora_tree.py`, `wonder_star_crater.py` | - |
| 146 | `props/camp_den.glb` | 354 | 0.0 (11.4) | 0 | 20.9 | 10 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_camp.py` | `camp_dress.gd`, `explore_sites.gd` |
| 147 | `props_w2/bounty_post.glb` | 1564 | 1.3 (5.9) | 0 | 16.9 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/bounty_post.py` | `bounty_post.gd`, `director.gd` |
| 148 | `props/ruin_shrine.glb` | 1132 | 0.0 (0.0) | 0 | 20.6 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | `props_ruins.py`, `reduce_lib.py` | `realm_pois_doubled_realm.gd`, `realm_pois_west_marches.gd` |
| 149 | `upward_falls.glb` | 80212 | 1.0 (3.6) | 0 | 17.6 | 184 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_upward_falls.py` | `cine_lib_story.gd`, `pages.gd` |
| 150 | `props/prop_letter.glb` | 100 | 0.0 (0.0) | 0 | 20.0 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd`, `falling_mountain.gd` |
| 151 | `vista_caps.glb` | 22848 | 6.4 (7.0) | 0 | 0.7 | 4380 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | OPEN | un-cut (authored geometry back); winding + face-out mend | `vista_caps.py` | `realm_pois_west_reach.gd` |
| 152 | `props/hw_hearthstone.glb` | 232 | 0.0 (0.0) | 0 | 19.8 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `hearthward.gd` |
| 153 | `props/banner_cloth.glb` | 808 | 0.0 (0.0) | 0 | 19.8 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `wonder_dress.gd` |
| 154 | `props/yard_fence_picket.glb` | 1884 | 0.0 (6.3) | 0 | 19.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/fences.py` | `settlement_yards_more.gd` |
| 155 | `props/prop_bed_straw.glb` | 320 | 0.0 (0.0) | 0 | 19.4 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd`, `deep_halls.gd` |
| 156 | `props/bench.glb` | 140 | 0.7 (0.7) | 0 | 17.1 | 76 | 0 | 1.1 | CLEAN | CLEAN |  | `lore_props.py`, `props_square.py` | `events.gd`, `input_setup.gd` |
| 157 | `props/trough.glb` | 230 | 0.0 (16.3) | 0 | 19.1 | 44 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_square.py` | `folk_stage.gd`, `quest_chains_regions.gd` |
| 158 | `flora/oak_0.glb` | 1677 | 0.0 (0.0) | 0 | 17.0 | 1847 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | `flora/flora_tree.py` | `realm_flora.gd` |
| 159 | `flora/sapling_0.glb` | 284 | 0.0 (0.0) | 0 | 19.0 | 360 | 0 | 0.0 | CLEAN | CLEAN |  | none | `realm_flora.gd` |
| 160 | `r37_roller.glb` | 168 | 0.0 (0.5) | 0 | 19.0 | 0 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_hierarch.gd` |
| 161 | `props/camp_hides.glb` | 168 | 0.0 (0.0) | 0 | 19.0 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_camp.py` | `room_props.gd`, `camp_dress.gd` |
| 162 | `props/lore_plinth_block.glb` | 76 | 0.0 (0.0) | 0 | 18.4 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `room_props.gd`, `lore_models.gd` |
| 163 | `props/site_log_b.glb` | 1104 | 0.6 (3.7) | 0 | 16.1 | 28 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd`, `site_props_more.gd` |
| 164 | `props/hidden_find_ledge.glb` | 156 | 0.0 (0.0) | 0 | 17.9 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | - |
| 165 | `props/lore_stele.glb` | 268 | 0.0 (9.4) | 0 | 17.9 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd`, `wayside_kit.gd` |
| 166 | `props/prop_loom.glb` | 1032 | 0.0 (0.0) | 0 | 17.8 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd` |
| 167 | `flora/ground_log.glb` | 207 | 0.1 (0.1) | 0 | 17.4 | 45 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 168 | `props/mooring_post.glb` | 114 | 0.0 (0.0) | 0 | 17.5 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 169 | `props/site_kindling_a.glb` | 776 | 0.0 (4.8) | 0 | 17.5 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd` |
| 170 | `r37_siege_tower.glb` | 2213 | 0.1 (4.5) | 0 | 16.8 | 939 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_west_marches.gd` |
| 171 | `flora/ground_shrub.glb` | 204 | 0.0 (0.0) | 0 | 17.2 | 198 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 172 | `flora/oak_3.glb` | 1667 | 0.0 (0.0) | 0 | 17.0 | 1789 | 0 | 0.0 | CLEAN | CLEAN |  | `flora/flora_tree.py`, `wonder_star_crater.py` | `realm_flora.gd`, `tree_body.gd` |
| 173 | `props/tavern_lamp_post.glb` | 472 | 0.0 (0.0) | 0 | 16.9 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 174 | `flora/birch_1.glb` | 950 | 0.0 (0.0) | 0 | 16.9 | 1176 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 175 | `props/prop_spinning_wheel.glb` | 572 | 0.0 (0.0) | 0 | 16.8 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 176 | `props/sig_pews.glb` | 192 | 0.0 (9.3) | 0 | 16.7 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `room_props.gd` |
| 177 | `props/lamp_post.glb` | 466 | 1.8 (5.9) | 4 | 10.3 | 78 | 0 | 1.0 | WHITE/CUT-DAMAGED/OPEN | OPEN | REBUILT from source (whole, COLOR_0 right) | `props_lamps.py`, `signature_props.py` | `quest_migrate.gd`, `verb_lantern.gd` |
| 178 | `props/tavern_hearth.glb` | 1258 | 0.0 (0.0) | 0 | 16.6 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 179 | `props/tavern_table.glb` | 260 | 0.0 (8.2) | 0 | 16.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `market_props.gd` |
| 180 | `props/ladder.glb` | 440 | 0.0 (0.0) | 0 | 16.4 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `r37_east.py`, `reach_town_lastlight.py` | `pages.gd`, `village_cast.gd` |
| 181 | `rune_slab.glb` | 160 | 0.0 (9.0) | 0 | 16.2 | 20 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_stones.py` | - |
| 182 | `rift_choir_house.glb` | 43572 | 1.0 (10.7) | 0 | 13.2 | 5314 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `rift_choir_house.py` | `scorch.gd`, `rift_rim.gd` |
| 183 | `props/works_smithy.glb` | 1024 | 0.0 (11.3) | 0 | 16.1 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_works.py` | `folk_stage.gd`, `room_props.gd` |
| 184 | `hermit_leanto.glb` | 8022 | 0.0 (2.0) | 0 | 15.6 | 240 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_hermit.py` | `hermit_caches.gd` |
| 185 | `props/camp_stakes.glb` | 288 | 0.0 (3.9) | 0 | 15.3 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_camp.py` | `camp_dress.gd`, `explore_sites.gd` |
| 186 | `r37e_works.glb` | 6436 | 0.2 (2.6) | 0 | 14.7 | 3096 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_east_works.py` | `east_works_kit.gd`, `lore_db.gd` |
| 187 | `props/sig_shield_pole.glb` | 96 | 0.0 (0.0) | 0 | 14.6 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 188 | `props_w2/chests.glb` | 5064 | 0.0 (6.6) | 0 | 14.4 | 44 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_w2/chests.py` | `settings.gd`, `cue_bank.gd` |
| 189 | `props/lore_tablet_cracked.glb` | 186 | 1.5 (15.5) | 0 | 9.7 | 20 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `wayside_build.gd` |
| 190 | `props/downs_camp.glb` | 1048 | 0.0 (0.0) | 0 | 14.3 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd`, `lamps_kept.gd` |
| 191 | `cottages/cottage_harrow.glb` | 5006 | 0.7 (0.7) | 0 | 7.9 | 2160 | 2 | 1.0 | FLOATING | FLOATING |  | none | - |
| 192 | `props/tavern_footstep.glb` | 736 | 0.0 (0.0) | 0 | 14.1 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 193 | `props/works_well.glb` | 956 | 0.0 (9.8) | 0 | 14.1 | 20 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_works.py` | `realm_pois_west_marches.gd`, `wayside_kit.gd` |
| 194 | `props/quest_tongs.glb` | 172 | 0.0 (0.0) | 0 | 14.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `quest_props.py` | - |
| 195 | `flora/ground_cattail.glb` | 40 | 0.0 (0.0) | 0 | 10.0 | 38 | 2 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 196 | `landmarks/drowned_causeway.glb` | 202 | 0.0 (0.0) | 0 | 13.9 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `landmark_drowned_tower.py` | `drowned_tower.gd`, `landmark_sites.gd` |
| 197 | `props/site_log_a.glb` | 1044 | 1.1 (3.2) | 0 | 10.5 | 28 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd`, `site_props_more.gd` |
| 198 | `props/prop_crock_set.glb` | 828 | 0.0 (7.5) | 0 | 13.5 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd`, `settlement_yards.gd` |
| 199 | `hermit_ring.glb` | 6570 | 0.0 (0.8) | 0 | 13.2 | 0 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_hermit.py` | `hermit_caches.gd` |
| 200 | `props_w2/weirford_cot_b.glb` | 23742 | 0.0 (5.3) | 0 | 13.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 201 | `landmarks/moonbridge.glb` | 19767 | 3.4 (3.4) | 0 | 0.8 | 63 | 1 | 0.0 | OPEN/FLOATING | OPEN/FLOATING | winding + face-out mend | `landmark_moonbridge.py`, `reduce_lib.py` | `ground_map.gd`, `landmark_sites.gd` |
| 202 | `props/lore_cart_broken_none.glb` | 2774 | 1.4 (10.7) | 0 | 8.9 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 203 | `props/village_gate.glb` | 1240 | 0.0 (2.3) | 0 | 12.9 | 112 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_market.py` | `hearthward_square.gd` |
| 204 | `cottages/cottage_cobb.glb` | 5072 | 0.7 (0.7) | 0 | 8.8 | 2280 | 1 | 1.0 | FLOATING | FLOATING |  | none | - |
| 205 | `props/lore_lectern.glb` | 264 | 0.0 (6.7) | 0 | 12.9 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `room_props.gd`, `lore_kit.gd` |
| 206 | `props/lore_cart_broken_hay.glb` | 3374 | 1.3 (11.3) | 0 | 9.0 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 207 | `props_w2/weirford_cot_a.glb` | 24698 | 0.0 (5.8) | 0 | 12.8 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 208 | `props/prop_rug_long.glb` | 504 | 0.0 (0.0) | 0 | 12.7 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 209 | `vista_bell.glb` | 34156 | 0.0 (1.2) | 0 | 2.4 | 288 | 5 | 1.0 | FLOATING | FLOATING | un-cut (authored geometry back) | `vista_bell.py` | `realm_pois_east_reach.gd` |
| 210 | `props/lore_headstone_broken.glb` | 146 | 0.0 (13.9) | 0 | 12.3 | 8 | 0 | 0.9 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `camp_dress.gd`, `lore_kit.gd` |
| 211 | `props/prop_censer.glb` | 552 | 0.0 (0.0) | 0 | 12.3 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 212 | `props/works_holds.glb` | 1506 | 0.0 (2.0) | 0 | 12.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_works.py` | `realm_pois_doubled_realm.gd` |
| 213 | `props_w2/weirford_watch_hut.glb` | 16404 | 0.0 (7.8) | 0 | 12.2 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `roadside_tableaux.gd` |
| 214 | `props_w2/salt_ship.glb` | 37122 | 0.0 (7.8) | 0 | 12.0 | 1282 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_w2/salt_ship.py` | `landmark_voices.gd`, `realm_wonders.gd` |
| 215 | `props/hk_deck.glb` | 454 | 0.0 (1.9) | 0 | 12.1 | 40 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 216 | `props/lore_cart_broken_sacks.glb` | 3094 | 1.4 (9.7) | 0 | 8.0 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 217 | `wonder_wardens_tower_c.glb` | 32889 | 0.1 (0.1) | 0 | 11.7 | 7979 | 0 | 0.9 | CLEAN | CLEAN |  | `wonder_towers.py` | `wardens_line.gd` |
| 218 | `props/hidden_clue_lantern.glb` | 202 | 0.0 (1.0) | 0 | 11.9 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `easy/hidden_clues.py` | `hidden_finds.gd` |
| 219 | `props/sig_haystack.glb` | 512 | 0.5 (0.5) | 0 | 10.4 | 286 | 0 | 1.3 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 220 | `r37_mill.glb` | 1632 | 0.1 (2.7) | 0 | 11.5 | 229 | 0 | 1.0 | OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_west_marches.gd`, `scale_pilot.gd` |
| 221 | `flora/oak_2.glb` | 1599 | 0.0 (0.0) | 0 | 11.8 | 1653 | 0 | 0.0 | CLEAN | CLEAN |  | `flora/flora_tree.py`, `wonder_star_crater.py` | `tree_gen.gd` |
| 222 | `props/quest_slate.glb` | 102 | 0.0 (0.0) | 0 | 11.8 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `quest_props.py` | - |
| 223 | `cottages/cottage_maud_far.glb` | 60 | 0.6 (0.6) | 0 | 0.0 | 44 | 5 | 1.0 | FLOATING | FLOATING |  | none | - |
| 224 | `cottages/cottage_south_far.glb` | 60 | 0.5 (0.5) | 0 | 0.0 | 44 | 5 | 1.0 | FLOATING | FLOATING |  | none | - |
| 225 | `props/market_stall_b.glb` | 2266 | 0.0 (2.5) | 0 | 11.5 | 215 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_market.py` | `folk_stage.gd`, `hearthward_square.gd` |
| 226 | `props/stake_lantern.glb` | 140 | 0.0 (0.0) | 0 | 11.4 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 227 | `props/ss_crypt.glb` | 3686 | 0.2 (4.2) | 0 | 10.8 | 646 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `secret_sites.py` | `site_fen.gd` |
| 228 | `props/hk_cresset.glb` | 326 | 1.4 (1.6) | 0 | 7.4 | 12 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 229 | `props_w2/chain_span.glb` | 60920 | 0.0 (33.8) | 0 | 11.4 | 4112 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_w2/chain_span.py` | `landmark_voices.gd`, `realm_wonders.gd` |
| 230 | `props/lore_headstone_slab.glb` | 150 | 0.0 (10.1) | 0 | 11.3 | 8 | 0 | 0.9 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `camp_dress.gd`, `lore_kit.gd` |
| 231 | `props/prop_chest.glb` | 294 | 0.1 (0.1) | 0 | 10.9 | 54 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 232 | `wonder_wardens_tower.glb` | 31092 | 0.2 (0.2) | 0 | 10.5 | 7810 | 0 | 1.0 | CLEAN | CLEAN |  | `reduce_lib.py`, `wonder_towers.py` | `wardens_line.gd` |
| 233 | `wonders/sky_chain_chest.glb` | 4016 | 0.0 (28.5) | 0 | 10.8 | 0 | 0 | 1.0 | INVERTED/CUT-DAMAGED | CLEAN | un-cut (authored geometry back); winding + face-out mend | `wonder_sky_chain.py` | `site_sky_chain.gd`, `site_threshold.gd` |
| 234 | `r37_bridge.glb` | 996 | 0.0 (14.9) | 0 | 10.8 | 1194 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_west_marches.gd`, `scale_pilot.gd` |
| 235 | `wonder_wardens_tower_b.glb` | 30690 | 0.1 (0.1) | 0 | 10.4 | 7580 | 0 | 1.0 | CLEAN | CLEAN |  | `wonder_towers.py` | `wardens_line.gd` |
| 236 | `titan_obelisk_5.glb` | 412 | 0.0 (4.4) | 0 | 10.7 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | - |
| 237 | `props/lore_scarecrow.glb` | 1226 | 0.0 (0.9) | 0 | 10.7 | 28 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd`, `lore_models.gd` |
| 238 | `props/camp_spit.glb` | 378 | 0.0 (2.5) | 0 | 10.6 | 10 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_camp.py` | `camp_dress.gd`, `explore_sites.gd` |
| 239 | `flora/ground_grass.glb` | 312 | 0.0 (0.0) | 0 | 2.6 | 480 | 4 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 240 | `props/sig_signal_pole.glb` | 228 | 0.0 (0.0) | 0 | 10.5 | 16 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd` |
| 241 | `import/stone_step_platform.glb` | 1908 | 0.0 (0.0) | 0 | 10.5 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 242 | `props/hw_notice.glb` | 587 | 0.0 (4.1) | 0 | 10.4 | 91 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_hearth.py` | `hearthward.gd`, `hearthward_pieces.gd` |
| 243 | `props/handcart.glb` | 696 | 0.2 (10.4) | 0 | 9.8 | 320 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_square.py` | `village_props.gd`, `camp_dress.gd` |
| 244 | `props_w2/way_lanterns.glb` | 4934 | 0.0 (0.2) | 0 | 10.4 | 139 | 0 | 1.0 | FLOATING | CLEAN | REBUILT from source (whole, COLOR_0 right) | `props_w2/way_lanterns.py` | `realm_pois_west_marches.gd`, `realm_wayfinding.gd` |
| 245 | `props/sig_ballista.glb` | 472 | 0.0 (0.0) | 0 | 10.2 | 38 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd` |
| 246 | `props/lore_flag_a.glb` | 60 | 0.0 (0.0) | 0 | 10.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd`, `realm_waymarks.gd` |
| 247 | `wardens_stone.glb` | 508 | 0.7 (0.7) | 0 | 7.9 | 132 | 0 | 1.0 | CLEAN | CLEAN |  | `reduce_lib.py`, `wardens_stone.py` | `wardens_line.gd` |
| 248 | `props/graft_trestle.glb` | 444 | 0.0 (0.0) | 0 | 9.9 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 249 | `wanderer_parts.glb` | 13650 | 1.4 (1.4) | 0 | 3.6 | 4187 | 1 | 4.5 | FLOATING | FLOATING | EXCEPTION the wanderer (never rewritten) | `wanderer_to_game.py` | `wanderer_body.gd`, `wanderer_gen.gd` |
| 250 | `threshold_chapel.glb` | 60408 | 0.0 (8.1) | 0 | 9.8 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_threshold_chapel.py` | `village_talk_db.gd`, `quest_chains.gd` |
| 251 | `briar_wall.glb` | 7778 | 1.6 (4.5) | 0 | 4.8 | 2680 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | `polish_briar.py` | `henge_raid.gd` |
| 252 | `props/hidden_find_stump.glb` | 372 | 0.0 (10.6) | 0 | 9.7 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | - |
| 253 | `props/sig_lamp_post.glb` | 176 | 0.2 (0.2) | 0 | 9.1 | 32 | 0 | 1.3 | CLEAN | CLEAN |  | none | - |
| 254 | `props/ss_barrow.glb` | 3530 | 0.0 (76.6) | 0 | 9.5 | 416 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `secret_sites.py` | `site_fen.gd` |
| 255 | `props/prop_stool.glb` | 148 | 0.0 (0.0) | 0 | 9.5 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd`, `site_props_more.gd` |
| 256 | `props/ruin_marker.glb` | 440 | 0.0 (7.4) | 0 | 9.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_ruins.py` | `realm_pois_south_marches.gd`, `realm_waymarks.gd` |
| 257 | `props/lore_cart_whole_hay.glb` | 3434 | 0.1 (8.9) | 0 | 8.9 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 258 | `props/fallen_headstone.glb` | 348 | 0.0 (0.0) | 0 | 9.2 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 259 | `props/sig_plough.glb` | 264 | 0.0 (0.6) | 0 | 9.1 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd` |
| 260 | `landmarks/drowned_tower.glb` | 23208 | 1.4 (2.2) | 0 | 0.9 | 23630 | 2 | 0.0 | OPEN/FLOATING | FLOATING | winding + face-out mend | `landmark_drowned_tower.py` | `drowned_tower.gd`, `landmark_sites.gd` |
| 261 | `props/lore_cart_whole_none.glb` | 2834 | 0.1 (8.2) | 0 | 8.8 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 262 | `props/lore_headstone_round.glb` | 134 | 0.0 (9.6) | 0 | 9.0 | 8 | 0 | 0.9 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `camp_dress.gd`, `lore_kit.gd` |
| 263 | `boot.glb` | 908 | 0.0 (0.0) | 0 | 8.8 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `props_w2/summit_mage.py`, `wanderer_aaa.py` | `input_setup.gd`, `settings.gd` |
| 264 | `titan_obelisk_6.glb` | 500 | 0.0 (10.7) | 0 | 8.8 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | - |
| 265 | `props/lore_cart_whole_sacks.glb` | 3154 | 0.3 (7.5) | 0 | 7.9 | 104 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 266 | `props/lamp_cresset.glb` | 551 | 2.2 (3.6) | 0 | 2.2 | 40 | 0 | 1.0 | WHITE/CUT-DAMAGED/OPEN/FLOATING | OPEN | REBUILT from source (whole, COLOR_0 right) | `props_lamps.py` | `explore_sites.gd`, `lamp.gd` |
| 267 | `props/stake_lantern_s.glb` | 140 | 0.0 (0.0) | 0 | 8.6 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 268 | `props/hitch_rail.glb` | 188 | 0.0 (1.2) | 0 | 8.5 | 8 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `props_market.py` | `hearthward_square.gd` |
| 269 | `ossuary_kit.glb` | 1088 | 1.1 (4.7) | 0 | 5.1 | 482 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `ossuary_kit.py` | `dungeon_kit.gd`, `oss_deep.gd` |
| 270 | `rift_rocks.glb` | 16500 | 2.7 (9.1) | 0 | 0.3 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | OPEN | un-cut (authored geometry back); winding + face-out mend | `rift_rocks.py` | `features.gd`, `threshold.gd` |
| 271 | `props/lore_flag2_a.glb` | 60 | 0.0 (0.0) | 0 | 8.3 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd`, `realm_waymarks.gd` |
| 272 | `titan_obelisk_7.glb` | 544 | 0.0 (11.8) | 0 | 8.1 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | - |
| 273 | `props/market_stall_a.glb` | 3344 | 0.0 (4.2) | 0 | 7.8 | 169 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_market.py` | `folk_stage.gd`, `hearthward_square.gd` |
| 274 | `props/sig_eel_basket.glb` | 1160 | 0.0 (4.0) | 0 | 7.8 | 24 | 0 | 1.0 | OPEN | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd` |
| 275 | `props/lore_wall_stump_m.glb` | 304 | 1.1 (8.0) | 0 | 4.6 | 64 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back); winding + face-out mend | none | - |
| 276 | `props/chandelier.glb` | 1228 | 0.0 (21.9) | 0 | 7.8 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_square.py` | `room_props.gd`, `room_sets.gd` |
| 277 | `props/lore_wall_stump_p.glb` | 304 | 1.1 (8.0) | 0 | 4.6 | 64 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back); winding + face-out mend | none | - |
| 278 | `props/lore_wall_ashlar.glb` | 456 | 0.1 (5.2) | 0 | 7.5 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `lore_models.gd` |
| 279 | `flora/ground_gorse.glb` | 120 | 0.0 (0.0) | 0 | 7.5 | 108 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 280 | `hermit_cell.glb` | 11866 | 0.1 (2.5) | 0 | 7.4 | 1594 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_hermit.py` | `hermit_caches.gd` |
| 281 | `props/prop_urn.glb` | 696 | 0.0 (0.1) | 0 | 7.5 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd`, `settlement_yards.gd` |
| 282 | `wonders/watchers_west.glb` | 65880 | 0.1 (10.9) | 0 | 1.2 | 2098 | 3 | 1.0 | WHITE/INVERTED/CUT-DAMAGED/FLOATING | FLOATING | un-cut (authored geometry back); colour slot swapped; winding + face-out mend | `wonder_watchers.py` | - |
| 283 | `wonders/watchers_east.glb` | 65894 | 0.1 (11.1) | 0 | 1.2 | 2098 | 3 | 1.0 | WHITE/INVERTED/CUT-DAMAGED/FLOATING | FLOATING | un-cut (authored geometry back); colour slot swapped; winding + face-out mend | `wonder_watchers.py` | - |
| 284 | `props/camp_bedroll.glb` | 168 | 0.0 (0.0) | 0 | 7.1 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `props_camp.py` | `room_props.gd`, `camp_dress.gd` |
| 285 | `props/quest_staff.glb` | 224 | 0.0 (0.0) | 0 | 7.1 | 8 | 0 | 0.0 | CLEAN | CLEAN |  | `quest_props.py` | - |
| 286 | `landmarks/moonbridge_far.glb` | 1399 | 1.3 (1.3) | 0 | 1.1 | 3 | 1 | 0.0 | FLOATING | FLOATING |  | `landmark_moonbridge.py`, `reduce_lib.py` | - |
| 287 | `props/lore_waystone.glb` | 294 | 0.1 (10.5) | 0 | 6.8 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `falling_mountain.gd`, `hearthward.gd` |
| 288 | `props/sig_wood_stack.glb` | 284 | 0.0 (0.7) | 0 | 7.0 | 0 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | none | `site_props_more.gd` |
| 289 | `titan_obelisk_8.glb` | 632 | 0.0 (11.4) | 0 | 7.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | - |
| 290 | `flora/ground_stump.glb` | 174 | 0.0 (0.0) | 0 | 6.9 | 78 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 291 | `wonder_climb_tower.glb` | 11282 | 0.7 (7.7) | 0 | 4.9 | 3432 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_towers.py` | `climbs.gd` |
| 292 | `props/lore_wall_a_p.glb` | 456 | 0.4 (9.6) | 0 | 5.5 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 293 | `props/lore_wall_b_m.glb` | 456 | 0.9 (13.8) | 0 | 3.9 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 294 | `r37_south_well.glb` | 5982 | 0.1 (0.7) | 0 | 6.6 | 558 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `r37_south.py` | `south_marches_kit.gd` |
| 295 | `props/fingerpost_arm.glb` | 292 | 0.0 (7.7) | 0 | 6.8 | 12 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_market.py` | `realm_waymarks.gd`, `signposts.gd` |
| 296 | `props/lore_wall_a_m.glb` | 456 | 0.4 (9.6) | 0 | 5.5 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 297 | `props/lore_wall_b_p.glb` | 456 | 0.9 (13.8) | 0 | 3.9 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 298 | `props/hidden_clue_slab.glb` | 300 | 0.0 (0.8) | 0 | 6.7 | 0 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `easy/hidden_clues.py` | `hidden_finds.gd` |
| 299 | `props/prop_bucket.glb` | 556 | 0.0 (0.0) | 0 | 6.7 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd`, `site_props_more.gd` |
| 300 | `props/prop_herb_bundle.glb` | 60 | 0.0 (0.0) | 0 | 6.7 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 301 | `cottages/cottage_maud.glb` | 4955 | 0.3 (0.3) | 0 | 5.8 | 1993 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 302 | `grunt_cinder_caster.glb` | 2340 | 1.2 (1.2) | 0 | 2.9 | 1608 | 0 | 9.6 | CLEAN | CLEAN |  | none | `grunt_model.gd` |
| 303 | `props/prop_candlestick.glb` | 364 | 0.0 (14.9) | 0 | 6.6 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd` |
| 304 | `landmarks/drowned_tower_far.glb` | 136 | 0.0 (0.0) | 0 | 6.6 | 18 | 0 | 0.0 | CLEAN | CLEAN |  | `landmark_drowned_tower.py` | `drowned_tower.gd` |
| 305 | `props/sig_wreath_stake.glb` | 216 | 0.0 (3.5) | 0 | 6.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd`, `roadside_tableaux.gd` |
| 306 | `props/lore_headstone_cross.glb` | 184 | 0.0 (2.7) | 0 | 6.5 | 16 | 0 | 1.0 | OPEN | CLEAN | un-cut (authored geometry back) | none | `camp_dress.gd`, `lore_kit.gd` |
| 307 | `titan_obelisk_9.glb` | 676 | 0.0 (12.4) | 0 | 6.5 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | - |
| 308 | `props/lore_grave_2.glb` | 80 | 0.9 (0.9) | 0 | 3.8 | 70 | 0 | 3.4 | CLEAN | CLEAN |  | none | - |
| 309 | `reach_e_nave.glb` | 297394 | 0.1 (3.7) | 0 | 5.8 | 45938 | 0 | 1.0 | INVERTED/CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `vista_nave.py` | `realm_pois_east_reach.gd` |
| 310 | `props/site_hay_a.glb` | 1172 | 0.0 (0.0) | 0 | 6.1 | 24 | 0 | 1.0 | CLEAN | CLEAN |  | `easy/site_clutter.py` | `settlement_yards.gd`, `site_props.gd` |
| 311 | `props/ash_cart.glb` | 3968 | 0.0 (0.0) | 0 | 6.1 | 60 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 312 | `r37_south_hut.glb` | 2510 | 0.7 (5.4) | 0 | 2.1 | 38 | 1 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | FLOATING | un-cut (authored geometry back) | `r37_south.py` | `reach_towns_plan.gd`, `south_marches_kit.gd` |
| 313 | `r37_trebuchet.glb` | 1096 | 0.2 (13.1) | 0 | 5.5 | 152 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_west_marches.gd` |
| 314 | `aaa/mannequin.glb` | 302 | 0.0 (0.0) | 0 | 0.0 | 0 | 3 | 10.0 | FLOATING | FLOATING | EXCEPTION skinned body: keeps the cut by policy | `aaa/mannequin.py` | `hunch_rig.gd`, `wanderer_motion.gd` |
| 315 | `aaa/mannequin_wretch.glb` | 302 | 0.0 (0.0) | 0 | 0.0 | 0 | 3 | 10.0 | FLOATING | FLOATING | EXCEPTION skinned body: keeps the cut by policy | `aaa/mannequin.py` | - |
| 316 | `props_w2/weirford_stables.glb` | 38056 | 0.0 (2.5) | 0 | 5.9 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 317 | `props/lore_lamp_post_dark.glb` | 632 | 1.6 (6.2) | 0 | 0.9 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `lore_kit.gd`, `lore_models.gd` |
| 318 | `props/lore_lamp_post_lit.glb` | 632 | 1.6 (6.2) | 0 | 0.9 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN | OPEN | un-cut (authored geometry back); winding + face-out mend | none | `lore_kit.gd`, `lore_models.gd` |
| 319 | `aaa/shade.glb` | 4911 | 0.1 (0.1) | 0 | 3.6 | 487 | 1 | 8.1 | FLOATING | FLOATING | EXCEPTION the shade (never rewritten) | `shade_aaa.py` | `events.gd`, `light_grid.gd` |
| 320 | `aaa/ossuant.glb` | 2294 | 0.6 (1.5) | 0 | 4.0 | 286 | 0 | 8.9 | INVERTED | CLEAN | winding mend (skinned) | `biped_bone.py`, `grunt_build.py` | `family_voices.gd`, `fight_bench.gd` |
| 321 | `props/lamp_pane.glb` | 292 | 0.0 (5.3) | 0 | 5.5 | 76 | 0 | 1.0 | WHITE/CUT-DAMAGED/OPEN | CLEAN | REBUILT from source (whole, COLOR_0 right) | `props_lamps.py` | `lamp.gd` |
| 322 | `props/lore_saint_0.glb` | 900 | 0.5 (0.5) | 0 | 3.9 | 627 | 0 | 10.0 | CLEAN | CLEAN |  | none | `room_props.gd`, `lore_kit.gd` |
| 323 | `r37e_spire.glb` | 10722 | 0.4 (0.4) | 0 | 4.2 | 5358 | 0 | 1.1 | CLEAN | CLEAN |  | `r37_east.py` | `lore_db.gd`, `realm_pois_east_marches.gd` |
| 324 | `props/prop_bookshelf.glb` | 756 | 0.0 (0.0) | 0 | 5.3 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd`, `deep_halls.gd` |
| 325 | `props/washing_line.glb` | 4684 | 1.6 (16.8) | 0 | 0.5 | 18 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | OPEN | un-cut (authored geometry back); winding + face-out mend | `props_market.py` | `hearthward_square.gd`, `site_dress.gd` |
| 326 | `props/hw_well.glb` | 1516 | 0.0 (5.5) | 0 | 5.3 | 126 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_hearth.py` | `village_props.gd`, `hearthward.gd` |
| 327 | `props/turf_stack.glb` | 572 | 0.0 (0.0) | 0 | 5.2 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 328 | `reach_s_castellum.glb` | 42343 | 0.1 (1.0) | 0 | 4.9 | 10707 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `reach_south.py` | `realm_pois_deep_south.gd` |
| 329 | `aaa/chanter.glb` | 2368 | 0.7 (0.7) | 0 | 2.8 | 844 | 0 | 8.6 | CLEAN | CLEAN |  | `biped_robed.py`, `grunt_build.py` | `family_voices.gd`, `ascended_warden.gd` |
| 330 | `props/lore_wall_c_p.glb` | 456 | 0.5 (6.9) | 0 | 3.5 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 331 | `props/lore_flag_b.glb` | 120 | 0.0 (0.0) | 0 | 5.0 | 0 | 0 | 1.0 | CLEAN | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd`, `realm_waymarks.gd` |
| 332 | `props/lore_wall_c_m.glb` | 456 | 0.5 (6.9) | 0 | 3.5 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 333 | `necro_mausoleum.glb` | 10206 | 0.1 (2.8) | 0 | 4.9 | 3810 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `necro_mausoleum.py` | `realm_pois_doubled_realm.gd` |
| 334 | `props/wayside_fire_ring_c.glb` | 1668 | 0.3 (2.4) | 0 | 4.1 | 18 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/fires.py` | `wonder_dress.gd` |
| 335 | `props/quarry_block.glb` | 328 | 0.0 (0.0) | 0 | 4.9 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 336 | `props/sig_string_poles.glb` | 568 | 0.0 (3.6) | 0 | 4.9 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 337 | `props/sig_wind_flag.glb` | 288 | 0.0 (3.9) | 0 | 4.9 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 338 | `cottages/cottage_south.glb` | 4725 | 0.4 (0.4) | 0 | 3.7 | 1743 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 339 | `wonders/watchers_west_far.glb` | 1079 | 0.1 (1.5) | 0 | 2.2 | 367 | 1 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | FLOATING | un-cut (authored geometry back) | `wonder_watchers.py` | - |
| 340 | `wonders/watchers_east_far.glb` | 1079 | 0.1 (1.5) | 0 | 2.2 | 367 | 1 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | FLOATING | un-cut (authored geometry back) | `wonder_watchers.py` | - |
| 341 | `aaa/wretch.glb` | 2044 | 0.7 (0.7) | 0 | 2.6 | 226 | 0 | 8.8 | CLEAN | CLEAN |  | `biped_flesh.py`, `biped_review.py` | `boot_diag.gd`, `fight_bench.gd` |
| 342 | `props/sig_sluice_wheel.glb` | 696 | 0.0 (6.0) | 0 | 4.6 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 343 | `props/lore_bench.glb` | 432 | 0.0 (2.1) | 0 | 4.6 | 16 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd`, `lore_models.gd` |
| 344 | `bosses/vb_anchoress.glb` | 9303 | 0.2 (0.5) | 0 | 4.0 | 1379 | 0 | 10.0 | INVERTED | CLEAN | winding mend (skinned) | `aaa_bosses/anchoress.py`, `vb_anchoress.py` | `anchoress.gd`, `boss_kit.gd` |
| 345 | `titan_warden_l.glb` | 3544 | 0.0 (7.3) | 0 | 4.4 | 648 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | `titan_gates.gd` |
| 346 | `props/lore_wheel.glb` | 832 | 0.0 (0.9) | 0 | 4.4 | 8 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd`, `roadside_tableaux.gd` |
| 347 | `props/hw_shrine.glb` | 1096 | 1.2 (16.1) | 0 | 0.7 | 70 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_hearth.py` | `hearthward.gd`, `hearthward_pieces.gd` |
| 348 | `props/crate.glb` | 290 | 0.1 (0.8) | 0 | 4.1 | 164 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `props_square.py` | `cine_lib_story.gd`, `rares.gd` |
| 349 | `titan_warden_r.glb` | 3614 | 0.0 (7.6) | 0 | 4.3 | 676 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | `titan_gates.gd` |
| 350 | `props/hw_forge.glb` | 4276 | 0.4 (10.1) | 0 | 3.0 | 202 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_hearth.py` | `village.gd`, `hearthward.gd` |
| 351 | `props/wayside_grave_aldo.glb` | 1466 | 1.1 (4.5) | 0 | 1.1 | 48 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/graves.py` | `scenes.gd` |
| 352 | `props/lamp_street.glb` | 888 | 0.0 (3.3) | 0 | 4.1 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_works.py` | `site_west_marches.gd`, `lamp.gd` |
| 353 | `landmarks/falling_mountain.glb` | 24401 | 1.1 (1.1) | 0 | 0.6 | 75 | 0 | 0.0 | CLEAN | CLEAN |  | `landmark_falling_mountain.py`, `reduce_lib.py` | `falling_mountain.gd`, `landmark_sites.gd` |
| 354 | `oss_ground.glb` | 19591 | 0.6 (1.4) | 0 | 2.2 | 1681 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `oss_ground.py` | `oss_ground_data.gd`, `ossuary_ground.gd` |
| 355 | `aaa/quiller.glb` | 2502 | 0.4 (0.4) | 0 | 2.8 | 1102 | 0 | 7.8 | CLEAN | CLEAN |  | `biped_bone.py`, `grunt_build.py` | `family_voices.gd`, `boss_look.gd` |
| 356 | `loot_props.glb` | 7009 | 0.0 (1.4) | 0 | 4.0 | 309 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `loot_props.py` | `loot_model.gd` |
| 357 | `grunt_spitter.glb` | 2072 | 0.3 (0.3) | 0 | 2.9 | 1742 | 0 | 10.0 | CLEAN | CLEAN |  | none | `grunt_model.gd` |
| 358 | `props/prop_pot_hearth.glb` | 356 | 0.0 (30.3) | 0 | 3.9 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd`, `site_props_more.gd` |
| 359 | `props/lore_saint_2.glb` | 899 | 0.0 (0.0) | 0 | 3.8 | 237 | 0 | 10.0 | CLEAN | CLEAN |  | none | `room_props.gd` |
| 360 | `props/camp_log.glb` | 104 | 0.0 (0.0) | 0 | 3.8 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `props_camp.py` | `folk_roles.gd`, `folk_stage.gd` |
| 361 | `props/prop_cauldron.glb` | 580 | 0.0 (27.4) | 0 | 3.8 | 0 | 0 | 0.0 | INVERTED | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd` |
| 362 | `props/lore_site_rubble_b.glb` | 80 | 1.2 (1.2) | 0 | 0.0 | 26 | 0 | 1.5 | CLEAN | CLEAN |  | none | `site_props.gd` |
| 363 | `props/wayside_clamp.glb` | 1486 | 0.6 (1.1) | 0 | 1.9 | 116 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `easy/fires.py` | `wayside_build.gd` |
| 364 | `props/hk_landing.glb` | 278 | 0.0 (3.4) | 0 | 3.6 | 40 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 365 | `props/lamp_niche.glb` | 401 | 0.1 (32.2) | 0 | 3.2 | 78 | 0 | 0.9 | WHITE/CUT-DAMAGED/OPEN/FLOATING | CLEAN | REBUILT from source (whole, COLOR_0 right), niche back closed | `props_lamps.py` | `room_props.gd`, `lamp.gd` |
| 366 | `r37_south_oak.glb` | 61291 | 0.4 (0.4) | 0 | 2.2 | 3168 | 0 | 0.0 | CLEAN | CLEAN |  | `r37_south.py` | `oak_hollow_glow.gd`, `south_marches_kit.gd` |
| 367 | `props/lore_grave_1.glb` | 80 | 0.7 (0.7) | 0 | 1.2 | 70 | 0 | 3.4 | CLEAN | CLEAN |  | none | - |
| 368 | `props/carved_block.glb` | 488 | 0.0 (0.0) | 0 | 3.5 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `wonder_dress.gd` |
| 369 | `r37_plinth.glb` | 19340 | 0.1 (6.5) | 0 | 3.3 | 70 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_hierarch.gd` |
| 370 | `robe_hood.glb` | 726 | 0.0 (0.0) | 0 | 3.4 | 180 | 0 | 4.5 | CLEAN | CLEAN |  | none | `boot_diag.gd`, `default_loadout.gd` |
| 371 | `props/sig_lantern_pole.glb` | 408 | 0.0 (2.6) | 0 | 3.4 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd`, `realm_waymarks.gd` |
| 372 | `props/lore_cairn_stack.glb` | 240 | 1.1 (1.1) | 0 | 0.0 | 128 | 0 | 1.3 | CLEAN | CLEAN |  | none | `lore_kit.gd`, `realm_vistas.gd` |
| 373 | `props/hidden_find_mound.glb` | 246 | 0.0 (0.0) | 0 | 3.3 | 14 | 0 | 0.0 | CLEAN | CLEAN | winding + face-out mend | `props_rooms.py` | - |
| 374 | `props/lore_wall_cope.glb` | 60 | 0.0 (0.0) | 0 | 3.3 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `lore_models.gd` |
| 375 | `grunt_ossuant.glb` | 6556 | 0.5 (0.5) | 0 | 1.6 | 4313 | 0 | 5.0 | CLEAN | CLEAN |  | none | `grunt_model.gd` |
| 376 | `aaa/wanderer.glb` | 20163 | 0.4 (0.4) | 0 | 2.0 | 5782 | 0 | 3.1 | CLEAN | CLEAN |  | `aaa/wanderer_acts.py`, `aaa/wanderer_anim.py` | `events.gd`, `input_setup.gd` |
| 377 | `props/prop_cradle.glb` | 396 | 0.0 (0.0) | 0 | 3.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 378 | `robe_torso.glb` | 5836 | 0.0 (0.0) | 0 | 2.9 | 376 | 0 | 4.5 | CLEAN | CLEAN |  | none | `boot_diag.gd`, `default_loadout.gd` |
| 379 | `props/ss_tower.glb` | 4700 | 0.8 (9.4) | 0 | 0.4 | 1600 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `secret_sites.py` | `site_rim.gd` |
| 380 | `props/hk_lantern.glb` | 314 | 0.0 (5.6) | 0 | 2.9 | 24 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `hollow_king_props.py` | `hollow_king.gd` |
| 381 | `reach_w_keep.glb` | 187778 | 0.1 (9.7) | 0 | 2.6 | 63632 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `reach_west.py` | `west_reach_greyfell.gd` |
| 382 | `props/prop_brazier.glb` | 3256 | 0.0 (0.0) | 0 | 2.9 | 88 | 0 | 0.0 | WHITE | CLEAN | colour slot swapped | `prop_brazier.py` | `deep_halls.gd` |
| 383 | `props/fingerpost.glb` | 142 | 0.0 (1.9) | 0 | 2.8 | 4 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_market.py` | `realm_waymarks.gd`, `signposts.gd` |
| 384 | `oss_abbey.glb` | 16368 | 0.0 (0.0) | 0 | 0.8 | 1976 | 1 | 1.0 | FLOATING | FLOATING | un-cut (authored geometry back) | `oss_abbey.py` | `oss_abbey_data.gd`, `ossuary_ground.gd` |
| 385 | `landmarks/moonbridge_ring.glb` | 338 | 0.5 (0.5) | 0 | 1.2 | 106 | 0 | 0.0 | CLEAN | CLEAN |  | `landmark_moonbridge.py` | `landmark_sites.gd`, `moonbridge.gd` |
| 386 | `salt_stack.glb` | 2343 | 0.4 (11.5) | 0 | 1.5 | 165 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `polish_salt.py` | `east_works_kit.gd` |
| 387 | `props/inn_sign.glb` | 300 | 0.0 (0.0) | 0 | 2.7 | 0 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `props_square.py` | `realm_pois_west_marches.gd`, `tavern.gd` |
| 388 | `props/sig_pipe.glb` | 184 | 0.9 (0.9) | 0 | 0.0 | 148 | 0 | 1.2 | CLEAN | CLEAN |  | none | - |
| 389 | `dwarf_patron_b.glb` | 558 | 0.0 (0.0) | 0 | 2.7 | 20 | 0 | 8.3 | CLEAN | CLEAN |  | none | - |
| 390 | `props/lore_rubble_c_m.glb` | 78 | 0.0 (0.0) | 0 | 2.6 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `weather_litter.gd` |
| 391 | `props/sig_saltheap.glb` | 540 | 0.0 (12.1) | 0 | 2.6 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `site_props.gd` |
| 392 | `props/sig_scarecrow.glb` | 864 | 0.0 (1.1) | 0 | 2.5 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | - |
| 393 | `props/lore_rubble_c_p.glb` | 78 | 0.0 (0.0) | 0 | 2.6 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `weather_litter.gd`, `room_props.gd` |
| 394 | `brazier.glb` | 3642 | 0.0 (0.0) | 0 | 2.6 | 106 | 0 | 1.0 | CLEAN | CLEAN |  | `brazier_hero.py`, `prop_brazier.py` | `events.gd`, `light_grid.gd` |
| 395 | `props/lamp_hang.glb` | 308 | 0.0 (2.1) | 4 | 1.3 | 24 | 0 | 0.9 | WHITE/CUT-DAMAGED/OPEN | CLEAN | REBUILT from source (whole, COLOR_0 right) | `props_lamps.py` | `room_props.gd`, `lamp.gd` |
| 396 | `sleeper_hearths.glb` | 4806 | 0.8 (8.5) | 0 | 0.2 | 430 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `polish_hearths.py` | `the_sleeper.gd` |
| 397 | `dwarf_patron_a.glb` | 598 | 0.0 (0.0) | 0 | 2.5 | 20 | 0 | 8.3 | CLEAN | CLEAN |  | none | - |
| 398 | `cottages/cottage_reed.glb` | 5899 | 0.0 (0.0) | 0 | 2.5 | 2845 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 399 | `props/lore_grave_0.glb` | 118 | 0.0 (0.0) | 0 | 2.5 | 8 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | - |
| 400 | `props/lore_flag2_b.glb` | 120 | 0.0 (0.0) | 0 | 2.5 | 0 | 0 | 1.0 | CLEAN | CLEAN | un-cut (authored geometry back) | none | `site_props.gd` |
| 401 | `robe_sleeve.glb` | 688 | 0.0 (0.0) | 0 | 2.5 | 26 | 0 | 4.5 | CLEAN | CLEAN |  | none | `boot_diag.gd`, `default_loadout.gd` |
| 402 | `dwarf_patron_c.glb` | 610 | 0.0 (0.0) | 0 | 2.5 | 20 | 0 | 8.3 | CLEAN | CLEAN |  | none | - |
| 403 | `aaa/cinder_caster.glb` | 2796 | 0.4 (0.4) | 0 | 1.4 | 1180 | 0 | 7.2 | CLEAN | CLEAN |  | `biped_smith.py`, `grunt_build.py` | `boss_look.gd`, `cinder_caster.gd` |
| 404 | `reach_s_arches.glb` | 11788 | 0.0 (2.3) | 0 | 2.4 | 8 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `reach_south.py` | `realm_pois_deep_south.gd` |
| 405 | `props/tavern_chair.glb` | 248 | 0.0 (5.1) | 0 | 2.4 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `realm_pois_west_marches.gd` |
| 406 | `r37_weir.glb` | 164 | 0.0 (0.0) | 0 | 2.4 | 38 | 0 | 1.0 | CLEAN | CLEAN |  | `r37_west.py` | `realm_pois_west_marches.gd` |
| 407 | `props/prop_rug_round.glb` | 896 | 0.0 (0.0) | 0 | 2.2 | 0 | 0 | 0.0 | CLEAN | CLEAN | winding + face-out mend | `props_rooms.py` | `room_props.gd` |
| 408 | `vista_beacon.glb` | 51196 | 0.1 (0.4) | 0 | 2.0 | 9674 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `vista_beacon.py` | `quest_chains_far_reaches_south.gd`, `beacon_fire.gd` |
| 409 | `wonder_cave_mouth.glb` | 500 | 0.3 (0.3) | 0 | 1.2 | 0 | 0 | 10.0 | CLEAN | CLEAN |  | `wonder_caves.py` | `caves.gd` |
| 410 | `props/crate_broken.glb` | 288 | 0.0 (13.4) | 0 | 2.1 | 62 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `room_sets.gd` |
| 411 | `flora/ground_heather.glb` | 46 | 0.0 (0.0) | 0 | 0.0 | 92 | 1 | 0.0 | FLOATING | FLOATING | EXCEPTION another agent (flora); leaf cards float by design | none | - |
| 412 | `robe_bracer.glb` | 1432 | 0.0 (0.0) | 0 | 2.0 | 24 | 0 | 4.5 | CLEAN | CLEAN |  | none | `default_loadout.gd` |
| 413 | `props/log_seat.glb` | 198 | 0.0 (0.0) | 0 | 2.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 414 | `wonder_sleeper.glb` | 10999 | 0.2 (0.2) | 0 | 1.1 | 21 | 0 | 10.0 | CLEAN | CLEAN |  | `wonder_sleeper.py` | `the_sleeper.gd` |
| 415 | `vista_milestone.glb` | 2452 | 0.1 (0.1) | 0 | 1.5 | 54 | 0 | 4.9 | CLEAN | CLEAN |  | `vista_milestone.py` | `realm_pois_west_reach.gd` |
| 416 | `robe_peak.glb` | 272 | 0.0 (0.0) | 0 | 1.8 | 0 | 0 | 4.5 | CLEAN | CLEAN |  | none | `default_loadout.gd` |
| 417 | `flora/ground_roots.glb` | 60 | 0.0 (0.0) | 0 | 1.7 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 418 | `props/barrel_tipped.glb` | 384 | 0.5 (7.1) | 0 | 0.0 | 96 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `room_sets.gd` |
| 419 | `props/wayside_grave_pilgrim.glb` | 440 | 0.0 (0.1) | 0 | 1.6 | 0 | 0 | 1.0 | CUT-DAMAGED/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/graves.py` | `road.gd`, `roadside_tableaux.gd` |
| 420 | `props_w2/village_lamps.glb` | 3600 | 0.0 (6.7) | 0 | 1.6 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/lamps.py` | `village_props.gd` |
| 421 | `vista_beacon_far.glb` | 40 | 0.5 (0.5) | 0 | 0.0 | 14 | 0 | 3.5 | CLEAN | CLEAN |  | `vista_beacon.py` | `vista_places.gd` |
| 422 | `rocks/slabs.glb` | 1446 | 0.0 (0.0) | 0 | 1.5 | 0 | 0 | 9.8 | CLEAN | CLEAN |  | `rocks/rock_families.py`, `rocks/rock_look.py` | `kit.gd`, `pages.gd` |
| 423 | `props/firewood.glb` | 376 | 0.5 (4.0) | 0 | 0.0 | 240 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `props_square.py` | `folk_stage.gd`, `room_props.gd` |
| 424 | `props/lore_grave_3.glb` | 422 | 0.0 (45.7) | 0 | 1.4 | 72 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 425 | `cairn.glb` | 240 | 0.5 (0.5) | 0 | 0.0 | 52 | 0 | 1.1 | CLEAN | CLEAN |  | `props_stones.py`, `rocks/rock_families.py` | `score_director.gd`, `anchoress.gd` |
| 426 | `props/lore_fence_post_b.glb` | 76 | 0.0 (0.0) | 0 | 1.3 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `lore_models.gd` |
| 427 | `props/ss_oak.glb` | 11000 | 0.4 (0.4) | 0 | 0.1 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `secret_oak.py`, `secret_sites.py` | `site_wood.gd` |
| 428 | `props_w2/summit_mage.glb` | 26792 | 0.0 (1.1) | 0 | 1.2 | 372 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `props_w2/summit_mage.py` | `mage_statue.gd` |
| 429 | `aaa/spitter.glb` | 2269 | 0.2 (0.2) | 0 | 0.5 | 1143 | 0 | 7.4 | CLEAN | CLEAN |  | `biped_flesh.py`, `grunt_build.py` | `fight_bench.gd`, `boss_look.gd` |
| 430 | `props/barrel.glb` | 368 | 0.4 (2.7) | 0 | 0.0 | 144 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `horse_build.py`, `horse_kit.py` | `village.gd`, `village_east_marches.gd` |
| 431 | `props/prop_toy_horse.glb` | 708 | 0.0 (0.0) | 0 | 1.1 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `props_rooms.py` | `room_props.gd` |
| 432 | `props/wayside_fire_ring_b.glb` | 1524 | 0.4 (2.7) | 0 | 0.0 | 18 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/fires.py` | `roadside_tableaux.gd`, `wonder_dress.gd` |
| 433 | `props/sig_helmet_cairn.glb` | 836 | 0.0 (12.9) | 0 | 1.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd` |
| 434 | `props/lore_saint_3.glb` | 8999 | 0.0 (0.1) | 0 | 1.0 | 65 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `room_props.gd` |
| 435 | `r37_statue_far.glb` | 1714 | 0.2 (0.6) | 0 | 0.3 | 550 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_hierarch.gd` |
| 436 | `grunt_leaper.glb` | 2984 | 0.1 (0.1) | 0 | 0.7 | 5290 | 0 | 10.0 | CLEAN | CLEAN |  | `quad_leaper.py`, `quad_review.py` | `grunt_model.gd` |
| 437 | `props/sig_windbreak.glb` | 656 | 0.3 (1.6) | 0 | 0.0 | 258 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 438 | `wonders/sky_chain_link.glb` | 400 | 0.0 (0.0) | 0 | 0.8 | 0 | 0 | 8.4 | CLEAN | CLEAN |  | `wonder_sky_chain.py` | `sky_chain.gd` |
| 439 | `cottages/cottage_harrow_far.glb` | 248 | 0.2 (0.2) | 0 | 0.0 | 206 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 440 | `rocks/cliffs.glb` | 4516 | 0.0 (0.0) | 0 | 0.6 | 0 | 0 | 10.0 | CLEAN | CLEAN |  | `rocks/rock_families.py`, `rocks/rock_look.py` | `village.gd`, `ambience.gd` |
| 441 | `r37_statue.glb` | 44104 | 0.1 (0.1) | 0 | 0.5 | 12 | 0 | 1.0 | FLOATING | CLEAN | un-cut (authored geometry back) | `r37_west.py` | `realm_pois_hierarch.gd` |
| 442 | `landmarks/falling_mountain_far.glb` | 1600 | 0.0 (0.0) | 0 | 0.5 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `landmark_falling_mountain.py`, `reduce_lib.py` | `falling_mountain.gd` |
| 443 | `props/lore_saint_1.glb` | 8999 | 0.0 (0.0) | 0 | 0.6 | 79 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `room_props.gd` |
| 444 | `props/sig_boat_hull.glb` | 1360 | 0.0 (7.8) | 0 | 0.6 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `explore_sites.gd`, `waterworks.gd` |
| 445 | `vista_cairn_tower.glb` | 87296 | 0.0 (1.4) | 0 | 0.6 | 19760 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `vista_cairn_tower.py` | `realm_pois_east_reach.gd` |
| 446 | `props/hidden_clue_stones.glb` | 240 | 0.1 (0.1) | 0 | 0.0 | 6 | 0 | 1.4 | CLEAN | CLEAN |  | `easy/hidden_clues.py` | `hidden_finds.gd` |
| 447 | `props/sig_grave_mound.glb` | 1066 | 0.0 (3.2) | 0 | 0.4 | 36 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 448 | `props/bar_shelf_b.glb` | 1832 | 0.0 (0.0) | 0 | 0.4 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `realm_pois_west_marches.gd` |
| 449 | `found_block.glb` | 576 | 0.0 (3.9) | 0 | 0.3 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `polish_blocks.py` | `found_blocks.gd`, `realm_pois_east_marches.gd` |
| 450 | `props/yard_fence_wattle.glb` | 1862 | 0.1 (0.1) | 0 | 0.0 | 98 | 0 | 1.0 | CLEAN | CLEAN |  | `easy/fences.py` | `settlement_yards_more.gd` |
| 451 | `props/bar_shelf.glb` | 1960 | 0.0 (0.0) | 0 | 0.4 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | `props_square.py` | `room_props.gd`, `realm_pois_west_marches.gd` |
| 452 | `props/site_bucket_b.glb` | 594 | 0.0 (5.8) | 0 | 0.3 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd` |
| 453 | `props/site_bucket_a.glb` | 594 | 0.0 (2.4) | 0 | 0.3 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/site_clutter.py` | `site_props.gd` |
| 454 | `life/fox.glb` | 6422 | 0.0 (0.0) | 16 | 0.1 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wild_animals.py` | `pets.gd`, `life_beast_mesh.gd` |
| 455 | `props/chain_link.glb` | 140 | 0.1 (0.1) | 0 | 0.0 | 10 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `wonder_dress.gd`, `sky_chain.gd` |
| 456 | `toad.glb` | 13136 | 0.0 (0.0) | 0 | 0.2 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 457 | `props/wayside_fire_ring_a.glb` | 1284 | 0.0 (0.0) | 0 | 0.2 | 18 | 0 | 1.0 | CLEAN | CLEAN |  | `easy/fires.py` | `wonder_dress.gd` |
| 458 | `reach_w_shrine.glb` | 5808 | 0.1 (18.5) | 0 | 0.1 | 496 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `reach_west_shrine.py` | `west_reach_greyfell.gd` |
| 459 | `props/sig_carved_stone.glb` | 376 | 0.1 (12.3) | 0 | 0.0 | 24 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 460 | `rocks/boulders.glb` | 1610 | 0.0 (0.0) | 0 | 0.2 | 0 | 0 | 9.8 | CLEAN | CLEAN |  | `rocks/rock_families.py`, `rocks/rock_look.py` | `gather_node.gd`, `site_wood.gd` |
| 461 | `rocks/basalt.glb` | 1218 | 0.0 (0.0) | 0 | 0.2 | 0 | 0 | 5.5 | CLEAN | CLEAN |  | `rift_kit.py`, `rift_lib.py` | `gather_node.gd`, `weather_litter.gd` |
| 462 | `vista_barrow.glb` | 1708 | 0.0 (0.0) | 0 | 0.1 | 112 | 0 | 10.0 | CLEAN | CLEAN |  | `vista_barrow.py` | `realm_pois_west_reach.gd` |
| 463 | `cottages/cottage_cobb_far.glb` | 284 | 0.0 (0.0) | 0 | 0.0 | 230 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 464 | `props/lore_rubble_b_p.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | `weather_litter.gd`, `room_props.gd` |
| 465 | `props/sig_fallen_arch.glb` | 220 | 0.0 (11.4) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 466 | `props/ss_block_c.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 2.3 | CLEAN | CLEAN |  | `secret_sites.py` | - |
| 467 | `flora/ground_glowcap.glb` | 360 | 0.0 (0.0) | 0 | 0.0 | 48 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 468 | `props/wall_pier.glb` | 84 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | `props_market.py` | `hearthward_square.gd`, `wayside_kit.gd` |
| 469 | `props/yard_goose_b.glb` | 240 | 0.0 (0.0) | 0 | 0.0 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 470 | `rocks/stones.glb` | 310 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 7.4 | CLEAN | CLEAN |  | `cairn_field.py`, `rocks/rock_families.py` | `anchoress.gd`, `hierarch_voice.gd` |
| 471 | `props/wall_low.glb` | 264 | 0.0 (17.5) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_market.py` | `hearthward_square.gd`, `wayside_kit.gd` |
| 472 | `props/yard_hurdles.glb` | 2576 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | `easy/fences.py` | `settlement_yards_more.gd` |
| 473 | `life/stag.glb` | 6496 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wild_animals.py` | `cue_bank.gd`, `cue_router.gd` |
| 474 | `stair_platform.glb` | 52 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 475 | `props/root_knot.glb` | 192 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `wonder_dress.gd` |
| 476 | `props/lore_rubble_a_m.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | `weather_litter.gd` |
| 477 | `props/lore_field_d_p.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 478 | `aaa/anim_humanoid.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `aaa_anim.py` | `aaa_clips.gd`, `wanderer_clip_spec.gd` |
| 479 | `props/yard_fence_post_rail.glb` | 1752 | 0.0 (10.0) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/fences.py` | `settlement_yards_more.gd` |
| 480 | `props/ss_block_b.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 4 | 0 | 2.3 | CLEAN | CLEAN |  | `secret_sites.py` | - |
| 481 | `husk_head.glb` | 120 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 3.4 | CLEAN | CLEAN |  | none | `boot_diag.gd` |
| 482 | `props/yard_sheep_a.glb` | 382 | 0.0 (0.0) | 0 | 0.0 | 40 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 483 | `props/market_cross.glb` | 680 | 0.0 (7.5) | 0 | 0.0 | 4 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `props_market.py` | `hearthward_square.gd`, `realm_waymarks.gd` |
| 484 | `life/boar.glb` | 6614 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wild_animals.py` | `input_setup.gd`, `settings.gd` |
| 485 | `props/lore_fence_post.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `lore_kit.gd`, `lore_models.gd` |
| 486 | `flora/ground_fern.glb` | 52 | 0.0 (0.0) | 0 | 0.0 | 78 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 487 | `props/yard_pig_b.glb` | 370 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 488 | `titan_kerb.glb` | 308 | 0.0 (5.3) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_titans.py` | `titan_gates.gd` |
| 489 | `props/hidden_clue_ribbon.glb` | 118 | 0.0 (0.0) | 0 | 0.0 | 30 | 0 | 1.0 | CLEAN | CLEAN | un-cut (authored geometry back); winding + face-out mend | `easy/hidden_clues.py` | `hidden_finds.gd` |
| 490 | `props/sig_column_stub.glb` | 1120 | 0.0 (7.0) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 491 | `props/lore_field_a_m.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 492 | `props/lore_rubble_d_p.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | - |
| 493 | `flora/ground_litter.glb` | 6 | 0.0 (0.0) | 0 | 0.0 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 494 | `husk_torso.glb` | 120 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 3.4 | CLEAN | CLEAN |  | none | `boot_diag.gd` |
| 495 | `props/lore_fence_rail.glb` | 44 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `lore_kit.gd`, `lore_models.gd` |
| 496 | `props/lore_field_c_m.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 497 | `props/ss_plank_a.glb` | 92 | 0.0 (6.5) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `secret_sites.py` | - |
| 498 | `cairn_field.glb` | 9553 | 0.0 (0.0) | 0 | 0.0 | 15 | 0 | 1.0 | CLEAN | CLEAN |  | `cairn_field.py` | `realm_pois_east_reach.gd` |
| 499 | `upward_falls_far.glb` | 192 | 0.0 (8.5) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `wonder_upward_falls.py` | `upward_falls.gd` |
| 500 | `props/rope_seg.glb` | 132 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `wonder_dress.gd` |
| 501 | `props/lore_field_b_p.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 502 | `props/quest_lantern.glb` | 246 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `quest_props.py` | - |
| 503 | `props/lore_site_rubble2_b.glb` | 120 | 0.0 (7.4) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `site_props.gd` |
| 504 | `props/moor_windbreak.glb` | 560 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 505 | `props/sack_open.glb` | 160 | 0.0 (0.0) | 0 | 0.0 | 16 | 0 | 1.0 | CLEAN | CLEAN | un-cut (authored geometry back); winding + face-out mend | `props_square.py` | `room_props.gd`, `room_sets.gd` |
| 506 | `props/bell_mould.glb` | 620 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd`, `casting_pits.gd` |
| 507 | `props/lore_rubble_b_m.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | - |
| 508 | `life/deer.glb` | 7784 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wild_animals.py` | `boss_kit.gd`, `enemy_body.gd` |
| 509 | `props/sig_cairn_stack.glb` | 2024 | 0.0 (11.9) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | `roadside_tableaux.gd` |
| 510 | `props/sig_fungus_ring.glb` | 432 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `explore_sites.gd`, `realm_waymarks.gd` |
| 511 | `props/lore_site_rubble2_a.glb` | 100 | 0.0 (6.0) | 0 | 0.0 | 0 | 0 | 1.0 | OPEN | CLEAN | un-cut (authored geometry back); winding + face-out mend | none | `site_props.gd` |
| 512 | `props/sig_bell_half.glb` | 2324 | 0.0 (4.9) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 513 | `life/dog.glb` | 1370 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `pets.py` | `quad_rig.gd`, `gather.gd` |
| 514 | `wretch_torso.glb` | 160 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 3.8 | CLEAN | CLEAN |  | none | `boot_diag.gd` |
| 515 | `props/ox_skull.glb` | 218 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `roadside_tableaux.gd` |
| 516 | `props/bracket_fungus.glb` | 198 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `wonder_secondaries.py` | `hollow_king.gd` |
| 517 | `rocks/cairns.glb` | 636 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 9.4 | CLEAN | CLEAN |  | `rocks/rock_families.py`, `rocks/rock_look.py` | `score_director.gd`, `anchoress.gd` |
| 518 | `props/sig_scorch_post.glb` | 90 | 0.0 (16.9) | 0 | 0.0 | 0 | 0 | 1.0 | OPEN | CLEAN | un-cut (authored geometry back) | none | - |
| 519 | `props/ss_plank_b.glb` | 92 | 0.0 (7.6) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `secret_sites.py` | - |
| 520 | `props/sig_charcoal_clamp.glb` | 560 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | - |
| 521 | `stair_column.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 16 | 0 | 1.2 | CLEAN | CLEAN |  | none | - |
| 522 | `props/ss_plank_c.glb` | 92 | 0.0 (8.7) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `secret_sites.py` | - |
| 523 | `anchor_cairn.glb` | 5328 | 0.0 (12.9) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `wonder_hermit.py` | `realm_pois_east_marches.gd` |
| 524 | `props/tavern_tap.glb` | 134 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `tavern.gd` |
| 525 | `props/lore_rubble_a_p.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | `weather_litter.gd`, `room_props.gd` |
| 526 | `gauntlet.glb` | 420 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED | CLEAN | un-cut (authored geometry back) | none | `boot_diag.gd`, `gauntlet_piece.gd` |
| 527 | `props/lore_field_d_m.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 528 | `props/camp_firepit.glb` | 876 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `village_props_models.py` | `village_props.gd` |
| 529 | `flora/ground_moss.glb` | 6 | 0.0 (0.0) | 0 | 0.0 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 530 | `grunt_burrower.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 10.0 | CLEAN | CLEAN |  | `quad_burrower.py` | `grunt_model.gd` |
| 531 | `grunt_crawler.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 5.0 | CLEAN | CLEAN |  | `quad_crawler.py` | `grunt_model.gd` |
| 532 | `props/lore_headstone_rough.glb` | 102 | 0.0 (17.1) | 0 | 0.0 | 8 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd`, `settlement_yards.gd` |
| 533 | `props/yard_pig_a.glb` | 370 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 534 | `flora/ground_cinders.glb` | 240 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 535 | `stair_step.glb` | 140 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.0 | CLEAN | CLEAN |  | none | `boot_diag.gd` |
| 536 | `props/wayside_grave_cairn.glb` | 1656 | 0.0 (3.3) | 0 | 0.0 | 28 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | `easy/graves.py` | `road.gd` |
| 537 | `flora/ground_flowers.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 80 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 538 | `props/ss_block_a.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 2.3 | CLEAN | CLEAN |  | `secret_sites.py` | - |
| 539 | `aaa/anim_wanderer.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `aaa_wanderer_clips.py` | `aaa_clip_data_own.gd`, `wanderer_clip_spec.gd` |
| 540 | `props/yard_pen.glb` | 1872 | 0.0 (10.5) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | `easy/fences.py` | `settlement_yards.gd` |
| 541 | `props/yard_sheep_b.glb` | 382 | 0.0 (0.0) | 0 | 0.0 | 40 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 542 | `props/sig_leaning_pillar.glb` | 1204 | 0.0 (12.5) | 0 | 0.0 | 0 | 0 | 1.0 | CUT-DAMAGED/OPEN/FLOATING | CLEAN | un-cut (authored geometry back) | none | - |
| 543 | `grunt_mite.glb` | 80 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 5.0 | CLEAN | CLEAN |  | `quad_mite.py` | `grunt_model.gd` |
| 544 | `props/chop_block.glb` | 294 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `village_props.gd`, `hearthward.gd` |
| 545 | `props/sack.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 22 | 0 | 4.8 | CLEAN | CLEAN |  | `props_square.py` | `rares.gd`, `folk_poses.gd` |
| 546 | `props/lore_field_a_p.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 547 | `props/lore_rubble_d_m.glb` | 76 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 1.1 | CLEAN | CLEAN |  | none | `weather_litter.gd` |
| 548 | `flora/ground_ashdrift.glb` | 6 | 0.0 (0.0) | 0 | 0.0 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 549 | `props/yard_goose_a.glb` | 240 | 0.0 (0.0) | 0 | 0.0 | 12 | 0 | 0.0 | CLEAN | CLEAN |  | none | - |
| 550 | `props/lore_rune_stone.glb` | 118 | 0.0 (14.0) | 0 | 0.0 | 8 | 0 | 1.0 | CUT-DAMAGED/OPEN | CLEAN | un-cut (authored geometry back) | none | `lore_kit.gd` |
| 551 | `props/quest_mug.glb` | 370 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `quest_props.py` | - |
| 552 | `props/lore_site_rubble_a.glb` | 100 | 0.0 (6.5) | 0 | 0.0 | 0 | 0 | 1.0 | OPEN | CLEAN | un-cut (authored geometry back); winding + face-out mend | none | `site_props.gd` |
| 553 | `props/split_log.glb` | 24 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `kit_arch_props.py` | `village_props.gd` |
| 554 | `props/lore_field_c_p.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
| 555 | `life/cat.glb` | 1262 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 0.0 | CLEAN | CLEAN |  | `pets.py` | `input_setup.gd`, `settings.gd` |
| 556 | `props/lore_field_b_m.glb` | 40 | 0.0 (0.0) | 0 | 0.0 | 0 | 0 | 8.0 | CLEAN | CLEAN |  | none | - |
