extends Node3D
## An AAA boss (docs/world_aaa/bosses_aaa.md) in a night studio, for review stills (windowed, through tools/run_capture.sh):
##   tools/run_capture.sh godot --path . res://zz/boss_aaa_shots.tscn -- --kind=bone_abbot --out=<dir> [--plan=idle:1.0,strike:0.14,...]
##       [--close=Head [--dist=0.9]]   four views round that bone (front, both three-quarters, profile) instead of the wide and close pair
##       [--jobs=bone_abbot,bone_abbot@Head:0.9,anchoress]   many bosses and close-ups in this one process: each job is kind[@Bone[:dist]]
##                        (the first --kind, --close and --dist are replaced by the job's; files are named <kind>[_<Bone>]_<step>_<clip>_<view>)
## Each plan step plays a clip (the shared calls for idle/walk/windup/strike/stagger/howl/death, ClipRig.boss_move for the
## boss's own) and saves a frame that many seconds into it, from a 3/4 front camera and a close one. Never writes the save.
const Studio := preload("res://zz/combat_studio.gd")
var kind := "bone_abbot"
var out := "/tmp/boss_aaa"
var plan: Array = [["idle", 1.5], ["windup", 0.9], ["strike", 0.15], ["stagger", 0.3], ["howl", 0.9], ["walk", 0.5]]
var cur: Enemy
var cam: Camera3D
var step := -1
var t := 0.0
var shot := false
var warm := 0.0
var close := ""
var dist := 0.9
var jobs := PackedStringArray()
var shooting := false          ## the views of a step are being saved: the plan waits
var stem := ""                 ## the files' first name: the kind, and the bone a close-up is on


func _ready() -> void:
	Travel._busy = true
	get_window().size = Vector2i(1280, 720)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="):
			kind = a.trim_prefix("--kind=")
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--close="):
			close = a.trim_prefix("--close=")
		elif a.begins_with("--dist="):
			dist = float(a.trim_prefix("--dist="))
		elif a.begins_with("--jobs="):
			jobs = a.trim_prefix("--jobs=").split(",", false)
		elif a.begins_with("--plan="):
			plan.clear()
			for it in a.trim_prefix("--plan=").split(","):
				plan.append([it.get_slice(":", 0), float(it.get_slice(":", 1))])
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.025, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.28, 0.34, 0.55)
	e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.ssao_enabled = true
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.light_energy = 0.9
	moon.rotation = Vector3(-0.8, 0.7, 0)
	moon.shadow_enabled = true
	add_child(moon)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.55, 0.25)
	fire.light_energy = 1.6
	fire.omni_range = 22.0
	fire.position = Vector3(-6, 3.0, 5)
	add_child(fire)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.1, 0.1, 0.12)
	fm.roughness = 0.95
	pm.material = fm
	floor_mi.mesh = pm
	add_child(floor_mi)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(120, 1, 120)
	cs.shape = bs
	cs.position.y = -0.5
	body.add_child(cs)
	add_child(body)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	if not _spawn():
		return


## The next job's boss: kind[@Bone[:dist]], the plan from its start. False (the capture quits) when the kind is not one.
func _spawn() -> bool:
	if not jobs.is_empty():
		var j: String = jobs[0]
		jobs.remove_at(0)
		var kb := j.get_slice("@", 0)
		kind = kb
		close = j.get_slice("@", 1).get_slice(":", 0) if "@" in j else ""
		if "@" in j and ":" in j:
			dist = float(j.get_slice(":", 1))
	stem = kind + ("_" + close if close != "" else "")
	step = -1
	t = 0.0
	shot = false
	warm = 0.0
	if not Studio.KINDS.has(kind):
		push_error("boss_aaa_shots: no kind %s" % kind)
		get_tree().quit(1)
		return false
	cur = (load(Studio.KINDS[kind]) as GDScript).new() as Enemy
	if cur == null:
		push_error("boss_aaa_shots: %s is not an Enemy" % kind)
		get_tree().quit(1)
		return false
	add_child(cur)
	cur.global_position = Vector3.ZERO
	cur.sleep()
	if cur._hp_bar:
		cur._hp_bar.visible = false
	for sk: Node in cur.find_children("*", "Skeleton3D", true, false):
		sk.process_mode = Node.PROCESS_MODE_ALWAYS
	return true


