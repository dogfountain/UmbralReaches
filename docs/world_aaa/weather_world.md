# Weather that transforms the world

Luke, 24 Nov: "So for example with a blizzard, snow should be covering everywhere. This should carry to all other effects. Like ash
burning the ground for example, or rain flooding allowing for footsteps in the puddles. Snow footsteps etc. It's extremely important this
is fully fleshed out." Then: "add other things for the other effects", and "for things like meteors they can visibly strike the ground
and produce explosion here and there". The failure it fixes: a forced blizzard showed an overcast sky, a light frost and a few flakes.
The weather itself (the 23 kinds, the director, the sky, the pools) is docs/world_aaa/weather.md; the light it makes is
docs/world_aaa/weather_lighting.md. This file is what the weather LEAVES on the world, how long, and how it is drawn.

## What the best games do (research, 24 Nov)

Searched on the web; where no primary source was found it is said so, and no claim is made beyond what the source says.

- **Batman: Arkham Origins** (Colin Barre-Brisebois, GDC 2014, "Deformable Snow Rendering", slideshare.net/colinbb): fallen snow as a
  height field deformed by walking, falling and fighting, refilling over time; the speaker suggests the same for sand and mud. Taken:
  a trodden TRAIL that fills back in, faster while snow falls (the trample field's A channel here).
- **Red Dead Redemption 2**: no Rockstar technical source was found (gamedev.net thread 700247 asks and is answered with outside
  references; 80.lv and cgpress tutorials recreate the look). What is visible in play, and what we take: snow and mud take every hoof
  and boot, the prints persist behind horse and rider, and mud is a wet, glossy, darker ground, not only a decal.
- **Ghost of Tsushima / Ghost of Yotei** (Sucker Punch; PlayStation Blog tech deep dive on Yotei, 80.lv "Insights into Building VFX for
  Ghost of Tsushima"): weather values such as WETNESS are a shared input fed to every effects system; Yotei deforms snow with terrain
  tessellation and a displacement buffer under steps, rolls and combat, with a screen-space sparkle on the snow. Taken: ONE cover state
  read by every material (surface_cover.gdshaderinc), a night sparkle on snow and rime, and the ground lifted under deep snow (High).
- **Horizon Forbidden West / The Frozen Wilds**: no Guerrilla talk on snow accumulation was found; reviews (gamingbolt "attention to
  detail") note snow collecting on Aloy's armour and building up over time, faster in a storm. Taken: snow on the people's shoulders and
  hoods while it falls and lies (cover_character), building with the cover.
- **Death Stranding (Decima)**: a frame breakdown (mamoniem.com "Behind the Pretty Frames: Death Stranding") lists a dedicated "Snow
  Interaction Update" pass each frame; its method is not described. Taken: the interaction is its own small pass (ours: the trample
  sim), separate from the cover's slow simulation.
- **God of War Ragnarok** (Paolo Surricchio, 80.lv interview and GDC 2023 "Reinventing the Wheel for Snow Rendering"): the redesign was
  driven by snow in far more places than before, deep snow you interact with everywhere. Taken: snow is not a biome; it is laid
  wherever the weather was, over every surface.
- **Wet surfaces** (Sebastien Lagarde's "Water drop" series, reprinted in fxguide "Game environments, Part B: rain"; Jensen, Legakis and
  Dorsey, "Rendering of wet materials", EGWR 1999): wetting darkens a porous surface and makes it more specular; a water layer on top
  (puddles) is a separate, mirror-smooth surface. Taken: `porous` darkens and glosses by material (soil and cloth most, stone some,
  metal little); puddles are a smooth layer that fills cupped ground first, with rain rings and wading rings.

## The design

1. **The cover map** (`core/weather/cover_sim.gd`, `cover_sim.gdshader`). One RGBA16F texture over the whole Realm (x -568..569,
   z -256..596; 3 m a texel, 379 x 284 a tile), four tiles side by side, sixteen channels:

   | tile | r | g | b | a |
   |---|---|---|---|---|
   | 0 | snow | water (damp, puddles, flood) | ash | ice (frost, glaze) |
   | 1 | char (browned, black) | heat (embers) | dust and sand | litter (leaves, twigs, grit) |
   | 2 | blood (crimson dew) | void (veins, dead patches) | glow (luminous rime) | strip (eaten, scoured) |
   | 3 | hue (the glow's colour) | cracks | drain (colour drained) | flat (grass laid flat) |

   Two SubViewports ping-pong a step twice a second (a 430k-texel pass, ~0.05 ms). Each step every body the director holds (centre,
   radius with a noise-ragged edge, envelope) builds each channel TOWARD its kind's target (`weather_kinds.gd COVER`); a roaming front's
   path is its trail; a home kind covers its region; a global kind the whole Realm. The old slow front cycle's rain wets the land and its
   frost rimes it too. The ground shapes it through a static `land` texture built once on worker threads from RealmLand's 2 m heights:
   hollows (puddles, drifts, ash and blood pool there first), slope (steep ground sheds snow and ash), banks (low ground by a river or the
   lake floods first), and the lee of a rise (snow, dust and litter drift behind it, the windward face is scoured). Each channel has its
   own build and fade clocks, and they act on each other: rain melts snow (and the melt runs off as water), washes ash and dust, puts out
   embers; heat melts snow and ice; puddles in hollows outlast the wet on the flats.
2. **Marks** (`CoverSim.mark`, `CoverSim.impact`): strikes, grass fires, craters, falling rock and ember burns are stamped where they
   land (16 a step). A grass fire's front runs outward and leaves a black ring (`weather_bolts.gd`); ember hail lays burn holes and
   starts fires; a fire sky drops cinders; a fallen star leaves a crater; a tremor's rock stays where it fell.
3. **One surface include** (`core/weather/surface_cover.gdshaderinc`), read by every world material:
   - `cover_surface` (ground, rocks, bark, props, buildings): snow by up-facing normal and amount, settling into creases (`cue`), a
     dusting lying in flecks (hail too), a soft lip, drifting lumps, a packed blue-grey trodden way (the trail), a night sparkle; ash
     grey, deeper and darker in hollows; char browning then black with burn holes, embers in its crazing while hot; cracks with a
     glow while hot; dust and sand with wind ripples; leaf litter; wet darkening and gloss by porosity; puddles filling cupped ground
     with rain rings, wading rings and the lightning's flare, floods standing on low ground, frozen puddles; frost and glaze, dark rime
     under the eclipse; crimson dew pooling red with faintly glowing moss; violet veins and dead grey patches; the luminous rime (aurora
     ferns, ghost patterns, wisp spores, star dust).
   - `cover_foliage` (grass, leaves, cards): snow on what faces up, scorched black and thinned, eaten away, ash and dust dusted, wet,
     frosted, red dew, spores glowing; `cover_bend`: snow bows the blades, rain bends them, a gale or a funnel's track lays them flat in
     streaks along the wind.
   - `cover_water` (the fen, the mere, the rivers, the lake): the surface rises in a flood (`cover_water_rise`), ice grows from the shore
     in a hard frost and takes the snow, an ash film, floating leaves, red water, spores afloat.
   - `cover_character` (the wanderer's robe and gear, every skinned model on the master material): snow on shoulders and hoods while it
     falls and lies, wet cloth darkening, ash and dust dusting.
   - Sheltered: nothing lies under a roof (the six Interiors rooms nearest the camera, `cover_rooms0..2`) or underground (well below
     the ground's height in `cover_land`: the Ossuary's halls).
   - Light (docs/world_aaa/weather_lighting.md): `cover_light` carries `WxState.light`'s `wet_spec`, `sparkle`, `flash` and `ember`
     (read with defaults until the weather intensity agent publishes it; never written here): wet ground glosses harder, snow and glaze
     sparkle brighter, puddles and glaze flare with lightning, fresh scorch glows.
4. **Every StandardMaterial3D** (the Blender GLBs and the code-built kits) becomes a ShaderMaterial of one master shader with the same
   PBR terms plus the cover (`core/weather/cover_materials.gd`, `cover_master.gdshader`), converted once per material as nodes enter
   the tree (skinned meshes take the people's version). Left as they are: transparent, unshaded, detail, clearcoat and the other
   features the master does not draw, and anything with the meta `no_cover` (worn gear): they keep their look and take no cover. Triplanar
   and a lit rim are drawn (24 Dec: `RealmAssets.material_pass` gives the kit's stone, plaster, floor, slate and wood a rim, so all of it
   had been left out). A material with no map at all takes procedural pits, rust or patina and a mottle (`plain`). The lore stone and the
   foes' four shaders read the cover too.
5. **Prints and trails.** `footprint.gdshader` reads the cover wherever a print lies: in SNOW a deep press with a blue shadow and a
   bright packed rim, lifted with the snow and filling while snow falls, living twice as long; in WET ground a glossy mud press; in a
   PUDDLE no print but a splash and a ring (`reactive_world.gd`); in ASH a break showing the ground, glowing where the scorch beneath is
   still hot, filled while ash falls; in DUST a pale scuff. The trample field's A channel is the trodden trail (wanderer, horse, foes):
   the snow is packed and pressed down along it, filling back over four minutes (one while snow falls). A ghost mist walks its own trail
   of pale prints near the wanderer. Snow kicked up at a run is a white puff.
6. **Play** (small and readable; `WxState` from the probe under the wanderer, read back asynchronously twice a second): deep snow drags
   (x0.85 at its deepest), flood a little (x0.94); puddles and mud make his steps louder (foes notice him from up to 1.25x as far),
   fresh snow and deep ash hush them (0.8x-0.85x); ice on a slope is slick (a push of up to 1.6 m/s down it); footsteps sound the ground
   he walks on (a crunch in snow, a splash, mud, ash, ice).

## What each kind leaves (targets at the kind's peak; times are in-game minutes after it passes, to fade to a trace)

| Kind | At its peak (from afar / up close) | Left behind | How long |
|---|---|---|---|
| thunderstorm | the land soaked dark and glossy, puddles in every hollow catching the flashes; scorch scars where bolts land (black, cracked, embers, smoking for a minute; a tree standing in the scar is charred up its trunk and its leaves blackened, since the bark and leaves read the same map), leaves and twigs blown down | puddles, scars, litter | puddles 20-30, flats dry in ~12; scars two nights; litter ~45 |
| torrential_rain | puddles across the open fields, hollows and river banks flooded, mud that takes every print, splashes underfoot | standing water, mud | flats ~12, hollows 30+, banks ~30 |
| monsoon | standing water over the low fields, fords swollen, the rivers and the lake over their banks (the water rises 0.4 m) | flood, mud | as rain, the flood the slowest to go |
| gale | leaves and twigs heaped in the lees, the grass laid flat in streaks along the wind, dust | litter, flattened grass | flattened ~12, litter ~45 |
| tornado | a torn track where its core passed: grass stripped and scoured to bare earth, laid flat, debris strewn, cracked ground; a wide ring of flattened grass and litter | the track | strip: grows back over two nights; litter ~45; cracks ~80 |
| hailstorm | hailstones lying white in flecks and melting, shredded leaves under the trees, wet ground | hail, shredded litter, wet | hail ~25 (fast in rain), litter ~45 |
| freezing_sleet | everything glazed glossy, rime on what faces up and on the leaves' edges, frozen puddles | glaze, frozen puddles | ~12 |
| blizzard | snow on everything that faces up, deep in hollows and drifted in the lees, on boughs, roofs, rocks and people; deep prints and trails; frozen pond edges with snow on the ice | snow, ice | snow lies the rest of the night (~30; ~6 in rain), ice ~12 |
| fog_bank | dew-soaked dark stone and soil, a gloss on everything, hollows damp | dew | ~12 |
| dust_storm | sand drifted in the lees and doorways with wind ripples, dusted grass and people, pale prints | sand, dust | ~25 (washed in rain) |
| ash_storm | grey ash over everything, deeper and darker in the hollows, a grey film on the water, prints that break it | ash | the night (~50); ~8 once rain falls |
| fire_sky | grass browned and scorched, heat cracks in the ground, cinders smouldering in spots | browning, cracks | browning two nights, cracks ~80 |
| ember_hail | burn holes and smouldering spots everywhere, grass fires that spread and burn out to black rings | char rings, ash | char two nights, embers ~2 |
| dry_lightning | strike scars, grass fires running over the dry ground and burning out to charred patches, dust | char | two nights |
| tremors | fresh cracks in the ground, fallen rocks with grit in craters of cracks and dust | cracks, rocks, dust | cracks ~80, rocks the night |
| locust_swarm | the green eaten to stubble and bare earth, leaves stripped from bushes and cards thinned | stripped land | grows back over the following nights |
| blood_moon | crimson dew on everything, pooling red in the hollows, bloodied moss glowing faintly, red puddles and water | blood | ~18 |
| aurora_storm | a luminous rime of fern patterns over the ground in moving green and violet, sparkling | glow, frost | ~9 |
| void_storm | violet veins creeping through the ground and pulsing, dead grey patches between them, violet motes on dead leaves | void, drain | ~23 |
| starfall | star dust faintly glowing; each fallen star a crater: black, cracked, glowing white-blue rime and a crater of shards at the centre | craters | the crater's glow ~9, char two nights, shards the night |
| ghost_mist | pale spectral rime in curling patterns, ghostly prints walking near the wanderer that appear and fade | glow, frost | ~9 |
| wisp_swarm | glowing spores settled on plants and stone, damp ground | spores | ~9 |
| eclipse_storm | the land's colour drained grey, a dark rime over everything | drain, dark rime | ~12 |

Impacts (`CoverSim.impact(pos, radius, kind)`, agreed with the weather intensity agent for its meteor strikes and explosions):
`meteor` a black cracked crater with a raised pale lip of thrown earth, embers cooling over minutes, burnt grass in a ring, star rime
and a crater of shards; `explosion` the same without shards; `lightning` a scar and a ring of burnt grass; `rock` cracks, dust, grit and
the stone left lying; `ember` a burn. That agent's `weather_bolts.gd ground_impact()` calls the static for every ground strike (meteor r 6,
lightning r 2-3, ember r 1, rock r 1.2); the Weather node's `impact` signal it also emits is deliberately not connected here, so an
impact lands once. (The cover's own marks in weather_bolts/weather_play are max-based, and the litter ignores a repeat within 3 m and
3 s, so a strike marked both ways still leaves one scar and one stone.)

## Tiers and cost

| feature | Low | Medium | High | cost (High, expected) |
|---|---|---|---|---|
| cover sim (2 Hz) and the probe | on | on | on | ~0.05 ms GPU at a step |
| surface reads (every world material, while a cover lies) | on | on | on | ~0.15 ms |
| ground and grass lift under snow | off | off | on | ~0.04 ms |
| snow and frost sparkle | off | on | on | ~0.02 ms |
| rain rings on puddles | off | on | on | ~0.04 ms |
| wading rings in puddles | off | on | on | ~0.02 ms |

A clear night with nothing lying costs one uniform branch per pixel (`cover_on` is zero until something builds). The sim and probe are
canvas passes; the master material's variants are drawn once behind the loading cover (`stream_warm.gd`), the rest are already on the
pipeline sweep's list. Costs above are expected, not measured (Luke, 25 Nov: he judges perf himself; no perf runs this round).

## Debugging and capturing

`--cover-speed=<x>` runs the cover's clock faster. `zz/weather_shots.tscn` with `--build=<minutes> --after=<minutes> [--ff=40]
[--close=x:z]` shoots each kind after it has built up, a close-up while the wanderer walks across the ground, and after it has passed.
`--no-cover-mat` leaves the StandardMaterial3Ds alone (A/B).

## The reel review pass (Luke, 25 Nov: "I expect a world that wows")

Luke watched the wanderer walk through all 23 kinds (zz/weather_reel.tscn) and sent back what read weak. What changed, and where:

- **Prints with depth** (core/world/reactive/footprint.gdshader, footprints.gd). A print was a flat dark ellipse: from 5-8 m, and at a grazing
  camera, a dash. The quad now writes a NORMAL from the press's own profile (a bowl with a heaped lip), so the moon, a lantern and the sky
  light its walls; the bottom darkens toward the walls; the heaped ring (packed snow, slick mud lip, grey ash) is drawn in the quad's margin,
  outside the sole; the sole is a boot (broad ball and toe, round heel, a narrower arch) and 15 % larger. Snow depth follows the snow's
  depth (a dusting of hail takes a shallow print), frost gets a pale heaped rim.
- **Ash** (surface_cover.gdshaderinc, weather_kinds, weather_fx_tables): the fall is a mid grey (a pale one read as snow under a cold light)
  with the ground's own scorch showing through in blotches and ragged charcoal; the haze and the fog body are grey, not brown; the air has
  large soft grey flakes that drift (the flake pool and the air layers).
- **Hail** lies as pearly grains that drift into lees and hollows (three lattices, density by hollow), not a regular white polka. The Stone
  row's slabs at ~40 m now read as dark stone (checked with the reel's hailstorm moved to the row, zz/weather_reel.gd).
- **Eclipse, void and thunderstorm lifted off black.** Eclipse: a low orange key (the corona's rim light), plum ambient and haze, a stronger
  copper sky emission, the eye at 0 stops instead of -0.4 (still the darkest kind). Void: veins emit three times as much, ambient and key up, the eye at 0.
  Thunderstorm: key 0.28, ambient 1.1, eye +0.25: the land reads between flashes.
- **Tornado**: storm light is green-grey and ambient 1.35 (the whole land was black); the funnel is brighter, carries a heart of lightning that
  flickers in cells, is more opaque, and the debris and skirt are lighter and denser.
- **Cracks and frost no longer draw smooth contour loops** (they read as neon wire): they are jagged, in lengths, thin; fire-sky cracks glow only
  along their cores. The luminous rime (aurora, ghosts) is thin broken fronds, crystal mats and twinkling points.
- **Locusts** are slim insects with two beating wings (the old shape drew a confetti cross); gale leaves are larger and brighter, rain streaks
  and monsoon ambient lifted, wisps 33 % larger and hotter, fire sky ambient up.

**Not yet at the bar (25 Nov, after this pass):** monsoon (a flood that reads well but little rain is seen under the Salt Ship canopy), locusts (dark insect specks, the swarm still reads quietly), wisps (candle-sized by Luke's earlier brief, off screen in the reel frame), starfall (a still seldom catches a streak), mud prints (no clean capture). Reel stills are taken ~3 in-game minutes into a kind, so ash and snow are partly built there; the lighting of a still also carries a little of the kind before it.

### Second round (25 Nov, lead review)

- **Prints no longer draw rings.** The heaped ring was a bright outline all round the press (a field of donuts). It is now soft, at most ~0.3 alpha, tinted only a little brighter than the surface, weighted to the toe and the sides the foot pushes (little at the heel); the press itself has a soft edge and a darker packed bottom. A print is laid on mud up to water 0.88 (a muddy track in rain), not only below 0.6. The gait (alternating feet, one stride apart, reactive_world.gd) was already right.
- **Monsoon** reel place moved to the open Moor (the Salt Ship canopy hid the rain): heavy rain sheets, ambient 1.8, key 0.3, exposure +0.5, lighter mist. **Locusts**: dark insects (slim body, beating wings) in the air and the near pool, far dark boiling blotches (sheets 1.0), key 0.4 with fast dappled cloud shadows (the swarm crossing the moon). **Wisps**: a group of larger, hotter flames (0.65, energy 28) that gathers 13 m ahead and within +-6 m of the camera, and the reel looks at them from higher. **Starfall**: streaks 96 a minute, lower in the sky (0.12-0.8 rad), longer lived, brighter. **Gale**: warm leaves (readable specks), lighter flying debris, moon 1.0, ambient 1.3.
- **The Stone Row ice glare could not be reproduced.** At ~40 m the slabs read as dark stone in every hailstorm still. Some stills (starfall, locust, hail) show pale rectangular cards on the distant flowers; they change from run to run in size and place, so they look like flora-card streaming in a still taken ~150 frames after a teleport, not like weather. Not investigated further.
