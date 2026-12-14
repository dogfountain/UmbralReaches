extends Node
## Stills from the PLAYER'S OWN VIEW while he walks (14 Dec: the "horizontal line of light in front of me when I walk" check;
## Luke: judge it as a player's view, not from placed eyes). Boots world/main.tscn, sets the wanderer on the land, turns him to
## face the target and drives him forward (Player._debug_drive: no input needed); the follow camera, the lantern and the grade
## are the game's own (only the HUD's CanvasLayers are hidden). A still every second from the 3rd.
##   tools/run_capture.sh godot --path . res://tools/walk_shot.tscn -- --walk=<name>:<x>:<z>:<tx>:<tz>[:<canopy_k>][,...] [--tag=a]
##       [--canopy=<k>] (NightAir.canopy_k: 0 = no canopy haze, an A/B) [--sprint] [--shots=n]
## Output: shots/walk_<tag>_<name>_<i>.png. Quits when done.

var main: Node
var p: Player
var walks: Array = []                   ## [name, start Vector2, target Vector2]
var tag := "a"
var canopy := -1.0
var sprint := false
var n_shots := 4
var _wi := -1
var _t := 0.0
var _shot := 0
var _ready_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--canopy="):
			canopy = float(a.trim_prefix("--canopy="))
		elif a == "--sprint":
			sprint = true
		elif a.begins_with("--shots="):
			n_shots = int(a.trim_prefix("--shots="))
		elif a.begins_with("--walk="):
			for w in a.trim_prefix("--walk=").split(","):
				var b := w.split(":")
				walks.append([b[0], Vector2(float(b[1]), float(b[2])), Vector2(float(b[3]), float(b[4])), float(b[5]) if b.size() > 5 else -1.0])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _physics_process(delta: float) -> void:
	if p == null:
		p = get_tree().get_first_node_in_group(Groups.PLAYER) as Player
		return
	if _wi < 0:
		if not main.has_meta("realm_done"):
			return
		_ready_t += delta
		if _ready_t < 8.0:                       # the cover lifts and the stream settles
			return
		_next()
		return
	var w: Array = walks[_wi]
	var to := Vector3((w[2] as Vector2).x, p.global_position.y, (w[2] as Vector2).y) - p.global_position
	to.y = 0.0
	p.set("_debug_drive", true)
	p.set("_debug_sprint", sprint)
	p.set("_debug_wish", to.normalized() if to.length() > 1.0 else Vector3.ZERO)


func _process(delta: float) -> void:
	if _wi < 0 or _wi >= walks.size():
		return
	for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = cl.name == &"Grade"
	_t += delta
	if _t < 3.0 + float(_shot):
		return
	var w: Array = walks[_wi]
	var path := "res://shots/walk_%s_%s_%d.png" % [tag, w[0], _shot]
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	print("WALK_SHOT saved %s at %s cam %s" % [path, p.global_position.snapped(Vector3.ONE * 0.1), get_viewport().get_camera_3d().global_position.snapped(Vector3.ONE * 0.1)])
	_shot += 1
	if _shot >= n_shots:
		_next()


func _next() -> void:
	_wi += 1
	_shot = 0
	_t = 0.0
	if _wi >= walks.size():
		p.set("_debug_drive", false)
		print("WALK_SHOT done")
		get_tree().quit()
		return
	var w: Array = walks[_wi]
	var k := float(w[3]) if float(w[3]) >= 0.0 else (canopy if canopy >= 0.0 else 1.0)
	var air := main.find_child("NightAir", true, false)
	if air != null:
		air.set("canopy_k", k)
	var s: Vector2 = w[1]
	var g: Vector2 = w[2]
	var space := p.get_world_3d().direct_space_state
	p.teleport(Vector3(s.x, RealmLayout.ground(space, s.x, s.y) + 0.1, s.y))
	var d := Vector3(g.x - s.x, 0.0, g.y - s.y).normalized()
	p.set("_yaw", atan2(-d.x, -d.z))           # Player: wish = Basis(UP, _yaw) * (0, 0, -1) forward
	print("WALK_SHOT walk %s from %s toward %s canopy_k %.2f" % [w[0], s, g, k])
