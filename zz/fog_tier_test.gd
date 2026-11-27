extends Node
## The fog's tier rows against the weather's offsets (no world): a preset changed while the weather or a room holds an offset on
## the Environment must leave exactly the night's own value once the offset is taken off again.
##   godot --headless --path . res://zz/fog_tier_test.tscn      Ends: FOG TIER PASS / FOG TIER FAIL n

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var keep := Settings.quality_preset
	var env := Environment.new()
	Settings.quality_preset = 0
	env.volumetric_fog_density = Atmosphere.VOL_DENSITY
	env.set_meta(&"fog_k", 1.0)
	env.fog_height_density = Atmosphere.HAZE_DENSITY * LightingQuality.ground_mist()
	env.set_meta(&"mist_k", LightingQuality.ground_mist())
	Atmosphere._fog_grid(env)
	ok(is_equal_approx(env.volumetric_fog_density, Atmosphere.VOL_DENSITY), "Low: the fog is the authored density (%f)" % env.volumetric_fog_density)
	# the weather's mist puts an offset on, the preset goes to High, the mist clears
	var mist := 0.02
	env.volumetric_fog_density += mist
	env.fog_height_density -= 0.01
	Settings.quality_preset = 2
	Atmosphere._fog_grid(env)
	env.volumetric_fog_density -= mist
	env.fog_height_density += 0.01
	var want := Atmosphere.VOL_DENSITY * LightingQuality.fog_density_k()
	ok(absf(env.volumetric_fog_density - want) < 0.000001, "High after the mist: the fog is the tier's own (%f, want %f)" % [env.volumetric_fog_density, want])
	var want_m := Atmosphere.HAZE_DENSITY * LightingQuality.ground_mist()
	ok(absf(env.fog_height_density - want_m) < 0.000001, "High: the ground mist follows the preset (%f, want %f)" % [env.fog_height_density, want_m])
	Settings.quality_preset = 1
	Atmosphere._fog_grid(env)
	ok(absf(env.volumetric_fog_density - Atmosphere.VOL_DENSITY * LightingQuality.fog_density_k()) < 0.000001, "Medium: and back down")
	Settings.quality_preset = keep
	print("FOG TIER %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)
