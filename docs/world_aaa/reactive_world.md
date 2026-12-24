# The reactive world

Luke, 24 Nov: grass and bushes that bend as you pass, footprints and trails in mud, snow and ash, water that ripples where you
wade, cloth and banners in the wind, birds lifting off as you approach. "If animations are not as smooth as butter, you must send
back." This file is the research and the design; the code is `core/world/reactive/`.

## Research

Sources read (web search, 24 Nov). Findings are what the sources say; where a source gave no detail it is said so.

- Sucker Punch, "Procedural Grass in Ghost of Tsushima" (GDC 2021, Eric Wohllaib; gdcvault.com/play/1027214) and the PlayStation
  blog on Tsushima's wind (gamedeveloper.com, "Using vorticles to simulate wind in Ghost of Tsushima"): grass is generated per
  blade on the GPU in tiles of textures; the wind is a field, and things moving through it disturb it. The search found no
  primary text on a trample render target, so the design below is the common pattern, not a claim about their internals.
- Godot practice: GDQuest's interactive snow demos (github.com/gdquest-demos/godot-shaders) draw footprints into a SubViewport
  that persists and is read as a displacement and blend mask; a godotshaders.com "car tracks on snow or sand" page does the same
  with viewport textures; hexaquo.at's grass series part 3 (animating and interacting with grass in Godot) uses a texture of
  displacers read in the vertex shader. Forum threads report the wake not persisting when the object moves (a texture that scrolls
  with the camera is the cause): hence a torus that never scrolls, below.
- Batman Arkham Origins, "Deformable Snow Rendering" (GDC 2014, Colin Barre-Brisebois): a height map that deforms from walking,
  falling and fighting, and gradually refills. Tomb Raider (2015, "deferred deformation") keeps the deformation separate from the
  geometry it moves. Our lean-and-flatten field is the same idea for blades: write a small map, read it where things are drawn.
- Water: GPU Gems ch. 1 (effective water simulation) and Hugo Elias's ripple method are heightfield simulations; a Three.js
  forum thread (screen-space ripples with world-space player movement) anchors the ripple texture in the world, not the screen.
  A 0.5 m heightfield cannot hold a 1 m ripple (four texels to a wavelength), so wading rings are analytic: each ring is a wave
  packet computed in the water shader from a 16-texel event list (sharp at any range, nothing for the CPU to simulate).
