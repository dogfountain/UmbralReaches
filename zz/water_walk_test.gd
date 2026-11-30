extends Node
## Water never over a walkway built to be dry, and no sheet held by nothing (the world audit, 06: MAP-1, MAP-2, MAP-9; the fixes of
## 30 Nov). World-free: every number is the builders' own constants, the heights recomputed as the kits lay them.
##   - the Ossuary's PoolFace (OssPool.face_rects) over the Counting Stair: no tread or landing of the eight flights under it
##     (Luke: "water covers a step on the way to the bone abbot on the stairs"), and the face still covers the pit
##   - the caves: the Drowned Cave's stones and island over its water; every other cave's pool in its basin, inside the middle
##     chamber, clear of the sculpt's pillars, every step out of it a step
##   - the deep halls: the cistern's end boards and the Nave crypt's daises over their water, the sills' steps steps
##   - the flood: the open water's rise (realm_water.gdshaderinc FLOOD_RISE_MAX) under the fen causeways' and fords' freeboard
##   - the way-posts' and waystones' winds
##   godot --headless --path . res://zz/water_walk_test.tscn

const OssHall := preload("res://world/areas/ossuary/oss_hall.gd")
const Caves := preload("res://core/world/realm/wonders/r39/caves.gd")
const Halls := preload("res://core/world/realm/wonders/r39/deep_halls.gd")
const Signposts := preload("res://core/world/realm/signposts.gd")
const Waymarks := preload("res://core/world/realm/realm_waymarks.gd")
const RealmLand := preload("res://core/world/realm/realm_land.gd")

var bad := 0


func _ready() -> void:
	_stair()
	_caves()
	_halls()
	_flood()
	_winds()
	print("water_walk_test: ", "FAIL %d" % bad if bad > 0 else "PASS")
	get_tree().quit(1 if bad > 0 else 0)


## Every tread (its two edges and its middle) and every landing of the Counting Stair against the pool's face.
func _stair() -> void:
	var face_y: float = OssFrame.POOL_Y + OssPool.FACE_UP
	var rects: Array[Rect2] = OssPool.face_rects()
	var under := 0
	var n: int = Metrics.steps_for(OssHall.RISE)
	for i in range(1, OssHall.FLIGHTS + 1):
		var lane: Vector2 = OssHall.LANE_A if i % 2 == 1 else OssHall.LANE_B
		var north := i % 2 == 1
		var top: float = OssHall.TOP_Y - OssHall.RISE * float(i - 1)
		var bot: float = OssHall.TOP_Y - OssHall.RISE * float(i)
		var z_lo: float = OssHall.ZN if north else OssHall.ZS                  # the flight's foot
		var z_hi: float = OssHall.ZS if north else OssHall.ZN
		for k in n:
			var y: float = bot + (top - bot) * float(k + 1) / float(n) + OssKit.FLOOR_LIFT
			var z: float = z_lo + (z_hi - z_lo) * (float(k) + 0.5) / float(n)
			for x: float in [lane.x + 0.01, (lane.x + lane.y) * 0.5, lane.y - 0.01]:
				under += 1 if _under(rects, face_y, x, z, y) else 0
		var zl: float = (OssHall.ZN_OUT + OssHall.ZN) * 0.5 if north else (OssHall.ZS + OssHall.ZS_OUT) * 0.5
		for x: float in [OssHall.SX0 + 0.01, OssHall.SX1 - 0.01]:
			under += 1 if _under(rects, face_y, x, zl, bot + OssKit.FLOOR_LIFT) else 0
	_ok(under == 0, "no tread or landing of the Counting Stair under the pool's face (%d under)" % under)
	# the face still covers the pit (its foot and the quarry's floor): the pit's middle and its four corners
	var f: Rect2 = OssPool.footprint()
	for p: Vector2 in [Vector2(16.0, -66.0), Vector2(OssFrame.PIT_X0, OssFrame.PIT_Z0), Vector2(OssFrame.PIT_X1, OssFrame.PIT_Z0 + 1.0),
			Vector2(OssFrame.PIT_X0, OssFrame.PIT_Z1), Vector2(OssFrame.PIT_X1 - 0.5, OssFrame.PIT_Z1 - 0.5)]:
		_ok(_covered(rects, p), "the pool's face covers the pit at %s" % p)
	# and nothing of the shaft, walls included
	var sx: float = OssHall.SX0 - OssHall.SHAFT_T
	for p: Vector2 in [Vector2(sx + 0.05, -90.0), Vector2(OssHall.SX1 + OssHall.SHAFT_T - 0.05, OssHall.ZN_OUT - OssHall.SHAFT_T + 0.05),
			Vector2(30.0, OssHall.ZS_OUT + OssHall.SHAFT_T - 0.05)]:
		_ok(not _covered(rects, p), "no water in the stair's shaft at %s" % p)
	var area := 0.0
	for r in rects:
		area += r.get_area()
	var shaft := Rect2(sx, OssHall.ZN_OUT - OssHall.SHAFT_T, f.end.x - sx, OssHall.ZS_OUT - OssHall.ZN_OUT + 2.0 * OssHall.SHAFT_T)
	_ok(absf(area - (f.get_area() - shaft.get_area())) < 0.01, "the face is the footprint less the shaft's band (%.2f m2)" % area)


func _under(rects: Array[Rect2], face_y: float, x: float, z: float, y: float) -> bool:
	return y < face_y and _covered(rects, Vector2(x, z))


