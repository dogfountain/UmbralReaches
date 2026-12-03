# Collision audit of the drawn models, 1 Dec 2026

Luke: "far too many models I'm just able to walk through. Please actually do an audit of the models."

## How it was measured

`zz/collide_audit.gd` (on demand, not a test) boots `world/main.tscn` windowed (`tools/run_capture.sh`, `--no-merge
--no-static-draws --no-loading`: every mesh keeps its node, name and file), drains the RealmStream in the physics step, then:

- every visible `MeshInstance3D` and every MultiMesh instance (grass, leaves, reeds, shrubs, water, fire, glow, cards, cloth,
  rope, chains left out by node/material/shader name and alpha materials; far LODs left out) gets a trimesh **proxy** of its own
  drawn triangles in a private physics space;
- things under 0.35 m over their floor are stepped over and skipped; things hanging 1.5 m over everything are out of reach
  ("skipped");
- horizontal rays at 0.3 / 0.9 / 1.5 m over the floor cross each thing from four sides (three lanes, a lane every 0.6 m on wide
  things). A ray whose first proxy hit is this thing is a sample; it is **covered** when a collider on `Layers.WORLD | PROPS` stops
  it no more than 0.4 m past the drawn surface. Where not, the wanderer's own capsule (read off the Player) is stood just
  inside the surface: free is a confirmed **walk-in** point;
- **SOLID** >= 70 % covered, **NONE** < 15 %, else **PARTIAL**;
- every static collider on WORLD|PROPS (not the ground, not RealmBounds) is crossed the other way: a ray it stops first with no
  drawn proxy within 0.4 m is thin air; 70 %+ thin air is **INVISIBLE**.

Before = the same tree with `--no-prop-solids` (every new collider below off). Output: `shots/collide_audit/<tag>/groups.jsonl`
and `summary.txt` (before, after). Not covered: the Ossuary interior (AreaStreamer loads it only near the wanderer), things
moved at run time (folk, foes, the horse), and the Star Crater on one run (its script failed to parse mid-edit by another agent).

## Counts (placements; colliders for INVISIBLE)

| class | before | after |
|---|---|---|
| SOLID | 9,281 | 14,151 |
| PARTIAL | 1,558 | 922 |
| NONE (walk straight through) | 4,734 | 1,240 |
| INVISIBLE (blocks thin air) | 3,349 | 3,013 |

## Ranked groups (before, most placements first) and what was done

N/P/I = NONE / PARTIAL / INVISIBLE, before -> after.

