extends Node3D
## Review of the Hollow One (core/enemy/shade.gd, art/models/aaa/shade.glb) at night. Quits itself; any failure (no model,
## no skeleton, a stall) quits with code 1.
##   godot --headless --path . res://zz/shade_review.tscn -- --dry          parse, build, check the wiring, quit
##   godot --headless --path . res://zz/shade_review.tscn -- --soak         8 births and unmakings: nothing may grow
##   tools/run_capture.sh godot --path . --resolution 1280x720 res://zz/shade_review.tscn -- --out=<dir> [--world] [--motion=144n,144,60]
## (a pass ending in n takes no strip, so no frame is grabbed: a grab stalls the GPU and its catch-up frames read as spikes)
## Default: the review strip (born behind the wanderer, the chase, the reach, unmade in a brazier's light, a second one's take),
## one PNG a beat. --world plays it in the real night (world/main.tscn, a flat dark spot of the Realm) instead of the studio.
## --motion=HZ: every rendered frame at HZ (vsync off) is measured: the claws, the head, the mantle's, the hood tail's and a
## strip's chain tips, the body; speed and acceleration per frame, spikes (a pop) and repeated frames (a step); a strip of
## tiles 12 a second; the Shade chases in the wind, turns its head, flinches at the edge of a fire's light, burns away in it.

const LIMIT := 300.0
const WxState := preload("res://core/weather/wx_state.gd")
const TRACK := ["Head", "LeftMiddleTip", "RightIndexTip", "Cloth_mantle_4_3", "Cloth_liripipe_0_3", "Cloth_strip_1_1"]

var p: Player
var shade: Shade
var cam: Camera3D
var out := "user://shade_review"
var wind := 0.7
var dry := false               ## headless: build it, check it, quit (the parse-and-wire check before a window opens)
var world := false
var motion_hz := 0
var main: Node
var origin := Vector3.ZERO     ## where the wanderer stands
var _t := 0.0
var _n := 0
var _walking := false
var _rec := false
var _log: Dictionary = {}      ## track -> Array of [Vector3, dt]
var _tiles: Array[Image] = []
var _tile_every := 1
var _frame := 0
var _events: Array[String] = []
var _passes: PackedStringArray = []
var _notiles := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--dry":
			dry = true
		elif a == "--world":
			world = true
		elif a.begins_with("--motion="):
			_passes = a.trim_prefix("--motion=").split(",", false)
			motion_hz = int(_passes[0].trim_suffix("n"))
		elif a.begins_with("--wind="):
			wind = float(a.trim_prefix("--wind="))
	DirAccess.make_dir_recursive_absolute(out)
	if not ResourceLoader.exists("res://art/models/aaa/shade.glb"):
		_fail("no shade.glb")
		return
	if world:
		await _setup_world()
	else:
		_stage()
		_spawn_player()
		await get_tree().create_timer(0.6).timeout
	_wind()
	await _run()
	print("SHADE_REVIEW done: %d frames in %s" % [_n, out])
	get_tree().quit(0)


func _process(delta: float) -> void:
	_t += delta
	if _rec and DisplayServer.get_name() == "headless":
		_sample()                       # (no frame is drawn headless: sample on the process tick)
	if _t > LIMIT:
		_fail("timed out")


func _fail(why: String) -> void:
	push_error("SHADE_REVIEW FAIL: " + why)
	print("SHADE_REVIEW FAIL: " + why)
	get_tree().quit(1)


func _wind() -> void:
	RenderingServer.global_shader_parameter_set(&"wind_dir", Vector2(0.8, 0.6))
	RenderingServer.global_shader_parameter_set(&"wind_strength", wind)
	WxState.dir = Vector2(0.8, 0.6)
	WxState.strength = wind
	WxState.turbulence = 0.3


# --- the stage: a studio, or the real night ---------------------------------------------------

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
	for i in 7:                     # standing stones for scale and depth
		var st := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 2.2 + 0.4 * float(i % 3), 0.7)
		st.mesh = bm
		st.material_override = gm
		var a := float(i) * 0.9 + 0.4
		st.position = Vector3(cos(a) * 24.0, bm.size.y * 0.5, sin(a) * 24.0 - 6.0)
		add_child(st)
	_make_cam(self)


func _make_cam(host: Node) -> void:
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	host.add_child(cam)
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


