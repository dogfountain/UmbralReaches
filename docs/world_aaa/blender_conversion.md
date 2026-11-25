# Converting every code-built model to Blender (Luke, 24 Nov)

"start converting all models created with code to blender models, so they work better, are easier to upgrade, and work better
with weather effects", then "all models not just those". Waves (each a Blender agent under run_guarded.sh, 12 GB for all Blender):
- Flora: trees, grass, reeds, heather, ferns, bushes with authored wind channels (running).
- Wave 1: rocks, cliffs, outcrops, standing stones and henge slabs, basalt columns (RockKit): done, the Blender rock library (docs/world_aaa/rocks_blender.md).
- Wave 2: waystone lanterns, chests, Weirford's houses, the summit mage statue, the Salt Ship, the Chain Span (done 24-25 Nov:
  docs/world_aaa/props_w2_blender.md; tools/blender/props_w2/, art/models/props_w2/, core/world/props_w2/).
- Next: settlement yards, the doubled-Realm and r31 set pieces, the chapel / barrows / road furniture, wayside builds, roadside
  tableaux, site props and their code variants, quest props, bells and reliquaries, secrets sites, ward seals, docks and jetties,
  climbs and deep halls, hidden-find markers, the Ossuary's box-built tiers; then the skinned jobs: villagers and folk, wildlife,
  the remaining procedural enemy bodies.
- Easy models (25 Nov, round 2: each family baked to its own albedo / normal / ORM atlas from a subdivided, displaced high copy dressed with CC0 ambientCG sets, tools/blender/easy/easy_bake.py; `zz/easy_shots.tscn`), converted and wired, the code builders deleted:
  village lamps (post and swinging cage: `props_w2/village_lamps.glb`, village_props.gd lamps()), wayside fire rings and charcoal
  clamps (`props/wayside_fire_ring_a-c`, `wayside_clamp`, wayside_build.gd), road and Aldo's graves (`props/wayside_grave_*`,
  lore/road.gd, lore/scenes.gd), hidden-find clue markers (`props/hidden_clue_*`, r39/hidden_finds.gd), yard fences, pen and hurdles
  (`props/yard_*`, settlement_yards*.gd), site clutter bucket / log / kindling / hay (`props/site_*`, site_props.gd GLB), the bounty
  board and post (`props_w2/bounty_post.glb`, encounters/bounty_post.gd). Not yet: the small flora (flowers, moss, mushrooms,
  stumps, roots), the yard scenes' wells / workshops / linen, quest props, roadside tableaux, trestle / goods / load cart, ward seals.

## Existing GLBs: lead triage (24 Nov, review sheets of all 352)

