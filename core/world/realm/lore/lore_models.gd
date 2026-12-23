extends RefCounted
## The lore kit's modelled props placed in the world (split from lore_kit.gd, which keeps one-line delegates with the same signatures):
## fence, dry-stone wall, bench, lamp post, saints, cart, scarecrow. Each takes the LoreKit instance `lk` (its rng, ground sampler, kits and
## model placers). Models: tools/blender/lore_props.py -> art/models/props/lore_*.glb. Load by path (no class_name).

const GroundSeat := preload("res://core/world/realm/ground_seat.gd")


## Post-and-rail fence a -> b (ground points); `gaps` leaves missing/fallen rails (lore_fence_post*.glb, lore_fence_rail.glb).
static func fence(lk: Object, a: Vector3, b: Vector3, gaps := 0.15) -> void:
	var rng: RandomNumberGenerator = lk.rng
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var n := maxi(1, int(d.length() / 1.9))
	var along := d.normalized()
	var bas := Basis(along, Vector3.UP, along.cross(Vector3.UP).normalized())
	var posts: Array[Vector3] = []
	for i in n + 1:
		var q := a.lerp(b, float(i) / float(n))
		q.y = lk.g(q.x, q.z)
		posts.append(q)
		var lean := Basis(Vector3.RIGHT, rng.randf_range(-0.08, 0.08)) * Basis(Vector3.BACK, rng.randf_range(-0.08, 0.08))
		rng.randf_range(0.7, 0.9)
		lk.scatter("lore_fence_post_b.glb" if i % 3 == 1 else "lore_fence_post.glb", Transform3D(bas * lean, q))
		lk.col_box(lk.p, q + Vector3.UP * 0.45, Vector3(0.11, 1.2, 0.11), bas * lean)
	for i in n:
		for ry: float in [0.42, 0.82]:
			var q0 := posts[i] + Vector3.UP * ry
			var q1 := posts[i + 1] + Vector3.UP * ry
			if rng.randf() < gaps:
				if rng.randf() < 0.5:     # fallen rail on the ground
					var mid := (q0 + q1) * 0.5
					mid.y = lk.g(mid.x, mid.z) + 0.04
					lk.scatter("lore_fence_rail.glb", Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)) * bas * Basis.from_scale(Vector3(q0.distance_to(q1) * 0.9, 0.9, 1.5)), mid))
				continue
			var dd := q1 - q0
			var ang := atan2(dd.y, Vector2(dd.x, dd.z).length())
			rng.randf_range(0.72, 0.9)
			lk.scatter("lore_fence_rail.glb", Transform3D(bas * Basis(Vector3.BACK, ang) * Basis.from_scale(Vector3(dd.length() + 0.2, 1.0, 1.0)), (q0 + q1) * 0.5))


const WALL_STEP := 0.3           ## the most one piece of a dry-stone wall stands over the next


