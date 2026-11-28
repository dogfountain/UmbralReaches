extends Node3D
## The night's own air on plain shapes (a real driver, not headless): the Environment, sky, moon, fog and grade exactly as the Realm
## sets them (Atmosphere.apply with main.gd's arguments), over a flat land with cone "trees" at 12-120 m and three rings of cone
## "mountains" at 160, 260 and 390 m. For judging what distance does to colour without building the Realm.
##   xvfb-run -a godot --path . --rendering-driver vulkan --audio-driver Dummy res://zz/atmos_studio.tscn -- [--tier=0|1|2] [--out=/tmp/atmos]
##       [--wx=kind[:weight]  an intense weather kind held at the camera, drawn by the game's own renderer (core/weather/weather_fx.gd:
##        the air pass, the pools, the body of air, the sky layer) with the kind's fog offsets and light; --front=rain|sleet the slow
##        front's rain instead]  [--hold=frames]  [--shift=metres --turn=degrees  the north view again from a step to the right and
##        turned right with time held: <tag>_north_hold, _north_shift, _north_turn]
##       [--set=prop:value,...  Environment properties set after the apply; r/g/b for a colour;
##        sky.<uniform> for the sky material; lights:0 for the ambient alone]  [--tag=name]
## Writes <out>/<tag>_north.png (the moon behind the camera) and <out>/<tag>_moon.png (toward the moon), and prints, for the north
## view, the colour of the sky over the far ring and of each ring's lit face: ATMOS <what> rgb, saturation, value.
var out := "/tmp/atmos"
var tag := "base"
var sets := {}                      ## property -> float or Color
var tier := 1
var wx := ""
var wx_w := 1.0
var front := ""
var hold := 24
var shift := 0.0                    ## --shift=metres: a second north still from a step to the right, time held
var turn := 0.0                     ## --turn=degrees: and one with the view turned right, time held
const WxState := preload("res://core/weather/wx_state.gd")
const AirPush := preload("res://core/weather/air_push.gd")
var forest := -1.0                  ## --forest=0..1: hold WxState.forest (the calm-night leaf fall under trees) with the weather renderer up
var body_spd := -1.0                ## --body=m/s: a stand-in wanderer 3.5 m ahead crossing the view; stills of the same frozen instant
                                    ## without him (_north_air0), with him (_north_air1) and 0.15 s after a 3 m blast beside him (_north_blast)
const Kinds := preload("res://core/weather/weather_kinds.gd")


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--tier="):
			tier = int(a.trim_prefix("--tier="))
		elif a.begins_with("--wx="):
			wx = a.trim_prefix("--wx=").get_slice(":", 0)
			if ":" in a.trim_prefix("--wx="):
				wx_w = float(a.trim_prefix("--wx=").get_slice(":", 1))
		elif a.begins_with("--front="):
			front = a.trim_prefix("--front=")
		elif a.begins_with("--hold="):
			hold = int(a.trim_prefix("--hold="))
		elif a.begins_with("--forest="):
			forest = float(a.trim_prefix("--forest="))
		elif a.begins_with("--body="):
			body_spd = float(a.trim_prefix("--body="))
		elif a.begins_with("--shift="):
			shift = float(a.trim_prefix("--shift="))
		elif a.begins_with("--turn="):
			turn = float(a.trim_prefix("--turn="))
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
	_weather(env)
	# north: -z, the moon (south-east) behind the camera's right shoulder; then toward the moon
	for view: Array in [["north", 0.0], ["moon", -135.0]]:
		cam.rotation_degrees = Vector3(4.0, float(view[1]), 0.0)
		for f in hold:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%s.png" % [out, tag, view[0]])
		if view[0] == "north":
			_report(img, cam)
			if body_spd >= 0.0:
				var at := Vector3(0.0, 1.0, -3.5)
				_mesh(_capsule(), at, Color(0.05, 0.05, 0.06))
				Engine.time_scale = 0.0
				# (the near pools are GPU particles: their clock does not stop, so they are hidden and the frozen air pass alone compared)
				for g in get_tree().root.find_children("Wx*", "GPUParticles3D", true, false):
					(g as GPUParticles3D).visible = false
				var wfx := get_tree().root.find_child("WeatherFx", true, false)
				if wfx != null:
					wfx.set(&"_warming", true)        # (its _process stands still: the air's uniforms hold; the shader globals still reach it)
				AirPush.step(0.016, at, Vector3.ZERO, false)
				for f in 3:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("%s/%s_north_air0.png" % [out, tag])
				AirPush.step(0.016, at, Vector3(body_spd, 0.0, 0.0), true)
				for f in 3:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("%s/%s_north_air1.png" % [out, tag])
				AirPush.blast(at + Vector3(1.2, -0.6, -0.8), 3.0, 1.0)
				AirPush.step(0.15, at, Vector3(body_spd, 0.0, 0.0), true)
				for f in 3:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("%s/%s_north_blast.png" % [out, tag])
				Engine.time_scale = 1.0
			if shift != 0.0 or turn != 0.0:
				# the same instant from a step to the right, then with the view turned (time held: only the camera differs).
				# A field that stands in the world slides its near drops far and its far ones hardly; a turn moves them as it moves the land.
				Engine.time_scale = 0.0
				for f in 3:
					await get_tree().process_frame
				get_viewport().get_texture().get_image().save_png("%s/%s_north_hold.png" % [out, tag])
				if shift != 0.0:
					cam.position.x += shift
					for f in 3:
						await get_tree().process_frame
					get_viewport().get_texture().get_image().save_png("%s/%s_north_shift.png" % [out, tag])
					cam.position.x -= shift
				if turn != 0.0:
					cam.rotation_degrees.y -= turn
					for f in 3:
						await get_tree().process_frame
					get_viewport().get_texture().get_image().save_png("%s/%s_north_turn.png" % [out, tag])
					cam.rotation_degrees.y += turn
				Engine.time_scale = 1.0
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


