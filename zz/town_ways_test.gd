extends Node
## The towns' plans against the ways, on the data alone (a town is moved whole, a way point by point: the spread of 24 Nov left Lastlight's
## road in the wall beside its gate, a rick and a net frame on reed_ford, a hut on the Pilgrims' Road, and six yard props quietly left out):
##   solids    no planned building, wall or prop of the reach towns, Weirford or the White Pans' yards stands on a way
##   doorways  the ways go through the middle of Lastlight's gates and postern and over Reedholm's footbridge
##   clutter   every yard prop and works prop is far enough from a way to be built at all
##   walks     no small solid of a town stands on one of its people's walks
##   godot --headless --path . res://zz/town_ways_test.tscn

const Plan := preload("res://core/world/realm/reach_towns_plan.gd")
const Towns := preload("res://core/world/realm/reach_towns.gd")
const Boxes := preload("res://core/world/realm/reach_towns_boxes.gd")
const Dress := preload("res://core/world/realm/reach_towns_dress.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const West := preload("res://core/world/realm/realm_pois_west_marches.gd")
const VERGE := 0.25                      ## m of a way's edge a solid may lean over (its wear is ragged there)
const OPEN := ["RH_Bridge", "LL_EastGate", "LL_RoadGate", "LL_Postern"]     ## a way runs through these (doorways below)

var bad := 0


func _ready() -> void:
	var map: Dictionary = (Boxes as Script).get_script_constant_map()
	var small: Array = []                   # [kind, corners] of what is not a house: the walks go round it
	for pc: Array in Towns._pieces():
		var kind := String(pc[1])
		if kind in OPEN:
			continue
		var at := Vector2(float(pc[2]), float(pc[3]))
		var wide := float(pc[5]) if pc.size() > 5 else 1.0        # a stretch of wall is squeezed or drawn out to fill its side
		for r: Array in map.get(kind.to_upper() + "_BOXES", []):
			if float(r[1]) - float(r[4]) * 0.5 > 2.5 or float(r[1]) + float(r[4]) * 0.5 < 0.35:
				continue                    # over a rider's head, or a step
			var c := at + Towns._rot(Vector2(float(r[0]) * wide, float(r[2])), float(pc[4]))
			var half := Vector2(float(r[3]) * wide, float(r[5])) * 0.5
			var worst := _on_way(c, half, float(pc[4]) + float(r[6]))
			_ok(worst > -VERGE, "%s at %s stands %.2f m over a way's edge" % [kind, at, -worst])
			if half.length() < 4.2 and not kind.begins_with("LL_") and not bool((Plan.KIND[kind] as Dictionary).get("stilt", false)):
				small.append([kind, c, half, float(pc[4]) + float(r[6])])
	for id: String in West.BLD:
		var d: Dictionary = West.bld(id)
		# (the mill's stone stops 0.35 m inside the plan its size gives: the eave is over the way, the wall beside it)
		var size: Vector2 = (Vector2(11.0, 8.84) if id == "mill_house" else d.size as Vector2) * float(d.get("s", 1.0)) * 0.5
		var worst := _on_way(d.at, size, float(d.yaw))
		_ok(worst > -VERGE, "Weirford's %s at %s stands %.2f m over a way's edge" % [id, d.at, -worst])
	for kind: String in Pilot.WORKS_PROPS:
		for v: Vector3 in Pilot.WORKS_PROPS[kind]:
			var pd := RealmLayout.path_dist(Vector2(v.x, v.y))
			_ok(pd >= 3.0, "the works' %s at (%.1f, %.1f) is %.1f m from a way: left out" % [kind, v.x, v.y, pd])
	for r: Array in Dress.CLUTTER:
		var pd := RealmLayout.path_dist(Vector2(float(r[2]), float(r[3])))
		_ok(pd >= 1.4, "%s's %s at (%.1f, %.1f) is %.1f m from a way: left out" % [r[0], r[1], r[2], r[3], pd])
	for w: Dictionary in Plan.WALLS:
		for br: Array in w.breaks:
			_doorway(w, String(br[0]), float(br[1]))
	for pc: Array in Plan.PIECES:
		if String(pc[1]) == "RH_Bridge":
			for x: float in [-9.2, 0.0, 9.2]:
				var q := Vector2(float(pc[2]), float(pc[3])) + Towns._rot(Vector2(x, 0.0), float(pc[4]))
				_ok(_off_line("reed_ford", q) < 0.3, "reed_ford passes %.2f m from the footbridge's middle line at %s" % [_off_line("reed_ford", q), q])
	for s: Array in small:
		for i in 25:
			var q: Vector2 = (s[1] as Vector2) + Towns._rot((s[2] as Vector2) * Vector2(float(i % 5) * 0.5 - 1.0, float(i / 5) * 0.5 - 1.0), float(s[3]))
			_ok(Towns._walk_dist(q) > 0.24, "%s at %s stands on a townsman's walk" % [s[0], s[1]])
	print("town_ways_test: %s" % ("FAIL %d" % bad if bad > 0 else "PASS"))
	get_tree().quit(1 if bad > 0 else 0)


## The least distance from a turned box's plan to a way's edge (below 0: on it).
func _on_way(c: Vector2, half: Vector2, yaw: float) -> float:
	var out := INF
	var nx := maxi(1, ceili(half.x * 2.0))
	var nz := maxi(1, ceili(half.y * 2.0))
	for i in nx + 1:
		for j in nz + 1:
			out = minf(out, RealmLayout.path_dist(c + Towns._rot(half * Vector2(2.0 * float(i) / float(nx) - 1.0, 2.0 * float(j) / float(nz) - 1.0), yaw)))
	return out


## A gate's middle on its wall: the way that crosses the wall nearest it crosses within 0.6 m of it.
func _doorway(w: Dictionary, kind: String, at: float) -> void:
	var a: Vector2 = Plan.WALL_CORNERS[int(w.a)]
	var b: Vector2 = Plan.WALL_CORNERS[int(w.b)]
	var mid := a + (b - a).normalized() * Towns._along(a, (b - a).normalized(), at)
	var best := INF
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		for i in pts.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], a, b)
			if hit != null:
				best = minf(best, mid.distance_to(hit))
	_ok(best < 0.6, "%s: the nearest way crosses its wall %.2f m from its middle" % [kind, best])


func _off_line(id: String, q: Vector2) -> float:
	var out := INF
	for path: Dictionary in RealmLayout.PATHS:
		if String(path.id) == id:
			var pts: Array = path.pts
			for i in pts.size() - 1:
				out = minf(out, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1])))
	return out


func _ok(cond: bool, what: String) -> void:
	if cond:
		return
	bad += 1
	if bad < 40:
		push_error("town_ways: " + what)
