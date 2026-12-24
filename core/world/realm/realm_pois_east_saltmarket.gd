extends RefCounted
## Saltmarket at World-of-Warcraft proportions (Luke, 14 Nov; docs/ARCH_REVIEW.md "for the next round" 7): the hamlet's
## houses, drying shed and stall (art/models/r37e_hamlet.glb) at 1.5x about their foot, re-planned inside the same
## ground as the scale pilot did at Weirford: the houses stand round the yard 18 m out, doors on the fire, the Brine
## Road (x 321) through the west of the square. The yard is dressed with modelled props (crates, barrels, sacks, firewood,
## a bench, a trough, a handcart: art/models/props through site_props.gd) at the props' 1.25, and the salt works' pieces
## (carts, a sledge, stacks of cut salt, heaps, a bin, a rack: r37e_works.glb). The plan is Pilot.SM_* (scale_pilot.gd),
## the people's walk nodes (hamlet()) follow the doors. `-- --no-scale-pilot`: the old plan at the old size.
## Built by realm_pois_east_marches.gd (`_saltmarket`, `hamlet`).

const K := preload("res://core/world/realm/east_works_kit.gd")
const Pilot := preload("res://core/world/realm/scale_pilot.gd")
const P := preload("res://core/world/realm/realm_pois.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
const OldBoxes := preload("res://core/world/realm/east_marches_boxes.gd")
const HAMLET := "res://art/models/r37e_hamlet.glb"
const W := "res://art/models/r37e_works.glb"
const FIRE := Vector2(327.0, 130.5)
const SEAT := Vector2(1.8, 2.4)               ## the log by the fire, where the hamlet's people sit (node sm_seat)
const HOUSE_COL := {"House_A": "HOUSE_A_BOXES", "House_B": "HOUSE_B_BOXES", "House_C": "HOUSE_C_BOXES", "Drying_Shed": "DRYING_SHED_BOXES", "Stall": "STALL_BOXES"}
## Beside each building, in its frame before the scale (x across from the door, z out of the door side): [prop, x, z, yaw]. Houses get
## the full set, clear of the door's step (0.75 to each side, 0.4 to 1.3 out) and of the plinth (0.35 out); a house whose door is left
## of its middle takes AT_DOOR mirrored, so the bench has wall behind it.
const AT_DOOR := [["barrel", -1.4, 0.9, 0.0], ["barrel", -1.0, 1.9, 0.9], ["crate", 1.6, 0.75, 0.3], ["sack", 1.8, 1.6, 2.0], ["bench", -2.45, 0.65, 0.0]]
const AT_SIDE := [["firewood", 0.0, 0.2, 1.57], ["crate", 0.2, 1.8, 0.6], ["barrel", 0.3, -1.2, 0.2]]
## Free-standing works' pieces round the yard: [piece, x, z, yaw].
## (30 Nov sweep: these were still the pre-spread numbers (x 201..243, z 78..117): the hamlet's carts, stacks, heaps, bin and
## rack stood 100 m west round the March Wall's east gate, the sledge 9 m from it. Now round the yard's rim, outside the
## houses and their door fronts, 3 m or more off the Brine Road and the travellers' stops; worked out against
## Pilot.SM_HOUSES and SM_SQUARE.)
## (23 Dec: by their whole footprints: 0.4 m clear of the houses' plinths and side stores, the rack of House_B's eaves too, and every
## piece with its collider 1 m off the ways' edges)
const YARD := [["Salt_Cart", 340.1, 145.1, 1.5], ["Sledge", 315.8, 149.4, 2.4], ["Block_Stack", 310.9, 146.1, 1.57], ["Block_Stack", 303.8, 130.8, 0.0],
	["Salt_Mound", 313.3, 112.2, 0.2], ["Salt_Mound", 329.5, 111.3, 1.3], ["Salt_Bin", 347.2, 149.1, -1.57], ["Drying_Rack", 296.7, 145.4, 0.0]]
static var _tbl_map := {}


static func release() -> void:
	_tbl_map.clear()


## Before the flora: no tree grows in the yard (the oaks beside the houses are twice a house's height now).
static func reserve() -> void:
	var sq := Pilot.sm_square()
	Flora.tree_clear.append([sq[0] as Vector2, float(sq[1]) - 1.0])
	# and none inside or against a house: they stand 4-6 m outside the yard's disc, where a crown twice a house's height
	# came up through a roof or leaned over a door
	for id: String in Pilot.SM_HOUSES:
		var h := Pilot.sm_house(id)
		Flora.tree_clear.append([h.at as Vector2, Vector2(float(h.w), float(h.d)).length() * 0.5 * float(h.s) + 2.5])


static func _g(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	return RealmLayout.ground(space, x, z)


static func _at(space: PhysicsDirectSpaceState3D, p: Vector2) -> Vector3:
	return Vector3(p.x, _g(space, p.x, p.y), p.y)


static func _tbl(nm: String) -> Array:
	if _tbl_map.is_empty():
		_tbl_map = ((preload("res://core/world/realm/east_works_boxes.gd")) as Script).get_script_constant_map()
	return _tbl_map.get(nm, []) as Array


## The stone slab before a house's door, in the house's frame: drawn by the model and missing from its boxes (feet went into it).
static func _door_slab(h: Dictionary) -> Array:
	return [float(h.dx), 0.0, float(h.d) * 0.5 + 0.8, 1.4, 0.69, 0.92, 0, 0, 0, 1]


static func build(host: Node3D, space: PhysicsDirectSpaceState3D, c: Vector3) -> void:
	var pk := Pilot.prop()
	var old := (OldBoxes as Script).get_script_constant_map()
	var props := {}                                        # SiteProps file -> [Transform3D]
	var prop_cols: Array = []                              # [Transform3D, size, centre]
	var steps := P._gk(space)
	steps.keep_lanes = false
	for id: String in Pilot.SM_HOUSES:
		var h := Pilot.sm_house(id)
		var s: float = h.s
		var xf := K.xf(_at(space, h.at), h.yaw, s)
		K.piece(host, HAMLET, id, xf, Vector2(0, 260), true, id in ["House_A", "House_B"])
		K.cols(host, id + "Body", old[HOUSE_COL[id]] + ([_door_slab(h)] if id.begins_with("House_") else []), [xf])
		var w: float = h.w
		var d: float = h.d
		if id.begins_with("House_"):      # the slab before the door lies half a metre over the yard, a hop: a block to step up on
			steps.box("stone", xf * Vector3(float(h.dx), -0.03, d * 0.5 + 1.42), Vector3(1.3, 0.4, 0.34) * s, xf.basis.orthonormalized(), true, 0.8)
		if id == "Stall":
			P._light(host, xf * Vector3(0, 2.2, 0.4), Color(1.0, 0.62, 0.3), 0.9, 8.0)
			var bp := Pilot.sm_local(id, -1.6, 2.4)                  # before the stall's corner, off the hamlet's walks
			var board := K.notice(host, _at(space, bp), h.yaw)
			P._lore(host, "r37e_market_board", board[0], board[1])
		if id == "House_A" or id == "House_B":
			P._light(host, xf * Vector3(0, 1.9, 3.3), Color(1.0, 0.66, 0.34), 0.7, 6.0)       # the hearth through the window
		if id == "Drying_Shed" or id == "Stall":
			continue
		# the yard against the house: the door's side and the end wall's
		var side := -1.0 if float(h.dx) < 0.0 else 1.0
		for r: Array in AT_DOOR:
			_prop(space, props, prop_cols, id, float(h.dx) + side * float(r[1]), d * 0.5 + float(r[2]), float(h.yaw) + float(r[3]), String(r[0]), pk)
		for r: Array in AT_SIDE:
			_prop(space, props, prop_cols, id, w * 0.5 + 1.2 + float(r[1]), float(r[2]), float(h.yaw) + float(r[3]), String(r[0]), pk)
	# a log to sit on by the fire, square to it (the height the hamlet's people sit at), a trough at the stall, a handcart parked on the
	# road's edge
	_prop_at(space, props, prop_cols, FIRE + SEAT, atan2(SEAT.x, SEAT.y) - PI * 0.5, "log_seat", 1.0)
	_prop_at(space, props, prop_cols, Vector2(FIRE.x + 6.2, FIRE.y + 7.0), 1.9, "trough", pk)
	_prop_at(space, props, prop_cols, Vector2(316.4, 141.0), 0.7, "handcart", pk)
	_prop_at(space, props, prop_cols, Vector2(331.5, 118.5), -0.4, "handcart", pk)
	for file: String in props:
		var xfs: Array = props[file]
		for part: Dictionary in SiteProps.parts(file):
			var mmi := OssKit.multimesh(part.mesh, xfs, part.mat, true)
			mmi.name = "Yard_" + file
			mmi.visibility_range_end = 130.0
			host.add_child(mmi)
	steps.commit(host, "DoorSteps")
	var k := OssKit.new()
	k.keep_lanes = false
	for e: Array in prop_cols:
		LK.col_box(k, (e[0] as Transform3D) * (e[2] as Vector3), (e[1] as Vector3) * 0.95, (e[0] as Transform3D).basis.orthonormalized())
	k.commit(host, "YardBody")
	# the salt works' pieces: carts, a sledge, stacks, heaps, a bin, a rack
	var by := {}
	for r: Array in YARD:
		var q := Vector2(float(r[1]), float(r[2]))
		if RealmLayout.path_dist(q) < 3.2:
			continue
		(by.get_or_add(String(r[0]), []) as Array).append(K.xf(_at(space, q), float(r[3])))
	for kind: String in by:
		var ts: Array = by[kind]
		if kind == "Drying_Rack":
			K.multi(host, "Racks", W, kind, ts, 200.0, K.RACK_SIDES)
		else:
			K.many(host, kind + "s", W, kind, ts, 200.0)
		K.cols(host, kind + "Body", _tbl(kind.to_upper() + "_BOXES") + (K.MORE_BOXES.get(kind, []) as Array), ts)
	# the marker by the way in from the main road, facing it, and the yard's slate on a lectern by the fire
	var mk := Transform3D(Basis.IDENTITY, _at(space, Vector2(c.x + 1.0, c.z - 15.0)))
	K.carrier(host, "lore_waystone", mk)
	P._lore(host, "r37e_salt_marker", mk * Vector3(0.0, 1.0, -0.8), mk * Vector3(0.0, 1.15, -0.25))
	var slate := K.lectern(host, Transform3D(Basis(Vector3.UP, PI * 0.5), _at(space, FIRE + Vector2(-1.3, -2.3))))
	P._lore(host, "r37e_hearth_slate", slate[0], slate[1])


## One prop in a building's frame (local x across, z out of its door side, in the building's own metres: the yard's stuff
## stands in the scaled house's proportion).
static func _prop(space: PhysicsDirectSpaceState3D, props: Dictionary, cols: Array, id: String, lx: float, lz: float, yaw: float, file: String, pk: float) -> void:
	var q := Pilot.sm_local(id, lx, lz)
	_prop_at(space, props, cols, q, yaw, file, pk)


static func _prop_at(space: PhysicsDirectSpaceState3D, props: Dictionary, cols: Array, q: Vector2, yaw: float, file: String, pk: float) -> void:
	if RealmLayout.path_dist(q) < 1.6:
		return
	var p := _at(space, q)
	var t := K.xf(p, yaw, pk)
	(props.get_or_add(file, []) as Array).append(t)
	if file in ["crate", "barrel", "handcart", "firewood"]:
		var bb := AABB()
		var first := true
		for part: Dictionary in SiteProps.parts(file):
			var a := (part.mesh as Mesh).get_aabb()
			bb = a if first else bb.merge(a)
			first = false
		cols.append([t, bb.size * pk, bb.get_center() * pk])


## Called by village.gd (after the outposts): the hamlet's walking nodes, anchors and edges, so its five people have
## routines round the fire, the stall, the doors and the drying shed. Returns true if laid.
static func hamlet(v: Node3D, space: PhysicsDirectSpaceState3D, node_xz: Dictionary, edges: Array) -> bool:
	var f := FIRE
	var n := {
		"sm_fire": f + Vector2(-1.8, 0.6), "sm_seat": f + SEAT, "sm_stall": Pilot.sm_local("Stall", 1.2, -3.4),
		"sm_stall_w": Pilot.sm_local("Stall", 3.6, -2.2),
		"sm_w1": f + Vector2(-6.5, -5.2), "sm_w2": f + Vector2(0.0, -9.0), "sm_w3": f + Vector2(-6.5, 5.2),
		"sm_door_a": Pilot.sm_door("House_A"), "sm_door_b": Pilot.sm_door("House_B"), "sm_door_c": Pilot.sm_door("House_C"),
		"sm_shed": Pilot.sm_door("Drying_Shed"),
	}
	for k: String in n:
		node_xz[k] = n[k]
	edges.append_array([["sm_fire", "sm_seat"], ["sm_fire", "sm_w1"], ["sm_w1", "sm_w2"], ["sm_w2", "sm_w3"], ["sm_w3", "sm_fire"],
		["sm_fire", "sm_stall_w"], ["sm_w3", "sm_stall_w"], ["sm_stall_w", "sm_stall"], ["sm_stall", "sm_shed"], ["sm_w2", "sm_shed"], ["sm_w1", "sm_door_a"], ["sm_w3", "sm_door_a"],
		["sm_w3", "sm_door_b"], ["sm_fire", "sm_door_b"], ["sm_w2", "sm_door_c"], ["sm_w1", "sm_door_c"], ["sm_seat", "sm_stall_w"]])
	var gy := _g(space, f.x, f.y)
	var anchors: Dictionary = v.get("anchors")
	anchors["@sm_fire"] = Vector3(f.x, gy + 0.9, f.y)
	var st: Vector2 = n.sm_stall
	anchors["@stall"] = Vector3(st.x, _g(space, st.x, st.y) + 1.0, st.y)
	var sd: Vector2 = n.sm_shed
	anchors["@sm_shed"] = Vector3(sd.x, _g(space, sd.x, sd.y) + 1.4, sd.y)
	anchors["@spire"] = Vector3(360.0, 26.0, -4.5)
	anchors["@out_sm"] = Vector3(f.x + 6.0, gy + 1.4, f.y - 12.0)
	var oa: Dictionary = v.get("outpost_at")
	for who: String in ["marl", "ardel"]:
		oa[who] = Vector3(f.x, gy, f.y)
		anchors["@fire_" + who] = Vector3(f.x, gy + 0.2, f.y)
	return true
