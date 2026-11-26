extends RefCounted
## The robe's garment, measured (core/anim/robe_sim.gd's static half): the coat at rest gives the cloth its grid (particles on its
## median surface, its hem round him, the front opening's edges, which front each vertex belongs to), its colliders' staff line,
## and the embedded coat meshes the shader draws on the grid; and the B-spline maths the shader and its CPU twin share.
## Everything here is built once per mesh resource (static caches) and allocates only then.
## No class_name (project rule): const RobeGrid := preload("res://core/anim/robe_grid.gd")

const COLS := 24                         ## particles round him
const FREE_ROWS := 10                    ## free rows from below the waist to the hem
const ROWS := FREE_ROWS + 2              ## + the ghost row above the waist and the waist row (both pinned to the hips)
const BAND := 0.8                        ## the waist blend, in rows above the waist: skinned above, the grid below
const SEWN := true                       ## round 11 (Luke: "The cloth doesn't work anymore, look at the front legs"): the skirt is one
                                         ## closed cloth in the simulation, its columns evenly round him and the wrapped fronts riding
                                         ## them by angle, each layer at its own depth (the outer front cannot pass under the inner).
                                         ## Simulated as two free panels the fronts slid apart over a stride, swapped layers on a thigh
                                         ## and tore where the coat's mesh still joins them (below the belt it is one piece down to
                                         ## 0.33 m, its hem trims too): the shredded front. A stride lifts the closed front's hem.
const SEED_ANG := 0.6                    ## rad: the fronts' labels are seeded this far round from the centre and further
const GAP_TOP := 0.72                    ## m: the clasp holds the fronts firmly above this, loosely below (the overlap parts there)
const OPEN_TOP := 0.88                   ## m: the coat's fronts are separate cloth below this (the mesh is open down its front; the
                                         ## round-8 cut only parts the edges below ~0.62, but a sprinting knee rises to 0.75 and a
                                         ## seam sewn above it tore: the fronts part round the knee instead)
const RADIUS_PCT := 0.9                  ## a particle's rest radius: this share of the coat's vertices round it lie nearer him. Round
                                         ## 13: the median put the grid between the coat's layers (the lining 0.6-2 cm in, the modesty
                                         ## panel deeper), nearer the legs than the cloth that is seen; the full-detail coat then
                                         ## showed a leg through its front more often (review front peek 1.58%; at 0.9: 1.13%)

static var _embed_cache := {}            ## mesh resource id -> the embedded ArrayMesh (built once per process)
static var _grid_cache := {}             ## coat mesh resource id -> the grid (rest particles, hem, split ...)


