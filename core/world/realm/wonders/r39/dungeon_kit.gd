extends RefCounted
## The generator for the four door complexes (deep_halls.gd): a descending stair cut into a hillside and a string of rooms
## under it (WorldLanes.register_flight cuts the ground over the stair; the rooms lie below the natural ground, each with
## its own floor, walls and ceiling slab, so the hill above is never seen through). Local frame: `u` across, `v` along the
## way in (v = 0 where the stair arrives), `y` up from the floor. One OssKit per complex (a handful of meshes), with
## collision from the same faces; lights are unshadowed with distance fades; chests are loot_chest.gd.
## Build-time only; the complex is faded out by its caller's range (the halls 120 m, the caves 110 m).
## No class_name: preload by path.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")

const T := 0.8                          ## wall thickness
const DOOR_W := 2.6
const DOOR_H := 3.4
const MOUTH := 4.5                      ## m the cold room (Interiors) reaches back up the stair from its foot: the trailing camera's place

var k: WK
var o := Vector3.ZERO                   ## the stair's top: on the surface
var fwd := Vector3.FORWARD
var side := Vector3.RIGHT
var yf := 0.0
var run := 30.0
var wall := "stone_big"
var trim := "ruin_big"
var floor_key := "floor"
var ceil_key := "stone_big"
var light := Color(1.0, 0.66, 0.36)
var water_y := NAN
var count := {"rooms": 0}
var stair_key := ""                     ## the stair's treads and trench walls ("" = wall: the cellar's bark drew as metre-long streaks on them)


func p(u: float, y: float, v: float) -> Vector3:
	var q := o + fwd * (run + v) + side * u
	return Vector3(q.x, yf + y, q.z)


## Register a room box (u0..u1 across, v0..v1 along, h high) with the acoustic zones.
func zone(u0: float, u1: float, v0: float, v1: float, hh: float, room: String, label: String) -> void:
	var pts: Array[Vector3] = [p(u0, -0.6, v0), p(u1, hh, v0), p(u0, hh, v1), p(u1, -0.6, v1)]
	WK.acoustic(pts, room, label)
	# and a cold room (Interiors: no weather, no ground haze, no moths or mist banks; map audit: the night's blue haze and
	# its mist banks filled every hall and cave, because only the reverb knew they were indoors)
	# (TA7, 2 Dec: the box began at the stair's foot, and the camera trails him by 2.4-4 m: in the whole first room it stood on the
	# stair under the lintel, outside the box, and the drizzle's fog and rain filled the room. It reaches MOUTH m back up the stair;
	# the floor's -0.6 and the room's height cover the stair's rise there and the camera over it)
	var b0 := v0 - MOUTH if v0 <= 0.0 else v0
	var c := p((u0 + u1) * 0.5, (hh - 0.6) * 0.5, (b0 + v1) * 0.5)
	Interiors.add("under_%d_%d" % [roundi(c.x), roundi(c.z)], c, atan2(-side.z, side.x), Vector3((u1 - u0) * 0.5, (hh + 0.6) * 0.5, (v1 - b0) * 0.5), false)


## The kit frame's axes as columns, for boxes only: it is mirrored (side = fwd x up), which a box does not mind. A modelled piece laid in
## it comes out inside out: its normals point into the stone, so a two-sided material lit the floors, vaults, pillars and end walls from
## behind. mod() turns the piece instead.
func basis() -> Basis:
	return Basis(side, Vector3.UP, fwd)


## A module's frame, scaled (along u, up, along v): right-handed.
func mod(su: float, sy: float, sv: float) -> Basis:
	return Basis(-side * su, Vector3.UP * sy, fwd * sv)


## A box in the local frame: u0..u1, v0..v1, y0..y1.
func blk(key: String, u0: float, u1: float, v0: float, v1: float, y0: float, y1: float, shade := 1.0, solid := true) -> void:
	k.kit.box(key, p((u0 + u1) * 0.5, (y0 + y1) * 0.5, (v0 + v1) * 0.5), Vector3(u1 - u0, y1 - y0, v1 - v0), basis(), solid, shade)


## The modular masonry (tools/blender/ossuary_kit.py: WallBayA/B 2 x 1 x 0.8 coursed on both faces, FloorFlag 2 x 2 worn flags): each wall run and
## each room's floor lays these along its own layout. The kit still lays the run's solid (collision only); the bays are appended to the same
## surface key, so they cache and draw with the rest of the complex. Without the file the plain boxes draw.
const MODULES := "res://art/models/ossuary_kit.glb"
static var _mods := {}
const MASONRY := ["stone_big", "brick_big", "chalk"]                      ## the keys that are dressed masonry (the undercroft, the cisterns, the nave crypt)
const ROOTS := ["bark"]                                                     ## the witch's cellar: root walls (RootBayA/B)


