# Terrain surfaces

Luke, 24 Nov: "Consider that what we have now is only single a". The ground was procedural noise layers (tools/realm_land_textures.gd):
at night a dark, near-uniform blue-grey or brown, no readable soil, gravel, moss, roots, leaf litter or paving, paths flat bands,
grass patches ending in hard edges. This pass replaces the layers with a library of CC0 photoscans, shares each biome out over 2-4
of them, and blends them by height. The land's shape, the vertex splat (realm_land.gd) and the flora are unchanged.

## The library (tools/terrain_library.py -> art/textures/land_albedo.png, land_normal.png)

22 layers, 1024 px, two Texture2DArrays (BC7 on import, ~62 MB VRAM with mips):
`land_albedo` RGB albedo (sRGB) + A height; `land_normal` RG tilt (+u, +v) + B roughness + A AO. Every set is CC0. Each is box-filtered
2K to 1K (exactly 2:1: the tile stays seamless), its broad light divided out (a wrapped Gaussian of its luminance, so a tile does
not show its own blotches across a field), graded (saturation, a hue multiplier, a target mean linear luminance of 0.013-0.05 for
soils, as dark as the old layers; chalk, bone and salt brighter), its height normalised and its AO brought to a common strength.
The raw downloads are never in the repo; rerun the tool from a scratch folder of the sets (its header says how).

| # | Layer | Used by | Source (CC0) |
|---|---|---|---|
| 0 | turf | meadow base | Poly Haven, forrest_ground_01, https://polyhaven.com/a/forrest_ground_01 |
| 1 | heath straw | heath base | Poly Haven, forest_leaves_04, https://polyhaven.com/a/forest_leaves_04 |
| 2 | moss litter | old forest base | Poly Haven, forest_leaves_02, https://polyhaven.com/a/forest_leaves_02 |
| 3 | wet mud | fen base, shore | Poly Haven, brown_mud_02, https://polyhaven.com/a/brown_mud_02 |
| 4 | ash | ash country base | Poly Haven, burned_ground_01, https://polyhaven.com/a/burned_ground_01 |
| 5 | scree | crag base, mid slopes, heath and ash patches | Poly Haven, rocks_ground_01, https://polyhaven.com/a/rocks_ground_01 |
| 6 | flagstones | ruins (chapel, Waiting Field, Ossuary, siege pads) | Poly Haven, monastery_stone_floor, https://polyhaven.com/a/monastery_stone_floor |
| 7 | path earth | worn roads and lanes | Poly Haven, rocky_trail, https://polyhaven.com/a/rocky_trail |
| 8 | cliff strata | steep ground (triplanar), crag bedrock slabs | Poly Haven, cliff_side, https://polyhaven.com/a/cliff_side |
| 9 | moss | hollows everywhere, ruins, fen hummocks | ambientCG, Ground037, https://ambientcg.com/view?id=Ground037 |
| 10 | bracken litter | old forest patches (rust leaves) | Poly Haven, forest_floor, https://polyhaven.com/a/forest_floor |
| 11 | stony soil | meadow patches, forest slopes, ash | Poly Haven, forest_ground_04, https://polyhaven.com/a/forest_ground_04 |
| 12 | river pebbles | shores | Poly Haven, ganges_river_pebbles, https://polyhaven.com/a/ganges_river_pebbles |
| 13 | cobbles | town squares, roads through towns | Poly Haven, cobblestone_floor_08, https://polyhaven.com/a/cobblestone_floor_08 |
| 14 | chalk soil | the downs (meadow, heath, slopes) | ambientCG, Ground091, https://ambientcg.com/view?id=Ground091 |
| 15 | salt crust | the White Pans | Poly Haven, mud_cracked_dry_riverbed_002, https://polyhaven.com/a/mud_cracked_dry_riverbed_002 |
| 16 | bone grit | Ossuary, Waiting Field, Barrows | Poly Haven, shell_floor_01, https://polyhaven.com/a/shell_floor_01 |
| 17 | red clay | meadow rust patches | Poly Haven, red_laterite_soil_stones, https://polyhaven.com/a/red_laterite_soil_stones |
| 18 | basalt | ash country, its cliffs | Poly Haven, dark_rock_02, https://polyhaven.com/a/dark_rock_02 |
| 19 | peat | heath and fen hollows | Poly Haven, mud_forest, https://polyhaven.com/a/mud_forest |
| 20 | moor turf | heath, crag pockets, drying fen | Poly Haven, sparse_grass, https://polyhaven.com/a/sparse_grass |
| 21 | chalk rock | the downs' cliffs and bedrock | Poly Haven, rock_boulder_dry, https://polyhaven.com/a/rock_boulder_dry |

