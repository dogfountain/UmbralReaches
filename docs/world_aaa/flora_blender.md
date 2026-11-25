# The flora, authored in Blender

Luke, 24 Nov: "you can start converting all models created with code to blender models, so they work better, are easier to upgrade,
and work better with weather effects and so on. i.e trees and grass". The lead's notes on the night captures: leaf cards read hard-edged
and flat (one teal-green, flat-shaded clumps) and grass grew in dense rectangles with hard borders; the bar is AAA.

Every tree species and the ground cover that shared the code foliage (grass, tall grass, heather, ferns, reeds, cattails, shrubs,
brambles, gorse, dead scrub) is now modelled by headless Blender scripts and exported as GLB. TreeGen.kind(id) hands those ids to
`core/world/realm/flora/flora_assets.gd`, which returns the same kind dictionary the code made, so every builder that places flora
(the Realm's flora, the places' overgrowth, the shorelines, the warm-up) works unchanged. Still built in code: flowers, litter, moss,
mushrooms, glowcaps, logs, stumps, roots, ash drifts, cinders, lilies and fallen scaffolding (out of this round's scope).

## The pipeline (tools/blender/flora/)

One stage per Blender process, every one through `tools/blender/run_guarded.sh` (`stage.sh` wraps it and waits out memory pressure
from other runs); Cycles on CPU; bakes at most 1K for bark and ground, 2K for the leaf atlas. `run_all.sh [textures] [trees] [ground]
[review]` runs everything in order.

| script | makes |
|---|---|
| `flora_lib.py` | the mesh builder (per-corner UV, UV2, CUSTOM0, colour, custom normals), tube sweeps, cards, review materials, GLB export, night look-dev stage |
| `flora_bark.py --kind K` | a tileable bark heightfield per kind (periodic noise, periodic Voronoi plates, furrows, cracks, lichen), displaced into a real ~350k-face mesh with a wrapped margin and baked by Cycles onto a low plane: `bark_<K>_{albedo,normal,orm}.png` (1024). Kinds: oak (rugged ridges broken into blocks, teal lichen), pine (rust plates), birch (silver with lenticels and peel), willow (diamond net), dead (silver grain, cracks), charred (alligator blocks, ember cracks in the albedo alpha), yew (plum flakes), cypress (fibrous strips) |
| `flora_cards.py --atlas leaf/ground` | each atlas cell is a modelled branchlet (cupped, folded, curled leaves with a midrib and veins, needles in fascicles or two ranks, scale sprays, berries, hanging strands, fern fronds, heather spikes, seed panicles, grass blades) rendered orthographically in three passes: albedo (soft alpha), normal (card space), trans (r translucency, g depth occlusion, b glow), dilated and assembled into `flora_leaf_*` (2048, 4 x 4 of 512) and `flora_ground_*` (1024, 4 x 2 of 256 x 512) |
| `flora_tree.py --id <id> --stage build/imp/review` | grows a tree from its species recipe (seeded by id), builds LOD0/1/2 bark and leaves, the impostor cards, collision capsules and META; `imp` renders its impostor cell; `imp_assemble` builds `flora_impostor_*` (2048 x 1024, 8 x 4 cells of 256) |
| `flora_ground.py --kind <k>` | every variant of a ground kind into `ground_<k>.glb` |
| `import_flags.py` | the flora GLBs' `.import`: no Godot LOD generation (it collapses cards), no lightmap unwrap (it would overwrite UV2) |

Leaf atlas cells: 0 oak, 1 birch, 2 pine, 3 willow, 4 cypress, 5 yew, 6 hawthorn (windtree), 7 russet (burned orchard, ember edges),
8 dead twigs, 9 hanging moss (wisp-green tips), 10 shrub (blue-violet berries), 11 bramble (black and blood-red berries), 12 gorse
(gold flowers), 13 copper oak (crimson and gold), 14 lantern (glowing cyan pods), 15 gold birch.
Ground atlas cells: 0 fern, 1 bracken (rust), 2 heather (violet), 3 ling (pink-white), 4 grass blade, 5 seed panicle, 6 sedge head
(wisp glow), 7 ash blade (ember tip).

## Species and variants

| species | variants | notes |
|---|---|---|
| oak | 4 | v3 the copper oak (crimson / gold crown); broad spreading crowns, buttress flare into 6-8 roots |
| birch | 3 | v1 gold; v2 three stems |
| pine | 4 | whorls of near-level limbs, layered needle sprays |
| willow | 3 | a dome with hanging strands; v1 the lantern willow (glowing pods); v2 dead, hung with moss (wisp-green tips) |
| snag | 4 | v2 the rift's charred oak (ember cracks); v3 lightning-split |
| sapling | 3 | v0 oak, v1 birch, v2 young pine |
| fruit | 3 | the Cinder Orchard's burned trees; v2 keeps russet leaves |
| cypress, yew, windtree | 2 each | the cypress spindle, the churchyard yew (red arils), the moor's wind-thrown thorn |

Ground: grass 18 = 6 biome sets x 3 (`grass_<b*3+k>`, b: 0 meadow, 1 heath, 2 fen, 3 ash, 4 oldforest, 5 crag; glade and ruin
grow meadow, salt grows crag); tallgrass 3, heather 3, fern 3 (fern, bracken, tall fern), reeds 2, cattail 1, shrub 3, bramble 2,
gorse 2, deadbush 2. Placement (`realm_flora.gd`) picks the grass set at each plant by the biome weights there (a hash, so a border
blends) and puts all three variants of a set in every chunk (one variant per chunk drew each chunk as its own square).

## The channels (what the shaders read)

| channel | bark (`flora_bark.gdshader`) | leaf cards (`flora_leaf.gdshader`) | ground (`flora_grass.gdshader`) |
|---|---|---|---|
| UV | tiling bark UV (u round the stem in whole tiles, v along / tile) | atlas | atlas |
| UV2.x | branch sway weight: 0 trunk and roots, rising along each limb from its parent's weight at the fork, 1 at the twig tips | the weight of the twig it hangs on | stiffness: 0 at the root (held), 1 at the tip |
| UV2.y | branch phase (one per primary limb, inherited, jittered per child) | the twig's phase | the blade's own phase |
| CUSTOM0.r | ambient occlusion (crotches, flare, undersides, crown heart) | flutter weight: 0 at the card's pivot, 1 at its free end | clump occlusion (root 0 -> tips 1) |
| CUSTOM0.g | moss (up-facing, the foot) | flutter phase | tip tint share |
| CUSTOM0.b | branch level / 3 | crown occlusion (0 deep, 1 on the skin) | glow on |
| CUSTOM0.a | 0 | 1 leaf card, 0 impostor | glow hue: 0 ember, 1 wisp |
| COLOR | piece tint (bramble canes, dead scrub) | the cluster's hue and value (emerald, teal, copper, gold by variant palette, patches over the crown) | the blade's colour |
| NORMAL | smooth | bent out of the crown (a clump shades round) | bent up and out of the clump |

COLOR is always multiplied by the MultiMesh instance colour (the region palette in drifts, the scorch), so it is colour only, never data.
Blender writes UV v as 1 - v on export; the builder stores data as (a, 1 - b) so Godot reads (a, b). TEXCOORD_2 and _3 become CUSTOM0.

The wind (`core/weather/wind.gdshaderinc`, the weather's globals, one declaration): `wx_tree_authored(world pos, root, UV2)` leans the
whole tree by height squared (zero at the root: TreeBody stays true), bends each limb down the wind and bobs it across by its weight
squared and its phase, and the travelling gust field (`wind_gust.x`) reaches each branch in turn; the bark and every card call it with the
same arguments, so leaves stay on their twigs. `wx_flutter(normal, weight, phase, TIME)` flaps a card on top, harder with turbulence.
Grass bends by stiffness squared along the gust waves and shear crests, keeps its length (a leaning tip sinks), parts at the feet
(`push_pos`) and lies down in the trample field (`trample.gdshaderinc`). Gale sheen: the crest turns leaves and blades pale.

## LODs, ranges, fades

Authored ranges (FadeGuard pushes every one by StreamingQuality.RANGE_K, 1.5 at Medium):

| piece | from | to | shadows |
|---|---|---|---|
| LOD0 bark + cards | 0 | the kind's fade_end (26 + 1.2 x crown radius, 30-38 m) | yes |
| LOD1 (no twigs, fewer sides, 45 % of the cards x1.35) | fade_end - 8 | 72 m | no |
| LOD2 (trunk and limbs, 16 % of the cards x2.1) | 64 m | 125 m | no |
| impostor (two crossed cards, both views averaged) | 117 m | StreamingQuality.far_tree_end (190 / 230 / 280) | no |

The hand-over is in the shaders, not the engine (`flora_lod.gdshaderinc`, `FloraAssets.ranged_lod`, `flora_emit.gd` `_batch`): each
LOD's material copy carries `lod_band` = (fade in from, fully in at, fade out from, gone at), 8 m bands, already scaled by the range
factor; the bark and the cards measure the tree's root to the `flora_cam` global (the main camera, written by `flora_cam.gd` under
RealmFlora when it moves: a shadow pass, whose camera is the light, cuts the same trees as the view) and discard by an interleaved-
gradient value per pixel: the outgoing LOD keeps the pixels at or over the hand-over's progress, the incoming one exactly the rest,
so a pixel is never drawn twice, never empty, and nothing is blended. The MultiMesh's own range is only a coarse cull 23 m outside
its band (`TREE_REACH`), fade off. The engine's `FADE_SELF` drew a fading LOD alpha-blended in the transparent pass, cards included:
a crown in its band was a half-transparent ghost (see "the gale" below); FloraFight no longer touches these ranges. Past the impostors the canopy
shells carry on (FarDetail). Ground cover and bushes fade per plant by their own distance (`fade_end` .. +6 m, staggered by hash), so the
drawn edge is a ragged circle; their chunk is culled 17 m later (`PLANT_REACH`, a 24 m chunk's half diagonal).

## The weather's cover

The flora reads the weather's cover (`core/weather/surface_cover.gdshaderinc`, the weather-world branch's contract) once per vertex
(`cover_at`, four small texture reads, nothing on a clear night) and passes the four texels to the fragment as varyings:
- Leaves (`flora_leaf.gdshader`): `cover_bend` by the twig's sway weight (UV2.x) loads the twigs (snow bows them by up to 0.28 m at
  the tips; a gale's track combs them), `cover_foliage` with the bent crown normal's sky share as `up`: the top of a crown whitens and
  its underside stays dark, ash greys, char blackens and thins the cards (alpha_k), embers glow on fresh scorch; light through a
  covered leaf drops away. The impostor takes `up` 0.6 and no bend.
- Grass (`flora_grass.gdshader`): the snow's load lays each blade over away from its tuft's heart by 1.3x its height, which the
  blade's length rule turns into a blade lying nearly flat (a straight blade turned down, not squashed); `cover_bend`'s gale combing
  and rain bow on top; `cover_foliage` with the tip share (all of it once laid flat) as `up`.
- Bark (`flora_bark.gdshader`): `cover_surface` with the baked AO and the cavity as the creases (snow on the upper sides of limbs
  and in crotches, wet furrows, ash and char with embers); its wet replaces the lighting's own `wetness` while the cover is on.
- Review: `zz/flora_review_shots.tscn` part `cover` sets the cover's globals straight to a peak (snow everywhere; ash with fresh
  char) at the meadow and the Thornwood, eye and 40 m.