static func module(n: String) -> ArrayMesh:
	if _mods.is_empty():
		var ps := load(MODULES) as PackedScene
		if ps != null:
			var inst := ps.instantiate()
			for c in inst.find_children("*", "MeshInstance3D", true, false):
				_mods[String(c.name).get_slice("__", 0)] = (c as MeshInstance3D).mesh as ArrayMesh
			inst.free()
		_mods["_loaded"] = true
	return _mods.get(n) as ArrayMesh


## A parapet run a -> b (the kit's parapet: wall and posts) as coursed ParapetBay pieces: the kit lays its solids with the visual off.
static func parapet_run(k: OssKit, key: String, a: Vector3, b: Vector3, h := 1.0, t := 0.35) -> void:
	var m := module("ParapetBay")
	k.visual = false
	k.parapet(key, a, b, h, t)
	k.visual = true
	if m == null:
		k.parapet(key, a, b, h, t)
		return
	var d := b - a
	var along := Vector3(d.x, 0.0, d.z).normalized()
	var n := maxi(1, roundi(d.length()))
	var bas := Basis(along * (d.length() / float(n)), Vector3.UP * (h / 1.0), along.cross(Vector3.UP).normalized() * (t / 0.3))
	for i in n:
		k.append_mesh(key, m, Transform3D(bas, a.lerp(b, (float(i) + 0.5) / float(n)) + Vector3.UP * (h * 0.5)))


## Worn flags over a floor rectangle (x0..x1, z0..z1, top at y): 2 m tiles stretched to fit, skipping any that overlap `hole` (xz).
static func flag_rect(k: OssKit, key: String, x0: float, x1: float, z0: float, z1: float, y: float, hole := Rect2()) -> void:
	var m := module("FloorFlag")
	if m == null:
		return
	var nx := maxi(1, roundi((x1 - x0) / 2.0))
	var nz := maxi(1, roundi((z1 - z0) / 2.0))
	var sx := (x1 - x0) / float(nx)
	var sz := (z1 - z0) / float(nz)
	for i in nx:
		for j in nz:
			var c := Vector2(x0 + (float(i) + 0.5) * sx, z0 + (float(j) + 0.5) * sz)
			if hole.size != Vector2.ZERO and Rect2(c - Vector2(sx, sz) * 0.5, Vector2(sx, sz)).intersects(hole):
				continue
			k.append_mesh(key, m, Transform3D(Basis(Vector3.RIGHT * (sx * 0.5), Vector3.UP, Vector3.BACK * (sz * 0.5)), Vector3(c.x, y - 0.058, c.y)))


## Worn flags over a round floor (centre c, radius r): tiles whose centres lie within r - 1.
static func flag_disc(k: OssKit, key: String, c: Vector3, r: float) -> void:
	var m := module("FloorFlag")
	if m == null:
		return
	var x := -r
	while x < r:
		var z := -r
		while z < r:
			if Vector2(x + 1.0, z + 1.0).length() <= r - 1.0:
				k.append_mesh(key, m, Transform3D(Basis.IDENTITY, Vector3(c.x + x + 1.0, c.y - 0.058, c.z + z + 1.0)))
			z += 2.0
		x += 2.0


## Ribbed vault bays (CeilBay) under a roof slab over the rectangle x0..x1, z0..z1, underside at y (the slab is the caller's).
static func ceil_rect(k: OssKit, key: String, x0: float, x1: float, z0: float, z1: float, y: float) -> void:
	var m := module("CeilBay")
	if m == null:
		return
	var nx := maxi(1, roundi((x1 - x0) / 2.0))
	var nz := maxi(1, roundi((z1 - z0) / 2.0))
	var sx := (x1 - x0) / float(nx)
	var sz := (z1 - z0) / float(nz)
	for i in nx:
		for j in nz:
			k.append_mesh(key, m, Transform3D(Basis(Vector3.RIGHT * (sx * 0.5), Vector3.UP, Vector3.BACK * (sz * 0.5)), Vector3(x0 + (float(i) + 0.5) * sx, y, z0 + (float(j) + 0.5) * sz)))


## A modelled shell glb stood under `parent` at `at` (WestKit's set materials).
static func place(parent: Node3D, file: String, at: Vector3) -> Node3D:
	var root := WestKit.place(parent, file, Transform3D(Basis.IDENTITY, at), {})
	if root != null:
		root.transform = Transform3D(Basis.IDENTITY, at)    # `at` is in the parent's frame (the hall's local C), not the world's: WestKit.place sets a global transform (crypt_r34_test: the pit hall's shell stood 340 m off)
	return root


## Run `f(k)` (a builder that lays kit boxes) with the kit's visual off: its solids, skulls and candles stay, its drawn faces are a model's.
static func quiet(k: OssKit, f: Callable) -> void:
	k.visual = false
	f.call(k)
	k.visual = true