| # | group (source <- placer) | N/P/I before -> after | what it is | placed from | fix |
|---|---|---|---|---|---|
| 1 | Flora stones in the turf, `stone0/1_{granite,chalk}` (12 batches) | 3,060/130/0 -> ~95/110/0; their new hulls 559 INVISIBLE of 2,385 | boulders 0.4-2 m in the open land | `core/world/realm/flora_emit.gd` stones loop (`_batch(... "stone")`, only `block`/`cairn` had a body) | each stone over 0.35 m gets its RockKit convex hull, basis baked in (as rift_rim's rocks) on the chunk's FloraBody; stones are no longer thinned by the detail level (`detail_one`: a hidden stone would be a wall of air) |
| 2 | Tree root/limb capsules `FloraBody [Capsule]` | 0/0/2,430 -> 0/0/1,769 | TreeBody's capsules round roots, flare and low limbs | `core/world/realm/tree_body.gd add()` | **left**: capsules are a deliberate envelope of irregular wood (7 of 10 rays touch the wood); 90 % of 24k are clean |
| 3 | `RockBody [ConvexPolygon]` under VistaPlaces | 0/0/422 -> 0/0/10 | the vista rocks' hulls | `rock_kit.gd spawn()` | none: the scan dropped those rocks' meshes by their mesh name (fixed in the scan for the last run; see after) |
| 4 | Charred logs in the Rift's burn, `ground_log` x2 | 40/403/0 -> 0/7/0 | felled trunks | `core/world/realm/rift_rim.gd _logs` (TreeBody.add made 0 shapes: log kinds have no "col") | a box of the drawn trunk, its thickness high |
| 5 | Flora logs `Flora_log_*` | 2/190/0 -> 0/1/0 | fallen logs | `flora_emit.gd` log box (sized from `spread`, held about half a log) | box from the trunk mesh's own extent |
| 6 | Saplings `sapling_0/1/2` | 77/242/0 -> 63/224/0 | young trees: a 3.5 m trunk cylinder, branches out to 1.5 m | `flora_emit.gd` | **left**: low branches are brushed through, as tree canopies |
| 7 | Ground roots `ground_roots` | 138/10/0 -> 110/19/0 | exposed root tangles to 3.9 m | `flora_emit.gd` (kind "roots": no body) | **left, open**: a box would block the arches between roots; needs a -colonly proxy in `tools/blender` (Blender session) |
| 8 | Yards' barrels and crates, headstones, pigs, pens, troughs | 140/8/0 -> 0/0/0 | modelled props in the settlement yards and every WonderKit prop | `core/world/realm/wonders/r39/wonder_kit.gd _commit_props` ("no collider, as the box crates had none") | `PropSolids.add_file`: the GLB's own `-colonly` shapes, else a box/cylinder of the parts; FinalSeat moves them with the instances |
| 9 | Site dress: breach stones and rubble, Saltmarket stalls, barrels, benches, carts, buckets | 210/12/0 -> 27/1/0 | the squares' and breaches' clutter | `core/world/realm/site_dress.gd _emit` ("no collision") | `PropSolids.add` per (zone, kind); not straw, leaves, flagstones, kindling, bones |
| 10 | Thousand Cairns heaps 01-03, 06 (no proxy) | 70/2/0 -> 0/0/0 | 0.7-1.8 m fieldstone heaps | `core/world/realm/realm_pois_east_reach.gd _cairn_field` (only 6 variants had a -colonly) | box/cylinder for the variants with no proxy |
| 11 | Hidden clue props (slab, blaze, lantern) | 53/3/0 -> 0/0/0 | the hidden finds' markers | `wonders/r39/hidden_finds.gd` via WonderKit props | as 8 |
| 12 | Lamps: the Siege Lines' roof cresset, the kept lamps (ferryman's post), free niches on plinths | 32/6/0 -> 3/6/0 | lamp bodies | `core/world/realm/lamps/lamp_places.gd` (`_pillar` skipped kept lamps; `_crown` and free niches had none) | the pillar for kept lamps, the crown and free niches |
| 13 | Rift scorch rocks under 1.1 m wide | 60/4/0 -> 9/0/0 | basalt clots 0.9-1.7 m tall | `rift_rim.gd _commit_rocks` (rule by width) | rule by height (0.5 m) |
| 14 | Lore barrels | in 8 | the lore kits' barrels | `core/world/realm/lore/lore_barrels.gd` ("no collider") | cylinder each, follows FinalSeat |
| 15 | Yard posts (washing, smith, stall, well, sweep) | in `Yards/Mesh_wood_big` | 2.2-2.9 m posts | `settlement_yards.gd`, `settlement_yards_more.gd` (`k.tube(..., false)`) | solid tubes |
| 16 | White Pans: the March Wall's fall (rubble heaps, fallen wall lengths, the breach stubs' broken tops) | 21/13/0 -> 0/0/0 | Luke's "I shouldn't be able to stand in here": sunk to the waist in tumbled slabs and low walls by the pans, (237-252, 253-290) | `core/world/realm/realm_pois_south_marches.gd _breach/_ruin/_stub` ("walk-through" by design) | `PropSolids.trimesh`: each piece's own triangles (climbed onto or walked round, the gaps between heaps still open) |
| 17 | The salt-works' kerbs and drying racks (`Kerbs`, `Racks`) | 61/25/0 -> 0/0/0 (8 rack boxes read INVISIBLE: the box fills the open frame) | the pans' kerbs and racks | `core/world/realm/east_works_kit.gd multi()` (no body; the `many()` pieces have their box tables) | `PropSolids.add` per batch |
| 18 | Reach towns' yard clutter (benches, sacks, ...) | in the outdoor scan's NOCOL (Fallowmere, Lastlight `Yard_bench`, `Yard_sack`) | | `core/world/realm/reach_towns_dress.gd` (boxes for five files only) | every prop knee-high and up |
| 19 | Crystal Crust spires | NOCOL in the outdoor scan; the wanderer tucked between spires | `Crystal_A/B` | `realm_pois_east_marches.gd _crust` (a 0.7-footprint box) | the spires' own triangles over the box (`PropSolids.trimesh`) |
| 20 | Anchorhold cells (Cell_Portal, Cell_Slit) and their floor niches | 9/7/0 -> 0/0/0; niches 12/14 -> 3/14 | hermit cells cut in the Crowns' face | `realm_pois_east_marches.gd _cells` (the slit had no body), `lamps/lamp_places.gd` cell niches | trimesh per cell; a 0.7 m pillar per niche |
| 21 | The south well's corbels | 16/0/0 -> 0/0/0 | stone brackets down the well | `realm_pois_south_marches.gd` (`Kit.put` only) | trimesh |
| 22 | Salt-works derricks, sluices, channels, flume bents | 11/21/0 -> 0/0/0 | the works' timber and stone pieces | `realm_pois_east_works.gd` + `east_works_kit.gd many()` (hand box tables `DERRICK_BOXES`, `SLUICE_BOXES`, `FLUME_BENT_BOXES` that missed parts) | the tables replaced by each piece's own triangles (`many(..., solid)`, trimesh on the derricks) |
| 23 | Wave-2 models with no -colonly | (Weirford's watch hut: 11 NONE) | `art/models/props_w2/*` placed by `W2Models.place` | `core/world/props_w2/w2_models.gd place()` | a model with no collision of its own collides with its LOD0 (not cloth, not light parts) |
| 24 | Ground roots | 138/10/0 -> 110/19/0 | root fans | `flora_emit.gd` | a 0.3-footprint cylinder to 1 m over each tangle knee-high and up; the rest are flat fans under 0.35 m over their own ground (probe at (-96.5, 53.3): free, the still shows fans flat on the turf) |

## Left, and why

- **Other agents' areas, listed not touched:** the saltworks' Flume_Bent, Derrick, Sluice_Gate, Channel_6 and Works_Hall
  (PARTIAL/NONE: hand box tables `_tbl(...)` that miss parts; `realm_pois_east_works.gd`), the Mere/Summit fire's ember_post and brazier
  (`SummitFire/EmberPost` 12 NONE; the brazier `Body`/`BrazierBody` read INVISIBLE where its cylinder is wider than the legs),
  the wayside bones (`Way/Mesh_bone_cm` 7 NONE), the Wardens' keeps, Star Crater.
- **Intended:** tree capsules (2), sapling and tree branches (6), shrubs, gorse, grass, reeds, mushrooms under 0.5 m,
  gathering plants, flagstones, cloth; the Thorn Henge's HedgeBody and menhir bodies and the Henge raid walls (puzzle walls over
  thorn cards and drawn stones the scan files as foliage); `RealmBounds`; TownBody posts at Lastlight (0.4 x 8 m: the gate
  posts' bodies over thin drawn posts with a soft-named banner).
- **The stones' hulls flagged INVISIBLE (590 of 2,500):** a scan artefact. The hulls are now the full convex hull of the drawn
  mesh (`create_convex_shape(true, false)`), and the count did not move; the capsule probe at a flagged one, (-157.8, 211.9), is
  blocked and its still (`shots/collide_audit/probe/probe_7.png`) shows the rock drawn there. The scan reads those batches'
  transforms from the renderer, which misplaces about a quarter of them.
  the outdoor scan's NOCOL list for the towns (`shots/hole_scan/o5/report.jsonl`: Weirford's and Fallowmere's building timbers and
  merged town chunks: faces 0.15-2 m up with no collider within 0.35 m, mostly eaves and the plinths' 0.2 m skirts on buildings
  whose -colonly does stop the wanderer: the watch hut's probe at its corner, (299.0, 276.2), is free a hand outside the skirt,
  `probe2/probe_3.png`); Fallowmere's stooks (straw, walked through by rule); camp dress (`camp_dress.gd _merge_props`: "no collision" so foes keep their
  patrol lines; 12 NONE after the stones); secret sites' planks and blocks (`Secrets/*/Planks_*`, `Blocks_*`: 20-28 NONE each,
  pieces of puzzles: each needs a look); the March Wall's rubble skirts and the south well's corbels (`r37_south_wall.glb`
  Rubble, `r37_south_well.glb` Corbel: GLBs with no -colonly for those nodes); the anchorhold cells' floor niches.

