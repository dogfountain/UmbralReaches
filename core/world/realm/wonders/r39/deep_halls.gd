extends RefCounted
## THE FOUR DEEP HALLS (the world pass: the doors the story keeps opening are now real places under the ground). Each is a
## complex of rooms under a hillside, entered by a stair cut down from the surface (dungeon_kit.gd), a gate on the surface,
## and a reward room with a hook:
##   kings_undercroft   the King's Barrow's other door: antechamber, a pillared hall of sarcophagi, an ossuary chapel,
##                      an armoury, the king's crypt (a reliquary chest on the dais), a hidden grave-room
##   castellum_cisterns under the castellum: a flooded cistern hall crossed by a plank walk, the pump room (wheels), the
##                      keeper's quarters (bed, desk, the log), the sluice vault (reliquary chest), a hidden dry store
##   witchs_cellar      the Hollow-Witch's root cellar in the Southwood: root-walled rooms hung with herbs and jars, a herb
##                      store, a bedroom, the sanctum (a cauldron fire, an altar, a reliquary chest), a hidden nook
##   nave_crypt         the Drowned Nave's crypt: knee-deep water through a pillared hall and its west chapel, a sunken altar,
##                      half-sunk tombs, a pale light well, the dry vestry, the crypt of the unfinished (a reliquary chest on a dais
##                      over shin-deep water), a dry reliquary
## Where a room's water stops at a doorway, a stone sill closes it (_sill: the water meets stone, not the air over a dry floor).
## Each room is lit by a few unshadowed lamps and fires (the kit's light cap applies), has collision floors, walls and
## ceilings (a ceiling slab under the hill, so the ground above is never seen through), and its doorways are 2.6 x 3.4 m.
## Every complex sets group `deep_hall` and metadata the story seat can hang a payoff on: `reward_at` (the reward chest's
## world position), `threshold_at` (the stair's head on the surface) and `hall_id`. Placed by WK.find_any near the door it
## belongs to (never on it); the stair is registered as a WorldLanes flight (the ground over it is cut away).
## Build-time only; each complex fades out beyond 120 m and its big meshes carry LODs. No class_name.