## Worn flags over a floor annulus r0..r1 about c (tiles on a 2 m grid whose centres lie in it) within the sector a0..a1 (rad, a1 - a0 <= TAU).
static func flag_annulus(k: OssKit, c: Vector3, r0: float, r1: float, a0 := 0.0, a1 := TAU) -> void:
	var m := module("FloorFlag")
	if m == null:
		return
	var x := -r1
	while x < r1:
		var z := -r1
		while z < r1:
			var r := Vector2(x + 1.0, z + 1.0).length()
			if r >= r0 and r <= r1 and (a1 - a0 >= TAU - 0.01 or fposmod(atan2(z + 1.0, x + 1.0) - a0, TAU) < a1 - a0):
				k.append_mesh("floor", m, Transform3D(Basis.IDENTITY, c + Vector3(x + 1.0, -0.058, z + 1.0)))
			z += 2.0
		x += 2.0


## Any plain wall box (centre, size (along, height, thickness), basis (along, up, across)) as coursed bays: the kit lays its solid with the visual off.
## For the Ossuary's own wall runs (ossuary.gd _wall); without ossuary_kit.glb the plain box draws.
static func bay_box(k: OssKit, key: String, c: Vector3, size: Vector3, bas: Basis, shade := 1.0) -> void:
	var ma := module("WallBayA")
	var mb := module("WallBayB")
	k.visual = false
	k.box(key, c, size, bas, true, shade)
	k.visual = true
	if ma == null or mb == null:
		k.box(key, c, size, bas, false, shade)
		return
	var ex := bas.x.normalized()
	var nb := maxi(1, roundi(size.x / 2.0))
	var rows := maxi(1, roundi(size.y))
	var sy := size.y / float(rows)
	var bb := Basis(ex * (size.x / float(nb) / 2.0), Vector3.UP * sy, bas.z.normalized() * (size.z / 0.8))
	for i in nb:
		for j in rows:
			k.append_mesh(key, ma if (i + j) % 2 == 0 else mb, Transform3D(bb, c + ex * ((float(i) + 0.5) * size.x / float(nb) - size.x * 0.5) + Vector3.UP * ((float(j) + 0.5) * sy - size.y * 0.5)))


## A wall run u0..u1 x v0..v1 x y0..y1 as coursed bays along its long axis (`along_u`: the run goes along u).
func bays(key: String, u0: float, u1: float, v0: float, v1: float, y0: float, y1: float, shade: float, along_u: bool) -> void:
	var pre := "RootBay" if key in ROOTS else "WallBay"
	var ma := module(pre + "A")
	var mb := module(pre + "B")
	if ma == null or mb == null or not (key in MASONRY or key in ROOTS):           # (the caves and the root cellar share this kit: their rock and root walls stay as they were)
		blk(key, u0, u1, v0, v1, y0, y1, shade)
		return
	k.kit.visual = false
	blk(key, u0, u1, v0, v1, y0, y1, shade)
	k.kit.visual = true
	var len := (u1 - u0) if along_u else (v1 - v0)
	var nb := maxi(1, roundi(len / 2.0))
	var rows := maxi(1, roundi((y1 - y0) / 1.0))
	var sx := len / float(nb) / 2.0
	var sy := (y1 - y0) / float(rows)
	for i in nb:
		for j in rows:
			var a := (u0 if along_u else v0) + (float(i) + 0.5) * len / float(nb)
			var y := y0 + (float(j) + 0.5) * sy
			var bas := mod(sx, sy, 1.0) if along_u else Basis(fwd * sx, Vector3.UP * sy, side)
			var at := p(a, y, (v0 + v1) * 0.5) if along_u else p((u0 + u1) * 0.5, y, a)
			k.kit.append_mesh(key, ma if (i + j) % 2 == 0 else mb, Transform3D(bas, at))


## A floor slab's visible face as worn flags (the slab is the kit's, collision only).
func flags(key: String, u0: float, u1: float, v0: float, v1: float, y_top: float) -> void:
	var m := module("FloorFlag")
	if m == null:
		return                                   # (no module file: the slab's own box face shows)
	var nu := maxi(1, roundi((u1 - u0) / 2.0))
	var nv := maxi(1, roundi((v1 - v0) / 2.0))
	var su := (u1 - u0) / float(nu) / 2.0
	var sv := (v1 - v0) / float(nv) / 2.0
	for i in nu:
		for j in nv:
			k.kit.append_mesh(key, m, Transform3D(mod(su, 1.0, sv), p(u0 + (float(i) + 0.5) * (u1 - u0) / float(nu), y_top - 0.06, v0 + (float(j) + 0.5) * (v1 - v0) / float(nv))))