- Cloth: vertex-shader sine flags anchored by a UV mask (GDQuest's Godot flag shader), a rotation from the object's place and the
  game's wind direction (Sails of War), Borderlands 3's wave map angled to the wind. Ours: the weather's wind direction and
  strength lean the cloth downwind, a gust runs through it, a little flutter crosses it; flags on poles also swing round.

## Design

All of it is camera-local, pooled and fixed-size (`ReactiveQuality`, tiers like `LightingQuality`), attached from `world/main.gd`
by `reactive_world.gd`, which keeps up to 16 "slots": the wanderer (or the horse he rides), other horses, the nearest foes.

1. **Trample field** (`trample_sim.gd`, `trample_sim.gdshader`, `trample.gdshaderinc`). A 96 or 128 px RGBA16F texture over a
   64 m torus (u = fract(x / 64)), made by two SubViewports ping-ponging every frame. R,G: the way the grass was pushed (signed);
   B: how flat it was trodden. Each step: decay by exp(-dt / tau) (lean 4.5 s, flatten 16 s: the spring-back is dt-damped, so
   smooth at any frame rate), then each slot's segment (where it was this frame, where it is) lays a push away from the segment and
   a flattening, keeping the larger. A texel finds the world spot nearest the camera that maps to it, so nothing scrolls or
   resamples: no blur, no pop. Texels past 30 m from the camera are wiped each step and the shaders fade the read out over 22-29 m,
   so a trail from 64 m back never slides in ahead. The grass (`world/zones/foliage.gdshader`) and ground cards and shrubs
   (`realm_foliage.gdshader`) read it in the vertex stage (one `textureLod`) and lean their free ends along it and lower them. The
   wanderer's own instant `push_pos` stays as it was.
2. **Footprints** (`footprints.gd`, `footprint.gdshader`). A 128-quad pool of flat quads on the terrain (the Tracks pattern) with a
   boot or hoof shape in the shader; a slot that has walked a stride (about 1.1 m walking, more at speed; a horse lays a diagonal
   pair) lays one. Ground by RealmLand's dominant biome: mud (dark press, raised rim, wet sheen from the `wetness` global), ash
   (dark soft-edged crust break), salt (a shade under the crust), earth (faint, strong when wet), rime (any ground at `frost`
   > 0.35: a crisp dark mark in the white), stone (none). Life 25-80 s by tier, longer on mud, wet ground and in frost. A pooled
   puff (`puff.gdshader`: camera-facing, swelling, fading) kicks up dust, ash, salt or mud spray above 3-4 m/s.
3. **Water** (`ripples.gd`, `ripples.gdshaderinc`, `realm_water.gdshader`). A slot in water adds a ring every 0.16-0.5 s by speed
   (a breath of a ring when still, a plunge and three splash puffs on entering). The shader sums up to 16 rings as wave packets
   (0.3 m start, 1.5 m/s, widening, 3 s life, eased in over 0.14 s) into the surface normal and a faint crest glint. A new ring
   takes the oldest slot, so a running ring is never cut off.
4. **Cloth**. `cloth_wind.gdshaderinc` (`cloth_wind(origin, k)`) reads the weather agent's globals `wind_dir` and `wind_strength`
   and is used by the Sky Chain's pilgrim cloths. `Sway` flags (every banner and washing line made with `Sway.flag`) turn
   round their pole toward `Sway.wind_yaw` (read from `wind_dir`), eased, quicker in a stronger wind. Since 24 Dec every hung cloth of the
   Blender props (banners, awnings, washing, tents, hides, scarecrows) moves too: `core/world/reactive/cloth_free.gd` lays how free each
   vertex is in its colour's alpha as the model is read, `cloth_free.gdshaderinc` moves it (a new cloth prop needs a rule there). The wanderer's robe
   and NPC robes are skinned cloth with their own lag and are left alone.
5. **Life**. Audited, mostly already there: perched birds and crows take off by approach (`flee_r`, 1.6x when running or mounted
   past 5.5 m/s; one crow takes the roost), the director alarms them when a skill is cast, the wanderer is hurt, a foe dies or a
   boss wakes; herds startle and bolt, field mice flee, `light_moths` gathers moths at his lantern and scatters them when he runs.
   Added here: the grass answers all of them too (the field takes the foes and horses), and splashes answer the wading.

## Shader globals

Defined here: `trample_tex` (sampler2D), `trample_on`, `ripple_ev` (sampler2D), `ripple_n`, `ripple_now`. The trample field's A channel is the trodden TRAIL in snow, ash and mud (written per slot, `TRAIL`; fills back in over
4 minutes, one while snow falls): the weather cover (docs/world_aaa/weather_world.md) presses its snow down along it. Prints read the
cover where they lie (snow, mud, puddle, ash with embers, dust; footprint.gdshader), and a step into a puddle rings and splashes. Read, defined by the weather
agent: `wind_dir`, `wind_strength` (the cloth); `wetness`, `frost` (the prints). `push_pos` unchanged.

## Smoothness (Luke's rule)

Spring-back and decay are exp(-dt / tau) (rate-independent); the field steps every frame at every tier (no stepping to
interpolate); the torus never scrolls (no resample, no pop); rings and puffs ease in and out; flag turn is eased; footprints fade
in over 0.08 s. A footprint pool wrap can retire a print still visible (128 prints at about one a metre: 100+ m of trail).

## The air (29 Nov)

`core/weather/air_push.gd` is the one place that says where the air is being pushed. ReactiveWorld hands it the primary
pusher (the wanderer or his horse) every frame; `Vfx.ring`, `Vfx.scorch` and a big `Vfx.impact` add blasts. It publishes
`air_body`, `air_vel`, `air_blast`, `air_blast_k` (project shader globals). Readers: `weather_air.gdshader` (the drop layers
are looked up where their drops came from, so the field opens round the body and is thrown by a blast; rain swerves a quarter
as far as snow, ash and embers) and WeatherFx's near pools through two particle attractors on render layer 16. Anything else
that should feel it (fire embers, motes) can read the globals or join layer 16; spell particles must not (the body attractor
sits on the wanderer). Studio check: `zz/atmos_studio.tscn -- --wx=blizzard --body=6`.
