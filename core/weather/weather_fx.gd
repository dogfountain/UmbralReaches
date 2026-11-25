extends Node
## THE WEATHER'S RENDERER (Luke, 24 Nov: "triple A", "extreme visuals"; the lead's 23-kind review sent the first pass back: "no rain streaks
## at all", "lens drops read as soft white blobs", "no funnel", "no fog volume", "giant out-of-focus orbs"). Draws every intense weather
## kind with SHARED systems, driven by the eased weights in WxState (the director's), never a pile of per-kind scenes:
##   THE AIR               weather_air.gdshader: ONE full-screen pass of depth layers round the camera (drops, flakes, embers, hail,
##                         insects; the far curtains of rain, snow, ash and dust over the land; the haze between: whiteout, dust wall,
##                         rain mist, ash murk). Most of what falls is drawn here: thousands of drops for the cost of one draw.
##   THE NEAR PARTICLES    four pooled GPU particle systems round the camera (streak, flake, glow, chunk) for the drops you pass THROUGH:
##                         stretched along their velocity (weather_mote.gdshaderinc), the lit ones lit by every lamp and fire, sized in
##                         millimetres, faded out within half a metre of the eye. Each pool takes the PROFILE of the strongest kind that
##                         wants it; a profile change fades it out, swaps, fades it in.
##   THE BODY OF AIR       one FogVolume riding with the camera inside the volumetric fog (weather_fog.gdshader): fog banks rolling low,
##                         a blizzard's whiteout, the dust storm's brown wall, ash murk, the ghost mist and its pale shapes: lit by the
##                         lamps and fires like real murk.
##   ONE SKY               weather_sky.gdshader on a sphere in the sky layer: cloud deck, fire sky, aurora, blood sky, void veins, the
##                         storm wall, the lightning's light inside the clouds (flash_dir).
##   ONE KEY LIGHT         a shadowless directional light in the weather's colour; it stands down when the lighting system renders
##                         WxState.light itself (WxState.lit_by_director).
##   THE LENS              weather_post.gdshader (tint, frost, vignette: no screen read) and at High weather_lens.gdshader: small sharp
##                         drops that refract the frame, a few running down.
##   THE FUNNEL            a tornado standing on the land in the world (weather_funnel.gdshader): nested bent cones, a debris skirt, a
##                         ring of wreckage whirling round its foot (GPU particles), visible from the far plane.
##   THE WISPS             will-o'-the-wisps: a few small cold flames low over the ground that drift, hesitate and lead on; their light
##                         goes through WxState local lights (the lighting's budget renders it).
##   THE FIGURES           half-seen pale shapes standing in the ghost mist (weather_ghost.gdshader), there and gone.
##   THE TREMOR            dust trickling from roofs and rock in each jolt, a shake of the view, the fine grit in the air.
## Everything eases per frame (exponential, 0.8 to 1.5 s); toggling a node happens only when it has faded to nothing.
## Cost: nothing when clear (every pool stopped, the air, the fog, the sky and the lens hidden). Load by path; weather.gd builds it.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")
const SKY_SH := preload("res://core/weather/weather_sky.gdshader")
const POST_SH := preload("res://core/weather/weather_post.gdshader")
const LENS_SH := preload("res://core/weather/weather_lens.gdshader")
const FUNNEL_SH := preload("res://core/weather/weather_funnel.gdshader")
const AIR_SH := preload("res://core/weather/weather_air.gdshader")
const MOTE_SH := preload("res://core/weather/weather_mote.gdshader")
const MOTE_ADD_SH := preload("res://core/weather/weather_mote_add.gdshader")
const FOG_SH := preload("res://core/weather/weather_fog.gdshader")
const GHOST_SH := preload("res://core/weather/weather_ghost.gdshader")
const WISP_SH := preload("res://core/weather/weather_wisp.gdshader")
const RL := preload("res://core/world/realm/realm_land.gd")

const SKY_R := 60.0
const WIND_MS := 16.0                     ## m/s of a full gale (WxState.strength 1)
const FUNNEL_REAL := 360.0                ## past this a funnel is scaled about the camera (the far plane is 420 m)

## NEAR PARTICLES. pool, col (a = opacity), size (scale range), vel, dir, grav, turb, windk (x the wind's m/s), life, yoff (emitter height
## over the eye), fwd (ahead of it), box (emission half-extents), spread; the shape (weather_mote.gdshaderinc): len (m, the motion trail),
## width (half, m), shape (0 streak, 1 speck, 2 leaf, 3 insect), spin, self (the air's light shown by itself) / heat (additive).
const PROFILES := {
	"rain": {"pool": "streak", "col": Color(0.72, 0.8, 0.92, 0.55), "size": Vector2(0.85, 1.15), "vel": Vector2(9.0, 11.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -4, 0), "turb": 0.0, "windk": 0.35, "life": 1.7, "yoff": 9.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 2.0,
		"len": 0.45, "width": 0.0024, "shape": 0.0, "self": 1.5},
	"downpour": {"pool": "streak", "col": Color(0.74, 0.82, 0.95, 0.62), "size": Vector2(0.9, 1.25), "vel": Vector2(11.0, 13.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -6, 0), "turb": 0.0, "windk": 0.45, "life": 1.45, "yoff": 10.0, "fwd": 5.0, "box": Vector3(14, 0.5, 14), "spread": 2.0,
		"len": 0.62, "width": 0.0028, "shape": 0.0, "self": 1.6},
	"sleet": {"pool": "streak", "col": Color(0.86, 0.93, 1.0, 0.7), "size": Vector2(0.8, 1.2), "vel": Vector2(7.0, 9.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -3, 0), "turb": 0.5, "windk": 0.6, "life": 1.9, "yoff": 9.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 4.0,
		"len": 0.26, "width": 0.0028, "shape": 0.0, "self": 1.8},
	"snow": {"pool": "flake", "col": Color(0.95, 0.97, 1.0, 0.92), "size": Vector2(0.6, 1.4), "vel": Vector2(1.0, 2.2), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.3, 0), "turb": 1.4, "windk": 1.1, "life": 5.0, "yoff": 5.0, "fwd": 3.0, "box": Vector3(12, 5, 12), "spread": 20.0,
		"len": 0.03, "width": 0.006, "shape": 1.0, "self": 2.0},
	"ash": {"pool": "flake", "col": Color(0.55, 0.52, 0.5, 0.92), "size": Vector2(0.6, 1.5), "vel": Vector2(0.6, 1.5), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.15, 0), "turb": 1.2, "windk": 0.8, "life": 6.0, "yoff": 5.0, "fwd": 3.0, "box": Vector3(12, 5, 12), "spread": 25.0,
		"len": 0.02, "width": 0.006, "shape": 1.0, "self": 1.0},
	"dust": {"pool": "flake", "col": Color(0.62, 0.5, 0.35, 0.6), "size": Vector2(0.6, 1.4), "vel": Vector2(2.0, 4.0), "dir": Vector3(0, 0.05, 0), "grav": Vector3(0, -0.2, 0), "turb": 1.2, "windk": 0.85, "life": 3.0, "yoff": 1.0, "fwd": 2.0, "box": Vector3(12, 1.6, 12), "spread": 20.0,
		"len": 0.16, "width": 0.0018, "shape": 1.0, "self": 1.4},
	"debris": {"pool": "flake", "col": Color(0.3, 0.27, 0.15, 1.0), "size": Vector2(0.7, 1.5), "vel": Vector2(3.0, 7.0), "dir": Vector3(0, 0.2, 0), "grav": Vector3(0, -0.8, 0), "turb": 2.0, "windk": 0.75, "life": 4.0, "yoff": 2.5, "fwd": 2.0, "box": Vector3(14, 3, 14), "spread": 30.0,
		"len": 0.0, "width": 0.045, "shape": 2.0, "spin": 7.0, "self": 0.6, "near": 3.0},
	"rock_dust": {"pool": "flake", "col": Color(0.52, 0.44, 0.35, 0.5), "size": Vector2(0.6, 1.3), "vel": Vector2(0.3, 1.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.6, 0), "turb": 0.6, "windk": 0.3, "life": 5.0, "yoff": 4.0, "fwd": 2.0, "box": Vector3(11, 4, 11), "spread": 40.0,
		"len": 0.05, "width": 0.0018, "shape": 1.0, "self": 1.2},
	"locust": {"pool": "flake", "col": Color(0.22, 0.19, 0.1, 1.0), "size": Vector2(0.8, 1.2), "vel": Vector2(3.0, 6.0), "dir": Vector3(0, 0.2, 0), "grav": Vector3(0, 0, 0), "turb": 3.5, "windk": 0.3, "life": 3.0, "yoff": 1.6, "fwd": 2.0, "box": Vector3(10, 2.5, 10), "spread": 180.0,
		"len": 0.0, "width": 0.016, "shape": 3.0, "self": 0.8, "near": 1.5},
	"void_ash": {"pool": "flake", "col": Color(0.07, 0.035, 0.09, 0.9), "size": Vector2(0.6, 1.4), "vel": Vector2(0.5, 1.4), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.35, 0), "turb": 1.6, "windk": 0.2, "life": 5.0, "yoff": -1.0, "fwd": 2.0, "box": Vector3(12, 3, 12), "spread": 40.0,
		"len": 0.03, "width": 0.005, "shape": 1.0, "self": 0.5},
	# additive: sparks that make their own light (heat = how far past white the core burns)
	"ember_rise": {"pool": "glow", "col": Color(1.0, 0.42, 0.12, 1.0), "size": Vector2(0.6, 1.4), "vel": Vector2(1.0, 2.8), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.25, 0), "turb": 1.4, "windk": 0.5, "life": 3.2, "yoff": -1.5, "fwd": 3.0, "box": Vector3(12, 2, 12), "spread": 30.0,
		"len": 0.06, "width": 0.0016, "shape": 1.0, "heat": 3.2},
	"void_spark": {"pool": "glow", "col": Color(0.55, 0.25, 1.0, 1.0), "size": Vector2(0.6, 1.2), "vel": Vector2(1.5, 3.5), "dir": Vector3(0, 1, 0), "grav": Vector3(0, 0.6, 0), "turb": 2.0, "windk": 0.2, "life": 2.5, "yoff": -1.0, "fwd": 2.0, "box": Vector3(12, 2, 12), "spread": 25.0,
		"len": 0.12, "width": 0.0014, "shape": 1.0, "heat": 2.8},
	"ember_hail": {"pool": "glow", "col": Color(1.0, 0.45, 0.14, 1.0), "size": Vector2(0.8, 1.6), "vel": Vector2(12.0, 16.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -8, 0), "turb": 0.0, "windk": 0.35, "life": 1.3, "yoff": 13.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 4.0,
		"len": 0.45, "width": 0.003, "shape": 1.0, "heat": 3.5},
	# hard round things
	"hail": {"pool": "chunk", "col": Color(0.9, 0.95, 1.0, 0.95), "size": Vector2(0.7, 1.5), "vel": Vector2(15.0, 19.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -9, 0), "turb": 0.0, "windk": 0.35, "life": 1.1, "yoff": 13.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 3.0,
		"len": 0.1, "width": 0.0035, "shape": 1.0, "self": 1.4},
}
const POOLS := ["streak", "flake", "glow", "chunk"]

