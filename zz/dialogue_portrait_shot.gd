extends Node
## The conversation camera in the real night (30 Nov: audit CAM-1/2/30, core/cine/talk_frame.gd): talks to four villagers on the
## green and to the keep and Hesk at the Kindled Keg, each with the real NPC node (so the frame stages them), and shoots
##   <tag>_<who>_a.png  the speaker's shot (A), once the line is typing
##   <tag>_<who>_b.png  the reverse (B), once the choices are up
##   <tag>_<who>_c.png  0.3 s into the hand-back (a blend from A, a cut from B)
## and prints, per conversation, whether the lens was taken, which shot and which side of the line it stood on.
##   godot --path . res://zz/dialogue_portrait_shot.tscn -- --tag=talk   -> shots/<tag>_<who>_a/b/c.png
##   --who=fennick,hild   only these villagers (default the four below); --dist=0.6 stand that far off (default 1.6: W102's
##   too-close stance at 0.6); --no-shots (timing runs); --face a close-up of the speaker (W104); --fps=S also time S seconds of frames inside each conversation ("TALK_FPS", W101)
## Hard watchdog: quits itself within 400 s. Never writes the save. (Windowed: the frames are the point.)
var main: Node
var tag := "talk"
var t := 0.0
var _ran := false
var VILLAGERS := ["grisel", "hild", "abel", "nan"]
var _dist := 1.6
var _fps_s := 0.0
const PATRONS := ["keep", "hesk"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
		elif a.begins_with("--who="):
			VILLAGERS = Array(a.trim_prefix("--who=").split(","))
		elif a.begins_with("--dist="):
			_dist = float(a.trim_prefix("--dist="))
		elif a.begins_with("--fps="):
			_fps_s = float(a.trim_prefix("--fps="))
			Engine.max_fps = 0                     # (timing: uncapped, vsync off, in memory only: what a frame costs, not the display's pace)
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(1600, 900)
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(d: float) -> void:
	Travel._busy = true
	t += d
	if t > 400.0:
		print("TALK_SHOT timeout")
		get_tree().quit(1)
	if not _ran and is_instance_valid(main) and main.has_meta("realm_done") and t > 9.0 \
			and (get_tree().get_first_node_in_group(&"opening_shot") == null or t > 120.0):      # (after the opening shot: its bars are not the talk's)
		_ran = true
		_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secs(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	if "--no-shots" in OS.get_cmdline_user_args():
		return                             # (a timing run: no frame read back, so the project's own render thread model)
	await RenderRead.drawn()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/%s_%s.png" % [tag, n]))
	print("TALK_SHOT ", n)


## Stand the wanderer 1.6 m in front of `npc`, looking past him (so the frame has to turn him), and press interact on it.
func _approach(pl: Node3D, npc: Node3D) -> void:
	var fwd := -npc.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.BACK
	pl.global_position = npc.global_position + fwd * _dist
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
	print("TALK %s lensed=%s mode=%d side=%.0f ok=%s crowd=%s" % [who, f._lensed, f._mode, f._side, str(f._ok), str(f._crowd)])


func _time(who: String) -> void:
	var ts := PackedFloat32Array()
	var proc := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(_fps_s * 1e6):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ts.append((now - last) / 1000.0)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		last = now
	var sum := 0.0
	var worst := 0.0
	for x in ts:
		sum += x
		worst = maxf(worst, x)
	print("TALK_FPS %s frames %d mean %.2f ms (%.0f fps) worst %.1f ms process %.2f ms" % [who, ts.size(), sum / ts.size(), 1000.0 * ts.size() / sum, worst, proc / ts.size()])


## --face: a close-up of the speaker's face (W104), from 0.55 m in front of the eyes, a 30 degree lens, then the view goes back.
func _face_shot(who: String) -> void:
	var f: TalkFrame = null
	for n: Node in get_tree().current_scene.get_children():
		if n is TalkFrame:
			f = n as TalkFrame
	if f == null or not is_instance_valid(f._npc):
		return
	var npc := f._npc as Node3D
	var eye := npc.global_position + Vector3.UP * float(npc.get_meta(&"cine_eye", 1.35))
	var was := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.05
	get_tree().current_scene.add_child(cam)
	var fw := -npc.global_basis.z
	fw.y = 0.0
	cam.global_position = eye + fw.normalized() * 0.75 - Vector3.UP * 0.05
	cam.look_at(eye - Vector3.UP * 0.2)
	cam.current = true
	await _secs(0.3)
	await _shot(who + "_face")
	var fw2 := (fw.normalized() + npc.global_basis.x * 0.7).normalized()
	cam.global_position = eye + fw2 * 0.75 - Vector3.UP * 0.05
	cam.look_at(eye - Vector3.UP * 0.2)
	await _secs(0.2)
	await _shot(who + "_face34")
	if was != null:
		was.current = true
	cam.queue_free()


func _converse(who: String, ui: CanvasLayer) -> void:
	await _secs(0.6)
	_report(who)
	var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	var npc_at: Variant = null
	for f: Node in get_tree().current_scene.get_children():
		if f is TalkFrame and is_instance_valid(f._npc):
			npc_at = (f._npc as Node3D).global_position
	if npc_at != null:
		var g: Vector3 = pl.global_position - (npc_at as Vector3)
		print("TALK %s gap %.2f m" % [who, Vector2(g.x, g.z).length()])
	await _shot(who + "_a")
	if _fps_s > 0.0:
		await _time(who + " talking")
		# A/B (W101): the portrait square's viewport drawing as it did before 2 Dec (on, hidden, under the conversation camera)
		var vp: Variant = ui.get("_vp")
		if vp is SubViewport:
			(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
			await _time(who + " talking, portrait viewport drawing (as before)")
			(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	var wait := 0.0
	while bool(ui.call("is_open")) and int(ui.call("choice_count")) == 0 and wait < 8.0:
		ui.call("finish_line")
		await _secs(0.25)
		wait += 0.25
	await _secs(1.2)
	_report(who)
	await _shot(who + "_b")
	if "--face" in OS.get_cmdline_user_args() and npc_at != null:
		await _face_shot(who)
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
		if _fps_s > 0.0:
			await _time("v_" + id + " standing")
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
