extends RefCounted
## The salt works of the White Pans, composed as a place (docs/ARCH_REVIEW.md "for the next round" 4; Luke, 14 Nov:
## "you should feel very small in it"). Built by realm_pois_east_marches.gd's `_saltworks`, from the modelled pieces of
## art/models/r37e_works.glb (tools/blender/r37_east_works.py, at building scale) and the old hall and derricks (r37e_saltworks.glb)
## scaled up. The plan, from Saltmarket south:
##   the Brine Road     the salt track, about x 318-321, edged in cut-stone kerbs, z 149 to 253: the main axis. It runs
##                      from Saltmarket's square past the works to the Pump Tower, 28 m over the pans at its end.
##   the spine          a trestle flume (3.2 m up: you walk under it) along x 323 from the Pump Tower north to the first
##                      pans and south to the last: the works' plumbing, and a colonnade that leads the eye down the road.
##                      A branch crosses the Road on a 10 m span (the Brine Gantry) to a cistern in the west yard.
##   the pans           two fields (realm_pois_east_marches.gd PAN_FIELDS), each with a stone channel and sluice gates down
##                      the gap between its two rows of pans, fed from the spine.
##   the boiling house  Works_Hall at 1.5x on the east side of the Road, its door on a forecourt of carts, sledges, stacks of
##                      cut salt and heaps the size of a cart-house; chimney 17 m.
##   the west yard      a row of salt sheds (10 x 15 m, a 4.6 m door under a canopy) facing the Road, and long drying racks.
## Skyline: the Pump Tower and the chimney, then the Spire's beacon beyond Saltmarket; rhythm: kerbs, bents, racks, pans.
## Switch: the East Marches switch (all of the East Marches); `--no-scale-pilot` builds the works as it was.