## THE AIR's profiles (weather_air.gdshader). mode 0 streak, 1 flake, 2 glow, 3 insect; pcol (a = opacity), fall (m/s, minus rises), slen
## (trail, m; flakes add their speed's blur), rad (half-width m), cw0 (cell, rad), ch (cell height m, a power of two), wob, windk (x WIND_MS),
## scol (the far curtains' colour, a = opacity), glow (mode 2's heat), clump.
const AIR := {
	"rain": {"mode": 0, "pcol": Color(0.7, 0.74, 0.8, 0.5), "fall": 9.0, "slen": 0.4, "rad": 0.0035, "cw0": 0.011, "ch": 1.0, "windk": 0.35, "scol": Color(0.42, 0.48, 0.6, 0.34)},
	"downpour": {"mode": 0, "pcol": Color(0.7, 0.75, 0.82, 0.62), "fall": 11.0, "slen": 0.6, "rad": 0.004, "cw0": 0.007, "ch": 1.0, "windk": 0.45, "scol": Color(0.44, 0.5, 0.62, 0.5)},
	"sleet": {"mode": 1, "pcol": Color(0.86, 0.93, 1.0, 0.7), "fall": 7.0, "slen": 0.12, "rad": 0.004, "cw0": 0.011, "ch": 0.5, "windk": 0.6, "scol": Color(0.6, 0.68, 0.8, 0.38)},
	"hail": {"mode": 1, "pcol": Color(0.92, 0.96, 1.0, 0.6), "fall": 17.0, "slen": 0.08, "rad": 0.005, "cw0": 0.02, "ch": 1.0, "windk": 0.35, "scol": Color(0.6, 0.7, 0.72, 0.4)},
	"snow": {"mode": 1, "pcol": Color(0.93, 0.96, 1.0, 0.9), "fall": 1.4, "slen": 0.02, "rad": 0.006, "cw0": 0.016, "ch": 0.25, "wob": 0.03, "windk": 1.0, "scol": Color(0.72, 0.78, 0.88, 0.5)},
	"ash": {"mode": 1, "pcol": Color(0.58, 0.55, 0.53, 0.85), "fall": 0.9, "slen": 0.02, "rad": 0.006, "cw0": 0.018, "ch": 0.25, "wob": 0.05, "windk": 0.8, "scol": Color(0.32, 0.29, 0.28, 0.45)},
	"dust": {"mode": 1, "pcol": Color(0.62, 0.5, 0.35, 0.6), "fall": 1.0, "slen": 0.05, "rad": 0.0018, "cw0": 0.009, "ch": 0.25, "windk": 0.85, "scol": Color(0.55, 0.42, 0.28, 0.55)},
	"rock_dust": {"mode": 1, "pcol": Color(0.6, 0.52, 0.42, 0.55), "fall": 0.8, "slen": 0.03, "rad": 0.003, "cw0": 0.014, "ch": 0.25, "windk": 0.3, "scol": Color(0.45, 0.36, 0.28, 0.3)},
	"ember": {"mode": 2, "pcol": Color(1.0, 0.42, 0.12, 1.0), "glow": 4.0, "fall": -1.6, "slen": 0.07, "rad": 0.0015, "cw0": 0.045, "ch": 0.5, "wob": 0.04, "windk": 0.4, "scol": Color(0.9, 0.3, 0.08, 0.06)},
	"cinder": {"mode": 2, "pcol": Color(1.0, 0.45, 0.14, 1.0), "glow": 4.5, "fall": 13.0, "slen": 0.3, "rad": 0.0022, "cw0": 0.035, "ch": 1.0, "windk": 0.35, "scol": Color(0.8, 0.3, 0.1, 0.12)},
	"locust": {"mode": 3, "pcol": Color(0.2, 0.17, 0.09, 0.95), "fall": 0.4, "slen": 0.0, "rad": 0.011, "cw0": 0.01, "ch": 0.5, "wob": 0.12, "windk": 0.2, "clump": 0.7, "scol": Color(0.03, 0.028, 0.016, 0.85)},
	"leaves": {"mode": 1, "pcol": Color(0.2, 0.17, 0.11, 0.95), "fall": 1.2, "slen": 0.0, "blur": 0.25, "rad": 0.014, "cw0": 0.045, "ch": 0.5, "wob": 0.12, "windk": 1.0, "scol": Color(0.36, 0.3, 0.22, 0.4)},
	"void_ash": {"mode": 1, "pcol": Color(0.08, 0.04, 0.1, 0.85), "fall": -0.7, "slen": 0.02, "rad": 0.0045, "cw0": 0.02, "ch": 0.25, "wob": 0.05, "windk": 0.2, "scol": Color(0.12, 0.05, 0.18, 0.35)},
}
## kind -> [air profile, density, sheets]
const KIND_AIR := {
	"thunderstorm": ["rain", 0.9, 0.85], "torrential_rain": ["downpour", 1.0, 1.0], "monsoon": ["downpour", 1.0, 1.0],
	"gale": ["leaves", 0.7, 0.7], "ash_storm": ["ash", 1.0, 0.9], "fire_sky": ["ember", 0.32, 0.0], "ember_hail": ["cinder", 0.45, 0.5],
	"blizzard": ["snow", 1.0, 1.0], "freezing_sleet": ["sleet", 0.9, 0.7], "hailstorm": ["hail", 0.75, 0.7], "dust_storm": ["dust", 1.0, 1.0],
	"void_storm": ["void_ash", 0.6, 0.4], "tornado": ["leaves", 0.8, 1.0], "dry_lightning": ["dust", 0.035, 0.15], "eclipse_storm": ["rain", 0.3, 0.35],
	"tremors": ["rock_dust", 0.8, 0.35], "locust_swarm": ["locust", 1.0, 0.85],
}
## kind -> the haze in the air: col, d (extinction per m), low (hugs the ground), streak (wind-blown rolls), max (opacity cap)
const KIND_HAZE := {
	"thunderstorm": {"col": Color(0.19, 0.2, 0.24), "d": 0.006, "low": 0.2, "streak": 0.35, "max": 0.6},
	"torrential_rain": {"col": Color(0.23, 0.245, 0.28), "d": 0.013, "low": 0.25, "streak": 0.45, "max": 0.75},
	"monsoon": {"col": Color(0.23, 0.25, 0.28), "d": 0.015, "low": 0.25, "streak": 0.45, "max": 0.78},
	"gale": {"col": Color(0.34, 0.31, 0.26), "d": 0.012, "low": 0.75, "streak": 1.0, "max": 0.6},
	"ash_storm": {"col": Color(0.5, 0.4, 0.37), "d": 0.018, "low": 0.0, "streak": 0.8, "max": 0.85},
	"fire_sky": {"col": Color(0.55, 0.2, 0.07), "d": 0.003, "low": 0.0, "streak": 0.3, "max": 0.4},
	"ember_hail": {"col": Color(0.38, 0.17, 0.08), "d": 0.008, "low": 0.0, "streak": 0.5, "max": 0.6},
	"blizzard": {"col": Color(0.66, 0.69, 0.74), "d": 0.022, "low": 0.0, "streak": 1.0, "max": 0.8},
	"freezing_sleet": {"col": Color(0.38, 0.46, 0.56), "d": 0.01, "low": 0.2, "streak": 0.5, "max": 0.6},
	"hailstorm": {"col": Color(0.28, 0.38, 0.38), "d": 0.008, "low": 0.2, "streak": 0.4, "max": 0.6},
	"fog_bank": {"col": Color(0.62, 0.66, 0.72), "d": 0.026, "low": 0.85, "streak": 0.6, "max": 0.92},
	"dust_storm": {"col": Color(0.72, 0.52, 0.3), "d": 0.026, "low": 0.3, "streak": 1.0, "max": 0.9},
	"blood_moon": {"col": Color(0.3, 0.03, 0.03), "d": 0.002, "low": 0.5, "streak": 0.2, "max": 0.3},
	"void_storm": {"col": Color(0.2, 0.06, 0.3), "d": 0.006, "low": 0.3, "streak": 0.6, "max": 0.5},
	"ghost_mist": {"col": Color(0.55, 0.61, 0.63), "d": 0.024, "low": 0.9, "streak": 0.6, "max": 0.9},
	"wisp_swarm": {"col": Color(0.24, 0.32, 0.29), "d": 0.01, "low": 0.95, "streak": 0.4, "max": 0.6},
	"tornado": {"col": Color(0.24, 0.24, 0.23), "d": 0.01, "low": 0.4, "streak": 1.0, "max": 0.7},
	"dry_lightning": {"col": Color(0.3, 0.24, 0.17), "d": 0.003, "low": 0.5, "streak": 0.6, "max": 0.4},
	"eclipse_storm": {"col": Color(0.06, 0.04, 0.05), "d": 0.005, "low": 0.3, "streak": 0.4, "max": 0.5},
	"tremors": {"col": Color(0.5, 0.42, 0.33), "d": 0.016, "low": 0.8, "streak": 0.5, "max": 0.7},
	"locust_swarm": {"col": Color(0.2, 0.18, 0.1), "d": 0.004, "low": 0.5, "streak": 0.6, "max": 0.5},
}
## kind -> the body of air (the FogVolume): d (density added), alb, emit, top (m it thins over), lumpy, scale (1/m), shapes
const KIND_FOG := {
	"fog_bank": {"d": 0.065, "alb": Color(0.8, 0.84, 0.9), "emit": Color(0.12, 0.13, 0.155), "top": 7.0, "lumpy": 0.75, "scale": 0.035},
	"ghost_mist": {"d": 0.075, "alb": Color(0.82, 0.87, 0.87), "emit": Color(0.07, 0.085, 0.09), "top": 5.0, "lumpy": 0.7, "scale": 0.05, "shapes": 1.0},
	"blizzard": {"d": 0.06, "alb": Color(0.9, 0.93, 1.0), "emit": Color(0.09, 0.1, 0.12), "top": 30.0, "lumpy": 0.5, "scale": 0.04},
	"dust_storm": {"d": 0.055, "alb": Color(0.78, 0.56, 0.34), "emit": Color(0.07, 0.045, 0.022), "top": 22.0, "lumpy": 0.7, "scale": 0.03},
	"ash_storm": {"d": 0.03, "alb": Color(0.55, 0.5, 0.48), "emit": Color(0.08, 0.045, 0.03), "top": 25.0, "lumpy": 0.6, "scale": 0.03},
	"torrential_rain": {"d": 0.022, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.008, 0.01, 0.014), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"monsoon": {"d": 0.026, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.008, 0.01, 0.014), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"thunderstorm": {"d": 0.014, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.006, 0.008, 0.012), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"tornado": {"d": 0.025, "alb": Color(0.52, 0.52, 0.5), "emit": Color(0.008, 0.008, 0.009), "top": 15.0, "lumpy": 0.8, "scale": 0.04},
	"tremors": {"d": 0.035, "alb": Color(0.66, 0.56, 0.45), "emit": Color(0.045, 0.035, 0.024), "top": 4.0, "lumpy": 0.7, "scale": 0.06},
	"wisp_swarm": {"d": 0.05, "alb": Color(0.62, 0.74, 0.7), "emit": Color(0.035, 0.05, 0.045), "top": 2.5, "lumpy": 0.8, "scale": 0.06},
	"freezing_sleet": {"d": 0.016, "alb": Color(0.7, 0.78, 0.88), "emit": Color(0.008, 0.01, 0.014), "top": 6.0, "lumpy": 0.5, "scale": 0.05},
}
const QUAKE_DUST := {"count": 10, "life": 2.6, "speed": Vector2(0.5, 2.2), "size": 1.4, "gravity": -0.25, "spread": 70.0, "damping": 1.2, "additive": false}
const QUAKE_DUST_COL := Color(0.42, 0.36, 0.3, 0.5)
const AIR_NIGHT := Color(0.26, 0.28, 0.34)        ## the light on the air of a clear night (moon and sky)
## tiers (Low, Medium, High; LightingQuality.tier()): the air's drop layers (+ two far curtain layers each), the body's density share,
## whether the lens drops draw (they read the screen: one copy of the frame)
const AIR_LAYERS := [3, 4, 5]
const BODY := [0.6, 0.85, 1.0]
const LENS_ON := [false, true, true]

