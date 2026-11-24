# AAA lighting for the night

Luke, 24 Nov: "from the sky rework, make sure the lighting in the game is triple a, research on this", "lighting is so important".
Standing direction (memory): a dark night and a dark land, a darker moon, the landmarks, fires and windows the bright things; and
(24 Nov) "extremely vibrant but still dark fantasy": saturated jewel tones at dark values, luminous accents. The sky was reworked
on 24 Nov (the vortex dim and high, layered stars, a crisp moon, high haze): the lighting now builds on that sky.

## What AAA night lighting does (research)

Sources: RDR2 lighting analyses (gamedesignskills.com "games with best lighting", GamingBolt tech analysis, imgeself's RDR2 graphics
study): voxel-based volumetrics so light shafts come through trees and fog unplaced, moonlight's sheen on wet ground, the moon
washing out nearby stars, higher-quality GI and AO for night. Film and game lighting guides (Epic's lighting-and-colour docs,
Unity's "atmospheric environments on a budget", Game Developer's "lighting design fundamentals: contrast"): a cool, faint, wide
fill under a soft directional moon key; warm, strong, LOCAL practical lights (windows, fires) for warm-cool contrast that leads the
eye; low-key lighting with deep shadows for dark fantasy; light motivated by a visible source. Godot 4.7 docs (SDFGI, SSIL, SSAO):
SDFGI is the most expensive GI (recent dedicated GPUs; cascades 4 or fewer; Y scale 50-75%; max distance under the far clip); SSIL
is half-resolution indirect light for small-scale detail; SSAO has a significant cost (Luke cut it on 14 Nov: 0.6 ms of a fight frame).

## The plan (every item measured once at the end against the frame budget; stutter is Luke's top complaint)

1. **Moon key and sky ambient.** The moon stays the soft cool key (its energy is the lead's: 0.88, fill 0.48). The ambient takes
   colour from the new sky (a dark blue-violet from above, darker and warmer from the ground's bounce below) instead of one flat
   colour, so shadowed faces vary with what they face. Never brighter on average than now.
2. **Bounce from fires.** Every lit fire and lit window gets a faint, wide, shadowless bounce tinted by the ground and walls it
   lights (warm amber on stone, deeper on earth), within the LightDirector's budget, so a fire lights the people and walls round it
   like a fire, not a spotlight.
3. **Contact occlusion without SSAO's cost.** Ground-contact darkening for props, trees, buildings and characters: baked AO in the
   models (most Blender props have it), a cheap contact-shadow term (a blob AO decal or a vertex AO under trunks, rocks and walls,
   foot shadows for characters), and SSAO only on the High preset if the end measurement allows it at half resolution.
4. **Volumetrics.** Moon shafts through tree canopies and ruins (the froxel fog's anisotropy and the moon's fog energy), fire-lit
   haze halos at fires (fog energy per light class, no "pink balls"), ground mist layers in hollows and over water at night, tinted
   per region (the colour agent's tints).
5. **Water and wet.** The moon's glint path on water (specular in the water shader toward the moon), wet ground's moon sheen after
   rain (roughness by the weather's wetness), fires reflected in pools.
6. **Characters read.** A moon-side rim on the wanderer, the foes and the folk (the grunt shader's rim and the wanderer's), tuned to
   read at night without looking ghostly; the wanderer's lantern lights his face and hands; foes' eyes and glows readable.
7. **Interiors and exposure.** Eye adaptation between a firelit room and the night (auto exposure with a slow, natural speed;
   a room's warm bounce and window shafts).
8. **Tone and grade.** AgX tonemapping and a filmic contrast curve that keeps deep blacks and rich, saturated colour at dark
   values (the colour agent owns region_grade.gd's per-biome saturation; this pass owns exposure, contrast and the tone curve).
9. **Shadows.** The nearest fire's soft shadow (light_director) with contact hardening; moon shadow softness by distance; tree
   canopy shadows on the ground at night.

Every change goes through LightPolicy and the LightDirector (one table for brightness, fade and shadows), keeps the glow budget
(0.62 / 0.06 / 1.15), and is judged in captures at night: the spawn square, the meadow road, the Thornwood under the canopy, a
camp fire, a lit window, the fen's water, an interior (the tavern), a fight with the wanderer and a foe.

## System and budget (Luke, 24 Nov: "Create a fully triple a lighting system, but performance cost shouldn't be crazy")

One system: every lighting feature is a named tier in one LightingQuality table, driven by Settings' presets (Low / Medium /
High), with its cost beside it. The whole rework costs at most +1.0 ms GPU at High and +0.3 ms at Medium over the 24 Nov baseline
(1080p, Luke's Mac, Metal), and +0 at Low. Split: environment ~0.6 ms, local light ~0.4 ms at High. No SDFGI. Half-resolution
SSIL or SSAO only at High and only inside the budget. Prefer zero-per-frame techniques: baked sky ambient, tone and exposure curves,
fog parameters, shader math. Bounce lights capped to the nearest few fires; contact occlusion by a capped decal pool near the
camera. Low must still look good and dark-fantasy, never broken. Measured once at the end (perf_tour, vsync off, --loading).

## System and budget (Luke, 24 Nov: "a fully triple a lighting system, but performance cost shouldn't be crazy")

One system, tiers by the Settings preset (Low = Performance, Medium = Balanced, High = Cinematic). Whole-rework budget at 1080p on
Apple Silicon: at most +1.0 ms GPU at High, +0.3 ms at Medium, +0 at Low. The environment half is `core/world/lighting_quality.gd`
(the table lives in its header and its consts, one place); the local-light half is the LightDirector's and is merged in here by the lead.

| Feature (environment) | Low | Medium | High | Expected cost | Without it |
|---|---|---|---|---|---|
| Sky ambient (up violet, down warm bounce; baked in the radiance) | 0.45 share | 0.60 | 0.60 | 0 | one flat ambient colour |
| Moon shafts (moon's fog energy, anisotropy 0.62) | off (no froxel fog) | 0.30 | 0.34 | 0 | haze only, no beams |
| Ground mist (depth-fog height density x) | 1.0 | 1.35 | 1.5 | 0 | thinner haze in hollows |
| Eye adaptation (script, exposure 1.0 -> 0.9 in warm rooms, 4 s back) | off | on | on | 0 | one exposure everywhere |
| AgX contrast 1.3, grade black crush 0.045, highlight gain 0.10 | on | on | on | 0 | the old curve |
| Moon shadow atlas | 1024 | 1024 | 2048 | +0.25 ms | softer contact edges |
| SSAO / SSIL / SDFGI | off | off | off | (SSAO half-res +0.3-0.6 ms if tried) | as today; contact darkening is the local-light agent's baked/decal work |

Environment total: about +0.25 ms at High, 0 at Medium and Low.
