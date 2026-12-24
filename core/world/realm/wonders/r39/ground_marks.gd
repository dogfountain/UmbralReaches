extends RefCounted
## GROUND MARKS (the world pass): what a used road looks like. Two thin meshes per 96 m cell, baked once:
##   ruts     two cart-wheel tracks (ground_rut.gdshader) 0.7 m either side of each way's worn line (RealmLayout.way_curve), broken by a hash so they come
##            and go, following the ground 4 cm over it (alpha-blended, no depth write), kept out of the towns' paved squares and
##            clear of every site whose ground is cut later
##   puddles  irregular glassy pools in the dips beside the ways (the ground lower than its surroundings): mirror-dark
##            albedo, near-zero roughness, so the moon and the fires show in them
## Triangles: each rut segment (1.5 m) is three quads, six triangles: the 6,478 segments of the build log are about 39,000
## triangles, the puddles a few thousand more; 80 m to 110 m visibility ranges with a dither fade (a rut 2 m wide is nothing past
## that), so a view draws a few cells' worth; 2 draws per cell in view. No collision, no lights, nothing runs per frame.
## No class_name: load by path.

const WK := preload("res://core/world/realm/wonders/r39/wonder_kit.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
## The paved squares the ruts stop at: [centre, radius]. Tighter than WK.TOWNS' keep-outs on purpose (a cart's tracks run up to the
## gate, and the keep-outs reach over the approaches and yards). (30 Nov, the assets audit: the fifth row was Weirford at its OLD
## figures (-205, 66), so the spread Weirford's square was rutted and a patch of open road 100 m east of it was not.)
const TOWNS := [[Vector2(6.0, 38.0), 36.0], [Vector2(-469.0, 415.5), 32.0], [Vector2(-233.0, 429.5), 36.0], [Vector2(483.75, 64.75), 42.0],
	[Vector2(WK.WEIRFORD_YARD.x, WK.WEIRFORD_YARD.y), 28.0]]


## The puddles laid this build: [centre, along (unit), half-width, water y] (W29, 30 Nov: the wanderer splashes and rings in them;
## ReactiveWorld asks puddle_at each stride. They are meshes, not the weather's cover water, so the cover's probe never saw them).
static var puddles: Array = []


## The water level of a laid puddle under p (pad m of rim counted in), NAN where there is none.
static func puddle_at(p: Vector2, pad := 0.15) -> float:
	for e: Array in puddles:
		var d := p - (e[0] as Vector2)
		var t: Vector2 = e[1]
		var r := float(e[2]) + pad
		var u := d.dot(t) / (r * 1.5)
		var v := d.dot(Vector2(-t.y, t.x)) / r
		if u * u + v * v <= 1.0:
			return float(e[3])
	return NAN


static func build(root: Node) -> void:
	puddles.clear()
	var w := new()
	w._run(root)


func _run(root: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3030
	var ruts := {}                           # cell -> [PackedVector3Array strips]
	var pools := {}
	var nr := 0
	var np := 0
	for path: Dictionary in RealmLayout.PATHS:
		var width := float(path.get("w", 1.4))
		var line := _every(RealmLayout.way_curve(path.pts), 1.5)
		var last := line.size() - 1
		for j in last:
			var p := line[j]
			var p1 := line[j + 1]
			if _in_town(p) or Land.in_water(p.x, p.y):
				continue
			var t := (p1 - p).normalized()
			var n := _across(line, j)
			var n1 := _across(line, j + 1)
			# no ruts through a gate, over a paved terrace or a raid floor, or across a place's own ground (map audit, 18 Nov:
			# they ran through the March gates and across the Anchoress's flagged terrace), nor where its cut eases back into the land
			var on_site := not WorldLanes.site_at(p, TerrainStamp.FALLOFF).is_empty() or not WorldLanes.site_at(p1, TerrainStamp.FALLOFF).is_empty() \
				or RealmMarch.barrier_dist(p) < 6.0
			var key := Vector2i(floori(p.x / 96.0), floori(p.y / 96.0))
			# ruts: a pair of strips, broken by a hash of the position
			var hv := absi(hash(Vector2i(roundi(p.x * 0.7), roundi(p.y * 0.7)))) % 100
			if hv < 72 and width >= 1.2 and not on_site:
				if not ruts.has(key):
					ruts[key] = []
				for s: float in [-1.0, 1.0]:
					var c0 := p + n * (s * 0.7)
					var c1 := p1 + n1 * (s * 0.7)
					var cm := (c0 + c1) * 0.5
					if (WK.h(c0.x, c0.y) + WK.h(c1.x, c1.y)) * 0.5 - WK.h(cm.x, cm.y) > 0.1:
						continue                      # a dip between its ends: the strip would bridge it like a plank
					(ruts[key] as Array).append([c0, c1, n, n1])
					nr += 1
			# a puddle beside the way where the ground dips
			if hv % 11 == 0 and not on_site:
				var off := n * (rng.randf_range(0.4, 1.6) * (1.0 if hv % 2 == 0 else -1.0))
				var q := p + off
				var hq := WK.h(q.x, q.y)
				var avg := (WK.h(q.x + 2.5, q.y) + WK.h(q.x - 2.5, q.y) + WK.h(q.x, q.y + 2.5) + WK.h(q.x, q.y - 2.5)) * 0.25
				if hq < avg - 0.03 and not Land.in_water(q.x, q.y):
					if not pools.has(key):
						pools[key] = []
					(pools[key] as Array).append([q, t, rng.randf_range(0.5, 1.4)])
					np += 1
	# pressed earth, not paint (map audit, 18 Nov: black stripes at alpha 0.5 read as tar lines painted on every way; a soft brown
	# stripe since, still flat): a track with walls and lips under the light, wet in the rain, buried by snow (24 Dec)
	var rut_mat := ShaderMaterial.new()
	rut_mat.shader = preload("res://core/world/realm/wonders/r39/ground_rut.gdshader")
	var pool_mat := ShaderMaterial.new()          # the same dark glassy pool, and the wading rings on it (W29, ground_puddle.gdshader)
	pool_mat.shader = preload("res://core/world/realm/wonders/r39/ground_puddle.gdshader")
	var host := Node3D.new()
	host.name = "GroundMarks"
	root.add_child(host)
	for key: Vector2i in ruts:
		_mesh(host, "Ruts_%d_%d" % [key.x, key.y], _rut_mesh(ruts[key] as Array), rut_mat, 90.0)
	for key: Vector2i in pools:
		_mesh(host, "Pools_%d_%d" % [key.x, key.y], _pool_mesh(pools[key] as Array, rng), pool_mat, 110.0)
	print("WONDER ground_marks: %d rut segments, %d puddles" % [nr, np])


## The line through `pts`, a point every `step` metres.
func _every(pts: Array[Vector2], step: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	var left := step
	for i in pts.size() - 1:
		var a := pts[i]
		var ln := a.distance_to(pts[i + 1])
		var at := left
		while at <= ln:
			out.append(a.lerp(pts[i + 1], at / ln))
			at += step
		left = at - ln
	return out


## The unit vector across the line at its point j: neighbours share it, so a strip turns a corner whole.
func _across(line: PackedVector2Array, j: int) -> Vector2:
	var t := line[mini(j + 1, line.size() - 1)] - line[maxi(j - 1, 0)]
	return Vector2(-t.y, t.x).normalized()


func _in_town(p: Vector2) -> bool:
	for t: Array in TOWNS:
		if (t[0] as Vector2).distance_to(p) < float(t[1]):
			return true
	return false


func _mesh(host: Node3D, nm: String, m: ArrayMesh, mat: Material, vis: float) -> void:
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis
	mi.visibility_range_end_margin = vis * 0.15
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	host.add_child(mi)


func _rut_mesh(segs: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()           # across (-1..1), metres along; and the way across in the world
	var uv2 := PackedVector2Array()
	for sg: Array in segs:
		var c0: Vector2 = sg[0]
		var c1: Vector2 = sg[1]
		# a hash of the spot sets how deep the wheels pressed here (0.15..0.42): the track comes and goes, never one tone
		var a0 := 0.15 + 0.27 * float(absi(hash(Vector2i(roundi(c0.x * 2.0), roundi(c0.y * 2.0)))) % 100) / 100.0
		var a1 := 0.15 + 0.27 * float(absi(hash(Vector2i(roundi(c1.x * 2.0), roundi(c1.y * 2.0)))) % 100) / 100.0
		var i := v.size()
		# on a crest the ground between the two samples stands over the straight strip: lift the whole segment by that (30 Nov, the
		# assets audit: the strip's middle dipped under convex ground and, drawn without a depth write, blinked along every crest)
		var cm := (c0 + c1) * 0.5
		var bulge := maxf(0.0, WK.h(cm.x, cm.y) - (WK.h(c0.x, c0.y) + WK.h(c1.x, c1.y)) * 0.5)
		# across: soft edge, core, core, soft edge (four rows; the edges at alpha 0)
		for e: Array in [[c0, a0, sg[2], 0.0], [c1, a1, sg[3], c0.distance_to(c1)]]:
			var c: Vector2 = e[0]
			var n: Vector2 = (e[2] as Vector2) * 0.3
			for k: float in [-1.0, -0.5, 0.5, 1.0]:
				var q := c + n * k
				v.append(Vector3(q.x, WK.h(q.x, q.y) + 0.04 + bulge, q.y))
				col.append(Color(1.0, 1.0, 1.0, e[1]))
				uv.append(Vector2(k, float(e[3])))
				uv2.append(e[2])
		for q in 3:
			idx.append_array([i + q, i + q + 1, i + 5 + q, i + q, i + 5 + q, i + 4 + q])
	return _arr(v, idx, col, uv, uv2)


func _pool_mesh(list: Array, rng: RandomNumberGenerator) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var col := PackedColorArray()
	for e: Array in list:
		var c: Vector2 = e[0]
		var t: Vector2 = e[1]
		var r: float = e[2]
		var n := Vector2(-t.y, t.x)
		var ring: Array[Vector2] = []
		var low := INF
		var high := -INF
		for k in 8:
			var a := TAU * float(k) / 8.0
			var rr := r * rng.randf_range(0.7, 1.2)
			var q := c + t * (cos(a) * rr * 1.5) + n * (sin(a) * rr)
			ring.append(q)
			low = minf(low, WK.h(q.x, q.y))
			high = maxf(high, WK.h(q.x, q.y))
		# water lies level: only where the ground under the whole pool is (a flat dark polygon hung over a slope's fall read
		# as a black slab; map audit, 18 Nov), and it thins to nothing at its rim
		if high - low > 0.16:
			continue
		var y := low + 0.04
		puddles.append([c, t, r, y])
		var i := v.size()
		v.append(Vector3(c.x, y, c.y))
		col.append(Color(1.0, 1.0, 1.0, 1.0))
		for q: Vector2 in ring:
			var m := c.lerp(q, 0.6)
			v.append(Vector3(m.x, y, m.y))
			col.append(Color(1.0, 1.0, 1.0, 0.85))
		for q: Vector2 in ring:
			v.append(Vector3(q.x, y, q.y))
			col.append(Color(1.0, 1.0, 1.0, 0.0))
		for k in 8:
			var k1 := (k + 1) % 8
			idx.append_array([i, i + 1 + k, i + 1 + k1])
			idx.append_array([i + 1 + k, i + 9 + k, i + 9 + k1, i + 1 + k, i + 9 + k1, i + 1 + k1])
	return _arr(v, idx, col)


func _arr(v: PackedVector3Array, idx: PackedInt32Array, col := PackedColorArray(), uv := PackedVector2Array(), uv2 := PackedVector2Array()) -> ArrayMesh:
	if v.is_empty():
		return null
	var nrm := PackedVector3Array()
	nrm.resize(v.size())
	nrm.fill(Vector3.UP)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	if not col.is_empty():
		arr[Mesh.ARRAY_COLOR] = col
	if not uv.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