var weather: Variant
var director: Variant
var tier := 1

var _pools := {}                 ## pool name -> {node, pm, mat, cur, ratio, base_dir, windk, yoff, fwd, dir_sent}
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _sky_cache := {}
var _drift := Vector2.ZERO
var _key: DirectionalLight3D
var _post: CanvasLayer
var _post_rect: ColorRect
var _post_mat: ShaderMaterial
var _post_cache := {}
var _lens_rect: ColorRect
var _lens_mat: ShaderMaterial
var _air: MeshInstance3D
var _air_mat: ShaderMaterial
var _air_cache := {}
var _air_cur := ""
var _air_k := 0.0                ## the drop field's eased density (fades out across a profile swap)
var _air_sheet := 0.0
var _air_want := {"id": "", "d": 0.0, "s": 0.0}
var _travel := 0.0
var _yaw := 0.0
var _yaw_prev := INF
var _haze_t := {"col": Color(0.2, 0.22, 0.3), "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.6}
var _haze := {"col": Color(0.2, 0.22, 0.3), "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.6}
var _air_light := AIR_NIGHT
var _air_light_t := AIR_NIGHT
var _fog: FogVolume
var _fog_mat: ShaderMaterial
var _fog_cache := {}
var _fog_t := {"d": 0.0, "alb": Color(0.7, 0.75, 0.8), "emit": Color(0, 0, 0), "top": 8.0, "lumpy": 0.6, "scale": 0.05, "shapes": 0.0}
var _fog_c := {"d": 0.0, "alb": Color(0.7, 0.75, 0.8), "emit": Color(0, 0, 0), "top": 8.0, "lumpy": 0.6, "scale": 0.05, "shapes": 0.0}
var _funnel: Array[MeshInstance3D] = []
var _funnel_mats: Array[ShaderMaterial] = []
var _funnel_debris: GPUParticles3D
var _funnel_k := 0.0
var _funnel_at := Vector2.ZERO
var _wisps: MultiMeshInstance3D
var _wisp := []                  ## per wisp: {p (Vector3), home (Vector2 offset), seed, b, on_t, pace}
var _wisp_k := 0.0
var _wisp_anchor := Vector2.INF
var _wisp_head := Vector2(1, 0)
var _wisp_tick := 0.0
var _wisp_l := [{}, {}]          ## the two nearest wisps' local lights (reused dictionaries)
const WISP_KEYS := ["wisp0", "wisp1"]
var _ghosts: Array[MeshInstance3D] = []
var _ghost := []                 ## per figure: {t, life, p, drift}
var _ghost_mats: Array[ShaderMaterial] = []
var _trickle: GPUParticles3D
var _quake_t := 2.0
var _quake_at := Vector3.ZERO
var _quake_amt := 0.0
var _quake_fwd := Vector3.FORWARD
var _rng := RandomNumberGenerator.new()
var _fallback: Array[OmniLight3D] = []
var _clock := 0.0
var _out := 1.0                   ## 0..1 the camera is under the open sky (eased: a roof does not snap the rain off)
var _wall_k := 0.0
var _wall_ang := 0.0
var _wall_w := 0.5
var _tick := 0.0
var _dens := {}                   ## pool -> {id, dens} wanted now (10 Hz)
var _sky_t := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _sky_cur := {"cover": 0.0, "glow": 0.0, "aurora": 0.0, "blood": 0.0, "void_k": 0.0}
var _col_a := Color(0.04, 0.05, 0.1)
var _col_b := Color(0.3, 0.36, 0.7)
var _t_col_a := Color(0.04, 0.05, 0.1)
var _t_col_b := Color(0.3, 0.36, 0.7)
var _light_col := Color(0.4, 0.5, 1.0)
var _light_t := 0.0
var _light_e := 0.0
var _light_up := 0.0
var _post_t := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _post_cur := {"lens": 0.0, "frost": 0.0, "vig": 0.0, "tint": Color(0, 0, 0, 0)}
var _warming := false
var _vp_size := Vector2.ZERO
var _wall_want := {}
var _ground_y := 0.0
var _ground_t := 0.0
static var _noise_tex: ImageTexture
var _debug := "--wx-debug" in OS.get_cmdline_user_args()   ## a WXFX line a second (look-dev)
var _dbg_t := 0.0


func setup(w: Variant, d: Variant, t: int) -> void:
	name = "WeatherFx"
	weather = w
	director = d
	tier = t
	_rng.seed = 4242
	_tick = TickPhase.first(self, 0.1)              # each periodic tick on its own frame phase (core/util/tick_phase.gd)
	_ground_t = TickPhase.first(self, 0.25)
	_wisp_tick = TickPhase.first(self, 0.2)
	var counts := {"streak": LightingQuality.wx_streak(), "flake": LightingQuality.wx_flake(), "glow": LightingQuality.wx_glow(), "chunk": LightingQuality.wx_chunk()}
	for p: String in POOLS:
		_build_pool(p, int(counts[p]))
	_build_sky()
	_build_key()
	_build_post()
	_build_air()
	_build_fog()
	_build_funnel()
	_build_wisps()
	_build_ghosts()
	_build_trickle()
	for i in 2:
		var l := OmniLight3D.new()
		l.name = "WxLocal%d" % i
		l.shadow_enabled = false
		l.omni_attenuation = 1.4
		l.light_volumetric_fog_energy = 0.4
		l.visible = false
		add_child(l)
		_fallback.append(l)


# --- building --------------------------------------------------------------------------------------------------

func _build_pool(pool: String, amount: int) -> void:
	var g := GPUParticles3D.new()
	g.name = "Wx" + pool.capitalize()
	g.amount = amount
	g.lifetime = 4.0
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.amount_ratio = 0.0
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 10.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true               # the quad is stretched along the velocity (weather_mote.gdshaderinc)
	pm.turbulence_enabled = true                  # always on, strength per profile (a flag change would be a new shader variant: no mid-play compile)
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_noise_strength = 0.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.25
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = MOTE_ADD_SH if pool == "glow" else MOTE_SH
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_pools[pool] = {"node": g, "pm": pm, "mat": m, "cur": "", "ratio": 0.0, "base_dir": Vector3(0, -1, 0), "windk": 0.0, "yoff": 8.0, "fwd": 0.0, "dir_sent": Vector3.ZERO}


func _build_sky() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SH
	_sky_mat.set_shader_parameter("cloud", _noise())
	_sky_mat.render_priority = 0
	_sky = MeshInstance3D.new()
	_sky.name = "WeatherSky"
	var sm := SphereMesh.new()
	sm.radius = SKY_R
	sm.height = SKY_R * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky.mesh = sm
	_sky.material_override = _sky_mat
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 16384.0
	_sky.visible = false
	add_child(_sky)


## One seamless 128 px value-noise image shared by the sky and the air.
static func _noise() -> ImageTexture:
	if _noise_tex:
		return _noise_tex
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.02
	n.fractal_octaves = 5
	_noise_tex = ImageTexture.create_from_image(n.get_seamless_image(128, 128))
	return _noise_tex


func _build_key() -> void:
	_key = DirectionalLight3D.new()
	_key.name = "WeatherKey"
	_key.light_energy = 0.0
	_key.shadow_enabled = false
	_key.light_specular = 0.4
	_key.visible = false
	add_child(_key)


func _build_post() -> void:
	_post = CanvasLayer.new()
	_post.name = "WeatherLens"
	_post.layer = -10                                # over the 3D world, under every HUD layer
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = LENS_SH
	_lens_rect = ColorRect.new()
	_lens_rect.name = "Drops"
	_lens_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_rect.material = _lens_mat
	_lens_rect.visible = false
	_post.add_child(_lens_rect)
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = POST_SH
	_post_rect = ColorRect.new()
	_post_rect.name = "Veil"
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.material = _post_mat
	_post_rect.visible = false
	_post.add_child(_post_rect)
	add_child(_post)


func _build_air() -> void:
	_air_mat = ShaderMaterial.new()
	_air_mat.shader = AIR_SH
	_air_mat.set_shader_parameter("noise", _noise())
	_air_mat.set_shader_parameter("layers", AIR_LAYERS[clampi(LightingQuality.tier(), 0, 2)])
	_air_mat.render_priority = 10
	_air = MeshInstance3D.new()
	_air.name = "WeatherAir"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	_air.mesh = q
	_air.material_override = _air_mat
	_air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_air.extra_cull_margin = 16384.0
	_air.ignore_occlusion_culling = true
	_air.visible = false
	add_child(_air)


func _build_fog() -> void:
	_fog = FogVolume.new()
	_fog.name = "WeatherBody"
	_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_fog.size = Vector3(110, 44, 110)
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = FOG_SH
	_fog.material = _fog_mat
	_fog.visible = false
	add_child(_fog)


func _build_funnel() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 32
	cyl.rings = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	var n := LightingQuality.wx_funnel()
	for i in n + 1:
		var skirt := i == n
		var m := ShaderMaterial.new()
		m.shader = FUNNEL_SH
		m.set_shader_parameter("spin", 1.1 + 0.6 * float(i) if not skirt else 0.6)
		m.set_shader_parameter("skirt", 1.0 if skirt else 0.0)
		m.set_shader_parameter("seed", float(i) * 1.7)
		m.set_shader_parameter("col_b", Vector3(0.2, 0.19, 0.18).lerp(Vector3(0.13, 0.14, 0.16), float(i) / maxf(float(n), 1.0)) if not skirt else Vector3(0.42, 0.35, 0.26))
		m.render_priority = i
		var mi := MeshInstance3D.new()
		mi.name = "FunnelSkirt" if skirt else "Funnel%d" % i
		mi.mesh = cyl
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 400.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_funnel.append(mi)
		_funnel_mats.append(m)
	# the wreckage whirling round the foot: boards, branches, sods, flung out and drawn in
	var g := GPUParticles3D.new()
	g.name = "FunnelDebris"
	g.amount = [90, 180, 300][clampi(tier, 0, 2)]
	g.lifetime = 5.0
	g.local_coords = true
	g.top_level = true
	g.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 90, 120))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 16.0
	pm.emission_ring_inner_radius = 3.0
	pm.emission_ring_height = 3.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 16.0
	pm.orbit_velocity_min = 0.18
	pm.orbit_velocity_max = 0.42
	pm.radial_accel_min = -4.0
	pm.radial_accel_max = 2.5
	pm.gravity = Vector3(0, -5.0, 0)
	pm.scale_min = 6.0
	pm.scale_max = 18.0
	pm.color = Color(0.16, 0.13, 0.1, 1.0)
	pm.particle_flag_align_y = true
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.5
	pm.turbulence_noise_scale = 6.0
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var dm := ShaderMaterial.new()
	dm.shader = MOTE_SH
	dm.set_shader_parameter("shape", 2.0)
	dm.set_shader_parameter("width", 0.03)
	dm.set_shader_parameter("len", 0.0)
	dm.set_shader_parameter("spin", 5.0)
	dm.set_shader_parameter("self_lit", 1.0)
	dm.set_shader_parameter("near_fade", 2.0)
	q.material = dm
	g.draw_pass_1 = q
	g.visible = false
	add_child(g)
	_funnel_debris = g


