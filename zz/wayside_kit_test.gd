extends Node
## The wayside's places as data, no world built (wayside_kit.gd lays them out, wayside_names.gd names them and numbers their boxes):
##   - a beached boat clears its jetty, the axe stands in its block, no grave's kerb runs through the next stone, a field wall's
##     lengths meet, what lies round a market cross lies off its steps, a barrow with a door is taller than the door, a toppled saint
##     lies clear of its block, and a model file that holds alternatives on one origin is asked for one of them
##   - a named place stands as its own line says (the Queen's door to the east, the Westward Stones leaning west)
##   - a box's id is its place, not its number; a save's old numbers open as many of the region's boxes and are dropped
##   godot --headless --path . res://zz/wayside_kit_test.tscn

const Kit := preload("res://core/world/realm/wayside_kit.gd")
const Names := preload("res://core/world/realm/wayside_names.gd")
const Chest := preload("res://core/world/realm/loot_chest.gd")
const SEEDS := 400
const ONE_OF := {"ruin_marker.glb": ["SteleA", "SteleB"], "works_quarry.glb": ["BlockA", "BlockB", "BlockC"]}
var bad := {}


func _fail(what: String) -> void:
	bad[what] = int(bad.get(what, 0)) + 1


func _ready() -> void:
	Travel._busy = true
	for kind: String in Names.Themes.KINDS:
		for i in SEEDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([kind, i])
			_layout(kind, Kit.layout(kind, rng))
	_named()
	_ids()
	for what: String in bad:
		print("FAIL %s (%d of %d layouts)" % [what, bad[what], SEEDS])
	print("WAYSIDE KIT %s" % ("PASS" if bad.is_empty() else "FAIL"))
	get_tree().quit(1 if not bad.is_empty() else 0)


func _of(geo: Array, t: String) -> Array:
	return geo.filter(func(e: Dictionary) -> bool: return e.t == t)


func _layout(kind: String, geo: Array) -> void:
	if geo.is_empty():
		_fail(kind + ": no layout")
	for e: Dictionary in _of(geo, "glb"):
		if ONE_OF.has(e.f) and not (String(e.get("part", "")) in (ONE_OF[e.f] as Array) and Kit.box_of(e.f, e.part).has_volume()):
			_fail("%s: %s with no part of its own" % [kind, e.f])
	match kind:
		"jetty":
			var deck: Dictionary = _of(geo, "jetty")[0]
			for b: Dictionary in _of(geo, "boat"):
				var along := Basis(Vector3.UP, float(b.yaw)) * Vector3(0.0, 0.0, 1.7)
				for k: float in [-1.0, -0.6, 0.0, 0.6, 1.0]:
					var p := (b.p as Vector2) + Vector2(along.x, along.z) * k
					if p.x < float(deck.w) * 0.5 + 0.1 and p.y < 1.9:
						_fail("jetty: the boat runs through the deck")
			for s: Dictionary in _of(geo, "spot"):
				if absf((s.p as Vector2).x) > 0.01:
					_fail("jetty: its box is off the boards")
		"woodpile":
			if (_of(geo, "axe")[0].p as Vector2) != (_of(geo, "block")[0].p as Vector2):
				_fail("woodpile: the axe is not in its block")
		"graves":
			for e: Dictionary in _of(geo, "headstone"):
				for o: Dictionary in _of(geo, "headstone"):
					var d := (e.p as Vector2) - (o.p as Vector2)
					if bool(e.mound) and absf(d.x) < 0.8 and d.y > 0.0 and d.y < 2.2:
						_fail("graves: a kerb runs through the next stone")
		"lowwall":
			var ws := _of(geo, "glb").filter(func(e: Dictionary) -> bool: return e.f == "wall_low.glb")
			var long := Kit.box_of("wall_low.glb").size.x
			for i in ws.size() - 1:
				var gap := ((ws[i + 1].p as Vector2) - (ws[i].p as Vector2)).length() - (float(ws[i].s) + float(ws[i + 1].s)) * long * 0.5
				if gap > 0.0 and gap < 1.5:
					_fail("lowwall: daylight between two lengths")
		"shrine":
			var cross := _of(geo, "glb").filter(func(e: Dictionary) -> bool: return e.f == "market_cross.glb")
			for e: Dictionary in (_of(geo, "cairn") if not cross.is_empty() else []):
				if absf((e.p as Vector2).x) < Kit.box_of("market_cross.glb").size.x * 0.5 * float(cross[0].s) + 0.1:
					_fail("shrine: a cairn stands in the cross's steps")
		"barrow":
			if not _of(geo, "door").is_empty() and (_of(geo, "mound")[0].s as Vector3).y < 1.9:
				_fail("barrow: a door taller than its mound")
		"statue":
			for e: Dictionary in _of(geo, "fallen"):
				var to := Vector2(sin(float(e.yaw)), cos(float(e.yaw))) * 1.8
				var c := Geometry2D.get_closest_point_to_segment(_of(geo, "block")[0].p, e.p, (e.p as Vector2) + to)
				if c.distance_to(_of(geo, "block")[0].p) < 0.95:
					_fail("statue: the fallen saint lies through its block")


func _place(kind: String, at: Vector3, yaw: float, region := "kingsbarrows") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	return {"kind": kind, "at": at, "yaw": yaw, "xf": Transform3D(Basis(Vector3.UP, yaw), at), "geo": Kit.layout(kind, rng), "region": region}


func _named() -> void:
	for yaw: float in [0.0, 1.2, -2.6]:
		var b := _place("barrow", Vector3(10.0, 0.0, 20.0), yaw)
		Names.make_so(b, {"face": "east", "door": true})
		if ((b.xf as Transform3D).basis * Vector3.FORWARD).x < 0.99 or _of(b.geo, "door").size() != 1:
			_fail("the Queen's Mound: no door to the east")
		var st := _place("stones", Vector3(10.0, 0.0, 20.0), yaw)
		Names.make_so(st, {"lean": "west"})
		for e: Dictionary in _of(st.geo, "slab"):
			var up := Basis(Vector3.UP, yaw + float(e.yaw)) * Basis(Vector3.RIGHT, (e.lean as Vector2).x) * Basis(Vector3.BACK, (e.lean as Vector2).y) * Vector3.UP
			if up.x > -0.12 or absf(up.z) > 0.08:
				_fail("the Westward Stones: one leans to %s" % up)


func _ids() -> void:
	var a := _place("cart", Vector3(100.0, 0.0, -51.0), 0.0, "siege")
	a["id"] = "041"
	var id := Names.box_id(a)
	a["id"] = "042"
	if Names.box_id(a) != id:
		_fail("a box's id follows its place's number")
	var b := _place("camp", Vector3(140.0, 0.0, -51.0), 0.0, "siege")
	var c := _place("camp", Vector3(140.0, 0.0, 90.0), 0.0, "fallow")
	for v: Dictionary in [a, b, c]:
		v["box"] = Names.box_id(v)
	var chests: Dictionary = Chest.state().chests
	var before := chests.duplicate()
	chests.clear()
	for old: String in ["way_siege_017", "way_kb_queen", "roadside_3", "way_fallow_cart_12_-30"]:
		chests[old] = true
	Names.carry_old_boxes([a, b, c])
	if chests.has("way_siege_017") or int(chests.has(a.box)) + int(chests.has(b.box)) != 1 or chests.has(c.box) or chests.size() != 4:
		_fail("old box numbers in a save: %s" % [chests.keys()])
	chests.clear()
	chests.merge(before)