## The garment's grid, measured on the coat at rest (cached per mesh): rest particles (skeleton space), the hem height round him,
## the split's top and the panels' edges, the waist height. Empty when the coat has no skirt below the hips.
static func _grid(skel: Skeleton3D, mi: MeshInstance3D) -> Dictionary:
	var key := mi.mesh.get_instance_id()
	if _grid_cache.has(key):
		return _grid_cache[key]
	var pts := _rest_points(skel, mi)
	var v: PackedVector3Array = pts[0]
	var hr: Vector3 = skel.get_bone_global_rest(skel.find_bone("Hips")).origin
	var top := hr.y - 0.02
	var r0 := skel.find_bone("Cloth_robe_0_0")
	if r0 >= 0:
		top = minf(top, skel.get_bone_global_rest(r0).origin.y - 0.005)
	var cx := hr.x
	var cz := hr.z
	var n := v.size()
	var ang := PackedFloat32Array()
	var rad := PackedFloat32Array()
	ang.resize(n)
	rad.resize(n)
	for i in n:
		ang[i] = atan2(v[i].x - cx, v[i].z - cz)
		rad[i] = Vector2(v[i].x - cx, v[i].z - cz).length()
	# the hem round him (72 bins of 5 degrees: the lowest cloth), the split's gap bridged, smoothed
	const HB := 72
	var hem := PackedFloat32Array()
	hem.resize(HB)
	hem.fill(INF)
	for i in n:
		if v[i].y < top:
			var b := int(floor((ang[i] + PI) / TAU * HB)) % HB
			hem[b] = minf(hem[b], v[i].y)
	for pass_i in HB:
		var done := true
		for b in HB:
			if hem[b] == INF:
				var a := hem[(b + HB - 1) % HB]
				var c := hem[(b + 1) % HB]
				if a != INF or c != INF:
					hem[b] = a if c == INF else (c if a == INF else (a + c) * 0.5)
				else:
					done = false
		if done:
			break
	var hs := PackedFloat32Array()
	hs.resize(HB)
	for b in HB:
		hs[b] = (hem[(b + HB - 1) % HB] + 2.0 * hem[b] + hem[(b + 1) % HB]) * 0.25
	# the fronts (round 10: the coat is cut open below the belt and they wrap over each other, the left outside): each vertex's
	# front by a race over the garment from both flanks (_side_labels), then each front's edge per 2 cm of height: the left's least
	# angle, the right's most. They cross the centre where the fronts overlap; above the opening the columns sit evenly round.
	const EB := 64
	var split := -1.0 if SEWN else minf(OPEN_TOP, top - 0.03)     # the fronts free of each other below this (see OPEN_TOP, SEWN)
	var label := _side_labels(v, mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX], ang, split)
	var e_l := PackedFloat32Array()
	var e_r := PackedFloat32Array()
	e_l.resize(EB)
	e_r.resize(EB)
	e_l.fill(INF)
	e_r.fill(-INF)
	for i in n:
		if label[i] == 0 or v[i].y >= split:
			continue
		var b := clampi(int(v[i].y / 0.02), 0, EB - 1)
		if label[i] == 1:
			e_l[b] = minf(e_l[b], ang[i])
		else:
			e_r[b] = maxf(e_r[b], ang[i])
	var half := PI / COLS
	var gl := PackedFloat32Array()        # per 2 cm: the first column's angle (the left front's edge) and the last's (the right's)
	var gr := PackedFloat32Array()
	gl.resize(EB)
	gr.resize(EB)
	for b in EB:
		gl[b] = half
		gr[b] = -half
		if (b + 0.5) * 0.02 < split and e_l[b] != INF and e_r[b] != -INF:
			var f := smoothstep(split, split - 0.06, (b + 0.5) * 0.02)       # (eased in under the belt: no step in the columns)
			gl[b] = lerpf(half, e_l[b], f)
			gr[b] = lerpf(-half, e_r[b], f)
	for b in range(EB - 2, -1, -1):        # (a band with no front found keeps the one above: the hem's curve)
		if (b + 0.5) * 0.02 < split and (e_l[b] == INF or e_r[b] == -INF):
			gl[b] = gl[b + 1]
			gr[b] = gr[b + 1]
	var gap_top := GAP_TOP
	var gl2 := gl.duplicate()
	var gr2 := gr.duplicate()
	for b in range(1, EB - 1):
		gl2[b] = (gl[b - 1] + gl[b] * 2.0 + gl[b + 1]) * 0.25
		gr2[b] = (gr[b - 1] + gr[b] * 2.0 + gr[b + 1]) * 0.25
	var g := {"top": top, "cx": cx, "cz": cz, "hem": hs, "split": split, "gl": gl2, "gr": gr2}
	# the vertices binned by angle (5 degrees) and height (2.5 cm) for the radius queries below
	var bins := {}
	for i in n:
		var bk := (int(floor((ang[i] + PI) / TAU * 72.0)) % 72) * 1000 + clampi(int(floor(v[i].y / 0.025)), 0, 999)
		if not bins.has(bk):
			bins[bk] = []                  # (plain Arrays: a packed array held in a Dictionary is appended as a copy)
		(bins[bk] as Array).append(i)
	# the particles: column k at the left edge + k steps round the back to the right edge, row r at its share down to the hem
	var rest := PackedVector3Array()
	rest.resize(COLS * ROWS)
	var closed := ROWS
	for r in ROWS:
		for k in COLS:
			var y := top
			var th := 0.0
			for it in 4:
				var lr := _edges(g, y)
				th = lr.x + k * (TAU + lr.y - lr.x) / (COLS - 1)
				y = top - (float(r - 1) / FREE_ROWS) * (top - _hem_at(g, th))
			var lr2 := _edges(g, y)
			var dth := (TAU + lr2.y - lr2.x) / (COLS - 1)
			var dy := (top - _hem_at(g, th)) / FREE_ROWS
			var want: int = 1 if k <= 2 else (2 if k >= COLS - 3 else 0)    # (the fronts overlap: each column on its own front)
			var rr := _radius_at(v, ang, rad, label, bins, th, y, dth * 0.5, dy * 0.5, want)
			rest[r * COLS + k] = Vector3(cx + sin(th) * rr, y, cz + cos(th) * rr)
		var yr := rest[r * COLS].y
		if r >= 2 and yr < split and closed == ROWS:
			closed = r
	g["rest"] = rest
	g["closed"] = closed
	g["gap_top"] = gap_top
	g["label"] = label
	_grid_cache[key] = g
	return g


