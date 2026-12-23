extends RefCounted
## Regular-grid mesh helpers for RealmLand's terrain and horizon ring (no state). Load by path (no class_name):
##   const GridMesh := preload("res://core/world/realm/grid_mesh.gd")


## The normal at grid vertex (i, j) of heights `hs` (nx x nz, `step` apart), from its neighbours: the slope over one cell each side
## blended with the slope over two (25 Nov, terrain surfaces: with the one-cell slope alone a ridge's neighbours leaned hard apart and
## the lighting broke along the triangles, so the downs' hills read as flat planes with creases under the moon). Heights and
## collision are not touched; only the shading normal is smoother.
static func normal(hs: PackedFloat32Array, nx: int, nz: int, step: float, i: int, j: int) -> Vector3:
	var g1 := _slope(hs, nx, nz, step, i, j, 1)
	var g2 := _slope(hs, nx, nz, step, i, j, 2)
	var g := g1 * 0.45 + g2 * 0.55
	return Vector3(-g.x, 1.0, -g.y).normalized()


## dh/dx, dh/dz at (i, j) by central differences `r` cells each side (clamped at the grid's edge).
static func _slope(hs: PackedFloat32Array, nx: int, nz: int, step: float, i: int, j: int, r: int) -> Vector2:
	var il := maxi(i - r, 0)
	var ir := mini(i + r, nx - 1)
	var jd := maxi(j - r, 0)
	var ju := mini(j + r, nz - 1)
	var sx := step * float(maxi(ir - il, 1))
	var sz := step * float(maxi(ju - jd, 1))
	return Vector2((hs[j * nx + ir] - hs[j * nx + il]) / sx, (hs[ju * nx + i] - hs[jd * nx + i]) / sz)


## Two clockwise-from-above triangles per accepted cell (Godot's front face), same diagonal everywhere:
## [a, b, c, b, d, c] with a = (i, j), b = (i + 1, j), c = (i, j + 1), d = (i + 1, j + 1).
static func indices(nx: int, nz: int, accept: Callable) -> PackedInt32Array:
	# (30 Nov: sized once and trimmed: was a new six-int array and an append per cell: 568 x 426 cells for the terrain, 348 x 276 for the horizon ring)
	var idx := PackedInt32Array()
	idx.resize(maxi(nx - 1, 0) * maxi(nz - 1, 0) * 6)
	var o := 0
	for j in nz - 1:
		for i in nx - 1:
			if not accept.call(i, j):
				continue
			var a := j * nx + i
			idx[o] = a
			idx[o + 1] = a + 1
			idx[o + 2] = a + nx
			idx[o + 3] = a + 1
			idx[o + 4] = a + nx + 1
			idx[o + 5] = a + nx
			o += 6
	idx.resize(o)
	return idx


## Surface arrays for an ArrayMesh with positions, normals, a colour and two UV sets.
static func arrays(verts: PackedVector3Array, nrms: PackedVector3Array, cols: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array, idx: PackedInt32Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = nrms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = idx
	return a


static func mesh(a: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## The triangles' corners in index order (a ConcavePolygonShape3D's faces).
static func faces(v: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var f := PackedVector3Array()
	f.resize(idx.size())
	for k in idx.size():
		f[k] = v[idx[k]]
	return f


## The height at grid coordinates (fx, fz) of `hs` (nx x nz) on the triangles drawn (indices()'s diagonal), clamped to the grid.
static func tri_height(hs: PackedFloat32Array, nx: int, nz: int, fx: float, fz: float) -> float:
	fx = clampf(fx, 0.0, nx - 1.001)
	fz = clampf(fz, 0.0, nz - 1.001)
	var i := floori(fx)
	var u := fx - i
	var v := fz - floorf(fz)
	var a := floori(fz) * nx + i
	var hb := hs[a + 1]
	var hc := hs[a + nx]
	if u + v <= 1.0:
		return hs[a] + u * (hb - hs[a]) + v * (hc - hs[a])
	var hd := hs[a + nx + 1]
	return hd + (1.0 - u) * (hc - hd) + (1.0 - v) * (hb - hd)


## No vertex stands alone more than `step` over the highest or under the lowest of its four neighbours: a feature narrower than the
## grid shows as a single pyramid or a black pit.
static func no_lone_steps(hs: PackedFloat32Array, nx: int, nz: int, step: float) -> PackedFloat32Array:
	var out := hs.duplicate()
	for j in range(1, nz - 1):
		for k in range(j * nx + 1, j * nx + nx - 1):
			var a := hs[k - 1]
			var b := hs[k + 1]
			var c := hs[k - nx]
			var d := hs[k + nx]
			out[k] = clampf(hs[k], minf(minf(a, b), minf(c, d)) - step, maxf(maxf(a, b), maxf(c, d)) + step)
	return out


## Wet cells (1 in `wet`; heights `hs`, levels `lvl` per cell) whose whole water is nowhere `least` deep go dry (0).
static func drop_skins(wet: PackedByteArray, hs: PackedFloat32Array, lvl: PackedFloat32Array, nx: int, nz: int, least: float) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(wet.size())
	for k0 in wet.size():
		if wet[k0] != 1 or seen[k0] == 1:
			continue
		var body: Array[int] = [k0]
		seen[k0] = 1
		var deep := 0.0
		var at := 0
		while at < body.size():
			var k := body[at]
			at += 1
			deep = maxf(deep, lvl[k] - minf(minf(hs[k], hs[k + 1]), minf(hs[k + nx], hs[k + nx + 1])))
			for n: int in [k - 1, k + 1, k - nx, k + nx]:         # (the last row and column hold no cell, so none wraps round)
				if n >= 0 and n < wet.size() and wet[n] == 1 and seen[n] == 0:
					seen[n] = 1
					body.append(n)
		if deep < least:
			for k in body:
				wet[k] = 0
	return wet
