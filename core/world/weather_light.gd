extends RefCounted
## WHAT EACH WEATHER DOES TO THE LIGHT: the medium under the published light (docs/world_aaa/weather_lighting.md). WxState.light
## is the contract and is there from the first frame; NightAir reads it for the key, the ambient, the sky's light, the shafts, the
## exposure and the fires, and reads THIS table only for the fog's own medium (its albedo and anisotropy by the kinds' weights at
## the camera), which the published albedo then multiplies (night_air.gd _read_light). Static; load by path.
## (30 Nov: the header said this table ran only until WxState.light landed; it runs every frame, for the medium.)
##
## Fields per kind (any left out is the clear night's identity): key_mul, key_color (the moon's colour), ambient_mul, ambient_tint,
## sky_emission / sky_tint / sky_dir (a light the sky itself casts, from that direction), fog_density_add, fog_albedo, fog_emission,
## fog_aniso, shaft_mul, exposure_bias (stops), fire_mul, lamp_flicker, cloud_cover, cloud_speed (x a clear night's drift).
## Blending: strengths multiply (each lerped from 1 by its weight), additions add, colours lerp by weight, cover takes the most.

const RIFT := Vector3(0.25, 0.1, -1.0)     ## the Rift and the Foundry lie north: a fire sky burns low on that horizon

const KINDS := {
	"thunderstorm": {"key_mul": 0.15, "cloud_cover": 0.88, "cloud_speed": 3.5, "fog_density_add": 0.006, "shaft_mul": 0.45,
		"ambient_mul": 0.8, "fire_mul": 0.85, "lamp_flicker": 1.35, "ambient_tint": Color(0.86, 0.92, 1.08)},
	"torrential_rain": {"key_mul": 0.25, "cloud_cover": 0.95, "cloud_speed": 2.5, "fog_density_add": 0.012, "shaft_mul": 0.15,
		"fog_albedo": Color(0.13, 0.14, 0.17), "fire_mul": 0.9, "lamp_flicker": 0.7, "ambient_mul": 1.15},
	"monsoon": {"key_mul": 0.05, "cloud_cover": 0.97, "cloud_speed": 3.0, "fog_density_add": 0.014, "shaft_mul": 0.1,
		"fog_albedo": Color(0.13, 0.15, 0.17), "fire_mul": 0.7, "lamp_flicker": 0.7, "ambient_mul": 0.85},
	"gale": {"key_mul": 0.9, "cloud_cover": 0.45, "cloud_speed": 7.0, "shaft_mul": 1.15, "fire_mul": 1.15, "lamp_flicker": 1.9},
	"tornado": {"key_mul": 0.1, "cloud_cover": 0.9, "cloud_speed": 6.0, "fog_density_add": 0.008, "fog_albedo": Color(0.1, 0.11, 0.15),
		"ambient_tint": Color(0.86, 0.92, 1.08), "lamp_flicker": 1.8},
	"hailstorm": {"key_mul": 0.2, "cloud_cover": 0.85, "cloud_speed": 3.0, "fog_density_add": 0.004, "ambient_mul": 0.8,
		"ambient_tint": Color(0.9, 0.95, 1.08)},
	"freezing_sleet": {"key_mul": 0.5, "cloud_cover": 0.7, "cloud_speed": 2.0, "ambient_tint": Color(0.84, 0.93, 1.1), "fire_mul": 0.85},
	"blizzard": {"key_mul": 0.35, "cloud_cover": 0.8, "cloud_speed": 4.0, "ambient_mul": 2.2, "fog_density_add": 0.03,
		"fog_albedo": Color(0.48, 0.5, 0.55), "fog_aniso": 0.3, "shaft_mul": 0.3, "exposure_bias": 0.15, "fire_mul": 0.9},
	"fog_bank": {"key_mul": 0.75, "cloud_cover": 0.3, "fog_density_add": 0.028, "fog_albedo": Color(0.3, 0.32, 0.38), "shaft_mul": 2.0},
	"dust_storm": {"key_mul": 0.35, "key_color": Color(0.95, 0.62, 0.36), "cloud_cover": 0.6, "cloud_speed": 5.0,
		"ambient_tint": Color(1.18, 0.96, 0.7), "fog_density_add": 0.02, "fog_albedo": Color(0.3, 0.2, 0.1), "fire_mul": 0.9},
	"ash_storm": {"key_mul": 0.3, "cloud_cover": 0.75, "cloud_speed": 2.5, "ambient_tint": Color(1.05, 0.9, 0.84),
		"fog_density_add": 0.015, "fog_albedo": Color(0.09, 0.075, 0.065), "sky_emission": 0.12, "sky_tint": Color(1.0, 0.32, 0.1),
		"sky_dir": Vector3(0.25, -0.15, -1.0)},
	"fire_sky": {"key_mul": 0.6, "sky_emission": 0.35, "sky_tint": Color(1.0, 0.36, 0.12), "sky_dir": RIFT,
		"ambient_tint": Color(1.2, 0.86, 0.74), "fire_mul": 1.2, "fog_emission": Color(0.32, 0.08, 0.03)},
	"ember_hail": {"key_mul": 0.5, "cloud_cover": 0.6, "sky_emission": 0.12, "sky_tint": Color(1.0, 0.45, 0.15), "sky_dir": RIFT,
		"ambient_tint": Color(1.1, 0.92, 0.84)},
	"dry_lightning": {"cloud_cover": 0.3, "cloud_speed": 2.0},
	"tremors": {"lamp_flicker": 1.7},
	"locust_swarm": {"key_mul": 0.85, "cloud_cover": 0.6, "cloud_speed": 9.0},
	"blood_moon": {"key_mul": 1.3, "key_color": Color(1.0, 0.26, 0.2), "shaft_mul": 1.35, "ambient_tint": Color(1.12, 0.84, 0.86),
		"fog_albedo": Color(0.14, 0.06, 0.06)},
	"aurora_storm": {"sky_emission": 0.2, "sky_tint": Color(0.3, 1.0, 0.62), "sky_dir": Vector3(0.0, 1.0, -0.3),
		"ambient_tint": Color(0.86, 1.1, 1.02)},
	"void_storm": {"key_color": Color(0.72, 0.42, 1.0), "ambient_tint": Color(1.0, 0.8, 1.2), "exposure_bias": -0.2,
		"fog_emission": Color(0.12, 0.04, 0.22)},
	"starfall": {"sky_emission": 0.05, "sky_tint": Color(0.75, 0.85, 1.0), "sky_dir": Vector3(0.0, 1.0, 0.0)},
	"ghost_mist": {"fog_density_add": 0.02, "fog_albedo": Color(0.42, 0.44, 0.56), "fog_emission": Color(0.022, 0.024, 0.048),
		"lamp_flicker": 0.6, "fire_mul": 0.8, "shaft_mul": 1.4},
	"wisp_swarm": {"fog_emission": Color(0.04, 0.1, 0.06)},
	"eclipse_storm": {"key_mul": 0.08, "cloud_cover": 0.5, "cloud_speed": 2.0, "ambient_mul": 0.6, "exposure_bias": -0.3},
}

