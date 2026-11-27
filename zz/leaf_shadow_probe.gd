extends Node3D
## The leaf cards' reach into the moon's shadow map, measured (a real driver, not headless):
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy res://zz/leaf_shadow_probe.tscn [-- --old]
## A row of card "crowns" (flora_leaf.gdshader, 4 x 4 m, 6 m up) at set distances from a stand-in for the main camera (the global
## flora_cam), seen from straight above; the share of each crown's shadow that is on the ground is printed: LEAF_SHADOW <m> <share>.
## --old: the 26 Nov numbers (end 40 m, fall 8 m) for comparison. The moon's own distance fade is left out (its reach is set long).
const DIST := [20.0, 30.0, 34.0, 36.0, 38.0, 42.0, 46.0, 50.0, 54.0]


func _ready() -> void:
	var old := "--old" in OS.get_cmdline_user_args()
	get_window().size = Vector2i(1260, 300)
	var end := 40.0 if old else float(LightPolicy.MOON_FAR[2]) + LightPolicy.LEAF_SHADOW_PAST
	RenderingServer.global_shader_parameter_set(&"flora_shadow_end", end)
	RenderingServer.global_shader_parameter_set(&"flora_cam", Vector3.ZERO)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-46.0, 0.0, 0.0)          # light travels down and toward -z... the shadow falls to -z of the crown
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 400.0
	moon.light_energy = 1.0
	add_child(moon)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color.WHITE
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	# the crown: a flat card 6 m over the tree's root (the node's origin), facing up
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3(-2, 6, -2), Vector3(2, 6, -2), Vector3(2, 6, 2), Vector3(-2, 6, -2), Vector3(2, 6, 2), Vector3(-2, 6, 2)]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(v)
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://core/world/realm/flora/flora_leaf.gdshader")
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	mat.set_shader_parameter(&"albedo_tex", ImageTexture.create_from_image(img))
	if old:
		mat.set_shader_parameter(&"shadow_fall", 8.0)
	for i in DIST.size():
		var t := MeshInstance3D.new()
		t.mesh = mesh
		t.material_override = mat
		t.position = _root(i)
		add_child(t)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 30.0                                            # metres top to bottom
	cam.position = Vector3(24.0, 120.0, 22.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.far = 300.0
	add_child(cam)
	cam.make_current()
	for f in 10:
		await get_tree().process_frame
	var shot := get_viewport().get_texture().get_image()
	shot.save_png("/tmp/leaf_shadow_%s.png" % ("old" if old else "new"))
	var k := Vector2(shot.get_size()) / get_viewport().get_visible_rect().size      # (the project stretches a 1080-line canvas to the window)
	# a flat 4 x 4 m crown 6 m up throws a 4 x 4 m shadow 6 / tan(46 deg) = 5.8 m along -z; the share of that patch in shadow
	for i in DIST.size():
		var dark := 0
		var n := 0
		var c := _root(i) + Vector3(0.0, 0.0, -6.0 / tan(deg_to_rad(46.0)))
		for dz in range(-19, 20):
			for dx in range(-19, 20):
				var px := Vector2i(cam.unproject_position(c + Vector3(dx * 0.1, 0.0, dz * 0.1)) * k)
				n += 1
				if shot.get_pixelv(px).get_luminance() < 0.2:      # (the lit ground is ~0.87)
					dark += 1
		print("LEAF_SHADOW %s  crown %2.0f m from the camera: %3.0f %% of its shadow is cast" % ["old" if old else "new", DIST[i], 100.0 * dark / n])
	get_tree().quit()


## Tree i's root: DIST[i] m from the stand-in camera at the origin, the trees 6 m apart along x so their shadows stay apart.
func _root(i: int) -> Vector3:
	var x := 6.0 * i
	return Vector3(x, 0.0, sqrt(DIST[i] * DIST[i] - x * x))
