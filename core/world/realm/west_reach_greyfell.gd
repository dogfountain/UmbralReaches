extends RefCounted
## The Greyfell (West Reach, NW, tier 3): the Order's Broken Keep on its crag (reach_w_keep.glb, tools/blender/reach_west.py) and
## the fell shrine under the Crowns (reach_w_shrine.glb). The keep stands on a levelled terrace cut into the fell's side; its gate
## faces south down a flight of cut steps to fell_track. The donjon has a stair spiralling up inside it to a landing with a
## chest; the curtain's east wall has a stair to the wall-walk. Garrison camps are in EnemySpawner.REALM_CAMPS.
## Same API as the Realm's other places (groups "world_poi", "loot_chest", "grapple_anchor", "glide_perch"). No class_name.

const K := preload("res://core/world/realm/west_reach_kit.gd")
const Wayfinding := preload("res://core/world/realm/realm_wayfinding.gd")

const KEEP_C := Vector2(-477.0, -178.5)           ## RealmReaches.KEEP_C
const PAD_Y := 12.0                                ## the keep's terrace (the crag's top is ~15.8; the hill rises behind it)
const PAD_R := 26.5
const STAIR_Z := Vector2(26.5, 48.0)               ## the cut stair, metres south of the keep's middle: from the terrace's rim to fell_track's end
const SHRINE_C := Vector2(-421.5, -199.5)
const SHRINE_YAW := 0.5

const POIS := {
	"broken_keep": {"at": KEEP_C, "title": "The Broken Keep", "line": "the Order's last keep in the west; the garrison never stood down", "region": "greyfell", "r": 34.0},
	"fell_shrine": {"at": SHRINE_C, "title": "The Fell Shrine", "line": "a roofless chapel the Crowns lean on", "region": "greyfell", "r": 12.0},
}

static var keep_top := Vector3.INF               ## the donjon's chest landing (world), once built
static var _stair_foot := 0.0                    ## the land at the stair's foot before its cut (reserve)


static func release() -> void:
	keep_top = Vector3.INF


static func reserve(space: PhysicsDirectSpaceState3D) -> void:
	WorldLanes.register_terrace("poi_broken_keep", KEEP_C, PAD_R, PAD_Y)
	# the approach: the ground cut to the stair's own fall. (A flat cut to PAD_Y - 12 ran into the terrace: a trench 12 m deep lay
	# between the gate and the top step, and a crack as deep down either side of the flight.) It starts a hand past the rim, so the
	# rim's own row stays level with the terrace
	var foot := Vector2(KEEP_C.x, KEEP_C.y + STAIR_Z.y)
	_stair_foot = RealmLayout.ground(space, foot.x, foot.y)
	WorldLanes.register_flight("poi_keep_stair", Vector3(foot.x, PAD_Y, KEEP_C.y + STAIR_Z.x + 0.1), Vector3(foot.x, _stair_foot, foot.y), 2.9)
	# the shrine stands on the fell's side (13 m on its east, 6.7 on its west): a terrace, filled out to the west as well as cut
	var g := RealmLayout.ground(space, SHRINE_C.x, SHRINE_C.y) - 0.5
	WorldLanes.register_terrace("poi_fell_shrine", SHRINE_C, 9.5, g)
	var Flora: GDScript = load("res://core/world/realm/realm_flora.gd")
	(Flora.get("tree_clear") as Array).append([KEEP_C, 40.0])
	(Flora.get("tree_clear") as Array).append([SHRINE_C, 14.0])