const MULS := ["key_mul", "ambient_mul", "shaft_mul", "fire_mul", "lamp_flicker", "cloud_speed"]
const ADDS := ["sky_emission", "fog_density_add", "exposure_bias"]


## Fill `out` (kept by the caller and reused: every key is written every call, so nothing is allocated after the first) from the kinds'
## weights `w` (kind -> 0..1). `moon` is the moon's own colour, `aniso` the night's fog anisotropy, `clear_cover` a clear night's cover.
static func derive(w: Dictionary, out: Dictionary, moon: Color, aniso: float, clear_cover: float) -> void:
	for f: String in MULS:
		out[f] = 1.0
	for f: String in ADDS:
		out[f] = 0.0
	var key_col := moon
	var amb := Color.WHITE
	var sky_col := Color.BLACK
	var sky_dir := Vector3.ZERO
	var alb := Color.BLACK
	var alb_w := 0.0
	var emi := Color.BLACK
	var emi_w := 0.0
	var an := aniso
	var cover := clear_cover
	for kind: Variant in w:
		var row: Variant = KINDS.get(kind)
		if row == null:
			continue
		var r := row as Dictionary
		var k := clampf(float(w[kind]), 0.0, 1.0)
		if k <= 0.0:
			continue                              # (30 Nov: a kind at weight 0 changes nothing; most are, every frame)
		for f: String in MULS:
			if r.has(f):
				out[f] = float(out[f]) * lerpf(1.0, float(r[f]), k)
		for f: String in ADDS:
			if r.has(f):
				out[f] = float(out[f]) + float(r[f]) * k
		if r.has("key_color"):
			key_col = key_col.lerp(r["key_color"], k)
		if r.has("ambient_tint"):
			amb = amb.lerp(r["ambient_tint"], k)
		if r.has("sky_emission"):
			var se := float(r["sky_emission"]) * k
			sky_col += (r.get("sky_tint", Color.WHITE) as Color) * se
			sky_dir += (r.get("sky_dir", Vector3.UP) as Vector3).normalized() * se
		if r.has("fog_albedo"):
			alb = alb.lerp(r["fog_albedo"], k / maxf(alb_w + k, 0.001))
			alb_w = maxf(alb_w, k)
		if r.has("fog_emission"):
			emi = emi.lerp(r["fog_emission"], k / maxf(emi_w + k, 0.001))
			emi_w = maxf(emi_w, k)
		if r.has("fog_aniso"):
			an = lerpf(an, float(r["fog_aniso"]), k)
		if r.has("cloud_cover"):
			cover = maxf(cover, lerpf(clear_cover, float(r["cloud_cover"]), k))
	var se_all := float(out["sky_emission"])
	out["key_color"] = key_col
	out["ambient_tint"] = amb
	out["sky_tint"] = sky_col / se_all if se_all > 0.0001 else Color.WHITE
	out["sky_dir"] = sky_dir.normalized() if sky_dir.length() > 0.0001 else Vector3.UP
	out["fog_albedo"] = alb
	out["fog_albedo_w"] = alb_w
	out["fog_emission"] = emi
	out["fog_emission_w"] = emi_w
	out["fog_aniso"] = an
	out["cloud_cover"] = cover
