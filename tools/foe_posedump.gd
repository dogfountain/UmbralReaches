extends Node3D
## The poses the foe models are fitted to (tools/blender/aaa_foes/_clear.py): spawns each foe with its own script, drives its
## ClipRig in real time (the clips and the posture layers: crouch, hunch) and, at twelve moments (idle, walk, windup, strike,
## hit, stagger, death), writes every bone's skinning matrix (posed global * rest global inverse, skeleton space, glTF axes)
## to <kind>.json. tools/blender/aaa_foes/poses/<kind>.json is that file cut to the bones a robe or an apron needs.
##   godot --headless --path . res://tools/foe_posedump.tscn -- --out=DIR --jobs=chanter,tollman
var out := "/tmp/fbpose"
var jobs := PackedStringArray()
var foe: Enemy
var rig: Node
var vel := Vector3.ZERO
var moving := false
var boss := false
var rec := {}


func _ready() -> void:
	Travel._busy = true
	get_tree().create_timer(900.0, true, false, true).timeout.connect(_timed_out, CONNECT_ONE_SHOT)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--jobs="):
			jobs = a.trim_prefix("--jobs=").split(",", false)
	DirAccess.make_dir_recursive_absolute(out)
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(300, 1, 300)
	cs.shape = bs
	cs.position.y = -0.5
	ground.add_child(cs)
	add_child(ground)
	await get_tree().process_frame
	for k in jobs:
		if not _spawn(k):
			continue
		rec = {}
		await _run(k)
		var f := FileAccess.open(out.path_join(k + ".json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(rec))
		f.close()
		print("FBPOSE wrote ", k)
		foe.queue_free()
		foe = null
		await get_tree().process_frame
		await get_tree().process_frame
	print("FBPOSE ALL done")
	get_tree().quit()


func _spawn(k: String) -> bool:
	var path := "res://core/enemy/%s.gd" % k
	if not ResourceLoader.exists(path):
		push_warning("no kind " + k)
		return false
	foe = (load(path) as GDScript).new() as Enemy
	foe.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(foe)
	foe.global_position = Vector3.ZERO
	foe.set_physics_process(false)
	foe.set_process(false)
	for sk: Node in foe.find_children("*", "Skeleton3D", true, false):
		sk.process_mode = Node.PROCESS_MODE_ALWAYS
	rig = foe._rig
	if "_rig_y" in foe:
		rig.position.y = foe.get("_rig_y")
	return rig != null


func _play_for(secs: float) -> void:
	var acc := 0.0
	while acc < secs:
		await get_tree().process_frame
		var d := 1.0 / 60.0
		acc += d
		if moving:
			foe.position += vel * d
		rig.animate(vel if moving else Vector3.ZERO, true, d)


func _dump(sample: String) -> void:
	var sk := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var names := []
	var mats := []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
		var m := sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()
		var b := m.basis
		mats.append([b.x.x, b.y.x, b.z.x, b.x.y, b.y.y, b.z.y, b.x.z, b.y.z, b.z.z, m.origin.x, m.origin.y, m.origin.z])
	rec["bones"] = names
	if not rec.has("s"):
		rec["s"] = {}
	rec["s"][sample] = mats
	rec["root"] = [foe.global_position.x, foe.global_position.y, foe.global_position.z]


func _run(k: String) -> void:
	var r := rig
	var walk_v := 1.2 if not boss else 1.0
	moving = false
	await _play_for(1.0)
	await _dump("idle_a")
	await _play_for(2.4)
	await _dump("idle_b")
	moving = true
	vel = Vector3(0, 0, -walk_v)
	await _play_for(2.0)
	await _dump("walk_a")
	await _play_for(0.37)
	await _dump("walk_b")
	await _play_for(0.37)
	await _dump("walk_c")
	moving = false
	vel = Vector3.ZERO
	await _play_for(1.2)
	r.call("telegraph", 1.2 if boss else 0.42)
	await _play_for(0.9 if boss else 0.38)
	await _dump("windup")
	r.call("strike")
	await _play_for(0.15 if boss else 0.2)
	await _dump("strike")
	await _play_for(0.25)
	await _dump("strike_b")
	await _play_for(1.2)
	r.call("stagger")
	await _play_for(0.32)
	await _dump("stagger")
	await _play_for(1.2)
	if boss:
		r.call("howl", 2.0)
		await _play_for(0.9)
		await _dump("howl")
		await _play_for(1.6)
	else:
		r.call("flinch", 0.9, 1.0)
		await _play_for(0.15)
		await _dump("hit")
		await _play_for(0.8)
	if boss:
		r.call("collapse", false)
	else:
		r.call("collapse")
	await _play_for(0.7)
	await _dump("death_a")
	await _play_for(1.8)
	await _dump("death_b")
	print("FBPOSE ran ", k)


func _timed_out() -> void:
	push_error("fbpose: timed out")
	get_tree().quit(1)