func _build_wisps() -> void:
	var n: int = [5, 8, 11][clampi(tier, 0, 2)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = n
	_wisps = MultiMeshInstance3D.new()
	_wisps.name = "Wisps"
	_wisps.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = WISP_SH
	_wisps.material_override = m
	_wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wisps.top_level = true
	_wisps.visible = false
	mm.custom_aabb = AABB(Vector3(-80, -20, -80), Vector3(160, 40, 160))
	add_child(_wisps)
	for i in n:
		_wisp.append({"p": Vector3.ZERO, "home": Vector2.ZERO, "seed": _rng.randf(), "b": 0.0, "on_t": _rng.randf_range(-6.0, 10.0), "gy": 0.0})
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))


func _build_ghosts() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	for i in [2, 4, 5][clampi(tier, 0, 2)]:
		var mi := MeshInstance3D.new()
		mi.name = "Figure%d" % i
		mi.mesh = q
		var gm := ShaderMaterial.new()                 # one material per figure (no instance uniforms: the project's buffer is full)
		gm.shader = GHOST_SH
		gm.set_shader_parameter("seed", float(i) * 3.7)
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.extra_cull_margin = 4.0
		mi.visible = false
		add_child(mi)
		_ghosts.append(mi)
		_ghost_mats.append(gm)
		_ghost.append({"t": -_rng.randf_range(0.0, 6.0), "life": 12.0, "p": Vector3.ZERO, "drift": Vector3.ZERO})


func _build_trickle() -> void:
	var g := GPUParticles3D.new()
	g.name = "QuakeDust"
	g.amount = [60, 120, 200][clampi(tier, 0, 2)]
	g.lifetime = 2.2
	g.local_coords = false
	g.one_shot = false
	g.explosiveness = 0.0
	g.visibility_aabb = AABB(Vector3(-50, -30, -50), Vector3(100, 60, 100))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.emitting = false
	g.amount_ratio = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -6.0, 0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.color = Color(0.55, 0.47, 0.37, 0.7)
	pm.scale_min = 0.8
	pm.scale_max = 2.4
	pm.particle_flag_align_y = true
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = MOTE_SH
	m.set_shader_parameter("shape", 1.0)
	m.set_shader_parameter("width", 0.004)
	m.set_shader_parameter("len", 0.12)
	m.set_shader_parameter("self_lit", 1.4)
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	_trickle = g


# --- per frame ---------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _warming:
		return
	_clock += delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, 0.1)
		_targets()
	_ground_t -= delta
	if _ground_t <= 0.0:
		_ground_t = TickPhase.next(_ground_t, 0.25)
		_ground_y = RL.height_at(cam.global_position.x, cam.global_position.z)
	var roof := float(weather.get("outdoor")) if weather != null else 1.0
	_out = lerpf(_out, roof * (1.0 - Reg.indoor), 1.0 - exp(-delta / 0.6))
	_pools_step(cam, delta)
	_air_step(cam, delta)
	_fog_step(cam, delta)
	_sky_step(cam, delta)
	_post_step(delta)
	_funnel_step(cam, delta)
	_wisps_step(cam, delta)
	_ghosts_step(cam, delta)
	_quake_step(cam, delta)
	_locals_step()
	if _debug:
		_dbg_t -= delta
		if _dbg_t <= 0.0:
			_dbg_t = 1.0
			var pl := ""
			for p: String in POOLS:
				pl += " %s=%s:%.2f" % [p, String((_pools[p] as Dictionary).cur), float((_pools[p] as Dictionary).ratio)]
			var evs := ""
			if director != null:
				for e: Dictionary in director.events:
					evs += "%s:%.2f:%s " % [e.id, float(e.env), e.get("foff", "-")]
			print("WXEV ", evs, " funnel_k ", _funnel_k)
			if _funnel_k > 0.01:
				print("WXFUNNEL at %s k %.2f vis %s pos %s scale %s" % [_funnel_at, _funnel_k, _funnel[0].visible, _funnel[0].global_position, _funnel[0].global_basis.get_scale()])
			print("WXFX w=%s air=%s %s k=%.2f sheet=%.2f haze=%.4f fog=%s %.3f lens=%.2f flash=%.2f out=%.2f%s" % [str(WxState.w.keys()), _air.visible, _air_cur, _air_k, _air_sheet,
				float(_haze.d), _fog.visible, float(_fog_c.d), float(_post_cur.lens), WxState.flash, _out, pl])