## A wall running along u at depth v..v+T, with doorways centred on `gaps` (u values); lintels over them.
func wall_u(v: float, u0: float, u1: float, gaps: Array, h: float, key := "") -> void:
	var key2 := wall if key == "" else key
	var cuts: Array = [u0]
	for g: Variant in gaps:
		cuts.append(float(g) - DOOR_W * 0.5)
		cuts.append(float(g) + DOOR_W * 0.5)
	cuts.append(u1)
	for i in range(0, cuts.size(), 2):
		if float(cuts[i + 1]) - float(cuts[i]) > 0.05:
			bays(key2, float(cuts[i]), float(cuts[i + 1]), v, v + T, 0.0, h, 0.96, true)
	for g: Variant in gaps:
		blk(trim, float(g) - DOOR_W * 0.5 - 0.15, float(g) + DOOR_W * 0.5 + 0.15, v - 0.05, v + T + 0.05, DOOR_H, DOOR_H + 0.35, 0.86)
		blk(trim, float(g) - DOOR_W * 0.5 - 0.3, float(g) - DOOR_W * 0.5, v - 0.08, v + T + 0.08, 0.0, DOOR_H, 0.88)
		blk(trim, float(g) + DOOR_W * 0.5, float(g) + DOOR_W * 0.5 + 0.3, v - 0.08, v + T + 0.08, 0.0, DOOR_H, 0.88)
		if DOOR_H + 0.35 < h:
			# (24 Dec, flicker) the door's own width: 0.15 m wider each side it lay in the face of the wall beside it
			bays(key2, float(g) - DOOR_W * 0.5, float(g) + DOOR_W * 0.5, v, v + T, DOOR_H + 0.35, h, 0.96, true)


## A wall running along v at u..u+T, doorways centred on `gaps` (v values).
func wall_v(u: float, v0: float, v1: float, gaps: Array, h: float, key := "") -> void:
	var key2 := wall if key == "" else key
	var cuts: Array = [v0]
	for g: Variant in gaps:
		cuts.append(float(g) - DOOR_W * 0.5)
		cuts.append(float(g) + DOOR_W * 0.5)
	cuts.append(v1)
	for i in range(0, cuts.size(), 2):
		if float(cuts[i + 1]) - float(cuts[i]) > 0.05:
			bays(key2, u, u + T, float(cuts[i]), float(cuts[i + 1]), 0.0, h, 0.96, false)
	for g: Variant in gaps:
		blk(trim, u - 0.05, u + T + 0.05, float(g) - DOOR_W * 0.5 - 0.15, float(g) + DOOR_W * 0.5 + 0.15, DOOR_H, DOOR_H + 0.35, 0.86)
		blk(trim, u - 0.08, u + T + 0.08, float(g) - DOOR_W * 0.5 - 0.3, float(g) - DOOR_W * 0.5, 0.0, DOOR_H, 0.88)
		blk(trim, u - 0.08, u + T + 0.08, float(g) + DOOR_W * 0.5, float(g) + DOOR_W * 0.5 + 0.3, 0.0, DOOR_H, 0.88)
		if DOOR_H + 0.35 < h:
			bays(key2, u, u + T, float(g) - DOOR_W * 0.5, float(g) + DOOR_W * 0.5, DOOR_H + 0.35, h, 0.96, false)


## A room u0..u1 x v0..v1 (interior), h high. `r` = {front, gaps_front, gaps_back, gaps_left, gaps_right, no_left, no_right, key}.
## A side with no wall of its own (no_left / no_right: the next room's wall stands there) stops in the middle of that wall: run on to its
## far face, the floor, the roof slab's edge and the back wall's end lay in the next room's own wall and flickered through it.
func room(u0: float, u1: float, v0: float, v1: float, h: float, r := {}) -> void:
	count.rooms += 1
	var ul := u0 - (T * 0.5 if bool(r.get("no_left", false)) else T)
	var ur := u1 + (T * 0.5 if bool(r.get("no_right", false)) else T)
	# (flicker scan: the floors of two rooms overlap in the doorway between them and lay their tops in one plane: each room's sits 2.5 mm
	# lower. 24 Dec: was 1.3 mm, and a box's own face inset, to 1.7 mm between two slabs, could take it back: the witch's cellar's doorways)
	if module("FloorFlag") != null and wall in MASONRY:
		k.kit.visual = false
		blk(floor_key, ul, ur, v0 - T, v1 + T, -0.6, -0.0025 * float(count.rooms), 0.9)
		k.kit.visual = true
		flags(floor_key, ul, ur, v0 - T, v1 + T, -0.0025 * float(count.rooms))
	else:
		blk(floor_key, ul, ur, v0 - T, v1 + T, -0.6, -0.0025 * float(count.rooms), 0.9)
	_ceiling(ul, ur, v0 - T, v1 + T, h)
	# (W31's scan, 1 Dec: under the ribbed vault bays the walls stopped at the springing line, h, and every lunette between two ribs
	# along a wall looked out into the dark of the hill: a long slit over each wall. The walls rise into the slab, to its top.)
	var wh := h + 0.9 if (module("CeilBay") != null and ceil_key in MASONRY) else h
	if bool(r.get("front", false)):
		wall_u(v0 - T, ul, ur, r.get("gaps_front", []), wh)
	wall_u(v1, ul, ur, r.get("gaps_back", []), wh)
	if not bool(r.get("no_left", false)):
		wall_v(u0 - T, v0, v1, r.get("gaps_left", []), wh)
	if not bool(r.get("no_right", false)):
		wall_v(u1, v0, v1, r.get("gaps_right", []), wh)


