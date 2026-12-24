class_name Ossuary
extends Area
## The Ossuary: the Waiting Field's charnel house (relocated, Luke 14 Nov: it
## hung on the rift's east wall beside the stair boss; "all bosses are on the top of the map"). A candlelit
## burial monastery stepping down the wall of a QUARRIED BONE PIT cut into the field's south slope, the
## tiers hanging on masonry piers over a dark still pool. The pit is cut by the terrain
## (RealmLayout.oss_pit_shape); the tiers stand above its bed.
##
## Everything here is built in the Ossuary's own (local) coordinates, the ones it was designed in, and the
## node carries the frame (OssFrame: a quarter turn, so the way down the terraces runs east, the bank is
## the field's rising south). Only what meets the world converts (OssFrame.w, OssWorld).
##
##   the Pilgrims' Landing (OssFrame.LANDING; world (-40, 147.5): the lane from south_track ends here)
##     └ the Pilgrims' Bridge (21 m of stone arches over the pool) ─ GATE HALL (y 12.6, brazier, bell tower)
##         └ north stair ─ NICHE GALLERY (y 8.4, two aisles, skull niches; the bone portcullis)
##             └ north stair ─ CHARNEL PIT (y 4.2, round, cantilevered)
##                 └ CHAPEL (y 4.2): the sexton's slab ─ THE LOWER COUNT (oss_deep.gd): cells under
##                   the chapel, the Count Drum under the pit, the Weighing Floor, the hoard, and a
##                   counterweight cage back up to the gallery's west arcade
##                 └ the Counting Door in the east bank ─ THE COUNTING STAIR, eight flights down under
##                   the bank ─ the raid door ─ THE PIT HALL (oss_hall.gd, y -32): the Bone Abbot's raid
##                   room, under the Southern Downs

const HALL_Y := 12.6
const GAL_Y := 8.4
const PIT_Y := 4.2
const PIT_C := Vector3(16.0, PIT_Y, -86.0)
const PIT_R := 11.0               ## widened from 8 m: the crypt is the Bone Abbot's arena
const BED_Y := OssFrame.FLOOR_Y + 0.1    ## the pit's bed under the still pool: the piers' feet (30 Nov: was LAVA_Y, from the chasm's lava before the 14 Nov move)
const PIT_WALL := 1.3           ## parapet height round the pit (was 0.8, vaultable into the pool)
const PLINTH_A := 2.05          ## the bearers' candle plinths (they carried the pit's spitters until its camps went), off the entry, Count door and chapel lanes
const PLINTH_B := 5.55
const OssDeep := preload("res://world/areas/ossuary/oss_deep.gd")
const BoneHeap := preload("res://world/areas/ossuary/bone_heap.gd")
const Bays := preload("res://core/world/realm/wonders/r39/dungeon_kit.gd")      ## (bay_box(): the modular coursed masonry, tools/blender/ossuary_kit.py)
const OssHall := preload("res://world/areas/ossuary/oss_hall.gd")   ## r34 crypt
const OssAbbey := preload("res://world/areas/ossuary/oss_abbey.gd")   ## the church on the south bank (the skyline)
const TickPhase := preload("res://core/util/tick_phase.gd")
const COUNT_DOOR_X := 29.2                      ## r34 crypt: the Counting Door's face (the stair shaft's west wall)
const BRIDGE_X0 := -4.0                         ## the Pilgrims' Bridge: from the landing (x -4) to the gate hall's west wall (x 18)

var _rng := RandomNumberGenerator.new()
var _draws := 0
## the volume the tiers fill (local): the title card, the quarry's cliff and the tiers
const BOUNDS := AABB(Vector3(-6.0, -20.0, -112.0), Vector3(40.0, 48.0, 100.0))


func _init() -> void:
	title = "OSSUARY"
	subtitle = "where the faithful wait in rows"
	ambience = "ossuary"
	position = OssFrame.ORIGIN            # the frame: every builder below keeps its own coordinates
	rotation.y = OssFrame.YAW
	# the tiers themselves (not the bridge): from the gate hall door down to the chapel (local)
	ambience_bounds = AABB(Vector3(10.0, -4.0, -106.0), Vector3(22.0, 30.0, 82.0))


func build() -> void:
	_rng.seed = 3117
	var t0 := Time.get_ticks_usec()
	var k := OssKit.new()
	k.always_lanes = true                         # r34 crypt: the same clutter on every night (rebuild drift)
	# time-sliced: the full build is ~0.3-0.8 s of GDScript, so yield a frame between the big
	# sections instead of stalling one frame (geometry appears at commit, after the last slice)
	_bridge(k)
	_landing(k)
	await slice()
	_gate_hall(k)
	await slice()
	_stair_down(k, Vector3(23.0, GAL_Y, -49.0), Vector3(23.0, HALL_Y, -38.0))
	k.block("floor", Vector3(21.0, GAL_Y - 0.6, -51.2), Vector3(25.0, GAL_Y, -49.0))
	for s: float in [-1.0, 1.0]:                  # its open sides, from the gallery's wall to the newels
		k.block("stone", Vector3(23.0 + s * 1.85 - 0.2, GAL_Y, -50.7), Vector3(23.0 + s * 1.85 + 0.2, GAL_Y + PIT_WALL, -49.1))
	_gallery(k)
	await slice()
	_stair_down(k, Vector3(21.0, PIT_Y, -78.0), Vector3(21.0, GAL_Y, -67.0))
	_pit(k)
	await slice()
	_chapel(k)
	_draws = k.commit(self)
	# r34 crypt: the Counting Door is its own structure (site oss_count_door: the audit and the cut)
	var door_host := Node3D.new()
	door_host.name = "CountDoor"
	door_host.set_meta("site", "oss_count_door")
	add_child(door_host)
	var dk := OssKit.new()
	dk.keep_lanes = false
	_counting_door(dk)
	_draws += dk.commit(door_host, "CountDoorBody")
	_lights()
	_pool()
	_spawns()
	# r34 crypt: the Counting Stair and the pit hall under the bank, then the Abbot's arena in it
	var hall: Node3D = OssHall.new()
	hall.name = "Crypt"
	add_child(hall)
	await hall.call("build", self)
	_crypt(hall)
	# the Lower Count (r28): its own node, built over the next frames
	if not "--no-r28-secrets" in OS.get_cmdline_user_args():     # A/B switch for perf measurements
		var deep: Node3D = OssDeep.new()
		deep.name = "LowerCount"
		add_child(deep)
		await deep.call("build", self)
	if Realm.module_on("bosses"):
		_count_cut()                            # the Counting Door's walled cut (waits for the Realm's ground)
		_abbey()                                # the Charnel Abbey on the south bank (waits for the same)
	# the benchmark stands (world coordinates)
	perf_points = [
		{"name": "ossuary_bridge", "at": OssFrame.w(Vector3(-2.0, HALL_Y + 0.1, -34.0)), "yaw": OssFrame.wyaw(-PI * 0.5)},
		{"name": "ossuary_gallery", "at": OssFrame.w(Vector3(22.0, GAL_Y + 0.1, -52.5)), "yaw": OssFrame.wyaw(0.0)},
		{"name": "ossuary_pit", "at": OssFrame.w(Vector3(20.5, PIT_Y + 0.1, -79.5)), "yaw": OssFrame.wyaw(0.5)},
		{"name": "ossuary_count", "at": OssFrame.w(Vector3(18.0, -1.9, -91.0)), "yaw": OssFrame.wyaw(0.0)},       # the Lower Count: drum, arms, hoard
		{"name": "ossuary_hall", "at": OssHall.wat(OssHall.door_ang(), 17.0, OssHall.FLOOR_Y + 0.1), "yaw": deg_to_rad(-OssHall.door_ang() - 90.0) + OssFrame.YAW},   # the pit hall from its door
	]
	print("OSSUARY build %.1f ms draws=%d col_tris=%d candles=%d skulls=%d" % [
		(Time.get_ticks_usec() - t0) * 0.001, _draws, k.col_faces.size() / 3, k.candle_count(), k.skull_count()])
	print("OSSUARY props bones=%d rejected_for_clipping=%d" % [k.bone_count(), k.rejected])


var _card_t := 0.0


func _physics_process(d: float) -> void:
	if _announced:
		set_physics_process(false)                      # the card has been given (once a run): nothing left to look for
		return
	_card_t -= d
	if _card_t > 0.0:
		return
	_card_t = TickPhase.next(_card_t, 0.2)                                       # five looks a second: the card is a quarter-second late at most
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	announce_if_inside(p, BOUNDS)
	announce_if_inside(p, OssHall.BOX)                  # the pit hall is the Ossuary's second box (local)


# --- pieces ---------------------------------------------------------------------------------

## A masonry pier from the pool's bed up to `top`: the Order's pier (oss_abbey.py: a stepped footing, a battered shaft in
## 4 m lengths, a corbel capital) under every floor, so the tiers read as carried on one structure. Collision is the old
## three blocks (footing, shaft, cap).
func _pier(k: OssKit, x: float, z: float, top: float, w := 1.6) -> void:
	var mid_y := lerpf(BED_Y, top, 0.45)
	var wl := w * 1.3
	k.collider(Vector3(x, (BED_Y + mid_y) * 0.5, z), Vector3(wl, mid_y - BED_Y, wl))
	k.collider(Vector3(x, (mid_y + top - 0.6) * 0.5, z), Vector3(w, top - 0.6 - mid_y, w))
	k.collider(Vector3(x, top - 0.65, z), Vector3(w * 1.4, 0.5, w * 1.4))
	OssAbbey.pier(k, Vector3(x, BED_Y, z), top, w)


