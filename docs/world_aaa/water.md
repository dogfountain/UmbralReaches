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

### Weather
Wind ripples: two octaves advected along `wind_dir`, amplitude by `wind_strength`; storm chop (a long, strong swell) above 0.55. They are plain uniforms
(defaults 0.8,0.6 / 0.25) because the weather publishes no wind global yet: `WaterFlow.set_wind(dir, strength)` pushes them to every water material
(once a `wind_dir` / `wind_strength` global exists, replace the two uniforms by `global uniform`). Rain rings: the existing `wetness` global (rises in rain, lingers after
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

## Tiers (expected cost, High at 1080p, full-screen worst case, vsync off; measured once at the end)

| Feature | Low | Medium | High | Cost (High) |
|---|---|---|---|---|
| Flow normals + streak foam | 1 octave | 2 octaves | 2 octaves + eddies | ~0.10 ms |
| Caustics | 1 layer | 2 layers | 2 layers | ~0.04 ms |
| Shore foam / lap line | on | on | on | ~0.02 ms |
| Wind (1 / 2 octaves), rain rings | wind 1 octave, no rings | wind 2, rings x1 | wind 2, rings x2 | ~0.03 ms |
| Plankton glints | off | on | on | ~0.02 ms |
| Plunge churn | rings | + boil foam | + bubbles | ~0.02 ms |

Total ~0.2 ms High, ~0.12 ms Medium, ~0.06 ms Low, on water pixels only; far water (> 60-120 m) skips the ripple and flow detail (the existing `rk` gate).
The flow map: 117 x ~230 RGBA8 (~100 KB), baked once at load (~15k nearest-point reads).

## To capture (Luke's judgement)
Night, clear: the Sorrow at the weir (z 80) and at a narrows, looking along and across it (foam streaks, no pop in a 10 s clip); the shore of Stillwater (lapping line);
a shallow ford by day-cycle lights (caustics); the Falling Mountain's pool (boil, rings, motes); the fen (green glints, a fire's reflection); a storm and a drizzle (rings, chop). Compare Low/Medium/High.