## A room's ceiling slab: the kit's solid (visual off) and, in the masonry halls, ribbed vault bays (ossuary_kit.glb CeilBay) under it.
func _ceiling(u0: float, u1: float, v0: float, v1: float, h: float) -> void:
	var m := module("CeilBay")
	if m == null or not ceil_key in MASONRY:
		blk(ceil_key, u0, u1, v0, v1, h, h + 0.9, 0.8)
		return
	k.kit.visual = false
	blk(ceil_key, u0, u1, v0, v1, h, h + 0.9, 0.8)
	k.kit.visual = true
	var nu := maxi(1, roundi((u1 - u0) / 2.0))
	var nv := maxi(1, roundi((v1 - v0) / 2.0))
	# (24 Dec, flicker) the drawn vault stops 2 cm inside the walls' far faces: its edge lay in their plane, so in the next room a band
	# of the vault's stone shimmered through the wall at the springing line
	u0 += 0.02
	u1 -= 0.02
	v0 += 0.02
	v1 -= 0.02
	var su := (u1 - u0) / float(nu) / 2.0
	var sv := (v1 - v0) / float(nv) / 2.0
	for i in nu:
		for j in nv:
			k.kit.append_mesh(ceil_key, m, Transform3D(mod(su, 1.0, sv), p(u0 + (float(i) + 0.5) * (u1 - u0) / float(nu), h, v0 + (float(j) + 0.5) * (v1 - v0) / float(nv))))


func lamp(u: float, y: float, v: float, e := 1.0, rng_m := 8.0) -> void:
	k.lamp(p(u, y, v), light, e, rng_m)


## A wall sconce: an iron bracket, a lit glass and a small light.
func sconce(u: float, y: float, v: float, face: float, e := 0.9) -> void:
	var q := p(u, y, v)
	k.kit.box("iron", q, Vector3(0.1, 0.1, 0.3), basis(), false, 0.6)
	k.kit.lantern(q + Vector3.UP * 0.2, Vector3(0.2, 0.3, 0.2), basis())
	k.lamp(q + Vector3.UP * 0.3 + side * face * 0.4, light, e, 7.0)


func column(u: float, v: float, h: float, r := 0.5) -> void:
	var m := module("PierShaft")
	var modelled := m != null and wall in MASONRY
	if modelled:
		k.kit.visual = false                       # (the shaft's solid stays the kit's; its drums are the kit's modular PierShaft)
	k.tube(wall, p(u, 0.0, v), p(u, h, v), r, r * 0.9, 8, true, 0.95, Vector2(1.0, -1.0), false)
	if modelled:
		k.kit.visual = true
		var n := maxi(1, roundi(h))
		for j in n:
			k.kit.append_mesh(wall, m, Transform3D(mod(r * 2.0 * 0.95, h / float(n), r * 2.0 * 0.95), p(u, (float(j) + 0.5) * h / float(n), v)))
	k.kit.box(trim, p(u, 0.2, v), Vector3(r * 2.6, 0.4, r * 2.6), basis(), true, 0.85)
	k.kit.box(trim, p(u, h - 0.25, v), Vector3(r * 2.6, 0.5, r * 2.6), basis(), true, 0.85)


## A sarcophagus: a plinth, a chest-like body, a slightly slid lid.
func sarcophagus(u: float, v: float, yaw: float, slid := 0.0, key := "") -> void:
	var key2 := wall if key == "" else key
	var b := Basis(Vector3.UP, yaw) * basis()
	k.kit.box(key2, p(u, 0.2, v), Vector3(1.3, 0.4, 2.7), b, true, 0.86)
	k.kit.box(key2, p(u, 0.75, v), Vector3(1.1, 0.7, 2.4), b, true, 0.96)
	var lid := p(u, 1.2, v) + (b * Vector3(0.0, 0.0, 1.0)) * slid
	k.kit.box(trim, lid, Vector3(1.25, 0.22, 2.55), Basis(Vector3.UP, 0.0) * b * Basis(Vector3.UP, slid * 0.15), false, 0.9)


func water(u0: float, u1: float, v0: float, v1: float, y: float) -> void:
	water_y = yf + y
	k.water_plane(p((u0 + u1) * 0.5, y, (v0 + v1) * 0.5), atan2(fwd.x, fwd.z), Vector2(u1 - u0, v1 - v0), 120.0)