## Budgets

Triangles (bark + cards) as built (the stage prints them: `FLORA tree <id> ... {bark0, leaf0, ...}`):

| tree | LOD0 | LOD1 | LOD2 | impostor |
|---|---|---|---|---|
| oak 0..3 (the forest's hero) | 10.8k, 13.6k, 16.1k, 12.6k | 3.4k-4.7k | ~1.2k-2.3k | 4 |
| birch 0..2 | 3.7k, 3.6k, 5.7k | 0.9k-1.3k | ~0.2-0.4k | 4 |
| pine 0..3 | 8.2k, 8.3k, 6.8k, 5.7k | 2.4k-3.6k | ~0.5-1.3k | 4 |
| willow 0..2 | 7.5k, 6.0k, 3.6k | 1.2k-1.9k | | 4 |
| snag 0..3 | 2.0k-2.7k | 0.6-0.9k | | 4 |
| sapling 0..2 | 0.7k-1.2k | | | 4 |
| fruit 0..2 | 1.9k-2.2k | | | 4 |
| cypress 0..1, yew 0..1, windtree 0..1 | 1.3-2.0k, 7.8-8.5k, 2.4-2.8k | | | 4 |

Ground: grass near clumps 60-264 tris (far clumps 16-54), tall grass 398, heather 128-304, ferns 108-192, reeds 290-350,
cattail 428, bushes 400-640 (stems + cards).
Textures: 8 bark sets x 3 maps at 1024 (24 maps), the leaf atlas 3 x 2048, the ground atlas 3 x 1024, the impostor atlas 3 x
2048 x 1024. One material per bark kind and one each for leaves, ground and impostors: a tree variant is two draws per LOD per chunk,
whatever its size.

## Perf expectations

- Draws: one MultiMesh per (kind, part, LOD, chunk), and in any frame a chunk sits in one or two LOD bands: about as many draws as
  the code trees (near + far). Grass is two MultiMeshes per variant (near and far clump) and three variants a chunk (one a chunk drew
  squares): about three times the grass draws of before, each cheap (opaque blades, alpha only on seed heads and fronds).
- Triangles: an oak LOD0 is 11-16k against the code oak's comparable count, but only to ~45-57 m; LOD1 to ~108 m is a quarter of it.
  The grass near clump (96-332 tris) is about ten card tufts' worth of triangles and only to the swap (18 m authored); past it the far
  clump (20-70). The captures of 25 Nov (zz/flora_wind_shots, Medium, a loaded Mac whose 7-15 fps were the other agents' runs, not a
  measurement) counted, whole frame: the meadow by Hearthward 3.7 M primitives / 2 100 draws, the Thornwood 1.6 M / 830, the Hollow
  Fen 2.2 M / 1 650 (counts, not timings: Luke judges perf himself).
- No per-frame allocation: meshes, materials and the ranged material copies are made once at the build (FloraAssets caches, released
  with the night by Realm.release_caches); the only per-frame work is the shaders' vertex wind. No instance uniforms (the
  instance-uniform buffer overflow, leaks_and_hygiene.md): ranges live in a material copy per kind and range, scaled by one global
  (`flora_range_k`) that FloraFight eases over a second when a boss fight thins the undergrowth.