## The real night: world/main.tscn as the game boots it (the save held), a flat dark spot of the Realm with no fire near.
func _setup_world() -> void:
	Travel._busy = true
	Travel.story = {"flags": {"arrived": true, "met_keep": true}, "picked": {}}
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	var waited := 0.0
	while not (is_instance_valid(main) and main.has_meta("realm_done") and get_tree().get_first_node_in_group(Groups.PLAYER) != null):
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > 100.0:
			_fail("the Realm never finished")
			return
	p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	for n: String in ["Encounters", "RoamEvents", "WorldEvents", "Rares"]:
		var x := main.find_child(n, true, false)
		if x:
			x.process_mode = Node.PROCESS_MODE_DISABLED
	for e in get_tree().get_nodes_in_group(Groups.ENEMY):
		(e as Node).queue_free()
	var guard_v := 0                    # every vow the level is owed, sworn now: the vow panel pauses the night when it opens
	while Vows.pending() >= 0 and guard_v < 8:
		var tier := Vows.pending()
		Vows.choose(tier, Vows.options(tier)[0])
		guard_v += 1
	await get_tree().create_timer(3.0).timeout
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	# on a road (open ground, no thicket to hide it), mid-way along a long straight stretch, flat, with no fire within 26 m;
	# the Shade comes down the road behind her
	var best := Vector2(58.0, 18.0)
	var best_d := Vector2(-1.0, 0.0)
	var best_s := 1.0e9
	for path: Dictionary in RealmLayout.BASE_PATHS:
		var pts: Array = path["pts"]
		for i in range(pts.size() - 1):
			var a2: Vector2 = RealmLayout.sp2(pts[i])
			var b2: Vector2 = RealmLayout.sp2(pts[i + 1])
			if a2.distance_to(b2) < 40.0:
				continue
			var c := (a2 + b2) * 0.5
			var lo := 1.0e9
			var hi := -1.0e9
			var pen := 0.0
			for ring: float in [0.0, 12.0, 26.0]:
				for k in (1 if ring == 0.0 else 12):
					var q := c + Vector2(cos(TAU * float(k) / 12.0), sin(TAU * float(k) / 12.0)) * ring
					var y := RealmLayout.ground(space, q.x, q.y)
					lo = minf(lo, y)
					hi = maxf(hi, y)
					if LightGrid.is_lit(Vector3(q.x, y, q.y), true):
						pen += 30.0
			if hi - lo + pen < best_s:
				best_s = hi - lo + pen
				best = c
				best_d = (a2 - b2).normalized()
	origin = Vector3(best.x, RealmLayout.ground(space, best.x, best.y), best.y)
	print("SHADE_REVIEW world spot ", origin, " score ", snappedf(best_s, 0.01))
	p.teleport(origin + Vector3.UP * 0.12)
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await get_tree().physics_frame
	_road = Vector3(best_d.x, 0.0, best_d.y)
	_from = _clear_bearing(30.0)       # (rays inside a physics tick: the space is not there in a process frame)
	print("SHADE_REVIEW world bearing ", _from)
	_make_cam(get_tree().root)
	await get_tree().create_timer(0.5).timeout


func _ground(x: float, z: float) -> float:
	if not world:
		return 0.0
	return RealmLayout.ground(get_world_3d().direct_space_state, x, z)


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%02d_%s.png" % [out, _n, tag])
	_n += 1


func _aim(at: Vector3, from_off: Vector3) -> void:
	cam.global_position = at + from_off
	cam.look_at(at, Vector3.UP)
	if not cam.current:
		cam.make_current()


func _wait(s: float) -> void:
	var end := _t + s
	while _t < end:
		await get_tree().process_frame


func _physics_process(delta: float) -> void:
	if _walking and is_instance_valid(p):
		var q := p.global_position + Vector3(4.5 * delta, 0.0, 0.0)
		if world:
			q.y = _ground(q.x, q.z) + 0.05
		p.global_position = q
	if is_instance_valid(p):
		p.gloom = minf(p.gloom, p.gloom_max * 0.9)       # under the cap: the wanderer never spawns a Shade of her own


var _from := Vector3(-1.0, 0.0, 0.0)   ## the bearing a Shade comes from (the real night: one with a clear line to her)
var _road := Vector3.ZERO              ## the real night: the road's direction behind her (tried first)


func _spawn_shade(back: float) -> Shade:
	var s := Shade.new()
	(main if world else self).add_child(s)
	s.target = p
	s.global_position = p.global_position + _from * back + Vector3.UP * Shade.HOVER
	return s