## Relieving arches between piers along a substructure face (x = const), under a floor at `fy`.
func _undercroft(k: OssKit, x: float, zs: Array, fy: float, pier_w: float) -> void:
	for i in zs.size() - 1:
		var za: float = zs[i]
		var zb: float = zs[i + 1]
		var w := absf(zb - za) - pier_w
		var base := Vector3(x, fy - 0.6 - 7.5, (za + zb) * 0.5)
		k.arch_panel("stone", base, Vector3.FORWARD, w, 4.0, 7.5 - 0.6, 1.0, 0.0, 0.62, 0.0, "stone")


## Wall along a->b (horizontal), `h` tall, `t` thick, with pointed openings punched at the given
## distances along it: [{at: m from a, w, spring, sill, niche: bool}]. Niches get a dark back
## plate `depth` behind the face (toward `inward`) instead of a through-hole.
func _wall(k: OssKit, key: String, a: Vector3, b: Vector3, h: float, t: float, openings: Array, inward := Vector3.ZERO, ring := "stone", plinth := true) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := d.length()
	var along := d / length
	var nrm := along.cross(Vector3.UP).normalized()
	var bas := Basis(along, Vector3.UP, nrm)
	var cursor := 0.0
	var ops := openings.duplicate()
	ops.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p.at) < float(q.at))
	for o in ops:
		var w: float = o.w
		var x0: float = float(o.at) - w * 0.5
		if x0 > cursor + 0.01:
			var mid := a + along * ((cursor + x0) * 0.5) + Vector3.UP * (h * 0.5)
			_run(k, key, mid, Vector3(x0 - cursor, h, t), bas)
			if plinth:
				k.box("stone", a + along * ((cursor + x0) * 0.5) + Vector3.UP * 0.21, Vector3(x0 - cursor, 0.4, t + 0.24), bas, false, 0.85)
		var base := a + along * float(o.at)
		var niche: bool = o.get("niche", false)
		k.arch_panel(key, base, along, w, float(o.spring), h, t, 0.0, float(o.get("k", 0.85)), float(o.get("sill", 0.0)), ring)
		if o.get("glow", false):
			k.glow_pane(base, along, w, float(o.get("sill", 0.0)), float(o.spring), float(o.get("k", 0.85)))
		if niche:
			# (its near face just inside the wall's outer face: it stood 0.28 m off, and past its edge the eye went out into the pit)
			var back := base + inward * (t * 0.5 + 0.065)
			var top_n: float = float(o.spring) + w * 1.3
			k.box("dark", back + Vector3.UP * (top_n * 0.5 + 0.01), Vector3(w + 0.2, top_n, 0.15), bas)
			k.box("stone", back + inward * 0.12 + Vector3.UP * (top_n * 0.5 + 0.07), Vector3(w + 0.4, top_n + 0.1, 0.12), bas, false, 0.85)      # and its back, seen from the pool
			# shelf + contents
			var sill: float = o.get("sill", 0.0)
			var shelf := base + inward * 0.2 + Vector3.UP * sill
			var face := OssKit.facing(-inward)          # out of the niche, into the room
			for s: float in [-0.28, 0.0, 0.28]:
				if _rng.randf() < 0.8:
					k.skull(shelf + along * s * w + Vector3.UP * 0.02, face + _rng.randf_range(-0.4, 0.4), _rng.randf_range(0.9, 1.15))
			if _rng.randf() < 0.55:                  # a second skull stacked on top
				k.skull(shelf + along * _rng.randf_range(-0.15, 0.15) * w + Vector3.UP * 0.2, face + _rng.randf_range(-0.5, 0.5), 0.95, 1)
			if _rng.randf() < 0.6:
				k.candle_cluster(shelf - inward * 0.07, _rng.randi_range(2, 5), 0.18, _rng)
			for j in _rng.randi_range(1, 3):
				k.bone(shelf + along * _rng.randf_range(-0.3, 0.3) * w + inward * 0.12 + Vector3.UP * 0.03, Basis(Vector3.UP, atan2(along.x, along.z) + _rng.randf_range(-0.3, 0.3)), _rng.randi_range(0, 2), false)
		cursor = float(o.at) + w * 0.5
	if cursor < length - 0.01:
		var mid := a + along * ((cursor + length) * 0.5) + Vector3.UP * (h * 0.5)
		_run(k, key, mid, Vector3(length - cursor, h, t), bas)
		if plinth:
			k.box("stone", a + along * ((cursor + length) * 0.5) + Vector3.UP * 0.21, Vector3(length - cursor, 0.4, t + 0.24), bas, false, 0.85)
	# cornice band along the whole top, a string course at two-thirds
	# (24 Dec, flicker) the cornice tops the wall by 12 mm, and the plinth and the niches' backs begin 1-2 cm over its foot: flush, their
	# stone fought the wall's plaster along every wall top and along the undersides seen from the pit
	k.box("stone", a + along * (length * 0.5) + Vector3.UP * (h - 0.138), Vector3(length + 0.3, 0.3, t + 0.36), bas, false, 0.9)
	if h > 4.5:
		k.box("stone", a + along * (length * 0.5) + Vector3.UP * (h * 0.66), Vector3(length, 0.14, t + 0.14), bas, false, 0.88)


## A plain run of `_wall`: the Order's stone as the modular coursed bays (ossuary_kit.glb, via DK.bay_box), anything else (the plaster) as the kit box.
func _run(k: OssKit, key: String, c: Vector3, size: Vector3, bas: Basis) -> void:
	if key == "stone":
		Bays.bay_box(k, key, c, size, bas)
	else:
		k.box(key, c, size, bas)


## A gabled slate roof over the footprint lo..hi (x, z), its ridge along x or z: two sheets a slope `th` apart, closed along the eaves
## and the verges, and the stone gables carried up between the sheets.
func _gable_roof(k: OssKit, lo: Vector3, hi: Vector3, eave: float, ridge: float, along_x: bool) -> void:
	var over := 0.6
	var dn := Vector3.DOWN * 0.35                        # th
	var at := func(along: float, y: float, across: float) -> Vector3:
		return Vector3(along, y, across) if along_x else Vector3(across, y, along)
	var a0 := (lo.x if along_x else lo.z) - over
	var a1 := (hi.x if along_x else hi.z) + over
	var c0 := (lo.z if along_x else lo.x) - over
	var c1 := (hi.z if along_x else hi.x) + over
	var cm := (c0 + c1) * 0.5
	var r0: Vector3 = at.call(a0, ridge, cm)
	var r1: Vector3 = at.call(a1, ridge, cm)
	for ce: float in [c0, c1]:
		var e0: Vector3 = at.call(a0, eave, ce)
		var e1: Vector3 = at.call(a1, eave, ce)
		var out: Vector3 = at.call(0.0, absf(ce - cm), signf(ce - cm) * (ridge - eave))
		k.quad("slate", e0, e1, r1, r0, out)
		k.quad("slate", e0 + dn, e1 + dn, r1 + dn, r0 + dn, -out)
		k.quad("slate", e0, e1, e1 + dn, e0 + dn, at.call(0.0, 0.0, ce - cm), false)
		k.quad("slate", e0, r0, r0 + dn, e0 + dn, at.call(-1.0, 0.0, 0.0), false)
		k.quad("slate", e1, r1, r1 + dn, e1 + dn, at.call(1.0, 0.0, 0.0), false)
	var foot := eave + (ridge - eave) * over / (cm - c0) - 0.1      # the slope at the wall's line, just under the slates
	for ae: float in [a0 + over, a1 - over]:
		var n: Vector3 = at.call(ae - (a0 + a1) * 0.5, 0.0, 0.0)
		k.quad("stone", at.call(ae, eave, c0 + over), at.call(ae, eave, c1 - over), at.call(ae, foot, c1 - over), at.call(ae, foot, c0 + over), n)
		k.quad("stone", at.call(ae, foot, c0 + over), at.call(ae, foot, c1 - over), at.call(ae, ridge - 0.1, cm), at.call(ae, ridge - 0.1, cm), n)


func _stair_down(k: OssKit, lo: Vector3, hi: Vector3) -> void:
	k.stairs("floor", lo, hi, 3.2, Metrics.steps_for(hi.y - lo.y))
	var dir := Vector3(hi.x - lo.x, 0.0, hi.z - lo.z).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var f := (hi - lo).normalized()
	for s: float in [-1.0, 1.0]:
		var o: Vector3 = side * (s * 1.85)
		# sloped parapet: one long box tilted with the flight
		var u := side.cross(f).normalized()
		if u.y < 0.0:
			u = -u
		# (its square foot ends inside the newel, its head in the wall: 0.2 m past both ends it broke out of the post's front)
		var a := lo + f * 0.25
		var b := hi + f * 0.2
		k.box("stone", (a + b) * 0.5 + o + u * 0.55, Vector3(0.4, 1.1, a.distance_to(b)), Basis(side, u, f))
	# a pier under the middle of the flight and one at the foot
	var mid := (lo + hi) * 0.5
	_pier(k, mid.x, mid.z, mid.y - 0.3, 2.4)
	_pier(k, lo.x, lo.z - dir.z * 0.6, lo.y - 0.6, 2.6)          # (under the floor it carries: at its height the cap came up through the pit's)
	var up := side.cross(f).normalized()
	if up.y < 0.0:
		up = -up
	for i in 5:
		for s: float in [-1.0, 1.0]:
			if (i + int(s > 0.0)) % 2 == 0:
				k.candle_cluster(lo.lerp(hi, 0.1 + 0.2 * float(i)) + side * (s * 1.85) + up * 1.1, 3, 0.08, _rng)
	# newels: a pinnacle at the foot; at the head, clear of the door's wall, a post with a lamp on it (as on the Pilgrims' Bridge)
	for s: float in [-1.0, 1.0]:
		k.pinnacle("stone", lo + side * (s * 1.85) + Vector3.DOWN * 0.05, 0.55, 1.45, 0.6)
		var b := hi - f * (0.8 / Vector2(f.x, f.z).length()) + side * (s * 1.85)
		k.box("stone", b + Vector3.UP * 0.7, Vector3(0.5, 1.5, 0.5), Basis(side, Vector3.UP, dir), true, 0.9)
		k.box("stone", b + Vector3.UP * 1.51, Vector3(0.68, 0.14, 0.68), Basis(side, Vector3.UP, dir), false, 0.95)
		k.lantern(b + Vector3.UP * 1.8, Vector3(0.26, 0.4, 0.26))