const SELF := "res://core/world/realm/wonders/r39/deep_halls.gd"
const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const BoneHeap := preload("res://world/areas/ossuary/bone_heap.gd")
const DK := preload("res://core/world/realm/wonders/r39/dungeon_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const Plan := preload("res://core/world/realm/wonders/r39/wonder_plan.gd")

const SPECS := [
	{"id": "kings_undercroft", "title": "The King's Undercroft", "line": "the barrow has a second stair", "region": "kingsbarrows", "theme": "crypt",
		"cand": [Vector2(-501.0, 160.5), Vector2(-495.0, 268.5), Vector2(-528.0, 133.5)]},
	{"id": "castellum_cisterns", "title": "The Castellum Cisterns", "line": "the water-keeper's cellars, still wet", "region": "arches", "theme": "cistern",
		"cand": [Vector2(-90.0, 524.5), Vector2(-45.0, 541.5), Vector2(-135.0, 541.5)]},
	{"id": "witchs_cellar", "title": "The Witch's Cellar", "line": "the root-cellar under the hollow", "region": "southwood", "theme": "cellar",
		"cand": [Vector2(339.0, 493.5), Vector2(375.0, 508.5), Vector2(307.5, 501.0)]},
	{"id": "nave_crypt", "title": "The Nave's Crypt", "line": "what the flood did not reach", "region": "nave", "theme": "flooded",
		"cand": [Vector2(450.0, 268.5), Vector2(510.0, 283.5), Vector2(448.0, 159.5)]},
]

const CISTERN_Y := 0.3                 ## the Castellum Cisterns' water over the hall's floor
const NAVE_Y := 0.55                   ## the Nave's Crypt: the hall and the west chapel (knee-deep)
const NAVE_END_Y := 0.3                ## ... the end room (its daises, 0.4, stand over it)

var _ids: Array = []
static var _boxes := {}
## Each complex's footprint (world xz, its rooms and walls with a metre round them): the caves keep off them (TA7: the Drowned Cave
## was placed into the Nave's Crypt, whose rooms no site covers).
static var footprints: Array[Rect2] = []


static func build(root: Node) -> void:
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	footprints.clear()
	for reg: Dictionary in RealmLayout.REGIONS:
		_ids.append(String(reg.id))
	# the four spots are searched once and stored (wonder_plan.gd): a warm boot builds the halls on the last picks
	var pk := Plan.key("deep_halls", SELF, ["res://core/world/realm/wonders/r39/dungeon_kit.gd"])
	var stored: Variant = Plan.load_plan(pk, SELF)
	var spots: Array = []
	if stored is Dictionary and ((stored as Dictionary).spots as Array).size() == SPECS.size():
		spots = (stored as Dictionary).spots
	var warm := not spots.is_empty()
	var n := 0
	for si in SPECS.size():
		var spec: Dictionary = SPECS[si]
		var c: Vector2
		var yaw: float
		if warm:
			var sp: Array = spots[si]
			c = sp[0]
			yaw = float(sp[1])
		else:
			var f := WK.place_first(spec.cand as Array, Vector2(16.0, 34.0), [0.0, PI * 0.5, PI, PI * 1.5], 12.0)
			c = f.pos
			yaw = float(f.yaw)
			spots.append([c, yaw])
		if _hall(root, spec, c, yaw):
			n += 1
	if not warm:
		Plan.save_plan(pk, SELF, {"spots": spots})
	print("WONDER deep_halls: %d of %d complexes" % [n, SPECS.size()])


func _hall(root: Node, spec: Dictionary, c: Vector2, yaw: float) -> bool:
	var ez := Vector2(-sin(yaw), cos(yaw))
	# the entry is the end of the footprint with the lower ground; the way in runs up the hill
	var ea := c - ez * 33.0
	var eb := c + ez * 33.0
	var fwd2 := ez if WK.h(ea.x, ea.y) <= WK.h(eb.x, eb.y) else -ez
	var d := DK.new()
	d.k = WK.new()
	d.k.setup(root, "Hall_" + String(spec.id), 7700 + (hash(String(spec.id)) % 100))
	d.fwd = Vector3(fwd2.x, 0.0, fwd2.y)
	d.side = d.fwd.cross(Vector3.UP)
	var start := c - fwd2 * 33.0
	d.run = 30.0
	d.o = Vector3(start.x, WK.h(start.x, start.y), start.y)
	# (map audit, 18 Nov: sampled every 8 x 6 m to v 38, the ground's dips between and beyond the samples (the end room
	# runs to v 44, its walls to 44.6) left 1.3 m of cover or less, and the undercroft's and the cisterns' masonry broke out
	# of their hillsides. Every 3 m over the whole footprint and its walls, and 2 m more cover)
	var gmin := INF
	for ui in range(-18, 19, 3):
		for vi in range(-2, 48, 3):
			var q := d.o + d.fwd * (d.run + float(vi)) + d.side * float(ui)
			gmin = minf(gmin, WK.h(q.x, q.z))
	gmin = minf(gmin, d.o.y)
	d.yf = gmin - 10.6
	_theme(d, String(spec.theme))
	d.k.poi(String(spec.id), String(spec.title), String(spec.line), String(spec.region))
	d.k.host.add_to_group("deep_hall")
	d.k.host.set_meta("hall_id", String(spec.id))
	d.k.host.set_meta("threshold_at", d.o)
	WorldLanes.register_flight("hall_" + String(spec.id), d.o, Vector3(d.o.x + d.fwd.x * d.run, d.yf, d.o.z + d.fwd.z * d.run), DK.CUT, true)
	WK.reserve("hall_gate_" + String(spec.id), Vector2(d.o.x, d.o.z), Vector2(9.0, 7.0), yaw, d.o.y - 2.0, d.o.y + 8.0)
	d.portal()                                                             # the land opens at the stair's foot (TA7)
	footprints.append(d._wrect(-16.6, 16.6, -1.8, 45.6))
	if not d.k.cached(WK.fp(SELF, [String(spec.id), d.o, d.yf, d.fwd, WK.tsig(Vector2(d.o.x, d.o.z) + Vector2(d.fwd.x, d.fwd.z) * 32.0, 40.0)])):
		d.stair()
		d.gate()
		d.portal_frame(3.2, 4.0 + DK.T, 4.4 + 0.9)                          # (the lintel from the antechamber's ceiling slab's top)
		match String(spec.theme):
			"crypt": _crypt(d, spec)
			"cistern": _cistern(d, spec)
			"cellar": _cellar(d, spec)
			_: _flooded(d, spec)
	var n: int = d.k.commit(120.0)
	var bed := {"crypt": ["crypt", "crypt"], "cistern": ["hall", "hall"], "cellar": ["cave", "hollow"], "flooded": ["hall", "nave"]}[String(spec.theme)] as Array
	d.zone(-15.0, 15.0, 0.0, 44.0, 6.8, String(bed[0]), String(bed[1]))
	d.k.host.set_meta("reward_at", d.p(0.0, 0.3, 39.0))
	print("WONDER deep_hall %s: gate %s floor %.1f, %d rooms, %d meshes, %d fires, %d lights, %d chests" % [String(spec.id), Vector2(d.o.x, d.o.z), d.yf, d.count.rooms, n, d.k.fires, d.k.lights, d.k.chests])
	return true


func _theme(d, theme: String) -> void:
	match theme:
		"cistern":
			d.wall = "brick_big"
			d.trim = "stone_big"
			d.light = Color(1.0, 0.72, 0.4)
		"cellar":
			d.wall = "bark"
			d.trim = "wood_big"
			d.ceil_key = "bark"
			d.floor_key = "wood_big"
			d.stair_key = "cave"             # (TA10, place 317: the stair and its trench in bark read as stretched streaks)
			d.light = Color(0.95, 0.8, 0.4)
		"flooded":
			d.wall = "chalk"
			d.trim = "ruin_big"
			d.light = Color(0.55, 0.75, 1.0)
		_:
			d.wall = "stone_big"
			d.trim = "ruin_big"


## The skeleton shared by all four: antechamber, hall, two side rooms off it, the end room, a hidden room off the end room.
func _rooms(d, hall_h: float, hidden := true) -> void:
	d.room(-4.0, 4.0, 0.0, 8.0, 4.4, {"front": true, "gaps_front": [0.0], "gaps_back": [0.0]})
	d.room(-6.0, 6.0, 8.8, 30.0, hall_h, {"gaps_back": [0.0], "gaps_left": [16.0], "gaps_right": [16.0]})
	d.room(-15.0, -6.8, 12.0, 21.0, 4.6, {"no_right": true})
	d.room(6.8, 15.0, 12.0, 21.0, 4.6, {"no_left": true})
	d.room(-7.0, 7.0, 30.8, 44.0, 6.4, {"gaps_right": [38.0] if hidden else []})
	if hidden:
		d.room(7.8, 14.0, 34.0, 42.0, 3.8, {"no_left": true})
	# (30 Nov) the sides no room() laid: a room has a front wall only with "front", and the next room's back wall is only as wide as
	# that room. So the side rooms were open along their whole front (9 x 4.6 m, v 11.2..12), the hall's front corners (u 4.8..6.8)
	# and the strip over the antechamber's ceiling (y 5.3..hall_h), the end room's front corners and the hidden room's front stood
	# open on the dark under the hill
	# (1 Dec, W31: each up into its ceiling slab, + 0.9, as room() now does: under the vault bays a wall that stopped at the springing
	# line left the lunettes over it open on the dark)
	d.wall_u(8.0, -6.8, -4.8, [], hall_h + 0.9)
	d.wall_u(8.0, 4.8, 6.8, [], hall_h + 0.9)
	d.bays(d.wall, -4.8, 4.8, 8.0, 8.8, 5.3, hall_h + 0.9, 0.96, true)       # (from the antechamber's ceiling slab's top: 4.4 + 0.9)
	d.wall_u(11.2, -15.8, -6.8, [], 4.6 + 0.9)
	d.wall_u(11.2, 6.8, 15.8, [], 4.6 + 0.9)
	d.wall_u(30.0, -7.8, -6.8, [], 6.4 + 0.9)
	d.wall_u(30.0, 6.8, 7.8, [], 6.4 + 0.9)
	if hidden:
		d.wall_u(33.2, 7.8, 14.8, [], 3.8 + 0.9)


## (30 Nov, MAP-2: the water's edge hung 0.45-0.7 m in the air over every dry doorway floor) A sill across the doorway centred on `g` in
## a wall at depth `at` (the wall spans at..at + T): `along_u` for a wall running along u (wall_u: a front or back wall), else along v
## (wall_v: a side wall). It runs 4 cm past both faces of the wall, so a water sheet that stops at the face ends inside the stone.
## `step_a` / `step_b` (0: none): a step's top on the wall's low (-) and high (+) side, where the sill is more than a step
## (Metrics.STEP_MAX) over the floor there.
func _sill(d, along_u: bool, at: float, g: float, top: float, step_a := 0.0, step_b := 0.0) -> void:
	var hw: float = DK.DOOR_W * 0.5
	var a0 := at - 0.04
	var a1 := at + DK.T + 0.04
	_sill_box(d, along_u, a0, a1, g - hw, g + hw, top)
	if step_a > 0.0:
		_sill_box(d, along_u, a0 - 0.6, a0, g - hw, g + hw, step_a)
	if step_b > 0.0:
		_sill_box(d, along_u, a1, a1 + 0.6, g - hw, g + hw, step_b)


func _sill_box(d, along_u: bool, a0: float, a1: float, c0: float, c1: float, top: float) -> void:
	if along_u:
		d.blk(d.trim, c0, c1, a0, a1, -0.1, top, 0.86)
	else:
		d.blk(d.trim, a0, a1, c0, c1, -0.1, top, 0.86)


func _end_chest(d, tier: String, id: String, loot: Dictionary) -> void:
	d.blk(d.trim, -3.0, 3.0, 38.0, 42.0, 0.0, 0.4, 0.9)      # (connection check: the dais steps are 0.4 m: 0.6 was more than the wanderer's step)
	d.blk(d.wall, -2.3, 2.3, 38.6, 41.4, 0.4, 0.8, 0.95)
	d.k.chest(id, tier, d.p(0.0, 0.8, 40.2), atan2(-d.fwd.x, -d.fwd.z), loot)


## A modelled prop (art/models/props/<file>.glb) standing at the hall's (u, y, v), its front (+Z: the interior set's doors, hinges
## and shelves face +Z) turned to `face` (u, v), `ht` its
## height (0: as authored). The kit's prop batches draw it, not seated (the ground the kit seats props on is the hill overhead).
## `col` (u, y, v extents, 0: none) keeps the solid box it replaces as collision only: a kit prop carries none.
## (30 Nov, the model check's code-built list, item 1: the halls' braziers, beds, tables, benches, shelves and kneelers were kit boxes.)
## The turn is a plain yaw, never d.basis(): that frame is mirrored (side x up = -fwd), harmless on a box, a mirrored model.
func _prop(d, file: String, u: float, y: float, v: float, face: Vector2, ht := 0.0, col := Vector3.ZERO) -> void:
	if not _boxes.has(file):
		var box := AABB()
		var ps: Array = WK.Props.parts(file)
		for i in ps.size():
			var b: AABB = ((ps[i] as Dictionary).mesh as Mesh).get_aabb()
			box = b if i == 0 else box.merge(b)
		_boxes[file] = box
	var bx: AABB = _boxes[file]
	if bx.size.y <= 0.001:
		return
	var s := ht / bx.size.y if ht > 0.0 else 1.0
	var dir: Vector3 = d.side * face.x + d.fwd * face.y
	var foot := Vector3(bx.get_center().x, bx.position.y, bx.get_center().z)
	d.k.prop_xf(file, Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)).scaled(Vector3(s, s, s)), d.p(u, y, v)) * Transform3D(Basis.IDENTITY, -foot), false)
	if col != Vector3.ZERO:
		d.k.kit.collider(d.p(u, y + col.y * 0.5, v), col, d.basis())


