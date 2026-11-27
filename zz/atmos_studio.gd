extends Node3D
## The night's own air on plain shapes (a real driver, not headless): the Environment, sky, moon, fog and grade exactly as the Realm
## sets them (Atmosphere.apply with main.gd's arguments), over a flat land with cone "trees" at 12-120 m and three rings of cone
## "mountains" at 160, 260 and 390 m. For judging what distance does to colour without building the Realm.
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy res://zz/atmos_studio.tscn -- [--tier=0|1|2] [--out=/tmp/atmos]
##       [--set=prop:value,...  Environment properties set after the apply; r/g/b for a colour;
##        sky.<uniform> for the sky material; lights:0 for the ambient alone]  [--tag=name]
## Writes <out>/<tag>_north.png (the moon behind the camera) and <out>/<tag>_moon.png (toward the moon), and prints, for the north
## view, the colour of the sky over the far ring and of each ring's lit face: ATMOS <what> rgb, saturation, value.
var out := "/tmp/atmos"
var tag := "base"
var sets := {}                      ## property -> float or Color
var tier := 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--tier="):
			tier = int(a.trim_prefix("--tier="))
		elif a.begins_with("--set="):
			for kv in a.trim_prefix("--set=").split(","):
				var v := kv.get_slice(":", 1)
				sets[kv.get_slice(":", 0)] = Color(float(v.get_slice("/", 0)), float(v.get_slice("/", 1)), float(v.get_slice("/", 2))) if "/" in v else float(v)
	DirAccess.make_dir_recursive_absolute(out)
	Settings.apply_preset(tier)
	var we := WorldEnvironment.new()
	var env: Environment = (load("res://world/zones/ascension/environment.tres") as Environment).duplicate(true)
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	cam.fov = Settings.fov
	add_child(cam)
	cam.position = Vector3(0, 1.7, 0)
	cam.make_current()
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	add_child(moon)
	Atmosphere.apply(self, env, cam, moon, 82.0, Color("#12183A"), Color(0.07, 0.075, 0.12), Color("#1E4AA0"))
	cam.far = FarDetail.VIEW_FAR
	for k: String in sets:
		if k.begins_with("sky."):
			(env.sky.sky_material as ShaderMaterial).set_shader_parameter(k.trim_prefix("sky."), sets[k])
		elif k == "lights":
			moon.light_energy *= float(sets[k])               # (0: the ambient alone, to measure what a change does to the shade)
			for l in find_children("*", "DirectionalLight3D", true, false):
				(l as DirectionalLight3D).light_energy *= float(sets[k])
		else:
			env.set(k, sets[k])
	# the land (added after the apply: its culling pass sizes ranges for the Realm's own meshes)
	_mesh(_plane(3000.0), Vector3.ZERO, Color(0.10, 0.12, 0.07))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 140:
		var r := rng.randf_range(12.0, 120.0)
		var a := rng.randf() * TAU
		var h := rng.randf_range(7.0, 12.0)
		_mesh(_cone(h * 0.3, h), Vector3(cos(a) * r, h * 0.5, sin(a) * r), Color(0.07, 0.11, 0.07))
	for ring: Array in [[160.0, 34.0, 26.0], [260.0, 70.0, 44.0], [390.0, 120.0, 70.0]]:
		for j in 18:
			var a := TAU * j / 18.0 + float(ring[0]) * 0.01
			var h: float = float(ring[1]) * (0.75 + 0.5 * rng.randf())
			_mesh(_cone(float(ring[2]), h), Vector3(cos(a) * float(ring[0]), h * 0.5, sin(a) * float(ring[0])), Color(0.17, 0.17, 0.15))
	var layer := CanvasLayer.new()
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = load("res://world/post/grade_material.tres")
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	add_child(layer)
	layer.visible = Settings.grade_enabled
	# north: -z, the moon (south-east) behind the camera's right shoulder; then toward the moon
	for view: Array in [["north", 0.0], ["moon", -135.0]]:
		cam.rotation_degrees = Vector3(4.0, float(view[1]), 0.0)
		for f in 24:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%s.png" % [out, tag, view[0]])
		if view[0] == "north":
			_report(img, cam)
	get_tree().quit()


func _report(img: Image, cam: Camera3D) -> void:
	var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	# a point on each ring's slope facing the camera, a third of the way up; the sky just over the far ring; the near ground
	var pts := {"sky over the far ring": Vector3(0, 230, -390), "ring 390 m": Vector3(0, 30, -350), "ring 260 m": Vector3(0, 16, -232),
		"ring 160 m": Vector3(0, 8, -143), "ground 20 m": Vector3(0, 0, -20), "ground 80 m": Vector3(0, 0, -80)}
	for name: String in pts:
		var p := Vector2i(cam.unproject_position(pts[name]) * k)
		var c := Color(0, 0, 0)
		var n := 0
		for dy in range(-3, 4):
			for dx in range(-12, 13):
				var q := p + Vector2i(dx, dy)
				if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height():
					c += img.get_pixelv(q)
					n += 1
		c /= float(maxi(n, 1))
		print("ATMOS %-8s %-22s rgb %.3f %.3f %.3f  sat %.2f  val %.3f" % [tag, name, c.r, c.g, c.b, c.s, c.v])


func _mesh(m: Mesh, at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.95
	mi.material_override = mat
	mi.position = at
	add_child(mi)


func _plane(s: float) -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(s, s)
	return p


func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 12
	return c