## The coat's vertices at the skeleton's rest (skinned on the CPU: the bind space may differ from the rest).
static func _rest_points(skel: Skeleton3D, mi: MeshInstance3D) -> Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var tt: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / maxi(v.size(), 1)
	var mt: Array[Transform3D] = []
	for b in mi.skin.get_bind_count():
		var bn := mi.skin.get_bind_name(b)
		var bi := skel.find_bone(bn) if bn != &"" else mi.skin.get_bind_bone(b)
		mt.append(skel.get_bone_global_rest(bi) * mi.skin.get_bind_pose(b) if bi >= 0 else Transform3D.IDENTITY)
	var out := PackedVector3Array()
	var on := PackedVector3Array()
	var ot := PackedFloat32Array()
	out.resize(v.size())
	on.resize(v.size())
	ot.resize(v.size() * 4)
	for i in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		var t := Vector3.ZERO
		var ws := 0.0
		var t0 := Vector3(tt[i * 4], tt[i * 4 + 1], tt[i * 4 + 2]) if tt.size() > 0 else Vector3.RIGHT
		for k in per:
			var w := we[i * per + k]
			if w > 0.0:
				var m := mt[bo[i * per + k]]
				p += (m * v[i]) * w
				q += (m.basis * nn[i]) * w
				t += (m.basis * t0) * w
				ws += w
		out[i] = p / ws if ws > 0.0001 else v[i]
		on[i] = q.normalized() if q.length_squared() > 1e-10 else nn[i]
		t = t.normalized() if t.length_squared() > 1e-10 else t0
		ot[i * 4] = t.x
		ot[i * 4 + 1] = t.y
		ot[i * 4 + 2] = t.z
		ot[i * 4 + 3] = tt[i * 4 + 3] if tt.size() > 0 else 1.0
	return [out, on, ot]


static func _hem_at(g: Dictionary, th: float) -> float:
	var hs: PackedFloat32Array = g["hem"]
	var f := fposmod(th + PI, TAU) / TAU * hs.size() - 0.5
	var b := int(floor(f))
	var t := f - b
	return lerpf(hs[posmod(b, hs.size())], hs[posmod(b + 1, hs.size())], t)


## The first and last column's angles at height y (x: the left panel's edge, y: the right's; ±PI/COLS where the coat is closed).
static func _edges(g: Dictionary, y: float) -> Vector2:
	var gl: PackedFloat32Array = g["gl"]
	var gr: PackedFloat32Array = g["gr"]
	var f := clampf(y / 0.02 - 0.5, 0.0, gl.size() - 1.001)
	var b := int(f)
	var t := f - b
	return Vector2(lerpf(gl[b], gl[b + 1], t), lerpf(gr[b], gr[b + 1], t))


