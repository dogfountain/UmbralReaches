class_name LightingQuality
extends RefCounted
## The night's lighting features as named tiers, in one place (Luke, 24 Nov: "a fully triple a lighting system, but performance
## cost shouldn't be crazy"). The tier is the Settings preset: 0 Low (Performance), 1 Medium (Balanced), 2 High (Cinematic).
## Budget (24 Nov, Luke's gate): High at 1080p on his Mac holds a 120 fps mean with 1% lows >= 100 on the perf tour; the lighting's
## ceiling inside that is +2.0 ms at High, +1.0 Medium, +0.3 Low (shared headroom with terrain, weather, water and the new models).
## The AAA night pass (docs/world_aaa/lighting.md "The AAA night"; costs there are the measured A/B, the ones here expected) adds
## the rows marked AAA. Each row says what the frame looks like without it (Low must stay dark fantasy, never broken).
##
## feature            Low      Medium    High      cost (High)   without it
## ENV sky ambient    0.45     0.60      0.60      0 (baked)     one flat blue-violet ambient: shaded faces all one colour
## ENV moon key/fill  1.12 / 0.22 / ambient 0.11 (atmosphere.gd), every tier, 0 ms: forms read by value (was 0.88 / 0.48 / 0.125)
## AAA froxel grid    24x12    48x32     96x64 + no blur  unmeasured  the canopy's shadow never shows in the fog; every light a 3-6 m blob
##                    (24 x 12 is 0.23-0.35 ms at 4x pixels, fps_pass.md; 96 x 64 is ~21x its froxels: price it with perf_tour --attrib)
## AAA moon in fog    off      0.9       1.5       0 (fog)       no layers of moonlit air, no beams (Low has no froxel fog)
## AAA canopy haze    cards    0.05      0.068     ~0.1 ms       moon shafts through the trees have no air to show in (night_air.gd)
## AAA cloud shadows  off      on        on        ~0.05 ms      the moonlight never moves over the land (one shadow-only quad)
## AAA fire haze vol. 0        0.03      0.04      ~0.05 ms      fires light no halo of smoke and air (light_director.gd haze slots)
## AAA lens flare     off      halo      full      ~0.05 ms      no flare looking up at the moon (world/post/lens_flare.gdshader)
## AAA grade          pull_lit 0.35, crush 0.012, contrast 1.15 about 0.12 (grade_material.tres, 30 Nov), every tier, 0 ms: the darks go blue,
##                    lit colour stays, the shade keeps its detail (jewel off: the 24 Nov values never loaded until 30 Nov, see the material)
## ENV ground mist    1.0      1.35      1.5       0 (depth fog) a thinner haze in the hollows and over water
## ENV eye adapt      off      on        on        0 (script)    the night keeps one exposure in and out of a firelit room (+ the weather's bias)
## ENV AgX contrast   1.3      1.3       1.3       0 (curve)     (always on: the tone curve is free)
## ENV moon atlas     1024     1024      2048      +0.25 ms      softer, blockier contact edges of the moon's shadows
## ENV SSAO / SSIL / SDFGI   off      off       off      priced in lighting.md: over the gate's headroom, rejected (calm_ao.gd runs SSAO
##                                                     + SSIL only with --calm-ao, an A/B: 30 Nov, the visuals audit VIS-3)
## LOCAL BOUNCE lights         0         2         4         ~0.15 ms     a fire lights a spot, not the people and walls round it
## LOCAL CONTACT blobs         2         12        24        ~0.08 ms     props and trunks float; the wanderer has no foot shadow at 2+
## LOCAL CONTACT_R (m)         10        16        20        --           (reach of the pool)
## LOCAL FIRE_SHADOW_SIZE      0         0.18      0.32      ~0.03 ms     the one fire shadow stays, but hard-edged (High shadows only)
##                                                         (the softness only: the shadow map itself is the LightDirector's one fire shadow,
##                                                         its cost line in light_director.gd's budget pass)
## LOCAL FIRE_HAZE (fog e.)    0         0.3       0.5       ~0.05 ms     camp and hearth fires lit no haze (as before)
## WATER flow normals + streak foam  1 octave  2 oct   2 oct + eddies  ~0.10 ms  rivers standing still, no foam streaks (the pre-24 Nov look)
## WATER caustics (shallow beds)       1 layer   2 layer 2 layer      ~0.04 ms  no light patterns on shallow beds
## WATER shore foam / lapping line     on        on      on          ~0.02 ms  (a depth read the pool already makes; no tier)
## WATER rain rings, wind, storm chop  off rings 1 layer  2 layers     ~0.03 ms  calm water in rain and wind
## WATER bioluminescent glints         off       on      on          ~0.02 ms  no plankton motes in fen and falls' pool
## WATER fall churn (plunge pool)      rings     +foam   +bubbles     ~0.02 ms  the pool is flat water under the foam card
## WATER scene reflection (SSR)        off       12 steps 20 + 4 refine  ~the water's own cost again (water.md)  the water mirrors the sky only:
##                                                                     no tower, window or tree in it (realm_water_ssr.gdshader; Low draws
##                                                                     realm_water.gdshader, which never reads the screen)
## Water total, High ~0.2 ms, Medium ~0.12 ms (full-screen worst case, expected); river / pool pixels only, nothing per frame
## LOCAL water glint, wet sheen, moon-side rim: shader math, every tier, ~0 ms (no tier: each is a few ALU on pixels that exist)
## WEATHER rows (Luke, 24 Nov: weather triple A, 20+ intense kinds; docs/world_aaa/weather.md). Costs are while an intense weather holds the camera (a clear
## night costs 0: every pool stops emitting, the sky and the lens hide, the lights are off). Separate from the +1.0 ms lighting budget above: its own
## budget, at most +0.9 ms GPU at High, +0.5 ms at Medium, +0.15 ms at Low, measured once at the end (perf_tour, vsync off, --loading, --wx=<kind>).
## feature             Low      Medium    High      cost (High)   without it
## WEATHER streak pool 900      1600      2600      ~0.20 ms      rain, sleet and sheets thinner (the old rain stays: 1600)
## WEATHER flake pool  260      480       800       ~0.12 ms      snow, ash, dust, leaves and wraiths sparser
## WEATHER glow pool   140      240       380       ~0.08 ms      embers, wisps, void motes and aurora motes sparser
## WEATHER chunk pool  80       150       240       ~0.05 ms      hail, ember hail and falling rock sparser
## WEATHER lens        off      on        on        ~0.10 ms      no rain drops on the lens (core/weather/weather_lens.gdshader reads the screen
##                                                                   with a mip chain: a screen copy and its mips each frame it draws; weather_fx.gd's
##                                                                   own LENS_ON gates it, 30 Nov: this row said "alpha-only, no screen copy")
## WEATHER frost edge  off      on        on        ~0.04 ms      no frost creeping in at the screen's edge
## WEATHER tint/vig    on       on        on        ~0.02 ms      (always on: ash brown, blood red, void violet at low alpha)
## WEATHER key light   0.6      0.85      1.0       ~0.05 ms      the weather's colour on the land: one shadowless directional light
## WEATHER flash shadow off     off       on        ~0.15 ms      lightning lights the land without sharp shadows (the flash only: 1 s)
## WEATHER strike lights 0      1         2         ~0.05 ms      no omni at a near bolt's foot (the flash directional stays)
## WEATHER funnel layers 2      3         4         ~0.04 ms      a thinner tornado funnel
## WEATHER wind (foliage, bark) shader math, every tier, ~0 ms (a few ALU per vertex: wind.gdshaderinc), no tier
const SKY_AMBIENT := [0.45, 0.60, 0.60]       ## share of the ambient taken from the sky's baked up/down tint (rest: the flat colour)
const MOON_FOG_ENERGY := [0.0, 0.9, 1.5]      ## the moon's light_volumetric_fog_energy (Atmosphere.MOON_FOG when 0): the beams through canopies
                                              ## (24 Nov AAA pass: 0.30 / 0.34 on the old near-black fog albedo lit nothing; with the albedo at
                                              ## 0.07-0.12 and the finer grid the moonlit air layers the mid-ground and the canopy's shadow shows in it)