# --- the Lower Count's bone bridge plates and ribs (oss_deep.gd builds its span from them) ---------

static var _plate: ArrayMesh
static var _ribs: Array[ArrayMesh] = []


## One fused vertebral plate of the bridge deck: crown flush with the walking surface (y 0),
## a keel underneath, transverse bulges at the rails.
static func _plate_mesh() -> ArrayMesh:
	if _plate == null:
		var cm := CreatureMesh.new(301)
		cm.blob(Vector3(0, -0.19, 0), Vector3(0.31, 0.19, 1.52), Basis.IDENTITY, Color.WHITE, 0.25, 0.05, 0.0, 6, 12)
		cm.blob(Vector3(0, -0.5, 0), Vector3(0.2, 0.28, 0.42), Basis.IDENTITY, Color(0.9, 0.86, 0.8), 0.3, 0.07, 0.0, 5, 8)
		for s: float in [-1.0, 1.0]:
			cm.blob(Vector3(0, -0.2, s * 1.32), Vector3(0.24, 0.17, 0.32), Basis.IDENTITY, Color.WHITE, 0.3, 0.06, 0.0, 4, 8)
			cm.blob(Vector3(0, -0.3, s * 0.7), Vector3(0.12, 0.08, 0.5), Basis.IDENTITY, Color(0.85, 0.8, 0.74), 0.2, 0.05, 0.0, 3, 6)
		_plate = cm.commit()
	return _plate


## Rail rib, rising from the deck edge, bowing outward (+z for side 1) and hooking back in.
static func _rib_mesh(side: int) -> ArrayMesh:
	if _ribs.is_empty():
		for sd: float in [-1.0, 1.0]:
			var cm := CreatureMesh.new(310 + int(sd))
			cm.tube(PackedVector3Array([Vector3(0, -0.15, 0), Vector3(0, 0.3, sd * 0.16), Vector3(0, 0.75, sd * 0.22), Vector3(0, 1.08, sd * 0.08), Vector3(0, 1.2, -sd * 0.1)]),
				PackedFloat32Array([0.085, 0.07, 0.055, 0.04, 0.025]), 7, Color.WHITE, 0.4, 0.05, 0.0, Vector2(1.0, 0.7))
			_ribs.append(cm.commit())
	return _ribs[0 if side < 0 else 1]


# --- the Pilgrims' Bridge -----------------------------------------------------------------

## The Pilgrims' Bridge (it replaced the bone bridge, Luke 21 Nov): four spans of pointed arches in the abbey's masonry from the
## Landing to the gate hall's west door, a 4 m deck between stone parapets, the Order's piers meeting the pool's bed, a skull in
## each arch's crown and a lamp on a newel at every pier. Modelled in Blender (oss_abbey.py OssBridgeSpan); the walk is the
## same flat slab at the same height on the same axis as before (z -34, x -4 .. 18), so every route over it holds.
func _bridge(k: OssKit) -> void:
	var z := -34.0
	var y := HALL_Y
	var x0 := BRIDGE_X0
	var x1 := 18.0
	var mid := (x0 + x1) * 0.5
	k.col_box(Vector3(mid, y - 0.25, z), Vector3(x1 - x0, 0.5, 3.2), Basis.IDENTITY)
	for s: float in [-1.0, 1.0]:
		k.col_box(Vector3(mid, y + 0.55, z + s * 1.7), Vector3(x1 - x0, 1.1, 0.3), Basis.IDENTITY)
	var span := OssAbbey.part("OssBridgeSpan")
	var piers: Array[float] = [0.5, 7.0, 13.5]
	var edges: Array[float] = [x0, 0.5, 7.0, 13.5, x1]
	var depth: float = OssAbbey.Data.BRIDGE.d
	if span != null:
		for i in 4:
			var sx := (edges[i + 1] - edges[i]) / float(OssAbbey.Data.BRIDGE.l)
			k.append_mesh("stone", span, Transform3D(Basis.from_scale(Vector3(sx, 1.0, 1.0)), Vector3((edges[i] + edges[i + 1]) * 0.5, y, z)))
	for x: float in piers:
		_pier(k, x, z, y - depth, 2.4)
		for s: float in [-1.0, 1.0]:
			k.box("stone", Vector3(x, y + 0.9, z + s * 2.15), Vector3(0.6, 1.8, 0.6), Basis.IDENTITY, true, 0.9)       # the newel
			k.box("stone", Vector3(x, y + 1.85, z + s * 2.15), Vector3(0.8, 0.14, 0.8), Basis.IDENTITY, false, 0.95)
			k.lantern(Vector3(x, y + 2.2, z + s * 2.15), Vector3(0.3, 0.46, 0.3))
			k.candle_cluster(Vector3(x + 1.6, y + 1.27, z + s * 1.45), 3, 0.12, _rng)


## The Pilgrims' Landing: the bridge's head on the quarry's lip, where the lane from south_track ends.
## A paved apron and a gate of two stone pylons (a pointed arch of the Ossuary's stone, a skull over the
## keystone, candles), the first thing the lane shows: the way down is through it, over the bridge.
func _landing(k: OssKit) -> void:
	var y := HALL_Y
	var z := -34.0
	k.block("floor", Vector3(-12.0, y - 0.7, z - 3.4), Vector3(BRIDGE_X0 + 0.4, y, z + 3.4))
	k.block("stone", Vector3(-12.4, y - 0.7, z - 3.8), Vector3(BRIDGE_X0 + 0.5, y - 0.1, z + 3.8), true, 0.85)       # a kerb of dressed stone round the apron
	# steps up from the lane: the field falls away north of the apron (world -z), and the lane met the kerb at a ~1 m
	# ledge nobody could climb (realm_walks' crypt route, 17 Nov). The foot is sunk into the slope; the ramp under the
	# treads carries the walk.
	k.stairs("stone", Vector3(-16.8, y - 2.0, z + 0.5), Vector3(-12.4, y, z + 0.5), 5.2, 7)
	for s: float in [-1.0, 1.0]:
		var pz := z + s * 2.7
		k.block("stone", Vector3(-6.3, y, pz - 0.65), Vector3(-4.9, y + 6.0, pz + 0.65))
		k.block("stone", Vector3(-6.55, y, pz - 0.9), Vector3(-4.65, y + 0.6, pz + 0.9), true, 0.85)
		k.block("stone", Vector3(-6.45, y + 5.4, pz - 0.8), Vector3(-4.75, y + 5.8, pz + 0.8), true, 0.9)
		k.pinnacle("stone", Vector3(-5.6, y + 6.0, pz), 0.7, 0.9, 2.2)
		k.candelabrum(Vector3(-7.4, y, pz + s * 0.9), 1.6, _rng)
		k.candle_cluster(Vector3(-7.0, y, pz - s * 1.2), 7, 0.3, _rng)
	k.arch_panel("stone", Vector3(-5.6, y, z), Vector3.FORWARD, 4.2, 3.2, 6.0, 1.0, 0.0, 0.75, 0.0, "stone")
	var arc := OssKit.arch_curve(4.2, 0.75, 12, 0.11)           # along the middle of the arch's moulding, set into its face
	for i in 7:
		var q := arc[6 + 2 * i]
		k.skull(Vector3(-6.21, y + 3.2 + q.y - 0.08, z + q.x), OssKit.facing(Vector3.LEFT) + _rng.randf_range(-0.12, 0.12), 1.0, 1)
	k.candle_cluster(Vector3(-9.5, y, z), 12, 0.7, _rng)
	# a lamp hung from the gate arch's crown: the first light of the descent, seen from the lane
	k.box("iron", Vector3(-5.6, y + 5.5, z), Vector3(0.03, 1.5, 0.03), Basis.IDENTITY, false)
	k.lantern(Vector3(-5.6, y + 4.4, z), Vector3(0.38, 0.56, 0.38))


# --- gate hall ------------------------------------------------------------------------------