## Dry-stone wall a -> b (ground points), `h` tall, broken in places (`ruin` 0..1): a segment per half-metre-ish stretch, a
## modelled body (lore_wall_*: courses of worn stones, mossy for key lore_moss, dressed for lore_ashlar, a stump where it is
## down to the footing) with a cope stone along the top, tumbled stones at the foot.
static func drystone(lk: Object, a: Vector3, b: Vector3, h := 1.0, ruin := 0.3, key := "lore_moss", kit: OssKit = null) -> void:
	var rng: RandomNumberGenerator = lk.rng
	var kk: OssKit = kit if kit else lk.k
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := d.length()
	var along := d.normalized()
	var side := along.cross(Vector3.UP).normalized()
	var tone := "m" if key == "lore_moss" else "p"
	var x := 0.0
	var run := []                         # [middle on the ground, width, height] of each piece
	var phase := fposmod(a.x * 3.1 + a.z * 5.3, TAU)      # one slow sag and rise along the whole wall
	while x < length:
		var sw := rng.randf_range(0.5, 0.9)
		var q := a + along * (x + sw * 0.5)
		q.y = lk.g(q.x, q.z)
		var drawn := h * (1.0 - ruin * clampf(0.5 + 0.8 * sin(x * 0.7 + float(rng.randi() % 7)), 0.0, 1.0))
		var down := rng.randf() < ruin * 0.25
		if down:
			drawn = 0.25
		var y := q.y - 0.2                # (the courses' random draws, as the stone-by-stone wall drew them: the landmark's stream stays as it was)
		while y < q.y + drawn:
			y += rng.randf_range(0.22, 0.34)
			for _i in 5:
				rng.randf()
		run.append([q, sw, 0.25 if down else h * (1.0 - ruin * clampf(0.5 + 0.8 * sin(x * 0.7 + phase), 0.0, 1.0))])
		if rng.randf() < ruin * 0.5:      # tumbled stones at the foot
			var fq := q + side * (rng.randf_range(0.6, 1.3) * (1.0 if rng.randf() < 0.5 else -1.0))
			fq.y = lk.g(fq.x, fq.z) + 0.1
			var fb := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
			rng.randf()
			lk.scatter("lore_rubble_%s_%s.glb" % ["abcd"[int(absf(q.x * 3.1 + q.z * 5.3)) % 3], tone], Transform3D(fb * Basis.from_scale(Vector3(0.45, 0.24, 0.32)), fq - fb * Vector3(0, 0.12, 0)))
		x += sw
	# a breach falls away on both sides, a course or so a piece: it was a slot cut to the footing between two standing stacks
	for i in range(1, run.size()):
		run[i][2] = minf(run[i][2], run[i - 1][2] + WALL_STEP)
	for i in range(run.size() - 2, -1, -1):
		run[i][2] = minf(run[i][2], run[i + 1][2] + WALL_STEP)
	for pc: Array in run:
		var q: Vector3 = pc[0]
		var sw: float = pc[1]
		var top: float = pc[2]
		var gy := q.y
		var wb := Basis(along * sw, Vector3.UP, side)
		var vi := int(absf(q.x * 3.1 + q.z * 5.3)) % 3
		var file := "lore_wall_%s_%s.glb" % ["abc"[vi], tone]
		var sy := top
		if key == "lore_ashlar":
			file = "lore_wall_ashlar.glb"
		if top < 0.6:
			file = "lore_wall_stump_%s.glb" % tone
			sy = top / 0.5
		lk.scatter(file, Transform3D(wb * Basis.from_scale(Vector3(1.0, sy, 1.0)), Vector3(q.x, gy, q.z)))
		lk.col_box(kk, Vector3(q.x, gy + top * 0.5 - 0.1, q.z), Vector3(sw, top + 0.2, 0.55), Basis(along, Vector3.UP, side))
		if top > 0.6:                     # cope stones on edge
			lk.scatter("lore_wall_cope.glb", Transform3D(Basis(along * sw * 0.92, Vector3.UP, side), Vector3(q.x, gy + top + 0.02, q.z)))


## A stone-legged plank bench (lore_bench.glb). Returns where it stands once set on the ground.
static func bench(lk: Object, at: Vector3, yaw: float) -> Transform3D:
	lk.prop("lore_bench.glb", Transform3D(Basis(Vector3.UP, yaw), at), false)
	var xf: Transform3D = lk.seated
	lk.col_box(lk.p, xf * Vector3(0, 0.44, 0), Vector3(1.6, 0.08, 0.38), xf.basis)
	for sx: float in [-0.6, 0.6]:
		lk.col_box(lk.p, xf * Vector3(sx, 0.2, 0), Vector3(0.22, 0.42, 0.34), xf.basis)
	return xf


## A lantern on a post (iron cage, glass: lore_lamp_post_dark.glb, or lore_lamp_post_lit.glb whose lamp glass takes the kit's lit glass).
## Returns the glass point. The plinth and the post stay solid.
static func lamp_post(lk: Object, at: Vector3, yaw: float, lit := false) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	lk.prop("lore_lamp_post_lit.glb" if lit else "lore_lamp_post_dark.glb", Transform3D(b, at), false)
	at = lk.seated.origin
	lk.col_box(lk.p, at + Vector3.UP * 0.06, Vector3(0.46, 0.12, 0.46), b)
	lk.col_box(lk.p, at + Vector3.UP * 0.2, Vector3(0.32, 0.18, 0.32), b)
	lk.col_box(lk.p, at + Vector3.UP * 1.3, Vector3(0.13, 2.3, 0.13), b)
	return at + b * Vector3(0, 1.95, -0.48)


