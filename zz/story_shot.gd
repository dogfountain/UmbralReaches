extends Node
## In-game NPC renders with the colour grade ON (tools/spot_shot hides every CanvasLayer, the grade
## too): godot --path . res://zz/story_shot.tscn -- --at=x,y,z --look=x,y,z --name=n [--times=9,10]
##   [--keep=x] parks the keep at x (behind the counter) for the frames.
##   [--hands=Patron0:r:tq,Keep:r:ofr,...] after the load, one still per entry 2 s apart, the camera 0.4 m from that NPC's
##   fist (r / l) and following it: front, side, top, tq, below, obk, ofr as zz/story_studio.gd's h_ views. -> story_<name>_<i>.png
## Exits with OS.kill so nothing saves (the real save is never written by a render).
var t := 0.0
var cam: Camera3D
var at := Vector3.ZERO
var look := Vector3.FORWARD
var nm := "story"
var keep_x := INF
var times: Array[float] = [12.0]
var ti := 0
var hands: Array[String] = []
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.split("=")
		if v.size() < 2: continue
		var p := v[1].split(",")
		match v[0]:
			"--at": at = Vector3(float(p[0]), float(p[1]), float(p[2]))
			"--look": look = Vector3(float(p[0]), float(p[1]), float(p[2]))
			"--name": nm = v[1]
			"--keep": keep_x = float(v[1])
			"--hands":
				for x in v[1].split(","): hands.append(x)
			"--times":
				times.clear()
				for x in p: times.append(float(x))
	get_window().size = Vector2i(1600, 1000)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var main: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
func _process(d: float) -> void:
	t += d
	if t > 8.0 and cam == null:
		for n in get_tree().get_nodes_in_group(Groups.ENEMY): (n as Node).queue_free()
		for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if String(c.name) != "Grade":
				(c as CanvasLayer).visible = false
		cam = Camera3D.new(); cam.fov = 60.0; cam.far = 400.0
		get_tree().root.add_child(cam); cam.current = true
		cam.global_position = at; cam.look_at(look)
	if cam != null and not hands.is_empty():
		var i := clampi(int((t - 9.0) / 2.0), 0, hands.size() - 1)
		_aim(hands[i])
		if t > 10.5 + 2.0 * float(ti) and ti < hands.size():
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/story_%s_%d_%s.png" % [nm, ti, hands[ti].replace(":", "_")]))
			ti += 1
		if ti >= hands.size():
			print("STORY SHOT saved ", nm)
			OS.kill(OS.get_process_id())
		return
	if cam != null and keep_x < INF:
		var k := get_tree().get_first_node_in_group("keep") as Node3D
		if k:
			k.set("_goal_x", keep_x)
			k.set("_task_len", 999.0)
	if cam != null and ti < times.size() and t > times[ti]:
		var suffix := "" if times.size() == 1 else "_%d" % ti
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/story_%s%s.png" % [nm, suffix]))
		ti += 1
	if ti >= times.size():
		print("STORY SHOT saved ", nm)
		OS.kill(OS.get_process_id())



## The camera 0.4 m from an NPC's fist ("Patron3:r:tq"), as zz/story_studio.gd _hand_view.
func _aim(spec: String) -> void:
	var p := spec.split(":")
	var n := get_tree().root.find_child(p[0], true, false)
	if n == null or n.get("rig") == null:
		return
	var r: DwarfRig = n.get("rig")
	var side := 0 if p[1] == "r" else 1
	var hb := DwarfRig.B_HAND_R if side == 0 else DwarfRig.B_HAND_L
	var f: Dictionary = r.fist[side]
	var at := r.carry(hb, ((f.top as Vector3) + (f.bot as Vector3)) * 0.5) if not f.is_empty() else r.carry(hb, r.rests[hb])
	var aim := r.to_global(at)
	var out := r.global_basis * Vector3(1 if side == 0 else -1, 0, 0)
	var front := r.global_basis * Vector3(0, 0, -1)
	var dir: Vector3 = {"front": front + Vector3.UP * 0.1, "side": out + Vector3.UP * 0.07, "top": Vector3.UP + front * 0.1,
		"tq": front + out + Vector3.UP * 0.6, "below": Vector3.DOWN + front * 0.6, "obk": out + Vector3.UP * 0.4 - front * 0.4,
		"ofr": out + Vector3.UP * 0.3 + front * 0.5, "bk": Vector3.UP * 0.3 - front}.get(p[2], front)
	cam.global_position = aim + dir.normalized() * 0.4
	cam.look_at(aim)