func _gate_hall(k: OssKit) -> void:
	var x0 := 18.0
	var x1 := 30.0
	var z0 := -38.0
	var z1 := -24.0
	var y := HALL_Y
	var h := 7.0
	var t := 0.8
	k.block("floor", Vector3(x0, y - 0.6, z0), Vector3(x1, y, z1))
	# substructure: corner + mid piers down to the pool's bed, a corbel band under the floor
	for p: Vector2 in [Vector2(x0, z0), Vector2(x0, z1), Vector2(x0, -31.0), Vector2(24.0, z0), Vector2(24.0, z1)]:
		_pier(k, p.x, p.y, y - 0.6, 2.2)
	k.block("stone", Vector3(x0 - 0.3, y - 1.4, z0 - 0.3), Vector3(x1, y - 0.6, z1 + 0.3), true, 0.8)
	# walls (outer faces): west faces the stair, so it carries the door and two tall lancets
	var at_y := Vector3(0, y, 0)
	_wall(k, "stone", Vector3(x0, y, z1), Vector3(x0, y, z0), h, t, [
		{"at": 4.0, "w": 2.0, "spring": 3.0, "sill": 1.6, "k": 1.1, "glow": true},
		{"at": 10.0, "w": 3.0, "spring": 3.2},
	])
	_wall(k, "stone", Vector3(x0, y, z0), Vector3(x1, y, z0), h, t, [
		{"at": 5.0, "w": 3.0, "spring": 3.2},
		{"at": 9.5, "w": 1.6, "spring": 3.4, "sill": 1.8, "k": 1.1, "glow": true},
	])
	_wall(k, "stone", Vector3(x1, y, z1), Vector3(x0, y, z1), h, t, [
		{"at": 3.5, "w": 1.8, "spring": 3.0, "sill": 1.6, "k": 1.1, "glow": true},
		{"at": 8.5, "w": 1.8, "spring": 3.0, "sill": 1.6, "k": 1.1, "glow": true},
	])
	var niches: Array = []
	for i in 6:
		niches.append({"at": 1.6 + 2.15 * float(i), "w": 1.2, "spring": 1.9, "sill": 1.0, "niche": true, "k": 0.7})
	_wall(k, "plaster", Vector3(x1, y, z0), Vector3(x1, y, z1), h, t, niches, Vector3.RIGHT)
	# buttresses on the pool side
	for z: float in [z1 + 0.3, -31.0 + 2.6, z0 - 0.3]:
		k.box("stone", Vector3(x0 - 0.7, y + h * 0.42, z), Vector3(1.4, h * 0.84, 1.0), Basis.IDENTITY)
		k.box("stone", Vector3(x0 - 0.45, y + h * 0.9, z), Vector3(0.9, h * 0.25, 0.8), Basis(Vector3.FORWARD, -0.35))
	# interior: four piers carrying ribbed arches in a square, the brazier in the mouth of the north one. They stand south of the
	# bridge door's way in (z -35.5 .. -32.5) and of the north door's (one stood 2.6 m inside the front door, dead ahead)
	for c: Vector2 in [Vector2(21.5, -26.2), Vector2(26.5, -26.2), Vector2(21.5, -31.2), Vector2(26.5, -31.2)]:
		k.block("stone", Vector3(c.x - 0.45, y, c.y - 0.45), Vector3(c.x + 0.45, y + h, c.y + 0.45))
		k.block("stone", Vector3(c.x - 0.65, y, c.y - 0.65), Vector3(c.x + 0.65, y + 0.5, c.y + 0.65), true, 0.85)
	for zz: float in [-26.2, -31.2]:
		k.arch_panel("stone", Vector3(24.0, y, zz), Vector3.RIGHT, 4.1, 4.3, h, 0.5, 0.0, 0.7)
	for xx: float in [21.5, 26.5]:
		k.arch_panel("stone", Vector3(xx, y, -28.7), Vector3.FORWARD, 4.1, 4.3, h, 0.5, 0.0, 0.7)
	k.block("dark", Vector3(x0, y + h, z0), Vector3(x1, y + h + 0.3, z1), true, 0.7)
	_gable_roof(k, Vector3(x0, 0, z0), Vector3(x1, 0, z1), y + h + 0.3, y + h + 4.2, false)
	_undercroft(k, x0 - 0.2, [z0, -31.0, z1], y, 2.2)
	for p: Vector2 in [Vector2(x0 - 0.5, z1 + 0.3), Vector2(x0 - 0.5, -28.4), Vector2(x1 - 0.4, z1 + 0.3)]:
		k.pinnacle("stone", Vector3(p.x, y + h, p.y), 0.8, 2.6, 2.4)
	# bell tower on the north-west corner: the gate hall's own belfry over the bridge (the Charnel Abbey's 48 m tower is
	# the landmark seen from afar now, oss_abbey.gd)
	# (outside the hall, north of its NW corner, on its own pier: it used to stand inside the hall
	#  by the door and snagged anyone turning for the north stair)
	var tc := Vector3(18.0, y, -39.6)
	_pier(k, tc.x, tc.z, y, 2.8)
	k.block("stone", tc + Vector3(-1.4, 0, -1.4), tc + Vector3(1.4, h + 4.6, 1.4))
	var bel := y + h + 4.6
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		k.box("stone", tc + Vector3(s.x * 1.2, bel - y + 1.6, s.y * 1.2), Vector3(0.45, 3.2, 0.45))
	k.block("stone", tc + Vector3(-1.6, bel - y + 3.2, -1.6), tc + Vector3(1.6, bel - y + 3.6, 1.6), true, 0.85)
	k.pinnacle("slate", tc + Vector3(0, bel - y + 3.6, 0), 2.6, 0.4, 7.5)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		k.pinnacle("stone", tc + Vector3(s.x * 1.45, bel - y + 3.6, s.y * 1.45), 0.4, 0.5, 1.6)
	k.candle_cluster(tc + Vector3(0, bel - y, 0), 10, 0.7, _rng)
	# bone dado under the niches (femur ends and a row of skulls, Sedlec style)
	_bone_dado(k, Vector3(x1 - t * 0.5, y, z0 + 0.5), Vector3(x1 - t * 0.5, y, z1 - 0.5), Vector3.LEFT, [0.48, 0.56, -0.66, 0.9])
	# grave slabs set in the floor down the middle
	for zz: float in [-26.2, -35.8]:
		k.box("stone", Vector3(24.0, y + 0.012, zz), Vector3(1.1, 0.024, 2.1), Basis.IDENTITY, false, 0.7)
		k.box("stone", Vector3(24.0, y + 0.02, zz), Vector3(0.9, 0.012, 1.9), Basis.IDENTITY, false, 0.95)
		k.box("dark", Vector3(24.0, y + 0.03, zz), Vector3(0.08, 0.008, 1.0), Basis.IDENTITY, false)
		k.box("dark", Vector3(24.0, y + 0.03, zz - 0.25), Vector3(0.5, 0.008, 0.08), Basis.IDENTITY, false)
	for c: Vector2 in [Vector2(22.4, -27.3), Vector2(25.6, -27.3), Vector2(22.4, -32.3), Vector2(25.6, -32.3)]:
		k.candelabrum(Vector3(c.x, y, c.y), 1.7, _rng)
	for i in 18:
		k.candle_cluster(Vector3(_rng.randf_range(19.0, 29.0), y, _rng.randf_range(-37.2, -24.8)), _rng.randi_range(4, 10), 0.3, _rng)
	k.candle_cluster(Vector3(24.0, y, -25.3), 16, 0.8, _rng)
	for zz: float in [-36.6, -25.4]:
		k.candle_cluster(Vector3(28.8, y, zz), 9, 0.4, _rng)
	# the way on: the north door (x 23) is the hall's one exit and carries the Order's lanterns
	_way_lantern(k, Vector3(21.1, y + 3.6, z0 + 0.4), Vector3(0, 0, 1))
	_way_lantern(k, Vector3(24.9, y + 3.6, z0 + 0.4), Vector3(0, 0, 1))


# --- niche gallery --------------------------------------------------------------------------

func _gallery(k: OssKit) -> void:
	var x0 := 17.5
	var x1 := 27.0
	var z0 := -67.0
	var z1 := -51.0
	var y := GAL_Y
	var h := 6.0
	var t := 0.7
	k.block("floor", Vector3(x0, y - 0.6, z0), Vector3(x1, y, z1))
	k.block("stone", Vector3(x0 - 0.3, y - 1.4, z0 - 0.3), Vector3(x1, y - 0.6, z1 + 0.3), true, 0.8)
	for z: float in [z0, -59.0, z1]:
		_pier(k, x0, z, y - 0.6, 2.2)
		_pier(k, 23.0, z, y - 0.6, 2.0)
	# west: open arcade over the pool, waist-high sill so the view stays open
	var arcade: Array = []
	for i in 5:
		if i == 3:       # the Sexton's cage arrives here (oss_deep.gd): a door, grilled until opened
			arcade.append({"at": 1.8 + 3.1 * float(i), "w": 2.3, "spring": 2.6, "k": 0.8})
		else:
			arcade.append({"at": 1.8 + 3.1 * float(i), "w": 2.3, "spring": 2.6, "sill": 0.95, "k": 0.8})
	_wall(k, "stone", Vector3(x0, y, z1), Vector3(x0, y, z0), h, t, arcade)
	# east: two rows of skull niches against the cliff
	var low: Array = []
	for i in 8:
		var at := 1.1 + 1.95 * float(i)
		low.append({"at": at, "w": 1.1, "spring": 1.5, "sill": 0.7, "niche": true, "k": 0.7})
	_wall(k, "plaster", Vector3(x1, y, z0), Vector3(x1, y, z1), 3.4, t, low, Vector3.RIGHT)
	_bone_dado(k, Vector3(x1 - t * 0.5, y, z0 + 0.4), Vector3(x1 - t * 0.5, y, z1 - 0.4), Vector3.LEFT, [0.47, 0.6])
	var high: Array = []
	for i in 8:
		high.append({"at": 1.1 + 1.95 * float(i), "w": 1.0, "spring": 1.2, "sill": 0.35, "niche": true, "k": 0.7})
	_wall(k, "plaster", Vector3(x1, y + 3.4, z0), Vector3(x1, y + 3.4, z1), h - 3.4, t, high, Vector3.RIGHT)
	# ends: south door from the stair, north door to the next stair
	_wall(k, "stone", Vector3(x0, y, z1), Vector3(x1, y, z1), h, t, [{"at": 5.5, "w": 3.0, "spring": 2.9}])
	_wall(k, "stone", Vector3(x0, y, z0), Vector3(x1, y, z0), h, t, [{"at": 3.5, "w": 3.0, "spring": 2.9}])
	# the stair heads at both doors carry the way lanterns (the south door's pair lights the stair foot, the north door's the gallery)
	_way_lantern(k, Vector3(21.1, y + 3.2, z1 + 0.35), Vector3(0, 0, 1))
	_way_lantern(k, Vector3(24.9, y + 3.2, z1 + 0.35), Vector3(0, 0, 1))
	_way_lantern(k, Vector3(19.2, y + 3.2, z0 + 0.35), Vector3(0, 0, 1))
	_way_lantern(k, Vector3(22.8, y + 3.2, z0 + 0.35), Vector3(0, 0, 1))
	# spine: piers down the middle with arches between, splitting two aisles. It stops 4 m short of each end: both doors open
	# across its line, and a pier stood in each of them
	var xm := 22.25
	for i in 3:
		var zc := z1 - 4.5 - 3.5 * float(i)
		k.block("stone", Vector3(xm - 0.4, y, zc - 0.4), Vector3(xm + 0.4, y + h, zc + 0.4))
		if i < 2:
			k.arch_panel("stone", Vector3(xm, y, zc - 1.75), Vector3.FORWARD, 2.7, 2.7, h, 0.5, 0.0, 0.75)
		# transverse ribs across both aisles, springing from the spine piers
		for span: Vector2 in [Vector2(x0 + t * 0.5, xm - 0.4), Vector2(xm + 0.4, x1 - t * 0.5)]:
			k._arch_ring("stone", Vector3((span.x + span.y) * 0.5, y + h - 2.1, zc), Vector3.RIGHT, Vector3.FORWARD, span.y - span.x, 0.55, 0.32)
	k.block("dark", Vector3(x0, y + h, z0), Vector3(x1, y + h + 0.3, z1), true, 0.7)
	_gable_roof(k, Vector3(x0, 0, z0), Vector3(x1, 0, z1), y + h + 0.3, y + h + 3.4, false)
	_undercroft(k, x0 - 0.2, [z0, -59.0, z1], y, 2.2)
	for z: float in [z0 + 0.3, -59.0, z1 - 0.3]:
		k.box("stone", Vector3(x0 - 0.6, y + h * 0.45, z), Vector3(1.2, h * 0.9, 0.9), Basis.IDENTITY)
		k.pinnacle("stone", Vector3(x0 - 0.6, y + h, z), 0.7, 1.6, 2.0)
	# bone heaps in the aisles + candles
	for i in 6:
		var at := Vector3(_rng.randf_range(23.4, 26.0), y, _rng.randf_range(-66.0, -52.0))
		var hr := _rng.randf_range(0.5, 0.9)
		_bone_heap(k, at, hr)
	for zz: float in [-53.6, -57.1, -60.6, -64.1]:
		k.candelabrum(Vector3(25.4, y, zz), 1.5, _rng)
	for i in 26:
		k.candle_cluster(Vector3(_rng.randf_range(18.4, 26.2), y, _rng.randf_range(-66.3, -51.7)), _rng.randi_range(3, 9), 0.28, _rng)
	# Wenna's niche (r30 story): the second low niche from the portcullis end, one stub of candle on
	# its sill and her last word scratched beside it. Its own rng: the gallery's dressing is unchanged.
	var wz := z0 + 1.1 + 1.95
	var wr := RandomNumberGenerator.new()
	wr.seed = 9119
	k.candle_cluster(Vector3(x1 - 0.55, y + 0.7, wz), 1, 0.02, wr)
	(load("res://core/world/realm/lore/lore_more.gd") as GDScript).call("place", self, "bs_wenna_niche", Vector3(x1 - 0.9, y + 0.9, wz))


