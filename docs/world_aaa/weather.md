# AAA weather for the night

Luke, 24 Nov: "make dynamic weather more frequent and much more impactful, wind shears, lightning, heavy rain, ash/fire skies and so much more. weather needs to be triple a";
"there needs to be at least 20 different types of intense weather, with extreme effects and visuals"; "confirm the weather changes the way trees and grass sway";
"if animations are not as smooth as butter, you must send back". The Realm is the 1.5x one (docs/world_aaa/basis.md); the lighting system's tiers and budget are docs/world_aaa/lighting.md.

## What the best games do (research)

Sources searched on 24 Nov (web search; where a result was a fan site or a repost it is said so):
- **Red Dead Redemption 2.** Weather is a systemic layer, not a skybox: rain, snow, thunderstorms and fog change visibility, traction, audio masking and what
  animals and people do; regions have their own weather (the Heartlands see heavy rain every few days with wind and thunder, high mountains leave the cloud
  behind), shadows and light follow the weather, and its transition time, storm probability and wind strength are the tunable levers of the system
  (summary from the gamesradar/gamingbolt/rdr2.org pages and the RealisticWeather mod's published settings; a "Rockstar files" page was not verifiable and is not relied on).
  Lesson taken: weather is REGIONAL and has a rhythm, it changes play (sight, sound), and lightning seen far off is half the drama.
- **Ghost of Tsushima.** Bill Rockenbeck's GDC 2021 "Blowing from the West" (gdcvault.com/play/1027350) and the Game Developer write-up on vorticles: wind is a
  simulation tuned for volume, not accuracy; one wind field feeds foliage, particles, rope and cloth, so grass, leaves, banners and smoke all lean the same way;
  the coarse gust noise is shared between trees and bushes so they match; procedural weather generation drives cloud, light, wind and grass together (gamesradar).
  Lesson taken: ONE wind (four shader globals) read by everything, gusts as waves you can watch cross a field.
- **Ghost of Yotei** tech post (blog.playstation.com): unsettled stormy weather is sold by cloud speed. Lesson: the sky moves faster in a storm.
- **Elden Ring.** Region-bound weather (Caelid's blighted red sky, the Snowfield's frost and fog); weather changes mechanics (rain weakens fire spells and
  strengthens lightning ones: gamesradar, ggrecon), which is what makes weather read as fair and learnable. Lesson: tie each weather to a readable rule.
- **Horizon (Zero Dawn / Forbidden West).** The searches returned nothing on its sky tech, so no claim is made from it; the volumetric-cloud-and-front idea in
  this design is the standard one (a front is a moving body with an envelope, seen as a wall on the horizon before it arrives).

## The design in one paragraph

A **director** (`core/weather/weather_director.gd`) rolls an intense weather every 35 to 80 s from a table of 23 kinds (`weather_kinds.gd`), at most one per
slot (air, sky, ground), with a cooldown per slot so the night always has a rest. An event is a **body** (centre, radius, life). A roaming front starts
upwind and crosses the Realm at 3 to 9 m/s: a storm wall rises on the horizon, lightning flickers inside it, then the rain arrives. A home kind builds over its
region (the Rift's ash, the fen's wisps). A global kind is the whole sky. At the camera a kind's weight is its envelope times a falloff over the distance to the body's
edge, and every published number is eased per frame (`WxState`, 0.6 s), so nothing steps. **Shared systems** draw all of it: one wind driver, one sky shader, four
particle pools, one lightning system, one key light, one lens overlay, one funnel. The old slow front cycle (clear, mist, gusts, drizzle, storm, ...) stays underneath;
the director only raises its rain, mist and wind, so the rain beds, splashes, mist banks and wet ground follow for free.

## The wind (every leaf, blade, trunk, flame)

Four project shader globals, written by `weather_wind.gd` **every frame, eased** (direction 3 s, strength 1.6 s up / 3 s down, turbulence 2 s), read by
`core/weather/wind.gdshaderinc`:

| global | meaning |
|---|---|
| `wind_dir` (vec2) | wind direction on the ground, unit length |
| `wind_strength` (float) | 0 calm to 1 gale (a clear night is 0.2) |
| `wind_gust` (vec2) | x: how far the gust field has travelled (m), INTEGRATED each frame from the eased speed, so waves never jump; y: speed m/s. Phase = `dot(pos, wind_dir) - wind_gust.x` |
| `wind_turbulence` (float) | 0..1: leaves flutter harder, gusts lose order |
| `wx_shear` (float) | a wind shear: a hard crest running down the wind that flattens the field as it passes |

- `realm_foliage.gdshader` (grass, flowers, heather, reeds, bushes, tree leaf cards) and `world/zones/foliage.gdshader`: direction, wave speed and amplitude
  (0.6 in still air to 2.6 in a gale; 1.0 on a clear night = the look it was authored in) follow the weather; gusts are travelling waves; the shear crest bends the field;
  in a gale the leaves show their pale sides (`wind_sheen` scales with the amplitude). The per-material `wind_dir` uniform is gone (the global replaces it).
- **Trees:** `wx_tree()` in the include: a whole-tree lean by height squared (0.0026 h^2 m at full wind, h capped at 14 m: half a metre at the crown, nothing at the root,
  so TreeBody's static collision stays true) and branch sway by distance from the trunk above 2 m. The leaf cards (non-ground) and the new trunk shader
  `tree_bark.gdshader` (the four `realm_foliage_bark_*.tres` are now ShaderMaterials with the same look: albedo, normal, rim, dither fade) call the same function
  with the same root and position, so leaves never detach from branches.
- **Fire:** `brazier_flame.gdshader` leans downwind. **Cloth, banners and trampling** (the reactive-world agent) read exactly `wind_dir`, `wind_strength`, `wind_gust`, `wind_turbulence`.
  Particles: `WxState.dir` / `WxState.strength` (the eased values) steer the weather pools.
- Cost: vertex math only (a handful of sin and one hash per vertex), every tier.

## The twenty-three kinds

Frequency is the scheduler weight (share of rolls; a roll every 35-80 s, one event per slot at a time). Home = where it lives. Every kind eases in 30-110 s, holds, and eases
out, then its slot rests 20-75 s: calm and a clear starry night come back between fronts. "Pools" are the shared particle pools; "light" is the one weather key light.

| # | Kind | Slot / freq / where | Look (peak) | Sound | Light | Play |
|---|---|---|---|---|---|---|
| 1 | Thunderstorm | air, 9, roams (r 280 m, 6 m/s) | storm wall then black deck, forked lightning 16/min (half seek high ground), sheets of rain, lens drops | rain bed, gale, rumble, thunder by distance | cold blue key, flash lights the land (shadows at High) | sight x0.8, fires x0.75; an exposed wanderer on a rise may be struck (telegraphed 1.4 s, 3 m) |
| 2 | Torrential rain | air, 8, roams | downpour streaks, ground spray, flood glints (wet 1.0), heavy lens | rain bed, rumble | dim blue | sight x0.7, fires x0.7, speed x0.92 |
| 3 | Wind shear and gale | air, 8, roams (9 m/s) | shear crests flatten the field, trees lean, flying leaves and dust | gale howl | none | glide pushed 5 m/s along the wind, speed x0.96 |
| 4 | Ash storm | air, 6, rift / foundry / orchard | falling ash, brown veil, orange-lit deck | ash roar | orange ember key | sight x0.55, glide push 2.5 |
| 5 | Fire sky | sky, 5, rift / foundry | burning horizon, deck lit from below, embers rising, orange wash | fire roar | strong orange key from below | fires x1.15 (the fire feeds the fires) |
| 6 | Ember hail | air, 4, rift / foundry / orchard | bright embers falling, ash, fire sky | fire, hail | orange | open-air stones: 3 wounds every ~2.4 s while exposed; a roof ends it |
| 7 | Blizzard | air, 6, crags / anchorholds / plinth / quarry / summit | whiteout flakes, frost creeping in from the screen edge, fog to metres | blizzard howl | pale blue | sight x0.45, speed x0.86, push 3, fires x0.85 |
| 8 | Freezing sleet and frost | air, 6, crags / moor / holds / sorrow | sleet streaks, ice glaze (the frost global), frost at the lens | hail ticks | cold | speed x0.93, fires x0.85 |
| 9 | Hailstorm | air, 6, roams | green-grey storm, hail stones, some lightning | hail clatter | sickly green | 2 wounds every ~3 s in the open; cover ends it |
| 10 | Rolling fog bank | ground, 10, fen / mere / downs / stillwater / necropolis / thornwood / road | fog to 20 m, sky pale | muffled | pale blue | sight x0.33 (for you and the foes: sneak in, or be lost) |
| 11 | Dust storm | air, 5, white pans / downs / saltmarket / road | tan wall, wind-driven dust, shear | sandy hiss, gale | tan | sight x0.5, push 3.5, speed x0.94 |
| 12 | Blood moon | sky, 3, global, mid-night | red sky and land wash, vignette | slow heartbeat | red key | foes stirred: sight x1.4 (they notice from further), Breath regen x0.9 |
| 13 | Aurora storm | sky, 4, global | curtains of green and violet over the north, motes rising | shimmering chords | green key | Breath regen x1.35 |
| 14 | Void storm | sky, 3, summit / rift / henge | violet veins crawl over the sky, gravity-defying motes, violet lightning | low detuned drone | violet key | fires x0.85, sight x0.8, speed x1.04 |
| 15 | Starfall | sky, 5, global | falling-star streaks (36/min), craters glowing on the ground | soft shimmer | pale | none: a wonder, and the glowing craters are landmarks |
| 16 | Bone-grey ghost mist | ground, 5, ossuary / necropolis / barrows / chapel | huge pale wraith shapes drifting, sallow fog | whispers | sickly teal | sight x0.5 |
| 17 | Will-o'-wisp swarm | ground, 5, fen / mere / barrows / stillwater | hundreds of green lights roaming | chimes | green | sight x0.9 |
| 18 | Tornado | air, 3, stillwater / moor / pans / downs | a nested spiralling funnel in the sky layer, debris, shear and gale | low roar and whine | storm | pulls a wanderer within 0.8 r (up to 7 m/s, sprint outruns it), sight x0.6 |
| 19 | Dry lightning | air, 6, moor / downs / road / holds / saltmarket | dust-gold sky, lightning with no rain | rumble | gold | strikes scorch and start grass fires: 22-34 s, within 2.4 m wounds 4 per 1.1 s |
| 20 | Eclipse storm | sky, 2, global | black deck with a copper edge, void veins, copper-violet lightning, ember rain | rumble, void | dim copper | the moon's light x0.55, sight x0.7, fires x1.1 |
| 21 | Volcanic tremors | ground, 4, rift / foundry / quarry / well | rock dust rising, falling rock, camera shake | deep rumble and crumble | ember | a rock lands near him: dust marks the spot 1.1 s before, hurts within 2.5 m |
| 22 | Locust swarm | ground, 4, orchard / downs / road / saltmarket | a dark living cloud round you | buzzing | sallow | sight x0.7, fires x0.9, Breath regen x0.85 |
| 23 | Monsoon | air, 6, roams | a drizzle for 110 s, then the sky opens (cubic ramp): the heaviest rain and lens | rain, rumble | dim teal | sight x0.62, fires x0.6, speed x0.9 |

Expected mix: air kinds about 54 % of rolls, sky 22 %, ground 24 %; with two or three events live at once, something is usually happening or approaching
somewhere, while a night still contains clear stretches (a slot rests 20-75 s, and the quiet last part of the night belongs to the dawn mist).

## Systems

- **Sky** (`weather_sky.gdshader`, one sphere in the sky layer, premultiplied): cloud deck, fire sky, aurora curtains, blood sky, void veins, the storm wall toward the
  nearest approaching body (ragged edge, distant lightning flickering inside it), lightning's light. Blended from every kind present, eased.
- **Particles** (`weather_fx.gd`): four pools (streak, flake, glow, chunk) follow the camera; each takes the profile of the strongest kind that wants it (18 profiles),
  fades out, swaps and fades in. A profile change never pops. Pools are sized by tier and only an `amount_ratio` moves.
- **Lightning** (`weather_bolts.gd`): a real branching ribbon mesh (main stroke, 3 to 5 branches, twigs), flicker (on, off, return stroke, glow), the flash directional light (shadows at
  High), a pooled omni at near bolts' feet, thunder at distance / 343 m/s (crack near, roll far; the `thundered` signal on arrival so the animals still react), strikes on the highest of five
  looks, scorch rings, grass fires, the telegraphed strike on an exposed wanderer.
- **Lens** (`weather_post.gdshader`): rain drops sliding down the glass, frost creeping from the edges, a veil and vignette in the weather's colour; alpha only, no screen copy.
- **Light** (the weather key): one shadowless directional light, the weather's colour; fire sky lights from below.
- **Ground:** the lighting system's `wetness` and `frost` globals follow `WxState.wet` / `ice`; the far cards and moon follow fog and `dim`; the depth and volumetric fog offsets follow `WxState.fog_depth` / `fog_vol`.
- **Sound** (`weather_synth.gd`, `weather_audio.gd`): 15 procedural looping beds, built once behind the loading cover, level eased 0.9 s, a third of their level indoors.
- **Smoothness rule (Luke):** every published value is exponentially eased per frame; the wind globals are written each frame they move; a particle profile swap fades; the sky, light and lens ease 0.9 to 1.5 s.

## Tiers and cost (the WEATHER rows in `core/world/lighting_quality.gd`)

Separate from the lighting budget, only while an intense weather holds the camera (a clear night costs 0): at most +0.9 ms GPU at High, +0.5 ms at Medium, +0.15 ms at Low (expected; measured once at the end).

| | Low | Medium | High |
|---|---|---|---|
| streak / flake / glow / chunk pools | 900 / 260 / 140 / 80 | 1600 / 480 / 240 / 150 | 2600 / 800 / 380 / 240 |
| lens drops | off (tint, vignette stay) | half | full |
| frost at the screen edge | off | on | on |
| key light energy | 0.6 | 0.85 | 1.0 |
| flash light shadows | off | off | on |
| pooled strike omni lights | 0 | 1 | 2 |
| funnel layers | 2 | 3 | 4 |
| wind shaders | on | on | on (shader math) |

Everything is pooled and built once; the shaders and pipelines are drawn once behind the loading cover (`Weather.warm`, called by the loading screen's warm-up): all four pools, the sky,
the lens, a funnel layer, a bolt, a scorch, the flash light, and each burst colour the weather throws; the bark shader is warmed with the other bark materials by `world_warm.gd`.

## Debugging and what to capture

`--wx=<kind>` begins a kind at the camera at its peak and holds it (`--wx-only=<kind>` schedules only that kind). `Weather.director.force(id)` and `director.frequency` do the same from code.
Capture at High, vsync off: (1) a thunderstorm approaching from the horizon (wall, far lightning, then rain) from the spawn square; (2) lightning at the henge with the flash shadows; (3) the Rift in
an ash storm, a fire sky and ember hail; (4) the heights in a blizzard with frost at the edges; (5) the fen in a fog bank and a wisp swarm; (6) the Ossuary in ghost mist; (7) a gale over the meadow
(grass waves crossing, trees leaning, the brazier flame bent); (8) a tornado over Stillwater; (9) a blood moon, an aurora storm, a void storm, starfall and the eclipse storm skies; (10) a perf tour in a downpour
at each tier (the lens, the pools).