static func _radius_at(v: PackedVector3Array, ang: PackedFloat32Array, rad: PackedFloat32Array, label: PackedByteArray,
		bins: Dictionary, th: float, y: float, wa: float, wy: float, want: int) -> float:
	for grow_i in 4:
		var rs: Array = []
		var k := float(1 << grow_i)
		var a0 := int(floor((th - wa * k + PI) / TAU * 72.0))
		var a1 := int(floor((th + wa * k + PI) / TAU * 72.0))
		var y0 := maxi(int(floor((y - wy * k) / 0.025)), 0)
		var y1 := int(floor((y + wy * k) / 0.025))
		for ab in range(a0, a1 + 1):
			for yb in range(y0, y1 + 1):
				var bk := posmod(ab, 72) * 1000 + mini(yb, 999)
				if not bins.has(bk):
					continue
				for i: int in (bins[bk] as Array):
					if absf(v[i].y - y) > wy * k:
						continue
					if absf(wrapf(ang[i] - th, -PI, PI)) > wa * k:
						continue
					if want != 0 and label.size() > 0 and label[i] != 0 and label[i] != want:
						continue
					rs.append(rad[i])
		if rs.size() >= 6:
			rs.sort()
			return rs[mini(int(rs.size() * RADIUS_PCT), rs.size() - 1)]
	return 0.25


## The grid's map of one vertex at rest: [u (columns), row coordinate, blend (0 skinned .. 1 the grid)].
static func _map(g: Dictionary, p: Vector3, label: int) -> Vector3:
	var top: float = g["top"]
	var cx: float = g["cx"]
	var cz: float = g["cz"]
	var th := atan2(p.x - cx, p.z - cz)
	var hem := _hem_at(g, th)
	var vv := (top - p.y) / maxf(top - hem, 0.05)
	var rowc := 1.0 + vv * FREE_ROWS
	var w := smoothstep(-BAND, 0.0, rowc - 1.0)
	var lr := _edges(g, p.y)
	var dth := (TAU + lr.y - lr.x) / (COLS - 1)
	var split: float = g["split"]
	var u: float
	if p.y < split and label == 1:            # each front measured from its own edge (they overlap: an angle is on both)
		u = wrapf(th - lr.x, -PI, PI) / dth
	elif p.y < split and label == 2:
		u = (COLS - 1) + wrapf(th - lr.y, -PI, PI) / dth
	else:
		u = fposmod(th - lr.x + dth * 0.5, TAU) / dth - 0.5
	return Vector3(u, rowc, w)


## The coat's mesh with its grid map in CUSTOM0 (u, row, blend), its rest position (CUSTOM1), normal (CUSTOM2), tangent
## (CUSTOM3): what the shader needs to draw it on the grid. Built once per mesh resource.
static func _embedded(mi: MeshInstance3D, g: Dictionary) -> ArrayMesh:
	var key := mi.mesh.get_instance_id()
	if _embed_cache.has(key):
		return _embed_cache[key]
	if mi.mesh.get_surface_count() != 1:
		return null
	var skel := mi.get_parent() as Skeleton3D
	if skel == null:
		return null
	var pts := _rest_points(skel, mi)
	var v: PackedVector3Array = pts[0]
	var nn: PackedVector3Array = pts[1]
	var tt: PackedFloat32Array = pts[2]
	var cut := _cut_front(mi.mesh.surface_get_arrays(0), v, g)
	var arr: Array = cut[0]
	var labels: PackedByteArray = cut[1]
	for vi: int in (cut[2] as PackedInt32Array):     # the copies made at the cut: the same rest point, normal, tangent
		v.append(v[vi])
		nn.append(nn[vi])
		for k in 4:
			tt.append(tt[vi * 4 + k])
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var c2 := PackedFloat32Array()
	var c3 := PackedFloat32Array()
	c0.resize(v.size() * 4)
	c1.resize(v.size() * 4)
	c2.resize(v.size() * 4)
	c3.resize(v.size() * 4)
	for i in v.size():
		var m := _map(g, v[i], labels[i])
		c0[i * 4] = m.x
		c0[i * 4 + 1] = m.y
		c0[i * 4 + 2] = m.z
		c1[i * 4] = v[i].x
		c1[i * 4 + 1] = v[i].y
		c1[i * 4 + 2] = v[i].z
		c2[i * 4] = nn[i].x
		c2[i * 4 + 1] = nn[i].y
		c2[i * 4 + 2] = nn[i].z
		for k in 4:
			c3[i * 4 + k] = tt[i * 4 + k]
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	arr[Mesh.ARRAY_CUSTOM2] = c2
	arr[Mesh.ARRAY_CUSTOM3] = c3
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	if mi.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
		fmt |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	am.surface_set_material(0, mi.mesh.surface_get_material(0))
	am.resource_name = mi.mesh.resource_name
	# the drawn coat reaches out where the cloth flies (a gale, a roll): culled by a box that holds it
	var bb := mi.mesh.get_aabb()
	am.custom_aabb = bb.grow(0.6)
	_embed_cache[key] = am
	am.set_meta(&"robe_map", [c0, labels])
	am.set_meta(&"robe_cut", [cut[3], cut[4], (cut[2] as PackedInt32Array).size(), cut[5]])     # (the review: faces dropped, split, copies)
	return am


