extends RefCounted
## THE FOG'S OWN MEDIUM UNDER EACH WEATHER: its albedo and anisotropy, by the kinds' weights at the camera. NightAir multiplies the
## published albedo (WxState.light, whose tints stay near 1) into it every frame (night_air.gd _read_light): on the night's near-black
## air alone a fog bank was only a darker night. Everything else a weather does to the light is WxState.light's
## (weather_kinds.gd `light`, blended by wx_light.gd; docs/world_aaa/weather_lighting.md): tune it there. Static; load by path.

const KINDS := {
	"torrential_rain": {"fog_albedo": Color(0.13, 0.14, 0.17)},
	"monsoon": {"fog_albedo": Color(0.13, 0.15, 0.17)},
	"tornado": {"fog_albedo": Color(0.1, 0.11, 0.15)},
	"blizzard": {"fog_albedo": Color(0.48, 0.5, 0.55), "fog_aniso": 0.3},
	"fog_bank": {"fog_albedo": Color(0.3, 0.32, 0.38)},
	"dust_storm": {"fog_albedo": Color(0.3, 0.2, 0.1)},
	"ash_storm": {"fog_albedo": Color(0.09, 0.075, 0.065)},
	"blood_moon": {"fog_albedo": Color(0.14, 0.06, 0.06)},
	"ghost_mist": {"fog_albedo": Color(0.42, 0.44, 0.56)},
}


## Fill `out` (the caller's, kept and reused) from the kinds' weights `w` (kind -> 0..1): fog_albedo, how far it stands in for the
## night's own (fog_albedo_w), and fog_aniso from the night's `aniso`.
static func medium(w: Dictionary, out: Dictionary, aniso: float) -> void:
	var alb := Color.BLACK
	var alb_w := 0.0
	var an := aniso
	for kind: Variant in w:
		var r: Dictionary = KINDS.get(kind, {})
		var k := clampf(float(w[kind]), 0.0, 1.0)
		if r.has("fog_albedo"):
			alb = alb.lerp(r["fog_albedo"], k / maxf(alb_w + k, 0.001))
			alb_w = maxf(alb_w, k)
		if r.has("fog_aniso"):
			an = lerpf(an, float(r["fog_aniso"]), k)
	out["fog_albedo"] = alb
	out["fog_albedo_w"] = alb_w
	out["fog_aniso"] = an


## The old call (night_air.gd), until it asks for the medium.
static func derive(w: Dictionary, out: Dictionary, _moon: Color, aniso: float, _clear_cover: float) -> void:
	medium(w, out, aniso)