const GROUND_MIST := [1.0, 1.35, 1.5]         ## multiplier on the depth fog's height density (hollows and water)
const EYE_ADAPT := [false, true, true]
const MOON_ATLAS := [1024, 1024, 2048]
const BOUNCE_N := [0, 2, 4]                ## shadowless bounce omnis kept (the nearest fires and lit windows in reach)
const BOUNCE_REACH := 28.0                 ## m: a source this far from the camera gets none
const CONTACT_N := [2, 12, 24]             ## pooled contact-occlusion decals (the first is always the wanderer's foot shadow)
const CONTACT_CHAR_N := [1, 3, 5]         ## of CONTACT_N, the foot shadows (the wanderer's first, then the nearest folk and foes)
const CONTACT_R := [10.0, 16.0, 20.0]      ## m
const FIRE_SHADOW_SIZE := [0.0, 0.18, 0.32]   ## the fire shadow's light_size: PCSS contact hardening (sharp at the caster, soft far from it)
## Moon shafts through the canopy (night_air.gd): the density of the air under the trees in a full wood. The beams are the moon's
## shadow map in the froxel fog; Low has no froxel fog and keeps realm_vistas' additive shaft cards (the cheap fallback).
const CANOPY_HAZE := [0.0, 0.05, 0.068]     ## (look-dev 25 Nov, f4 captures: 0.034 a faint glow, 0.068 beams with structure, 0.119 milk)
## Cloud shadows sweeping the land and the fog (night_air.gd: one shadow-only quad in the moon's shadow splits).
const CLOUD_SHADOWS := [false, true, true]
## The moon's lens flare (world/post/lens_flare.gdshader): 0 off, 1 the halo only, 2 halo + starburst + ghosts + streak.
const FLARE := [0, 1, 2]
const FIRE_HAZE_D := [0.0, 0.03, 0.04]    ## density of the haze volume round each of the nearest fires (light_director.gd; BOUNCE_N of them)
const FIRE_HAZE := [0.0, 0.3, 0.5]         ## volumetric fog energy of a camp / hearth fire (`fire` meta lights)