## A brazier (the hero brazier as a kit prop, tools/blender/prop_brazier.py) on the floor or a dais at (u, y, v), its bowl's rim at
## `rim` over the floor, where the kit fire burns (it was a 0.7 m iron cube under the flame).
func _brazier(d, u: float, y: float, v: float, rim: float) -> void:
	_prop(d, "prop_brazier", u, y, v, Vector2(0.0, -1.0), rim - y, Vector3(0.65, rim - y, 0.65))


## A great iron wheel about `c`, its axle along `ax` (out of the wall behind it, `back` m away): a rim of sixteen lengths, eight spokes,
## a hub. Solid as one flat box.
func _wheel(d, c: Vector3, ax: Vector3, r: float, back: float) -> void:
	var u := ax.cross(Vector3.UP).normalized()
	for i in 16:
		var a := TAU * (float(i) + 0.5) / 16.0
		var rad := u * cos(a) + Vector3.UP * sin(a)
		d.k.kit.box("iron", c + rad * (r - 0.12) * cos(PI / 16.0), Vector3(0.32, 0.2, 2.0 * r * sin(PI / 16.0) + 0.02), Basis(ax, rad, ax.cross(rad)), false, 0.6)
	for i in 4:
		var a := PI * float(i) / 4.0
		var rad := u * cos(a) + Vector3.UP * sin(a)
		d.k.kit.box("iron", c, Vector3(0.12 + 0.01 * float(i), 0.12, 2.0 * r - 0.36), Basis(ax, ax.cross(rad), rad), false, 0.55)
	d.k.tube("iron", c - ax * 0.26, c + ax * 0.26, 0.26, 0.26, 8, false, 0.5, Vector2(1.0, -1.0), true)
	d.k.tube("iron", c - ax * back, c + ax * 0.4, 0.09, 0.09, 6, false, 0.45, Vector2(1.0, -1.0), true)
	d.k.kit.collider(c, Vector3(0.34, r * 2.0, r * 2.0), Basis(ax, Vector3.UP, u))


