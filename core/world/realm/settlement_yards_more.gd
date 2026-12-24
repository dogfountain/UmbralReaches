extends RefCounted
## More scenes for the towns' yards (settlement_yards.gd calls `scene`): wells, fences and workshops in three seeded variants each, plus
## a second washing line (blankets), a second pen (geese) and the kitchen garden. Kit boxes, tubes and quads from the same materials the other scenes use,
## so they merge into the cell's existing meshes (no new draw call); built inside the yards' GenCache'd kit. No class_name.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Dress := preload("res://core/world/realm/wonders/r39/wonder_dress.gd")
const ClothFree := preload("res://core/world/reactive/cloth_free.gd")
const LK := preload("res://core/world/realm/lore/lore_kit.gd")
const GroundSeat := preload("res://core/world/realm/ground_seat.gd")

const KINDS := ["well", "fence", "workshop", "linen", "geese", "garden"]


## A scene's local (x, z) on the ground as it lies there: the lowest of the point and four round it at `r`, so nothing set on it hangs.
static func foot(o: Vector3, b: Basis, x: float, z: float, r := 0.25) -> Vector3:
	var ground := GroundSeat.fast_fn()
	var q := o + b * Vector3(x, 0.0, z)
	var y := float(ground.call(q.x, q.z))
	for d: Vector2 in [Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
		y = minf(y, float(ground.call(q.x + d.x, q.z + d.y)))
	return Vector3(q.x, y, q.z)


## A post at local (x, z) from the ground there up to `top` over the scene's middle (what it carries is level).
static func post(k: WK, o: Vector3, b: Basis, x: float, z: float, top: float, rad: float, solid := true) -> void:
	k.tube("wood_big", foot(o, b, x, z, rad) + Vector3.DOWN * 0.1, o + b * Vector3(x, top, z), rad, rad * 0.86, 5, solid, 0.7)


## The variant (0-2) a spot gets: a hash of where it is, so the same yard always looks the same.
static func variant(o: Vector3) -> int:
	return absi(hash(Vector3i((o * 3.0).round()))) % 3


static func scene(k: WK, kind: String, o: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var v := variant(o)
	match kind:
		"well":
			_well(k, o, b, v)
		"fence":
			_fence(k, o, b, v)
		"workshop":
			_workshop(k, o, b, v)
		"linen":
			_linen(k, o, b, v)
		"garden":
			_garden(k, o, b)
		_:
			_geese(k, o, b, v)


static func _well(k: WK, mid: Vector3, b: Basis, v: int) -> void:
	var o := foot(mid, b, 0.0, 0.0, 1.0)                              # the curb stands on the lowest ground round it
	for i in 10:                                                      # the curb: a ring of stones round dark water
		var a := TAU * float(i) / 10.0
		k.kit.box("stone_big", o + b * Vector3(cos(a) * 0.85, 0.45, sin(a) * 0.85), Vector3(0.5, 0.9, 0.34), b * Basis(Vector3.UP, -a + PI * 0.5), true, 0.82 + 0.1 * float(i % 3))
	k.kit.box("dark", o + Vector3.UP * 0.5, Vector3(1.3, 0.05, 1.3), b, false, 0.4)
	match v:
		0:                                                            # a roofed well with a windlass
			for s: float in [-1.0, 1.0]:
				k.tube("wood_big", o + b * Vector3(s * 1.0, 0.0, 0.0), o + b * Vector3(s * 1.0, 2.3, 0.0), 0.07, 0.06, 5, true, 0.7)
				k.kit.box("wood_big", o + b * Vector3(s * 0.55, 2.55, 0.0), Vector3(1.4, 0.07, 1.5), b * Basis(Vector3.BACK, s * -0.5), false, 0.65)      # down and out from the ridge onto the posts
			k.beam("wood_big", o + b * Vector3(-1.0, 1.7, 0.0), o + b * Vector3(1.0, 1.7, 0.0), 0.09, 0.09, false, 0.65)
			Dress.rope(k, o + b * Vector3(0.0, 1.7, 0.0), o + b * Vector3(0.0, 0.75, 0.0), 0.0, 0.015, "wood_big", 3)
			k.tube("wood_big", o + b * Vector3(0.0, 0.5, 0.0), o + b * Vector3(0.0, 0.8, 0.0), 0.12, 0.1, 6, false, 0.7)
		1:                                                            # a sweep: a forked post and a long pole, a stone to balance it
			post(k, o, b, 1.3, 0.0, 2.9, 0.09)
			k.beam("wood_big", o + b * Vector3(2.4, 2.1, 0.0), o + b * Vector3(-0.9, 3.3, 0.0), 0.07, 0.07, false, 0.65)
			k.kit.box("stone_big", o + b * Vector3(2.4, 1.8, 0.0), Vector3(0.4, 0.4, 0.4), b, false, 0.8)
			Dress.rope(k, o + b * Vector3(-0.8, 3.25, 0.0), o + b * Vector3(-0.5, 0.9, 0.0), 0.1, 0.015, "wood_big", 4)
		_:                                                            # an open curb with a lid of planks half off and a bucket
			for i in 4:
				k.kit.box("wood_big", o + b * Vector3(-0.3 + 0.3 * float(i), 0.95, 0.0), Vector3(0.26, 0.06, 1.5), b * Basis(Vector3.UP, 0.1 * float(i % 2)), false, 0.7)
			Dress.barrel(k, foot(o, b, 1.4, 0.6), 0.0, 0.5)
	Dress.crate(k, foot(o, b, -1.5, 1.0), 0.4, 0.5)


const FENCES := ["yard_fence_post_rail", "yard_fence_wattle", "yard_fence_picket"]


static func _fence(k: WK, o: Vector3, b: Basis, v: int) -> void:
	# easy models: a Blender run of seven posts (tools/blender/easy/fences.py)
	# (30 Nov sweep: its solids were a post every third on the post-and-rail, the first post alone on the picket and none on
	# the wattle: the wanderer walked through the rails and the hurdles. Now the run is one thin solid, post to post.)
	# the run lies along the ground from end to end, let down until no post hangs
	var rise := (foot(o, b, 3.0, 0.0, 0.1).y - foot(o, b, -3.0, 0.0, 0.1).y) / 6.0
	var at := o
	for i in 7:
		var x := -3.0 + float(i)
		at.y = minf(at.y, foot(o, b, x, 0.0, 0.1).y - rise * x)
	var fb := b * Basis(Vector3.BACK, atan(rise))
	k.prop_xf(FENCES[v % FENCES.size()], Transform3D(fb, at))
	LK.col_box(k.kit, at + fb * Vector3(0.0, 0.55, 0.0), Vector3(6.12, 1.1, 0.14), fb)


static func _workshop(k: WK, o: Vector3, b: Basis, v: int) -> void:
	match v:
		0:                                                            # the carpenter: a bench and vice, planks stacked on sticks, a log on trestles
			var bench := foot(o, b, -1.0, 0.0, 0.8)
			k.kit.box("wood_big", bench + Vector3.UP * 0.85, Vector3(2.0, 0.12, 0.7), b, false, 0.8)
			for s: float in [-1.0, 1.0]:
				k.kit.box("wood_big", bench + b * Vector3(s * 0.8, 0.35, 0.0), Vector3(0.12, 0.9, 0.6), b, false, 0.65)
			k.kit.box("iron", bench + b * Vector3(-0.8, 0.98, 0.25), Vector3(0.12, 0.14, 0.12), b, false, 0.55)
			var stack := foot(o, b, 1.2, 0.0, 0.8)
			for i in 5:
				k.kit.box("wood_big", stack + Vector3.UP * (0.04 + 0.1 * float(i)), Vector3(2.0, 0.1 if i == 0 else 0.07, 0.4), b * Basis(Vector3.UP, 0.04 * float(i % 2)), false, 0.75 + 0.05 * float(i))
			var trunk := foot(o, b, 0.2, 1.3, 0.6)
			for s: float in [-0.45, 0.45]:
				k.kit.box("wood_big", trunk + b * Vector3(s, 0.05, 0.0), Vector3(0.14, 0.24, 0.5), b, false, 0.6)
			k.tube("wood_big", trunk + b * Vector3(-0.7, 0.35, 0.0), trunk + b * Vector3(0.7, 0.35, 0.0), 0.2, 0.2, 7, false, 0.7, Vector2(1.0, -1.0), true)
		1:                                                            # the cooper: barrels finished, one half-staved on its hoop
			for i in 3:
				Dress.barrel(k, foot(o, b, -1.4 + 1.0 * float(i), 0.0), 0.0, 0.9)
			var staved := foot(o, b, 1.6, 0.9, 0.42)
			for i in 9:
				var a := TAU * float(i) / 9.0
				k.kit.box("wood_big", staved + b * Vector3(cos(a) * 0.42, 0.4, sin(a) * 0.42), Vector3(0.12, 0.8, 0.04), b * Basis(Vector3.UP, -a + PI * 0.5), false, 0.78)
			k.tube("iron", staved + Vector3.UP * 0.1, staved + Vector3.UP * 0.16, 0.46, 0.46, 8, false, 0.6)
		_:                                                            # the tanner: a frame stretched with hides, a vat
			for s: float in [-1.0, 1.0]:
				post(k, o, b, s * 1.5, 0.0, 2.0, 0.06, false)
			k.beam("wood_big", o + b * Vector3(-1.5, 1.95, 0.0), o + b * Vector3(1.5, 1.95, 0.0), 0.07, 0.07, false, 0.7)
			for i in 3:
				var x := -0.9 + 0.9 * float(i)
				var tp := o + b * Vector3(x, 1.9, 0.0)
				k.kit.quad("chalk", tp + b * Vector3(-0.35, 0.0, 0.0), tp + b * Vector3(0.35, 0.0, 0.0), tp + b * Vector3(0.3, -1.2, 0.0), tp + b * Vector3(-0.3, -1.1, 0.0), b * Vector3(0.0, 0.0, 1.0), false, 0.55 + 0.1 * float(i))
				k.kit.quad("chalk", tp + b * Vector3(-0.35, 0.0, 0.0), tp + b * Vector3(0.35, 0.0, 0.0), tp + b * Vector3(0.3, -1.2, 0.0), tp + b * Vector3(-0.3, -1.1, 0.0), b * Vector3(0.0, 0.0, -1.0), false, 0.45)
			var vat := foot(o, b, 0.0, 1.4, 0.55)
			k.tube("wood_big", vat, vat + Vector3.UP * 0.8, 0.55, 0.6, 9, false, 0.7, Vector2(1.0, -1.0), true)
			k.kit.box("dark", vat + Vector3.UP * 0.76, Vector3(0.9, 0.04, 0.9), b, false, 0.4)


static func _linen(k: WK, o: Vector3, b: Basis, v: int) -> void:
	for s: float in [-1.0, 1.0]:
		post(k, o, b, s * 2.4, 0.0, 2.2, 0.07, false)
	Dress.rope(k, o + b * Vector3(-2.4, 2.1, 0.0), o + b * Vector3(2.4, 2.1, 0.0), 0.25, 0.02, "wood_big", 6)
	for i in (2 if v == 0 else 3):                                    # whole blankets, long and heavy, hung doubled over the line
		var x := -1.4 + (2.8 if v == 0 else 1.4) * float(i)
		var u := x / 2.4
		var tp := o + b * Vector3(x, 2.1 - 0.25 * (1.0 - u * u) + 0.02, 0.0)      # (30 Nov sweep: over the sagging rope, not 0.15 m above it)
		var h := 1.2 + 0.2 * float(v)
		for side: float in [-1.0, 1.0]:                               # (24 Dec: stone-textured quads, stiff in a gale; the washing's linen, a fall each side)
			k.prop_xf(ClothFree.LINEN, Transform3D((b * Basis(Vector3.UP, PI if side < 0.0 else 0.0)).scaled_local(Vector3(1.1, h * (1.0 if side > 0.0 else 0.86), 1.2)),
				tp + b * Vector3(-0.55 * side, 0.02, 0.03 * side)), false)


static func _geese(k: WK, o: Vector3, b: Basis, v: int) -> void:
	k.prop_xf("yard_hurdles", Transform3D(b, o))                  # easy models: the woven hurdle ring (tools/blender/easy/fences.py)
	k.prop_xf("trough", Transform3D(b.scaled(Vector3.ONE * 0.75), foot(o, b, -0.8, 0.3)))
	k.prop_xf("site_hay_a", Transform3D((b * Basis(Vector3.UP, 0.3 * float(v))).scaled(Vector3.ONE * 0.6), foot(o, b, 0.8, -0.2)))
	for i in 3 + v:                                                   # the geese (30 Nov: modelled, tools/blender/yard_animals.py), heads up or grazing
		var at := GOOSE_AT[i] + Vector2(rng_f(i, v), rng_f(i + 7, v)) * 0.12
		var gb := Basis(Vector3.UP, float(i) * 1.9)
		k.prop_xf("yard_goose_%s" % ("a" if (i + v) % 2 == 0 else "b"), Transform3D(gb, foot(o, b, at.x, at.y, 0.12)))


const GOOSE_AT: Array[Vector2] = [Vector2(0.75, 0.75), Vector2(0.1, -0.85), Vector2(-0.95, -0.45), Vector2(-0.35, 0.95), Vector2(0.15, 0.1)]      ## clear of the trough and the hay


## The kitchen garden: five rows of turned soil, each metre of a row on the ground under it, leafy plants along them, bean poles on the
## middle row, a water barrel. The soil and the leaf are the lore gardens' own materials (LoreKit.garden: Hearthward's).
static func _garden(k: WK, o: Vector3, b: Basis) -> void:
	var rng := k.rng
	for row in 5:
		var x := -1.5 + 0.75 * float(row)
		for seg in 3:
			var at := foot(o, b, x, -0.9 + 0.9 * float(seg), 0.4)
			var cm := CreatureMesh.new(rng.randi() % 1000)
			cm.tube(PackedVector3Array([b * Vector3(0.0, 0.0, -0.5), b * Vector3(0.0, 0.0, 0.5)]), PackedFloat32Array([0.26, 0.26]), 6, Color(1, 1, 1), 0.0, 0.25, 0.0, Vector2(1.0, 0.45))
			LK.organic(k.kit, "lore_soil", cm.commit(), Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.02))
		for i in 6:
			if rng.randf() < 0.15:
				continue                                              # a gap in the row
			var at := foot(o, b, x, -1.2 + 0.48 * float(i) + rng.randf_range(-0.05, 0.05), 0.1)
			LK.organic(k.kit, "lore_leaf", _plant((row + rng.randi() % 2) % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), at + Vector3.UP * 0.1))
	for s: float in [-1.0, 1.0]:
		k.tube("wood_big", foot(o, b, 0.0, s * 0.9, 0.05) + Vector3.DOWN * 0.1, o + b * Vector3(0.0, 1.5, s * 0.9), 0.03, 0.03, 4, false, 0.7)
	k.beam("wood_big", o + b * Vector3(0.0, 1.42, -1.0), o + b * Vector3(0.0, 1.42, 1.0), 0.03, 0.03, false, 0.7)
	Dress.barrel(k, foot(o, b, 2.75, 1.0), 0.0, 0.8)


