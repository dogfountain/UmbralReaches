# Weather and light are one system (Luke, 24 Nov)

"The light has to tie into all the weather, the weather should produce various different lighting types as well. Plan this
carefully." Every weather kind changes how the world is lit, near and far, and the lighting system renders it. Bar: AAA (the
game rates single-A today); frame-rate gate: High at 1080p holds a 120 mean with 1% lows >= 100.

## Ownership (three agents, one contract)

| Part | Owner | Files |
|---|---|---|
| What each kind asks of the light (data) and the light events it makes (bolts, meteor flashes, wisps' and embers' lights) | weather intensity agent | core/weather/weather_kinds.gd (a `light` block per kind), weather_bolts.gd, weather_fx.gd |
| Publishing the blended light state every frame, eased | weather intensity agent | core/weather/wx_state.gd (`WxState.light`) |
| Rendering it: moon key, ambient, sky, volumetric fog and shafts, cloud shadows, flashes with shadows, local-light budget, exposure, grade, lens flare | rendering and night lighting agent | core/world/atmosphere.gd, light_director.gd, light_policy.gd, lighting_quality.gd, world/post/* |
| Surfaces' response (wet specular, snow and frost sparkle, ash ember glow, puddle reflections) | weather-world agent | core/weather/surface_cover* (reads the same state) |

Neither side reaches into the other's files: the weather writes `WxState.light`, the lighting reads it.

## The contract: WxState.light (blended over the kinds at the camera by their weight, eased; clear night = identity)

| Field | Meaning | Clear night |
|---|---|---|
| key_mul, key_color | the moon's strength and colour (a blood moon's crimson, an eclipse's near-zero) | 1, the moon colour |
| cloud_cover, cloud_speed, cloud_dir | world cloud-shadow map: how much sky is covered, how fast shadows sweep (gale: fast) | 0.2, slow |
| ambient_mul, ambient_tint | the shadow side's level and colour (aurora green-violet waves, ash grey-violet, fire-sky red underlight) | 1, sky ambient |
| sky_emission, sky_tint, sky_dir | light the sky itself casts (fire sky from the horizon, aurora overhead, void veins) | 0 |
| fog_density_add, fog_albedo, fog_emission, fog_aniso | the medium: whiteout, dust amber, ash grey, ghost-mist pale glow | 0, baseline |
| shaft_mul | how strongly beams read (mist and drizzle up, heavy rain and blizzard down to diffuse) | 1 |
| flash, flash_dir, flash_color | this frame's flash (lightning, a meteor): a full-scene light from that direction with shadows on High | 0 |
| exposure_bias | eye response (eclipse darkest, whiteout brighter) | 0 |
| fire_mul, lamp_flicker | fires and lamps (rain shrinks and steadies them low, gale flares and whips them) | 1 |
| wet_spec, sparkle | surfaces (handed to surface_cover), multipliers | 1 |
| local_lights | short-lived real lights the weather spawns (embers, meteor impacts, wisps, struck trees burning), always through the LightDirector's budget | [] |

## What each kind does to the light

| Kind | Lighting it produces |
|---|---|
| thunderstorm | moon hidden behind racing cloud (key 0.15); forked lightning lights the whole scene for 80-200 ms from the bolt's direction with real shadows and an afterglow; distant sheet lightning inside clouds; wet ground mirrors fires and windows; denser low fog; flares on close bolts |
| torrential_rain, monsoon | no moon, no shafts; a grey-blue rain fog; fires smaller and steadier; every light blooms into the rain (halos in the fog); light pools glint on flooded ground |
| gale, wind shear | broken cloud racing: moonlight and shadow sweep across the land in seconds; shafts flicker as the canopy thrashes; fires flare and lean, lanterns whip |
| tornado | green-grey storm light under a black wall; lightning inside the funnel; the funnel and debris occlude the moon and flicker the land |
| hailstorm | dark sky, cold white flashes; ice on the ground catches every light |
| freezing_sleet | cold steel ambient; the glaze makes every surface a sharp specular sparkle under lamps and moon |
| blizzard | whiteout: ambient lifted, white dense fog, low contrast, key diffused; fires and windows glow as soft orange halos in the snow; snow sparkles where the moon breaks through |
| fog_bank | diffuse moonlight; strong beams wherever the moon breaks through; every lamp and fire haloed; light falls off fast |
| dust_storm | amber-brown ambient; the moon a dim copper disc; warm scattering; lights reach short |
| ash_storm | grey-violet dim; embers glow orange in the air; the Rift's fire underlights the ash clouds red from below |
| fire_sky | the sky burns: red-orange light from the horizon, warm long shadows, everything rimmed red |
| ember_hail | falling embers as a few real moving lights near the camera; scorch glow on the ground |
| dry_lightning | frequent flashes under an otherwise clear sky, long shadows from each bolt |
| tremors | hanging lamps and lanterns swing (moving shadows), dust motes in firelight |
| locust_swarm | the swarm crosses the moon: dappled, flickering moving shadow over the land |
| blood_moon | a crimson moon key, stronger; red shafts; other hues drained, reds held |
| aurora_storm | green and violet light moving overhead washes the ground, water and snow with slow colour waves |
| void_storm | violet key; void veins in sky and ground emit; light feels drawn out (exposure dips); violet shadows |
| starfall | streaks light the land for an instant as they pass; impacts glow and light their surroundings, cooling over minutes |
| ghost_mist | pale cold luminance inside the mist; lamps dim and blue-shift; faint figures glow |
| wisp_swarm | a few wisps as small real lights low over the fen, touching reeds and water |
| eclipse_storm | the moon blacked to a corona ring; the darkest night: only fires, lanterns and the corona's rim; eye adaptation does the drama |

## Tiers and cost

Flash shadows on High only; local weather lights capped by the LightDirector budget per tier; cloud-shadow map one low-res
texture updated at a few Hz; everything eased (no light pops); new shaders warmed behind the loading screen. Each agent measures
its share with one A/B pair; the lead runs the combined perf tour after merging.

## Review

The lead judges each kind in the weather sheet (zz/weather_shots.tscn) at peak, from above and at eye level, plus a forest view
for shafts, and sends back any kind whose light does not change the world clearly and beautifully.
