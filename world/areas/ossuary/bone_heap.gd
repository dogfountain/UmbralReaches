extends RefCounted
## A heap of the uncounted: a low mound of bone-earth with skulls, long bones and ribs lying on it and on each other. Each piece comes
## down on what is under it (a net of heights, 8 cm a cell), so none hangs in the air: the Ossuary's heaps were pieces at random heights
## inside a dome, a third of them on nothing (the floating list, 24 Dec), and the King's Undercroft had forty skulls hanging in its chapel.
## Its dice are its own (seeded by where it lies): what is laid after it stands where it stood. Load by path (no class_name).

const CELL := 0.08
const EARTH := 0.7              ## the mound's height is this share of the heap's: the bones on it make up the rest
const ROLLS := 5                ## the places a piece tries: it comes to rest where it lies nearest the mound, so the earth is covered first


## `h`: how high the heap stands in the middle; `n` pieces, `share` of them skulls. `ground`: (x, z) -> the ground's height (none: level
## at c.y).
static func lay(k: OssKit, c: Vector3, r: float, h: float, n: int, share: float, ground := Callable(), earth := "ruin") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i((c * 20.0).round()))
	# the ground under it: a net of 5 x 5, read between
	var reach := r + 0.3
	var net := PackedFloat32Array()
	for j in 5:
		for i in 5:
			net.append(float(ground.call(c.x + (float(i) * 0.5 - 1.0) * reach, c.z + (float(j) * 0.5 - 1.0) * reach)) - c.y if ground.is_valid() else 0.0)
	var side := ceili(reach / CELL)
	var w := side * 2 + 1
	var top := PackedFloat32Array()
	top.resize(w * w)
	for j in w:
		for i in w:
			var x := float(i - side) * CELL
			var z := float(j - side) * CELL
			top[j * w + i] = _net(net, x / reach, z / reach) + _dome(Vector2(x, z).length() / r) * h * EARTH
	if h > 0.08:
		_mound(k, earth, c, r, h * EARTH, net, reach)
	for i in n:
		var at := Vector2.ZERO
		var least := INF
		for roll in ROLLS:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			var q := Vector2(cos(a), sin(a)) * d
			var over := _high(top, side, w, q, 0.09) - _net(net, q.x / reach, q.y / reach) - _dome(d / r) * h * EARTH
			if over < least:
				least = over
				at = q
		var yaw := rng.randf() * TAU
		if rng.randf() < share:
			var s := rng.randf_range(0.9, 1.1)
			var jaw := rng.randi() % 2
			var y := _high(top, side, w, at, 0.05 * s) + (0.05 if jaw == 0 else 0.0) * s
			k.skull(c + Vector3(at.x, y, at.y), yaw, s, jaw, rng.randf_range(-0.4, 0.4))
			_raise(top, side, w, at, 0.085 * s, y + 0.13 * s)
			continue
		var kind := 0 if rng.randf() < 0.55 else (1 if rng.randf() < 0.6 else 2)
		var half := 0.17 if kind == 0 else 0.08
		var way := Vector2(sin(yaw), cos(yaw))                 # the bone's own z
		var lo := _high(top, side, w, at - way * half, 0.03)
		var hi := _high(top, side, w, at + way * half, 0.03)
		var tilt := clampf(atan2(hi - lo, half * 2.0), -0.7, 0.7)
		var mid := maxf((lo + hi) * 0.5, _high(top, side, w, at, 0.03)) + (0.025 if kind == 0 else 0.012)
		k.bone(c + Vector3(at.x, mid, at.y), Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -tilt), kind, false)
		for t: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			_raise(top, side, w, at + way * half * t, 0.035, mid + tan(tilt) * half * t + 0.025)


static func _dome(u: float) -> float:
	return maxf(1.0 - u * u, 0.0)


## The ground's net between its knots; u, v -1..1.
static func _net(net: PackedFloat32Array, u: float, v: float) -> float:
	var x := clampf((u + 1.0) * 2.0, 0.0, 3.999)
	var y := clampf((v + 1.0) * 2.0, 0.0, 3.999)
	var i := int(x)
	var j := int(y)
	return lerpf(lerpf(net[j * 5 + i], net[j * 5 + i + 1], x - i), lerpf(net[j * 5 + 5 + i], net[j * 5 + 6 + i], x - i), y - j)


## The highest thing within `rad` of `p`.
static func _high(top: PackedFloat32Array, side: int, w: int, p: Vector2, rad: float) -> float:
	var out := -INF
	var ci := roundi(p.x / CELL) + side
	var cj := roundi(p.y / CELL) + side
	var n := ceili(rad / CELL)
	for j in range(maxi(cj - n, 0), mini(cj + n, w - 1) + 1):
		for i in range(maxi(ci - n, 0), mini(ci + n, w - 1) + 1):
			if (i - ci) * (i - ci) + (j - cj) * (j - cj) <= n * n:
				out = maxf(out, top[j * w + i])
	return out


static func _raise(top: PackedFloat32Array, side: int, w: int, p: Vector2, rad: float, y: float) -> void:
	var ci := roundi(p.x / CELL) + side
	var cj := roundi(p.y / CELL) + side
	var n := roundi(rad / CELL)
	for j in range(maxi(cj - n, 0), mini(cj + n, w - 1) + 1):
		for i in range(maxi(ci - n, 0), mini(ci + n, w - 1) + 1):
			if (i - ci) * (i - ci) + (j - cj) * (j - cj) <= n * n:
				top[j * w + i] = maxf(top[j * w + i], y)


static func _mound(k: OssKit, earth: String, c: Vector3, r: float, h: float, net: PackedFloat32Array, reach: float) -> void:
	const SEG := 12
	const RINGS := [0.0, 0.35, 0.65, 0.88, 1.08]
	var at := func(q: int, i: int) -> Vector3:
		var u: float = RINGS[q]
		u *= 1.0 + (0.09 * sin(float(i % SEG) * 2.4 + c.x) if q > 0 else 0.0)       # no two heaps the same round
		var a := TAU * float(i % SEG) / float(SEG)
		var x := cos(a) * u * r
		var z := sin(a) * u * r
		return c + Vector3(x, _net(net, x / reach, z / reach) + _dome(u) * h - (0.05 if q == RINGS.size() - 1 else 0.0), z)
	for q in RINGS.size() - 1:
		for i in SEG:
			var a: Vector3 = at.call(q, i)
			var b: Vector3 = at.call(q + 1, i)
			var d: Vector3 = at.call(q + 1, i + 1)
			var e: Vector3 = at.call(q, i + 1)
			var out := (b - d).cross(d - (a + e) * 0.5)
			k.quad(earth, a, b, d, e, out if out.y > 0.0 else -out, false, 0.55)