## 10 Hz: what the eased weights ask of each pool, the air, the body, the sky, the light and the lens.
func _targets() -> void:
	_dens.clear()
	for p: String in POOLS:
		_dens[p] = {"id": "", "dens": 0.0}
	var sky_sum := 0.0
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for k in _sky_t:
		_sky_t[k] = 0.0
	var lens := 0.0
	var frost := 0.0
	var vig := 0.0
	var tint := Vector4.ZERO
	var tint_sum := 0.0
	var lcol := Vector3.ZERO
	var lsum := 0.0
	var le := 0.0
	var up := 0.0
	var air_best := 0.0
	var air_id := ""
	var air_d := 0.0
	var air_s := 0.0
	var hz := {"col": Vector3.ZERO, "d": 0.0, "low": 0.0, "streak": 0.0, "max": 0.0, "w": 0.0}
	var fg := {"d": 0.0, "alb": Vector3.ZERO, "emit": Vector3.ZERO, "top": 0.0, "lumpy": 0.0, "scale": 0.0, "shapes": 0.0, "w": 0.0}
	var alight := Vector3(AIR_NIGHT.r, AIR_NIGHT.g, AIR_NIGHT.b)
	for id: String in WxState.w:
		var we := float(WxState.w[id])
		if we < 0.01 or not Kinds.KINDS.has(id):
			continue
		for pair in [["pre", "pn"], ["pre2", "pn2"]]:
			var pid := String(Kinds.f(id, pair[0], ""))
			if pid == "" or not PROFILES.has(pid):
				continue
			var d := we * float(Kinds.f(id, pair[1], 1.0))
			var pool := String((PROFILES[pid] as Dictionary).pool)
			if d > float((_dens[pool] as Dictionary).dens):
				_dens[pool] = {"id": pid, "dens": d}
		if KIND_AIR.has(id):
			var ka: Array = KIND_AIR[id]
			if we * float(ka[1]) > air_best:
				air_best = we * float(ka[1])
				air_id = String(ka[0])
				air_d = float(ka[1]) * we
				air_s = float(ka[2]) * we
		if KIND_HAZE.has(id):
			var h: Dictionary = KIND_HAZE[id]
			var hc: Color = h.col
			hz.col = (hz.col as Vector3) + Vector3(hc.r, hc.g, hc.b) * we
			hz.d = maxf(float(hz.d), float(h.d) * we)
			hz.low = float(hz.low) + float(h.low) * we
			hz.streak = float(hz.streak) + float(h.streak) * we
			hz.max = maxf(float(hz.max), float(h.max))
			hz.w = float(hz.w) + we
		if KIND_FOG.has(id):
			var f: Dictionary = KIND_FOG[id]
			var fa: Color = f.alb
			var fe: Color = f.emit
			fg.d = maxf(float(fg.d), float(f.d) * we)
			fg.alb = (fg.alb as Vector3) + Vector3(fa.r, fa.g, fa.b) * we
			fg.emit = (fg.emit as Vector3) + Vector3(fe.r, fe.g, fe.b) * we
			fg.top = float(fg.top) + float(f.top) * we
			fg.lumpy = float(fg.lumpy) + float(f.lumpy) * we
			fg.scale = float(fg.scale) + float(f.scale) * we
			fg.shapes = maxf(float(fg.shapes), float(f.get("shapes", 0.0)) * we)
			fg.w = float(fg.w) + we
		var sk: Dictionary = Kinds.f(id, "sky", {})
		var strength := maxf(maxf(float(sk.get("cover", 0.0)), float(sk.get("glow", 0.0))), maxf(float(sk.get("aurora", 0.0)), maxf(float(sk.get("blood", 0.0)), float(sk.get("void_k", 0.0)))))
		if not sk.is_empty():
			for key: String in _sky_t:
				_sky_t[key] = maxf(float(_sky_t[key]), float(sk.get(key, 0.0)) * we)
			var sw := we * maxf(strength, 0.05)
			sky_sum += sw
			var a: Color = sk.get("a", Color(0.04, 0.05, 0.1))
			var b: Color = sk.get("b", Color(0.3, 0.36, 0.7))
			ca += Vector3(a.r, a.g, a.b) * sw
			cb += Vector3(b.r, b.g, b.b) * sw
			# the air takes the weather's light: the storm's cold blue, the fire sky's orange, the dust's amber
			alight = alight.lerp(Vector3(b.r, b.g, b.b) * 0.55 + Vector3(0.05, 0.05, 0.06), clampf(we * 0.6, 0.0, 0.6))
		var li: Dictionary = Kinds.f(id, "light", {})
		if li.has("col"):
			var lc: Color = li.col
			var lw := we * float(li.e)
			lsum += lw
			lcol += Vector3(lc.r, lc.g, lc.b) * lw
			le = maxf(le, lw)
			up = maxf(up, we * (1.0 if float(sk.get("glow", 0.0)) > 0.25 else 0.0))
		var po: Dictionary = Kinds.f(id, "post", {})
		if not po.is_empty():
			lens = maxf(lens, float(po.get("lens", 0.0)) * we)
			frost = maxf(frost, float(po.get("frost", 0.0)) * we)
			vig = maxf(vig, float(po.get("vig", 0.0)) * we)
			if po.has("tint"):
				var tc: Color = po.tint
				tint += Vector4(tc.r, tc.g, tc.b, tc.a) * we
				tint_sum += we
	if sky_sum > 0.001:
		ca /= sky_sum
		cb /= sky_sum
		_t_col_a = Color(ca.x, ca.y, ca.z)
		_t_col_b = Color(cb.x, cb.y, cb.z)
	if lsum > 0.001:
		lcol /= lsum
		_light_col = Color(lcol.x, lcol.y, lcol.z)
	_light_t = le * LightingQuality.wx_key()
	_light_up = up
	_post_t.lens = lens if LENS_ON[clampi(LightingQuality.tier(), 0, 2)] else 0.0
	_post_t.frost = frost if LightingQuality.wx_frost() else 0.0
	_post_t.vig = vig
	if tint_sum > 0.001:
		var tv := tint / tint_sum
		_post_t.tint = Color(tv.x, tv.y, tv.z, tv.w * minf(tint_sum, 1.0))
	else:
		_post_t.tint = Color(0, 0, 0, 0)
	_air_want = {"id": air_id, "d": air_d, "s": air_s}
	if float(hz.w) > 0.001:
		var hw := float(hz.w)
		var hcv: Vector3 = (hz.col as Vector3) / hw
		_haze_t = {"col": Color(hcv.x, hcv.y, hcv.z), "d": float(hz.d), "low": float(hz.low) / hw, "streak": float(hz.streak) / hw, "max": float(hz.max)}
	else:
		_haze_t.d = 0.0
	if float(fg.w) > 0.001:
		var fw := float(fg.w)
		var av: Vector3 = (fg.alb as Vector3) / fw
		var ev: Vector3 = (fg.emit as Vector3) / fw
		_fog_t = {"d": float(fg.d) * float(BODY[clampi(LightingQuality.tier(), 0, 2)]), "alb": Color(av.x, av.y, av.z), "emit": Color(ev.x, ev.y, ev.z), "top": float(fg.top) / fw, "lumpy": float(fg.lumpy) / fw, "scale": float(fg.scale) / fw, "shapes": float(fg.shapes)}
	else:
		_fog_t.d = 0.0
		_fog_t.shapes = 0.0
	_air_light_t = Color(alight.x, alight.y, alight.z)
	_wall_want = director.storm_wall() if director != null else {}       # (eased per frame in _sky_step)


# --- the near particles -----------------------------------------------------------------------------------------------

func _pools_step(cam: Camera3D, delta: float) -> void:
	var cp := cam.global_position
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var wv := Vector3(WxState.dir.x, 0.0, WxState.dir.y) * WxState.strength * WIND_MS
	var al := _air_light + Color(0.8, 0.85, 1.0) * WxState.flash * 0.8
	for p: String in POOLS:
		var pl: Dictionary = _pools[p]
		var want: Dictionary = _dens.get(p, {"id": "", "dens": 0.0})
		var g: GPUParticles3D = pl.node
		var want_id := String(want.id)
		var dens := float(want.dens) * _out
		var cur := String(pl.cur)
		# a profile change: fade the pool out, swap while it is empty, fade in
		var goal := dens
		if want_id != cur and dens > 0.01:
			if float(pl.ratio) > 0.02 and cur != "":
				goal = 0.0
			else:
				_apply(pl, want_id)
				cur = want_id
		var tau := 1.0 if goal > float(pl.ratio) else 1.4
		pl.ratio = lerpf(float(pl.ratio), goal, 1.0 - exp(-delta / tau))
		if float(pl.ratio) < 0.004 and goal <= 0.0:
			pl.ratio = 0.0
		var r := float(pl.ratio)
		if g.amount_ratio != r:
			g.amount_ratio = r
		var on := r > 0.01
		if g.emitting != on:
			g.emitting = on
		if not on or cur == "":
			continue
		g.global_position = cp + fwd * float(pl.fwd) + Vector3(0, float(pl.yoff), 0)
		if p != "glow":
			(pl.mat as ShaderMaterial).set_shader_parameter("air_light", al)
		# the fall bends with the wind: its velocity, not its sprite, so the streaks slant as they really move
		var base: Vector3 = pl.base_dir
		var sp := float(pl.speed)
		var vel := base * sp + wv * float(pl.windk)
		var dv := vel.normalized() if vel.length() > 0.01 else Vector3(0, 1, 0)
		if dv.distance_squared_to(pl.dir_sent) > 0.0004:
			pl.dir_sent = dv
			var pm: ParticleProcessMaterial = pl.pm
			pm.direction = dv
			var k := vel.length() / maxf(sp, 0.01)
			pm.initial_velocity_min = float(pl.vmin) * k
			pm.initial_velocity_max = float(pl.vmax) * k


func _apply(pl: Dictionary, id: String) -> void:
	var pr: Dictionary = PROFILES[id]
	var pm: ParticleProcessMaterial = pl.pm
	var g: GPUParticles3D = pl.node
	var m: ShaderMaterial = pl.mat
	pm.color = pr.col
	pm.scale_min = (pr.size as Vector2).x
	pm.scale_max = (pr.size as Vector2).y
	pm.initial_velocity_min = (pr.vel as Vector2).x
	pm.initial_velocity_max = (pr.vel as Vector2).y
	pm.gravity = pr.grav
	pm.spread = float(pr.spread)
	pm.turbulence_noise_strength = float(pr.turb)
	pm.emission_box_extents = pr.box
	g.lifetime = float(pr.life)
	m.set_shader_parameter("len", float(pr.get("len", 0.3)))
	m.set_shader_parameter("width", float(pr.get("width", 0.002)))
	m.set_shader_parameter("shape", float(pr.get("shape", 0.0)))
	m.set_shader_parameter("spin", float(pr.get("spin", 0.0)))
	m.set_shader_parameter("near_fade", float(pr.get("near", 0.5)))
	if pr.has("heat"):
		m.set_shader_parameter("heat", float(pr.heat))
	else:
		m.set_shader_parameter("self_lit", float(pr.get("self", 0.3)))
	pl.cur = id
	pl.base_dir = (pr.dir as Vector3).normalized()
	pl.windk = float(pr.windk)
	pl.yoff = float(pr.yoff)
	pl.fwd = float(pr.fwd)
	pl.vmin = (pr.vel as Vector2).x
	pl.vmax = (pr.vel as Vector2).y
	pl.speed = ((pr.vel as Vector2).x + (pr.vel as Vector2).y) * 0.5
	pl.dir_sent = Vector3.ZERO


