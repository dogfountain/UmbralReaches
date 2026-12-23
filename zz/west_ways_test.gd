extends Node
## The ways against what is built by hand in the west (no world is built): a way meets the March Wall only where the wall can open for it
## (realm_pois_south_marches.gd _breach_zs opens nothing within GATE_KEEP of a gate: west_track ran into a tower there), no way runs through
## a trebuchet, siege_gate goes in between the palisade gate's posts, and the drowned shrine is known where it stands.
##   godot --headless --path . res://zz/west_ways_test.tscn

const West := preload("res://core/world/realm/realm_pois_west_marches.gd")
const Hier := preload("res://core/world/realm/realm_pois_hierarch.gd")
const GATE_KEEP := 30.0

var bad := 0


func _ready() -> void:
	var gate := Hier.HEAD_C - Vector2(0.0, West.RING_R)
	var through := false
	for path: Dictionary in RealmLayout.PATHS:
		var pts: Array = path.pts
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			for g: int in 2:
				var wall: Array = RealmMarch.WALL_WEST if g == 0 else RealmMarch.WALL_EAST
				for j in wall.size() - 1:
					var x: Variant = Geometry2D.segment_intersects_segment(a, b, wall[j], wall[j + 1])
					if x != null and String(path.id) != "road":
						_ok(absf((x as Vector2).y - (RealmLayout.MARCH_GATES[g] as Vector2).y) >= GATE_KEEP, "%s meets the March Wall at %s, where it cannot open" % [path.id, x])
			for k in 1 + int(a.distance_to(b) * 2.0):
				var p := a.move_toward(b, float(k) * 0.5)
				for e in West.TREBS.size():
					_ok(not West._engine_on(e, p), "%s runs through trebuchet %d at %s" % [path.id, e, p])
			var c: Variant = Geometry2D.segment_intersects_segment(a, b, gate - Vector2(West.GATE_HALF, 0.0), gate + Vector2(West.GATE_HALF, 0.0))
			if c != null:
				through = absf((c as Vector2).x - gate.x) < West.GATE_HALF - float(path.w)
	_ok(through, "no way goes in by the palisade's gate, clear of its posts")
	_ok(West._panels().size() >= 10, "the palisade has %d runs" % West._panels().size())
	_ok((West.POIS.sorrow_shrine.at as Vector2) == Hier.SHRINE_C, "the drowned shrine's place is not where it is built")
	print("west_ways_test: %s" % ("FAIL %d" % bad if bad > 0 else "PASS"))
	get_tree().quit(1 if bad > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		return
	bad += 1
	if bad < 8:
		push_error("west_ways: " + what)