## The rule now

`core/world/realm/prop_solids.gd` is the one collider rule for drawn props: a GLB's own `-colonly` first; else a box (a
cylinder for a round footprint) of the drawn parts, 88 % of the footprint, full height, on `Layers.PROPS`; nothing under 0.35 m;
nothing for cloth, rope, rushes, crops, kindling, bones, fungus or an arch's opening; a prop over 4.5 m wide with no -colonly
gets nothing (a box would seal its doorway). FinalSeat moves each shape with its instance.

## Spot checks

Capsule probes (`--probe`, the wanderer's capsule at a before-run walk-in point) and stills, `shots/collide_audit/probe/`:

| group | point | after | still |
|---|---|---|---|
| Yards' crates | (-302.3, 124.7) | blocked by `Yards_-6_2/Solid_crate` | probe_2.png |
| Thousand Cairns heap 02 | (466.5, 555.5) | blocked by the cairns' new body | probe_3.png |
| Site dress breach rubble | (230.3, 183.8) | blocked by `Solid_rubble` | probe_4.png |
| Charred log | (407.1, -48.5) | blocked by `CharredLogBody` | probe_5.png |
| March Wall fall (White Pans) | (248.8, 289.6), (244.7, 253.7), (251.5, 280.5) | blocked by the trimesh bodies | probe_8-10.png, `shots/spot_pans_stand_2.png` (the wanderer set on the land there stands beside the slabs, not in them) |
| Salt-works kerb | (315.7, 243.2) | blocked by `KerbsSolids` | probe_11.png |

Second round (`shots/collide_audit/probe2/`): the Crystal Crust at (359.8, 305.6) and (357.3, 301.7) blocked by the crust's bodies
and `CrystalSpires` (probe_0, probe_1); a derrick (329.1, 257.2) blocked (probe_2); an anchorhold cell slit (310.9, -240.2) blocked
(probe_4); a root fan (-96.5, 53.3) free and flat (probe_5).

Two probes read free: a flora stone at (481.8, -3.6) (the still shows a flat stone under 0.35 m: stepped over by rule) and a
barrel at (472.7, 59.6) (the yard was re-laid between runs; the barrel batch reads 0 NONE after).