func _capsule() -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = 0.3
	c.height = 1.8
	return c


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


## The weather's renderer and light on this scene, as the Weather node would drive them (core/life/wildlife/weather.gd is the Realm's:
## its fog offsets are put on the Environment here by the same formulas).
func _process(_dt: float) -> void:
	if forest >= 0.0:
		WxState.forest = forest                 # (process_priority 100: after NightAir, which counts no TreeBody here)


func _weather(env: Environment) -> void:
	if forest >= 0.0:
		process_priority = 100
	if wx == "" and front == "" and forest < 0.0:
		return
	var air: Node = (load("res://core/world/night_air.gd") as GDScript).new()
	add_child(air)
	var fx: Node = (load("res://core/weather/weather_fx.gd") as GDScript).new()
	add_child(fx)
	fx.call("setup", null, null, tier)
	if wx != "":
		WxState.w = {wx: wx_w}
		WxState.active = wx_w
		WxState.dominant = wx
		var fogd := float(Kinds.f(wx, "fogd", 0.0)) * wx_w
		var fogv := float(Kinds.f(wx, "fogv", 0.0)) * wx_w
		WxState.fog_depth = fogd
		WxState.fog_vol = fogv
		env.fog_depth_begin += fogd
		env.volumetric_fog_density += fogv
		env.fog_sky_affect += clampf(-fogd / 36.0, 0.0, 1.0) * 0.72
		print("ATMOS wx %s x%.2f: fog begin %.0f m, volumetric %.4f" % [wx, wx_w, env.fog_depth_begin, env.volumetric_fog_density])
	if front == "old":
		_old_drizzle()                                # the rain the slow front had before 27 Nov (weather.gd DrizzleStreaks), for a before
	elif front != "":
		fx.set("front_rain", 1.0)
		fx.set("front_kind", front)
	if front != "":
		env.fog_depth_begin += -18.0 - 26.0 * 0.45        # a drizzle front: rain 1, mist 0.45 (weather.gd FRONTS, OFF_BEGIN_*)
		env.volumetric_fog_density += 0.002 + 0.004 * 0.45


func _old_drizzle() -> void:
	var g := GPUParticles3D.new()
	g.amount = 1600
	g.lifetime = 1.3
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-24, -24, -24), Vector3(48, 40, 48))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(17, 0.5, 17)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 10.0
	pm.initial_velocity_max = 12.5
	pm.gravity = Vector3(0, -3, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.009, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.5, 0.62, 0.8, 0.15)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.2
	m.distance_fade_max_distance = 7.0
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	g.draw_pass_1 = q
	add_child(g)
	g.position = Vector3(0, 11.7, -7)                # 7 m ahead of the north view, 10 m over the eye