## Bone dado along a wall face a->b: rows at the given heights above the floor. A positive
## row is femur ends pointing out of the wall; a negative row is a line of skulls at |h|.
func _bone_dado(k: OssKit, a: Vector3, b: Vector3, out: Vector3, rows: Array) -> void:
	var d := b - a
	var length := d.length()
	var along := d / length
	var face_yaw := atan2(out.x, out.z)
	for r: float in rows:
		var skull_row := r < 0.0
		var step := 0.22 if skull_row else 0.075
		var n := int(length / step)
		for i in n:
			var p := a + along * ((float(i) + 0.5) * step) + Vector3.UP * absf(r)
			if skull_row:
				k.skull(p + out * 0.06, face_yaw + PI + _rng.randf_range(-0.12, 0.12), 0.95, 1)
			else:
				var jit := Basis(Vector3.UP, face_yaw + _rng.randf_range(-0.06, 0.06)) * Basis(Vector3.FORWARD, _rng.randf() * TAU)
				k.bone(p + out * 0.02, jit, 0, false)


## A low heap you walk through the edge of (no solid of its own), its pieces lying on each other (bone_heap.gd).
func _bone_heap(k: OssKit, at: Vector3, r: float) -> void:
	for i in int(r * 70.0):                     # (the throws the old heap took: what is laid after it stands where it stood)
		for j in 5:
			_rng.randf()
		if _rng.randf() < 0.25:
			_rng.randf()
			_rng.randf()
		elif _rng.randf() >= 0.45:
			_rng.randf()
	BoneHeap.lay(k, at, r, minf(r * 0.3, 0.32), int(r * 80.0), 0.3)


# --- charnel pit ----------------------------------------------------------------------------

func _pit(k: OssKit) -> void:
	var c := PIT_C
	var n := 40
	var thick := 1.2
	# floor disc (top + rim + underside) as a fan; collision included
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := c + Vector3(cos(a0), 0, sin(a0)) * PIT_R
		var p1 := c + Vector3(cos(a1), 0, sin(a1)) * PIT_R
		k.quad("floor", c, p0, p1, c, Vector3.UP)
		var dn := Vector3.DOWN * thick
		k.quad("stone", c + dn, p1 + dn, p0 + dn, c + dn, Vector3.DOWN)
		var out := (Vector3(cos(a0), 0, sin(a0)) + Vector3(cos(a1), 0, sin(a1))).normalized()
		k.quad("stone", p0, p1, p1 + dn, p0 + dn, out)
	# drum and corbels underneath, down to the pool's bed: only where the Lower Count (oss_deep.gd)
	# leaves room. Its turning drum, spindle and arms take the middle; three piers carry the rest.
	for i in 12:
		var a := TAU * float(i) / 12.0
		var p := c + Vector3(cos(a), 0, sin(a)) * 4.8
		if OssDeep.clear(Vector2(p.x, p.z), 1.5):
			k.box("stone", Vector3(p.x, (BED_Y + c.y - thick) * 0.5, p.z), Vector3(2.0, c.y - thick - BED_Y, 2.0), Basis(Vector3.UP, a))
		var q := c + Vector3(cos(a), 0, sin(a)) * 8.8
		if OssDeep.clear(Vector2(q.x, q.z), 1.0):
			k.box("stone", q + Vector3.UP * (-thick - 1.2), Vector3(4.0, 2.4, 1.0), Basis(Vector3.UP, -a).orthonormalized() * Basis(Vector3.FORWARD, 0.0), false, 0.8)
	for sp: Vector2 in [Vector2(9.5, -79.5), Vector2(24.0, -91.0), Vector2(13.2, -95.5)]:
		_pier(k, sp.x, sp.y, c.y - thick, 2.0)
	# parapet ring with gaps: entry (towards the stair foot) and chapel (north). r30: the west "lift"
	# gap opened onto a 7 m drop over the pool with no lift in it (the lift stands at 225 deg, r 4.2): closed.
	# 1.3 m high (above the vault reach, VAULT_MAX 1.25): the pit's edge is a wall you see, not one you
	# vault into while dodging.
	var gaps := [_ang_to(Vector3(21.0, 0, -78.0)), -PI * 0.5, _ang_to(Vector3(COUNT_DOOR_X, 0, OssHall.DOOR_Z))]   # r34: the Counting Door (east)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var am := (a0 + a1) * 0.5
		var skip := false
		for g in gaps:
			if absf(angle_difference(am, float(g))) < 0.2:
				skip = true
		if skip:
			continue
		var p0 := c + Vector3(cos(a0), 0, sin(a0)) * (PIT_R - 0.25)
		var p1 := c + Vector3(cos(a1), 0, sin(a1)) * (PIT_R - 0.25)
		k.parapet("stone", p0, p1, PIT_WALL, 0.4)
	# broken colonnade, bone mounds, the bearers' candle plinths
	for i in 12:
		var a := TAU * float(i) / 12.0 + 0.2
		var in_gap := false                      # keep the entry, chapel and Count door lanes clear
		for g: float in gaps:
			if absf(angle_difference(a, g)) < 0.32:
				in_gap = true
		if in_gap:
			continue
		var p := c + Vector3(cos(a), 0, sin(a)) * 9.4
		var hgt := 6.5 if i % 3 == 0 else _rng.randf_range(1.6, 4.4)
		k.box("stone", p + Vector3.UP * (hgt * 0.5), Vector3(0.9, hgt, 0.9), Basis(Vector3.UP, a))
		k.box("stone", p + Vector3.UP * 0.25, Vector3(1.4, 0.5, 1.4), Basis(Vector3.UP, a), true, 0.85)
		if hgt < 6.0:
			k.candle_cluster(p + Vector3.UP * hgt, _rng.randi_range(3, 6), 0.25, _rng)
	for a: float in [0.45, 2.65, 3.15, 5.05]:
		_bone_heap(k, c + Vector3(cos(a), 0, sin(a)) * 6.2, 1.5)
	for a: float in [PLINTH_A, PLINTH_B]:
		var p := c + Vector3(cos(a), 0, sin(a)) * 7.8
		k.block("stone", p + Vector3(-1.0, 0, -1.0), p + Vector3(1.0, 1.6, 1.0))
		k.candle_cluster(p + Vector3(0, 1.6, 0), 6, 0.6, _rng)
	# the charnel mound (the court's heart; it was a 2 m heap on a 22 m floor): a stepped drum of skulls 5 m across and 2 m
	# high on a core of rock, a crown of upright long bones, a ring of candles. Solid: the court is walked round it.
	OssAbbey.mound(self, k, c, _rng)           # Blender: oss_abbey.py OssMound*
	k.collider(c + Vector3(0, 0.95, 0), Vector3(4.7, 1.9, 4.7))
	k.collider(c + Vector3(0, 0.95, 0), Vector3(4.7, 1.9, 4.7), Basis(Vector3.UP, PI * 0.25))
	for i in 16:
		var a := TAU * float(i) / 16.0 + 0.1
		k.candle_cluster(c + Vector3(cos(a), 0, sin(a)) * 3.3, _rng.randi_range(3, 6), 0.22, _rng)
	# (the stair now lands on the widened pit floor itself: no separate landing slab, and its foot's pier stands under it)


