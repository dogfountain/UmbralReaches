extends RefCounted
## Secondary and tertiary forms for the landmarks (the deeper-models pass): what a big set piece has besides its
## mass. Every helper takes the WK instance `k` (wonder_kit.gd) and adds to its kit, so it costs triangles at build time and
## nothing at runtime: rubble heaps, sagging ropes and chains (a catenary in short prisms), hung linen banners, hanging
## root-and-ivy strands and carved bands are kit boxes and prisms; barrels, crates, a camp's fire ring and bedroll are the
## modelled props (art/models/props, WK.prop: one MultiMesh per part); cracks are dark streaks laid on a face. Non-solid unless
## said (clutter never blocks a stair). Deterministic from the kit's rng. No class_name: preload by path.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const FIRE_RINGS := ["wayside_fire_ring_a", "wayside_fire_ring_b", "wayside_fire_ring_c"]


static func rubble(k, c: Vector3, r: float, n: int, key := "stone_big") -> void:
	for pc: Array in rubble_pieces(k.rng, c, r, n):
		k.kit.box(key, pc[0], pc[1], pc[2], false, pc[3])


## A heap's pieces as [position, size, basis, shade]: scattered over radius r about c, big stones near the middle, each set on the lowest
## ground under its footprint (never over it: the heap's centre was the tower's footing, so on a slope the downhill stones hung 1-3 m in
## the air, map audit 18 Nov; underground, in the halls, they stay put). Drawn as kit boxes (rubble) or as modelled stones (wardens_line.gd).
static func rubble_pieces(rng: RandomNumberGenerator, c: Vector3, r: float, n: int) -> Array:
	var out: Array = []
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var sz := Vector3(rng.randf_range(0.35, 1.5), rng.randf_range(0.25, 0.9), rng.randf_range(0.35, 1.3)) * (1.0 - 0.5 * d / maxf(r, 0.1))
		var p := c + Vector3(cos(a) * d, sz.y * 0.35, sin(a) * d)
		# (grounding check, 22 Nov: the middle's height left a stone's downhill corner 0.1-1 m over the slope: the lowest ground under
		# the piece's footprint is the one it sits in)
		var reach := maxf(sz.x, sz.z) * 0.62
		var low := Land.height_at(p.x, p.z)
		for q: Vector2 in [Vector2(reach, 0.0), Vector2(-reach, 0.0), Vector2(0.0, reach), Vector2(0.0, -reach), Vector2(reach, reach) * 0.7, Vector2(-reach, -reach) * 0.7, Vector2(reach, -reach) * 0.7, Vector2(-reach, reach) * 0.7]:
			low = minf(low, Land.height_at(p.x + q.x, p.z + q.y))
		p.y = minf(p.y, low + sz.y * 0.3)
		out.append([p, sz, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35)) * Basis(Vector3.FORWARD, rng.randf_range(-0.3, 0.3)), rng.randf_range(0.7, 1.0)])
	return out


## A hanging line a -> b sagging `sag` in the middle, in `segs` prisms.
static func rope(k, a: Vector3, b: Vector3, sag := 0.6, thick := 0.05, key := "wood_big", segs := 6) -> void:
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var u := 2.0 * t - 1.0
		var cur := a.lerp(b, t) + Vector3.DOWN * (sag * (1.0 - u * u))
		k.beam(key, prev, cur, thick, thick, false, 0.7)
		prev = cur


static func chain(k, a: Vector3, b: Vector3, sag := 0.5, link := 0.16, segs := 8) -> void:
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var u := 2.0 * t - 1.0
		var cur := a.lerp(b, t) + Vector3.DOWN * (sag * (1.0 - u * u))
		var mid := (prev + cur) * 0.5
		var bs := WK.frame(cur - prev)
		k.kit.box("iron", mid, Vector3(link, link * 0.8, prev.distance_to(cur) * 0.9), bs, false, 0.6)
		k.kit.box("iron", mid, Vector3(link * 0.8, link, prev.distance_to(cur) * 0.5), bs, false, 0.55)
		prev = cur


## A linen banner hung from `top` (its upper-left corner) along `along`, `w` wide and `h` long, with a pole and a torn hem.
static func banner(k, top: Vector3, along: Vector3, w: float, h: float, out: Vector3, key := "chalk") -> void:
	var al := along.normalized() * w
	var dn := Vector3.DOWN * h
	k.beam("wood_big", top - al * 0.05, top + al * 1.05, 0.08, 0.08, false, 0.7)
	k.kit.quad(key, top, top + al, top + al + dn * 0.92, top + dn, out, false, 0.62)
	k.kit.quad(key, top, top + al, top + al + dn * 0.92, top + dn, -out, false, 0.5)
	# (flicker scan: the band and the hem lay in the cloth's own plane and z-fought it: each stands a few mm off the face, toward the viewer)
	var on := out.normalized() * 0.008
	var hn := out.normalized() * 0.016
	k.kit.quad("iron", top + dn * 0.2 + on, top + al + dn * 0.2 + on, top + al + dn * 0.26 + on, top + dn * 0.26 + on, out, false, 0.6)      # a dark band
	k.kit.quad("wood_big", top + dn * 0.92 + hn, top + al + dn * 0.92 + hn, top + al * 0.8 + dn * 1.02 + hn, top + al * 0.15 + dn * 0.99 + hn, out, false, 0.5)   # the torn hem


