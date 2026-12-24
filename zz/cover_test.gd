extends Node
## The weather's cover, world-free (docs/world_aaa/weather_world.md):
##   godot --headless --path . res://zz/cover_test.tscn
## Checks: every one of the 23 kinds leaves something on the world (weather_kinds.gd COVER) in a known channel; the channel vectors
## pack as surface_cover.gdshaderinc reads them (hue unscaled); the master material copies a StandardMaterial3D's terms, keeps one
## material per source (and a person's apart), and leaves transparent and unshaded ones and beds of coals alone; what burns is lifted
## over the storm's haze; the prints know the cover's grounds;
## the footing resets. Ends COVER PASS / COVER FAIL n.
const Kinds := preload("res://core/weather/weather_kinds.gd")
const CoverSim := preload("res://core/weather/cover_sim.gd")
const CoverMats := preload("res://core/weather/cover_materials.gd")
const Prints := preload("res://core/world/reactive/footprints.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const CHANNELS := ["snow", "water", "ash", "ice", "char", "heat", "dust", "litter", "blood", "void", "glow", "strip", "hue", "cracks", "drain", "flat", "spread", "core", "spots"]

var fails := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		print("COVER ok  ", msg)
	else:
		fails += 1
		print("COVER FAIL ", msg)


func _ready() -> void:
	for id: String in Kinds.IDS:
		var c: Dictionary = Kinds.COVER.get(id, {})
		var any := false
		for k: String in c:
			check(k in CHANNELS, "%s: channel %s is known" % [id, k])
			if k != "hue" and k != "spread" and k != "spots" and k != "core":
				any = any or float(c[k]) > 0.0
		check(any or c.has("core") or c.has("spots"), "%s leaves something" % id)
	check(Kinds.COVER.size() == Kinds.IDS.size(), "a COVER row for each of the %d kinds" % Kinds.IDS.size())
	var v: Array = CoverSim._vecs({"snow": 1.0, "water": 0.5, "char": 0.3, "glow": 0.7, "hue": 0.7, "flat": 1.0}, 0.5)
	check(v[0] == Vector4(0.5, 0.25, 0.0, 0.0), "tile 0 is snow, water, ash, ice")
	check(v[1] == Vector4(0.15, 0.0, 0.0, 0.0), "tile 1 is char, heat, dust, litter")
	check(is_equal_approx((v[2] as Vector4).z, 0.35), "tile 2 b is glow")
	check(is_equal_approx((v[3] as Vector4).x, 0.7) and is_equal_approx((v[3] as Vector4).w, 0.5), "tile 3: hue unscaled, flat scaled")
	# the master material
	var tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.4, 0.5)
	m.albedo_texture = tex
	m.roughness = 0.7
	m.metallic = 0.2
	m.normal_enabled = true
	m.normal_texture = tex
	var sm := CoverMats.to_cover(m)
	check(sm != null and sm.shader != null, "a plain StandardMaterial3D becomes the master material")
	if sm != null:
		check(sm.get_shader_parameter("albedo") == Color(0.3, 0.4, 0.5) and sm.get_shader_parameter("texture_albedo") == tex, "albedo copied")
		check(is_equal_approx(float(sm.get_shader_parameter("roughness")), 0.7) and bool(sm.get_shader_parameter("use_normal")), "roughness and normal map copied")
		check(CoverMats.to_cover(m) == sm, "one master material per source material")
		var ch := CoverMats.to_cover(m, true)
		check(ch != sm and int(ch.get_shader_parameter("cover_mode")) == 1, "a person's copy is its own, the people's cover")
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check(CoverMats.to_cover(glass) == null, "transparent materials are left alone")
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	check(CoverMats.to_cover(glow) == null, "unshaded materials are left alone")
	var sc := StandardMaterial3D.new()
	sc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	sc.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ss := CoverMats.to_cover(sc)
	check(ss != null and ss.shader.code.contains("\n#define COVER_SCISSOR") and ss.shader.code.contains("cull_disabled"), "alpha scissor and cull carried into the variant")
	var tri := StandardMaterial3D.new()
	tri.uv1_triplanar = true
	tri.uv1_world_triplanar = true
	var ts := CoverMats.to_cover(tri)
	check(ts != null and ts.shader.code.contains("\n#define COVER_TRI\n") and ts.shader.code.contains("\n#define COVER_TRI_WORLD"), "world-triplanar kits (the Ossuary's stone) take the cover too")
	# the kit's masonry carries a lit rim (RealmAssets.material_pass): it takes the cover, rim and all (24 Dec: it stood bare in the snow)
	var rimmed := StandardMaterial3D.new()
	rimmed.rim_enabled = true
	rimmed.rim = 0.05
	var rs := CoverMats.to_cover(rimmed)
	check(rs != null and rs.shader.code.contains("\n#define COVER_RIM") and is_equal_approx(float(rs.get_shader_parameter("rim")), 0.05), "a material with a lit rim takes the cover and keeps its rim")
	check(rs != null and float(rs.get_shader_parameter("plain")) > 0.5, "a flat colour with no map takes the procedural wear")
	var worn := StandardMaterial3D.new()
	worn.set_meta(&"no_cover", true)
	check(CoverMats.to_cover(worn) == null, "worn gear keeps its own material")
	check(CoverMats.warm_materials().size() >= 4, "the common variants are listed for the loading cover")
	# a bed of coals keeps its own material (kindling animates it: a copy made cold stayed black under the flames)
	var bed := StandardMaterial3D.new()
	Brazier.kit_coals(bed)
	check(CoverMats.to_cover(bed) == null, "a bed of coals keeps its own material")
	# what burns is drawn over the storm's haze, and lifted there once however often it is looked at
	var flame := ShaderMaterial.new()
	flame.shader = load("res://world/brazier_fire.gdshader")
	var card := MeshInstance3D.new()
	card.material_override = flame
	CoverMats.cover(card)
	CoverMats.cover(card)
	check(flame.render_priority == CoverMats.OVER_AIR and CoverMats.OVER_AIR > 10, "a flame is lifted over the haze pass, once (%d)" % flame.render_priority)
	card.free()
	var spark := StandardMaterial3D.new()
	spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var through := CoverMats.to_through(spark)
	check(through != null and through.render_priority == CoverMats.OVER_AIR and through.shader.code.contains(CoverMats.HAZE_INC), "so is a spark's plain material")
	CoverMats.reset()
	# prints and footing
	check(Prints.cover_ground("snow") == Prints.Ground.SNOW and Prints.cover_ground("puddle") == Prints.Ground.MUD and Prints.cover_ground("") == -1, "prints know the cover's grounds")
	check(Prints.puff_for(Prints.Ground.SNOW, 0.0) == 5, "snow kicks up a snow puff")
	WxState.underfoot = "snow"
	WxState.ground_speed = 0.9
	WxState.reset_ground()
	check(WxState.underfoot == "" and WxState.ground_speed == 1.0 and WxState.heard == 1.0 and WxState.slip == Vector3.ZERO, "the footing resets")
	print("COVER PASS" if fails == 0 else "COVER FAIL %d" % fails)
	get_tree().quit()
