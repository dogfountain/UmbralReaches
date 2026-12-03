extends RefCounted
## THE WEATHER RENDERER'S TABLES (weather_fx.gd reads them; split out to keep the renderer under the size rule): the near particles'
## profiles, the air's profiles, which kind asks for which, the haze and the body of air per kind. Static data; load by path.

## NEAR PARTICLES. pool, col (a = opacity), size (scale range), vel, dir, grav, turb, windk (x the wind's m/s), life, yoff (emitter height
## over the eye), fwd (ahead of it), box (emission half-extents), spread; the shape (weather_mote.gdshaderinc): len (m, the motion trail),
## width (half, m), shape (0 streak, 1 speck, 2 leaf, 3 insect), spin, self (the air's light shown by itself) / heat (additive).
const PROFILES := {
	"rain": {"pool": "streak", "col": Color(0.72, 0.8, 0.92, 0.55), "size": Vector2(0.85, 1.15), "vel": Vector2(9.0, 11.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -4, 0), "turb": 0.0, "windk": 0.35, "life": 1.7, "yoff": 9.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 2.0,
		"len": 0.45, "width": 0.0013, "shape": 0.0, "self": 1.2},
	"downpour": {"pool": "streak", "col": Color(0.78, 0.86, 0.98, 0.85), "size": Vector2(0.9, 1.25), "vel": Vector2(11.0, 13.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -6, 0), "turb": 0.0, "windk": 0.45, "life": 1.45, "yoff": 10.0, "fwd": 5.0, "box": Vector3(14, 0.5, 14), "spread": 2.0,
		"len": 0.62, "width": 0.0026, "shape": 0.0, "self": 2.2},
	"sleet": {"pool": "streak", "col": Color(0.86, 0.93, 1.0, 0.7), "size": Vector2(0.8, 1.2), "vel": Vector2(7.0, 9.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -3, 0), "turb": 0.5, "windk": 0.6, "life": 1.9, "yoff": 9.0, "fwd": 5.0, "box": Vector3(13, 0.5, 13), "spread": 4.0,
		"len": 0.26, "width": 0.0028, "shape": 0.0, "self": 1.8},
	"snow": {"pool": "flake", "col": Color(0.95, 0.97, 1.0, 0.92), "size": Vector2(0.6, 1.4), "vel": Vector2(1.0, 2.2), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.3, 0), "turb": 1.4, "windk": 1.1, "life": 5.0, "yoff": 5.0, "fwd": 3.0, "box": Vector3(12, 5, 12), "spread": 20.0,
		"len": 0.03, "width": 0.006, "shape": 1.0, "self": 2.0},
	"ash": {"pool": "flake", "col": Color(0.6, 0.59, 0.6, 0.95), "size": Vector2(0.8, 2.0), "vel": Vector2(0.6, 1.5), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.15, 0), "turb": 1.2, "windk": 0.8, "life": 6.0, "yoff": 5.0, "fwd": 3.0, "box": Vector3(12, 5, 12), "spread": 25.0,
		"len": 0.02, "width": 0.006, "shape": 1.0, "self": 2.2},
	"dust": {"pool": "flake", "col": Color(0.62, 0.5, 0.35, 0.6), "size": Vector2(0.6, 1.4), "vel": Vector2(2.0, 4.0), "dir": Vector3(0, 0.05, 0), "grav": Vector3(0, -0.2, 0), "turb": 1.2, "windk": 0.85, "life": 3.0, "yoff": 1.0, "fwd": 2.0, "box": Vector3(12, 1.6, 12), "spread": 20.0,
		"len": 0.16, "width": 0.0018, "shape": 1.0, "self": 1.4},
	# a calm night under trees (28 Nov, Luke: "fix all": leaves only drifted in gales and tornadoes). Its own pool so a storm's
	# flakes never take its place; weather_fx.gd sets its density from WxState.forest, not from a weather kind.
	"leaf_fall": {"pool": "leaf", "col": Color(0.46, 0.33, 0.17, 1.0), "size": Vector2(0.7, 1.4), "vel": Vector2(0.35, 0.8), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.25, 0), "turb": 0.9, "windk": 0.55, "life": 10.0, "yoff": 5.5, "fwd": 3.0, "box": Vector3(11, 2.5, 11), "spread": 35.0,
		"len": 0.0, "width": 0.045, "shape": 2.0, "spin": 3.2, "self": 0.35, "near": 1.2},
	"debris": {"pool": "flake", "col": Color(0.5, 0.4, 0.22, 1.0), "size": Vector2(0.7, 1.5), "vel": Vector2(3.0, 7.0), "dir": Vector3(0, 0.2, 0), "grav": Vector3(0, -0.8, 0), "turb": 2.0, "windk": 0.75, "life": 4.0, "yoff": 2.5, "fwd": 2.0, "box": Vector3(14, 3, 14), "spread": 30.0,
		"len": 0.0, "width": 0.05, "shape": 2.0, "spin": 7.0, "self": 1.5, "near": 6.0},
	"rock_dust": {"pool": "flake", "col": Color(0.52, 0.44, 0.35, 0.5), "size": Vector2(0.6, 1.3), "vel": Vector2(0.3, 1.0), "dir": Vector3(0, -1, 0), "grav": Vector3(0, -0.6, 0), "turb": 0.6, "windk": 0.3, "life": 5.0, "yoff": 4.0, "fwd": 2.0, "box": Vector3(11, 4, 11), "spread": 40.0,
		"len": 0.05, "width": 0.0018, "shape": 1.0, "self": 1.2},
	"locust": {"pool": "flake", "col": Color(0.1, 0.08, 0.05, 1.0), "size": Vector2(1.5, 2.2), "vel": Vector2(3.0, 6.0), "dir": Vector3(0, 0.2, 0), "grav": Vector3(0, 0, 0), "turb": 3.5, "windk": 0.3, "life": 3.0, "yoff": 1.6, "fwd": 2.0, "box": Vector3(10, 2.5, 10), "spread": 180.0,
		"len": 0.0, "width": 0.03, "shape": 3.0, "self": 0.5, "near": 2.0},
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
const POOLS := ["streak", "flake", "glow", "chunk", "leaf"]   ## (leaf: the calm night's own leaf fall under trees, weather_fx.gd _targets)