func _covered(rects: Array[Rect2], p: Vector2) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false


func _caves() -> void:
	_ok(Caves.DROWNED_Y + 0.05 <= 0.4, "the Drowned Cave's stones and island (0.4) stand over its water (%.2f)" % Caves.DROWNED_Y)
	_ok(Caves.POOL_Y > Caves.POOL_FLOOR and Caves.POOL_Y < 0.0, "a cave pool lies in its basin, under the floor")
	_ok(Caves.POOL_LIP - Caves.POOL_FLOOR <= Metrics.STEP_MAX, "out of a cave pool onto its kerb or a stone is a step")
	_ok(Caves.POOL_LIP > Caves.POOL_Y, "the stones and the kerb stand over the pool's water")
	# the Drowned Cave's first sheet against its stair (DungeonKit.stair: WK.RISER treads, the last at the floor): its edge on the
	# third tread from the foot, which stands over the water; every tread it covers is at or under it (rises 9..40 m, runs 20..40)
	for rise: float in [9.0, 12.5, 20.0, 31.0, 40.0]:
		for run: float in [20.0, 27.0, 40.0]:
			var steps: int = maxi(8, int(ceilf(rise / Caves.WK.RISER)))
			var tread := run / float(steps)
			var riser := rise / float(steps)
			var edge: float = Caves.drowned_edge(rise, run)
			var k := int(roundf(-edge / tread))          # the treads from the foot it covers
			_ok(is_equal_approx(-edge, tread * float(k)) and k == 2, "the Drowned Cave's water starts on a tread's edge, two up (rise %.1f)" % rise)
			_ok(riser * float(k - 1) < Caves.DROWNED_Y and riser * float(k) > Caves.DROWNED_Y + 0.05,
				"the Drowned Cave's water edge meets a riser over it (rise %.1f: %.2f / %.2f)" % [rise, riser * float(k - 1), riser * float(k)])
	var mid: Array = Caves.ROOMS[1]
	var room := Rect2(float(mid[0]), float(mid[2]), float(mid[1]) - float(mid[0]), float(mid[3]) - float(mid[2]))
	for i in 7:
		if i == 3:
			continue
		var pr: Rect2 = Caves.pool_rect(i)
		var kerb: Rect2 = pr.grow(Caves.POOL_KERB)
		_ok(room.encloses(kerb), "cave %d's pool and kerb lie inside the middle chamber" % i)
		_ok(maxf(absf(kerb.position.x), absf(kerb.end.x)) < 4.7, "cave %d's pool keeps off the sculpt's pillars (|u| 4.7)" % i)
		_ok(kerb.position.y > room.position.y + 1.0 and kerb.end.y < room.end.y - 1.0, "cave %d's pool leaves the doorways dry" % i)


func _halls() -> void:
	_ok(Halls.CISTERN_Y + 0.05 <= 0.4, "the cistern walk's end boards (0.4) stand over its water (%.2f)" % Halls.CISTERN_Y)
	_ok(Halls.NAVE_END_Y + 0.05 <= 0.4, "the Nave crypt's daises (0.4) stand over the end room's water (%.2f)" % Halls.NAVE_END_Y)
	# the Nave's sills (water + 0.05) and the steps beside them (0.3, and 0.36 into the end room)
	var sill: float = Halls.NAVE_Y + 0.05
	for rise: float in [0.3, sill - 0.3, sill - (Halls.NAVE_END_Y + 0.06), Halls.NAVE_END_Y + 0.06, Halls.CISTERN_Y + 0.05]:
		_ok(rise <= Metrics.STEP_MAX, "a sill's rise is a step (%.2f)" % rise)


## The flood's cap against the crossings built to stay dry: the fen causeways (WATER_Y + 0.28), the fords' stones (water + 0.35).
func _flood() -> void:
	var src := FileAccess.get_file_as_string("res://world/realm/realm_water.gdshaderinc")
	var re := RegEx.create_from_string("const float FLOOD_RISE_MAX = ([0-9.]+);")
	var m := re.search(src)
	_ok(m != null, "realm_water.gdshaderinc caps the flood's rise (FLOOD_RISE_MAX)")
	if m == null:
		return
	var cap := float(m.get_string(1))
	_ok(cap + 0.05 <= 0.28, "a flood (%.2f) leaves the fen causeways dry (0.28 over the water)" % cap)
	_ok(cap + 0.05 <= 0.35, "a flood (%.2f) leaves the fords' stones dry (0.35)" % cap)
	_ok(is_equal_approx(RealmLand.WATER_Y, -0.9), "the fen's water line is still -0.9 (the causeways are WATER_Y + 0.28)")


func _winds() -> void:
	for d: Array in [[Vector2(0.0, -1.0), "north"], [Vector2(1.0, 0.0), "east"], [Vector2(0.0, 1.0), "south"], [Vector2(-1.0, 1.0), "south-west"]]:
		_ok(Signposts._wind(d[0] as Vector2) == String(d[1]), "a way-post's wind for %s is %s" % [d[0], d[1]])
		_ok(Waymarks._wind(d[0] as Vector2) == String(d[1]), "a waystone's wind for %s is %s" % [d[0], d[1]])


func _ok(cond: bool, what: String) -> void:
	if cond:
		return
	bad += 1
	push_error("water_walk: " + what)
	print("FAIL ", what)