## Which front each vertex belongs to below `top` (1 the left, +x; 2 the right; 0 elsewhere). Away from the opening (more than
## SEED_ANG round) by its side; near it by a breadth-first race over the garment welded by position (its seams split vertices),
## from both flanks at once, confined to the front below `top`. The coat is cut open in Blender below its belt (round 10), so
## below there each front is its own piece and the race keeps to it. Round 11: the seeds start well outside the wrapped edges (the
## left front's edge strip is carried past the centre and was seeded as the right front), and no face is dropped any more (the
## wrap stretches the edge strips: judged as webs over the opening, 51 of them were cut out, the holes the front showed).
static func _side_labels(v: PackedVector3Array, ix: PackedInt32Array, ang: PackedFloat32Array, top: float) -> PackedByteArray:
	var n := v.size()
	var out := PackedByteArray()
	out.resize(n)
	var weld := PackedInt32Array()
	weld.resize(n)
	var at := {}
	for i in n:
		var k := Vector3i(roundi(v[i].x * 2000.0), roundi(v[i].y * 2000.0), roundi(v[i].z * 2000.0))
		if at.has(k):
			weld[i] = at[k]
		else:
			at[k] = i
			weld[i] = i
	var near := func(i: int) -> bool: return v[i].y < top and absf(ang[i]) < 0.7
	var nb := {}
	for t in range(0, ix.size(), 3):
		for e in 3:
			var a := weld[ix[t + e]]
			var b := weld[ix[t + (e + 1) % 3]]
			if a == b or not near.call(a) or not near.call(b):
				continue
			if not nb.has(a):
				nb[a] = []
			if not nb.has(b):
				nb[b] = []
			(nb[a] as Array).append(b)
			(nb[b] as Array).append(a)
	var lab := PackedByteArray()
	lab.resize(n)
	var q := PackedInt32Array()
	for i in n:
		if weld[i] == i and near.call(i) and absf(ang[i]) > SEED_ANG:
			lab[i] = 1 if ang[i] > 0.0 else 2
			q.append(i)
	var qi := 0
	while qi < q.size():
		var a := q[qi]
		qi += 1
		if not nb.has(a):
			continue
		for b: int in (nb[a] as Array):
			if lab[b] == 0:
				lab[b] = lab[a]
				q.append(b)
	for i in n:
		if v[i].y >= top or absf(ang[i]) >= 1.2:
			continue
		var l := lab[weld[i]]
		out[i] = l if l != 0 else (1 if ang[i] > 0.0 else 2)
	return out