# --- the air -----------------------------------------------------------------------------------------------------------

func _air_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.0)
	# the drop field: fade out across a profile swap, like a pool
	var want_id := String(_air_want.id)
	var goal := float(_air_want.d) * _out
	if want_id != _air_cur and goal > 0.01:
		if _air_k > 0.02 and _air_cur != "":
			goal = 0.0
		else:
			_air_cur = want_id
			_air_cache.erase("mode")
	if want_id == "" and _air_cur != "" and _air_k < 0.004:
		_air_cur = ""
	_air_k = lerpf(_air_k, goal, k)
	_air_sheet = lerpf(_air_sheet, float(_air_want.s) if want_id == _air_cur else 0.0, k)
	for key: String in ["d", "low", "streak", "max"]:
		_haze[key] = lerpf(float(_haze[key]), float(_haze_t[key]), k)
	_haze.col = (_haze.col as Color).lerp(_haze_t.col, k)
	_air_light = _air_light.lerp(_air_light_t, k)
	var hd := float(_haze.d) * (0.25 + 0.75 * _out)
	var vis := (_air_k > 0.004 and _air_cur != "") or hd > 0.0002
	if _air.visible != vis:
		_air.visible = vis
	# the camera's unwrapped yaw: the field stays put while the view turns
	var f := -cam.global_basis.z
	var a := atan2(f.z, f.x)
	if _yaw_prev == INF:
		_yaw_prev = a
	_yaw += wrapf(a - _yaw_prev, -PI, PI)
	_yaw_prev = a
	if absf(_yaw) > 4096.0:
		_yaw = wrapf(_yaw, -PI, PI)
	if not vis:
		return
	_air.global_position = cam.global_position - cam.global_basis.z * 1.0
	var m := _air_mat
	var c := _air_cache
	var flash := WxState.flash
	_s(m, c, "clock", _clock)
	_s(m, c, "yaw", _yaw)
	_s(m, c, "flash", flash)
	_s(m, c, "flash_col", WxState.flash_col)
	_s(m, c, "amb", _air_light)
	_s(m, c, "hcol", _haze.col)
	_s(m, c, "hden", hd)
	_s(m, c, "hmax", float(_haze.max))
	_s(m, c, "hlow", float(_haze.low))
	_s(m, c, "hstreak", float(_haze.streak))
	_s(m, c, "hground", _ground_y)
	var wv := WxState.dir * WxState.strength * WIND_MS
	_s(m, c, "hwind", wv)
	if _air_cur == "":
		_s(m, c, "dens", 0.0)
		_s(m, c, "sheets", 0.0)
		return
	var pr: Dictionary = AIR[_air_cur]
	if not c.has("mode"):
		_s(m, c, "mode", int(pr.mode))
		_s(m, c, "pcol", pr.pcol)
		_s(m, c, "scol", pr.get("scol", Color(0.5, 0.55, 0.65, 0.3)))
		_s(m, c, "rad", float(pr.rad))
		_s(m, c, "cw0", float(pr.cw0))
		_s(m, c, "ch", float(pr.ch))
		_s(m, c, "wob", float(pr.get("wob", 0.0)))
		_s(m, c, "glow_e", float(pr.get("glow", 0.0)))
		_s(m, c, "clump", float(pr.get("clump", 0.0)))
	# the crosswind seen on screen slants the fall; a crosswind stronger than three times the fall makes the drops fly faster, not flatter (flatter bends into arcs on the cylinders)
	var fall := float(pr.fall)
	var right := cam.global_basis.x
	var cross := (Vector2(right.x, right.z).normalized()).dot(wv * float(pr.windk))
	var af := maxf(absf(fall), absf(cross) / 3.0)
	var slant := clampf(cross / af, -3.0, 3.0)
	_travel = fposmod(_travel + af * signf(fall) * delta, 256.0)
	var speed := sqrt(af * af + cross * cross)
	var slen := float(pr.slen) + (speed / 90.0 * float(pr.get("blur", 1.0)) if int(pr.mode) == 1 or int(pr.mode) == 3 else 0.0)
	_s(m, c, "travel", _travel)
	_s(m, c, "fall_sign", signf(fall))
	_s(m, c, "slant", slant)
	_s(m, c, "slen", slen)
	_s(m, c, "dens", _air_k)
	_s(m, c, "sheets", _air_sheet)


# --- the body of air (the FogVolume) ---------------------------------------------------------------------------------------

func _fog_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.5)
	for key: String in ["d", "top", "lumpy", "scale", "shapes"]:
		_fog_c[key] = lerpf(float(_fog_c[key]), float(_fog_t[key]), k)
	_fog_c.alb = (_fog_c.alb as Color).lerp(_fog_t.alb, k)
	_fog_c.emit = (_fog_c.emit as Color).lerp(_fog_t.emit, k)
	var d := float(_fog_c.d) * (1.0 - Reg.indoor)
	var vis := d > 0.0008
	if _fog.visible != vis:
		_fog.visible = vis
	if not vis:
		return
	var cp := cam.global_position
	_fog.global_position = Vector3(cp.x, _ground_y + 14.0, cp.z)
	var m := _fog_mat
	var c := _fog_cache
	_s(m, c, "dens", d)
	_s(m, c, "alb", _fog_c.alb)
	_s(m, c, "emit", _fog_c.emit)
	_s(m, c, "top", float(_fog_c.top))
	_s(m, c, "lumpy", float(_fog_c.lumpy))
	_s(m, c, "scale", float(_fog_c.scale))
	_s(m, c, "shapes", float(_fog_c.shapes))
	_s(m, c, "ground", _ground_y)
	_s(m, c, "wind", WxState.dir * WxState.strength * WIND_MS * 0.6)
	_s(m, c, "clock", _clock)


# --- the sky, the light and the lens ---------------------------------------------------------------------------

func _sky_step(cam: Camera3D, delta: float) -> void:
	var k := 1.0 - exp(-delta / 1.2)
	var any := 0.0
	for key: String in _sky_cur:
		_sky_cur[key] = lerpf(float(_sky_cur[key]), float(_sky_t[key]), k)
		any = maxf(any, float(_sky_cur[key]))
	# the storm wall on the horizon: eased by angle and strength
	var wk := 0.0
	var wang := _wall_ang
	var ww := _wall_w
	if not _wall_want.is_empty():
		wk = float(_wall_want.k)
		var wd: Vector2 = _wall_want.dir
		wang = wd.angle()
		ww = float(_wall_want.width)
	if wk > 0.01 and _wall_k < 0.01:
		_wall_ang = wang
	_wall_k = lerpf(_wall_k, wk, 1.0 - exp(-delta / 1.5))
	_wall_ang = lerp_angle(_wall_ang, wang, 1.0 - exp(-delta / 2.0))
	_wall_w = lerpf(_wall_w, ww, k)
	var flash := WxState.flash
	any = maxf(any, maxf(_wall_k, flash * 0.5))
	var vis := any > 0.008
	if _sky.visible != vis:
		_sky.visible = vis
	if vis:
		_col_a = _col_a.lerp(_t_col_a, k)
		_col_b = _col_b.lerp(_t_col_b, k)
		_sky.global_position = cam.global_position
		var wd2 := Vector2(WxState.dir.x, WxState.dir.y)
		_drift += wd2 * (0.004 + WxState.strength * 0.02 + WxState.shear * 0.015) * delta
		_drift = Vector2(fposmod(_drift.x, 64.0), fposmod(_drift.y, 64.0))
		_s(_sky_mat, _sky_cache, "cover", float(_sky_cur.cover))
		_s(_sky_mat, _sky_cache, "glow", float(_sky_cur.glow))
		_s(_sky_mat, _sky_cache, "aurora", float(_sky_cur.aurora))
		_s(_sky_mat, _sky_cache, "blood", float(_sky_cur.blood))
		_s(_sky_mat, _sky_cache, "void_k", float(_sky_cur.void_k))
		_s(_sky_mat, _sky_cache, "col_a", Vector3(_col_a.r, _col_a.g, _col_a.b))
		_s(_sky_mat, _sky_cache, "col_b", Vector3(_col_b.r, _col_b.g, _col_b.b))
		_s(_sky_mat, _sky_cache, "wall", _wall_k)
		_s(_sky_mat, _sky_cache, "wall_dir", Vector2(cos(_wall_ang), sin(_wall_ang)))
		_s(_sky_mat, _sky_cache, "wall_w", _wall_w)
		_s(_sky_mat, _sky_cache, "flash", flash)
		_s(_sky_mat, _sky_cache, "flash_dir", WxState.flash_dir)
		_s(_sky_mat, _sky_cache, "drift", _drift)
		_s(_sky_mat, _sky_cache, "clock", _clock)
	# the key light: the weather's colour on the land, eased (the lighting system takes it over once it renders WxState.light)
	_light_e = lerpf(_light_e, 0.0 if WxState.lit_by_director else _light_t, k)
	var lv := _light_e > 0.004
	if _key.visible != lv:
		_key.visible = lv
	if lv:
		_key.light_energy = _light_e
		_key.light_color = _light_col
		var up := clampf(_light_up, 0.0, 1.0)
		var d := Vector3(-0.3, -1.0, -0.2).lerp(Vector3(0.25, 0.9, 0.2), up)
		_key.global_basis = Basis.looking_at(d.normalized(), Vector3.RIGHT if up > 0.5 else Vector3.UP)
		_key.global_position = cam.global_position


