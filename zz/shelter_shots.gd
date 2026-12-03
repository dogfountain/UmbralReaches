extends Node
## Stills for the rain's shelter (core/weather/shelter.gd) in the real night: the wanderer stood at a spot, a free camera at another
## (the weather's camera ray and drawn drops follow it), held while the weather settles. Windowed:
##   tools/run_capture.sh godot --path . res://zz/shelter_shots.tscn -- --life-weather=storm --out=<dir>
##       --shot=name:px:pz:cx:cy:cz:tx:ty:tz ...   (him at px,pz on the ground; camera and look-at: x, metres over the ground, z)
## -> <out>/<name>.png, and SHELTER_SHOT lines: his cover, the camera's sky.
const WxState := preload("res://core/weather/wx_state.gd")
const HOLD := 9.0

var main: Node
var p: Player
var cam: Camera3D
var out := "/tmp"
var shots: Array = []
var i := -1
var t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--shot="):
			shots.append(a.trim_prefix("--shot=").split(":"))
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 800)
	Settings.cinematics = false
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _g(x: float, z: float) -> float:
	var sp := (main as Node3D).get_world_3d().direct_space_state
	var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -200, z), Layers.WORLD))
	return (h.position as Vector3).y if not h.is_empty() else 0.0


func _process(delta: float) -> void:
	Phys.drive(_step, delta)              # (the step rays the world: with physics on its own thread, in the physics window)


func _step(d: float) -> void:
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if not main.has_meta("realm_done"):
		return
	t += d
	if cam == null:
		for n in get_tree().get_nodes_in_group(Groups.ENEMY):
			(n as Node).queue_free()
		for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(c as CanvasLayer).visible = false
		cam = Camera3D.new()
		cam.fov = 70.0
		get_tree().root.add_child(cam)
		t = HOLD
	if i >= 0:
		_pose(shots[i])
	if t < HOLD:
		return
	if i >= 0:
		var s: PackedStringArray = shots[i]
		get_viewport().get_texture().get_image().save_png(out.path_join(s[0] + ".png"))
		var wx := get_tree().root.find_child("Weather", true, false)
		print("SHELTER_SHOT %s cover %.2f sky %.2f" % [s[0], WxState.cover, float(wx.get("sky")) if wx else -1.0])
	i += 1
	t = 0.0
	if i >= shots.size():
		print("SHELTER_SHOT done")
		get_tree().quit()


func _pose(s: PackedStringArray) -> void:
	var px := float(s[1])
	var pz := float(s[2])
	p.global_position = Vector3(px, _g(px, pz) + 0.05, pz)
	p.velocity = Vector3.ZERO
	var cx := float(s[3])
	var cz := float(s[5])
	cam.global_position = Vector3(cx, _g(cx, cz) + float(s[4]), cz)
	var tx := float(s[6])
	var tz := float(s[8])
	cam.look_at(Vector3(tx, _g(tx, tz) + float(s[7]), tz))
	if not cam.current:
		cam.make_current()