## The coat's two fronts made free of each other below the belt (they are cut in the mesh): a face whose corners the race gave
## to both sides kept whole on the side most of it belongs to (its other corners copied onto that side).
## Returns the arrays (extra vertices appended) and each vertex's panel.
static func _cut_front(arr: Array, v: PackedVector3Array, g: Dictionary) -> Array:
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := v.size()
	var ang := PackedFloat32Array()
	ang.resize(n)
	for i in n:
		ang[i] = atan2(v[i].x - float(g["cx"]), v[i].z - float(g["cz"]))
	var top: float = g["split"]                # (the opening's top: above it the fronts are sewn in the simulation)
	var lab := _side_labels(v, ix, ang, top)
	var out := PackedInt32Array()
	var extra := PackedInt32Array()          # source vertex of each copy
	var extra_lab := PackedByteArray()
	var copy := {}                           # (source * 4 + side) -> new index
	var webs := 0                            # (round 11: none; the garment is cut in Blender)
	var mix_y: Array = []
	var mixes := 0
	for t in range(0, ix.size(), 3):
		var l0 := lab[ix[t]]
		var l1 := lab[ix[t + 1]]
		var l2 := lab[ix[t + 2]]
		var mixed := (l0 == 1 or l1 == 1 or l2 == 1) and (l0 == 2 or l1 == 2 or l2 == 2)
		if not mixed:
			out.append(ix[t])
			out.append(ix[t + 1])
			out.append(ix[t + 2])
			continue
		mixes += 1
		mix_y.append(snappedf(v[ix[t]].y, 0.1))
		var c1 := int(l0 == 1) + int(l1 == 1) + int(l2 == 1)
		var c2 := int(l0 == 2) + int(l1 == 2) + int(l2 == 2)
		var side := 1 if c1 >= c2 else 2
		for e in 3:
			var vi := ix[t + e]
			if lab[vi] == side or lab[vi] == 0:
				out.append(vi)
				continue
			var key := vi * 4 + side
			if not copy.has(key):
				copy[key] = n + extra.size()
				extra.append(vi)
				extra_lab.append(side)
			out.append(copy[key])
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_INDEX or arr[k] == null:
			continue
		var src = arr[k]
		var per := 0
		if src is PackedVector3Array or src is PackedVector2Array or src is PackedColorArray:
			per = 1
		elif src is PackedFloat32Array or src is PackedInt32Array or src is PackedByteArray:
			per = src.size() / n
		if per == 0:
			continue
		var dst = src.duplicate()
		for vi in extra:
			if per == 1:
				dst.append(src[vi])
			else:
				for j in per:
					dst.append(src[vi * per + j])
		arr[k] = dst
	arr[Mesh.ARRAY_INDEX] = out
	var labels := lab.duplicate()
	labels.append_array(extra_lab)
	return [arr, labels, extra, webs, mixes, mix_y]


## The staff's shaft below the grip (the G_Staff mesh, skinned to Prop_Staff): [bone, low end, grip, radius] at rest; empty without.
static func _staff_line(skel: Skeleton3D) -> Array:
	var bi := skel.find_bone("Prop_Staff")
	if bi < 0:
		return []
	var mi: MeshInstance3D = null
	for c in skel.get_children():
		if c is MeshInstance3D and String(c.name) == "G_Staff":
			mi = c
	if mi == null:
		return []
	var v: PackedVector3Array = _rest_points(skel, mi)[0]
	var lo := Vector3(0, INF, 0)
	for p in v:
		if p.y < lo.y:
			lo = p
	var grip := skel.get_bone_global_rest(bi).origin
	# the shaft: the vertices within 3 cm of the line from its foot to the grip, their centre line
	var dir := (grip - lo).normalized()
	var acc := Vector3.ZERO
	var cnt := 0
	for p in v:
		var t := (p - lo).dot(dir)
		if t < 0.1 or t > (grip - lo).length():
			continue
		var d := (p - lo) - dir * t
		if d.length() < 0.04:
			acc += d
			cnt += 1
	var off := acc / cnt if cnt > 0 else Vector3.ZERO
	return [bi, lo + off + dir * 0.02, grip + off - dir * 0.05, 0.022]


