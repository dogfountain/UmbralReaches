extends Node
## Navigation reach: the one runtime mesh (core/world/realm/realm_nav.gd) connects the road to every place
## the night sends the wanderer or its foes: the boss arenas, the Ossuary's gallery and abbot, the Gloom Surge
## pins, and the way out of the crypt to the Sanctuary.  godot --headless --path . res://zz/nav_reach_test.tscn
## Each path (NavigationServer3D.map_get_path on the shared map) must end within REACH_M of its target.
## Ends: NAVREACH PASS / NAVREACH FAIL n
const REACH_M := 2.5
## [label, from, to]; points are x,z on the ground (y is snapped to the mesh).
const PAIRS: Array = [
	["road to the Thornwarden arena", Vector2(0, 33), Vector2(-129.0, -52.5)],
	["road to the Ossuary gallery seal pin", Vector2(0, 33), Vector2(-53.0, 233.0)],
	["road to the Bone Abbot", Vector2(0, 33), Vector2(-31.0, 227.0)],
	["road to the gallery door (over the stone bridge)", Vector2(0, 33), Vector3(-58.5, 1.0, 232.0)],
	["road to the pit floor (down the gallery stair)", Vector2(0, 33), Vector3(-29.0, -3.2, 226.0)],     # beside the charnel mound (its heap stands on the old point)
	["gallery door to the Sanctuary", Vector3(-58.5, 1.0, 232.0), Vector2(0, 33)],
	["road to the Counting Door", Vector2(0, 33), Vector2(-27.0, 238.0)],
	["road to the west Gloom Surge pin", Vector2(0, 33), Vector2(-288.0, 86.5)],
	["road to the far north-west landmark", Vector2(0, 33), Vector2(-189.5, -169.5)],
	["road to the Thorn seal", Vector2(0, 33), Vector2(-104.0, -35.5)],
	# r37 (the Outer Marches and the Southern Downs): the towns, the two Marches boss gates, the far corners
	["road to Weirford", Vector2(0, 33), Vector2(-303.0, 86.5)],
	["road to the Hierarch's gate (the Siege Lines)", Vector2(0, 33), Vector2(-285.5, 216.56)],
	["road to Saltmarket", Vector2(0, 33), Vector2(321.0, 124.5)],
	["road to the Anchoress's gate (the Anchorholds)", Vector2(0, 33), Vector2(313.0, -196.5)],
	["road to Stillwater", Vector2(0, 33), Vector2(330.0, 61.5)],     # the lake's south shore (realm_layout fire spot): the spread had put the old point (313, 1.5) in the water,
	["road to the Grandmother Oak", Vector2(0, 33), Vector2(-107.0, 265.0)],
	["road to the Empty Plinth's approach", Vector2(0, 33), Vector2(-321.0, -112.5)],
	["road to the plinth valley's camp", Vector2(0, 33), Vector2(-280.5, -169.5)],
]
var fails := 0
var main: Node


func ok(c: bool, what: String) -> void:
	print(("NAVREACH PASS " if c else "NAVREACH FAIL ") + what)
	if not c:
		fails += 1


func _ready() -> void:
	Travel._busy = true
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300000:
		await Phys.frame(get_tree())
		if main.has_meta("realm_done") and bool(RealmNav.info.get("ready", false)):
			break
	for i in 40:
		await get_tree().physics_frame
	t0 = Time.get_ticks_msec()
	while not NavAssist.ready() and Time.get_ticks_msec() - t0 < 90000:
		await get_tree().physics_frame
	ok(NavAssist.ready(), "the nav map is up")
	var map := NavAssist.map
	for pr: Array in PAIRS:
		var a := _snap(_pt(pr[1]))
		var b := _pt(pr[2])
		var path := NavAssist.path(a, b)
		var gap := 1e9
		var end := Vector3.ZERO
		if path.size() >= 1:
			end = path[path.size() - 1]
			gap = Vector2(end.x - b.x, end.z - b.z).length()
		print("NAVREACH probe %s: from %s to %s ends %s gap %.1f m, %d points, closest mesh point %s" % [pr[0], a, b, end, gap, path.size(), NavigationServer3D.map_get_closest_point(map, b)])
		ok(gap <= REACH_M, "%s (ends %.1f m short)" % [pr[0], gap])
	for q: Vector2 in [Vector2(-107.4, 258.6), Vector2(-107.4, 262.0), Vector2(-107.0, 265.0), Vector2(-107.4, 252.0)]:     # the Oak's door, inside it, its middle, outside
		var pa := NavAssist.path(_snap(_pt(Vector2(0, 33))), _pt(q))
		var pe := pa[pa.size() - 1] if pa.size() > 0 else Vector3.ZERO
		print("NAVREACH oak probe %s: ground %s, path ends %s (%.1f m), mesh point %s" % [q, _pt(q), pe, Vector2(pe.x - q.x, pe.z - q.y).length(), NavigationServer3D.map_get_closest_point(map, _pt(q))])
	print("NAVREACH %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _pt(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	return _ground(v as Vector2)


func _ground(v: Vector2) -> Vector3:
	var space := (main as Node3D).get_world_3d().direct_space_state
	return Vector3(v.x, RealmLayout.ground(space, v.x, v.y), v.y)


func _snap(v: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(NavAssist.map, v)
