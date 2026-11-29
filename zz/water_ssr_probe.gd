extends SceneTree
## The water's reflection on a test bench: a lit window (an emissive pane) 24 m up on a dark tower 44 m out over a 120 m pool,
## seen from 0.4 m over the water, with the SSR variant at water_q 1 and 2 and the plain shader. Saves <out>/ssr_<case>.png and
## prints each case's median GPU time a frame (RenderingServer's measured render time, FRAMES frames after WARM) and against plain.
##   xvfb-run godot --path . -s res://zz/water_ssr_probe.gd -- --out=/tmp/x [--frames=30]
var n := 0
var cases := [["plain", "res://world/realm/realm_water.gdshader", 1, 0.4], ["ssr_q1", "res://world/realm/realm_water_ssr.gdshader", 1, 0.4],
	["ssr_q2", "res://world/realm/realm_water_ssr.gdshader", 2, 0.4],
	["plain_3m", "res://world/realm/realm_water.gdshader", 1, 3.0], ["ssr_q1_3m", "res://world/realm/realm_water_ssr.gdshader", 1, 3.0],
	["ssr_q2_3m", "res://world/realm/realm_water_ssr.gdshader", 2, 3.0]]
var cam: Camera3D
var ci := 0
var water: MeshInstance3D
var out := "/tmp"
const WARM := 10
var frames := 30
var times: Array[float] = []
var res := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--frames="):
			frames = int(a.get_slice("=", 1))
	var root3 := Node3D.new()
	get_root().add_child(root3)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.015, 0.04)
	e.ambient_light_color = Color(0.1, 0.12, 0.2)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment = e
	root3.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.light_energy = 0.3
	moon.rotation_degrees = Vector3(-35, 30, 0)
	root3.add_child(moon)
	cam = Camera3D.new()
	cam.fov = 75.0
	root3.add_child(cam)
	var tower := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 3.5
	cy.bottom_radius = 4.0
	cy.height = 26.0
	tower.mesh = cy
	tower.position = Vector3(0, 13.0, 0)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.25, 0.25, 0.28)
	tower.material_override = sm
	root3.add_child(tower)
	var win := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.6)
	win.mesh = q
	win.position = Vector3(0, 21.5, 4.05)
	var wm := StandardMaterial3D.new()
	wm.emission_enabled = true
	wm.emission = Color(1.0, 0.6, 0.2)
	wm.emission_energy_multiplier = 6.0
	wm.albedo_color = Color(0, 0, 0)
	win.material_override = wm
	root3.add_child(win)
	water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	water.mesh = pm
	root3.add_child(water)
	_use(0)
	RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)


func _use(i: int) -> void:
	var m := ShaderMaterial.new()
	m.shader = load(String(cases[i][1]))
	m.set_shader_parameter("water_q", int(cases[i][2]))
	water.material_override = m
	var h := float(cases[i][3])                 # the eye over the water: 0.4 m (all grazing) or 3 m (a player's camera, the near water steep)
	cam.look_at_from_position(Vector3(0, h, 44), Vector3(0, h * 0.4, 0))


func _process(_d: float) -> bool:
	n += 1
	if n > WARM:
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(get_root().get_viewport_rid()))
	if n >= WARM + frames:
		times.sort()
		var med := times[times.size() / 2]
		res[cases[ci][0]] = med
		get_root().get_texture().get_image().save_png(out.path_join("ssr_%s.png" % cases[ci][0]))
		print("SSR_PROBE %s gpu %.2f ms a frame (median of %d)" % [cases[ci][0], med, times.size()])
		times.clear()
		n = 0
		ci += 1
		if ci >= cases.size():
			for k: String in res:
				var base := "plain_3m" if k.ends_with("_3m") else "plain"
				print("SSR_PROBE %s %+.2f ms against %s (%+.0f %%)" % [k, float(res[k]) - float(res[base]), base, (float(res[k]) / maxf(float(res[base]), 0.001) - 1.0) * 100.0])
			return true
		_use(ci)
	return false