func _post_step(delta: float) -> void:
	var k := 1.0 - exp(-delta / 0.9)
	_post_cur.lens = lerpf(float(_post_cur.lens), float(_post_t.lens) * _out, k)
	_post_cur.frost = lerpf(float(_post_cur.frost), float(_post_t.frost), k)
	_post_cur.vig = lerpf(float(_post_cur.vig), float(_post_t.vig), k)
	var tc: Color = _post_cur.tint
	_post_cur.tint = tc.lerp(_post_t.tint, k)
	var vs := get_viewport().get_visible_rect().size
	if vs != _vp_size and vs.y > 1.0:
		_vp_size = vs
		_post_mat.set_shader_parameter("aspect", vs.x / vs.y)
		_lens_mat.set_shader_parameter("aspect", vs.x / vs.y)
		_lens_mat.set_shader_parameter("px", Vector2(1.0 / vs.x, 1.0 / vs.y))
	var lv := float(_post_cur.lens) > 0.006
	if _lens_rect.visible != lv:
		_lens_rect.visible = lv
	if lv:
		_s(_lens_mat, _post_cache, "lens", float(_post_cur.lens))
		_lens_mat.set_shader_parameter("clock", _clock)
	var any := maxf(float(_post_cur.frost), maxf(float(_post_cur.vig), (_post_cur.tint as Color).a))
	var vis := any > 0.006
	if _post_rect.visible != vis:
		_post_rect.visible = vis
	if not vis:
		return
	_s(_post_mat, _post_cache, "frost", float(_post_cur.frost))
	_s(_post_mat, _post_cache, "vig", float(_post_cur.vig))
	_s(_post_mat, _post_cache, "tint", _post_cur.tint)
	_s(_post_mat, _post_cache, "clock", _clock)


## A shader parameter written only when it moved (a uniform write is a material update).
func _s(mat: ShaderMaterial, cache: Dictionary, key: String, v: Variant) -> void:
	var old: Variant = cache.get(key)
	if old != null and typeof(old) == typeof(v) and old == v:
		return
	cache[key] = v
	mat.set_shader_parameter(key, v)


# --- the funnel ------------------------------------------------------------------------------------------------------

func _funnel_step(cam: Camera3D, delta: float) -> void:
	var want := 0.0
	var at := _funnel_at
	var near_d := 1.0e9
	var cp := cam.global_position
	if director != null:
		for e: Dictionary in director.events:
			if bool(Kinds.f(e.id, "funnel", false)) and float(e.env) > 0.05:
				var c: Vector2 = (e.c as Vector2) + (e.get("foff", Vector2.ZERO) as Vector2)
				var d := Vector2(cp.x, cp.z).distance_to(c)
				if d < near_d:
					near_d = d
					at = c
					want = float(e.env) * (1.0 - smoothstep(1100.0, 1700.0, d))
	_funnel_at = at
	_funnel_k = lerpf(_funnel_k, want, 1.0 - exp(-delta / 2.0))
	WxState.funnel = Vector3(at.x, RL.height_at(at.x, at.y), at.y) if _funnel_k > 0.05 else Vector3.INF
	var vis := _funnel_k > 0.02
	if _funnel_debris.visible != vis:
		_funnel_debris.visible = vis
		_funnel_debris.emitting = vis
	if not vis:
		for mi in _funnel:
			mi.visible = false
		return
	var ground := Vector3(at.x, RL.height_at(at.x, at.y) - 1.0, at.y)
	var rel := ground - cp
	var dist := Vector2(rel.x, rel.z).length()
	var k := 1.0 if dist < FUNNEL_REAL else FUNNEL_REAL / dist           # past the far plane: scaled about the camera
	var foot := cp + rel * k
	var wd := WxState.dir
	var n := _funnel.size() - 1
	var fl := WxState.flash
	for i in _funnel.size():
		var mi := _funnel[i]
		if not mi.visible:
			mi.visible = true
		var m := _funnel_mats[i]
		if i == n:
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(30.0, 26.0, 30.0) * k), foot + Vector3(0, 13.0 * k, 0))
			m.set_shader_parameter("alpha", 0.75 * _funnel_k)
		else:
			var s := 1.0 - 0.1 * float(i)
			var h := 250.0 * (1.0 - 0.04 * float(i))
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(75.0 * s, h, 75.0 * s) * k), foot + Vector3(0, h * 0.5 * k, 0))
			m.set_shader_parameter("alpha", (0.9 - 0.14 * float(i)) * _funnel_k)
			m.set_shader_parameter("bend", 0.35 + 0.15 * WxState.strength)
			m.set_shader_parameter("lean_dir", wd)
		m.set_shader_parameter("clock", _clock)
		m.set_shader_parameter("flash", fl)
		m.set_shader_parameter("amb", Vector3(_air_light.r, _air_light.g, _air_light.b))
	_funnel_debris.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), foot + Vector3(0, 1.0, 0))


# --- the wisps ----------------------------------------------------------------------------------------------------------

## Will-o'-the-wisps: a few cold flames low over the ground ahead of the wanderer. They keep together and LEAD: when he comes within
## 16 m the group drifts on along its heading (curving slowly), when he falls behind it waits; each one wanders round its place in the
## group on its own slow path, hesitates (stops dead for a breath), goes out and kindles again. Their light goes through WxState local
## lights (the two nearest), small and cold, touching the reeds and the water.
func _wisps_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("wisp_swarm") * (1.0 - Reg.indoor)
	_wisp_k = lerpf(_wisp_k, w, 1.0 - exp(-delta / 2.0))
	var vis := _wisp_k > 0.02
	if _wisps.visible != vis:
		_wisps.visible = vis
	if not vis:
		_wisp_anchor = Vector2.INF
		WxState.set_local(WISP_KEYS[0], {})
		WxState.set_local(WISP_KEYS[1], {})
		return
	var cp := cam.global_position
	var c2 := Vector2(cp.x, cp.z)
	var f := -cam.global_basis.z
	var f2 := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2(1, 0)
	if _wisp_anchor == Vector2.INF or _wisp_anchor.distance_to(c2) > 90.0:
		_wisp_anchor = c2 + f2.rotated(_rng.randf_range(-0.4, 0.4)) * 26.0
		_wisp_head = f2
		for i in _wisp.size():
			var o: Dictionary = _wisp[i]
			o.home = Vector2(_rng.randf_range(-11.0, 11.0), _rng.randf_range(-9.0, 9.0))
			o.p = Vector3(_wisp_anchor.x + (o.home as Vector2).x, 0.0, _wisp_anchor.y + (o.home as Vector2).y)
	# lead: drift on when he is close, wait when he lags
	var gap := _wisp_anchor.distance_to(c2)
	var pace := clampf((24.0 - gap) / 8.0, 0.0, 1.0) * 1.6
	_wisp_head = _wisp_head.rotated(sin(_clock * 0.05) * 0.04 * delta)
	_wisp_anchor += _wisp_head * pace * delta
	_wisp_tick -= delta
	var heights := _wisp_tick <= 0.0
	if heights:
		_wisp_tick = TickPhase.next(_wisp_tick, 0.2)
	var mm := _wisps.multimesh
	var best := [-1, -1]
	var best_s := [0.0, 0.0]
	for i in _wisp.size():
		var o: Dictionary = _wisp[i]
		var sd := float(o.seed)
		o.on_t = float(o.on_t) + delta
		# lit for 9-20 s, out for 3-9 s: never all at once
		var cyc := 12.0 + sd * 14.0
		var ph := fposmod(float(o.on_t), cyc) / cyc
		var lit := smoothstep(0.0, 0.1, ph) * (1.0 - smoothstep(0.62, 0.72, ph))
		o.b = lerpf(float(o.b), lit * _wisp_k, 1.0 - exp(-delta / 0.8))
		# wander round its place, with hesitations: the speed gate shuts now and then
		var gate := smoothstep(0.1, 0.5, sin(_clock * (0.31 + sd * 0.2) + sd * 30.0) * 0.5 + 0.5)
		var hm: Vector2 = o.home
		var tgt := _wisp_anchor + hm + Vector2(sin(_clock * 0.13 + sd * 9.0), cos(_clock * 0.11 + sd * 5.0)) * 3.0
		var p: Vector3 = o.p
		var p2 := Vector2(p.x, p.z)
		p2 = p2.lerp(tgt, 1.0 - exp(-delta * 0.35 * gate))
		if heights:
			o.gy = RL.height_at(p2.x, p2.y)
		var y := float(o.gy) + 0.55 + 0.35 * sin(_clock * 0.4 + sd * 12.0) + sd * 0.5
		p = Vector3(p2.x, lerpf(p.y if p.y != 0.0 else y, y, 1.0 - exp(-delta * 1.5)), p2.y)
		o.p = p
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(float(o.b), sd, 0.0, 0.0))
		var score := float(o.b) / (1.0 + p.distance_to(cp) * 0.05)
		if score > best_s[0]:
			best_s[1] = best_s[0]
			best[1] = best[0]
			best_s[0] = score
			best[0] = i
		elif score > best_s[1]:
			best_s[1] = score
			best[1] = i
	for j in 2:
		if best[j] >= 0 and float((_wisp[best[j]] as Dictionary).b) > 0.05:
			var o2: Dictionary = _wisp[best[j]]
			var wl: Dictionary = _wisp_l[j]
			wl.pos = o2.p
			wl.color = Color(0.55, 0.95, 0.82)
			wl.energy = 0.45 * float(o2.b)
			wl.range = 4.0
			WxState.set_local(WISP_KEYS[j], wl)
		else:
			WxState.set_local(WISP_KEYS[j], {})


# --- the figures in the ghost mist -----------------------------------------------------------------------------------------