## Hanging root and ivy strands under an edge: `n` strands of `len` metres spread along `a`..`b`.
static func strands(k, a: Vector3, b: Vector3, n: int, len: float, key := "bark") -> void:
	var rng: RandomNumberGenerator = k.rng
	for i in n:
		var p := a.lerp(b, (float(i) + rng.randf()) / float(n))
		var l := len * rng.randf_range(0.4, 1.0)
		var sw := Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2))
		k.tube(key, p, p + Vector3.DOWN * l + sw, 0.06, 0.02, 4, false, rng.randf_range(0.55, 0.9))
		if rng.randf() < 0.6:
			var lp := p + Vector3.DOWN * (l * rng.randf_range(0.3, 0.9))
			k.kit.box(key, lp, Vector3(0.28, 0.06, 0.2), Basis(Vector3.UP, rng.randf() * TAU), false, 0.9)


## A barrel h high and a crate s wide: the modelled props (art/models/props), not boxes (a box and a band read as a black
## block at night). Drawn by the kit as MultiMeshes (wonder_kit.gd prop()).
static func barrel(k, c: Vector3, yaw := 0.0, h := 1.0) -> void:
	k.prop("barrel", c, yaw, h, true)


static func crate(k, c: Vector3, yaw := 0.0, s := 0.9) -> void:
	k.prop("crate", c, yaw, s)


## A looters' camp: a ring of stones with a small fire, a lean of two crates and barrels, a bedroll. The ring and the bedroll are the
## modelled props (props/wayside_fire_ring_*.glb, props/camp_bedroll.glb; 30 Nov, the assets audit: they were seven kit boxes and a
## plank box beside models that existed). `ring` false leaves the ring out (a place that has its own: a hermit's modelled ring).
static func camp(k, c: Vector3, yaw := 0.0, fire := true, ring := true) -> void:
	var b := Basis(Vector3.UP, yaw)
	if ring:
		k.prop(FIRE_RINGS[k.rng.randi() % FIRE_RINGS.size()], c, yaw + k.rng.randf() * TAU, 1.6)
	if fire:
		k.fire(c + Vector3.UP * 0.15, 0.55, 1.4)
	crate(k, c + b * Vector3(2.0, 0.0, 0.4), yaw + 0.3)
	crate(k, c + b * Vector3(2.0, 0.9, 0.4), yaw + 0.9, 0.7)
	barrel(k, c + b * Vector3(2.9, 0.0, -0.6), yaw)
	barrel(k, c + b * Vector3(-2.4, 0.0, 0.9), yaw, 0.9)
	k.prop("camp_bedroll", c + b * Vector3(-1.4, 0.0, -1.3), yaw + 0.4 + PI * 0.5, 1.9)


## A carved band round a shaft or along a wall: `n` raised blocks in a row along a->b at a height, alternating depth.
static func carved_band(k, a: Vector3, b: Vector3, n: int, size: Vector3, key := "ruin_big") -> void:
	var d := b - a
	var bs := WK.frame(d)
	for i in n:
		var p := a + d * ((float(i) + 0.5) / float(n))
		var off := 0.0 if i % 2 == 0 else size.y * 0.5
		k.kit.box(key, p + Vector3.UP * off, size, bs, false, 0.78 if i % 2 == 0 else 0.92)


## A crack across a face whose outward normal is `n`: a dark streak in a zig-zag from `a` to `b`, laid ON the face (`a` and `b` on
## its surface), 1 cm proud, jittered within the face's plane only. (30 Nov, the assets audit: it was a chain of boxes centred on the
## face with a world-axis jitter of up to half a metre, so the cracks stood off the bark as raised dark sticks.)
static func crack(k, a: Vector3, b: Vector3, width := 0.12, n := Vector3.ZERO) -> void:
	var rng: RandomNumberGenerator = k.rng
	var nn := n.normalized() if n != Vector3.ZERO else (b - a).cross(Vector3.UP).normalized()
	var pts: Array = [a]
	var nrms: Array = [nn]
	for i in range(1, 6):
		var t := float(i) / 5.0
		var j := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.5, 0.5)) * (1.0 - t * 0.5)
		j -= nn * j.dot(nn)                                   # in the face's plane
		pts.append(a.lerp(b, t) + (j if i < 5 else Vector3.ZERO))
		nrms.append(nn)
	streak(k, pts, nrms, width)


## A dark streak along `pts` (points on a surface, `nrms` its outward normal at each), `width` wide, tapering at its ends, 1 cm proud.
static func streak(k, pts: Array, nrms: Array, width := 0.12) -> void:
	for i in range(1, pts.size()):
		var p0: Vector3 = pts[i - 1]
		var p1: Vector3 = pts[i]
		var n0: Vector3 = nrms[i - 1]
		var n1: Vector3 = nrms[i]
		var w0 := width * (0.25 if i == 1 else 0.6)
		var w1 := width * (0.25 if i == pts.size() - 1 else 0.6)
		var s0 := (p1 - p0).cross(n0).normalized()
		var s1 := (p1 - p0).cross(n1).normalized()
		k.kit.quad("dark", p0 - s0 * w0 + n0 * 0.01, p0 + s0 * w0 + n0 * 0.01, p1 + s1 * w1 + n1 * 0.01, p1 - s1 * w1 + n1 * 0.01, (n0 + n1).normalized(), false, 0.4)
