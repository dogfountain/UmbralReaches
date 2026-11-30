extends Node
## The conversation camera in the real night (30 Nov: audit CAM-1/2/30, core/cine/talk_frame.gd): talks to four villagers on the
## green and to the keep and Hesk at the Kindled Keg, each with the real NPC node (so the frame stages them), and shoots
##   <tag>_<who>_a.png  the speaker's shot (A), once the line is typing
##   <tag>_<who>_b.png  the reverse (B), once the choices are up
##   <tag>_<who>_c.png  0.3 s into the hand-back (a blend from A, a cut from B)
## and prints, per conversation, whether the lens was taken, which shot and which side of the line it stood on.
##   godot --path . res://zz/dialogue_portrait_shot.tscn -- --tag=talk   -> shots/<tag>_<who>_a/b/c.png
## Hard watchdog: quits itself within 150 s. Never writes the save. (Windowed: the frames are the point.)
var main: Node
var tag := "talk"
var t := 0.0
var _ran := false
const VILLAGERS := ["grisel", "hild", "abel", "nan"]
const PATRONS := ["keep", "hesk"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	get_window().size = Vector2i(1600, 900)
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(d: float) -> void:
	Travel._busy = true
	t += d
	if t > 150.0:
		print("TALK_SHOT timeout")
		get_tree().quit(1)
	if not _ran and is_instance_valid(main) and main.has_meta("realm_done") and t > 9.0:
		_ran = true
		_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secs(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderRead.drawn()
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/%s_%s.png" % [tag, n]))
	print("TALK_SHOT ", n)


## Stand the wanderer 1.6 m in front of `npc`, looking past him (so the frame has to turn him), and press interact on it.
func _approach(pl: Node3D, npc: Node3D) -> void:
	var fwd := -npc.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.BACK
	pl.global_position = npc.global_position + fwd * 1.6
	pl.reset_physics_interpolation()
	await Phys.frame(get_tree())
	await _frames(4)


func _report(who: String) -> void:
	var f: TalkFrame = null
	for n: Node in get_tree().current_scene.get_children():
		if n is TalkFrame:
			f = n as TalkFrame
	if f == null:
		print("TALK %s frame=none" % who)
		return
	print("TALK %s lensed=%s mode=%d side=%.0f ok=%s" % [who, f._lensed, f._mode, f._side, str(f._ok)])


func _converse(who: String, ui: CanvasLayer) -> void:
	await _secs(0.6)
	_report(who)
	await _shot(who + "_a")
	var wait := 0.0
	while bool(ui.call("is_open")) and int(ui.call("choice_count")) == 0 and wait < 8.0:
		ui.call("finish_line")
		await _secs(0.25)
		wait += 0.25
	await _secs(1.2)
	_report(who)
	await _shot(who + "_b")
	ui.call("close")                       # as Esc does: the box shuts, then says so (the drivers end their conversation)
	ui.emit_signal(&"closed")
	await _secs(0.3)
	await _shot(who + "_c")
	await _secs(1.2)


func _run() -> void:
	await _frames(30)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var story := get_tree().get_first_node_in_group("story")
	var ui := story.get("ui") as CanvasLayer
	for v: Node in get_tree().get_nodes_in_group("villager"):
		var id := String(v.get("id"))
		if not VILLAGERS.has(id) or not bool(v.call("can_interact")):
			continue
		await _approach(pl, v as Node3D)
		v.call("interact", pl)
		if not bool(ui.call("is_open")):
			print("TALK %s did not open" % id)
			continue
		await _converse("v_" + id, ui)
	for p: Node in get_tree().get_nodes_in_group(Groups.INTERACTABLE):
		var tid := String(p.get("talk_id")) if "talk_id" in p else ""
		if not PATRONS.has(tid):
			continue
		await _approach(pl, p as Node3D)
		p.call("interact", pl)
		if not bool(ui.call("is_open")):
			print("TALK %s did not open" % tid)
			continue
		await _converse("keg_" + tid, ui)
	get_tree().quit(0)