## The Order's way lantern: a caged lamp on an iron arm from the wall (`wall` the arm's root, `out` the way it reaches). Every
## door on the descent carries a pair, so from any tier the next door is the lit thing in view.
func _way_lantern(k: OssKit, wall: Vector3, out: Vector3) -> void:
	k.box("iron", wall + out * 0.3, Vector3(0.05, 0.05, 0.6) if absf(out.z) > 0.5 else Vector3(0.6, 0.05, 0.05), Basis.IDENTITY, false)
	k.box("iron", wall + out * 0.58 + Vector3.DOWN * 0.18, Vector3(0.025, 0.34, 0.025), Basis.IDENTITY, false)
	k.lantern(wall + out * 0.58 + Vector3.DOWN * 0.58, Vector3(0.3, 0.46, 0.3))


func _ang_to(p: Vector3) -> float:
	return atan2(p.z - PIT_C.z, p.x - PIT_C.x)


# --- chapel --------------------------------------------------------------------------------

func _chapel(k: OssKit) -> void:
	var x0 := 12.0
	var x1 := 20.0
	var z0 := -107.0
	var z1 := -99.0
	var y := PIT_Y
	var h := 6.0
	var t := 0.7
	# the walk from the pit, as wide as the gap in the pit's parapet, walled from there to the chapel's front. Its slab reaches
	# past the walls over all of the Lower Count's walk (4.2 m below): a sidestep off the old 2 m causeway landed in the vault
	# the Abbot's death opens, or in the pool
	k.block("floor", Vector3(13.0, y - 0.6, -99.0), Vector3(19.0, y, -96.4))
	for s: float in [-1.0, 1.0]:
		k.block("stone", Vector3(16.0 + s * 1.7 - 0.2, y, -98.8), Vector3(16.0 + s * 1.7 + 0.2, y + PIT_WALL, -96.6))
	# the floor, open over the sexton's stair (oss_deep.gd: a slab covers it until the Abbot falls)
	var hole: Rect2 = OssDeep.HOLE
	k.block("floor", Vector3(x0, y - 0.6, z0), Vector3(hole.position.x, y, z1))
	k.block("floor", Vector3(hole.end.x, y - 0.6, z0), Vector3(x1, y, z1))
	k.block("floor", Vector3(hole.position.x, y - 0.6, z0), Vector3(hole.end.x, y, hole.position.y))
	k.block("floor", Vector3(hole.position.x, y - 0.6, hole.end.y), Vector3(hole.end.x, y, z1))
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		_pier(k, p.x, p.y, y - 0.6, 2.0)
	_wall(k, "stone", Vector3(x0, y, z1), Vector3(x1, y, z1), h, t, [{"at": 4.0, "w": 2.4, "spring": 2.8}])
	_way_lantern(k, Vector3(14.5, y + 3.2, z1 - 0.35), Vector3(0, 0, -1))
	_way_lantern(k, Vector3(17.5, y + 3.2, z1 - 0.35), Vector3(0, 0, -1))
	_wall(k, "stone", Vector3(x1, y, z0), Vector3(x0, y, z0), h, t, [{"at": 4.0, "w": 1.4, "spring": 3.2, "sill": 1.8, "k": 1.2, "glow": true}])
	var side_n: Array = []
	for i in 3:
		side_n.append({"at": 1.6 + 2.4 * float(i), "w": 1.0, "spring": 1.6, "sill": 0.9, "niche": true, "k": 0.7})
	_wall(k, "plaster", Vector3(x0, y, z0), Vector3(x0, y, z1), h, t, side_n, Vector3.LEFT)
	_wall(k, "plaster", Vector3(x1, y, z1), Vector3(x1, y, z0), h, t, side_n, Vector3.RIGHT)
	_bone_dado(k, Vector3(x0 + t * 0.5, y, z0 + 0.5), Vector3(x0 + t * 0.5, y, z1 - 0.5), Vector3.RIGHT, [0.47, 0.6, -0.7])
	_bone_dado(k, Vector3(x1 - t * 0.5, y, z0 + 0.5), Vector3(x1 - t * 0.5, y, z1 - 0.5), Vector3.LEFT, [0.47, 0.6, -0.7])
	for c: Vector2 in [Vector2(13.6, -105.6), Vector2(18.4, -105.6)]:
		k.candelabrum(Vector3(c.x, y, c.y), 1.8, _rng)
	k.block("dark", Vector3(x0, y + h, z0), Vector3(x1, y + h + 0.3, z1), true, 0.7)
	_gable_roof(k, Vector3(x0, 0, z0), Vector3(x1, 0, z1), y + h + 0.3, y + h + 3.0, true)
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		k.pinnacle("stone", Vector3(p.x, y + h, p.y), 0.7, 1.2, 2.2)
	k.pinnacle("slate", Vector3(16.0, y + h + 3.0, -103.0), 1.0, 0.3, 4.0)
	# altar
	k.block("stone", Vector3(14.6, y, -106.2), Vector3(17.4, y + 1.0, -104.8))
	k.block("stone", Vector3(14.4, y + 1.0, -106.4), Vector3(17.6, y + 1.15, -104.6), true, 0.9)
	k.candle_cluster(Vector3(14.9, y + 1.15, -105.5), 6, 0.2, _rng)
	k.candle_cluster(Vector3(17.1, y + 1.15, -105.5), 6, 0.2, _rng)
	for i in 6:
		var cp := Vector3(_rng.randf_range(12.8, 19.2), y, _rng.randf_range(-106.3, -99.7))
		if cp.x > hole.position.x - 0.5 and cp.z > hole.position.y - 0.4:
			cp.x = hole.position.x - 0.7                # not over the stairwell
		k.candle_cluster(cp, 5, 0.3, _rng)


# --- lights, lift, reliquary, enemies -------------------------------------------------------

func _lights() -> void:
	make_brazier("OssuaryGate", OssFrame.w(Vector3(24.0, HALL_Y, -31.0)), OssFrame.YAW)
	_omni("HallFill", Vector3(24.0, HALL_Y + 4.8, -31.0), Color(1.0, 0.62, 0.3), 1.1, 11.0, false)
	_omni("GalleryA", Vector3(22.25, GAL_Y + 3.6, -54.5), Color(1.0, 0.58, 0.28), 1.3, 9.0, false)
	_omni("GalleryB", Vector3(22.25, GAL_Y + 3.6, -63.0), Color(1.0, 0.58, 0.28), 1.3, 9.0, false)
	_omni("PitCandles", PIT_C + Vector3(0, 3.6, 0), Color(1.0, 0.6, 0.3), 2.6, 18.0, false)   # unshadowed: fights here re-rendered its cube map every frame
	_omni("Chapel", Vector3(16.0, PIT_Y + 3.0, -104.0), Color(1.0, 0.64, 0.36), 1.3, 8.0, false)     # (map audit: was violet, and flooded the bone chapel magenta; its candles' gold now)
	_omni("BridgeUnder", Vector3(8.0, OssFrame.POOL_Y + 2.0, -34.0), Color(0.55, 0.7, 1.0), 1.0, 6.0, false)      # the pool's cold glint under the bridge (30 Nov, MAP-19: it hung at y 8.6 with a 12 m reach and lit the bridge's underside, 24.6 m over the water)
	_omni("Landing", Vector3(-7.0, HALL_Y + 3.4, -34.0), Color(1.0, 0.6, 0.3), 1.5, 11.0, false)


func _omni(n: String, at: Vector3, col: Color, e: float, r: float, shadow: bool) -> void:
	var l := OmniLight3D.new()
	l.name = n
	l.light_color = col
	l.omni_range = r
	l.light_energy = e
	l.shadow_enabled = shadow
	l.set_meta(&"light_class", "fill")
	l.set_meta(&"base", {"e": e, "r": r, "a": 1.0})
	add_child(l)
	l.position = at
	LightPolicy.apply_fade(l)
	LightPolicy.apply_illumination(l)
	if not shadow:
		l.shadow_enabled = false


## The still pool in the pit (where the chasm had lava before the 14 Nov move): a dark, glassy sheet over the bed (the pit's
## only water: it takes the candle-light of the tiers), and a kill box under the bridge: the pool throws you back to the
## last ground you stood on.
func _pool() -> void:
	var holder := Node3D.new()
	holder.name = "Pool"
	add_child(holder)
	var kill := OssPool.new()
	kill.name = "PoolKill"
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var bx := BoxShape3D.new()
	bx.size = Vector3(42.0, 4.0, 112.0)
	cs.shape = bx
	kill.add_child(cs)
	holder.add_child(kill)
	kill.position = Vector3(8.0, OssFrame.POOL_Y - 2.4, -66.0)      # (Lava lifts its shape 1.2 m: the top face stands just under the surface)
	# the pool's face: black still water at the pool's level, the candles' light glints on it, the sky does not. It is the pit's
	# only water: the Realm's own open-water sheet (FenWater) is taken out under it once the Realm is in (_count_cut), because
	# that sheet takes the vortex sky (the pale void of the map audit's F27) and a flood lifts it 0.38 m through this face.
	# (30 Nov, Luke: "water covers a step on the way to the bone abbot on the stairs") the face was one plane over the pit
	# grown 7 m, and so ran through the Counting Stair's shaft at -15.96: from step 8 of the fifth flight down every tread
	# and landing stood under black water. It is laid now as quads round the shaft (OssPool.face_rects()): no water in the shaft.
	var face := MeshInstance3D.new()
	face.name = "PoolFace"
	face.mesh = OssPool.face_mesh()
	# (24 Dec: the Realm's water under a roof, still black, but it ripples and holds the hall's candles; it was a flat matt sheet)
	face.material_override = preload("res://core/world/realm/water_flow.gd").still(Color(0.12, 0.2, 0.26), Color(0.012, 0.016, 0.02))
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(face)



