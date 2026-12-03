extends Node3D
## The night air against the weather's published light (no world): on a clear night the contract's identity (WxState.LIGHT_CLEAR:
## multipliers of 1, nothing added) must leave the fog's albedo, emission and anisotropy and the moon's colour the night's own; a
## kind's values must act as the contract says (a multiplier, an addition).
##   godot --headless --path . res://zz/night_light_test.tscn      Ends: NIGHT LIGHT PASS / NIGHT LIGHT FAIL n
const WxState := preload("res://core/weather/wx_state.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var alb := Color(0.07, 0.075, 0.12)
	var emi := Color("#1E4AA0")
	env.volumetric_fog_albedo = alb
	env.volumetric_fog_emission = emi
	env.volumetric_fog_emission_energy = 0.07
	env.volumetric_fog_anisotropy = 0.62
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	WxState.light = WxState.LIGHT_CLEAR.duplicate(true)
	var air: Node = (load("res://core/world/night_air.gd") as GDScript).new()
	add_child(air)
	await _secs(2.6)
	ok(env.volumetric_fog_albedo.is_equal_approx(alb), "clear night: the fog's albedo is the night's own (%s)" % env.volumetric_fog_albedo)
	ok(env.volumetric_fog_emission.is_equal_approx(emi), "clear night: the fog's emission is the night's own (%s)" % env.volumetric_fog_emission)
	ok(absf(env.volumetric_fog_anisotropy - 0.62) < 0.01, "clear night: the fog's anisotropy is the night's own (%.2f)" % env.volumetric_fog_anisotropy)
	var t: Color = Reg.light_tint
	ok(absf(t.r - 1.0) + absf(t.g - 1.0) + absf(t.b - 1.0) < 0.02, "clear night: the moon keeps its colour (tint %s)" % t)
	ok(absf(float(air.get("cloud_speed")) - 1.5) < 0.05, "clear night: the clouds drift at the contract's 1.5 m/s (%.2f)" % float(air.get("cloud_speed")))
	# a kind: albedo halved in red, anisotropy + 0.1, 0.007 of light added in blue, the moon's colour x (1, 0.5, 0.5)
	WxState.light["fog_albedo"] = Color(0.5, 1.0, 1.0)
	WxState.light["fog_aniso"] = 0.1
	WxState.light["fog_emission"] = Color(0.0, 0.0, 0.007)
	WxState.light["key_color"] = Color(1.0, 0.5, 0.5)
	WxState.light_rev += 1
	await _secs(2.6)
	ok(absf(env.volumetric_fog_albedo.r - alb.r * 0.5) < 0.002 and absf(env.volumetric_fog_albedo.b - alb.b) < 0.002, "a kind's albedo multiplies the night's (%s)" % env.volumetric_fog_albedo)
	ok(absf(env.volumetric_fog_anisotropy - 0.72) < 0.01, "a kind's anisotropy is added (%.2f)" % env.volumetric_fog_anisotropy)
	ok(absf(env.volumetric_fog_emission.b - (emi.b + 0.007 / 0.07)) < 0.01 and absf(env.volumetric_fog_emission.r - emi.r) < 0.01, "a kind's emission is added as light (%s)" % env.volumetric_fog_emission)
	t = Reg.light_tint
	ok(absf(t.r - 1.0) < 0.02 and absf(t.g - 0.5) < 0.02, "a kind's key colour multiplies the moon's (tint %s)" % t)
	# under a fog bank the medium is this side's own for that kind (weather_light.gd), tinted by what is published
	WxState.light = WxState.LIGHT_CLEAR.duplicate(true)
	WxState.w = {"fog_bank": 1.0}
	WxState.light_rev += 1
	await _secs(2.6)
	# (W81) in the night's moon-white: WxState.moon_white of the kind's own medium
	var fb: Color = WxState.moon_white((load("res://core/world/weather_light.gd") as GDScript).get_script_constant_map()["KINDS"]["fog_bank"]["fog_albedo"])
	ok(absf(env.volumetric_fog_albedo.r - fb.r) < 0.01 and absf(env.volumetric_fog_albedo.b - fb.b) < 0.01, "a fog bank's air is the pale medium of its kind (%s, want %s)" % [env.volumetric_fog_albedo, fb])
	WxState.w = {}
	# and back: the clear night's own again
	WxState.light = WxState.LIGHT_CLEAR.duplicate(true)
	WxState.light_rev += 1
	await _secs(2.6)
	ok(env.volumetric_fog_albedo.is_equal_approx(alb) and env.volumetric_fog_emission.is_equal_approx(emi), "the weather gone: albedo and emission handed back (%s, %s)" % [env.volumetric_fog_albedo, env.volumetric_fog_emission])
	# another system's emission on a clear night is left alone (the boss arenas' air: arena_light.gd)
	env.volumetric_fog_emission = Color(0.5, 0.1, 0.1)
	await _secs(0.4)
	ok(env.volumetric_fog_emission.is_equal_approx(Color(0.5, 0.1, 0.1)), "clear night: an arena's emission is not undone (%s)" % env.volumetric_fog_emission)
	Reg.light_tint = Color.WHITE
	Reg.light_key = 1.0
	Reg.shaft_mul = 1.0
	print("NIGHT LIGHT %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _secs(s: float) -> void:
	var n := int(s * 60.0)
	for i in n:
		await get_tree().process_frame