Licences: Poly Haven and ambientCG publish every asset as CC0 (public domain), no attribution required; the table records the
sources anyway.

## Layers per biome (how each vertex weight is shared out)

The vertex splat (realm_land.gd) still carries eight biome weights per 2 m vertex. The shader shares each out over its own layers,
by warped patch noise (pA ~15 m, pB ~6 m, pC ~30 m: never confetti, never one texture over a plain), by `damp` (hollows), by
slope and by the ground map:

| Biome weight | Base | Alternates (share) |
|---|---|---|
| meadow | turf | chalk soil (downs: 0.15-0.55), moss (damp 0.65 + patches), stony soil or red clay (6 m patches, 0.32) |
| heath | heath straw | moor turf (15 m patches, 0.55), peat (damp 0.6), chalk soil on the downs or scree elsewhere |
| old forest | moss litter | rust bracken (0.6 in patches), moss (damp), stony soil |
| fen | wet mud | peat (0.5 in patches), moss on hummocks, moor turf where it dries |
| ash | ash | basalt breaking through (0.4), scree, burnt soil |
| crag | scree | moor turf pockets, moss in the damp, bare bedrock slabs (cliff strata; chalk rock on the downs) |
| ruin paving | flagstones | cobbles where the ground map says town (a settlement square), bone grit in the Ossuary's ground, moss in old ruins |
| salt (analytic) | salt crust | |

Overlays then take a share of whatever is there: mid slopes (before the 34 deg cliff) go to stony soil in the woods, chalk on the
downs, scree elsewhere; bone grit drifts round the Ossuary, the Waiting Field and the Barrows; the shore (ground map) goes to river
pebbles and wet mud; the worn path (UV2.y) is a layer of packed stony earth, or cobbles through a town, so its edge is height-blended
(stones poke into the turf), not a band.

## The ground map (core/world/realm/ground_map.gd)

What the vertex splat does not carry, in two 285 x 214 RGBA8 textures over the land's grid (4 m a texel), built once after the land
settles (realm.gd, behind the loading cover; worker-thread rows) and set on the shared ground material:
`ground_map` r shore (1 at the water, 0 by 12 m), g the nearest water's level (so the river and the lake, whose surfaces are not the
fen's -0.9, get a wet bank a metre above their own line), b chalk (the downs, the Long Arches, the Cairns, the Moonbridge), a bone
(the Ossuary, the Waiting Field, the Barrows, the Kings' Barrows); `ground_tint` rgb each region's colour identity (basis.md: amber
Hearthward, green-black Thornwood, teal fen, grave-blue barrows, ochre moor, grey-violet crags, sulphur rift, silver downs...),
a the town squares (dress_zones.pave_w). The shader reads both through a 6 m noise warp, so no 4 m step shows. Headless runs skip it
(nothing is drawn); without it the shader falls back to the fen's fixed water line and no tint.

## The shader (world/realm/realm_ground.gdshaderinc)

1. Share the eight weights over the 22 layers (above).
2. Take the K heaviest (K = 2 Low, 3 Medium, 4 High) and fetch only those: albedo + height, tilt + roughness + AO.
3. Height-blend: each layer's height map * 0.6 + its weight * 1.4; the highest wins within blend_depth (0.2). Stones stand out of
   the mud, moss fills between them, a paving's joints stay dark (its joints take the slab's height, then the mortar is restored).
4. Tiling break-up: each layer turned by its own angle (i * 1.3 rad; its tilt turned back into world x, z); the sample point
   domain-warped by a slow noise (+-1.4 m over ~22 m: no straight repeat lines up across a field); a larger, turned far tiling
   crossfaded in from 20 to 32 m (albedo only past it, each layer's mean roughness and AO); macro value noise (0.68-1.3) and the
   moss / slate drift.
5. High only: parallax occlusion on the heaviest layer within 10 m on flat ground (6 steps, textureGrad, the hit refined between
   the last two steps); every layer is then sampled at the offset point, so cobbles, flagstones, pebbles and scree stand up.
6. Swells of a few metres at every distance (an analytic noise gradient): the far field has no layer normals, and banks and
   slopes read as smooth blobs without them.
7. Steep ground is triplanar rock: cliff strata, basalt in the ash country, chalk rock on the downs (a noise-ragged choice).
8. Colour: the biome's own tint, the region's identity (ground_tint), the jewel-tone patches of basis.md (rust clay, peat,
   ochre, teal lichen, emerald moss, amethyst heather, umber bracken, sapphire scar) at 0.8 strength, flower meadows; then the night
   grade (tint, saturation 1.55, brightness 0.6) as before.
9. Water and weather: the shore band is always wet (darker, glossy); `wetness` darkens porous ground (the low grains most),
   glosses it and stands puddles in hollows, ruts and paths (flat normal, roughness 0.05); `frost` rimes upward faces and high
   grains first, with the old ice glitter.
10. Kept: the rift's scorch (ropes, seams, ash), the rim light, the lamp gain in light(), the wet sheen lobe, dbg_skip (now a
    library layer) for free_shots --var, plus dbg_view (a false-colour view of the heaviest layer; a 5th --var field).
    The reactive world's footprints are their own decal pool and read RealmLand.biome_weights (unchanged); they draw over this.