## A saint on a plinth at ground point `at` facing `yaw`. Returns the plinth's front face point. The carved saint (lore_saint_0..3.glb:
## 0 whole with a bowl of coals, 1 face cut away with a lantern, 2 face and a hand taken with a book, 3 headless with a sword) stands on a worn block and cap
## (lore_plinth_*.glb); the block reaches well below the ground, so a slope never leaves it hanging.
static func saint(lk: Object, at: Vector3, yaw: float, variant: int, plinth := 0.7, s := 1.0, _key := "lore_tstone") -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	var bot := at.y - 0.4
	var deep := bot - 0.35
	lk.scatter("lore_plinth_block.glb", Transform3D(b * Basis.from_scale(Vector3(0.95 * s, at.y + plinth - deep, 0.85 * s)), Vector3(at.x, deep, at.z)))
	lk.scatter("lore_plinth_base.glb", Transform3D(b.scaled(Vector3(s, 1.0, s)), Vector3(at.x, at.y - 0.02, at.z)))        # the moulded foot
	lk.scatter("lore_plinth_cap.glb", Transform3D(b.scaled(Vector3(s, 1.0, s)), at + Vector3.UP * (plinth - 0.04)))
	lk.scatter("lore_saint_%d.glb" % variant, Transform3D(b.scaled(Vector3.ONE * s), at + Vector3.UP * plinth))
	lk.col_box(lk.k, Vector3(at.x, (bot + at.y + plinth) * 0.5, at.z), Vector3(0.95, at.y + plinth - bot, 0.85) * Vector3(s, 1, s), b)
	lk.col_box(lk.k, at + Vector3.UP * (plinth - 0.04), Vector3(1.08 * s, 0.1, 0.98 * s), b)
	lk.col_box(lk.k, at + Vector3.UP * (plinth + 1.0 * s), Vector3(0.6, 2.0, 0.55) * s, b)
	return at + b * Vector3(0, plinth * 0.5, -0.44 * s)


## A statue lying where it fell (yaw = direction its head points), level on a floor or, with `on_land`, along the slope of the ground.
static func fallen_saint(lk: Object, at: Vector3, yaw: float, variant: int, face_down := true, on_land := false) -> void:
	var rng: RandomNumberGenerator = lk.rng
	var flat := Basis(Vector3.UP, yaw)
	if on_land:
		flat = GroundSeat.lie(GroundSeat.fast_fn(), Vector2(at.x + sin(yaw) * 0.9, at.z + cos(yaw) * 0.9), flat)
	var lie := flat * Basis(Vector3.RIGHT, (PI * 0.5 if face_down else -PI * 0.5)) * Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
	var xf := Transform3D(lie, at + Vector3.UP * 0.22)
	lk.scatter("lore_saint_%d.glb" % variant, xf)
	lk.col_box(lk.k, xf * Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.4), lie)


## A cart (two spoked wheels, plank bed, shafts; art/models/props/lore_cart_*.glb). broken: a wheel off and lying, the bed
## down on that corner. Returns the tailboard point.
static func cart(lk: Object, at: Vector3, yaw: float, broken := false, load_kind := "") -> Vector3:
	var rng: RandomNumberGenerator = lk.rng
	var b := Basis(Vector3.UP, yaw)
	var tilt := Basis.IDENTITY
	if broken:
		tilt = Basis(Vector3.BACK, -0.22) * Basis(Vector3.RIGHT, 0.06)
	var bb := b * tilt
	var bed := at + Vector3.UP * (0.55 + 0.12 - (0.3 if broken else 0.0))
	var load := load_kind if load_kind == "hay" or load_kind == "sacks" else "none"
	lk.prop("lore_cart_%s_%s.glb" % ["broken" if broken else "whole", load], Transform3D(b, at), false)
	lk.col_box(lk.p, bed, Vector3(1.3, 0.08, 2.2), bb)
	if load == "hay":
		rng.randi()
	elif load == "sacks":
		for i in 4:                   # (the old sacks' seeds, turns and spreads)
			rng.randi()
			rng.randf_range(-0.6, 0.6)
			rng.randf_range(-0.3, 0.3)
	return bed + bb * Vector3(0, 0.25, 1.2)


## Scarecrow: a cross of poles, a sack head, a rag coat (art/models/props/lore_scarecrow.glb).
static func scarecrow(lk: Object, at: Vector3, yaw: float) -> void:
	var rng: RandomNumberGenerator = lk.rng
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12))
	rng.randi()                       # (the old coat's and hat's seeds: the landmark's random stream stays as it was)
	rng.randi()
	lk.prop("lore_scarecrow.glb", Transform3D(b, at), false)
	lk.col_box(lk.p, at + b * Vector3(0, 1.0, 0), Vector3(0.08, 2.4, 0.08), b)