## The hidden room: reached through a doorway half-hidden behind a leaning slab and rubble in the end room's east wall.
func _hidden(d, id: String, loot: Dictionary) -> void:
	var slab: Vector3 = d.p(6.2, 1.2, 36.6)
	d.k.kit.box(d.trim, slab, Vector3(0.5, 2.4, 1.5), Basis(d.side, Vector3.UP, d.fwd) * Basis(Vector3.FORWARD, 0.4), true, 0.84)
	Dress.rubble(d.k, d.p(5.8, 0.0, 36.0), 1.5, 8, d.wall)
	d.lamp(10.5, 2.0, 38.0, 0.8, 6.0)
	d.k.chest(id, "iron", d.p(12.6, 0.3, 38.0), atan2(d.side.x, d.side.z) + PI, loot)
	d.k.kit.box("iron", d.p(7.95, 2.62, 40.1), Vector3(0.4, 0.05, 0.05), d.basis(), false, 0.6)      # its bracket, in the wall beside the door
	d.k.kit.lantern(d.p(8.08, 2.42, 40.1), Vector3(0.2, 0.3, 0.2), d.basis())


func _crypt(d, spec: Dictionary) -> void:
	_rooms(d, 6.0)
	var rng: RandomNumberGenerator = d.k.rng
	# antechamber: braziers, a bench, a notice
	d.k.fire(d.p(-3.2, 0.9, 1.5), 0.7, 1.4)
	d.k.fire(d.p(3.2, 0.9, 1.5), 0.7, 1.4)
	for s: float in [-1.0, 1.0]:
		_brazier(d, s * 3.2, 0.0, 1.5, 0.95)
		_prop(d, "bench", s * 3.1, 0.0, 5.3, Vector2(-s, 0.0), 0.0, Vector3(0.4, 0.5, 1.55))
	d.k.chest("uc_ante", "wood", d.p(-3.0, 0.1, 7.0), 0.0, {"grave_ash": 8, "grave_iron": 1})
	d.lamp(0.0, 3.4, 4.0, 1.0, 9.0)
	# the hall: two rows of columns, sarcophagi in the bays, sconces
	for i in 4:
		for s: float in [-1.0, 1.0]:
			d.column(s * 3.2, 12.0 + 5.0 * float(i), 6.0)
	for i in 4:
		d.sarcophagus(-5.0, 12.0 + 5.0 * float(i), 0.0, 0.0 if i != 2 else 0.5)
		d.sarcophagus(5.0, 12.0 + 5.0 * float(i), 0.0, 0.0 if i != 1 else -0.4)
		d.sconce(-5.6, 3.0, 13.0 + 5.0 * float(i), 1.0, 0.8)
		if i % 2 == 0:
			d.sconce(5.6, 3.0, 13.0 + 5.0 * float(i), -1.0, 0.8)
	Dress.carved_band(d.k, d.p(-5.9, 3.6, 9.0), d.p(-5.9, 3.6, 29.0), 20, Vector3(0.3, 0.45, 0.8), d.trim)
	Dress.carved_band(d.k, d.p(5.9, 3.6, 9.0), d.p(5.9, 3.6, 29.0), 20, Vector3(0.3, 0.45, 0.8), d.trim)
	Dress.strands(d.k, d.p(-5.0, 5.9, 9.0), d.p(5.0, 5.9, 9.0), 7, 1.6)
	Dress.rubble(d.k, d.p(1.0, 0.0, 22.0), 3.0, 14, d.wall)
	# the ossuary chapel: heaps of skulls and bones along its walls (forty skulls hung in its air, 24 Dec)
	for i in 40:                                # (the throws they took: what is laid after them stands where it stood)
		for j in 7:
			rng.randf()
		if i % 3 == 0:
			for j in 2:
				rng.randf()
	for hp: Vector3 in [Vector3(-13.6, 13.3, 0.8), Vector3(-13.7, 19.6, 0.75), Vector3(-10.9, 20.0, 0.6), Vector3(-8.2, 13.2, 0.7), Vector3(-8.1, 19.8, 0.8)]:
		BoneHeap.lay(d.k.kit, d.p(hp.x, 0.0, hp.y), hp.z, 0.3, int(hp.z * 44.0), 0.6)
	d.k.kit.candle_cluster(d.p(-11.0, 1.0, 16.5), 6, 0.3, rng)
	d.k.kit.box(d.trim, d.p(-11.0, 0.5, 16.5), Vector3(2.2, 1.0, 1.2), d.basis(), true, 0.9)
	d.lamp(-11.0, 2.6, 16.5, 1.0, 8.0)
	# the armoury: racks of spears and rusted shields, a weapon table
	d.k.beam("wood_big", d.p(7.6, 2.0, 12.17), d.p(14.8, 2.0, 12.17), 0.1, 0.12, false, 0.7)      # the rack's rail, on three brackets in the wall
	for u: float in [7.8, 11.2, 14.6]:
		d.k.beam("wood_big", d.p(u, 1.92, 11.95), d.p(u, 1.92, 12.2), 0.1, 0.1, false, 0.65)
	for i in 5:
		var rx := 8.0 + 1.5 * float(i)
		d.k.tube("iron", d.p(rx, 0.0, 12.78), d.p(rx + 0.3, 3.0, 12.02), 0.05, 0.03, 4, false, 0.55)       # leaning on the rail
		d.k.tube("wood_big", d.p(rx + 0.45, 0.0, 12.76), d.p(rx + 0.5, 2.5, 12.12), 0.04, 0.04, 4, false, 0.6)
		d.k.tube("iron", d.p(rx, 1.7, 21.05), d.p(rx, 1.7, 20.86), 0.42, 0.4, 14, false, 0.5, Vector2(1.0, -1.0), true)      # a round shield hung on the back wall, its boss
		d.k.tube("iron", d.p(rx, 1.7, 20.87), d.p(rx, 1.7, 20.76), 0.14, 0.05, 8, false, 0.7, Vector2(1.0, -1.0), true)
	_prop(d, "tavern_table", 11.0, 0.0, 16.5, Vector2(0.0, -1.0), 0.9, Vector3(2.05, 0.9, 1.0))
	d.lamp(11.0, 2.8, 16.5, 0.9, 8.0)
	# the crypt: a dais with the king's tomb, braziers, the reliquary chest, the hidden room's door
	d.blk(d.trim, -4.0, 4.0, 33.0, 37.5, 0.0, 0.4, 0.9)
	d.blk(d.trim, -1.6, 1.6, 33.8, 36.7, 0.4, 1.4, 0.92)
	d.k.kit.box(d.wall, d.p(0.0, 1.7, 35.2), Vector3(1.2, 0.6, 2.4), d.basis(), true, 0.98)
	for s: float in [-1.0, 1.0]:
		d.column(s * 5.6, 33.0, 6.4, 0.5)
		d.column(s * 5.6, 41.0, 6.4, 0.5)
		d.k.fire(d.p(s * 3.2, 1.2, 33.4), 0.9, 1.8)
		_brazier(d, s * 3.2, 0.4, 33.4, 1.25)
	_end_chest(d, "reliquary", "uc_main", {"grave_ash": 30, "grave_iron": 4, "relic_fragment": 3})
	d.lamp(0.0, 4.6, 36.0, 1.4, 12.0)
	_hidden(d, "uc_secret", {"grave_ash": 14, "grave_iron": 2, "relic_fragment": 1})
	# (TA7, 1 Dec: at yaw 0 its crates fell in the world's +x, on the way in from the door for this hall's way: turned so the camp's
	# own +x runs along the way, its crates and barrels stand by the -u wall and the door's line stays clear)
	Dress.camp(d.k, d.p(-2.4, 0.0, 4.0), atan2(-d.fwd.z, d.fwd.x), false)


