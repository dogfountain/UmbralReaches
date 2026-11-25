extends Node
## Wave 2's walk check (docs/world_aaa/props_w2_blender.md): once the Realm and the village are built, does the people's walking
## network still get into and out of Weirford's new houses (their doors, steps, floors and rooms are the Blender models'
## collision now)? Reports every Weirford node the network dropped or nudged, every Weirford edge it dropped, the routes in and
## out of each building, and that each indoor stop stands on the model's floor. Headless, through the guard:
##   tools/blender/run_guarded.sh godot --headless --path . res://zz/props_w2_navcheck.tscn
## Prints "W2NAV PASS" or "W2NAV FAIL n"; quits itself when done, on any failure and after DEADLINE seconds.
const DEADLINE := 1500.0
## [from, to]: into each house and back out (the inn's door to its hearth, the smithy's front to its anvil and forge, the
## cottages, the stables, the watch hut, the mill's door)
const ROUTES := [["wf_road_a", "wf_inn_hearth"], ["wf_inn_hearth", "wf_br_ee"], ["wf_smith_front", "wf_anvil"], ["wf_anvil", "wf_hearth"],
	["wf_hearth", "wf_well"], ["wf_cot_b_pre", "wf_cot_b"], ["wf_cot_b", "wf_well"], ["wf_fire_s", "wf_cot_a"], ["wf_cot_a", "wf_stall"],
	["wf_stable_road", "wf_stable_in"], ["wf_stable_in", "wf_fire_n"], ["wf_watch_road", "wf_watch"], ["wf_mill_road", "wf_mill_door"]]
var main: Node
var _t := 0.0
var _done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	_t += delta
	if _done:
		return
	if _t > DEADLINE:
		print("W2NAV FAIL deadline")
		get_tree().quit(1)
		_done = true
		return
	if main == null or not main.has_meta("realm_done"):
		return
	var village := get_tree().root.find_child("Village", true, false)
	if village == null or village.get("nav") == null:
		if _t > DEADLINE * 0.8:
			print("W2NAV FAIL no village nav")
			get_tree().quit(1)
			_done = true
		return
	var nav: Object = village.get("nav")
	if (nav.get("nodes") as Dictionary).is_empty():
		return
	_done = true
	var bad := report(nav, main as Node3D)
	get_tree().quit(0 if bad == 0 else 1)


## The check itself (zz/props_w2_shots.gd runs it too, in its windowed review): prints W2NAV lines, returns the faults.
static func report(nav: Object, world: Node3D) -> int:
	var bad := 0
	for d: String in nav.get("dropped"):
		if d.begins_with("wf_") or d.contains("-wf_"):
			print("W2NAV dropped ", d)
			bad += 1
	for m: String in nav.get("moved"):
		if m.begins_with("wf_"):
			print("W2NAV moved ", m)
	for r: Array in ROUTES:
		var a := String(r[0])
		var b := String(r[1])
		if not nav.call("has", a) or not nav.call("has", b):
			print("W2NAV route %s -> %s: a node is missing" % [a, b])
			bad += 1
			continue
		var path: Array = nav.call("route", a, b)
		if path.is_empty():
			print("W2NAV route %s -> %s: NO PATH" % [a, b])
			bad += 1
		else:
			print("W2NAV route %s -> %s: %d nodes %s" % [a, b, path.size(), " ".join(PackedStringArray(path))])
	# each indoor stop stands on the house model's floor: the walk's node height against a ray down onto the collision there
	var space := world.get_world_3d().direct_space_state
	for id: String in ["wf_inn_in", "wf_inn_hearth", "wf_cot_a", "wf_cot_b", "wf_stable_in", "wf_watch", "wf_anvil", "wf_hearth", "wf_mill_door"]:
		if not nav.call("has", id):
			continue
		var at: Vector3 = nav.call("at", id)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, at + Vector3.DOWN * 1.0, Layers.WORLD))
		var got := float((hit.position as Vector3).y) if not hit.is_empty() else -INF
		var ok := absf(got - at.y) < 0.12
		print("W2NAV floor %s: node %.2f, collision %.2f %s" % [id, at.y, got, "ok" if ok else "OFF"])
		if not ok:
			bad += 1
	print("W2NAV %s" % ("PASS" if bad == 0 else "FAIL %d" % bad))
	return bad