func _start(nm: String) -> void:
	var r := cur._rig
	match nm:
		"idle", "walk":
			pass
		"springs_off", "springs_on":            # the cloth's springs off or on (to tell the clip from the springs in a still)
			for sb: Node in cur.find_children("*", "SpringBoneSimulator3D", true, false):
				(sb as SpringBoneSimulator3D).active = nm == "springs_on"
		"windup":
			r.call("telegraph", 1.2)
		"strike":
			r.call("telegraph", 0.3)
			r.call("strike")
		"stagger":
			r.call("stagger")
		"howl":
			r.call("howl", 2.0)
		"death":
			r.call("collapse", false)
		_:
			r.call("boss_move", StringName(nm), 0.0)


func _process(d: float) -> void:
	warm += d
	# never hangs: a missing boss or a step that never lands quits (the plan's own time plus 30 s)
	var budget := 30.0
	for it: Array in plan:
		budget += float(it[1]) + 1.0
	if shooting:
		return
	if cur == null or not is_instance_valid(cur) or warm > budget:
		push_error("boss_aaa_shots: %s quit early (boss gone or over %.0f s)" % [kind, budget])
		get_tree().quit(1)
		return
	var h := maxf(cur.hp_bar_y, 1.0)
	var look := Vector3(0, h * 0.5, 0)
	var v := Vector3.ZERO
	if step >= 0 and step < plan.size() and String(plan[step][0]) == "walk":
		v = -cur.global_basis.z * cur.walk_speed * 0.5
	cur._rig.animate(v, true, d)
	if warm < 1.5:
		cam.global_position = look + Vector3(0.6, 0.15, -1.0).normalized() * (h * 1.9 + 2.0)
		cam.look_at(look)
		return
	if step < 0 or t >= float(plan[step][1]) + 0.05:
		if step >= 0 and not shot:
			pass
		step += 1
		if step >= plan.size():
			if jobs.is_empty():
				get_tree().quit()
			else:
				shooting = true
				cur.queue_free()
				cur = null
				await get_tree().process_frame
				_spawn()
				shooting = false
			return
		t = 0.0
		shot = false
		_start(String(plan[step][0]))
	t += d
	if not shot and t >= float(plan[step][1]):
		shot = true
		var views: Array = [["wide", Vector3(0.6, 0.15, -1.0), h * 1.9 + 2.0, 0.5], ["close", Vector3(0.35, 0.05, -1.0), h * 0.75 + 1.0, 0.78]]
		if close != "":
			views = []
			for side: Array in [["front", 0.0], ["q34l", 40.0], ["q34r", -40.0], ["side", 90.0]]:
				views.append([side[0], Vector3(sin(deg_to_rad(side[1])), 0.1, -cos(deg_to_rad(side[1]))), dist, _bone_at(close)])
		shooting = true
		for view in views:
			var at: Vector3 = view[3] if view[3] is Vector3 else Vector3(0, h * float(view[3]), 0)
			cam.global_position = at + (view[1] as Vector3).normalized() * float(view[2])
			cam.look_at(at)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("%s_%02d_%s_%s.png" % [stem, step, plan[step][0], view[0]]))
		shooting = false
		print("AAASHOT ", kind, " ", plan[step][0], " at ", plan[step][1])


## Where the bone `nm` of the boss's model is now, in the world.
func _bone_at(nm: String) -> Vector3:
	var sk := cur._rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var i := sk.find_bone(nm)
	return sk.global_transform * sk.get_bone_global_pose(i).origin if i >= 0 else Vector3(0, 1.0, 0)