const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const K := preload("res://core/world/realm/east_works_kit.gd")
const Boxes := preload("res://core/world/realm/east_works_boxes.gd")
const OldBoxes := preload("res://core/world/realm/east_marches_boxes.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const P := preload("res://core/world/realm/realm_pois.gd")
const W := "res://art/models/r37e_works.glb"
const H := "res://art/models/r37e_saltworks.glb"

## The flume's plumbing, metres: a cistern's lip from its middle, a trestle's feet along the flume and out to its sides, where the
## first and the last pans' cisterns stand past their channel, and the west yard's from the spine (its lip under the Gantry's mouth).
const TANK := 2.05
const BENT_ALONG := 0.45
const BENT_SIDE := 2.07
const CISTERN_A := 1.0
const CISTERN_B := 0.9
const WEST_TANK := 16.2
const HALL_FLOOR := 0.6                  ## the boiling house's floor over its foot, in the model's metres

static var _tbl_map := {}
static var _old_map := {}


static func _tbl(nm: String) -> Array:
	if _tbl_map.is_empty():
		_tbl_map = (Boxes as Script).get_script_constant_map()
	return _tbl_map.get(nm, []) as Array


static func _old(nm: String) -> Array:
	if _old_map.is_empty():
		_old_map = (OldBoxes as Script).get_script_constant_map()
	return _old_map.get(nm, []) as Array


static func release() -> void:
	_tbl_map.clear()
	_old_map.clear()


## Footprints kept clear of flora and camps (WorldLanes sites): rect, y floor.
static func reserve(space: PhysicsDirectSpaceState3D) -> void:
	if not Pilot.on():
		return
	var tower := Rect2(Pilot.TOWER.x - 8.0, Pilot.TOWER.y - 8.0, 16.0, 16.0)
	var hall := Rect2(Pilot.WORKS_HALL.x - 8.0, Pilot.WORKS_HALL.y - 12.0, 16.0, 24.0)
	for r: Rect2 in [tower, hall]:
		WorldLanes.register_site("poi_works_%d" % int(r.position.y), r, RealmLayout.ground(space, r.get_center().x, r.get_center().y) + 0.05, 60.0)
	for sh: Vector3 in Pilot.WORKS_SHEDS:
		var rr := Rect2(sh.x - 8.0, sh.y - 6.0, 21.0, 12.0) if sin(sh.z) > 0.0 else Rect2(sh.x - 13.0, sh.y - 6.0, 21.0, 12.0)
		WorldLanes.register_site("poi_shed_%d" % int(sh.y), rr, RealmLayout.ground(space, sh.x, sh.y) + 0.05, 60.0)
	# the spine, the west yard's cistern and everything that stands in the yards claim their ground too (the wayside put a broken
	# cart scene inside the cistern)
	var z0 := Pilot.FIELD_A_Z + CISTERN_A - TANK
	_keep(space, "spine", Rect2(Pilot.SPINE_X - BENT_SIDE, z0, BENT_SIDE * 2.0, Pilot.FIELD_B_Z + CISTERN_B + TANK - z0))
	_keep(space, "cistern", Rect2(Pilot.SPINE_X - WEST_TANK - TANK, Pilot.TOWER.y - BENT_SIDE, 8.8, BENT_SIDE * 2.0))
	var things := _placed(space)
	for kind: String in things:
		for t: Transform3D in things[kind]:
			_keep(space, "%s_%d_%d" % [kind.to_lower(), int(t.origin.x), int(t.origin.z)], K.foot(W, kind, t))


## Ground nothing else is set on; the land is not cut.
static func _keep(space: PhysicsDirectSpaceState3D, nm: String, r: Rect2) -> void:
	WorldLanes.register_site("poi_works_" + nm, r, _g(space, r.get_center().x, r.get_center().y) + 0.05, 60.0)


static func _g(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


static func _at(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Vector3:
	return Vector3(x, _g(space, x, z), z)


## The works. `host` is the Poi node; returns metadata for the caller: {derricks, approach}.
static func build(host: Node3D, space: PhysicsDirectSpaceState3D) -> Dictionary:
	if not Pilot.on():
		return _legacy(host, space)
	var road_x := Pilot.ROAD_X
	var spine_x := Pilot.SPINE_X
	# --- the Brine Road's kerbs: cut stone both sides, open at the forecourt ---
	# (30 Nov sweep: they began at z 108.5, the pre-spread number (the 24 Nov spread moved ROAD_Z1 but not this), so two lines of
	# kerb ran through Saltmarket's square and across its walk nodes; and they stood about x 318 where salt_track runs from
	# x 321 at the square to 318 at the tower, so for 50 m the east kerb lay on the road. Now from past the square's paving,
	# either side of the road where it runs.)
	var kerbs: Array = []
	var z := 149.0
	while z < Pilot.ROAD_Z1:
		var rx := _road_x(z, road_x)
		for side: float in [-1.0, 1.0]:
			if side > 0.0 and z > Pilot.FORECOURT.x and z < Pilot.FORECOURT.y:
				continue
			if side > 0.0 and z > Pilot.FIELD_A_Z + CISTERN_A - TANK - 1.6 and rx + 2.45 + 0.31 > spine_x - BENT_SIDE:
				continue                              # the road runs in beside the spine: its trestles' feet are the edge there
			# (each stone sat a little lower or higher than its neighbours: their ends overlap, and at one height the tops flickered)
			kerbs.append(K.xf(_at(space, rx + side * 2.45, z) - Vector3.UP * 0.012 * float(kerbs.size() % 3), PI * 0.5 + 0.012 * float(kerbs.size() % 3 - 1)))
		z += 3.0
	K.multi(host, "Kerbs", W, "Kerb_3", kerbs, 200.0)
	# --- the Pump Tower: the skyline, on the Road's axis at its end ---
	var tp := _at(space, Pilot.TOWER.x, Pilot.TOWER.y)
	var tx := K.xf(tp, -PI * 0.5)
	K.piece(host, W, "Pump_Tower", tx, Vector2(0, 330))
	K.cols(host, "TowerBody", _tbl("PUMP_TOWER_BOXES"), [tx])
	FarDetail.register(host, FarDetail.hull(AABB(Vector3(-4.6, 0.0, -4.6), Vector3(9.2, 31.0, 9.2)), 0.45), tx, 300.0, null, false)
	# --- the spine: a trestle flume along x 323, the Gantry across the Road, the west cistern ---
	var flumes: Array = []
	var bents: Array = []
	var gz := Pilot.TOWER.y                                                # the penstock's mouth
	var north := PI * 0.5                                                  # the spine runs along z: turn the pieces' x
	var tank_a := Pilot.FIELD_A_Z + CISTERN_A
	var tank_b := Pilot.FIELD_B_Z + CISTERN_B
	var clear := TANK + BENT_ALONG + 0.1                                   # the last trestle stands beside its cistern, the flume's mouth reaching over it
	for i in 10:                                                           # north to the first pans' cistern
		flumes.append(K.xf(_at(space, spine_x, gz - 2.5 - 5.0 * i), north))
		bents.append(K.xf(_at(space, spine_x, gz - 5.0 * i), north))
	bents.append(K.xf(_at(space, spine_x, tank_a + clear), north))
	for i in 4:                                                            # south to the last pans'
		flumes.append(K.xf(_at(space, spine_x, gz + 2.5 + 5.0 * i), north))
	for i in 3:
		bents.append(K.xf(_at(space, spine_x, gz + 5.0 + 5.0 * i), north))
	bents.append(K.xf(_at(space, spine_x, tank_b - clear), north))
	K.piece(host, W, "Flume_10", K.xf(_at(space, spine_x - 5.0, gz), 0.0), Vector2(0, 300))        # the Gantry: 10 m over the Road
	bents.append(K.xf(_at(space, spine_x - 10.0, gz), 0.0))
	flumes.append(K.xf(_at(space, spine_x - 12.5, gz), 0.0))
	bents.append(K.xf(_at(space, spine_x - WEST_TANK + clear, gz), 0.0))
	var cis: Array = [K.xf(_at(space, spine_x - WEST_TANK, gz), 0.0), K.xf(_at(space, spine_x, tank_a), 0.0), K.xf(_at(space, spine_x, tank_b), 0.0)]
	K.many(host, "Flumes", W, "Flume_5", flumes, 300.0)
	K.many(host, "Bents", W, "Flume_Bent", bents, 300.0, true)          # (their own triangles, not FLUME_BENT_BOXES: 1 Dec, the collide audit)
	K.many(host, "Cisterns", W, "Flume_End", cis, 240.0)
	K.cols(host, "CisternBody", _tbl("FLUME_END_BOXES"), cis)
	# --- the pans' channels and their sluice gates ---
	var chans: Array = []
	var gates: Array = []
	for cz: float in [Pilot.FIELD_A_Z, Pilot.FIELD_B_Z]:
		var x0 := spine_x + 1.9
		for kind: String in ["c", "c", "s", "c", "c", "s"]:
			var len_m := 3.0 if kind == "s" else 6.0
			(gates if kind == "s" else chans).append(K.xf(_at(space, x0 + len_m * 0.5, cz), 0.0))
			x0 += len_m
	K.many(host, "Channels", W, "Channel_6", chans, 220.0, true)
	K.many(host, "Sluices", W, "Sluice_Gate", gates, 220.0, true)
	# --- the boiling house, at building scale, its door on the forecourt ---
	var hk := Pilot.WORKS_HALL_K
	var hx := K.xf(_at(space, Pilot.WORKS_HALL.x, Pilot.WORKS_HALL.y), -PI * 0.5, hk)
	PropSolids.glass(K.piece(host, H, "Works_Hall", hx, Vector2(0, 330)), ["glass_dark"])
	K.cols(host, "HallBody", _old("WORKS_HALL_BOXES"), [hx])
	FarDetail.register(host, FarDetail.hull(AABB(Vector3(-8.0, 0.0, -5.0), Vector3(16.0, 11.0, 10.0)), 0.25), hx, 300.0, null, false)
	_hall_things(host, space, hx)
	# --- the derricks reach over the pans' near rows ---
	var derricks: Array[Vector3] = []
	var dts: Array = []
	for d: Vector3 in Pilot.DERRICKS:
		var dp := _at(space, d.x, d.y)
		dts.append(K.xf(dp, d.z, Pilot.DERRICK_K))
		derricks.append(dp)
	for t: Transform3D in dts:
		PropSolids.trimesh(K.piece(host, H, "Derrick", t, Vector2(0, 300)), "DerrickSolid", null, Layers.PROPS)   # (not DERRICK_BOXES: they missed the frame)
	# --- the forecourt and the yards: carts, sledges, stacks, heaps, bins, racks, sheds ---
	_things(host, space)
	return {"derricks": derricks, "approach": hx * Vector3(-3.0, 0.0, 7.0)}


## The Brine Road's x at z (salt_track in RealmLayout.PATHS, which runs a little off the north-south line), `fallback` off it.
static func _road_x(z: float, fallback: float) -> float:
	for path: Dictionary in RealmLayout.PATHS:
		if String(path.id) != "salt_track":
			continue
		var pts: Array = path.pts
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			if z >= minf(a.y, b.y) and z <= maxf(a.y, b.y) and absf(b.y - a.y) > 0.01:
				return lerpf(a.x, b.x, (z - a.y) / (b.y - a.y))
	return fallback


## The boiling house's smoke and door light, its ledger on a lectern inside by the door, the gate's notice on a board beside the steps.
static func _hall_things(host: Node3D, space: PhysicsDirectSpaceState3D, hx: Transform3D) -> void:
	_smoke(host, hx * Vector3(5.0, 11.4, -1.0))
	P._light(host, hx * Vector3(-3.0, 3.4, 4.6), Color(1.0, 0.6, 0.3), 1.0, 9.0)
	var b := hx.basis.orthonormalized()
	var lec := K.lectern(host, Transform3D(b, hx * Vector3(-0.4, HALL_FLOOR, 3.1)))
	P._lore(host, "r37e_works_ledger", lec[0], lec[1])
	var gp := hx * Vector3(-0.3, 0.0, 4.9)
	var gate := K.notice(host, _at(space, gp.x, gp.z), b.get_euler().y)
	P._lore(host, "r37e_works_gate", gate[0], gate[1])


## The yards' things where they stand, by kind (Pilot.WORKS_PROPS), off the Road.
static func _placed(space: PhysicsDirectSpaceState3D) -> Dictionary:
	var all := {}
	for kind: String in Pilot.WORKS_PROPS:
		var ts: Array = []
		for r: Vector3 in Pilot.WORKS_PROPS[kind]:
			if RealmLayout.path_dist(Vector2(r.x, r.y)) >= 3.0:
				ts.append(K.xf(_at(space, r.x, r.y), r.z))
		all[kind] = ts
	return all


static func _things(host: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	for sh: Vector3 in Pilot.WORKS_SHEDS:
		var t := K.xf(_at(space, sh.x, sh.y), sh.z)
		K.piece(host, W, "Salt_Shed", t, Vector2(0, 300))
		FarDetail.register(host, FarDetail.hull(AABB(Vector3(-5.5, 0.0, -8.0), Vector3(11.0, 8.6, 16.0)), 0.3), t, 260.0, null, false)
		K.cols(host, "ShedBody", _tbl("SALT_SHED_BOXES") + (K.MORE_BOXES.Salt_Shed as Array), [t])
		K.shed_heap(host, t)                       # (24 Dec: he walked through the heap and the door leaves)
	var all := _placed(space)
	for kind: String in all:
		var ts: Array = all[kind]
		if kind == "Drying_Rack":
			K.multi(host, "Racks", W, kind, ts, 260.0, K.RACK_SIDES)
		else:
			K.many(host, kind + "s", W, kind, ts, 200.0)
		K.cols(host, kind + "Body", _tbl(kind.to_upper() + "_BOXES") + (K.MORE_BOXES.get(kind, []) as Array), ts)


## `-- --no-scale-pilot`: the hall and the three derricks at their old size and places.
static func _legacy(host: Node3D, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var hx := K.xf(_at(space, Pilot.WORKS_HALL_OLD.x, Pilot.WORKS_HALL_OLD.y), -PI * 0.5)
	PropSolids.glass(K.piece(host, H, "Works_Hall", hx, Vector2(0, 260)), ["glass_dark"])
	K.cols(host, "HallBody", _old("WORKS_HALL_BOXES"), [hx])
	_hall_things(host, space, hx)
	var derricks: Array[Vector3] = []
	var dts: Array = []
	for d: Vector3 in Pilot.DERRICK_OLD:
		var dp := _at(space, d.x, d.y)
		dts.append(K.xf(dp, d.z))
		derricks.append(dp)
		PropSolids.trimesh(K.piece(host, H, "Derrick", dts[dts.size() - 1], Vector2(0, 250)), "DerrickSolid", null, Layers.PROPS)
	return {"derricks": derricks, "approach": _at(space, 334.0, 229.5)}


static func _smoke(host: Node3D, at: Vector3) -> void:
	var smoke := Vfx.emitter(Color(0.55, 0.55, 0.55), {"count": 10, "life": 5.0, "speed": Vector2(0.45, 0.8), "size": 1.4, "gravity": 0.15, "radius": 0.9, "additive": false, "damping": 0.05})
	host.add_child(smoke)
	smoke.global_position = at
	smoke.emitting = true