## The stair from the surface down to the floor, with walls up each side to the ground.
func stair(width := 3.2) -> void:
	var top := o
	var sk := stair_key if stair_key != "" else wall
	var bot := Vector3(o.x + fwd.x * run, yf, o.z + fwd.z * run)
	var rise := top.y - yf
	var steps := maxi(8, int(ceilf(rise / WK.RISER)))           # (the one riser: 0.4 m was knee height)
	k.kit.stairs(sk, top, bot, width, steps, yf - 0.6)
	forecourt(width)
	shoulders(width)
	var n := 10
	for j in n:
		var t0 := float(j) / float(n)
		var t1 := float(j + 1) / float(n)
		var v0 := run * t0
		var v1 := run * t1
		var mid := o + fwd * ((v0 + v1) * 0.5)
		var gy := WK.h(mid.x, mid.z)
		var ytop := maxf(gy, lerpf(top.y, yf, (t0 + t1) * 0.5)) + 0.9
		var ybot := lerpf(top.y, yf, t1) - 0.8
		var vend := v1 + 0.025 if j < n - 1 else run - T + 0.1        # (the last ends inside the first room's front wall: it came 2.5 cm out of it beside the door)
		for s: float in [-1.0, 1.0]:
			var c := o + fwd * ((v0 - 0.025 + vend) * 0.5) + side * (s * (width * 0.5 + 0.5))
			var yt := maxf(ytop, _shoulder_y(s, (v0 + v1) * 0.5) + 0.9)       # (the hill beside the stair can stand higher than over it)
			k.kit.box(sk, Vector3(c.x, (yt + ybot) * 0.5, c.z), Vector3(0.9, yt - ybot, vend - v0 + 0.025), basis(), true, 0.9)
		if j % 3 == 1:
			# the lamp's iron sits on the trench wall, on a bracket sunk into it (grounding check: it hung 2.4 m over the stair, 16 m over the
			# flank at cave 3: the height was added to the mouth's own height)
			var sy := lerpf(top.y, yf, (t0 + t1) * 0.5)
			var lp := mid + side * (width * 0.5 - 0.1)
			lp.y = minf(sy + 2.4, ytop - 0.3)
			k.kit.box("iron", lp + side * 0.1, Vector3(0.4, 0.12, 0.12), basis(), false, 0.6)
			k.lamp(lp, light, 0.8, 6.5)


const CUT := 3.2                        ## the half width a stair's cut is registered with (WorldLanes.register_flight): the land's lines at 1.7..3.8 m
                                        ## are always cut, so no turf comes up inside the walls whichever way a stair falls on the grid


## How far out on side `s` (-1 / 1) the land stands at its own height again: the first line of its 2 m grid the cut does not take
## (TerrainStamp.apply takes CUT + 0.6). The land's grid and every stair are axis-aligned.
func _turf_line(s: float) -> float:
	var ax := 2 if absf(fwd.x) > 0.5 else 0
	var g0: float = WK.Land.GZ0 if ax == 2 else WK.Land.GX0
	var u := fposmod((g0 - o[ax]) * signf(side[ax]) * s, WK.Land.STEP)
	while u <= CUT + 0.6:
		u += WK.Land.STEP
	return u


## The turf's height beside the stair on side `s`, `v` m down it from its head (a levelled site's own floor where one reaches there).
func _shoulder_y(s: float, v: float) -> float:
	var q := o + fwd * v + side * (s * (_turf_line(s) + 0.45))
	var st := WorldLanes.site_at(Vector2(q.x, q.z), 0.6)
	return float(st.floor_y) if bool(st.get("level", false)) else WK.h(q.x, q.z)


## The stair's shoulders: the land is cut on its 2 m grid, wider than the masonry, and between the trench walls and the turf lay a ditch
## as deep as the stair, too steep to climb out of. Broad slabs cover it on both sides, from the wall to a step on to the uncut turf,
## lying as the hillside lies, down to the rock over the door (portal_frame).
func shoulders(width: float) -> void:
	var sk := stair_key if stair_key != "" else wall
	var end := run + _row().x
	var n := maxi(2, roundi(end / 1.9))
	for s: float in [-1.0, 1.0]:
		var u0 := width * 0.5 + 0.5
		var u1 := _turf_line(s) + 0.45
		for j in n:
			var a := o + fwd * (end * float(j) / float(n)) + side * (s * (u0 + u1) * 0.5)
			var b := o + fwd * (end * float(j + 1) / float(n)) + side * (s * (u0 + u1) * 0.5)
			a.y = _shoulder_y(s, end * float(j) / float(n)) - 0.26
			b.y = _shoulder_y(s, end * float(j + 1) / float(n)) - 0.26
			k.kit.box(sk, (a + b) * 0.5, Vector3(u1 - u0, 0.6, a.distance_to(b) + 0.03), WK.frame(b - a), true, 0.78 + 0.05 * float(j % 3))