## Tiers (LightingQuality TERRAIN rows)

| Feature | Low | Medium | High |
|---|---|---|---|
| Layers fetched per pixel (of 22) | 2 | 3 | 4 |
| Parallax occlusion (heaviest layer, < 10 m, flat ground) | off | off | 6 steps |
| Ground map, warp, patches, swells, wet / puddles / rime | on | on | on |
| Library | 1K x 22 | 1K x 22 | 1K x 22 |

Each tier is its own shader (realm_ground_low / realm_ground_medium / realm_ground.gdshader, one include with GROUND_TIER), so Low
never pays High's registers. GroundMap.apply sets the tier's shader on the shared material when the Realm is built (like the water's
water_q: a preset change takes effect on the next build). stream_warm.gd draws the material on the terrain's own vertex format
(normal, colour, uv, uv2) plain with a shadow and inside a FADE_SELF range (the near tile's handover to its coarse twin), behind the
loading cover, so no ground pipeline is built in play.
Budget (Luke): High +0.8 ms at 1080p over the 24 Nov ground, Medium +0.4, Low +0; and the whole AAA pass holds High at a 120 fps mean
with 1% lows >= 100 on the perf tour.

## Look-dev (night captures, High, Luke's settings; zz/vista_shots via tools/run_capture.sh)

Each round shot Hearthward's green from the road, Weirford's bank, the fen, the meadow (60, 120), the Waiting Field, Thornwood,
a crag slope under the Crowns (z -195), the rift rim, the salt pans, the southern downs and a high view over Hearthward, and was
read at full size. What the rounds found and changed:

1. First light on the library: the materials read at last (cobbles, scree, pebbles, leaf litter, the rift's red grit, slabs of
   bedrock on the crags), but past ~15 m every field went one pale blue-grey. Not the textures: dry ground at the engine's default
   specular reflected the blue-violet sky at its grazing angle, and the rim light (0.07, a fixed cold blue) added to it. Dry soil's
   specular went to 0.18 (wet ground and puddles keep 0.5) and the rim to 0.03 in the ground's own hue: the Thornwood floor came up
   moss-green and rust under the trees, the downs in patches of rust clay, ochre, heather and moss. The ground's brightness went
   0.6 -> 0.68 to keep the land's mean where it was without the sheen.
2. The jewel-tone patches at 0.8 made the downs' dunes read as blue light, not ground: 0.65.
3. The crags read one moonlit blue: their region tint went warmer (ochre turf, grey-violet stone) and more moor turf fills their
   pockets. Still the bluest place in the Realm under the moon.
4. A bug the captures found: the White Pans' crust is analytic in the shader and its rect (salt_rect) had stayed at the pre-spread
   pans, so since the 1.5x spread the crust lay over Corvin's Mere and the pans were bare earth. GroundMap.bind now sets it from
   RealmLayout.PANS.
5. Rain (free_shots --global=wetness:0.9): the cobbles darken and gloss; puddles were too rare on open ground (threshold lowered).
6. Final round (r10): the pans show their cracked crust under the moon; the Thornwood floor moss-green and rust; the downs in
   rust, ochre, moss and heather patches; the crags' scree and bedrock slabs; cobbles at Hearthward and Weirford; the rift's red
   grit. Rain was set with the global held each frame; the cobbles darken, but puddles did not show on the open bank (the weather's
   own writer of `wetness` may win the frame; not verified in a real storm).

## Round 2 (lead review, 25 Nov): moonlit slopes, facets, far relief, crags, meadow

- **Violet plastic slopes** (the downs' moon-facing faces). Ground-side causes, all fixed in the ground shader: (1) light() added a
  full 0.04 GGX lobe of the moon's colour, and the ground's albedo is so dark that the lobe outshone the diffuse on every slope that
  faced the moon: dry soil now keeps a fifth of it (full when wet, by roughness); (2) the cold grade was doubled by blue in the
  heath, ash and crag tints and in three patch colours (peat, amethyst heather, sapphire scar): those lost their blue (wine-violet
  heather, slate scar), tint 0.8/0.88/1 -> 0.86/0.9/1, saturation 1.55 -> 1.45. The moon's own colour is the lighting agent's
  (atmosphere.gd): the ground no longer depends on it being less blue.
- **Faceted land.** RealmLand's vertex normals were one-cell central differences: across a 2 m grid a ridge's neighbours leaned hard
  apart and the light broke along the triangles. GridMesh.normal now blends the one- and two-cell slopes (45 / 55): smoother shading
  on the same heights and collision (the land cache rebuilds once). The shader adds broad ~15 m undulations to the shading normal.
  Silhouettes are geometry (the 2 m grid near, the 4 m twin past LAND_FAR_BEGIN) and are unchanged.
- **Far relief.** Past 32 m the heaviest layer keeps its normal map at the far tiling (Medium and High; one fetch), at a light 0.35
  that fades out by 150 m. At 0.85 (first try) the far tiling's stones and salt plates quilted whole fields into 5 m cells.
- **Crags and meadow.** Per-layer albedo gain in the shader: turf, moss and moor turf brighter and greener, scree and cliff warmer;
  the crag and heath tints warm; the meadow takes more moss, soil and clay patches.

## The weather's surface cover (GROUND_COVER)

The weather-world branch's cover (core/weather/surface_cover.gdshaderinc: snow, puddles and flood with footprints, ash and scorch,
frost and ice, dust, litter) is wired into realm_ground.gdshaderinc behind `#define GROUND_COVER`, because the include and its
global uniforms (project.godot: cover_tex, cover_land, cover_rect, cover_on, ...) exist only on that branch so far:
- vertex: `cover_lift(wpos, wnrm)` raises the ground under deep snow (High: cover_q.x);
- fragment, after the ground is made: `cover_surface(cover_at(wpos), wpos, wnrm, cue, porous, pool, ...)` in the ground's own colours
  (ALBEDO / (tint * brightness)), then graded back; cue = max(damp, crevices, the height blend's low grains on flat ground); porous
  1 on soil, 0.6 on paving and rock; pool = flat_k; AO fills under what lies on the ground;
- with it on, the ground's own `wetness` darkening and puddles and its `frost` rime stand down (the cover owns them); the frost
  glitter and the wet sheen lobe in light() stay.
When the weather-world branch merges: realm_ground.gdshader conflicts (that branch edited the old single-file shader). Take this
branch's realm_ground.gdshader (the High wrapper) and drop that branch's three hunks to it (the include line, the cover_lift lines in
vertex(), the cover block at the end of fragment()): all three live in realm_ground.gdshaderinc now. Then add `#define GROUND_COVER`
above the `#include` line in realm_ground.gdshader, realm_ground_medium.gdshader and realm_ground_low.gdshader. Untested here (the
include cannot compile on this branch).

## Numbers (one A/B pair, 25 Nov, High, perf tour, vsync off, uncapped, --loading; NOT VALID. Luke, 25 Nov: perf is not to be tested, he judges it himself)

A = this branch with the 24 Nov ground shader swapped back in (perf_tour --shader=, the old code over the new library: the same
texture fetch cost per layer), B = this branch. Both tours ran while other agents' captures and Blender bakes shared the Mac
(load average 12-41 before, 14-27 after) and two capture windows shared the GPU: every point of both tours sat pinned at
~16 fps (render-cpu ~57 ms a frame, the window throttled), so the pair cannot separate a fraction of a millisecond.

| | mean fps (36 points) | mean 1% low |
|---|---|---|
| A (old ground) | 15.94 | 12.39 |
| B (new ground) | 15.84 | 11.75 |

B's path phase was cut by the memory guard (macOS pressure from the other runs); A's path TOTAL was 14.9 fps, 1% low 10.3.
What the design costs by construction: High fetches 4 layers x 2 (the old shader fetched every layer above 2 % weight, up to 8 x 2,
plus the salt pair) plus 6 parallax fetches inside 10 m and 2 small ground-map fetches; Medium 3 x 2 + 2; Low 2 x 2 + 2 (fewer than
the old shader on mixed ground). The lead's quiet-machine pair decides the gate (High: 120 fps mean, 1% lows >= 100).
GroundMap's build: ~0.6 s of worker threads behind the loading cover under that load (rows 0.56-0.61 s).

## Still owed

- The quiet-machine A/B pair against the High gate (above), and a Medium and Low look check (only High was captured).
- Rain and frost in a real storm (weather_life's own `wetness` / `frost`): puddles not seen in the forced-global shot.
- The crags stay the bluest ground under the moon; the meadow at (60, 120) reads dark and plain under its willows.
- The far field (past 32 m) is albedo only: the swells and patches carry it, but a distant slope is still smoother than near.
- A per-tile stochastic (hex) tiling was not done: the warp, turns and the far scale hide the repeat in every capture so far.
