extends Node3D
## Windowed review of the Hollow One (core/enemy/shade.gd, art/models/aaa/shade.glb) at night: it is born behind the wanderer,
## chases (the wanderer drifting away at a walk), reaches as it closes, and is unmade in a brazier's light. Saves PNG frames
## and quits itself; any failure (no model, no skeleton, a stall) quits with code 1.
##   godot --headless --path . res://zz/shade_review.tscn -- --dry      (first: parses, builds and checks it, quits)
##   tools/run_capture.sh godot --path . --resolution 1280x720 res://zz/shade_review.tscn -- --out=/tmp/shade_review [--wind=0.8]

const LIMIT := 45.0
const WxState := preload("res://core/weather/wx_state.gd")

var p: Player
var shade: Shade
var cam: Camera3D
var out := "user://shade_review"
var wind := 0.6
var dry := false               ## headless: build it, check it, quit (the parse-and-wire check before a window opens)
var _t := 0.0
var _n := 0
var _fire: Node3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--dry":
			dry = true
		elif a.begins_with("--wind="):
			wind = float(a.trim_prefix("--wind="))
	DirAccess.make_dir_recursive_absolute(out)
	if not ResourceLoader.exists("res://art/models/aaa/shade.glb"):
		_fail("no shade.glb")
		return
	_stage()
	_spawn_player()
	await get_tree().create_timer(0.6).timeout
	await _run()
	print("SHADE_REVIEW done: %d frames in %s" % [_n, out])
	get_tree().quit(0)


func _process(delta: float) -> void:
	_t += delta
	if _t > LIMIT:
		_fail("timed out")


func _fail(why: String) -> void:
	push_error("SHADE_REVIEW FAIL: " + why)
	print("SHADE_REVIEW FAIL: " + why)
	get_tree().quit(1)


func _stage() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.016, 0.035)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.16, 0.18, 0.3)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.08
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.012
	e.volumetric_fog_albedo = Color(0.3, 0.35, 0.55)
	e.volumetric_fog_length = 60.0
	we.environment = e
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(-0.75, 0.9, 0.0)
	moon.light_color = Color(0.6, 0.7, 1.0)
	moon.light_energy = 0.55
	moon.shadow_enabled = true
	add_child(moon)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, -2.4, 0.0)
	rim.light_color = Color(0.5, 0.45, 0.9)
	rim.light_energy = 0.25
	add_child(rim)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	mi.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.06, 0.07, 0.06)
	gm.roughness = 0.95
	mi.material_override = gm
	floor_body.add_child(mi)
	add_child(floor_body)
	# standing stones for scale and depth
	for i in 7:
		var st := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 2.2 + 0.4 * float(i % 3), 0.7)
		st.mesh = bm
		st.material_override = gm
		var a := float(i) * 0.9 + 0.4
		st.position = Vector3(cos(a) * 24.0, bm.size.y * 0.5, sin(a) * 24.0 - 6.0)
		add_child(st)
	RenderingServer.global_shader_parameter_set(&"wind_dir", Vector2(0.8, 0.6))
	RenderingServer.global_shader_parameter_set(&"wind_strength", wind)
	WxState.dir = Vector2(0.8, 0.6)
	WxState.strength = wind
	WxState.turbulence = 0.3
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 300.0
	add_child(cam)
	cam.current = true


func _spawn_player() -> void:
	var pl := CharacterBody3D.new()
	pl.name = "Player"
	pl.set_script(load("res://core/player/player.gd"))
	pl.floor_max_angle = 0.80285144
	pl.floor_snap_length = 0.5
	var col := CollisionShape3D.new()
	col.name = "Collision"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	pl.add_child(col)
	var vis := Node3D.new()
	vis.name = "Visual"
	vis.set_script(load("res://core/player/character_rig.gd"))
	pl.add_child(vis)
	var r := Node3D.new()
	r.name = "CameraRig"
	r.position.y = 1.55
	pl.add_child(r)
	var pitch := Node3D.new()
	pitch.name = "Pitch"
	r.add_child(pitch)
	var arm := SpringArm3D.new()
	arm.name = "SpringArm"
	pitch.add_child(arm)
	var pcam := Camera3D.new()
	pcam.name = "Camera"
	arm.add_child(pcam)
	pl.position = Vector3(0, 0.05, 0)
	add_child(pl)
	p = pl as Player


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%02d_%s.png" % [out, _n, tag])
	_n += 1


func _aim(at: Vector3, from_off: Vector3) -> void:
	cam.global_position = at + from_off
	cam.look_at(at, Vector3.UP)


func _wait(s: float) -> void:
	var end := _t + s
	while _t < end:
		await get_tree().process_frame


var _walking := false


func _physics_process(delta: float) -> void:
	if _walking and is_instance_valid(p):
		p.global_position += Vector3(4.5 * delta, 0.0, 0.0)