func _ghosts_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("ghost_mist") * (1.0 - Reg.indoor)
	var on := w > 0.2
	var cp := cam.global_position
	var f := -cam.global_basis.z
	var fa := atan2(f.z, f.x)
	for i in _ghosts.size():
		var g: Dictionary = _ghost[i]
		var mi := _ghosts[i]
		if not on:
			if mi.visible:
				mi.visible = false
			g.t = -_rng.randf_range(0.0, 4.0)
			continue
		g.t = float(g.t) + delta
		if float(g.t) < 0.0:
			continue
		if float(g.t) < delta * 1.5:
			# a new figure: somewhere ahead, 14-34 m off, on the ground
			var a := fa + _rng.randf_range(-1.1, 1.1)
			var r := _rng.randf_range(14.0, 34.0)
			var x := cp.x + cos(a) * r
			var z := cp.z + sin(a) * r
			var h := _rng.randf_range(1.75, 2.05)
			g.p = Vector3(x, RL.height_at(x, z) + h * 0.5, z)
			g.life = _rng.randf_range(9.0, 16.0)
			var side := Vector3(-sin(a), 0.0, cos(a)) * _rng.randf_range(-0.35, 0.35)
			g.drift = side
			mi.scale = Vector3(h * 0.48, h, 1.0)
			mi.visible = true
		var life := float(g.life)
		var t := float(g.t)
		var fade := smoothstep(0.0, 3.0, t) * (1.0 - smoothstep(life - 3.0, life, t)) * clampf(w * 1.3, 0.0, 1.0)
		g.p = (g.p as Vector3) + (g.drift as Vector3) * delta
		mi.global_position = g.p
		_ghost_mats[i].set_shader_parameter("fade", fade)
		_ghost_mats[i].set_shader_parameter("clock", _clock)
		if t >= life:
			mi.visible = false
			g.t = -_rng.randf_range(2.0, 7.0)


# --- the tremor -----------------------------------------------------------------------------------------------------------

## Volcanic tremors: every few seconds a jolt. The view shakes (the camera's own kick, scaled by the Access setting) and dust lets go
## from roofs and rock round the wanderer: a handful of short-lived falling trickles at the edges of whatever stands over the ground.
func _quake_step(cam: Camera3D, delta: float) -> void:
	var w := WxState.get_w("tremors")
	if w < 0.25:
		if _trickle.emitting:
			_trickle.emitting = false
		return
	_quake_t -= delta
	if _quake_t > 0.0:
		return
	_quake_t = _rng.randf_range(2.0, 6.0) / w
	var amt := _rng.randf_range(0.25, 0.75) * w
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) if is_inside_tree() else null
	if player != null:
		var pc: Variant = player.get("camera_ctl")
		if pc != null and pc.has_method("kick_dir"):
			pc.kick_dir(amt, Vector3.ZERO)
		elif player.has_method("cam_kick"):
			player.cam_kick(amt)
	WxState.shake = amt
	_quake_at = cam.global_position
	_quake_amt = amt
	_quake_fwd = -cam.global_basis.z
	Phys.at_tick(_quake_rays)                   # the rays on the physics tick (physics runs on its own thread)
	# dust kicked up off the ground where the land shudders, in the half of the land in view
	var fa := atan2(_quake_fwd.z, _quake_fwd.x)
	for i in 5:
		var a := fa + _rng.randf_range(-0.7, 0.7)
		var r := _rng.randf_range(8.0, 45.0)
		var x := _quake_at.x + cos(a) * r
		var z := _quake_at.z + sin(a) * r
		Vfx.burst(Vector3(x, RL.height_at(x, z) + 0.3, z), QUAKE_DUST_COL, QUAKE_DUST)


func _quake_rays() -> void:
	quake_dust(_quake_at, _quake_amt)


## Dust trickles from whatever stands over the ground within 30 m of `at` (roofs, ledges, rock): a few downward rays find their edges.
func quake_dust(at: Vector3, amt: float) -> void:
	var sp := Phys.space(self)
	if sp == null:
		return
	if not _trickle.emitting:
		_trickle.emitting = true
		_trickle.amount_ratio = 0.0
	var found := 0
	for i in 10:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(5.0, 30.0)
		var x := at.x + cos(a) * r
		var z := at.z + sin(a) * r
		var gy := RL.height_at(x, z)
		var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, gy + 30.0, z), Vector3(x, gy - 1.0, z), 1))
		if hit.is_empty():
			continue
		var hp: Vector3 = hit.position
		if hp.y < gy + 1.6:
			continue
		found += 1
		var n := int(10 + 14 * amt)
		for k in n:
			var o := Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.1, 0.05), _rng.randf_range(-0.9, 0.9))
			var v := Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(-0.8, 0.0), _rng.randf_range(-0.3, 0.3))
			_trickle.emit_particle(Transform3D(Basis.IDENTITY, hp + o), v, Color(0.55, 0.47, 0.37, 0.75), Color(0, 0, 0, 0),
				GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)
		if found >= 4:
			break


# --- the weather's local lights (fallback) ----------------------------------------------------------------------------------

## Until the lighting system renders WxState local lights (WxState.lit_by_director), the two strongest are shown here.
func _locals_step() -> void:
	var ll: Array = WxState.light.get("local_lights", [])
	var use := not WxState.lit_by_director and not ll.is_empty()
	# the two strongest, without sorting (no allocation)
	var b0 := -1
	var b1 := -1
	if use:
		for i in ll.size():
			var en := float((ll[i] as Dictionary).get("energy", 0.0))
			if b0 < 0 or en > float((ll[b0] as Dictionary).energy):
				b1 = b0
				b0 = i
			elif b1 < 0 or en > float((ll[b1] as Dictionary).energy):
				b1 = i
	for i in _fallback.size():
		var l := _fallback[i]
		var pick := b0 if i == 0 else b1
		if use and pick >= 0:
			var e: Dictionary = ll[pick]
			l.global_position = e.pos
			l.light_color = e.color
			l.light_energy = float(e.energy)
			l.omni_range = float(e.range)
			if not l.visible:
				l.visible = true
		elif l.visible:
			l.visible = false


# --- the loading cover ------------------------------------------------------------------------------------------------

## Show every pool with each of its profiles' shapes once, the air in every mode, the body, the sky, the lens, the funnel, the wisps,
## a figure and the trickle at `at` so their shaders, particle processes and pipelines compile under the loading screen; warm(false)
## puts everything back.
func warm(on: bool, at := Vector3.ZERO) -> void:
	_warming = on
	if on:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			for id: String in PROFILES:
				if String((PROFILES[id] as Dictionary).pool) == p:
					_apply(pl, id)
					break
			g.global_position = at
			g.amount_ratio = 1.0
			g.emitting = true
		_sky.global_position = at
		_sky_mat.set_shader_parameter("cover", 0.5)
		_sky_mat.set_shader_parameter("aurora", 0.5)
		_sky_mat.set_shader_parameter("wall", 0.5)
		_sky.visible = true
		_air_mat.set_shader_parameter("dens", 0.5)
		_air_mat.set_shader_parameter("sheets", 0.5)
		_air_mat.set_shader_parameter("hden", 0.01)
		_air_mat.set_shader_parameter("hstreak", 0.5)
		_air_mat.set_shader_parameter("hlow", 0.5)
		_air.global_position = at
		_air.visible = true
		_fog_mat.set_shader_parameter("dens", 0.001)
		_fog_mat.set_shader_parameter("shapes", 0.5)
		_fog.global_position = at
		_fog.visible = true
		_post_mat.set_shader_parameter("frost", 0.5)
		_post_mat.set_shader_parameter("tint", Color(0.3, 0.2, 0.1, 0.1))
		_post_rect.visible = true
		_lens_mat.set_shader_parameter("lens", 0.5)
		_lens_rect.visible = true
		_key.visible = true
		_key.light_energy = 0.001
		_key.global_position = at
		for mi in _funnel:
			mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(0.05, 0.05, 0.05)), at)
			mi.visible = true
		_funnel_debris.global_position = at
		_funnel_debris.visible = true
		_funnel_debris.emitting = true
		for i in _wisps.multimesh.instance_count:
			_wisps.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			_wisps.multimesh.set_instance_custom_data(i, Color(0.01, 0.5, 0, 0))
		_wisps.visible = true
		if not _ghosts.is_empty():
			_ghosts[0].global_position = at
			_ghost_mats[0].set_shader_parameter("fade", 0.01)
			_ghosts[0].visible = true
		_trickle.global_position = at
		_trickle.emitting = true
		Vfx.burst(at - Vector3(0, 200, 0), QUAKE_DUST_COL, QUAKE_DUST)
		for l in _fallback:
			l.global_position = at
			l.light_energy = 0.001
			l.visible = true
	else:
		for p: String in POOLS:
			var pl: Dictionary = _pools[p]
			var g: GPUParticles3D = pl.node
			g.amount_ratio = 0.0
			g.emitting = false
			pl.cur = ""
			pl.ratio = 0.0
		_sky.visible = false
		_sky_cache.clear()
		_post_rect.visible = false
		_lens_rect.visible = false
		_post_cache.clear()
		_post_mat.set_shader_parameter("frost", 0.0)
		_post_mat.set_shader_parameter("tint", Color(0, 0, 0, 0))
		_lens_mat.set_shader_parameter("lens", 0.0)
		_sky_mat.set_shader_parameter("cover", 0.0)
		_sky_mat.set_shader_parameter("aurora", 0.0)
		_sky_mat.set_shader_parameter("wall", 0.0)
		_air.visible = false
		_air_cache.clear()
		_air_mat.set_shader_parameter("dens", 0.0)
		_air_mat.set_shader_parameter("sheets", 0.0)
		_air_mat.set_shader_parameter("hden", 0.0)
		_fog.visible = false
		_fog_cache.clear()
		_fog_mat.set_shader_parameter("dens", 0.0)
		_key.visible = false
		_key.light_energy = 0.0
		for mi in _funnel:
			mi.visible = false
		_funnel_debris.visible = false
		_funnel_debris.emitting = false
		_wisps.visible = false
		for mi in _ghosts:
			mi.visible = false
		_trickle.emitting = false
		for l in _fallback:
			l.visible = false