## The uniform cubic B-spline's weights at t and their derivatives (the surface is the grid's B-spline: C2, it smooths a kink of
## one particle instead of turning the coat's frame through it, which flung the vertices far off the grid).
static func _cr(t: float) -> Array:
	var t2 := t * t
	var t3 := t2 * t
	var u := 1.0 - t
	return [Vector4(u * u * u / 6.0, (3.0 * t3 - 6.0 * t2 + 4.0) / 6.0, (-3.0 * t3 + 3.0 * t2 + 3.0 * t + 1.0) / 6.0, t3 / 6.0),
		Vector4(-u * u * 0.5, (3.0 * t2 - 4.0 * t) * 0.5, (-3.0 * t2 + 2.0 * t + 1.0) * 0.5, t2 * 0.5),
		Vector4(u, 3.0 * t - 2.0, 1.0 - 3.0 * t, t)]


static func _frame(su: Vector3, sv: Vector3) -> Basis:
	var t := su.normalized()
	var n := su.cross(sv).normalized()
	return Basis(t, n.cross(t), n)


static func _wsum(a: Dictionary, ka: float, b: Dictionary, kb: float) -> Dictionary:
	var o := {}
	for i: int in a:
		o[i] = float(o.get(i, 0.0)) + float(a[i]) * ka
	for i: int in b:
		o[i] = float(o.get(i, 0.0)) + float(b[i]) * kb
	return o


## The surface's curvature along the row and down the column at a point ([point, d/du, d/drow, d2/du2, d2/drow2], its normal).
static func _curv(sd: Array, n: Vector3) -> Vector2:
	var su: Vector3 = sd[1]
	var sv: Vector3 = sd[2]
	return Vector2((sd[3] as Vector3).dot(n) / maxf(su.length_squared(), 1e-8), (sd[4] as Vector3).dot(n) / maxf(sv.length_squared(), 1e-8))


## How much of a vertex's offset off the surface `o_n` it keeps where the surface bends tighter than it did as cut (k0 -> k1, per
## direction): a fold's crest on the outside of a bend would grow by s = (1 + k1 o_n) / (1 + k0 o_n); real wool flattens the fold
## there instead: the offset is divided by the larger s (smooth in the bend: neighbours keep together; the shader's robe_flatten).
static func flatten(o_n: float, k0: Vector2, k1: Vector2) -> float:
	var g := 1.0
	for d in 2:
		var s := maxf(1.0 + k1[d] * o_n, 0.2) / maxf(1.0 + k0[d] * o_n, 0.2)
		g = minf(g, 1.0 / s)
	return g


## The embedded coat mesh's map (CUSTOM0 as Vector3s) for the review: [u, row, blend] per vertex of `mi`'s mesh, and its rest points.
static func mesh_map(mi: MeshInstance3D) -> Array:
	if mi.mesh == null or not mi.mesh.has_meta(&"robe_map"):
		return []
	var c0: PackedFloat32Array = (mi.mesh.get_meta(&"robe_map") as Array)[0]
	var m := PackedVector3Array()
	m.resize(c0.size() / 4)
	for i in m.size():
		m[i] = Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2])
	var arr := mi.mesh.surface_get_arrays(0)
	var c1: PackedFloat32Array = arr[Mesh.ARRAY_CUSTOM1]
	var rest := PackedVector3Array()
	rest.resize(m.size())
	for i in m.size():
		rest[i] = Vector3(c1[i * 4], c1[i * 4 + 1], c1[i * 4 + 2])
	return [m, rest]


## How much of the body's push a coat vertex takes (the shader's robe_push_weight): `m` its map (u, row, blend).
static func push_weight(m: Vector3) -> float:
	return smoothstep(-0.5, 0.3, m.y) if m.z > 0.0 else 1.0