func _cistern(d, spec: Dictionary) -> void:
	_rooms(d, 6.4)
	var rng: RandomNumberGenerator = d.k.rng
	d.k.fire(d.p(-3.2, 0.9, 1.5), 0.7, 1.4)
	_brazier(d, -3.2, 0.0, 1.5, 0.95)
	d.lamp(0.0, 3.4, 4.0, 1.0, 9.0)
	d.k.chest("cc_ante", "wood", d.p(3.0, 0.1, 6.8), 0.0, {"grave_ash": 8, "grave_iron": 1})
	# (30 Nov, MAP-2) the water 0.3 (it was 0.7: the walk's two end boards, 0.4, lay 0.3 under it and the next two, 0.68, 0.02 under), so
	# every board stands proud: 0.1 at the ends, 0.38 the next, 0.65 the middle. Sills at its four doorways (the front one runs on to the
	# first board)
	d.water(-6.0, 6.0, 8.8, 30.0, CISTERN_Y)
	_sill(d, true, 8.0, 0.0, CISTERN_Y + 0.05, 0.0, CISTERN_Y + 0.05)
	_sill(d, true, 30.0, 0.0, CISTERN_Y + 0.05)
	_sill(d, false, -6.8, 16.0, CISTERN_Y + 0.05)
	_sill(d, false, 6.0, 16.0, CISTERN_Y + 0.05)
	for i in 4:
		for s: float in [-1.0, 1.0]:
			d.column(s * 4.0, 12.0 + 5.0 * float(i), 6.4, 0.55)
	# the plank walk down the middle: boards on piles above the water
	for i in 11:
		var v := 9.2 + 2.0 * float(i)
		# the walk steps up from the floor and down again (connection check: its first board stood 0.95 m over the floor, more than a step;
		# the end boards, 0.4, stand 0.1 over the water: CISTERN_Y)
		var top := 0.95 if i >= 2 and i <= 8 else (0.4 if i == 0 or i == 10 else 0.68)
		d.blk("wood_big", -1.1, 1.1, v, v + 1.9, 0.0 if top < 0.9 else 0.78, top, 0.8)
		if i % 3 == 0:
			for s: float in [-1.0, 1.0]:
				d.k.tube("wood_big", d.p(s * 1.0, -0.5, v + 0.5), d.p(s * 1.0, 0.9, v + 0.5), 0.12, 0.12, 5, true, 0.7)
	for i in 4:
		d.sconce(-5.6, 3.2, 13.0 + 5.0 * float(i), 1.0, 0.9)
		d.sconce(5.6, 3.2, 13.0 + 5.0 * float(i), -1.0, 0.9)
	Dress.chain(d.k, d.p(-5.0, 5.8, 10.0), d.p(5.0, 5.8, 10.0), 1.2)
	Dress.strands(d.k, d.p(-5.0, 6.3, 9.0), d.p(5.0, 6.3, 29.0), 10, 1.6)
	# the pump room (west): wheels, a boiler, pipes down into the water
	for i in 2:
		_wheel(d, d.p(-14.4, 1.85, 14.3 + 3.55 * float(i)), d.side, 1.7, 0.65)      # side by side on the far wall, facing the door
	d.k.tube("iron", d.p(-13.0, 0.0, 12.8), d.p(-13.0, 4.4, 12.8), 0.35, 0.35, 8, true, 0.6)
	d.k.tube("iron", d.p(-13.0, 4.0, 12.8), d.p(-7.0, 4.0, 12.8), 0.22, 0.22, 6, false, 0.6)
	d.k.kit.box("iron", d.p(-12.0, 0.9, 19.5), Vector3(2.4, 1.8, 1.4), d.basis(), true, 0.6)
	d.k.fire(d.p(-12.0, 1.9, 19.5), 0.5, 1.2)
	d.lamp(-11.0, 3.0, 16.5, 1.0, 8.0)
	# the keeper's quarters (east): a bed, a desk with the log, a shelf, a stove
	_prop(d, "prop_bed_straw", 14.0, 0.0, 14.0, Vector2(0.0, -1.0), 0.0, Vector3(1.0, 0.6, 2.0))
	_prop(d, "tavern_table", 10.0, 0.0, 20.0, Vector2(0.0, -1.0), 1.0, Vector3(2.25, 1.0, 1.1))
	d.k.kit.box("wax", d.p(10.0, 1.025, 20.0), Vector3(0.7, 0.05, 0.5), d.basis(), false, 0.95)       # the log on the desk
	for i in 2:
		_prop(d, "prop_bookshelf", 14.7, 0.0, 17.27 + 1.46 * float(i), Vector2(-1.0, 0.0), 2.2, Vector3(0.45, 2.2, 1.46))
	d.k.kit.candle_cluster(d.p(10.6, 1.05, 20.0), 3, 0.15, rng)
	d.lamp(10.5, 2.6, 17.0, 1.0, 8.0)
	d.k.chest("cc_keeper", "wood", d.p(13.0, 0.1, 19.6), PI, {"grave_ash": 9, "grave_iron": 1})
	# the sluice vault: a great wheel on the end wall, a dais and the reliquary chest
	_wheel(d, d.p(0.0, 3.4, 43.3), -d.fwd, 2.2, 0.75)
	d.blk(d.trim, -4.0, 4.0, 33.0, 38.0, 0.0, 0.4, 0.9)
	d.k.fire(d.p(-3.0, 1.1, 33.6), 0.8, 1.6)
	d.k.fire(d.p(3.0, 1.1, 33.6), 0.8, 1.6)
	_end_chest(d, "reliquary", "cc_main", {"grave_ash": 28, "grave_iron": 4, "relic_fragment": 3})
	d.lamp(0.0, 4.6, 36.0, 1.3, 12.0)
	_hidden(d, "cc_secret", {"grave_ash": 14, "grave_iron": 2, "relic_fragment": 1})