## The pool's face as local xz rects (OssPool.face_rects(): round the Counting Stair's shaft). zz/audit/tour_probe.gd reads this name.
static func pool_rects() -> Array[Rect2]:
	return OssPool.face_rects()


func _spawns() -> void:
	# the gallery's two camps guard the crypt: kill them and the bone portcullis rises.
	# The pit itself is the Abbot's: no standing camps there any more.
	EnemySpawner._seed(self, [
		{"at": OssFrame.w(Vector3(20.0, GAL_Y + 1.0, -56.0)), "kinds": ["wretch", "wretch"], "probe": 1.5, "r": 1.6, "seal": "oss_gallery"},
		{"at": OssFrame.w(Vector3(24.6, GAL_Y + 1.0, -62.5)), "kinds": ["ossuant", "spitter"], "probe": 1.5, "r": 1.4, "seal": "oss_gallery"},
	])


## The crypt: the portcullis at the head of the pit stair (the gallery seal), and (r34) the Abbot's
## raid in the pit hall under the bank: the arena on the hall's floor, a bone grille at each end of the
## raid door that shuts on the pull, the Bone Reliquary rising before the great mound when he falls.
func _crypt(hall: Node3D) -> void:
	WardSeal.make(self, "oss_gallery", OssFrame.w(Vector3(21.0, GAL_Y, -66.7)), OssFrame.wd(Vector3.FORWARD), 3.0, 3.0, "bone", "The bone portcullis")
	var da := OssHall.door_ang()
	var inward := OssFrame.wd(Vector3(-cos(deg_to_rad(da)), 0.0, -sin(deg_to_rad(da))))
	# he rises on the inner disc, off the entry axis (about 9 m from the pull, clear of the mound):
	# at 4.6 m, on the entry axis, his 5 m of robe filled the frame and showed the camera only a hem
	var spawn := OssHall.wat(da + 12.0, 13.6, OssHall.FLOOR_Y + 0.1)
	var arena := BossArena.make(self, "bone_abbot", "The Bone Abbot", OssHall.WC, 36.8, BoneAbbot, spawn)     # (18 Nov: 23 -> 36.8 with the 1.6x hall)
	arena.ceiling = 4.0                          # the stair's slit and the galleries never pull him
	arena.max_rise = 6.0                         # the mound stands in the middle of the floor
	# the inner grille at the floor's edge is the line the fight starts behind; the outer one in the
	# hall's wall shuts the stair off behind it (WoW's raid door, here two bone portcullises)
	arena.gate = WardSeal.make_arena_gate(self, "abbot_door", OssHall.wat(da, OssHall.TIER_A.x + 0.3), inward, 3.4, 3.6, "bone")
	arena.gates = [WardSeal.make_arena_gate(self, "abbot_gate", OssHall.wat(da, OssHall.WALL_R + 0.4), inward, 3.4, 3.6, "bone")]
	arena.intro_turn = true
	arena.frame_look = 0.9                      # his mitre rose into the name card at 0.7: seated lower, face and mitre clear of the title
	arena.subtitle = "Abbot Osric, still counting"
	arena.phase_titles = {4: "Abbot Osric"}
	hall.set("arena", arena)
	arena.room = hall                            # r34 raids: room_begin / room_reset / room_won
	arena.on_slain = func(fresh: bool) -> void:
		hall.call("restore")
		if Travel.relics.has("bone"):
			return                                    # already taken: gone from the world for good
		var r := Reliquary.new()
		r.name = "BoneReliquary"
		r.relic_id = "bone"
		r.size = 2.4                                  # a shrine you see from the door, not a trinket
		add_child(r)
		r.global_position = OssHall.wat(da, OssHall.MOUND_R + 1.8, OssHall.FLOOR_Y + 1.15)
		if fresh:
			SpellFx.rift_in(r.global_position)
			Events.toast.emit("The Bone Reliquary rises from the mound.")


## r34 crypt (tests, tools): a standing spot on the pit hall's floor, a few metres past the raid door's
## inner grille: teleporting here pulls the Bone Abbot.
static func abbot_pull_at() -> Vector3:
	return OssHall.wat(OssHall.door_ang(), OssHall.FLOOR_R - 4.0, OssHall.FLOOR_Y + 0.4)


## r34 crypt: the Counting Door, cut into the bank east of the pit: a threshold from the pit's east gap
## to the stair shaft's west door, and a gatehouse front on the shaft's face (the shaft, the stair and
## the hall below are oss_hall.gd's). The walls of the cut are built once the Realm's ground is in.
func _counting_door(k: OssKit) -> void:
	var dz := OssHall.DOOR_Z
	var fx := COUNT_DOOR_X
	k.block("floor", Vector3(PIT_C.x + PIT_R - 0.6, PIT_Y - 0.6, dz - 1.4), Vector3(fx + 0.6, PIT_Y, dz + 1.4))
	# the front: a skin of dressed stone over the shaft's west wall, up past the ground of the bank
	var top := PIT_Y + 6.4
	_wall(k, "stone", Vector3(fx - 0.25, PIT_Y, dz + 2.4), Vector3(fx - 0.25, PIT_Y, dz - 2.4), top - PIT_Y, 0.5, [{"at": 2.4, "w": 2.0, "spring": 1.6, "k": 0.75}])
	for s: float in [-1.0, 1.0]:
		var bz := dz + s * 2.6
		k.box("stone", Vector3(fx - 0.7, PIT_Y + 3.0, bz), Vector3(1.0, 6.0, 0.8), Basis.IDENTITY)          # buttresses
		k.pinnacle("stone", Vector3(fx - 0.7, PIT_Y + 6.0, bz), 0.7, 0.9, 1.9)
		var b := Vector3(fx - 0.55, PIT_Y + 2.4, dz + s * 1.45)
		k.box("iron", b + Vector3(-0.25, 0.0, 0.0), Vector3(0.5, 0.05, 0.05), Basis.IDENTITY, false)
		k.lantern(b + Vector3(-0.5, -0.12, 0.0), Vector3(0.26, 0.38, 0.26))
		k.candle_cluster(Vector3(fx - 1.2, PIT_Y, dz + s * 1.0), 5, 0.2, _rng)
	k.pinnacle("slate", Vector3(fx - 0.25, top, dz), 1.2, 0.3, 2.6)
	# a tally over the door: four strokes and the fifth across, over and over (the Abbot's count)
	for i in 4:
		for j in 5:
			var zz := dz - 1.6 + 0.85 * float(i) + 0.13 * float(j)
			if j == 4:
				k.box("dark", Vector3(fx - 0.51, PIT_Y + 3.65, zz - 0.26), Vector3(0.02, 0.07, 0.62), Basis(Vector3.RIGHT, 0.5), false)
			else:
				k.box("dark", Vector3(fx - 0.51, PIT_Y + 3.65, zz), Vector3(0.02, 0.5, 0.05), Basis.IDENTITY, false)
	for i in 9:
		k.skull(Vector3(fx - 0.6, PIT_Y + 4.2, dz - 1.2 + 0.3 * float(i)), OssKit.facing(Vector3.LEFT) + _rng.randf_range(-0.15, 0.15), 1.05, 1)


## the Counting Door's front against the quarry's south face. The shaft's west wall stands in
## the bank, and the terrain's cliff passes through it: once the Realm's ground is in, the cliff's band over
## the shaft is taken out (mesh and collision), the face is carried up to the crest in dressed stone (the
## door's gatehouse front), and a paved cap closes the hole to the bank's top.
func _count_cut() -> void:
	if not await _realm_ready() or get_node_or_null("CountCut") != null:
		return
	var root := _zone_root()
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var host := Node3D.new()
	host.name = "CountCut"
	host.set_meta("site", "oss_count_door")
	add_child(host)
	var k := OssKit.new()
	k.keep_lanes = false
	var dz := OssHall.DOOR_Z
	var fx := COUNT_DOOR_X - 0.25
	var z0 := OssHall.ZN_OUT - OssHall.SHAFT_T - 0.4                  # the shaft's north end (more negative)
	var z1 := OssHall.ZS_OUT + OssHall.SHAFT_T + 0.4                  # ... its south end
	# the threshold's low walls, from the pit's rim to the door
	for sd: float in [-1.0, 1.0]:
		k.parapet("stone", Vector3(PIT_C.x + PIT_R - 0.2, PIT_Y, dz + sd * 1.55), Vector3(COUNT_DOOR_X - 0.5, PIT_Y, dz + sd * 1.55), 1.0, 0.4)
	# the crest behind the face: the bank's top over the shaft
	var crest := PIT_Y + 6.4
	var z := z0
	while z <= z1:
		crest = maxf(crest, _ground_l(space, COUNT_DOOR_X + 5.4, z) + 0.45)
		z += 1.5
	var dn := 2.4
	_wall(k, "stone", Vector3(fx, PIT_Y, dz - dn), Vector3(fx, PIT_Y, z0), crest - PIT_Y, 0.5, [])      # north of the door
	_wall(k, "stone", Vector3(fx, PIT_Y, z1), Vector3(fx, PIT_Y, dz + dn), crest - PIT_Y, 0.5, [])      # south of it
	_wall(k, "stone", Vector3(fx, PIT_Y + 6.4, dz + dn), Vector3(fx, PIT_Y + 6.4, dz - dn), crest - PIT_Y - 6.4, 0.5, [])   # over the door's front
	for sd: float in [-1.0, 1.0]:                                                                    # pilasters between the door and the shaft's ends
		for off: float in [5.5, 9.5]:
			var bz := dz + sd * off
			if bz > z0 and bz < z1:
				k.box("stone", Vector3(fx - 0.45, PIT_Y + (crest - PIT_Y) * 0.5, bz), Vector3(0.9, crest - PIT_Y, 0.8), Basis.IDENTITY)
				k.pinnacle("stone", Vector3(fx - 0.45, crest, bz), 0.62, 0.8, 1.7)
	k.block("floor", Vector3(COUNT_DOOR_X, crest - 0.4, z0 - 0.3), Vector3(COUNT_DOOR_X + 5.0, crest, z1 + 0.3))   # the cap: flush with the bank's top
	k.commit(host, "CountCutBody")
	await Phys.window(get_tree())                # (the skirt below is set by ray)
	var hole: Array = []
	var n := punch_terrain(root, OssFrame.wrect(Rect2(COUNT_DOOR_X - 0.6, z0 + 0.2, 4.6, z1 - z0 - 0.4)), hole)
	var skirt := 0.0
	if not hole.is_empty():
		skirt = _count_skirt(host, space, hole[0] as AABB, z0, z1, crest)
	_count_bank(host, crest)
	# (30 Nov) the PoolFace is the pit's water: the Realm's sheet under it only did harm. Its cell over the pit's east foot
	# reached 0.2 m into the stair's lane A (x 29.8..30.0) at the pool's level, and in a flood the water shader lifts it
	# through the black face across the whole pit (the pale void of the map audit's F27 came back with the rain)
	var wet := punch_terrain(root, OssFrame.wrect(OssPool.footprint()), [], "FenWater")
	print("OSSUARY counting door cut: face to y %.1f, %d ground triangles lifted, the face carried %.1f m past the shaft; %d water triangles taken from under the pool" % [crest, n, skirt, wet])