func _run() -> void:
	cam.current = true
	if OS.get_cmdline_user_args().has("--noshade"):      # the leak baseline: the stage and the wanderer alone
		await _wait(1.5)
		get_tree().quit(0)
		return
	if OS.get_cmdline_user_args().has("--soak"):         # born and unmade again and again: nothing may grow
		p.gloom = 0.0
		p.set_process(false)
		p.set_physics_process(false)
		var first := 0
		for i in 8:
			var s := Shade.new()
			add_child(s)
			s.target = p
			s.global_position = p.global_position + Vector3(-14.0, Shade.HOVER, 0.0)
			await _wait(0.6)
			s.unmake_by_light()
			await _wait(1.8)
			var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
			var res := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
			var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			print("SHADE_SOAK %d nodes %d objects %d resources %d static %.1f MB spare %s" % [i, nodes, objs, res, mem, is_instance_valid(Shade._spare)])
			if i == 1:
				first = nodes
			elif i > 1 and nodes > first + 2:
				_fail("nodes grow across births: %d -> %d" % [first, nodes])
				return
		get_tree().quit(0)
		return
	# born 16 m behind the wanderer (as player_vitals spawns it), the wanderer facing +x
	p.gloom = p.gloom_max * 0.9          # loud whisper, but under the cap: the wanderer must not spawn a Shade of her own
	shade = Shade.new()
	add_child(shade)
	shade.target = p
	shade.global_position = p.global_position + Vector3(-16.0, Shade.HOVER, 0.0)
	await get_tree().process_frame
	if shade._skel == null or shade._tree == null:
		_fail("the model has no skeleton or no clips")
		return
	if dry:
		await _wait(1.5)
		print("SHADE_REVIEW dry: bones %d, meshes %d (cloth %d), shards %d, cloth chains %d, anims %s, dissolve on, at %s" % [
			shade._skel.get_bone_count(), shade._skins.size(), shade._cloths.size(), shade._shards.size(),
			shade._cloth.setting_count if shade._cloth else 0,
			str((shade._model.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_list()), shade.global_position])
		get_tree().quit(0)
		return
	var at := shade.global_position + Vector3(0, -0.6, 0)
	_aim(at, Vector3(7.0, -1.0, 12.0))
	for s in [0.15, 0.3, 0.45, 0.5]:
		await _wait(s)
		_aim(shade.global_position + Vector3(0, -0.6, 0), Vector3(7.0, -1.0, 12.0))
		await _snap("born")
	# the chase: the wanderer walks away; the camera rides beside the Shade
	_walking = true
	for i in 5:
		await _wait(0.7)
		var c := shade.global_position + Vector3(0, -0.8, 0)
		_aim(c, Vector3(-4.0 + 2.0 * float(i), 0.2, 13.0 - float(i)))
		await _snap("chase")
	_walking = false
	# the reach: it closes on the standing wanderer, the camera low in front of the wanderer
	var guard := 0
	while is_instance_valid(shade) and Vector2(shade.global_position.x - p.global_position.x, shade.global_position.z - p.global_position.z).length() > 6.5 and guard < 600:
		await get_tree().process_frame
		guard += 1
	for i in 3:
		var c := (shade.global_position + p.global_position) * 0.5 + Vector3(0, 1.4, 0)
		_aim(c, Vector3(5.0, 0.0, 8.5))
		await _snap("reach")
		await _wait(0.22)
		if not is_instance_valid(shade):
			_fail("the Shade left before the light")
			return
	# a brazier's light flares beside the wanderer: the Shade is unmade
	_fire = _brazier(p.global_position + Vector3(1.5, 0.0, 1.5))
	var c2 := shade.global_position + Vector3(0, -0.5, 0)
	for i in 6:
		_aim(c2, Vector3(6.0, 0.5, 10.0))
		await _snap("unmade")
		await _wait(0.2)
	if is_instance_valid(shade) and not shade._dying:
		_fail("the light did not unmake it")


func _brazier(at: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	var bowl := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.3
	cyl.height = 0.9
	bowl.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.09, 0.08)
	m.metallic = 0.6
	bowl.material_override = m
	bowl.position.y = 0.45
	n.add_child(bowl)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.52, 0.18)
	l.light_energy = 8.5
	l.omni_range = 11.5
	l.shadow_enabled = true
	l.position.y = 1.4
	n.add_child(l)
	var fl := Vfx.emitter(Color(3.0, 1.2, 0.3), {"count": 40, "life": 0.7, "speed": Vector2(0.5, 1.6), "size": 0.25, "gravity": 2.0, "radius": 0.25})
	fl.position.y = 1.0
	n.add_child(fl)
	fl.emitting = true
	LightGrid.register(n, 11.0)
	return n
