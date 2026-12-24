# AAA water for the Realm

Luke, 24 Nov: "make the world triple A" (water listed first: today it mostly sits still) and "find a good aesthetic for the water as
well, it should be vibrant". Builds on `basis.md` (extremely vibrant but still dark fantasy) and `lighting.md` (tiers, budget: the WATER
rows live in `core/world/lighting_quality.gd`).

## Research

- Flow maps, two-phase blending: Alex Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010 Advances course
  ([slides](https://www.advances.realtimerendering.com/s2010/Vlachos-Waterflow(SIGGRAPH%202010%20Advanced%20RealTime%20Rendering%20Course).pdf),
  [summary](https://www.slideshare.net/slideshow/siggraph-2010-water-flow-in-portal-2/4899875)). A map of 2D vectors distorts/advects a
  normal pattern instead of scrolling it; two layers half a cycle apart, cross-faded by a triangle wave, hide the reset (no pulsing). Repetition is the second problem:
  here the pattern's frame is rotated per pixel to the flow and each layer is offset, so it never tiles along a straight line.
- Uncharted's water ([Water Technology of Uncharted, GDC 2012](https://www.slideshare.net/slideshow/water-technologyofunchartedgdc2012/12977478)):
  flow-scrolled normals, foam by thresholding a gradient field modulated by wave amplitude, colour and refraction by the depth between surface and bed.
  Taken: foam = a threshold on a flowing noise whose threshold drops where the water is fast; colour by depth.
- Sea of Thieves ([The Technical Art of Sea of Thieves, SIGGRAPH 2018](https://history.siggraph.org/wp-content/uploads/2022/09/2018-Talks-Ang_The-Technical-Art-of-Sea-of-Thieves.pdf)):
  foam round anything that intersects the surface by comparing the depth buffer, foam that disperses and softens. Taken: shore and rock foam from the
  scene depth (the pool shader already reads it), with a breathing threshold so it laps.
- Caustics: [NVIDIA](https://developer.nvidia.com/blog/generating-ray-traced-caustic-effects-in-unreal-engine-4-part-2/) notes most raster engines
  fake them with scrolling textures. Ours: two drifting domain-warped noise fields, bright where they cross (a network of light lines), no texture.
- Not found as a citable source: plunge-pool churn. Designed from how falls read: a white boil under the fall, bubbles rising through it, rings going out.
- Aesthetic references named by Luke / the lead (not researched online): Enshrouded's saturated stylised-real water, Ghost of Tsushima's jewel-toned
  rivers, Ori and Hollow Knight's luminous pools.

## Design

### Flow (rivers)
`core/world/realm/water_flow.gd` bakes ONE 3 m RGBA8 map over the river's bounds when the fen water is laid (next to `water_tint.gd`, called from
`RealmLand._pools`): R,G flow direction (the centreline tangent over +-6 m, from `RealmLayout.river_near`'s arc length), B speed, A river weight.
Speed: the measured width of the water (probed by `RealmLand.in_water` every 6 m of arc) against the median: narrows run up to 1.9x, wide pools down to
0.6x; above each weir (`RIVER_STEPS`) a slower pool, at the drop a tumble of 1.4 + 5 x drop (cap 3x) fading ~12 m downstream. The shader (`world/realm/realm_water.gdshader`,
block "WATER AAA") advects a stretched noise pattern along the flow in two phases (2.6 s cycle, half a cycle apart, triangle cross-fade, variance-compensated),
so there is no pop and no seam. The old standing ripple is reduced to 25% on the river. Eddies (High): along the banks a static noise mask reverses the flow to 45%
and the stream meanders by up to 0.45 rad; foam gathers there. `RealmLayout` is only read (its `_rv` samples for the tangent).
At a distance (29 Nov) the river glows a little along its flow streaks (`EMISSION += sat * rv * (0.04 + 0.08 * streak)`, held off
under foam), so a river reads as moving water past the range where its ripples resolve. (0.016 + 0.035 first: no change in stills.)

### Foam
- Flow streaks: a threshold on the flowing streak noise; the threshold falls (more foam) with speed (narrows, weir drop), nearness to the bank and eddy mask.
- Shore and obstacles: from the depth fade. A foam band ~0.16-0.3 m thick whose width breathes (sin of time + noise), a thin bright rim at the swell's edge, noise-broken. Rocks
  and posts standing in the water get it for free. More on the river and in wind, quieter on fen pools.
- Moonlit foam: `foam_col` (0.45, 0.70, 0.78) tinted 25% by the region, emission 0.30 x foam: bright and crisp but under the glow threshold (fires stay brighter).

### Shallows and depth colour
`thick` (view ray length in water) drives: luminous shallows (region hue, saturated by `pow 1.6`, emission 0.085 at ~0.3-1.7 m, falling to the dark body),
a faint coloured deep (0.02 x hue): sapphire/teal depths that are coloured not black. Caustics (two layers, High/Medium; one on Low) on beds under 1.7 m of water,
emission 0.30. Wet dark banks: the water's shore alpha ramp and the ground shader's own `damp` term already darken the bank; the water does not touch ground.

### Falls
`fall_water.gd` hands the pool shader a `churn` (world x, z, radius 10 m, gain): outward rings, an outward-thrown boil (white water), rising bubbles (High), plus plankton
everywhere (`bio_floor`), a forced luminous turquoise tint, stronger shore foam and wind. The fall's own sheet/foam shaders and particles are unchanged. The weir's
spill is the baked speed at each drop (white streaks and a fast flow). The Upward Falls' own shaders (`wonders/upward_falls/*`) are not touched.
Each stage of the Falling Mountain's fall has a second, faster veil (`fall_water.gd _veil`: 0.3-0.65 m off the curtain, 0.78 of its
width, speed 12.5 / 14, gain 0.5), so the sheet has depth. Its cliff is a model since 29 Nov (tools/blender/landmark_falling_mountain.py),
the faces 0.5 m behind the curtains; the land's ridge was moved back under it (it stood in front of the curtains).

### Weather
Wind ripples: two octaves advected along `wind_dir`, amplitude by `wind_strength`; storm chop (a long, strong swell) above 0.55. They read the
weather's wind_dir / wind_strength shader globals through core/weather/wind.gdshaderinc, so storms chop the water as they bend the grass.
Rain rings: the existing `wetness` global (rises in rain, lingers after
as drips), one expanding ring per hashed cell, one layer (Medium) or two (High).

### Lake, fen, lit reflections
Slow wind ripples on all still water; the local-lighting agent's `light()` (moon path, fire glint) is untouched and its lobes take the colour of any light, so a
mystery light (violet, cyan) and an amber fire reflect in their own colour.

## Aesthetic: jewel water, dark values

Rule: the body of water stays dark (albedo ~0.01-0.03, emission body <= 0.02), colour comes from the luminous shallows, the sky mirror and small accents.
Nothing exceeds emission 0.55 so fires and windows remain the brightest things.

| Water | Deep (dark) | Shallow (luminous) | Accent |
|---|---|---|---|
| The Sorrow (river) | #02161c | #14c9b8 turquoise over pale stone | moonlit foam #7fb4c7, caustic #10a0b3 |
| Hollow Fen / Reedmere | #02100e | #0a9c7a dark teal | green wisp glints #4dff66, cyan motes #1affd0 |
| Stillwater (lake) | #020a2a | #1a46e0 sapphire | silver ripples (the moon path), foam #b8cde0 |
| Corvin's Mere / glade | #021a1c | #0a9fa0 | cyan motes |
| Thornwood | #0a0418 | #6a2ab8 amethyst | violet glints |
| Barrows / Necropolis | #030a28 | #2040d8 grave blue | pale blue foam |
| Ossuary pool | #0a1218 | #68a0cc eerie bone-blue | bone-white foam #d8e4ea |
| Ashen Rift / Foundry | #0c0808 | #75605c ash-grey | ember reflections #ff7a2a (from the lights) |
| Falling Mountain pool | #01081a | #00a0a8 luminous turquoise | white boil #b8f0f4, bubbles, plankton #1affd0 and #4dff66, teal algae glow on the wet stones (the fall's MossLight) |
| Downs / cairns | #05080f | #6a8fcc silver | silver |

These are carried by `water_tint.gd` (this pass: Stillwater, Ossuary, Rift changed) plus the shader's saturation of that hue; the swatch is the region's tint (hue only: the shader
normalises it to full saturation and keeps the value dark).

## Reflections (29 Nov)

Luke, 29 Nov: "are the water effects good?", then "go ahead" on reflections, a colour pass and contact foam, and "we want really vibrant
water". The water mirrored only the analytic night sky: the engine's screen-space reflections skip blended surfaces, and the water is
blended, so the Drowned Tower, its lit window, the trees and the Sky Chain's bastion stood over water that showed none of them.

- `world/realm/realm_water.gdshaderinc` is the body; `realm_water.gdshader` (Low) and `realm_water_ssr.gdshader` (`#define WATER_SSR`:
  Medium, High) wrap it. `water_flow.gd` swaps the variant by tier (parameters carried over): reading the screen costs a copy of it each
  frame whether a branch uses it or not, so Low draws the shader that never asks and runs as before.
- The reflected ray is marched in view space over the opaque scene (the depth and colour the blended pass can read): 12 geometric steps
  to 90 m on Medium, 20 and a 4-step refine on High. Where it passes behind a surface the colour there is the reflection, tinted with
  the water's own hue as the sky term is (untinted, the mirrored trees greyed the lake); where it meets nothing, leaves the screen or
  the view is steep (fresnel under a tenth), the analytic sky stays. Ripples bend the ray, so a lit window breaks into strokes.
- Tried and dropped: taking the real sky off the screen where the ray runs off to it. Ripples at a grazing look throw its vanishing
  point on and off the screen pixel to pixel, and the two skies blotched the water.
- Screen-space limits: only what is on screen can be mirrored (a window above the top of the view has no reflection), and the
  reflection fades at the screen's edges and past 54-90 m.
- The Drowned Tower's painted window streak (`WindowOnWater`, a 5.5 x 30 m card laid along the window's facing, wherever the eye) is
  drawn on Low only: on Medium and High the window is in the water for real.
- Colour pass: tried (a third off the body and the shallows) and undone the same day on Luke's word; the values above stand.
- Contact line: a thin pale line where anything stands in still water (stair feet, pillars, the island), on every tier.

Cost, measured on the bench `zz/water_ssr_probe.gd` (a tower and a lit window over a pool filling half a 1600x900 frame) on the cloud
machine's software renderer, not a GPU: the reflection adds 55-80 ms to a 75-95 ms frame (+58 to +89 %) at Medium and High, about doubling
what the water's own pixels cost. Not yet measured on Luke's Mac: `perf_tour.tscn -- --only=r37_lake,r37_river,t_reedholm
--attrib=r37_lake,r37_river,t_reedholm --feat=ab --ab-shader=res://world/realm/realm_water_ssr.gdshader=<a copy of realm_water.gdshader>`
prices it there (the cloud machine cannot: a frame of the whole Realm takes ~10 s of software GPU time).

## Tiers (expected cost, High at 1080p, full-screen worst case, vsync off; measured once at the end)

| Feature | Low | Medium | High | Cost (High) |
|---|---|---|---|---|
| Flow normals + streak foam | 1 octave | 2 octaves | 2 octaves + eddies | ~0.10 ms |
| Caustics | 1 layer | 2 layers | 2 layers | ~0.04 ms |
| Shore foam / lap line | on | on | on | ~0.02 ms |
| Wind (1 / 2 octaves), rain rings | wind 1 octave, no rings | wind 2, rings x1 | wind 2, rings x2 | ~0.03 ms |
| Plankton glints | off | on | on | ~0.02 ms |
| Plunge churn | rings | + boil foam | + bubbles | ~0.02 ms |
| Scene reflection (SSR, 29 Nov) | off (the shader without it) | 12 steps | 20 steps + 4 refine | about the water's own cost again (bench, software renderer) |

Total ~0.2 ms High, ~0.12 ms Medium, ~0.06 ms Low, on water pixels only; far water (> 60-120 m) skips the ripple and flow detail (the existing `rk` gate).
The flow map: 117 x ~230 RGBA8 (~100 KB), baked once at load (~15k nearest-point reads).

## To capture (Luke's judgement)
Night, clear: the Sorrow at the weir (z 80) and at a narrows, looking along and across it (foam streaks, no pop in a 10 s clip); the shore of Stillwater (lapping line);
a shallow ford by day-cycle lights (caustics); the Falling Mountain's pool (boil, rings, motes); the fen (green glints, a fire's reflection); a storm and a drizzle (rings, chop). Compare Low/Medium/High.

## 24 Dec: the visuals pass

What was wrong, seen on a bench (`realm_water_ssr` over a sloping bed with stones, posts, a fire and a weir step):

- The current was ruled lines and large soft blobs, with no fine ripple; foam was an even pale line round everything.
- The weirs' drops were a fence of still stripes (the flat sheet's pattern pulled down an upright face).
- The wind's ripples moved by `wind_dir x TIME x a rate that followed the wind`: any change of the wind, an hour in, slid the pattern by
  tens of metres. They run on `wind_gust.y` (the weather's travelled metres) along two fixed axes now, weighted by the wind's direction.
- The Realm's water is one blended sheet sorted by its middle, so by the Realm's middle it was laid over mist and sparks in front of it.
  `render_priority -1` (every realm_water material, set by `water_flow.gd _tier`) draws it before the other blended things.

What it is now (`realm_water.gdshaderinc`):

- Two tiling noise textures with mipmaps, made at load on Godot's own thread (`water_flow.gd patterns()`: a ripple normal map, a foam
  lace), read at several scales and turns. They replace the value noise of the ripples, the flow, the wind and the caustics.
- Foam: every cause (shore, what stands in the water, current, plunge, a wader) gives a density, and the lace is cut by it.
- Refraction (Medium, High): the screen copy the reflection already pays for is also the bed, bent by the ripples and lost with depth
  red first. Two more reads a pixel. Low keeps the blend.
- The light nets lie on the bed's own point, not on the surface over it. Leaves ride the current (Medium, High; near the eye).
- A weir's drop is water falling down its face.
- `water_flow.gd still()`: the same water under a roof (cisterns, cave pools, the drowned halls, the Ossuary's pit): no wind, rain,
  flood or sky on it (`indoors`). These were flat panes. The wanderer rings and splashes in them (`WonderKit.pool_at`).

The flow section above describes the older noise (stretched streaks turned about a cell grid); the two-phase cross-fade is the same.