## The bank's face between the shaft's south end and the gallery: from the Count door, looking down the Counting Stair,
## the quarry's east face there was open (the land's underside and the pit's pool showed as a pale void: the map audit's
## F27). A face of great rock slabs closes it, from the pool to the bank's crest, standing on the bank's foot (local
## x 29) south of the shaft (z -81.6 .. -67.3): off the threshold, the stair and the gallery.
func _count_bank(host: Node3D, crest: float) -> void:
	var rk := load("res://core/world/realm/rock_kit.gd")
	var wb := Basis(Vector3(0.0, 0.0, 1.0), Vector3.UP, Vector3(-1.0, 0.0, 0.0))      # width along local z, depth into the bank
	var zs := [-79.2, -74.4, -69.6]
	var y := BED_Y - 1.0
	var row := 0
	while y < crest:
		var hgt := minf(8.4, crest + 0.6 - y)
		for i in zs.size():
			var c := Vector3(30.3 + 0.25 * float((i + row) % 2), y + hgt * 0.5, float(zs[i]) + 0.3 * float(row % 2))
			rk.spawn(host, rk.slab(3480 + row * 7 + i, Vector3(5.3, hgt + 0.5, 2.6), "granite", 0.06), OssFrame.xf() * Transform3D(wb, c), true, 160.0)
		y += hgt - 0.4
		row += 1
	_bank_backing(host)


## The probe (zz/map_audit_shots.gd --variants, polish pass 20 Nov) showed the Count door's pale void is the open sky and the far Realm: south
## of the shaft the bank's terrain is missing behind the slabs (the Realm's triangles are 4 m, and the shaft's cut took whole ones), so from
## the threshold the eye passes between the slabs, over the pit, and out of the world. A dark backing behind the slabs closes it: a box of the
## kit's rock, two-sided, inside the bank (x 31.4 .. 40, y -5 .. 9, over the pit hall's roof and clear of the shaft, z -82.6 .. -60).
func _bank_backing(host: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "BankBacking"
	var bm := BoxMesh.new()
	bm.size = Vector3(8.6, 14.0, 22.6)
	mi.mesh = bm
	var m := (OssKit.mat("dark") as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_transform = OssFrame.xf() * Transform3D(Basis.IDENTITY, Vector3(35.7, 2.0, -71.3))


## The ground's triangles come out whole, so the cut reaches past the shaft as far as its last triangle does: from the Count
## door, looking down the Counting Stair, the bank's underside showed through beside the face as a pale void (the map audit's
## F27, 19 Nov). The face and the cap are carried on over the whole hole (`wb`, the lifted triangles' box, world): along the
## pit side in the same dressed stone, an end wall back into the bank, the cap flush with its top. The shaft itself (z0 .. z1)
## is untouched, so the stair is never in the way. Returns how far the face runs past the shaft's ends, in all.
func _count_skirt(host: Node3D, space: PhysicsDirectSpaceState3D, wb: AABB, z0: float, z1: float, crest: float) -> float:
	var a := OssFrame.l(wb.position)
	var b := OssFrame.l(wb.end)
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var k := OssKit.new()
	k.keep_lanes = false
	var fx := COUNT_DOOR_X - 0.25
	var xe := maxf(hi.x + 0.6, COUNT_DOOR_X + 5.0)
	var ran := 0.0
	for side: float in [1.0, -1.0]:
		var za := (z1 + 0.3) if side > 0.0 else (z0 - 0.3)       # the cap's edge as built
		var zb := (hi.z + 0.6) if side > 0.0 else (lo.z - 0.6)
		if (zb - za) * side <= 0.05:
			continue
		var top := crest
		var z := za
		while (zb - z) * side > -0.01:
			top = maxf(top, _ground_l(space, xe + 0.6, z) + 0.45)
			z += 1.0 * side
		_wall(k, "stone", Vector3(fx, PIT_Y, za), Vector3(fx, PIT_Y, zb), top - PIT_Y, 0.5, [])
		k.block("floor", Vector3(COUNT_DOOR_X, top - 0.4, minf(za, zb)), Vector3(xe, top, maxf(za, zb)))
		k.block("stone", Vector3(fx - 0.25, PIT_Y - 1.0, zb - 0.25), Vector3(xe, top - 0.4, zb + 0.25), true, 0.86)
		k.pinnacle("stone", Vector3(fx - 0.45, top, zb), 0.62, 0.8, 1.7)
		ran += absf(zb - za)
	if hi.x + 0.6 > COUNT_DOOR_X + 5.0:
		k.block("floor", Vector3(COUNT_DOOR_X + 5.0, crest - 0.4, z0 - 0.3), Vector3(hi.x + 0.6, crest, z1 + 0.3))
	if ran > 0.0 or hi.x + 0.6 > COUNT_DOOR_X + 5.0:
		k.commit(host, "CountSkirtBody")
	return ran


## Until the Realm's ground is final (realm.gd marks its root "realm_done" last of all). No clock on it: a load over three minutes
## used to end the wait, and the cut below went into land the build was still writing (its next write put the lifted ground back
## in the stair, and left the unseen row of land solid across every cave's and hall's door). False once this has left the tree.
func _realm_ready() -> bool:
	while is_inside_tree() and not _zone_root().has_meta("realm_done"):    # (asked each frame: the land may not have begun yet)
		await get_tree().process_frame
	return is_inside_tree()


## The Charnel Abbey (oss_abbey.gd) once the Realm's ground is in.
func _abbey() -> void:
	if not await _realm_ready():
		return
	await get_tree().physics_frame
	if is_inside_tree():
		OssAbbey.build(self)


## r34 crypt: take the terrain triangles whose centres lie in `r` (world xz) out of Zone/Terrain and its body (made degenerate, so
## both keep the layout TerrainStamp reads them by; Jolt drops such faces). With `mesh_name`
## another of the Realm's single-surface meshes (30 Nov: "FenWater", the open-water sheet) loses its triangles there; only the
## terrain has a body.
static func punch_terrain(root: Node, r: Rect2, hole: Array = [], mesh_name := "Terrain") -> int:
	var n := 0
	var box := AABB()
	var terrain := root.find_child(mesh_name, true, false) as MeshInstance3D
	if terrain and terrain.mesh is ArrayMesh:
		var m := terrain.mesh as ArrayMesh
		var arrays := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var xf := terrain.global_transform
		if not idx.is_empty():
			for t in range(0, idx.size(), 3):
				var c := xf * ((verts[idx[t]] + verts[idx[t + 1]] + verts[idx[t + 2]]) / 3.0)
				if r.has_point(Vector2(c.x, c.z)):
					for q in 3:
						var vw := xf * verts[idx[t + q]]
						box = AABB(vw, Vector3.ZERO) if n == 0 and q == 0 else box.expand(vw)
					idx[t + 1] = idx[t]
					idx[t + 2] = idx[t]
					n += 1
			if n > 0:
				arrays[Mesh.ARRAY_INDEX] = idx
				var mat := m.surface_get_material(0)
				m.clear_surfaces()
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				if mat:
					m.surface_set_material(0, mat)
				hole.append(box)
	if mesh_name != "Terrain":
		return n
	var body := root.find_child("TerrainBody", true, false) as StaticBody3D
	if body:
		for cs in body.find_children("*", "CollisionShape3D", true, false):
			var sh := (cs as CollisionShape3D).shape as ConcavePolygonShape3D
			if sh == null:
				continue
			var faces := sh.get_faces()
			var xf := (cs as CollisionShape3D).global_transform
			var lifted := false
			for t in range(0, faces.size(), 3):
				var c := xf * ((faces[t] + faces[t + 1] + faces[t + 2]) / 3.0)
				if r.has_point(Vector2(c.x, c.z)):
					faces[t + 1] = faces[t]
					faces[t + 2] = faces[t]
					lifted = true
			if lifted:
				var ns := ConcavePolygonShape3D.new()
				ns.backface_collision = sh.backface_collision
				ns.set_faces(faces)
				(cs as CollisionShape3D).shape = ns
	return n

func _zone_root() -> Node:
	var n := get_parent()
	while n and not n.has_meta("realm_built"):
		n = n.get_parent()
	return n if n else get_parent()


## Ground height (local y) under a local xz: the Realm's terrain, seen through the frame.
func _ground_l(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var wp := OssFrame.w(Vector3(x, 0.0, z))
	return RealmLayout.ground(space, wp.x, wp.z) - OssFrame.ORIGIN.y