const WATER_BIO := [false, true, true]        ## plankton glints in the fen, the mere and the falls' pool

# --- 24 Nov AAA night pass (docs/world_aaa/lighting.md, "The AAA night") ---
## The volumetric fog's froxel grid [size, depth] (RenderingServer.environment_set_volumetric_fog_volume_size, global): what
## draws the moon's shafts through the canopy and the haze round fires and windows. 24 x 12 (the 4 Nov grid) is ~37 px a froxel at
## 1600 wide: the canopy's shadow could never show in the fog, and every light bled into a 3-6 m blob. Low has no froxel fog
## (the Performance preset), so its row only matters if a player turns the fog on there.
const FOG_GRID := [Vector2i(24, 12), Vector2i(48, 32), Vector2i(96, 64)]
## The froxel fog's 3D blur (RenderingServer.environment_set_volumetric_fog_filter_active, global). Off on High: the moon's beams
## through the canopy read as beams instead of a glow (look-dev 25 Nov, the Southwood: filter on, a lit haze; off, shafts; off at
## 96 x 64, crisp shafts). The temporal reprojection keeps the unfiltered grid from crawling. On at Medium (its coarser grid would show).
const FOG_FILTER := [true, true, false]
## The fog's density and the lights' scattering are tuned for the finer grid (a finer grid holds the same light in less volume:
## the haze reads darker and tighter at the same values). x the authored volumetric_fog_density.
const FOG_DENSITY_K := [1.0, 1.25, 1.35]