## One plant of the garden (0 a cabbage, 1 a kale, 2 a turnip's tops), built once.
static func _plant(v: int) -> ArrayMesh:
	return LK.pooled("yard_plant%d" % v, func() -> ArrayMesh:
		var pm := CreatureMesh.new(840 + v)
		var col: Color = [Color(0.72, 0.95, 0.7), Color(0.5, 0.75, 0.52), Color(0.85, 0.95, 0.6)][v]
		for ring in 2:
			var n := 5 - ring
			var lift := 0.5 + 0.45 * float(ring) + 0.25 * float(v % 2)           # the inner leaves stand steeper
			for lf in n:
				var a := TAU * (float(lf) + 0.5 * float(ring)) / float(n)
				var r := 0.12 - 0.05 * float(ring)
				pm.blob(Vector3(cos(a) * r, 0.05 + 0.05 * float(ring) + 0.04 * float(v % 2), sin(a) * r), Vector3(0.12, 0.018, 0.07), Basis(Vector3.UP, -a) * Basis(Vector3.BACK, lift), col, 0.0, 0.2, 0.0, 3, 6)
		if v == 0:
			pm.blob(Vector3(0.0, 0.1, 0.0), Vector3(0.09, 0.08, 0.09), Basis.IDENTITY, col, 0.0, 0.15, 0.0, 4, 7)
		return pm.commit())


static func rng_f(i: int, v: int) -> float:
	return float(absi(hash(Vector2i(i, v))) % 200) / 100.0 - 1.0