## The mouth at the stair's foot (TA7, 1 Dec: a heightfield cannot make a doorway; the one row of 2 m land cells between the stair's cut
## and the hill over the first room stood across every cave's and hall's door, and the cut's falloff sank the hill into the first room's
## roof). The hill past the foot stays where it is and that row comes out of the land (TerrainStamp.portals; registered on every build).
## The land's grid and every cave's and hall's way are axis-aligned (quarter-turn yaws).
func portal() -> void:
	var row := _row()
	TerrainStamp.portals.append({"keep": _wrect(-9.0, 9.0, 0.01, 6.0), "hole": _wrect(-9.0, 9.0, row.x + 0.5, row.y - 0.5)})
	# nothing grows up through the stair's shoulders (a site that cuts nothing)
	WorldLanes.register_site("beside_" + String(k.host.name), _wrect(-_turf_line(-1.0) - 0.5, _turf_line(1.0) + 0.5, -run, row.x), yf, o.y + 60.0)
	# (TA7, 1 Dec) a hermit's place built earlier on this stair's ground moves off it (caches 0 and 5 stood on the Root Cave's and the
	# King's Undercroft's stairs: those keep fixed spots, or test only their rooms)
	var way := _wrect(-6.4, 6.4, -run - 7.0, 1.0)
	for st: Dictionary in WorldLanes.sites.duplicate():
		var nm := String(st.name)
		if nm.begins_with("wonder_hermit_") and WorldLanes.site_hits_rect(st, way, 0.0):
			_move_hermit(st, way)


## A hermit's place (its kit's host, a Node3D at the origin holding everything in world space, and its levelled terrace) carried whole
## to the nearest spot that suits a hermit as hermit_caches.gd chooses one (off the ways and the towns, dry, a 14 m pad clear of every
## site and this way, at most 1.0 m of fall: its pad's footing reaches 1.8 m down), rings 4 m apart out to 240 m. Where none is found it stays.
func _move_hermit(st: Dictionary, way: Rect2) -> void:
	var nm := String(st.name)
	var host := k.host.get_parent().get_node_or_null("HermitCache" + nm.trim_prefix("wonder_hermit_")) as Node3D
	var c0 := Vector2((st.circle as Vector3).x, (st.circle as Vector3).y)
	if host == null:
		return
	WorldLanes.sites.erase(st)
	WorldLanes.sites_changed()
	var why := {}
	for strict: bool in [true, false]:                         # (then only the masses: a wonder's, hall's, cave's, place's or raid's ground)
		for ri in range(1, 61):
			for ai in 24:
				var q := c0 + Vector2.from_angle(TAU * float(ai) / 24.0) * 4.0 * float(ri)
				var pad := Rect2(q - Vector2(7.0, 7.0), Vector2(14.0, 14.0))
				if not RealmLayout.BOUNDS.grow(-20.0).has_point(q) or WK.in_town(q, 20.0):
					WK.rej(why, "edge/town")
					continue
				if WK.wet(q.x, q.y) or RealmLayout.path_dist(q) < 12.0:
					WK.rej(why, "water/way")
					continue
				if pad.grow(2.0).intersects(way) or (WK.site_hit(pad, 0.0) if strict else _mass(pad)):
					WK.rej(why, "site")
					continue
				var sp := WK.span(q, Vector2(7.0, 7.0), 0.0)
				if sp.x == INF or sp.y - sp.x > 1.0:
					WK.rej(why, "slope")
					continue
				var lvl := (sp.x + sp.y) * 0.5
				var d := Vector3(q.x - c0.x, lvl - float(st.floor_y), q.y - c0.y)
				for ch in host.get_children():                       # (the host stays at the origin: the layout audit reads its pieces)
					if ch is Node3D:
						(ch as Node3D).position += d
				for key: StringName in host.get_meta_list():
					if host.get_meta(key) is Vector3:
						host.set_meta(key, (host.get_meta(key) as Vector3) + d)
				WorldLanes.register_terrace(nm, q, 8.0, lvl)
				print("WONDER %s: hermit's place %s stood on its stair: moved %.0f m to %s" % [k.host.name, nm, d.length(), q])
				return
	WorldLanes.sites.append(st)
	print("WONDER %s: hermit's place %s stands on its stair and found no spot within 240 m: %s" % [k.host.name, nm, WK.rejected(why)])


## A wonder's, a hall's, a cave's, a place's or a raid's ground in `r` (the wayside's small dressing sites left out).
static func _mass(r: Rect2) -> bool:
	for st: Dictionary in WorldLanes.sites:
		var nm := String(st.name)
		if (nm.begins_with("wonder_") or nm.begins_with("raid_") or nm.begins_with("poi_") or nm.begins_with("hall_") or nm.begins_with("cave")) and WorldLanes.site_hits_rect(st, r, 1.0):
			return true
	return false


## The land's cell row the stair's foot lies in, as a v range [v0, v1] (v0 in (-2, 0]).
func _row() -> Vector2:
	var ax := 0 if absf(fwd.x) > 0.5 else 2
	var s := signf(fwd[ax])
	var g0: float = WK.Land.GX0 if ax == 0 else WK.Land.GZ0
	var f := o[ax] + fwd[ax] * run                              # the foot along the way
	var c0 := g0 + floorf((f - g0) / WK.Land.STEP) * WK.Land.STEP
	var va := (c0 - f) * s
	var vb := (c0 + WK.Land.STEP - f) * s
	return Vector2(minf(va, vb), maxf(va, vb))