Against the AAA bar almost nothing passes: 329 of 352 carry no texture at all (flat or vertex colour only), and the shapes read
toy-like or blocky at close range. Every existing GLB is on the rebuild list, in this order after the running waves:
1. Bosses (vb_anchoress, vb_ascended_warden, vb_bone_abbot, vb_speaking_crown, vb_thornwarden) and the four creatures: low
   detail, no surface work, cartoon proportions (the Speaking Crown is a blob, the Anchoress's cage is stacked boxes).
2. Landmark and wonder pieces (wonders/*, sky chain, star crater, watchers): cartoon chests, blob links, flat emissive shapes.
3. Buildings: cottages, tavern shell, r37/reach-town pieces (some are textured: re-judge at full size in game light).
4. The 186 props (lore_*, sig_*, ss_*, hw_*, camp kit): rebuilt as a textured library with variants and LODs.
5. The 30 models with no UVs (wonder caves, hollow king, rift rocks, menhir, stair pieces, old wretch/husk parts) are retired or
   rebuilt first within their group.
Sheets and stats: scratchpad glb_review/ (stats.csv, notex.txt) of the 24 Nov session; regenerate with its render.py if needed.

The survey below (read-only, 24 Nov) is the source list; counts marked "about" or "unknown" were estimated from code.

# Inventory of code-built models still in the game (read-only survey, nothing written to the repo)

## 0. Orientation: what is already converted

The repo is well into a Blender migration. Many of these files only place glbs now, so don't re-convert them.

- **Blender sources.** `tools/blender/*.py` exports to `art/models/` (about 835 files) and `art/models/props/` (about 150 prop glbs).
- **Hearthward and the lore kit.** These already place glbs:
  - **Stones and graves:** waystone, stele, headstones (5 styles), grave kerbs, cairn stack, rune stone, lectern and book, tablets, saints plus plinths (4 saints, plinth base/block/cap), field stones, rubble, tufts.
  - **Drystone, fences, carts:** drystone wall pieces, fence post/rail, carts (whole and broken, 3 loads), wheel, scarecrow, bench, lamp posts (lit and dark).
  - **Village furniture:** barrel (plus tipped), crate (plus broken), sack, firewood, handcart, hitch rail, market stalls A/B/C, market cross, village gate, hearth well/forge/shrine/notice, trough, washing line.
- **Interiors, camps, lamps, signatures.**
  - `core/world/interiors/room_props.gd` is glb-only. Its header says "never code-built boxes", and it skips missing files quietly.
  - Camps, `explore_sites.gd` and `realm_waymarks.gd` are glb-composed.
  - Lamps (`lamps/lamp.gd`) use `lamp_{hang,niche,post,cresset}.glb`.
  - Region signature props (`region_dressing.gd`) use 35 `sig_*.glb` files.
- **Landmarks and wonders.**
  - Landmarks have glbs: drowned tower, falling mountain, moonbridge, Upward Falls, star crater, sky chain, hollow king, sleeper, titan wardens, wardens towers, hermit caches, climb tower, cave mouth.
  - The Reach towns, West Marches bridge/mill/palisade/trebuchet/siege tower, East Marches (`r37e_*`), South Marches wall/hut/oak/well, Deep South arches/castellum/southwood, West Reach, East Reach vistas, Hierarch statue and Orchard Mother Tree are glb-based.
  - The 5 Hearthward cottages (`art/models/cottages/*.glb`), the tavern shell, the Ossuary abbey and bones, and the pit hall shell are glb-based.
- **Characters and items.** Wanderer, horses, bosses (`vb_*`), 9 grunt kinds (`aaa/*.glb`) and gear pieces (boot, gauntlet, staff, lantern, robe) are glbs.
- **Trees and foliage:** `tree_gen.gd`, `flora_emit.gd`, the foliage shaders, `mushroom_mesh.gd` and the `realm_flora.gd` plant layers are being converted by the other agent. Skipped.

Everything below is what is still built in code. "Collision" says how it is handled today.

Two mechanisms recur and matter for how to convert:

- **OssKit** (`world/areas/ossuary/oss_kit.gd`, class `OssKit`) is the box/quad/stairs/arch kit.
  - It has `box`, `quad`, `block`, `stairs`, `arch_panel`, `parapet`, `pinnacle`, `foundation`, `lantern` and `glow_pane`. One SurfaceTool per material, merged on `commit()`.
  - It builds collision from the same faces (`col_faces`, `collider`). So "code-built buildings" mostly means OssKit boxes with solid=true.
  - Materials are world-triplanar, with no UVs.
- **RockKit** (`core/world/realm/rock_kit.gd`) is the noise-driven boulder/cliff/slab/cairn/basalt generator.
  - It is cached through `GenCache` and shared as MultiMeshes.
  - It uses a convex collision shape (`RockKit.collision_shape`).

None of the families below has a glb-or-fallback switch. They are code-only. The exceptions are noted in the tables (cottage, hearthward pieces, `ruin_*` prop models), and they are "modelled when present, code otherwise".

---

## 1. Rocks and cliffs (converted 25 Nov: every family below now draws the Blender rock library, docs/world_aaa/rocks_blender.md)

| Family | Files / builders | Depicts | Instances in Realm | Collision | Prefers glb? | Priority |
|---|---|---|---|---|---|---|
| Scatter stones and props (`stone0/1`, rubble, block, slag, headstone, cairn) | `realm_flora.gd` `_place_stones`, `_prop_mesh` (1595-1732); `flora_emit.gd` `PROPS`/`STONE_SIZES`; `flora_tables.gd` biome densities | Small boulders (0.55x0.34x0.48 and 0.9x0.5x0.75 m). Rubble, flat "block" slabs, ash slag, tilted granite headstones and 1.25 m cairns, drawn as MultiMesh chunks | Density-driven. About 0.004-0.07 stones/m2 by biome over a 1110x822 m map, so many thousands (exact count not in code) | Mostly none for small stones. `block` and `cairn` flagged solid in `PROPS`. LOD'd | No | **High** (seen everywhere) |
| Ground boulders at POIs, camps and flora | `realm_pois.gd _rock()` (450); `lore_kit.gd rock()/_commit_rocks()`; `rift_rim.gd` (113, 240 basalt columns); `rift/features.gd` (368-370, ash/basalt boulders); `site_props.gd` ("stone","stone2"); `wonders/r39/shorelines.gd`; `realm_pois_east_reach.gd:159` | Granite/mossy/ash/basalt boulders used as dressing round places, shores, rift lip | Hundreds. `_rock` called ~20x in `realm_pois_doubled_realm.gd` alone, plus the lists above | Convex via `collision_shape`, `collide` param | No | **High** |
| Edge cliffs (world boundary) | `realm_wayfinding.gd edges()` (187-250), `CLIFF_SIZES` 12x8.5x4.5 and 11x6.5x4.5; `BOULDER` 2.4x1.6x2 | Stratified cliff faces every 10 m along the S/W/E borders. Boulders spilled in front. Rockfall across the Pilgrims' Road beyond each gate (`_road_falls`) | About 280 cliffs (about 2750 m perimeter / 10 m) plus boulders, plus 2 rockfalls | Convex, solid (the bounds wall stands behind them) | No | **High** (huge silhouette) |
| Terrain outcrops / scarps | `wonders/r39/terrain_outcrops.gd` (`RockKit.cliff`, 8 variants, grouped per 96 m cell) | Cliff faces placed on steep terrain cells | Unknown (printed "%d scarp faces from %d steep cells" at runtime) | Convex body per rock | No | **High** |
| Vista cliffs and boulders | `vistas/vista_places.gd` 246-257; `realm_pois_west_reach.gd` 181, 230 (mossy slabs) | Cliff walls and boulders at vista places; mossy standing slabs | Tens | Convex | No | Medium |
| Standing stones / menhirs / henge | `thorn_henge.gd` (206-208, trilithon gate: 2 slabs 1.3x5.6x1.0 plus lintel 6x0.9x1.2, plus ring menhirs and altar); `henge_raid.gd` (510-558: gate slabs 1.6x7.4x1.3, lintel, outer leaning slabs, boulders); `ossuary.gd:924` (5.3 m granite slabs); `lore/wilds.gd:116`, `lore/barrows.gd:37` (toppled standing stones 1.0x2.9x0.6); `realm_assets.gd:110` (menhir slab 0.9x3.2x0.5); `secrets/site_wood.gd` 274-276, `site_fen.gd:133`; `wayside_build.gd` 243/260/494 (`UNIT_SLAB`, cairn 0.95x1.25x0.9) | Tapered standing slabs ("slab" with taper), the Thorn Henge circle, trilithon gates, the Ossuary's pit-wall slabs, fen leaners | Henge about 20+, others dozens; wayside slabs and cairns are part of about hundreds of wayside places (count unknown) | Convex, solid | No (a `menhir.glb` exists in `art/models` but `dressed_props.gd` is its only user, for the "henge" menhirs) | **High** for the henge and summit-adjacent circles |
| Basalt column clusters | `rock_kit.gd basalt_columns()`; `rift_rim.gd:240` | Hexagonal column clusters on the rift rim | Tens | Convex | No | Medium |
| Gather node (grave-iron stone) | `core/items/gather_node.gd:54` | Basalt boulder (1.5x0.85x1.3) with ore | Unknown (spawner-driven) | None | No | Low |
| Night-life rocks | `core/world/night_life/world_warm.gd:46` | Tiny boulders (0.7 m) for warm-up | Few | None | No | Low |

Note: `rift_rocks.glb` already covers some rift rock in `rift/features.gd` and `rift/threshold.gd`. The RockKit remainder there is the ash/basalt boulders (368-370).

---

## 2. Ruins and masonry (kit-boxed set pieces and details)

| Family | Files / builders | Depicts | Count | Collision | glb? | Priority |
|---|---|---|---|---|---|---|
| Chapel of the First Kindling and Kindlers' Yard | `lore/chapel.gd` `build`, `_solid`, `_prof`, `_pew`, `_yard` (OssKit boxes, `half_disc` gables) | Roofless nave: lancet bays, ruin profile, buttresses, chancel arch, apse and altar, pews, fallen timbers, bellcote, graveyard walls and rows of markers | 1 (about 32 kit calls) | Solid kit boxes | No | **High** (signature place) |
| Barrow Field and fen graves | `lore/barrows.gd` `_barrow`, `_fen`, `_lodge`, `_east_way` | Lumpy ellipsoid mounds with kerb ring, three-stone portal, sealed iron-barred slab with sigil, spiral-carved Rooted mouth, forecourt flags, fen markers, three laid stones, lodge hut | About 4-6 barrows plus fen set; 25 kit calls | Solid | No (`ss_barrow/ss_crypt.glb` cover the secrets versions only) | Medium-high |
| Pilgrims' Road furniture | `lore/road.gd` `_gate`, `_cairn_grave`, `_graves_west`, `_cobb`, `_shrine`, `_cart` | Reach gates (two pillars, broken arch springer, fallen lintel, wall stubs), cairn graves, roadside shrine with Mother statue, spilled cart | 2 gates, a handful of the rest (21 calls) | Solid | Partly (carts and waystones use glbs) | Medium-high |
| Hearthward yard clutter and fallbacks | `lore/hearthward.gd` (59 calls: garden, woodpile, fallback well/forge/shrine when pilot off); `lore/hearthward_pieces.gd` | Gardens, woodpile, rubble walls, lean-to (the modelled well/forge/notice/shrine exist as `hw_*.glb`) | 1 village | Mixed | `hw_*` glb when pilot on | Low-medium (fallbacks) |
| Ninth Company scenes | `lore/scenes.gd` `_camp`, `_grave`, `_ring` | Fire ring, bedrolls with a skeleton under a cloak, fallen lean-to, Aldo's mound with arching oak-root tube and spade, nine-stone ring | 3 sites | Few solids | No | Low-medium |
| Wilds, glade, rim | `lore/wilds.gd` (woodcutter's hut via `Cottage.build`), `lore/glade.gd`, `lore/rim.gd`, `lore/doubled_realm_places.gd` | Ruined hut, woodcutters' props, glade stones, rim cairns, field gate/kerb | Few each | Mostly none | No | Low |
| Doubled-Realm places (r34), code parts | `realm_pois_doubled_realm.gd`: `_quarry_crane` (blocks, crane pier, jib, steps), `_foundry_furnace` (12 m tower, hoops, mouth arch, 2 outside flights, parapet, ingot moulds), `_foundry_pits` (3 pits, gantry; molten surface in `casting_pits.gd`), `_holds_hall` (turf hall, banks), `_moor_tor` (guide-cairn ring), `_orchard_press` (roofless press-house, screw press, loft), `_necro_mausoleum` code parts (podium tomb, buttresses), `_necro_ranks` (stelae, bell-post, lodge), `_mere_chapel` (half-sunk nave, tower stub), `_mere_landing` (boat-house, jetty, lamp racks), `_causeway`, `_jetty`, `_lamps` | Big one-off set pieces made of OssKit boxes, `_cyl_mesh` tubes and `_steps` | 11 places (each 1x). Glb partly: `ruin_shrine`, `works_holds/quarry/winch`, `necro_mausoleum`, mother tree | Solid kit faces plus route metas for climbing | Partial: the glbs above only | **High** (large, near the player's route) |
| r31 POIs | `realm_pois.gd` `_belfry`, `_charcoal`, `_almonry`, `_spire`, `_causeway`, `_bell_mesh` (60 kit calls) | Drowned Belfry (12 m bell stage, causeway on posts), charcoal clamps and lean-to, roofless Almonry with broken stair, 16 m Watchers' Spire with outside stair | 4 | Solid, climbable | No | **High** |
| Ossuary tiers and lower count | `world/areas/ossuary/ossuary.gd` (43 kit calls), `oss_deep.gd` (69), `oss_hall.gd` (57), `oss_lift.gd` (18), `oss_kit.gd` (the kit itself: arch rings, parapets, pinnacles, candelabra) | Tiers on piers over a pit, chapel, the cells with bronze wheels, sexton's desk, pit hall solids/dressing, counterweight cage | 1 complex. The abbey and pit hall shell and bones are glbs; the rest is box-built | Solid `col_faces` | Partial (`oss_abbey.glb`, `ossuary_pit_hall.glb`, `ossuary_kit.glb` bays, `ossuary_bones.glb`) | Medium-high |
| Wonder dress | `wonders/r39/wonder_dress.gd` (rubble heaps, catenary ropes/chains from short prisms, hung banners, root/ivy strands, looters' camp, carved bands, cracks), `wonder_kit.gd` (tubes, beams, fire) | Secondary detail for the landmarks | Per landmark | Non-solid | Landmarks partly glb | Low-medium |
| Deep halls and dungeon kit | `wonders/r39/deep_halls.gd` (42 kit calls), `dungeon_kit.gd`, `caves.gd` (7 caves: crystals, stalactites/stalagmites, rock walls, pool) | 4 underground complexes (rooms, sarcophagi, ossuary chapel, armoury, cisterns with plank walk, pump wheels, sluice vault), 7 caves | 4 complexes + 7 caves | Solid interiors | `dungeon_kit` uses `ossuary_kit.glb` bays; caves have `wonder_cave_mouth.glb` | Medium (interiors, seen only when entered) |
| Climbs (broken towers, cliff stairs) | `wonders/r39/climbs.gd` | 6 ruined 13 m watchtowers with outside stairs and 6 cliff stairs with a viewpoint platform | 12 | Solid, ramps | `wonder_climb_tower.glb` for some | Medium |
| Hidden finds | `wonders/r39/hidden_finds.gd` | Clue trails (arrow cairns, blaze posts, ribbon stakes, scratched slabs) and burials, hollow stumps, leaning slabs | 32 caches x 3 clues | None | No | Low-medium (small but numerous) |
| West Marches houses | `realm_pois_west_marches.gd` `_house`, `_window`, `_furnish`, `_clutter`, `_abutment`, `_shrine`, `_town`, `_camps`; `cottage_hearth.gd` | Weirford inn, smithy, 2 cottages, stables, watch hut, mill house: gabled brick/wood houses (roof slate/wood), windows, chimney breast, plaster lining; abutments. The bridge, mill and siege engines are glb | 7 buildings (scale-pilot'd) | Solid | The bridge/mill/palisade/siege/trebuchet are glb; houses are not | **High** (Weirford is the pilot town) |
| Wayside builds (code parts) | `wayside_build.gd` `_slab`, `_drum`, `_fire_ring`, `_leanto`, `_tower`, `_shard`, `_clamp`, `_jetty`, `_trap`; layouts `wayside_kit.gd` (`_l_wall`, `_l_fold`, `_l_cottage`, `_l_shrine`, `_l_circle`, `_l_battle`, ...) | Column drums, fire rings, lean-tos, small towers, glass/bell shards, charcoal clamps, jetties, snares, ruined cottage shells | Hundreds of small places across the whole map (planned every GAP_WAY along every way) | Mixed | Most of the wayside's pieces are glb (lore models) | **High** by sheer count |

---

## 3. Buildings and roofs

| Family | Files / builders | Depicts | Count | Collision | glb? | Priority |
|---|---|---|---|---|---|---|
| Code cottage | `lore/cottage.gd build()` + `cottage_detail.gd dress()` (sills, lintels, flower boxes, ridge cap, drip stones, garden fence); roofs "slate"/"thatch" | Stone cottage in 4 states (dark/lit/ruin/burned) | 2 remain code-built: woodcutter's hut (`wilds.gd:125`) and barrow lodge (`barrows.gd:314`). The 5 Hearthward ones use `cottage_<name>.glb` | Solid kit | **Yes**: `MODELLED` map; falls back to code | Low (rare) |
| Hearthward village roofs, restorations | `village_props.gd` `windows`, `reed_roof`, `harrow_frame`, `harrow_roof`, `well`, `outpost` (112 kit calls total in this file) | Window lighting boxes, Reed's new slates and ladder, Harrow's rafters then thatch (quest progress states), well boards/rope/bucket, outposts | 1 village, state-driven | Mixed | No | Medium |
| Tavern | `world/tavern.gd` | Hollow Lantern inn: two storeys, OssKit | 1 | Solid | `tavern_shell.glb` plus modelled furniture; only a few kit calls left | Low |
| Summit | `summit_dress.gd` (stairs, parapets, piers, corbels), `summit_raid.gd`, `mage_statue.gd` | Cathedral-scale summit deck, the 12k-tri stone mage (CreatureMesh) | 1 | Solid | `mossy_platform.glb` and `summit_pillar.glb` are glb. `summit_mage.glb` exists in `art/models` but `mage_statue.gd` is still code-only (see Section 9) | Medium-high (landmark visible from afar) |
| Settlement yards | `settlement_yards.gd` (30 kit calls), `settlement_yards_more.gd` (41) | 10-16 backyard scenes per town: wash lines on poles, kitchen gardens, animal pens, smith lean-tos with anvil and forge, graveyards, market corners, wells, fences | 4 towns x 10-16, so about 40-64 scenes | None or light | No | **High** (near the towns, many) |
| March wall parts | `march_wall_parts.gd` | Bay/tower/gate collision and the stair/shed that grow on the wall | Along about 1 km of wall | Collision-only boxes plus a code stair/shed | Wall itself is glb (`r37_south_wall.glb`) | Low |
| Timber stair | `timber_stair.gd` | Scaffold stairs with posts and rails, used by many places | Dozens | Ramps | No | Medium |

---

## 4. Fences and walls (yard fences, pens and hurdles converted 25 Nov: tools/blender/easy/fences.py, `props/yard_*`; gates, low walls and the henge briar wall still to do)

Mostly modelled (`lore_fence_*`, `lore_wall_*` via `LoreModels.fence/drystone`, `sig_reed_fence`, `sig_windbreak`). Code-built remnants:

| Family | Files | Depicts | Count | Collision | Priority |
|---|---|---|---|---|---|
| Yard fences and pens | `settlement_yards*.gd`, `cottage_detail.gd` (garden fence) | Post-and-rail pen and garden fences | Dozens | None or light | Medium |
| Henge bramble wall | `henge_raid.gd` (`briar_wall.glb` is partly modelled) | Outer bramble ring | 1 | Solid | Low |
| Palisades and siege lines | `realm_pois_west_marches.gd _siege_line` | Palisade arcs and north gate (glb `r37_palisade.glb` is the model) | 1 | Solid | Low |

---

## 5. Furniture and household props (site clutter bucket / log / kindling / hay and the bounty board converted 25 Nov: easy/site_clutter.py, easy/bounty_post.py; tables, benches, carts' small parts, tools, trestle / goods / load cart, quest props still to do)

| Family | Files / builders | Depicts | Count | Collision | glb? | Priority |
|---|---|---|---|---|---|---|
| Site clutter (non-modelled kinds) | `site_props.gd get_prop` (code kinds: bucket, log, kindling, trestle, goods, loadcart, hay, straw, leaf), `market_props.gd` (trestle table, load cart, goods stack) | Cheap vertex-coloured meshes, one MultiMesh per kind per zone | Many (every yard/zone; unknown) | None | Some kinds are glb; the code ones above are not | Medium-high |
| Extra procedural variants of crate/barrel/bench/cart/sack/firewood | `site_props_more.gd` (44 kit calls: `_cart_loaded`, `_cart_tipped`, ...), mixed into the glb variants by `get_prop` | 3-5 extra shapes per family (stacks, lidded, tipped, broken, loaded carts) | Dozens of variants, MultiMeshed | None | glb exist for the base shapes; these are the code extras | Medium |
| Quest props | `core/story/quest_props.gd` (78 kit calls) + `bell_mesh.gd` | Edda's tongs, name-slates, the Keg's mugs, chalk circles, Father Harrow's lantern, Joram's staff, coal, loaf, clapper, Founder's bells | About 10 item kinds, a few placed each | None | No | Medium (held/seen up close) |
| Charm/loot chests | `loot_chest.gd` (BoxMesh body/lid, skull from OssKit), `life/progression/charm_chest.gd` | Planked chests with straps and lock plate. Reliquary box. Charm chest 0.6x0.3 m | Dozens of chests across POIs, hidden finds, tableaux (every chest-holding place) | Solid or none | No (item drops use `loot_props.glb`; `sky_chain_chest.glb` and `star_crater_case.glb` are special chests only) | **High** (chests are interactable, always close-up) |
| Bounty post / notice board | `life/encounters/bounty_post.gd` | Post, board, papers, nails (one merged mesh) | Elite haunts + 1 board | None | No | Low-medium |

---

## 6. Graves and religious props (the road's cairn grave, Aldo's grave and the pilgrim slab converted 25 Nov: easy/graves.py, `props/wayside_grave_*`; chapel yard and fen marker sets, altars, bells, secrets sites, ward seals still to do)

Modelled already: headstones (5), grave kerbs, saints and plinths, lectern, shrines (`hw_shrine`, `ruin_shrine`, `ruin_marker`). Code-built:

| Family | Files | Depicts | Count | Priority |
|---|---|---|---|---|
| Graveyard and fen marker sets | `chapel.gd _yard`, `barrows.gd _fen`, `road.gd _graves_west`, `_cairn_grave`, `scenes.gd _grave` | Marker rows, laid stones, bird graves (`village_props.hermit`), Aldo's grave | About 6 sets | Medium |
| Altars, reliquaries, bells | `core/world/reliquary.gd` (relic on altar: bone/iron mats, skull), `story/bell_mesh.gd`, `realm/bell_mesh.gd`, `secrets/bell_mesh.gd`, `deeper_bell.gd`, `tally_reliquary.gd` | Surface-of-revolution cast bells (Founder's, Fallen Bells, Deeper Night bell), altar relics, iron casket on bone legs | About 3 bells in secrets, 1 Deeper Bell, 3 tallies | Medium |
| Secrets sites | `secrets/site_*.gd` (fen, rim, wood, doubled_realm, breath, east_marches, glade, south_marches, company): barrow, drowned crypt (5 carved lamp posts), fallen bell tower (3 bells), founder's spill with rope bridge, Ash-Hermit's watch tower, Singing Stones (4 hollow stones), boathouse | One-off hidden places, OssKit | About 12-15 sites | Medium (hidden, but dramatic) |
| Ward seals | `core/world/ward_seal.gd` | Sealed gateway barrier with bone/iron, CreatureMesh, sphere and quad glows, dissolves when camps are cleared | A few gates | Medium |

---

## 7. Lamps and fires (village lamps, fire rings and charcoal clamps converted 25 Nov: easy/lamps.py, easy/fires.py; waystone lanterns were wave 2; cressets and lamp.gd fallbacks still to do)

Lamp posts and the 4 `lamp/*.glb` kinds are modelled, and so are `brazier.glb`, `ember_post.glb` and `lantern.glb`. Code-built remnants:

| Family | Files | Depicts | Count | Priority |
|---|---|---|---|---|
| Waystone lanterns | `realm_wayfinding.gd lanterns()` / `_lantern` (OssKit) | Lantern on a plinth every 26 m along the 10 `LANTERN_PATHS` | Roughly 130+ along about 3.5 km of ways (computed from LANTERN_STEP and path lengths, not counted) | **High** (seen constantly along the roads) |
| Village lamps | `village_props.gd lamps()` | Posts with iron bracket and lantern, instance-uniform lit | Per defs list in the village | Medium |
| Hermit camp, charcoal clamps, fire rings | `village_props.hermit`, `wayside_build._clamp`, `_fire_ring`, `settle_hearths`, `camp_dress.gd` (fire ring uses glb mostly) | Fire pit, log seat, cold hearth rings | Many | Medium |
| Cresset/beacon in landmarks | `wonders/r39/wardens_line.gd` (cresset), `vista_places.gd` (`vista_beacon.glb` glb), `landmarks/*` | Mostly glb | Few | Low |
| Hanging lamp, candle etc. | `lamps/lamp.gd` (48 kit calls) | Procedural fallback meshes (`_mesh_for`) under glb `MODELS` | Per-kind fallback | Low (glb preferred) |

---

## 8. Vehicles and boats

| Family | Files | Depicts | Count | glb? | Priority |
|---|---|---|---|---|---|
| Salt Ship | `wonders/r39/salt_ship.gd` (33 kit calls; `_hull`, deck, masts, hatch, ramp) | 44 m two-masted merchantman stranded on the White Pans, 23x5 planking stations, ribs showing, lit lamps | 1 | No | **High** (big silhouette) |
| Docks and rowboats | `wonders/r39/waterworks.gd` `_dock`, `_bridges` | 9 jetties (plank deck on piles, rails, bollard, moored rowboat with oar, lantern post, net frame), 3 plank footbridges on stone piers | 9 + 3 | No | Medium |
| Jetties and boat-house | `realm_pois_doubled_realm.gd _jetty/_mere_landing`, `wayside_build._jetty`, `site_east_marches._boathouse`, `sig_boat_hull.glb` for half-sunk hulls | Plank jetties, boat-house | Few | Partial | Medium |
| Carts | `village_props.cart` (ash-wife's handcart: bins, oil jars), `roadside_tableaux._cart`, `camp_dress._cart`, `site_props._cart`, `settle_stock.gd` | Handcart variants. `lore_cart_*`, `handcart.glb`, `settle_cart.glb` already glb | Dozens | Mostly glb; the code carts are variants | Low-medium |
| Siege engines | `realm_pois_west_marches._trebs/_tower` | Trebuchets and siege tower (glb `r37_trebuchet/siege_tower` model them) | 3 + 1 | Yes | Low |

---

## 9. Bones, remains and creatures

| Family | Files | Depicts | Count | glb? | Priority |
|---|---|---|---|---|---|
| Skull/bone/rib dressing | `oss_kit.gd skull_mesh/bone_mesh` backed by `oss_bone_meshes.gd` | Skulls, femurs, ribs scattered in the Ossuary and used as props (`site_props` bone/rib/skull) | Hundreds (MultiMeshes) | **Already glb**: `ossuary_bones.glb` | Done |
| Bone rain mesh | `enemy/bone_mesh.gd` | Tapered bowed bone, ~0.62 m, thrown by the Bone Abbot | Pooled | No | Low |
| Skeletons under cloaks, bedroll | `lore/scenes.gd`, `secrets/*` via `CreatureMesh` | Small remains tableaux | Few | No | Low |
| CreatureMesh lumps (users) | `core/enemy/creature_mesh.gd` + 27 callers (lore kit/chapel/barrows/road/hearthward/rim/wilds, `site_*`, `ward_seal`, `mage_statue`, `thorn_henge`, `henge_raid`, `village_props`, `life_kit`, `enemy_body`, `kin_look`, `pilgrim`, `elites`) | Organic swept tubes and lumpy ellipsoids (roots, mounds, bodies) | Many small uses | n/a | Medium |
| Wildlife | `core/life/wildlife/life_kit.gd` | Flocks/herds/chorus creatures, animated entirely by `creature.gdshader` from MultiMesh custom data | Dozens of kinds, hundreds of instances | No | Medium (needs shader-rig rework; not a plain mesh swap) |
| Villagers, dwarves, folk | `villager_rig.gd`, `dwarf_rig.gd`/`dwarf_mesh.gd`, `folk_stage.gd` (12 ambient people), `villager_boss_rig.gd`, `beast_rig.gd`/`beast_body.gd` | Procedural soft-skinned people (15 bones) and four-legged boss bodies | Dozens of NPCs | No | Medium-high (very visible, but a skinned-character job) |
| Enemy bodies not yet glb | `enemy_body.gd`, `kin_look.gd` (Bulwark, Chanter...), `shade.gd`, `spitter.gd`, `tally_reliquary.gd`, `grunt_model.gd` falls back to code per kind | Procedural flesh bodies for kinds without a glb. 9 kinds already have `aaa/*.glb` | Unknown which kinds remain | Partial | Medium |
| Summit mage statue | `mage_statue.gd` (21 CreatureMesh calls, about 12k tris) | Hooded bearded stone mage with staff, orb and glowing rune pedestal | 1 | **No** (a `summit_mage.glb` exists in `art/models`, but `mage_statue.gd` has no glb reference) | **High** (summit landmark) |

---

## 10. Signage and waymarks (hidden-find clue markers converted 25 Nov: easy/hidden_clues.py, `props/hidden_clue_*`; courier posts and quest slates still to do)

Modelled already: fingerposts and arms (`signposts.gd`), `lore_waystone`, stele, tablets, `inn_sign`, `sig_notice_board`, `hw_notice`, flags. Code remnants:

| Family | Files | Depicts | Count | Priority |
|---|---|---|---|---|
| Waystone lanterns on plinths | see Section 7 | | | **High** |
| Quest/name slates | `quest_props.gd` | Small slates | Few | Low |
| Hidden-find clue markers | `hidden_finds.gd` | Blaze posts with pennant, ribbon stakes, arrow cairns | 32 x 3 | Low |
| Courier posts | `world/mount/courier.gd` | Post marks | Unknown | Low |

---

## 11. Misc

| Family | Files | Depicts | Priority |
|---|---|---|---|
| Titan gates | `wonders/r39/titan_gates.gd` (glbs `titan_warden_*`, `titan_kerb` exist, 18 kit calls remain) | 3 pairs of 20 m wardens | Low (mostly done) |
| Chain span, Hollow King dress | `chain_span.gd` (20 kit calls; no glb), `hollow_king.gd` (glb, plus 21 kit calls dressing) | 56 m chain-way: two gate pylons, four fires, deck on four cables | Medium for `chain_span` (big, no model) |
| Roadside tableaux | `roadside_tableaux.gd` | 30 scenes: overturned cart with ox bones, shrine with offerings and candle, gibbet with cage, toll post, abandoned camp, hung cairn. Each in its own kit, a third hold a small chest | **Medium-high** (30 places, near ways) |
| East Marches code parts | `realm_pois_east_marches.gd` (`_brine`, `_pan_fields`, `_rake`, `_drifts`, `_crust`) | Salt pans, rakes, drifts (most buildings are glb) | Low |
| Lava/rift | `lava_works.gd`, `rift/plume.gd`, `casting_pits.gd` | Lava surfaces and smoke (excluded as water/VFX-like), clay bell mould (minor) | Excluded / Low |
| Chain lift, grapple anchor | `chain_lift.gd`, `ossuary/oss_lift.gd`, `player/grapple_anchor.gd` | Counterweight cage lifts and rope anchors | Medium |
| Mirror, glimmers, ward visuals | `mirror.gd` (uses `stone_frame.glb`), `glimmers.gd` | Mostly VFX | Excluded |
| Mushrooms | `util/mushroom_mesh.gd` | Foliage/flora | Skipped (with foliage) |

---

## Trees and foliage (brief; the other agent owns these)

`tree_gen.gd`, `tree_body.gd`, `tree_surf.gd`, `flora_emit.gd`, the `flora_*` layer files and `mushroom_mesh.gd` are not covered here.

---

## Closing: the 10 families to convert first, and why

1. **RockKit scatter and boulders (Section 1, rows 1-2).** Many thousands of instances and the most-seen surface on the map. One shared ArrayMesh pipeline (`rock_kit.gd _prop_mesh`, `LK.rk()`) feeds it. A small set of Blender boulder/slab/cairn/rubble variants (per granite/mossy/ash/basalt) replaces most of it.
2. **Edge cliffs, road rockfalls and terrain outcrops (Section 1 rows 3-4).** About 280 big cliff faces on the map border, plus the scarps. They form the largest silhouettes in the world and are always in view when you reach an edge.
3. **Waystone lanterns on plinths (`realm_wayfinding.gd lanterns()`).** More than 130 identical lanterns along every main road, close to the player's path. It is one model with a lit-glass part.
4. **Chests (`loot_chest.gd`, `charm_chest.gd`).** Dozens of interactable, close-up props. They are still plain BoxMesh. Variants by tier: wood, iron, reliquary.
5. **Weirford houses (`realm_pois_west_marches.gd _house`).** The pilot town built at the larger scale, 7 buildings, all box-and-roof code. The bridge, mill and siege engines in the same place are already glb, so these houses are the odd ones out.
6. **Standing stones, henge and menhir slabs (`thorn_henge.gd`, `henge_raid.gd`, `lore/wilds.gd`, `lore/barrows.gd`, `ossuary.gd:924`).** Tall tapered slabs (up to 7.4 m) used as the circle, gates and walls round the Thornwarden's arena. Strong silhouettes. They need a few slab and lintel variants, which also feed item 1.
7. **Settlement yards (`settlement_yards*.gd`).** About 40-64 backyard scenes in the 4 Reach towns. Washing lines, pens, gardens, smith lean-tos, wells and fences. Lots of repeated small pieces near where the player walks, and `settlement_yards_more.gd` already hints at 3 variants each.
8. **The doubled-Realm and r31 POI set pieces (`realm_pois_doubled_realm.gd`, `realm_pois.gd`).** 15 large one-off places (belfry, furnace, press-house, quarry crane, chapel, mausoleum, spire, almonry...). Each is a big silhouette on its own, and `ruin_*`/`works_*` glbs already prove the pipeline for part of this set.
9. **Chapel of the First Kindling plus Barrow Field plus Road gates (`lore/chapel.gd`, `barrows.gd`, `road.gd`).** The oldest hand-built lore places, near the spawn and the main road. They are signature ruins and still all OssKit boxes.
10. **Salt Ship, Chain Span and the summit mage statue (`salt_ship.gd`, `chain_span.gd`, `mage_statue.gd`).** Three huge, unique silhouettes that no glb replaces. The mage statue even has a `summit_mage.glb` waiting in `art/models` that the code never loads, so hooking it up is nearly free. Do that one first.

Honorable mentions, next after those: the wayside code pieces (`wayside_build.gd`, about hundreds of small places), roadside tableaux (30 scenes), site-props clutter and `site_props_more.gd` variants, villagers and wildlife (a skinned-character job, not a static prop swap).

Counts marked "unknown" or "about" are estimated from densities or step sizes visible in the code; none were measured at runtime.