func _cellar(d, spec: Dictionary) -> void:
	_rooms(d, 5.6)
	var rng: RandomNumberGenerator = d.k.rng
	d.k.fire(d.p(0.0, 0.5, 2.0), 0.6, 1.4)
	d.lamp(0.0, 3.4, 4.0, 1.0, 9.0)
	d.k.chest("wc_ante", "wood", d.p(3.0, 0.1, 6.8), 0.0, {"grave_ash": 8, "grave_iron": 1})
	# roots through every room: strands from the ceilings, buttress roots in the corners
	for q: Vector3 in [Vector3(3.0, 4.4, 3.6), Vector3(13.0, 5.6, 5.5), Vector3(22.0, 5.6, 5.5), Vector3(28.0, 5.6, 5.5), Vector3(36.0, 6.4, 6.5), Vector3(42.0, 6.4, 6.5)]:
		Dress.strands(d.k, d.p(-q.z, q.y + 0.05, q.x), d.p(q.z, q.y + 0.05, q.x), 9, 2.4, "bark")      # (v, that room's ceiling, its half width)
	for i in 14:
		var u := rng.randf_range(-5.5, 5.5)
		var v := rng.randf_range(10.0, 29.0)
		d.k.tube("bark", d.p(u, 5.6, v), d.p(u + rng.randf_range(-0.5, 0.5), 2.6, v + rng.randf_range(-0.5, 0.5)), 0.22, 0.05, 5, false, 0.7)
	for s: float in [-1.0, 1.0]:
		for v: float in [9.5, 29.5]:
			d.k.tube("bark", d.p(s * 5.6, 0.0, v), d.p(s * 4.2, 5.5, v + 0.5), 0.6, 0.25, 6, false, 0.75)
	# the hall: long tables, benches, hanging herbs on lines, jars on shelves, lamps
	for i in 4:                                    # four trestle tables end to end down the hall, benches along both sides
		_prop(d, "tavern_table", 0.0, 0.0, 12.97 + 2.02 * float(i), Vector2(1.0, 0.0), 0.9)
	d.k.kit.collider(d.p(0.0, 0.45, 16.0), Vector3(1.0, 0.9, 8.1), d.basis())
	for s: float in [-1.0, 1.0]:
		for i in 5:
			_prop(d, "bench", s * 1.1, 0.0, 12.96 + 1.52 * float(i), Vector2(-s, 0.0))
		d.k.kit.collider(d.p(s * 1.1, 0.25, 16.0), Vector3(0.4, 0.5, 7.6), d.basis())
	for i in 3:
		Dress.rope(d.k, d.p(-5.5, 3.9, 12.0 + 5.0 * float(i)), d.p(5.5, 3.9, 12.0 + 5.0 * float(i)), 0.4, 0.03)
		Dress.strands(d.k, d.p(-4.5, 3.9, 12.0 + 5.0 * float(i)), d.p(4.5, 3.9, 12.0 + 5.0 * float(i)), 8, 1.1, "bark")
	for i in 3:                                    # three shelves on the west wall, clear of the herb store's door, crocks and urns on them
		var sy := 0.95 + 0.85 * float(i)
		d.blk("wood_big", -6.05, -5.45, 10.5, 14.0, sy - 0.07, sy, 0.7)
		for bv: float in [10.8, 13.7]:
			d.k.beam("wood_big", d.p(-6.0, sy - 0.4, bv), d.p(-5.55, sy - 0.07, bv), 0.07, 0.07, false, 0.6)
		for j in 3:
			_prop(d, "prop_urn" if (i + j) % 3 == 1 else "prop_crock_set", -5.74, sy, 11.05 + 1.2 * float(j), Vector2(1.0, 0.12 * float(j - i)), 0.6 if (i + j) % 3 == 1 else 0.4)
	for i in 3:
		d.k.tube("iron", d.p(0.0, 5.65, 11.0 + 8.0 * float(i)), d.p(0.0, 3.3, 11.0 + 8.0 * float(i)), 0.025, 0.025, 4, false, 0.5)      # the rod it hangs by
		d.lamp(0.0, 3.2, 11.0 + 8.0 * float(i), 0.9, 8.0)
		d.k.kit.lantern(d.p(0.0, 3.2, 11.0 + 8.0 * float(i)), Vector3(0.22, 0.3, 0.22), d.basis())
	# the herb store (west): drying racks, sacks, a mortar bench; the bedroom (east): a nest of furs, a chest, a mirror
	for i in 4:
		_prop(d, "sig_bark_rack", -13.7, 0.0, 13.0 + 2.2 * float(i), Vector2(0.0, -1.0), 1.6, Vector3(2.37, 1.6, 0.5))
		Dress.strands(d.k, d.p(-14.4, 3.3, 12.5 + 2.2 * float(i)), d.p(-13.6, 3.3, 12.5 + 2.2 * float(i)), 4, 1.0, "bark")
	Dress.barrel(d.k, d.p(-8.0, 0.0, 19.5), 0.0, 1.1)
	Dress.crate(d.k, d.p(-8.2, 0.0, 13.0), 0.3, 0.9)
	d.lamp(-11.0, 2.8, 16.5, 0.9, 7.0)
	_prop(d, "prop_bed_straw", 11.0, 0.0, 17.0, Vector2(0.0, -1.0))
	# the mirror: a polished iron sheet in a wooden frame, its foot on the floor, leaning on the wall
	var lean: Basis = d.basis() * Basis(Vector3.BACK, -0.09)
	var mc: Vector3 = d.p(14.82, 1.02, 15.5)
	d.k.kit.box("wood_big", mc, Vector3(0.06, 2.0, 1.1), lean, true, 0.5)
	d.k.kit.box("iron", mc - lean.x * 0.035, Vector3(0.02, 1.72, 0.84), lean, false, 1.5)
	for s: float in [-1.0, 1.0]:
		d.k.kit.box("wood_big", mc - lean.x * 0.05 + lean.z * (s * 0.48), Vector3(0.06, 2.0, 0.14), lean, false, 0.75)
		d.k.kit.box("wood_big", mc - lean.x * 0.05 + lean.y * (s * 0.93), Vector3(0.05, 0.14, 0.84), lean, false, 0.75)
	d.k.chest("wc_bed", "wood", d.p(8.8, 0.1, 13.2), 0.0, {"grave_ash": 9, "grave_iron": 1})
	d.lamp(11.0, 2.6, 16.5, 0.9, 7.0)
	# the sanctum: a great cauldron on a fire, an altar of roots, the reliquary chest
	_prop(d, "prop_cauldron", 0.0, 0.0, 34.5, Vector2(0.3, -1.0), 2.0)              # on its own three feet, the fire round under its belly
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.9
		d.k.fire(d.p(cos(a) * 0.75, 0.02, 34.5 + sin(a) * 0.75), 0.6, 3.0, i == 0)
	d.k.kit.box("bark", d.p(-5.5, 0.7, 39.0), Vector3(1.4, 1.4, 3.0), d.basis(), true, 0.8)
	d.k.kit.candle_cluster(d.p(-5.5, 1.4, 39.0), 6, 0.3, rng)
	_end_chest(d, "reliquary", "wc_main", {"grave_ash": 30, "grave_iron": 4, "relic_fragment": 3})
	d.lamp(0.0, 4.2, 38.0, 1.3, 11.0)
	_hidden(d, "wc_secret", {"grave_ash": 14, "grave_iron": 2, "relic_fragment": 1})


