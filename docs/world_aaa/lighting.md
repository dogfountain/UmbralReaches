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

## The AAA night (24 Nov, the rendering pass: "consider that what we have now is only single a")

What the night captures showed before this pass (`base` set): one dark navy tone with little colour separation; moonlit forms barely
read (the fill from the moon's far side was 55 % of the moon, so the lit and the shaded side of a wall differed by under 2:1);
fires lit a small hot disc; no light shafts anywhere (the fog's albedo was (0.024, 0.04, 0.11): nearly black air scatters
nothing, and the 24 x 12 froxel grid is ~37 px a froxel, far coarser than any canopy gap); the aurora the most striking thing.

### Research (how AAA night scenes are lit)

- **A moon KEY with a readable value structure.** Most games light with a directional key and ambient or probe fill (Shaver and
  co., GDC 2018 level-design workshop "How to light a level", radiator.debacle.us); contrast is the key-to-fill ratio, separate
  from overall brightness, about 3:1 as a starting point and higher for drama (Game Developer, "Lighting design fundamentals:
  using contrast in your game"). A night keeps the moon soft and slightly desaturated blue and lets the secondary lights do the
  storytelling (Unity, "How to create atmospheric environments on a budget"). Here: moon 1.12, fill 0.22, ambient 0.11, about 4:1.
- **Warm/cool contrast and night vision.** Ghost of Tsushima simulates low-light vision (a Purkinje shift: the darks go blue as the
  rods take over) with its own tonemapping colour space and white balance (J. Patry, "Real-Time Samurai Cinema", SIGGRAPH 2021
  Advances, advances.realtimerendering.com/s2021). Here: the grade's hue pull is weighted to the darks (`pull_lit` 0.35), so
  shade goes blue-violet while moonlit faces keep their local colour, and warm light is protected; jewel saturation at dark-to-mid
  values only where colour already is (`jewel` 0.45).
- **Volumetrics are the key light's shadow map inside a froxel medium.** Hillaire, "Physically Based and Unified Volumetric
  Rendering in Frostbite" (SIGGRAPH 2015, ea.com/frostbite); Wronski, "Volumetric Fog" (AC4, SIGGRAPH 2014): shafts are the
  canopy's real shadow in the medium, not cards. Godot's volumetric fog is that method (docs.godotengine.org/en/4.7/tutorials/3d/
  volumetric_fog.html): Volume Size / Depth set the froxel grid (larger: detail, smaller: speed), temporal reprojection smooths
  and can trail fast lights, a light's Volumetric Fog Energy sets its scattering (0 drops it from the fog's work).
- **Local density where shafts should read** (Ghost of Yotei added local fog volumes; the lead's research), the open land kept
  clearer; **moving cloud shadows** over the land and through the fog (RDR2's world cloud map; Ghost of Yotei's light-space cloud
  shadows that make god rays visible far from the camera).
- **Local lights in the medium** (TLOU2's volumetric effects): fires and windows scatter into the air near them, shadows on the
  nearest one or two only.
- **Lens flares as shipped**: sprite and ghost elements with real occlusion and a starburst kept apart from the ghosts (Capcom RE
  Engine's flare talk); physically based flares (Hullin et al., SIGGRAPH 2011) cost too much. Restrained: a cartoon flare is a fail.

### What was built (every row in `LightingQuality`, its tier by the Settings preset)

| Feature | Low | Medium | High | Where |
|---|---|---|---|---|
| Moon key 1.12 (silver-blue 0.76, 0.83, 1.0), fill 0.22 (deep violet), ambient 0.11 | all | all | all | atmosphere.gd |
| Fog albedo (0.07, 0.075, 0.12) (was 0.024, 0.04, 0.11), fog emission 0.07 (was 0.11) | (no froxel fog) | yes | yes | main.gd, atmosphere.gd |
| Froxel grid `FOG_GRID` | 24x12 | 48x32 | 96x64 | atmosphere.gd `_fog_grid` (global, set on change) |
| Froxel blur `FOG_FILTER` (off: beams, not glow) | on | on | off | atmosphere.gd `_fog_grid` |
| Fog density x `FOG_DENSITY_K` (the finer grid's tuning) | 1.0 | 1.25 | 1.35 | atmosphere.gd |
| Moon fog energy `MOON_FOG_ENERGY` (x the weather's shaft_mul) | - | 0.9 | 1.5 | moon_course.gd |
| Canopy haze `CANOPY_HAZE`: a FogVolume following the camera, density by the tree bodies (FloraBody/TreeBody) within 22 m, wind-drifting noise | cards | 0.05 | 0.068 | night_air.gd, canopy_haze.gdshader |
| Moon shaft cards (realm_vistas.gd) | shown | hidden | hidden | the Low fallback |
| Cloud shadows `CLOUD_SHADOWS`: a shadow-only quad 58 m up, world noise, cover/speed/dir from the weather | off | on | on | night_air.gd, cloud_shadow.gdshader |
| Fire haze volumes `FIRE_HAZE_D` round the bounce slots' outdoor fires | 0 | 0.03 | 0.04 | light_director.gd |
| Brazier pool: range x1.4, attenuation 0.78; bounce 0.26 x energy, range x2.2; beacon fog 0.9; lava fog 1.4 | all | all | all | light_policy.gd |
| Lens flare `FLARE`: halo / + starburst, 4 ghosts, streak; 12 depth taps of occlusion | off | halo | full | world/post/lens_flare.gdshader |
| Grade: pull_lit 0.35, jewel 0.45, shadow tint deep blue-violet, contrast 1.36 / pivot 0.18; region grade relative | all | all | all | grade.gdshader, grade_material.tres, region_grade.gd |
| The weather's light (WxState.light, eased; identity until it lands) | all | all | all | night_air.gd, moon_course.gd, zone.gd, brazier.gd, interiors.gd |

Every weather kind lights the world now: until the weather intensity agent publishes WxState.light, `core/world/weather_light.gd`
derives the same fields from the kinds' weights at the camera (WxState.w), row by row from the table in weather_lighting.md
(strengths multiply, additions add, colours lerp by weight, cloud cover takes the most). When WxState.light lands, NightAir reads it
instead. Lightning also leaves an afterglow: a cold sky light dying over ~1.5 s after each flash (the flash is the weather's).

The weather's light, field by field: key_mul / key_color -> the moon (Reg.light_key / light_tint, multiplied in by the moon
course); ambient_mul -> an offset on the ambient energy; ambient_tint, sky_emission, sky_tint, sky_dir -> one shadowless
"SkyLight" directional (a fire sky's underlight, an aurora's wash); fog_density_add, fog_albedo, fog_emission, fog_aniso -> the
medium; shaft_mul -> the moon's fog energy and the canopy haze; cloud_cover / speed / dir -> the cloud-shadow quad; exposure_bias
-> the eye (Zone._adapt_eye, stops, capped at 1.15); fire_mul, lamp_flicker -> Brazier and Interiors.Flicker (open fires);
local_lights -> the LightDirector governs every light that enters the tree. The lightning flash's directional with shadows on
High already lives in weather_bolts.gd (the weather agent's), so it is not duplicated here.

Warm-up: the canopy haze volume stays drawn (at no density) for 4 s after load, so its fog pipeline compiles behind the cover;
the cloud quad and the flare are drawn from load (a clear night has cloud cover 0.18); no other new pipelines.

### Rejected, and why

- **SDFGI** (fire bounce as real GI). The Godot docs call it the most expensive GI (recent dedicated GPUs, cascades 4 or fewer);
  on this Mac SSIL alone measured +2.8 to +5.6 ms (r35 bench), and SDFGI costs more than SSIL; it re-voxelises its cascades as
  the camera crosses a 1.1 km Realm, a hitch source on the one complaint Luke ranks first. The gate (120 mean, 1% low >= 100)
  has about 1.6 ms of headroom for every AAA agent together. Priced in the perf tour with `--attrib --try=sdfgi` (numbers below).
- **VoxelGI / baked probes for towns and interiors.** The towns and rooms are built at runtime; a VoxelGI bake at load is
  seconds of main-thread work and its data would be rebuilt on every streamed area. The bounce pool (the nearest fires' wide,
  shadowless, warm omnis) does the visible part (walls and faces round a fire) for ~0.15 ms.
- **SSAO / SSIL.** SSAO cut by Luke on 14 Nov (0.6 ms of a fight frame); SSIL +2.8-5.6 ms. Contact darkening stays the decal
  pool (contact_ao.gd) and the models' baked AO.
- **Screen-space contact shadows.** Godot 4.7 has none built in; a compositor pass would be ~0.3 ms and a new compute pipeline.
  On High the moon's near split is ~1 cm a texel (2048 atlas, 2 splits over 44 m, the first to ~10 m), which already gives
  contact-sharp shadows where the eye is.
- **Specular occlusion.** Already on: Godot 4.4+ derives it from the materials' AO (BaseMaterial `disable_specular_occlusion`
  is off by default), free.
- **Moonlit rim on foliage edges.** The characters have the moon-side rim (char_look.gdshaderinc, `moon_dir_w`); the foliage's
  shader is the flora agent's (owed to them: a back-lit edge term toward `moon_dir_w`).
- **A second fire shadow.** The nearest fire casts (PCSS, eased); a second is another dual-paraboloid render of the scene for a
  shadow the bounce and haze already sell.

### Look-dev (windowed captures at High, 1600 x 900, every frame read at full size)

| Round | What it showed | What changed |
|---|---|---|
| base (master, 24 Nov) | Hearthward, the Keg, Weirford, the Spire, Lastlight, the Waiting Field, the Thornwood, the fen, a brazier: navy everywhere, walls on the moon's far side lit to half, the fire a hot disc, no haze at all | the brief |
| r1 / r2 (key 0.96 / fill 0.14, then fill 0.22) | moonlit and shaded faces apart; the far side of Lastlight's wall went black at 0.14 | fill 0.22 |
| v1-v3 (fog density, albedo, emission variants) | raising density only darkened (extinction); albedo 0.6 at density 0.08 proved the froxels work (a warm milk round the brazier): the near-black albedo was why nothing scattered | albedo 0.07-0.12, emission 0.07, the haze volumes round fires |
| v4 (moon fog 1.5, albedo bump) | the Waiting Field gained layers of moonlit air between its trees; a warm halo over the brazier | adopted |
| v5 (moon 1.2 vs grade contrast) | the key's strength read better than more S-curve | moon 1.12, ambient 0.11, contrast 1.36 |
| f1-f3 (NightAir, flare) | the canopy haze never rose: the realm's tree bodies are FloraBody, not TreeBody; the flare read as a cartoon star | FloraBody counted; flare cut to a third |
| f4 (canopy haze x1 / x2 / x3.5 in the Southwood and the Thornwood, eye height toward the moon) | x1 a faint glow under the crowns; x2 the moon's light in the air with columns where the canopy opens and trunks standing dark against it; x3.5 milk | CANOPY_HAZE 0.05 / 0.068 |

| fin (the final round) | the Southwood toward the moon: blur on, a lit haze; blur off, shafts; blur off at 96 x 64, crisp shafts between the trunks (the headline); the Keg's floor warm; Hearthward, Lastlight, the Waiting Field, the Spire and the fen: moonlit forms by value, fires as the brightest things, layered moonlit air; the flare a soft halo, a faint six-point star and two ghosts | FOG_GRID 96 x 64 and FOG_FILTER off on High |

### Performance

Luke, 25 Nov: perf is not tested this round (he judges it himself later); nothing is held back for frame rate. Two partial A/B
tours were taken before that call, both on a saturated Mac (load average 30-77, another capture window open) and both ended by
the memory guard: master ran 13-15 fps in them, so they price nothing. The expected costs in LightingQuality's header stand
until Luke's own run; `perf_tour --attrib --try=sdfgi,ssil,ssao` prices the rejected GI paths and the `fog grid` pair prices
the froxel grid against 24 x 12 when wanted.
