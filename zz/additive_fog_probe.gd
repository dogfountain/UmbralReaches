extends Node3D
## Additive cards under fog, measured (a real driver, not headless):
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy res://zz/additive_fog_probe.tscn
## Each additive shader that takes fog is drawn alone on a quad 30 m off, against black, in clear air and in depth fog. Printed:
## the pixels the card lights in clear air, and in fog. A card that lights more of the frame in fog than in clear air is
## drawing its quad in the fog's colour (ADDFOG ... RECTANGLE). Ends ADDFOG PASS / FAIL n.
const SHADERS := [
	"res://core/life/village/lamp_halo.gdshader", "res://core/world/realm/landmarks/moon_beam.gdshader",
	"res://core/world/realm/landmarks/window_streak.gdshader", "res://core/world/ward_veil.gdshader",
	"res://core/weather/weather_wisp.gdshader", "res://world/brazier_flame.gdshader", "res://world/wisp.gdshader",
]


func _lit(img: Image) -> int:
	var bg := img.get_pixel(2, 2).get_luminance()
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).get_luminance() > bg + 0.012:
				n += 1
	return n


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 2, 0)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	we.environment = env
	add_child(we)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.35, 0.45, 0.7)
	env.fog_light_energy = 0.74
	env.fog_depth_begin = 5.0
	env.fog_depth_end = 60.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var fails := 0
	for path: String in SHADERS:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(10, 10)
		q.mesh = qm
		var m := ShaderMaterial.new()
		m.shader = load(path)
		q.material_override = m
		q.position = Vector3(0, 2, -30)
		add_child(q)
		q.set_instance_shader_parameter(&"lit", 1.0)
		var counts := []
		for fog in [false, true]:
			env.fog_enabled = fog
			for f in 6:
				await get_tree().process_frame
			counts.append(_lit(get_viewport().get_texture().get_image()))
		# fog only dims an additive card: it may light fewer pixels than in clear air, never more (a few for the flicker)
		var bad: bool = counts[1] > counts[0] + 40
		if bad:
			fails += 1
		print("ADDFOG %-28s clear %5d px, fog %5d px%s" % [path.get_file().get_basename(), counts[0], counts[1], "   RECTANGLE" if bad else ""])
		q.queue_free()
		await get_tree().process_frame
	print("ADDFOG %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)
