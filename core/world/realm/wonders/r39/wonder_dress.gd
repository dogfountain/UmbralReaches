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


static func rubble(k, c: Vector3, r: float, n: int, key := "stone_big", solid := false) -> void:
	for pc: Array in rubble_pieces(k.rng, c, r, n):
		k.kit.box(key, pc[0], pc[1], pc[2], solid, pc[3])


## A heap of `n` bones and skulls on the level floor at `at`, `r` across: laid in courses, two thirds on the floor and the rest on those, so
## every piece lies on something (scattered at random heights they hung in the air).
static func bone_heap(k, at: Vector3, r: float, n: int) -> void:
	var rng: RandomNumberGenerator = k.rng
	for i in n:
		var f := float(i) / float(n)
		var course := 0 if f < 0.62 else (1 if f < 0.88 else 2)
		var a := rng.randf() * TAU
		var d: float = sqrt(rng.randf()) * r * float([1.0, 0.55, 0.22][course])
		var p := at + Vector3(cos(a) * d, 0.12 * float(course), sin(a) * d)
		if i % 3 == 0 or course == 2:
			k.kit.skull(p + Vector3.UP * 0.05, rng.randf() * TAU, rng.randf_range(0.9, 1.15), rng.randi() % 2, rng.randf_range(-0.5, 0.5))
		else:
			k.kit.bone(p + Vector3.UP * 0.035, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)), rng.randi() % 3, false)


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
		# (1 Dec, the tour: the Sleeper's heap by the Burners' Ruin hung 1-4 m over that place's pad) the wonders build before the
		# stamp: a site that will cut the ground lower here or in its falloff ring (its cut_y) is the ground the piece sits on (in the
		# ring it is the lower bound: the piece sinks a little into the eased slope, it never hangs)
		var st := WorldLanes.site_at(Vector2(p.x, p.z), TerrainStamp.FALLOFF)
		if not st.is_empty() and not st.has("seg"):
			low = minf(low, float(st.cut_y))
		# (24 Dec: two stones of the henge gate's heap hung 0.8 and 1.6 m over the bank the henge's stair cuts) and so does a flight's cut
		low = WorldLanes.ground_by_flights(Vector2(p.x, p.z), low)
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
		# a laid rope (props/rope_seg.glb: one lay, 3.5 diameters a turn, 1 x 1 x 3.5), laid end to end along this segment in whole
		# turns (at most four a segment), each stretched to fit, so the strands run on at every join (1 Dec: one unit stretched over the
		# segment read as a screw thread)
		var ln := prev.distance_to(cur)
		var n := clampi(roundi(ln / (3.5 * thick)), 1, 4)      # (a cord's lay runs long past 4: 690 triangles a unit)
		var bs := WK.frame(cur - prev).scaled_local(Vector3(thick, thick, ln / (3.5 * float(n))))
		for j in n:
			k.prop_xf("rope_seg", Transform3D(bs, prev.lerp(cur, float(j) / float(n))), false)
		prev = cur


## A hanging chain a -> b sagging `sag` in the middle: as many links as its length holds, each at its own proportions (eight pairs
## stretched over any span read as a string of iron rods).
static func chain(k, a: Vector3, b: Vector3, sag := 0.5, link := 0.16) -> void:
	var s := link * 1.25                                  # the model (props/chain_link.glb) is 1.11 x 0.76 at scale 1
	var long := a.distance_to(b) + 2.7 * sag * sag / maxf(a.distance_to(b), 0.5)
	var n := clampi(roundi(long / (s * 1.113 * 0.75)), 3, 90)
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var u := 2.0 * t - 1.0
		var cur := a.lerp(b, t) + Vector3.DOWN * (sag * (1.0 - u * u))
		var bs := WK.frame(cur - prev)
		if i % 2 == 0:
			bs = bs * Basis(Vector3.BACK, PI * 0.5)       # each turned a quarter to the last
		k.prop_xf("chain_link", Transform3D(bs.scaled_local(Vector3(s, s, prev.distance_to(cur) / (1.113 * 0.75))), (prev + cur) * 0.5), false)
		prev = cur


## A linen banner hung from `top` (its upper-left corner) along `along`, `w` wide and `h` long, with a pole and a torn hem.
static func banner(k, top: Vector3, along: Vector3, w: float, h: float, out: Vector3, _key := "chalk") -> void:
	var al := along.normalized() * w
	k.beam("wood_big", top - al * 0.05, top + al * 1.05, 0.08, 0.08, false, 0.7)
	# the cloth is modelled (props/banner_cloth.glb, 1 Dec: it was two flat quads, a band and a hem strip): folds, a woven band, a torn
	# hem, a back face; the unit banner drawn to w x h (`key` was its kit colour: the model is linen)
	k.prop_xf("banner_cloth", Transform3D(Basis(al, Vector3.UP * h, out.normalized()), top + Vector3.DOWN * 0.04), false)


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
			k.prop_xf("root_knot", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), lp), false)          # (modelled; it was a flat box)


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
	var low: Transform3D = k.prop("crate", c + b * Vector3(2.0, 0.0, 0.4), yaw + 0.3, 0.9)
	var up := c + b * Vector3(2.0, 0.9, 0.4)
	up.y = (low * Vector3(0.0, 0.675, 0.0)).y              # on the lower one's lid (props/crate.glb is 0.675 high), wherever the ground set it
	crate(k, up, yaw + 0.9, 0.7)
	barrel(k, c + b * Vector3(2.9, 0.0, -0.6), yaw)
	barrel(k, c + b * Vector3(-2.4, 0.0, 0.9), yaw, 0.9)
	k.prop("camp_bedroll", c + b * Vector3(-1.4, 0.0, -1.3), yaw + 0.4 + PI * 0.5, 1.9)


## A carved band round a shaft or along a wall: `n` raised blocks in a row along a->b at a height, alternating depth.
static func carved_band(k, a: Vector3, b: Vector3, n: int, size: Vector3, _key := "ruin_big") -> void:
	var d := b - a
	var bs := WK.frame(d)
	for i in n:
		var p := a + d * ((float(i) + 0.5) / float(n))
		var off := 0.0 if i % 2 == 0 else size.y * 0.5
		k.prop_xf("carved_block", Transform3D(bs.scaled_local(size), p + Vector3.UP * off), false)      # a block with its roundel (modelled; `key` was its kit stone)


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
static func streak(k, pts: Array, nrms: Array, width := 0.12, key := "dark", shade := 0.4) -> void:
	for i in range(1, pts.size()):
		var p0: Vector3 = pts[i - 1]
		var p1: Vector3 = pts[i]
		var n0: Vector3 = nrms[i - 1]
		var n1: Vector3 = nrms[i]
		var w0 := width * (0.25 if i == 1 else 0.6)
		var w1 := width * (0.25 if i == pts.size() - 1 else 0.6)
		var s0 := (p1 - p0).cross(n0).normalized()
		var s1 := (p1 - p0).cross(n1).normalized()
		k.kit.quad(key, p0 - s0 * w0 + n0 * 0.01, p0 + s0 * w0 + n0 * 0.01, p1 + s1 * w1 + n1 * 0.01, p1 - s1 * w1 + n1 * 0.01, (n0 + n1).normalized(), false, shade)
