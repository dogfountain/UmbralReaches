# Model check, 30 Nov 2026

Read-only audit; nothing in the game was changed. Two jobs: every GLB checked for defects (Job 1), and a list of what the game
still builds in code instead of from a Blender model (Job 2).

## Job 1: every GLB under `art/`

**How it was run.** Blender 4.5.17 LTS, headless, through `tools/blender/run_guarded.sh` (the runs waited about 40 minutes for
another agent's capture windows to finish). Four passes over all **498 GLBs**:

- `tools/blender/check_models.py` (as on 27 Nov);
- `tools/blender/glb_materials.py`;
- an extended Blender pass: bounds, origin, base height, triangles, UV layers, zero-area UVs, net normal direction
  (`/private/tmp/claude-501/model_audit/ext_check.py`);
- a glTF JSON pass: node scale, LOD chains, collider names, duplicate or identical materials, missing or external images,
  primitives without a material (`json_pass.py`).

Raw output is in `/private/tmp/claude-501/model_audit/` (`check.jsonl`, `ext.jsonl`, `json.jsonl`, `mats.jsonl`). There were no
import errors.

**Since 27 Nov:** 45 GLBs are new and 24 were changed (the git diff from `1207aa1f` to now, plus untracked files). Marked * below.
- New: the landmarks (Moonbridge, Falling Mountain, Drowned Tower and causeway, hermit camp; each with a `_far`), 23 interior
  `prop_*.glb`, 3 `hidden_find_*`, 4 `titan_warden_{anchorhold,hierarch}_{l,r}`.
- Being added right now by another agent (untracked, wired into `settlement_yards*.gd`, uncommitted): `yard_{sheep,pig,goose}_{a,b}.glb`.
- Changed: chain_span, salt_ship, bounty_post, village_lamps, summit_mage, weirford_cot_a/b, r37e_{hamlet,saltworks,spire,works},
  reach_e_nave, reach_w_keep, rocks/{basalt,cairns,stones}, the climb and Wardens' towers, sky_chain_anchor, dwarf_patron_a/b/c.

**A correction to 27 Nov.** The 27 Nov counts included the invisible `-colonly` collision meshes. Split by visible and collider
meshes:
- Every Weirford flip (6 files) and the Hollow King's 3 flips are in collider meshes only.
- So are 117 of the Hollow King's 122 non-manifold edges, 65 of the Sleeper's 67, nearly all the caves' (7-21 each), and the
  single edges in r37_statue and r37_plinth.

None of those can be seen. They can still matter for walking: a trimesh collider is one-sided unless `backface_collision` is set.

### Ranked by what a player would see

1. **The lamp family: flipped and zero-area faces on lights the player walks up to and lights** (`lamp.gd` MODELS, 92 lamp
   sites, and the interiors' `room_props.gd`). Open since 27 Nov; nothing changed.
   - `props/lamp_niche.glb`: 9 flipped edges, 51 zero-area faces.
   - `props/lamp_hang.glb`: 5 / 31.
   - `props/lamp_post.glb`: 3 / 31.
   - `props/lamp_cresset.glb` 29, `props/ember_post.glb` 32, `props/chandelier.glb` 16 zero-area faces.
   - `props/lamp_pane.glb` (4 / 31) is not used.

   With two-sided materials (V1) a flipped face no longer opens a hole. It does shade dark, and zero-area faces give black specks
   where tangents fail.
2. **`r37e_spire.glb`: 16 flipped edges** on a 35 m tower in the East Marches. Seen from far off. Open.
3. **New: `landmarks/drowned_tower.glb`\***: 60 zero-area faces in the visible mesh and 108 in its collider.
4. **New: `props/prop_chest.glb`\***: 2 flipped edges and 8 zero-area faces. It is now the interiors' chest (`room_props.gd:50`),
   seen close.
5. **Zero-area faces on wonders and vistas.** Open, counts unchanged:
   - `upward_falls.glb` 586, `vista_bell.glb` 352, `orchard_mother_tree.glb` 40;
   - `reach_s_castellum.glb` 12, `reach_s_arches.glb` 8, `props/lore_headstone_cross.glb` 8.
6. **Zero-area faces on enemies.** Mostly harmless slivers on skinned bodies; check for black specks in close combat. Open,
   counts unchanged:
   - `grunt_gaunt` 758, `grunt_ossuant` 716, `grunt_bulwark` 294, `grunt_cinder_caster` 142, `grunt_crawler` 128;
   - `grunt_mite` 120, `grunt_wretch` 104, `grunt_pilgrim` 92, `grunt_leaper` 88, `grunt_burrower` 88;
   - `grunt_tollman` 70, `grunt_spitter` 68, `grunt_chanter` 68, `grunt_husk` 48, `grunt_quiller` 48.

   On the wanderer and his kit: `wanderer_parts` 13, `staff` 8, and `aaa/quiller` 1 flipped edge.
7. **Visible non-manifold edges (small).**
   - `wonder_hollow_king` 5, `wonder_sleeper` 2, `wonder_cave_0` 2 (plus 2 flipped edges), `wonder_cave_1-6` 1 each;
   - `props/ss_oak` 2;
   - new: `props/yard_goose_b.glb`\* 1 (in progress, another agent's).
8. **Collision that can let you through.** Flipped faces sit in the colliders of `weirford_{inn,cot_a,cot_b,watch_hut}` (8 each),
   `weirford_{smithy,stables}` (4 each) and `wonder_hollow_king` (3). `WestKit._bake_bodies` copies `backface_collision` from the
   importer, so check whether a wall can be walked through from one side.
9. **Triangle budget.**
   - Fixed in line with ART-1: the hero rocks were re-sculpted, Falling Mountain\* 2,948 to **24,401** visible triangles and
     Moonbridge\* 3,367 to **19,767**.
   - Fixed in part: `reach_w_keep`\* 103,608 to 62,665 and `reach_e_nave`\* 97,223 to 62,879.
   - Still open: `mossy_platform.glb` **89,826** (112 decorative boulders); `r37_south_oak.glb` **78,193** (never reduced);
     `rift_way.glb` 61,931; `reach_towns.glb` 36,252.
10. **LOD chains.**
    - Fixed: ART-3's 11 files that gained triangles with distance are down to one, `aaa/shade.glb` `SH_CrownBone`
      (LOD2 348 > LOD1 144).
    - Remaining waste: `chain_span` `Span__w2s_timber_LOD1` = LOD0 (3,530), and the ashlar LOD1 is equal to LOD0 within one
      triangle.
11. **Origins.**
    - `wonders/sky_chain_anchor.glb`\* is authored in world space, its centre 151 m from the origin, and is placed at identity
      (`sky_chain.gd:213`). It works but breaks if the anchor ever moves.
    - Large offsets by design: the caves (origin at the mouth, 17 m), `falling_mountain`\* 35 m, `drowned_causeway`\* 17 m,
      `rift_way` 41 m, `r37_trebuchet`/`r37_palisade` 14 m, `briar_wall` 13 m.
    - Nothing floats. The only bases above 5 cm are wall-hung or stacked pieces (bar shelves, the lectern book) and the lore
      rubble and field stones at 10-13 cm, which `lore_kit` sinks.
    - Bases below the origin are footings on purpose: cottages -1.9 m, Weirford -1.2 m, landmarks to -9.7 m, chain_span -28.5 m.
12. **UVs.**
    - Meshes with no UV layer (43 files): `falling_mountain_far`\*, `moonbridge_far`\*, `wonder_cave_0-6`, `rift_rocks`, `menhir`,
      `brazier`, `ossuary_bones`, the stair pieces, `staff`. Fine where a triplanar shader draws them; check the two new `_far` meshes.
    - All zero-area UVs: `star_crater_{heart,ridge,shards}`, `vista_beacon_far`, `vista_cairn_tower_far`.
    - Mostly zero-area UVs: `vista_southwood` 81%, `ground_cattail` 60%.
13. **Clean.**
    - Scale: no file under 5 cm or absurdly large, and the new props are true to life (bed 2.0 × 1.06 m, stool 0.46 m,
      sheep 1.18 m, pig 1.28 m).
    - 0 inside-out closed meshes, 0 mirrored or negative-scale nodes, 0 duplicate faces, 0 wire edges, 0 loose verts.
    - 0 missing textures (the 7 external image references all resolve) and 0 `.001` duplicate materials. 222 files have
      same-parameter materials under different names; that is by design, since Godot swaps them by `__set` name.
    - Unapplied scale only on `mossy_platform` (112 boulder instances), `summit_pillar` (8) and the orphan `stone_step_platform`.
    - The single-sided materials are the same 16 bodies as on 27 Nov.
    - Collision naming: 153 files carry `-colonly`, and the rock library uses `_hull`. Buildings without a collider node
      (r37e_*, reach_e_nave, the Titan and Wardens' towers, sky_chain_anchor) get collision from code (WestKit, WonderKit).
    - The net-normal heuristic flagged 85 files: open shells, leaves and claws, all false positives.

**New / fixed / open in one line.**
- New: drowned_tower zero-area faces; prop_chest flips and zero-area faces; a yard_goose_b edge.
- Fixed: the hero-rock budget, the keep and nave budget, 10 of 11 LOD chains, and the Wardens' towers now differ in shape.
- Open: every flip and zero-area count from 27 Nov, unchanged file for file.
## Job 2: what is built in code instead of a Blender model

Method: `tools/code_graph.py who/find` for the kits (LK, WK, WestKit, OssKit, DK, RockKit, TreeGen, ProcMesh), and a grep over
`core/` and `world/` for `BoxMesh.new`, `CylinderMesh.new`, `SurfaceTool`, `ArrayMesh`, `add_surface_from_arrays`, `CSG*`,
`ImmediateMesh` (185 files) and for kit primitive calls (`.box( .block( .tube( .beam( .disc( .fan( .quad( .stairs( .parapet(`
...): **2,048 call sites in 97 files** (list: `/private/tmp/claude-501/model_audit/kitcalls.txt`). World counts are from the
latest Realm build log (`/private/tmp/claude-501/umbral_logs/boot3.log`). No CSG anywhere. Most `BoxMesh/CylinderMesh/SphereMesh`
hits are VFX (bolts, spell and weather FX, glimmers, halos), not models.

Reading the list: since 27 Nov a lot moved to GLBs. LoreKit's furniture (fence, drystone, bench, lamp post, saint, cart, headstone,
waystone, lectern, cairn, barrel, crate, rubble, field stones) all place `lore_*.glb`/`props/*.glb` now (`lore_models.gd`); the
region signatures are `sig_*.glb`; signposts are `fingerpost*.glb`; trees, grass, ferns, reeds, shrubs are `flora/*.glb`; rocks
come from the Blender rock library; the hidden finds and the waterworks rowboat were wired to their GLBs; the pen animals are
being swapped for `yard_{sheep,pig,goose}_{a,b}.glb` by another agent right now (uncommitted). What is left is below.

| # | Family | What it draws | Where | In the world | GLB that partly replaced it | Seen how |
|---|---|---|---|---|---|---|
| 1 | Terrain | the ground, 2 m grid, tiles | `realm/realm_land.gd`, `terrain_tiles.gd` | whole Realm | none (correct as code) | everywhere |
| 2 | Water | lakes, rivers, falls ribbons, the plunge pool, upward falls | `landmarks/fall_water.gd`, `landmark_kit.gd:197-225`, `wonders/upward_falls/water.gd`, `WK.water_plane` | every lake and fall | none (correct as code; the FM curtains are flat ribbons with a straight foam bar, ART-15) | hero at the Falling Mountain |
| 3 | Procedural flora left | flowers, litter, moss, mushrooms, glowcaps, ash drifts, cinders, lilies, fallen scaffolding | `realm/tree_gen.gd` (+ `flora_layers.gd`) | thousands (MultiMesh) | trees/grass/shrubs are `flora/*.glb` | ground level, close |
| 4 | Kit architecture (OssKit masonry: triplanar boxes, arches, stairs, parapets) | the Ossuary (draws 287 + pit hall 519), the Chapel of the First Kindling, Hearthward's forge/well/burned barn/noticeboard, the Thorn Henge stair and walls, the tavern shell's inner parts, the summit dress | `world/areas/ossuary/oss_*.gd` (ossuary 96, hall 78, deep 76 calls), `lore/chapel.gd` (43), `lore/hearthward.gd` (58), `thorn_henge.gd` (14), `tavern.gd` (26), `summit_dress.gd` | ~10 sites, all named places | `ossuary_kit.glb` (wall bays, piers), `oss_abbey.glb`, `ossuary_pit_hall.glb`, `tavern_shell.glb`, `cottages/*.glb`, `menhir`s | hero: Hearthward and the chapel are the first 5 minutes |
| 5 | The four Deep Halls (dungeon_kit) | stair, rooms, and all furniture as boxes: braziers (0.7 m iron cubes + flame card), benches, bed (wood box + wax slab), desk, shelf, long tables, drying racks, a "mirror" box, kneelers | `wonders/r39/deep_halls.gd` (42), `dungeon_kit.gd` (24) | 4 complexes, 20-65 meshes, ~21 fires each | none wired; `brazier.glb` and the new `prop_*.glb` interior set (bed_straw, bookshelf, cupboard, cauldron, chest, sarcophagus, stool...) exist | close, interior, lit |
| 6 | Clutter variants (site_props_more) | crate stacks, roped and tipped crates, barrel pairs/lying/lidded, bench with pot, stool, loaded and tipped carts, sack pile, chopping block, firewood rack | `realm/site_props_more.gd` (44) via `site_props.gd` | mixed into SITE_DRESS 1,427 props at every fire, raid and town | `crate.glb`, `barrel.glb`, `bench.glb`, `lore_cart_*.glb` are the base variants; these extras are kit boxes | close, at every checkpoint fire |
| 7 | Market furniture | trestle table, handcart load, goods stack | `realm/market_props.gd` (6) | Saltmarket, Weirford, yards (MARKET: 1 of 8 and 1 of 4 stalls stood) | stalls, cross, salt heap are modelled | close, in towns |
| 8 | Settlement yards | washing lines and poles, kitchen-garden beds and stakes, pen hay and trough, smith's lean-to, forge, tool rack, wells, workshops | `realm/settlement_yards.gd` (24), `settlement_yards_more.gd` (27) | 23 scenes in 7 towns | pens (`yard_pen`, `yard_hurdles`), fences, animals now GLB | close, towns |
| 9 | Quest props | Edda's tongs, name-slates, the Keg's mugs, chalk circles, Father Harrow's lantern, Joram's staff | `core/story/quest_props.gd` (78) | ~a dozen, picked up / looked at | none | **hero: the camera is on them in quests** |
| 10 | Village props | restorations, stumps, logs, wheels, mounds, lamp brackets | `core/life/village/village_props.gd` (85) | Hearthward | `village_lamps.glb` for the lamps | close, spawn |
| 11 | Lamps | hanging lamp, candle niche, standing lantern, cresset (part kit) | `realm/lamps/lamp.gd` (47), `lamps_kept.gd` (15) | 92 lamp sites | `props/lamp_*.glb` | close (interactable) |
| 12 | Wayside places | walls, graves, piers, jetties, woodpiles, folds (layout data; pieces are LoreKit GLBs plus kit boxes) | `realm/wayside_kit.gd`, `wayside_build.gd` (44) | 756 places in 108 cells | most pieces GLB | mid, along roads |
| 13 | r34 places and POIs | the doubled Realm's structures, climbs, fighting floors | `realm/realm_pois_doubled_realm.gd` (120, the largest), `realm_pois.gd` (64) | dozens of POIs | 9 GLB refs | mid-close |
| 14 | Secrets' sites | the Upturned Barrow, the Fallen Bells' tower, wood/glade/rim sites | `core/life/secrets/site_*.gd` (fen 50, rim 38, doubled 23, wood 19) | ~15 sites | a few | close (puzzles) |
| 15 | Wonder kit secondaries | ropes, chains, banners, ivy strands, rubble, carved bands; Hollow King, climbs, Titan gates, caves', hermit caches' extra pieces; roadside tableaux leftovers (gibbet skull is a 0.26 m cube, shrine slabs) | `wonders/r39/wonder_kit.gd`, `wonder_dress.gd`, `hollow_king.gd` (23), `climbs.gd` (23), `titan_gates.gd` (18), `caves.gd` (18), `roadside_tableaux.gd` (17), `hermit_caches.gd` (17), `waterworks.gd` (17) | 22 roadside scenes, 9 caches, 7 caves, 6 climbs | the main bodies are GLB | mid |
| 16 | Far stand-ins | `FarDetail.hull`: a 10-tri AABB box for the Wardens' towers; the GLBs' own `__far` meshes are deleted at load | `core/world/far_detail.gd:30-55`, `wonder_kit.gd:685-688` | 6 towers, 6 climb towers | `WardensFar__far`, `ClimbFar__far` exist unused | background, but on the skyline |
| 17 | People | villagers (adult, old, teen, child; coats, dresses, robes) on a 15-bone rig | `core/life/village/villager_rig.gd` (1,000 lines, 49 calls), `villager_tools_extra.gd` | 52 villagers | none | **hero: talked to face to face** |
| 18 | Dwarves | the tavern's bartender and patrons | `core/npc/dwarf_rig.gd`, `dwarf_mesh.gd` | the Kindled Keg | `dwarf_*.glb` exist but are excluded from export | hero (tavern) |
| 19 | Wildlife and pets | deer, stag, elk, fox, hare, boar (lofts), birds, frogs, moths, dog, cat | `core/life/wildlife/life_kit.gd`, `life_beast_mesh.gd`, `life_pet_mesh.gd` | ~2,000 (moths 1,768, crows 155, frogs 118, hares 57, foxes 24, herons 8) | none (horses are GLB) | mostly mid/far, dog and cat close |
| 20 | Enemy extras | kin looks, accessories, fallback bodies | `core/enemy/enemy_body.gd` (41), `kin_look.gd` | per kind | grunts and bosses are GLB (`grunt_*`, `aaa/*`, `bosses/*`) | close (combat) |
| 21 | VFX meshes | bolts, spell and cast FX, weather bolts, glimmers, halos, the tether chain, grapple rope | `core/vfx/*`, `core/player/magic_bolt.gd`, `core/weather/*` | n/a | correct as code | n/a |

### Top 10: reads most as "cheap boxes", most to gain from a real model

Ranked by what the player sees close, how often, and how cheap the swap is (a GLB that already exists ranks higher).

1. **Deep Halls furniture and braziers** (`deep_halls.gd`, `dungeon_kit.gd`): every brazier a 0.7 m iron cube, beds, desks,
   tables and shelves as boxes, in lit rooms seen at arm's length. `brazier.glb` and 20+ new `prop_*.glb` interior pieces exist:
   wiring only (S).
2. **Quest props** (`quest_props.gd`): tongs, slates, mugs, lantern, staff from boxes; the quest camera frames them. Five small
   models (S-M).
3. **Clutter variants** (`site_props_more.gd`): box crates, box carts and barrel stand-ins sit beside the modelled crate/barrel
   at every fire (1,427 props); the contrast shows. Model 3-4 variants per family or drop the kit variants (S-M).
4. **Hearthward's kit pieces** (`hearthward.gd`, `village_props.gd`): forge hearth, well, burned barn, noticeboard, stumps and
   wheels around the spawn. First thing seen (M).
5. **The Chapel of the First Kindling** (`lore/chapel.gd`): nave, buttresses, apse, saints' niches as triplanar boxes, next to
   the spawn. A modular gothic-bay kit (lights only, per umbral-donts) (M-L).
6. **Settlement yards** (`settlement_yards*.gd`): wells, washing poles, lean-tos, troughs, garden beds as boxes in 23 scenes; the
   pens next to them are now modelled, so the rest will look worse beside them (M).
7. **Market furniture** (`market_props.gd`): trestle table and goods stack as boxes beside modelled stalls (S).
8. **Lamps** (`lamp.gd`, `lamps_kept.gd`): 92 interactable lights; the kit-built niche/standing variants stand beside the
   `lamp_*.glb` ones (which carry flipped and zero-area faces, see Job 1) (S-M).
9. **Far stand-ins** (`far_detail.gd` hull boxes): untextured cubes on the skyline where the Wardens' towers stand; the `__far`
   meshes exist (S, code only).
10. **Secrets' and r34 POI structures** (`site_fen.gd`, `site_rim.gd`, `realm_pois_doubled_realm.gd`): the most kit calls in the
    game (120 in one file); barrow passage, bell tower, POI floors and climbs (M-L).

Not in the top 10 though code-built: villagers and dwarves are hero assets, but they are lofted, rigged, shaded bodies, not
boxes; replacing them is a character-art project, not a prop swap (the excluded `dwarf_*.glb` would be the start). Terrain,
water and VFX belong in code.