## Of sixteen bearings, the first along which the Shade sees her all the way in (its own wall test: from where it hovers to
## her chest, at a quarter, half, three quarters and all of `back`), so it closes without rounding a wall.
func _clear_bearing(back: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var chest := p.global_position + Vector3.UP * 0.9
	for k in 17:
		var a := PI + TAU * float(k - 1) / 16.0
		var d := _road if k == 0 and _road != Vector3.ZERO else Vector3(cos(a), 0.0, sin(a))
		var clear := true
		for f: float in [0.25, 0.5, 0.75, 1.0]:
			var at := p.global_position + d * back * f + Vector3.UP * Shade.HOVER
			var q := PhysicsRayQueryParameters3D.create(at, chest)
			q.collision_mask = Layers.WORLD
			if not space.intersect_ray(q).is_empty():
				clear = false
				break
		if clear:
			return d
	return Vector3(-1.0, 0.0, 0.0)


# --- the runs ---------------------------------------------------------------------------------

func _run() -> void:
	cam.current = true
	var args := OS.get_cmdline_user_args()
	if args.has("--noshade"):           # the leak baseline: the stage and the wanderer alone
		await _wait(1.5)
		get_tree().quit(0)
		return
	if args.has("--soak"):
		await _soak()
		return
	p.gloom = p.gloom_max * 0.9
	if motion_hz > 0:
		await _motion()
		return
	shade = _spawn_shade(26.0 if world else 16.0)     # (she stands still in the real night: it starts further off)
	if world:
		shade.speed = 3.5               # (the review's pace, so the born, chase and reach beats come before it reaches her)
	await get_tree().process_frame
	if shade._skel == null or shade._tree == null:
		_fail("the model has no skeleton or no clips")
		return
	if dry:
		await _wait(1.5)
		print("SHADE_REVIEW dry: bones %d, meshes %d (cloth %d), shards %d, cloth chains %d, anims %s, spare under %s, at %s" % [
			shade._skel.get_bone_count(), shade._skins.size(), shade._cloths.size(), shade._shards.size(),
			shade._cloth.setting_count if shade._cloth else 0,
			str((shade._model.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_list()),
			Shade._spare.get_parent().name if is_instance_valid(Shade._spare) else "none", shade.global_position])
		get_tree().quit(0)
		return
	# born 16 m behind the wanderer, as player_vitals spawns it
	for s in [0.15, 0.3, 0.45, 0.5]:
		await _wait(s)
		_aim(shade.global_position + Vector3(0, -0.6, 0), Vector3(7.0, -1.0, 12.0))
		await _snap("born")
	# the chase: the wanderer walks away (in the real night she stands on the chosen dark spot: a walk can reach a lit place,
	# and light unmakes it); the camera rides beside the Shade
	_walking = not world
	for i in 5:
		await _wait(0.7 if not world else 0.3)
		if not is_instance_valid(shade):
			_fail("the Shade was unmade during the chase (a light on its way?)")
			return
		_aim(shade.global_position + Vector3(0, -0.8, 0), Vector3(-4.0 + 2.0 * float(i), 0.2, 13.0 - float(i)))
		await _snap("chase")
	_walking = false
	# the reach: it closes on the standing wanderer
	var guard := 0
	while is_instance_valid(shade) and _flat_d(shade) > 6.5 and guard < 600:
		await get_tree().process_frame
		guard += 1
	for i in 4:
		_aim((shade.global_position + p.global_position) * 0.5 + Vector3(0, 1.4, 0), Vector3(5.0, 0.0, 8.5))
		await _snap("reach")
		await _wait(0.2)
		if not is_instance_valid(shade):
			_fail("the Shade left before the light")
			return
	# a brazier's light flares beside the wanderer: the Shade is unmade
	var fire := _brazier(p.global_position + Vector3(1.5, 0.0, 1.5))
	var c2 := shade.global_position + Vector3(0, -0.5, 0)
	for i in 6:
		_aim(c2, Vector3(6.0, 0.5, 10.0))
		await _snap("unmade")
		await _wait(0.2)
	if is_instance_valid(shade) and not shade._dying:
		_fail("the light did not unmake it")
		return
	await _wait(1.0)
	# a second one, from the pool, in the dark: its take
	LightGrid.unregister(fire)
	fire.queue_free()
	await _wait(0.3)
	shade = _spawn_shade(9.0)
	guard = 0
	while is_instance_valid(shade) and not shade._dying and guard < 900:
		await get_tree().process_frame
		guard += 1
		if _flat_d(shade) < 4.0 and _n < 22:
			_aim((shade.global_position + p.global_position) * 0.5 + Vector3(0, 1.0, 0), Vector3(6.5, 0.6, 7.5))
			await _snap("take")
			await _wait(0.12)
	for i in 4:
		if _n >= 24:
			break
		_aim(p.global_position + Vector3(0, 2.6, 0), Vector3(6.5, 0.6, 7.5))
		await _snap("take")
		await _wait(0.18)


func _flat_d(s: Node3D) -> float:
	return Vector2(s.global_position.x - p.global_position.x, s.global_position.z - p.global_position.z).length()


func _soak() -> void:
	p.gloom = 0.0
	p.set_process(false)
	p.set_physics_process(false)
	var first := 0
	for i in 8:
		var s := _spawn_shade(14.0)
		await _wait(0.6)
		s.unmake_by_light()
		await _wait(1.8)
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var res := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		print("SHADE_SOAK %d nodes %d objects %d resources %d static %.1f MB spare %s under %s" % [i, nodes, objs, res, mem,
			is_instance_valid(Shade._spare), Shade._spare.get_parent().name if is_instance_valid(Shade._spare) else "-"])
		if i == 1:
			first = nodes
		elif i > 1 and nodes > first + 2:
			_fail("nodes grow across births: %d -> %d" % [first, nodes])
			return
	get_tree().quit(0)


# --- motion: every frame measured --------------------------------------------------------------

## --motion=passes: "144n,144,60" (n: no tiles, so no frame grab stalls the readout), one scenario per pass, each a fresh
## birth from the pool, the wanderer put back where she started (one queue ticket for all of them)
func _motion() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var start := p.global_position
	for pass_s: String in _passes:
		_notiles = pass_s.ends_with("n")
		motion_hz = int(pass_s.trim_suffix("n"))
		p.global_position = start
		p.reset_physics_interpolation()
		_log.clear()
		_events.clear()
		_tiles.clear()
		_frame = 0
		await _wait(1.0)
		await _motion_pass("%s" % pass_s)


func _motion_pass(tag: String) -> void:
	Engine.max_fps = motion_hz
	_tile_every = maxi(1, motion_hz / 12)
	RenderingServer.frame_pre_draw.connect(_sample)
	shade = _spawn_shade(30.0 if world else 14.0)      # (she stands still in the real night: it starts further off)
	await _wait(1.4)                    # born: its emerge plays out
	_rec = true
	_walking = not world                # (in the real night she stands on the dark spot: a walk can reach a lit place)
	for i in 10:                        # 1 s of the chase in the wind, the camera beside it
		await _wait(0.1)
		_aim(shade.global_position + Vector3(0, -0.9, 0), Vector3(-2.0, 0.4, 13.0))
	_walking = false
	# a fire flares ahead of the wanderer: its light reaches 3 m behind her, so the Shade's look ahead finds it first
	# (it flinches at the edge of the light), then it drifts in and is burnt away
	var fire := _brazier(p.global_position - _from * 9.0)
	var guard := 0
	while is_instance_valid(shade) and guard < 1200:
		await get_tree().process_frame
		_aim(shade.global_position + Vector3(0, -0.6, 0), Vector3(-1.0, 0.6, 13.0))
		guard += 1
		if shade._dying:
			break
	await _wait(1.5)
	_rec = false
	RenderingServer.frame_pre_draw.disconnect(_sample)
	LightGrid.unregister(fire)
	fire.queue_free()
	_readout(tag)
	_strip(tag)


func _sample() -> void:
	if not _rec or not is_instance_valid(shade) or shade._skel == null:
		return
	var sk := shade._skel
	var dt := get_process_delta_time()
	_frame += 1
	# where things are DRAWN: the Shade is physics-interpolated, its body and model are not (they ride its drawn place)
	var drawn := shade.get_global_transform_interpolated()
	var local := shade.global_transform.affine_inverse() * sk.global_transform
	(_log.get_or_add("Body", []) as Array).append([drawn.origin, dt])
	var act := bool(shade._tree.get(&"parameters/act/active")) if shade._tree else false
	var low := bool(shade._tree.get(&"parameters/flinch/active")) if shade._tree else false
	var clip := String(shade._shot.animation) if act else (String(shade._low_shot.animation) if low else "-")
	_events.append("%d:%s%s m%.2f r%.2f" % [_frame, clip, "*" if shade._dying else "", shade._move, shade._reach])
	for nm: String in TRACK:
		var bi := sk.find_bone(nm)
		if bi < 0:
			continue
		var g := drawn * local * sk.get_bone_global_pose(bi)
		(_log.get_or_add(nm, []) as Array).append([g.origin, dt])
		# and in the skeleton's own space: the clips, the look and the springs alone, without its flight
		(_log.get_or_add(nm + " (own)", []) as Array).append([sk.get_bone_global_pose(bi).origin, dt])
	if _frame % _tile_every == 0 and _tiles.size() < 48 and DisplayServer.get_name() != "headless" and not _notiles:
		_grab_tile.call_deferred()


func _grab_tile() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	_tiles.append(img)


func _readout(tag: String) -> void:
	var lines: Array[String] = []
	var dts: Array = []
	for e: Array in _log.get("Body", []):
		dts.append(float(e[1]))
	dts.sort()
	var med_dt: float = dts[dts.size() / 2] if not dts.is_empty() else 0.0
	lines.append("MOTION %s hz=%d frames=%d dt median %.2f ms (%.0f Hz)" % [tag, motion_hz, dts.size(), med_dt * 1000.0, 1.0 / maxf(med_dt, 1e-6)])
	for nm: String in _log:
		var rows: Array = _log[nm]
		var v: Array[float] = []
		var vv: Array[Vector3] = []
		for i in range(1, rows.size()):
			var dt := maxf(float(rows[i][1]), 1e-4)
			var vel: Vector3 = ((rows[i][0] as Vector3) - (rows[i - 1][0] as Vector3)) / dt
			vv.append(vel)
			v.append(vel.length())
		var a: Array[float] = []
		for i in range(1, vv.size()):
			a.append((vv[i] - vv[i - 1]).length() / maxf(float(rows[i + 1][1]), 1e-4))
		var spikes: Array[int] = []
		var steps: Array[int] = []
		for i in a.size():
			var w := a.slice(maxi(0, i - 6), mini(a.size(), i + 7))
			w.sort()
			var med: float = w[w.size() / 2]
			if a[i] > 25.0 and a[i] > 4.0 * maxf(med, 2.0):
				spikes.append(i + 2)
		for i in range(1, v.size() - 1):
			var w := v.slice(maxi(0, i - 6), mini(v.size(), i + 7))
			w.sort()
			var med: float = w[w.size() / 2]
			if med > 0.3 and v[i] < 0.12 * med:
				steps.append(i + 1)
		if nm == "LeftMiddleTip (own)" and OS.get_cmdline_user_args().has("--detail"):
			for i in v.size():
				if v[i] > 8.0:
					lines.append("    f%d v %.1f  %s" % [i + 1, v[i], _events[mini(i + 1, _events.size() - 1)]])
		lines.append("  %-20s v max %5.1f m/s  a max %6.0f m/s^2  spikes %s  repeated frames %s" % [nm, v.max() if not v.is_empty() else 0.0,
			a.max() if not a.is_empty() else 0.0, str(spikes.slice(0, 12)) + ("..." if spikes.size() > 12 else "") + " (%d)" % spikes.size(),
			str(steps.slice(0, 12)) + " (%d)" % steps.size()])
	var marks: Array[String] = []           # where a one-shot starts or ends (the frame, the clip, the blends)
	for i in range(1, _events.size()):
		if _events[i].get_slice(" ", 0).get_slice(":", 1) != _events[i - 1].get_slice(" ", 0).get_slice(":", 1):
			marks.append(_events[i])
	lines.append("  events: " + ", ".join(marks))
	var f := FileAccess.open("%s/motion_%s.txt" % [out, tag], FileAccess.WRITE)
	for l in lines:
		print(l)
		f.store_line(l)
	f.close()


func _strip(tag: String) -> void:
	if _tiles.is_empty():
		return
	var cols := 6
	var rows := int(ceil(float(_tiles.size()) / float(cols)))
	var sheet := Image.create(320 * cols, 180 * rows, false, _tiles[0].get_format())
	for i in _tiles.size():
		sheet.blit_rect(_tiles[i], Rect2i(0, 0, 320, 180), Vector2i((i % cols) * 320, (i / cols) * 180))
	sheet.save_png("%s/motion_%s_strip.png" % [out, tag])
	_n += 1


func _brazier(at: Vector3) -> Node3D:
	var n := Node3D.new()
	(main if world else self).add_child(n)
	at.y = _ground(at.x, at.z)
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