func _flooded(d, spec: Dictionary) -> void:
	_rooms(d, 6.4)
	var rng: RandomNumberGenerator = d.k.rng
	d.k.fire(d.p(3.2, 0.9, 1.5), 0.7, 1.4)
	_brazier(d, 3.2, 0.0, 1.5, 0.95)
	d.lamp(0.0, 3.4, 4.0, 1.0, 9.0)
	d.k.chest("nc_ante", "wood", d.p(-3.0, 0.1, 7.0), 0.0, {"grave_ash": 8, "grave_iron": 1})
	# (30 Nov, MAP-2) the hall's water takes in the west chapel (the drowned one) and stops at the hall's east wall: the vestry is dry (the
	# sheet ran u -15..15 and drowned it and its chest). The end room's is 0.3 (it was 0.45: both daises, 0.4, lay 0.05 under it).
	# Sills where the water stops at a doorway: the hall's is 0.55, so its sills (0.6) have a step each side
	d.water(-15.0, 6.0, 8.8, 30.0, NAVE_Y)
	d.water(-7.0, 7.0, 30.8, 44.0, NAVE_END_Y)
	_sill(d, true, 8.0, 0.0, NAVE_Y + 0.05, 0.3, 0.3)                      # the antechamber's door (dry side, drowned side)
	_sill(d, true, 30.0, 0.0, NAVE_Y + 0.05, 0.3, NAVE_END_Y + 0.06)      # the end room's (the hall's step under its water, the end room's over)
	_sill(d, false, 6.0, 16.0, NAVE_Y + 0.05, 0.3, 0.3)                    # the vestry's
	_sill(d, false, 7.0, 38.0, NAVE_END_Y + 0.05)                          # the hidden room's, off the end room
	for i in 4:
		for s: float in [-1.0, 1.0]:
			d.column(s * 3.4, 12.0 + 5.0 * float(i), 6.4, 0.6)
	# the sunken altar mid-hall, half-sunk tombs in the bays, drowned banners, a pale light well of glass
	d.blk(d.trim, -2.5, 2.5, 19.0, 23.0, 0.0, 0.4, 0.9)
	d.blk(d.wall, -1.2, 1.2, 20.0, 22.0, 0.4, 1.6, 0.95)      # (30 Nov: its body began at 0.9 and floated 0.5 m over its step)
	d.k.kit.candle_cluster(d.p(0.0, 1.6, 21.0), 5, 0.25, rng)
	for i in 4:
		d.sarcophagus(-4.9, 12.0 + 5.0 * float(i), 0.0, 0.0 if i != 3 else 0.6, d.wall)
		d.sarcophagus(4.9, 12.0 + 5.0 * float(i), 0.0, 0.0, d.wall)
	for i in 4:
		d.sconce(-5.6, 3.2, 13.0 + 5.0 * float(i), 1.0, 0.9)
	var wq: Vector3 = d.p(0.0, 0.0, 25.5)
	# the light well: a grated opening in the vault, the shaft's stone pale over the bars and a cold lamp under it
	# (map audit: six lit sheets of glass read as one flat salmon card on the end wall)
	var wy := 6.4
	d.blk(d.trim, -1.6, 1.6, 23.6, 24.0, wy - 0.45, wy, 0.85, false)
	d.blk(d.trim, -1.6, 1.6, 27.0, 27.4, wy - 0.45, wy, 0.85, false)
	for s: float in [-1.0, 1.0]:
		d.blk(d.trim, s * 1.2 - 0.2 + s * 0.2, s * 1.2 + 0.2 + s * 0.2, 24.0, 27.0, wy - 0.45, wy, 0.85, false)
	for i in 5:
		d.k.kit.box("iron", d.p(-0.8 + 0.4 * float(i), wy - 0.3, 25.5), Vector3(0.07, 0.07, 3.0), d.basis(), false, 0.6)
	d.k.kit.box("chalk", d.p(0.0, wy - 0.04, 25.5), Vector3(2.4, 0.04, 3.0), d.basis(), false, 1.3)
	d.k.lamp(wq + Vector3.UP * 3.0, Color(0.6, 0.78, 1.0), 1.8, 11.0)
	Dress.banner(d.k, d.p(-5.7, 5.5, 12.0), d.fwd, 2.0, 3.6, d.side)
	Dress.banner(d.k, d.p(5.7, 5.5, 22.0), -d.fwd, 2.0, 3.0, -d.side)
	Dress.strands(d.k, d.p(-5.0, 6.3, 9.0), d.p(5.0, 6.3, 29.0), 9, 1.3, "chalk")
	Dress.rubble(d.k, d.p(0.0, 0.0, 27.0), 3.0, 12, d.wall)
	# the side rooms: west a drowned chapel (an altar, kneelers), east the vestry (chests, vestments on rails)
	d.k.kit.box(d.trim, d.p(-11.0, 0.5, 16.5), Vector3(2.4, 1.0, 1.2), d.basis(), true, 0.9)
	for i in 4:                                    # four kneelers in a row before the altar (30 Nov: all four stood in one spot)
		_prop(d, "prop_stool", -12.2 + 0.8 * float(i), 0.0, 14.4, Vector2(0.06 * (float(i) - 1.5), 1.0).normalized(), 0.5)
	d.lamp(-11.0, 2.8, 16.5, 0.9, 7.0)
	for i in 2:                                    # the vestment presses against the back wall
		_prop(d, "prop_cupboard", 10.2 + 1.6 * float(i), 0.0, 20.4, Vector2(0.0, -1.0), 0.0, Vector3(1.08, 1.87, 0.56))
	d.k.beam("wood_big", d.p(6.7, 3.2, 13.0), d.p(15.1, 3.2, 13.0), 0.1, 0.1, false, 0.7)      # wall to wall
	Dress.banner(d.k, d.p(8.5, 3.2, 13.0), d.side, 2.0, 2.4, d.fwd, "chalk")
	d.lamp(11.0, 2.8, 16.5, 0.9, 7.0)
	d.k.chest("nc_vestry", "wood", d.p(13.8, 0.1, 19.0), PI, {"grave_ash": 9, "grave_iron": 1})
	# the crypt of the unfinished: a dais, the reliquary chest, braziers, columns
	d.blk(d.trim, -4.0, 4.0, 33.0, 38.0, 0.0, 0.4, 0.9)
	for s: float in [-1.0, 1.0]:
		d.k.fire(d.p(s * 3.0, 1.1, 33.6), 0.8, 1.6)
		d.column(s * 5.6, 33.0, 6.4, 0.5)
		d.column(s * 5.6, 41.0, 6.4, 0.5)
	_end_chest(d, "reliquary", "nc_main", {"grave_ash": 28, "grave_iron": 4, "relic_fragment": 3})
	d.lamp(0.0, 4.6, 36.0, 1.3, 12.0)
	_hidden(d, "nc_secret", {"grave_ash": 14, "grave_iron": 2, "relic_fragment": 1})