static func build(holder: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	for id: String in POIS:
		var h := K.host(holder, space, id, POIS[id])
		match id:
			"broken_keep": _keep(h, space)
			"fell_shrine": _shrine(h, space)


static func _keep(h: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var at := Vector3(KEEP_C.x, PAD_Y, KEEP_C.y)
	var root := K.model(h, space, "reach_w_keep.glb", KEEP_C, 0.0, PAD_Y, {"far_node": "KeepFar", "far_from": 150.0})
	h.set_meta("centre", at + Vector3(0, 4.0, 0))
	h.set_meta("approach", Vector3(KEEP_C.x, RealmLayout.ground(space, KEEP_C.x, KEEP_C.y + STAIR_Z.y + 2.0), KEEP_C.y + STAIR_Z.y + 2.0))
	_stair(h, space)
	if root:
		root.name = "Keep"
	# the donjon's landing: the chest (model local (-3.45, 16.5, -17.95): Blender y flips to Godot -z)
	var land := at + Vector3(-3.45, 16.5, -17.95)
	keep_top = land
	K.chest(h, "keep_top", land + Vector3(0.0, 0.05, -0.1), PI * 0.5)
	# (map audit, 18 Nov: "the garrison never stood down", yet the keep was the darkest thing in the Greyfell from every
	# side. Their watch still keeps a fire on the donjon: a far spark over its landing that reads from the fell and the road,
	# gone near the keep -- a landmark beacon, no light node, the dark stays the clock)
	Wayfinding.beacon(h, land + Vector3(0.0, 1.5, 0.0), "", Color(1.0, 0.68, 0.36), 0.0, 1.0, 1.5, true, 0.0)
	# a hall chest and a note in the bailey
	K.chest(h, "keep_hall", at + Vector3(-12.0, 0.1, 4.0), 0.4)
	# grapple anchors and a perch on the highest standing stone of the donjon
	var pts := K.high_points(space, Vector2(at.x, at.z - 14.5), Vector2(7.0, 7.0), 1.0, PAD_Y + 20.0, 3, 5.0)
	for i in pts.size():
		var p: Vector3 = pts[i]
		K.anchor(h, p + Vector3(0.0, 0.9, 0.0), p + Vector3(0.0, 0.1, 0.0), 26.0)
	if pts.size() > 0:
		K.perch(h, (pts[0] as Vector3) + Vector3(0, 0.2, 0), Vector3(0.4, 0.0, 1.0), 70.0)
	# an anchor on the gatehouse's second storey and one on the SE tower (its top 8 m up), to climb the wall without the stair
	for q: Vector2 in [Vector2(0.0, 15.5), Vector2(17.0, 14.0)]:
		var t := K.top(space, at.x + q.x, at.z + q.y, PAD_Y + 40.0)
		if t != Vector3.INF and t.y > PAD_Y + 7.0:
			K.anchor(h, t + Vector3(0.0, 0.9, 0.0), t + Vector3(0.0, 0.1, 0.0), 24.0)


## The cut stair from the terrace's rim to fell_track's end: half-metre treads, each step buried to the ground under it.
static func _stair(h: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var x := KEEP_C.x
	var run := 0.5
	var n := roundi((STAIR_Z.y - STAIR_Z.x) / run)
	var rise := (PAD_Y - _stair_foot) / float(n)
	var k := OssKit.new()
	k.keep_lanes = false
	for i in n:
		var z := KEEP_C.y + STAIR_Z.x + run * (float(i) + 0.5)
		var top_y := PAD_Y - rise * float(i + 1)
		# the tread, and a cheek wall either side of it to a hand over the tread, each from the ground under it
		for bx: Array in [[0.0, 4.6, top_y, true], [-2.55, 0.5, top_y + 0.55, false], [2.55, 0.5, top_y + 0.55, false]]:
			var top := float(bx[2])
			var bot := minf(RealmLayout.ground(space, x + float(bx[0]), z), top - 1.05) - 0.6
			k.box("stone", Vector3(x + float(bx[0]), (top + bot) * 0.5, z), Vector3(float(bx[1]), top - bot, run * 1.02), Basis.IDENTITY, bool(bx[3]), 0.85)
	k.commit(h, "KeepStair")


static func _shrine(h: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var g := RealmLayout.ground(space, SHRINE_C.x, SHRINE_C.y)
	K.model(h, space, "reach_w_shrine.glb", SHRINE_C, SHRINE_YAW, g, {"far": [AABB(Vector3(-5.0, 0.0, -6.0), Vector3(10.0, 7.5, 12.0)), 0.0, Color(0.2, 0.2, 0.2), 110.0]})
	var b := Basis(Vector3.UP, SHRINE_YAW)
	K.chest(h, "fell_shrine", Vector3(SHRINE_C.x, g, SHRINE_C.y) + b * Vector3(0.0, 0.55, -3.2), SHRINE_YAW + PI)
	h.set_meta("approach", Vector3(SHRINE_C.x - 6.0, RealmLayout.ground(space, SHRINE_C.x - 6.0, SHRINE_C.y + 6.0), SHRINE_C.y + 6.0))