- Warm-up: world_warm.gd draws every flora material on one of its own meshes (the real vertex format, shadow pass included) behind
  the loading cover.

## Capture list

- Blender (night look-dev stage, Cycles CPU): `run_all.sh review` writes `<id>_turn.png` (four views), `<id>_close.png` (1280 x 720
  at a walker's eye under the crown) and `<id>_lods.png` (LOD0, LOD1, LOD2, impostor side by side) for oak_0, oak_3, birch_1, pine_0,
  willow_0/1/2, snag_0/2/3, sapling_0, fruit_0/2, cypress_0, yew_0, windtree_0, and `ground_<kind>_turn.png` / `_close.png` for every
  ground kind; `flora_bark.py --kind all --stage preview` the bark sheet; `flora_cards.py --stage sheet` both atlases lit by their
  normals.
- Godot: `tools/run_capture.sh godot --path . res://zz/flora_wind_shots.tscn -- --out=<dir>`: a meadow by Hearthward, the Thornwood,
  the Hollow Fen, each in the clear night's wind and then in a forced gale (two frames 0.4 s apart each), with the eased wind printed.

## What could batch further (notes; Luke judges perf himself, 25 Nov: nothing measured here)

The meadow by Hearthward drew ~2 100 draws and 3.7 M primitives in the 25 Nov capture (all systems). The flora's share and what would cut
it, cheapest first:
- **One MultiMesh per species per chunk** instead of one per variant: put a species' variants in one mesh (one surface per material)
  and pick the variant per instance in the shader (INSTANCE_CUSTOM.x selects a vertex range, the others collapse) or, simpler, give
  each variant its own chunk so a chunk holds one oak variant (the placement already limits variants per chunk). Grass alone draws
  up to 3 variants x 2 clumps per chunk: merging the three variants of a biome set into one mesh (blades chosen by hash in the
  shader) cuts grass draws by ~3x.
- **Shared materials across kinds:** every tree's leaves already share one material and one atlas; the bark is one material per bark
  kind (8). A bark texture array (8 layers, layer index in CUSTOM0.a) would let all bark share one material, so the renderer can sort
  them into fewer pipeline changes (Godot still issues one draw per MultiMesh).
- **Impostor ranges:** LOD2 ends at 125 m authored (~188 m pushed) and the impostor carries on to the far tree end (230 / 345 m);
  starting the impostor at ~90 m authored would replace most LOD2 draws (16 % of the cards plus limbs) by 4 triangles a tree.
- **Grass far clump:** the far clumps (20-70 tris) out to ~69 m are about half the grass's triangles; thin_keep 0.45 (from 0.6) now
  drops more of them past 12 m, the near places get denser in exchange.
- **Shadows:** only LOD0 casts; leaf cards could stop casting at Medium (their shadow is mostly lost in the moon's soft shadow).

## What the captures showed (25 Nov)

- Still air: the crowns read as volumes in the variants' hues (emerald birch and oak, the copper oaks crimson and gold, teal pines,
  willow curtains in the fen, the dead willow's moss), the bark sets at night, grass as blades with seed heads, bracken and ferns.
- Gale: limbs bend down the wind and the grass lies over in travelling waves. The limbs now swing slower and smaller (a clear
  night's limb about once in 7 s, a gale's about once in 2 s) and the leaf flutter runs at fixed rates on the card's own data (no
  NORMAL, no rate that follows the eased turbulence).
- OPEN: in the forced gale the leaf cards (and only they: bark, ground and rocks stay solid) read see-through, the crown's twigs
  showing through its leaves. The `_gale_still` frame holds the wind globals at zero for a frame and the crowns stay see-through, so
  it is not the flora's wind displacement; aa_mode is 0 (no TAA) in the settings the capture ran with. Still to find: what the gale
  kind changes that an alpha-scissor material answers to (a FADE_SELF blend band on the LOD0 cards, the gale's light or veil, or the
  depth prepass of alpha-scissor cards). The lead's capture of a gale should be read with this in mind.
