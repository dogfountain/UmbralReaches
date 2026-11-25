extends Node
## The Blender flora in the night, in still air and then in a gale (docs/world_aaa/flora_blender.md, capture list):
##   tools/run_capture.sh godot --path . res://zz/flora_wind_shots.tscn -- --out=<dir>
## Three places by their trees (RealmFlora.trees): a meadow by Hearthward, the Thornwood (old forest), the Hollow Fen. At each, two frames
## 0.4 s apart in the clear night's wind (0.2), then the director forces a gale at the camera and, once the eased wind has risen
## (8 s), two more: <out>/<place>_calm_a.png, _calm_b.png, _gale_a.png, _gale_b.png, and _gale_still.png with the foliage's wind globals held at zero for a frame (what the gale's sky, light and particles do with the wind taken out). Prints the eased wind (WxState) each frame
## taken. Quits itself when done, or after 480 s whatever happened (a world that never finishes building ends the run).
const WxState := preload("res://core/weather/wx_state.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")

## place -> [region id, tree species wanted, ring from the region's centre (m)]
const PLACES := [["meadow", "hearth", ["birch", "oak", "sapling"], Vector2(30.0, 90.0)], ["oldforest", "thornwood", ["oak"], Vector2(0.0, 80.0)],
	["fen", "fen", ["willow"], Vector2(0.0, 90.0)]]

var out := "/tmp"
var t := 0.0
var cam: Camera3D
var step := -1
var wait := 0.0
var plan: Array = []                  ## [place, phase, frame]
var views := {}                       ## place -> [cam pos, look at]
var director: Node


func _ready() -> void:
	get_window().size = Vector2i(1600, 1000)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	t += delta
	if t > 480.0:
		print("FLORA_WIND timeout")
		_quit()
		return
	Phys.drive(_frame_step, delta)


func _frame_step(d: float) -> void:
	var main := get_tree().root.get_node_or_null("Main") as Node3D
	if cam == null:
		if main == null or main.get_node_or_null("RealmFlora") == null or t < 10.0:
			return
		for n in get_tree().get_nodes_in_group(Groups.ENEMY):
			(n as Node).queue_free()
		for c in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(c as CanvasLayer).visible = false
		var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		if p:
			p.visible = false
		for n in get_tree().root.find_children("*", "Node", true, false):
			var s := n.get_script() as Script
			if s != null and s.resource_path.ends_with("weather_director.gd"):
				director = n
		_pick_views(main)
		cam = Camera3D.new()
		cam.fov = 62.0
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		get_tree().root.add_child(cam)
		cam.current = true
		for pl: Array in PLACES:
			if views.has(pl[0]):
				for ph in ["calm", "gale"]:
					for f in ["a", "b"]:
						plan.append([pl[0], ph, f])
				# (diagnostic: the gale's sky and particles as they are, the foliage's wind globals held at zero for a frame)
				plan.append([pl[0], "gale", "still"])
		_next()
		return
	wait -= d
	if wait > 0.0:
		return
	var e: Array = plan[step]
	var path := out.path_join("%s_%s_%s.png" % e)
	get_viewport().get_texture().get_image().save_png(path)
	print("FLORA_WIND %s wind %.2f shear %.2f gale %.2f fps %d draws %d prims %d" % [path.get_file(), WxState.strength, WxState.shear, WxState.gale,
		Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	_next()


func _pick_views(main: Node3D) -> void:
	var space := main.get_world_3d().direct_space_state
	for pl: Array in PLACES:
		var reg := {}
		for r: Dictionary in RealmLayout.REGIONS:
			if r.id == pl[1]:
				reg = r
		if reg.is_empty():
			continue
		var c: Vector2 = (reg.rect as Rect2).get_center() if reg.has("rect") else reg.c
		var best: Array = []
		var bd := INF
		for tr: Array in Flora.trees:
			var id := String(tr[1])
			if not id.substr(0, id.rfind("_")) in pl[2]:
				continue
			var b: Vector3 = tr[0]
			var dist := Vector2(b.x, b.z).distance_to(c)
			var ring: Vector2 = pl[3]
			if dist < ring.x or dist > ring.y:
				continue
			if dist < bd:
				bd = dist
				best = tr
		if best.is_empty():
			print("FLORA_WIND no tree for ", pl[0])
			continue
		var base: Vector3 = best[0]
		var h := float(best[3])
		var away := Vector2(base.x, base.z) - c
		away = away.normalized() if away.length() > 0.1 else Vector2(1, 0)
		var cxz := Vector2(base.x, base.z) + away.rotated(0.7) * (h * 0.65 + 6.0)
		var y := RealmLayout.ground(space, cxz.x, cxz.y)
		views[pl[0]] = [Vector3(cxz.x, y + 1.7, cxz.y), base + Vector3(0, h * 0.4, 0)]
		print("FLORA_WIND view ", pl[0], " tree ", best[1], " at ", base)


func _next() -> void:
	step += 1
	if step >= plan.size():
		print("FLORA_WIND done")
		_quit()
		return
	var e: Array = plan[step]
	var v: Array = views[e[0]]
	var first_of_place: bool = e[1] == "calm" and e[2] == "a"
	if first_of_place:
		cam.look_at_from_position(v[0], v[1])
		cam.reset_physics_interpolation()
		if director != null:
			(director.get("events") as Array).clear()          # still air: no event over the camera
		wait = 10.0                                         # (the last place's gale eases out: ~3 s time constant)
	elif e[1] == "gale" and e[2] == "a":
		if director != null:
			director.call("force", "gale")
		wait = 8.0
	elif e[2] == "still":
		for g: StringName in [&"wind_strength", &"wind_turbulence", &"wx_shear"]:
			RenderingServer.global_shader_parameter_set(g, 0.0)      # (the weather writes them again when they next move)
		wait = 0.05
	else:
		wait = 0.4


func _quit() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	OS.kill(OS.get_process_id())