# --- TERRAIN rows (docs/world_aaa/terrain_surfaces.md): the Realm ground's material. Budget over the 24 Nov ground: +0.8 ms GPU at
# High, +0.4 ms at Medium, +0 at Low (1080p; the whole AAA pass must hold High at a 120 fps mean, 1% lows >= 100 on the perf tour).
## feature                          Low       Medium    High      cost (High)   without it
## TERRAIN layers fetched (of 22)    2         3         4         ~2 fetches each  fewer materials meet in one spot (moss in the gaps, stones in the mud)
## TERRAIN parallax occlusion        off       off       6 steps   ~0.2 ms       cobbles, flagstones, pebbles and scree lie flat near the camera
## TERRAIN ground map, warp, patches on        on        on        ~0.05 ms      (shader math and 2 small fetches: every tier)
## TERRAIN library                   1K x 22   1K x 22   1K x 22   62 MB VRAM    (one texture set for every tier)
## The tier is a separate shader (realm_ground_low / _medium / realm_ground.gdshader, one include): Low never pays High's registers.
const TERRAIN_SHADER := ["res://world/realm/realm_ground_low.gdshader", "res://world/realm/realm_ground_medium.gdshader",
	"res://world/realm/realm_ground.gdshader"]


## The ground shader for the current tier (GroundMap.apply sets it on the shared ground material when the Realm is built).
static func terrain_shader() -> String:
	return TERRAIN_SHADER[tier()]


## The water shader's `water_q` (0..2): flow octaves, caustic layers, rain layers, churn detail all read it (realm_water.gdshader).
static func water_q() -> int:
	return tier()


static func tier() -> int:
	return clampi(Settings.quality_preset, 0, 2)


static func sky_ambient() -> float:
	return SKY_AMBIENT[tier()]


static var _moon_fog_arg := -2.0


static func moon_fog(base: float) -> float:
	if _moon_fog_arg < -1.0:
		_moon_fog_arg = -1.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--moon-fog="):              # look-dev / perf A/B (memory only)
				_moon_fog_arg = float(a.trim_prefix("--moon-fog="))
	if _moon_fog_arg >= 0.0:
		return _moon_fog_arg
	var v: float = MOON_FOG_ENERGY[tier()]
	return base if v <= 0.0 else v


static func ground_mist() -> float:
	return GROUND_MIST[tier()]


static func eye_adapt() -> bool:
	return EYE_ADAPT[tier()]


static func moon_atlas() -> int:
	return MOON_ATLAS[tier()]


static func canopy_haze() -> float:
	return CANOPY_HAZE[tier()] if Settings.fog_enabled else 0.0


static func flare() -> int:
	return FLARE[tier()]


static func cloud_shadows() -> bool:
	return CLOUD_SHADOWS[tier()]


static func fire_haze_d() -> float:
	return FIRE_HAZE_D[tier()] if Settings.fog_enabled else 0.0


static func fog_grid() -> Vector2i:
	return FOG_GRID[tier()]


static func fog_filter() -> bool:
	return FOG_FILTER[tier()]


static func fog_density_k() -> float:
	return FOG_DENSITY_K[tier()]


# --- WEATHER rows (see the header: weather_fx.gd, weather_bolts.gd read these) ---
const WX_STREAK := [900, 1600, 2600]          ## GPU particles in the rain / sleet streak pool
const WX_FLAKE := [260, 480, 800]             ## snow, ash, dust, leaves, wraiths
const WX_GLOW := [140, 240, 380]              ## embers, wisps, void and aurora motes (additive)
const WX_CHUNK := [80, 150, 240]              ## hail, ember hail, falling rock
const WX_FROST := [false, true, true]         ## frost creeping in from the screen edges
const WX_KEY := [0.6, 0.85, 1.0]              ## x the weather key light's energy
const WX_FLASH_SHADOW := [false, false, true] ## the lightning flash's directional light casts shadows
const WX_STRIKE_LIGHTS := [0, 1, 2]           ## pooled omni lights at near bolts' feet
const WX_FUNNEL := [2, 3, 4]                  ## nested layers of a tornado funnel


static func wx_streak() -> int:
	return WX_STREAK[tier()]


static func wx_flake() -> int:
	return WX_FLAKE[tier()]


static func wx_glow() -> int:
	return WX_GLOW[tier()]


static func wx_chunk() -> int:
	return WX_CHUNK[tier()]


static func wx_frost() -> bool:
	return WX_FROST[tier()]


static func wx_key() -> float:
	return WX_KEY[tier()]


static func wx_funnel() -> int:
	return WX_FUNNEL[tier()]