## THE AIR's profiles (weather_air.gdshader). mode 0 streak, 1 flake, 2 glow, 3 insect; pcol (a = opacity), fall (m/s, minus rises), slen
## (trail, m; flakes add their speed's blur), rad (half-width m), cw0 (cell, rad), ch (cell height m, a power of two), wob, windk (x WIND_MS),
## scol (the far curtains' colour, a = opacity), glow (mode 2's heat), clump.
const AIR := {
	"rain": {"mode": 0, "pcol": Color(0.7, 0.74, 0.8, 0.5), "fall": 9.0, "slen": 0.4, "rad": 0.0035, "cw0": 0.011, "ch": 1.0, "windk": 0.35, "scol": Color(0.42, 0.48, 0.6, 0.34)},
	"downpour": {"mode": 0, "pcol": Color(0.78, 0.84, 0.92, 0.9), "fall": 11.0, "slen": 0.6, "rad": 0.005, "cw0": 0.01, "ch": 1.0, "windk": 0.45, "scol": Color(0.55, 0.62, 0.75, 0.85)},
	"sleet": {"mode": 1, "pcol": Color(0.86, 0.93, 1.0, 0.7), "fall": 7.0, "slen": 0.12, "rad": 0.004, "cw0": 0.011, "ch": 0.5, "windk": 0.6, "scol": Color(0.6, 0.68, 0.8, 0.38)},
	"hail": {"mode": 1, "pcol": Color(0.92, 0.96, 1.0, 0.6), "fall": 17.0, "slen": 0.08, "rad": 0.005, "cw0": 0.02, "ch": 1.0, "windk": 0.35, "scol": Color(0.6, 0.7, 0.72, 0.4)},
	"snow": {"mode": 1, "pcol": Color(0.93, 0.96, 1.0, 0.9), "fall": 1.4, "slen": 0.02, "rad": 0.006, "cw0": 0.016, "ch": 0.25, "wob": 0.03, "windk": 1.0, "scol": Color(0.72, 0.78, 0.88, 0.5)},
	"ash": {"mode": 1, "pcol": Color(0.78, 0.77, 0.78, 0.95), "fall": 0.9, "slen": 0.02, "rad": 0.03, "cw0": 0.0085, "blur": 0.4, "ch": 0.25, "wob": 0.05, "windk": 0.8, "scol": Color(0.4, 0.33, 0.27, 0.5)},
	"dust": {"mode": 1, "pcol": Color(0.78, 0.6, 0.38, 0.85), "fall": 1.0, "slen": 0.05, "rad": 0.004, "cw0": 0.008, "ch": 0.25, "windk": 0.85, "scol": Color(0.55, 0.42, 0.28, 0.55)},
	"rock_dust": {"mode": 1, "pcol": Color(0.62, 0.54, 0.44, 0.6), "fall": 0.7, "slen": 0.015, "blur": 0.3, "rad": 0.0035, "cw0": 0.011, "ch": 0.25, "windk": 0.3, "scol": Color(0.55, 0.45, 0.35, 0.55)},
	"ember": {"mode": 2, "pcol": Color(1.0, 0.42, 0.12, 1.0), "glow": 4.0, "fall": -1.6, "slen": 0.07, "rad": 0.0015, "cw0": 0.045, "ch": 0.5, "wob": 0.04, "windk": 0.4, "scol": Color(0.9, 0.3, 0.08, 0.06)},
	"cinder": {"mode": 2, "pcol": Color(1.0, 0.45, 0.14, 1.0), "glow": 4.5, "fall": 13.0, "slen": 0.3, "rad": 0.0022, "cw0": 0.035, "ch": 1.0, "windk": 0.35, "scol": Color(0.8, 0.3, 0.1, 0.12)},
	"locust": {"mode": 3, "pcol": Color(0.14, 0.11, 0.07, 1.0), "fall": 0.4, "slen": 0.0, "blur": 0.2, "rad": 0.045, "cw0": 0.011, "ch": 0.5, "wob": 0.12, "windk": 0.2, "clump": 0.8, "scol": Color(0.12, 0.11, 0.075, 0.6)},
	"leaves": {"mode": 1, "pcol": Color(0.52, 0.4, 0.22, 1.0), "fall": 1.2, "slen": 0.0, "blur": 0.1, "rad": 0.026, "cw0": 0.04, "ch": 0.5, "wob": 0.12, "windk": 1.0, "scol": Color(0.36, 0.3, 0.22, 0.4)},
	"void_ash": {"mode": 1, "pcol": Color(0.08, 0.04, 0.1, 0.85), "fall": -0.7, "slen": 0.02, "rad": 0.0045, "cw0": 0.02, "ch": 0.25, "wob": 0.05, "windk": 0.2, "scol": Color(0.12, 0.05, 0.18, 0.35)},
}
## kind -> [air profile, density, sheets]
const KIND_AIR := {
	"thunderstorm": ["rain", 0.9, 0.85], "torrential_rain": ["downpour", 1.0, 1.0], "monsoon": ["downpour", 1.0, 1.0],
	"gale": ["leaves", 1.0, 0.8], "ash_storm": ["ash", 1.0, 0.9], "fire_sky": ["ember", 0.32, 0.0], "ember_hail": ["cinder", 0.45, 0.5],
	"blizzard": ["snow", 1.0, 1.0], "freezing_sleet": ["sleet", 0.9, 0.7], "hailstorm": ["hail", 0.75, 0.7], "dust_storm": ["dust", 1.0, 1.0],
	"void_storm": ["void_ash", 0.6, 0.4], "tornado": ["leaves", 0.8, 1.0], "dry_lightning": ["dust", 0.035, 0.15], "eclipse_storm": ["rain", 0.3, 0.35],
	"tremors": ["rock_dust", 1.0, 0.8], "locust_swarm": ["locust", 1.0, 1.0],
}
## kind -> the haze in the air: col, d (extinction per m), low (hugs the ground), streak (wind-blown rolls), max (opacity cap)
const KIND_HAZE := {
	"thunderstorm": {"col": Color(0.19, 0.2, 0.24), "d": 0.006, "low": 0.2, "streak": 0.35, "max": 0.6},
	"torrential_rain": {"col": Color(0.32, 0.35, 0.41), "d": 0.013, "low": 0.25, "streak": 0.45, "max": 0.75},
	"monsoon": {"col": Color(0.34, 0.38, 0.44), "d": 0.017, "low": 0.25, "streak": 0.45, "max": 0.78},
	"gale": {"col": Color(0.42, 0.44, 0.52), "d": 0.02, "low": 0.8, "streak": 1.0, "max": 0.6},
	"ash_storm": {"col": Color(0.5, 0.4, 0.32), "d": 0.022, "low": 0.0, "streak": 0.8, "max": 0.82},
	"fire_sky": {"col": Color(0.55, 0.2, 0.07), "d": 0.003, "low": 0.0, "streak": 0.3, "max": 0.4},
	"ember_hail": {"col": Color(0.38, 0.17, 0.08), "d": 0.008, "low": 0.0, "streak": 0.5, "max": 0.6},
	"blizzard": {"col": Color(0.66, 0.69, 0.74), "d": 0.022, "low": 0.0, "streak": 1.0, "max": 0.8},
	"freezing_sleet": {"col": Color(0.38, 0.46, 0.56), "d": 0.01, "low": 0.2, "streak": 0.5, "max": 0.6},
	"hailstorm": {"col": Color(0.28, 0.38, 0.38), "d": 0.008, "low": 0.2, "streak": 0.4, "max": 0.6},
	"fog_bank": {"col": Color(0.76, 0.79, 0.85), "d": 0.024, "low": 0.85, "streak": 0.6, "max": 0.92},
	"dust_storm": {"col": Color(0.72, 0.52, 0.3), "d": 0.026, "low": 0.3, "streak": 1.0, "max": 0.9},
	"blood_moon": {"col": Color(0.42, 0.05, 0.04), "d": 0.006, "low": 0.7, "streak": 0.3, "max": 0.45},
	"void_storm": {"col": Color(0.2, 0.06, 0.3), "d": 0.006, "low": 0.3, "streak": 0.6, "max": 0.5},
	"ghost_mist": {"col": Color(0.55, 0.61, 0.63), "d": 0.024, "low": 0.9, "streak": 0.6, "max": 0.9},
	"wisp_swarm": {"col": Color(0.24, 0.32, 0.29), "d": 0.01, "low": 0.95, "streak": 0.4, "max": 0.6},
	"tornado": {"col": Color(0.22, 0.24, 0.31), "d": 0.01, "low": 0.4, "streak": 1.0, "max": 0.7},
	"dry_lightning": {"col": Color(0.22, 0.23, 0.33), "d": 0.003, "low": 0.5, "streak": 0.6, "max": 0.4},
	"eclipse_storm": {"col": Color(0.18, 0.12, 0.24), "d": 0.008, "low": 0.3, "streak": 0.4, "max": 0.62},
	"tremors": {"col": Color(0.58, 0.48, 0.38), "d": 0.022, "low": 0.8, "streak": 0.6, "max": 0.75},
	"locust_swarm": {"col": Color(0.36, 0.33, 0.22), "d": 0.004, "low": 0.5, "streak": 0.6, "max": 0.5},
}
## kind -> the body of air (the FogVolume): d (density added), alb, emit, top (m it thins over), lumpy, scale (1/m), shapes
const KIND_FOG := {
	"fog_bank": {"d": 0.065, "alb": Color(0.8, 0.84, 0.9), "emit": Color(0.12, 0.13, 0.155), "top": 7.0, "lumpy": 0.75, "scale": 0.035},
	"ghost_mist": {"d": 0.075, "alb": Color(0.8, 0.83, 0.98), "emit": Color(0.026, 0.028, 0.055), "top": 5.0, "lumpy": 0.7, "scale": 0.05, "shapes": 1.0},
	"blizzard": {"d": 0.06, "alb": Color(0.9, 0.93, 1.0), "emit": Color(0.09, 0.1, 0.12), "top": 30.0, "lumpy": 0.5, "scale": 0.04},
	"dust_storm": {"d": 0.055, "alb": Color(0.78, 0.56, 0.34), "emit": Color(0.07, 0.045, 0.022), "top": 22.0, "lumpy": 0.7, "scale": 0.03},
	"ash_storm": {"d": 0.012, "alb": Color(0.6, 0.5, 0.42), "emit": Color(0.05, 0.022, 0.008), "top": 25.0, "lumpy": 0.6, "scale": 0.03},
	"torrential_rain": {"d": 0.022, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.008, 0.01, 0.014), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"monsoon": {"d": 0.026, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.008, 0.01, 0.014), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"thunderstorm": {"d": 0.014, "alb": Color(0.6, 0.65, 0.75), "emit": Color(0.006, 0.008, 0.012), "top": 4.0, "lumpy": 0.5, "scale": 0.06},
	"tornado": {"d": 0.025, "alb": Color(0.5, 0.54, 0.66), "emit": Color(0.008, 0.008, 0.009), "top": 15.0, "lumpy": 0.8, "scale": 0.04},
	"tremors": {"d": 0.035, "alb": Color(0.66, 0.56, 0.45), "emit": Color(0.045, 0.035, 0.024), "top": 4.0, "lumpy": 0.7, "scale": 0.06},
	"wisp_swarm": {"d": 0.05, "alb": Color(0.62, 0.74, 0.7), "emit": Color(0.035, 0.05, 0.045), "top": 2.5, "lumpy": 0.8, "scale": 0.06},
	"freezing_sleet": {"d": 0.016, "alb": Color(0.7, 0.78, 0.88), "emit": Color(0.008, 0.01, 0.014), "top": 6.0, "lumpy": 0.5, "scale": 0.05},
}