## The rock that fills the mouth's row round the way in (kit geometry, solid): jambs from under the floor to over the hill beside the
## trench (`width`, the stair's: its walls' outer faces) and beside the room (`room_half`, its walls' outer faces), a lintel over both from
## `head` up; the top in 2 m lengths across, each 0.35 over the highest natural ground under it (the cut only lowers it).
func portal_frame(width: float, room_half: float, head: float) -> void:
	var row := _row()
	var v0 := row.x - 0.4
	var v1 := row.y + 0.4
	var tw := width * 0.5 + 0.9
	var n := 10
	for j in n:
		var ua := -10.4 + 20.8 * float(j) / float(n)
		var ub := ua + 20.8 / float(n)
		var top := head + 1.0
		for uq: float in [ua, (ua + ub) * 0.5, ub]:
			for vq: float in [v0, (v0 + v1) * 0.5, v1]:
				var q := p(uq, 0.0, vq)
				top = maxf(top, WK.h(q.x, q.z) - yf + 0.35)
		blk("cave", ua, ub, v0, v1, head, top, 0.9)
		for sgn: float in [-1.0, 1.0]:                          # the jambs: this length's part outside the way in
			var lo := minf(ua * sgn, ub * sgn)
			var hi := maxf(ua * sgn, ub * sgn)
			for part: Array in [[tw, v0, -0.1, -1.2], [room_half, -0.1, v1, -0.6]]:        # (they meet inside the front wall, v -0.8 .. 0: ended on its inner face the rock showed between the blocks)
				var a := maxf(lo, float(part[0]))
				if a < hi:
					blk("cave", minf(a * sgn, hi * sgn), maxf(a * sgn, hi * sgn), float(part[1]), float(part[2]), float(part[3]), head, 0.9)


## The world rect (xz) of the kit-frame rect u0..u1 x v0..v1.
func _wrect(u0: float, u1: float, v0: float, v1: float) -> Rect2:
	var a := p(u0, 0.0, v0)
	var b := p(u1, 0.0, v1)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z)))


## The mouth's forecourt (zone fit): a paved apron flush with the stair's top, running out from it, and steps down to the ground where
## the hillside falls away in front of the door (the door sat 0.3-1.8 m over the ground 1.2 m before it: a lip nobody could step onto).
func forecourt(width := 3.2) -> void:
	var out := -fwd
	var court := 3.2
	var w := width + 1.4
	k.kit.box(wall, o + out * (court * 0.5) + Vector3.DOWN * 0.8, Vector3(w, 1.6, court), basis(), true, 0.92)
	var tp := o + out * court
	var t := court
	while t < court + 14.0:
		var q := o + out * t
		if WK.h(q.x, q.z) >= o.y - (t - court) * 0.55 - 0.15:
			break
		t += 1.0
	var fq := o + out * t
	var gy := WK.h(fq.x, fq.z)
	if o.y - WK.h(tp.x, tp.z) < 0.3 and o.y - gy < 0.3:
		return
	t = maxf(t, court + 1.5)
	fq = o + out * t
	gy = WK.h(fq.x, fq.z)
	var foot := Vector3(fq.x, minf(gy, o.y - (t - court) * 0.55) - 0.1, fq.z)
	var steps := maxi(2, int(ceilf((o.y - foot.y) / WK.RISER)))
	k.kit.stairs(wall, foot, Vector3(tp.x, o.y, tp.z), w, steps, foot.y - 1.2)


## The gate on the surface: two pylons and a lintel across the stair's head, a fire and a banner on each.
func gate() -> void:
	var g := WK.h(o.x, o.z)
	for s: float in [-1.0, 1.0]:
		var c := o + side * (s * 3.0) + fwd * 0.6
		var gg := WK.h(c.x, c.z) - 1.4
		k.kit.box(wall, Vector3(c.x, (gg + g + 4.5) * 0.5, c.z), Vector3(1.6, g + 4.5 - gg, 1.6), basis(), true, 0.96)
		k.kit.box(trim, Vector3(c.x, g + 4.7, c.z), Vector3(2.1, 0.4, 2.1), basis(), true, 0.86)
		k.kit.box("iron", Vector3(c.x, g + 5.05, c.z), Vector3(0.9, 0.3, 0.9), basis(), false, 0.7)
		k.fire(Vector3(c.x, g + 5.25, c.z), 1.1, 2.4)
		Dress.banner(k, o + side * (s * 3.0 - 0.5) + fwd * -0.3 + Vector3.UP * 3.9, side, 1.0, 2.6, -fwd)      # (on the pylon's face: one across the gate hung to the waist of whoever walked in)
	k.kit.box(wall, o + fwd * 0.6 + Vector3.UP * 4.1, Vector3(6.4, 0.8, 1.2), basis(), true, 0.94)
	Dress.rubble(k, o - fwd * 2.5 + side * 4.0, 3.0, 10, "ruin_big")
	Dress.rubble(k, o - fwd * 2.0 - side * 4.4, 3.0, 8, "ruin_big")
