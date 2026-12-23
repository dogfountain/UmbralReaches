class_name FarDetail
extends RefCounted
## far detail (docs/r37_expansion.md, "Far detail"). The camera sees VIEW_FAR metres (it was 82), so the world
## beyond the near field is always loaded, at very low detail, and detail fades in as you come up to it:
##   - terrain is one whole mesh plus the horizon ring (RealmLand); water, fog and sky do the rest
##   - trees: near mesh -> @far mesh (cross-faded at NEAR_END) -> a canopy shell per forest chunk (canopy_shell)
##   - everything else the Realm builds gets a visibility range with a DITHER FADE by its size (generic_range): small
##     clutter ends 70-130 m out, props 240 m, landmarks (>= 14 m) never end. Nothing is a hard cut.
##   - grass and small clutter keep their own short ranges and thin out (RealmFlora)
## For a landmark's own far mesh: author it with the model (a ~100-300 triangle silhouette of a tower, a wall, a statue, in its
## own stone: a `<part>__far` node or a `<name>_far.glb`, as tools/blender/wonder_towers.py and the landmark builders do) and
## register that mesh:
##     FarDetail.register(host_node, far_mesh, xf, 90.0, material)       # drawn from 90 m out to the horizon
## FarDetail.hull(aabb) (a 10-triangle box of one flat colour) is the last resort for a model that has none: a row of them reads
## as the same slate cube whatever it stands for (30 Nov, the assets audit: the Wardens' towers on the horizon).
## register() also fades the host's own meshes out at the same distance (cross-fade), so the near model stops where
## the far mesh starts. Anything you register stays loaded to the horizon (group cull_skip: nothing re-ranges it).

## (The far ranges by tier are StreamingQuality's: far_tree_end, far_card_end, canopy_begin. 30 Nov, the visuals audit LL-29: three
## Medium-tier copies here were read by nothing.)
const VIEW_FAR := 420.0                  ## camera far plane (m); the depth fog (atmosphere.gd FOG_END 520, FOG_CURVE 0.8) is most of the
                                         ## way in by then, not whole (LL-30: "swallowed" it was not)
const SHELL_CELL := 2.0

static var _shell_mat: ShaderMaterial
static var _far_mat: StandardMaterial3D


## A low-poly far mesh for a landmark that has no authored one: its AABB as a box, tapered towards the top (`taper` 0 = a box,
## 1 = a point at the top: a tower or a roofed hall), the base sunk 0.5 m. Dark and matte: fog and the grade colour it; pass the
## stone's own `color` so a far keep and a far ship are not the same slate.
static func hull(box: AABB, taper := 0.0, color := Color(0.16, 0.17, 0.2)) -> ArrayMesh:
	var p := box.position
	var s := box.size
	var inset := s * 0.5 * clampf(taper, 0.0, 1.0)
	var lo := PackedVector3Array([
		Vector3(p.x, p.y - 0.5, p.z), Vector3(p.x + s.x, p.y - 0.5, p.z), Vector3(p.x + s.x, p.y - 0.5, p.z + s.z), Vector3(p.x, p.y - 0.5, p.z + s.z)])
	var top := PackedVector3Array([
		Vector3(p.x + inset.x, p.y + s.y, p.z + inset.z), Vector3(p.x + s.x - inset.x, p.y + s.y, p.z + inset.z),
		Vector3(p.x + s.x - inset.x, p.y + s.y, p.z + s.z - inset.z), Vector3(p.x + inset.x, p.y + s.y, p.z + s.z - inset.z)])
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for k in 4:
		var k2 := (k + 1) % 4
		var b := verts.size()
		verts.append_array(PackedVector3Array([lo[k], lo[k2], top[k2], top[k]]))
		idx.append_array(PackedInt32Array([b, b + 2, b + 1, b, b + 3, b + 2]))
	var b2 := verts.size()
	verts.append_array(top)
	idx.append_array(PackedInt32Array([b2, b2 + 1, b2 + 2, b2, b2 + 2, b2 + 3]))
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	var cols := PackedColorArray()
	cols.resize(verts.size())
	cols.fill(color)
	# flat normals per face (each quad owns its four vertices)
	for q in range(0, verts.size() - 4, 4):
		var n := (verts[q + 1] - verts[q]).cross(verts[q + 2] - verts[q]).normalized()
		for j in 4:
			nrms[q + j] = -n if n.dot(verts[q] - (box.position + s * 0.5)) < 0.0 else n
	for j in 4:
		nrms[b2 + j] = Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, far_material())
	return m


## The shared matte material of far meshes (vertex colour, no shadows, no specular).
static func far_material() -> StandardMaterial3D:
	if _far_mat == null:
		_far_mat = StandardMaterial3D.new()
		_far_mat.vertex_color_use_as_albedo = true
		_far_mat.roughness = 1.0
		_far_mat.metallic_specular = 0.0
		_far_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _far_mat


## Draw `far` under `host` (a Node3D) from `near_end` metres out to the horizon, cross-fading with the host's own
## meshes, which stop at the same distance. `xf` is local to host. Returns the MeshInstance3D.
static func register(host: Node, far: Mesh, xf := Transform3D.IDENTITY, near_end := 90.0, material: Material = null, fade_host := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "FarMesh"
	mi.mesh = far
	if material != null:
		mi.material_override = material
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var margin := maxf(8.0, near_end * 0.12)
	mi.visibility_range_begin = near_end
	mi.visibility_range_begin_margin = margin
	mi.visibility_range_end = 0.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.extra_cull_margin = 4.0
	mi.set_meta(&"far_detail", true)
	mi.add_to_group(Groups.CULL_SKIP)
	host.add_child(mi)
	if fade_host:
		near_ends(host, near_end, margin, mi)
	return mi


## The geometry under `node` ends at `end` metres (dither fade over `margin`), except `skip` and far meshes.
static func near_ends(node: Node, end: float, margin: float, skip: Node = null) -> int:
	var n := 0
	for c in node.find_children("*", "GeometryInstance3D", true, false):
		var gi := c as GeometryInstance3D
		if gi == skip or gi.has_meta(&"far_detail") or gi is GPUParticles3D:
			continue
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = margin
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		gi.add_to_group(Groups.CULL_SKIP)
		n += 1
	if node is GeometryInstance3D and node != skip and not node.has_meta(&"far_detail"):
		var g := node as GeometryInstance3D
		g.visibility_range_end = end
		g.visibility_range_end_margin = margin
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		g.add_to_group(Groups.CULL_SKIP)
		n += 1
	return n


## The range a Realm-built mesh gets by its size (world extent of its AABB), with a dither fade. Returns true when it
## set one. Instances that already have a range, a far mesh, or sit in cull_skip are left alone.
static func generic_range(gi: GeometryInstance3D, extent: float) -> bool:
	if gi.visibility_range_end > 0.0 or gi.visibility_range_begin > 0.0 or gi.is_in_group(Groups.CULL_SKIP) or gi.has_meta(&"far_detail"):
		return false
	var end := 0.0
	var margin := 0.0
	if extent < 1.5:
		end = 70.0
		margin = 10.0
	elif extent < 5.0:
		end = 130.0
		margin = 16.0
	elif extent < 14.0:
		end = 240.0
		margin = 30.0
	else:
		return false                                 # landmarks: loaded to the horizon
	gi.visibility_range_end = end * StreamingQuality.prop_k()         # by tier (core/world/streaming_quality.gd)
	gi.visibility_range_end_margin = margin
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return true


## One forest chunk's canopy as a coarse heightfield shell: `trees` = [[base Vector3, height, crown radius, conifer]],
## the chunk's centre `c` and half size. Cells without crown sit 0.8 m under the ground (buried). Each tree stamps
## only the cells under its own crown (a broadleaf is a lumpy ellipsoid with a ragged rim, a conifer a narrow cone
## with a spire at the top), so the silhouette reads as individual crowns and the cost follows the tree count, not
## the cell count. Dark, matte, a little moon on the crown tops and a shaded foot: the fog gives it depth.
## Drawn from StreamingQuality.canopy_begin() to the horizon, fading in as the individual trees fade out.
static func canopy_shell(host: Node3D, c: Vector3, half: float, trees: Array, ground: Callable, nm: String) -> MeshInstance3D:
	return shell_node(host, c, shell_arrays(c, half, trees, ground), nm)


## The shell's mesh arrays (pure arithmetic: any thread; `shells` makes them all at once on the worker pool), or [] with no crown.
static func shell_arrays(c: Vector3, half: float, trees: Array, ground: Callable) -> Array:
	var n := int(ceil(half * 2.0 / SHELL_CELL)) + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n)
	cols.resize(n * n)
	var gys := PackedFloat32Array()
	gys.resize(n * n)
	var tops := PackedFloat32Array()
	tops.resize(n * n)
	var shade := PackedFloat32Array()
	shade.resize(n * n)
	var spire := PackedFloat32Array()
	spire.resize(n * n)
	for j in n:
		for i in n:
			var k := j * n + i
			var gy: float = ground.call(c.x - half + float(i) * SHELL_CELL, c.z - half + float(j) * SHELL_CELL)
			gys[k] = gy
			tops[k] = gy - 0.8
	var any := false
	var x0 := c.x - half
	var z0 := c.z - half
	for t: Array in trees:
		var b: Vector3 = t[0]
		var r: float = t[2]
		var h: float = t[1]
		var conifer: bool = t[3]
		var reach := r * 1.35 if not conifer else r
		var lobes: Array[Vector4] = []
		if not conifer:
			lobes = _lobes(b)
		var i0 := maxi(int(floor((b.x - reach - x0) / SHELL_CELL)), 0)
		var i1 := mini(int(ceil((b.x + reach - x0) / SHELL_CELL)), n - 1)
		var j0 := maxi(int(floor((b.z - reach - z0) / SHELL_CELL)), 0)
		var j1 := mini(int(ceil((b.z + reach - z0) / SHELL_CELL)), n - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var x := x0 + float(i) * SHELL_CELL
				var z := z0 + float(j) * SHELL_CELL
				var dx := x - b.x
				var dz := z - b.z
				var d2 := (dx * dx + dz * dz) / (r * r)
				var y: float
				var sh := 0.0
				var sp := 0.0
				if conifer:
					if d2 >= 1.0:
						continue
					var d := sqrt(d2)
					y = b.y + h * (0.16 + 0.84 * (1.0 - d))      # a cone: the tip is the tree's top
					sh = 1.0 - d
					sp = 1.0 - d
				else:
					# a broadleaf crown is a cluster of lobes (a centre and four round it), each a lumpy ellipsoid
					var lump := _vnoise(x * 0.37 + b.x * 0.11, z * 0.37 + b.z * 0.07)
					var bump := _vnoise(x * 0.85, z * 0.85)
					y = -INF
					for lb: Vector4 in lobes:                  # (x, z offset in crown radii, radius, height)
						var lx := dx - lb.x * r
						var lz := dz - lb.y * r
						var ld2 := (lx * lx + lz * lz) / (lb.z * lb.z * r * r)
						ld2 *= 1.0 - 0.6 * (lump - 0.5) - 0.4 * (bump - 0.5)      # a ragged rim
						if ld2 >= 1.0:
							continue
						var ly := b.y + h * lb.w * (0.42 + 0.56 * sqrt(1.0 - ld2)) * (0.93 + 0.08 * lump + 0.05 * bump)
						if ly > y:
							y = ly
							sh = 1.0 - ld2
					if y == -INF:
						continue
				var k := j * n + i
				if y > tops[k]:
					tops[k] = y
					shade[k] = sh
					spire[k] = sp
					any = true
	if not any:
		return []
	for j in n:
		for i in n:
			var k := j * n + i
			verts[k] = Vector3(x0 + float(i) * SHELL_CELL - c.x, tops[k] - c.y, z0 + float(j) * SHELL_CELL - c.z)
			var up := clampf((tops[k] - gys[k]) / 16.0, 0.0, 1.0)          # height over the ground: the foot sits in shade (an occlusion term)
			var gx := x0 + float(i) * SHELL_CELL
			var gz := z0 + float(j) * SHELL_CELL
			var mott := 0.72 + 0.56 * _vnoise(gx * 0.9, gz * 0.9)           # leaf masses: lighter and darker lumps a few metres across
			# (30 Nov, the visuals audit LL-31 / VIS-2: a teal ramp to (0.15, 0.24, 0.21) "where the tops catch the moon", a fixed key over the
			# shader's real one, and one more cool push. Now the crowns' own olive-green value, only darker at the foot: the moon, the
			# weather and the eclipse light the shell as they light everything else, through its lit material.)
			var base := Color(0.035, 0.045, 0.03).lerp(Color(0.09, 0.12, 0.075), shade[k])
			base = base.lerp(Color(0.11, 0.14, 0.09), up * up * 0.3 + spire[k] * 0.1)
			cols[k] = Color(base.r * mott, base.g * mott, base.b * mott)
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array(PackedInt32Array([a, a + 1, a + n, a + 1, a + n + 1, a + n]))
	var nrms := PackedVector3Array()
	nrms.resize(n * n)
	for j in n:
		for i in n:
			var hl := verts[j * n + maxi(i - 1, 0)].y
			var hr := verts[j * n + mini(i + 1, n - 1)].y
			var hd := verts[maxi(j - 1, 0) * n + i].y
			var hu := verts[mini(j + 1, n - 1) * n + i].y
			nrms[j * n + i] = Vector3(-(hr - hl) / (2.0 * SHELL_CELL), 1.0, -(hu - hd) / (2.0 * SHELL_CELL)).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


## The shell's node from its arrays (the main thread).
static func shell_node(host: Node3D, c: Vector3, arrays: Array, nm: String) -> MeshInstance3D:
	if arrays.is_empty():
		return null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _shell_mat == null:
		_shell_mat = ShaderMaterial.new()
		_shell_mat.shader = load("res://core/world/canopy_shell.gdshader") as Shader
	m.surface_set_material(0, _shell_mat)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.position = c
	mi.set_meta(&"shell_arrays", arrays)     # (flora_clear.gd takes a felled crown out of it without reading the mesh back)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = StreamingQuality.canopy_begin()
	mi.visibility_range_begin_margin = 30.0
	mi.visibility_range_end = 0.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.set_meta(&"far_detail", true)
	mi.add_to_group(Groups.CULL_SKIP)
	host.add_child(mi)
	return mi


## The lobes of one broadleaf crown, deterministic from its base: a centre and four round it (offset and radius in
## crown radii, height as a share of the tree's).
static func _lobes(b: Vector3) -> Array[Vector4]:
	var out: Array[Vector4] = [Vector4(0.0, 0.0, 0.78, 1.0)]
	var a0 := _h2(b.x * 1.3, b.z * 0.7) * TAU
	for q in 4:
		var a := a0 + float(q) * TAU * 0.25 + (_h2(b.x + float(q), b.z) - 0.5) * 0.7
		var off := 0.42 + 0.22 * _h2(b.z + float(q), b.x)
		out.append(Vector4(cos(a) * off, sin(a) * off, 0.5 + 0.16 * _h2(b.x * 0.3 + float(q), b.z * 0.5), 0.82 + 0.2 * _h2(float(q) + b.z, b.x * 0.9)))
	return out


## Cheap value noise 0..1 (the shell's lumps): hashed lattice, smooth between.
static func _vnoise(x: float, z: float) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := _h2(ix, iz)
	var b := _h2(ix + 1.0, iz)
	var c := _h2(ix, iz + 1.0)
	var d := _h2(ix + 1.0, iz + 1.0)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)


static func _h2(x: float, z: float) -> float:
	return fposmod(sin(x * 127.1 + z * 311.7) * 43758.5453, 1.0)


## Collect one chunk's tall trees [[base, height, crown radius, conifer]] for its canopy shell (RealmFlora._emit).
static func note_crowns(canopy: Dictionary, key: Vector3i, list: Array, h: float, spread: float, conifer := false) -> void:
	if not canopy.has(key):
		canopy[key] = []
	for e: Array in list:
		var xf: Transform3D = e[0]
		var sc := xf.basis.get_scale()          # width and height differ since the pilot (a willow is 2.4 by 1.6)
		(canopy[key] as Array).append([xf.origin, h * sc.y, maxf(spread * sc.x * (0.55 if conifer else 0.85), 1.0), conifer])


## A canopy shell for every collected chunk (key x, z in chunk units); returns how many were made. The shells' arrays are
## made all at once on the worker pool (pure arithmetic over the crowns); the nodes are added here, in the canopy's order.
## `shell_fp` (set by RealmFlora.build from the placement's fingerprint: the crowns and the ground heights are that entry's) names a
## second entry in the GenCache that keeps the finished arrays: a warm boot reads them instead of making them (1.0 s of the build).
## Empty (a test calling the emit): made every time. `--no-shell-cache`: off.
## Every tall tree's [base, height, crown radius, conifer] from the last shells() (30 Nov, VIS-4: far_shadow.gd raises its occluder
## map to their tops). Plain data; emptied with the night (release).
static var crown_tops: Array = []
static var shell_fp := ""
static var shell_read := true            ## false when the placement was just scattered (its entry is new: never read what an older ground made)
const SELF := "res://core/world/far_detail.gd"
const SHELL_KEY := "flora|shells|v1"
const GenCache := preload("res://core/world/realm/gen_cache.gd")


static func shells(host: Node3D, canopy: Dictionary, chunk: float, ground: Callable) -> int:
	var stamp := _by_reach(canopy, chunk)
	var keys := stamp.keys()
	crown_tops.clear()
	for key: Variant in keys:
		crown_tops.append_array(canopy.get(key, []) as Array)        # the far moon shadows' occluders (far_shadow.gd)
	var out: Array = []
	out.resize(keys.size())
	var fp := _store_fp(chunk, keys.size(), canopy)
	var stored := _load_store(fp) if shell_read else {}
	var todo: Array = []
	for i in keys.size():
		if stored.has(keys[i]):
			out[i] = stored[keys[i]]
		else:
			todo.append(i)
	if not todo.is_empty():
		var one := func(t: int) -> void:
			var i: int = todo[t]
			var key: Vector3i = keys[i]
			var cx := (key.x + 0.5) * chunk
			var cz := (key.y + 0.5) * chunk
			out[i] = shell_arrays(Vector3(cx, ground.call(cx, cz), cz), chunk * 0.5 + 2.0, stamp[key], ground)
		var task := WorkerThreadPool.add_group_task(one, todo.size(), -1, true, "canopy shells")
		WorkerThreadPool.wait_for_group_task_completion(task)
		if fp != "":
			var all := {}
			for i in keys.size():
				all[keys[i]] = out[i]
			_save_store(fp, all)
	var made := 0
	for i in keys.size():
		var key: Vector3i = keys[i]
		var cx := (key.x + 0.5) * chunk
		var cz := (key.y + 0.5) * chunk
		if shell_node(host, Vector3(cx, ground.call(cx, cz), cz), out[i], "Canopy_%d_%d" % [key.x, key.y]) != null:
			made += 1
	return made


## The crowns each shell stamps: its own chunk's, and every neighbour's that reaches past that neighbour's 2 m margin (or a
## crown over a chunk line is cut off flat: the other shell never had the missing piece).
static func _by_reach(canopy: Dictionary, chunk: float) -> Dictionary:
	var out := {}
	for key: Vector3i in canopy:
		for t: Array in canopy[key]:
			var b: Vector3 = t[0]
			var reach: float = float(t[2]) * (1.0 if t[3] else 1.35)
			var x0 := key.x if b.x - reach >= key.x * chunk - 2.0 else floori((b.x - reach) / chunk)
			var x1 := key.x if b.x + reach <= (key.x + 1) * chunk + 2.0 else floori((b.x + reach) / chunk)
			var z0 := key.y if b.z - reach >= key.y * chunk - 2.0 else floori((b.z - reach) / chunk)
			var z1 := key.y if b.z + reach <= (key.y + 1) * chunk + 2.0 else floori((b.z + reach) / chunk)
			for x in range(x0, x1 + 1):
				for z in range(z0, z1 + 1):
					var k := Vector3i(x, z, key.z)
					if not out.has(k):
						out[k] = []
					(out[k] as Array).append(t)
	return out


## The store's fingerprint: the placement's, this script's source and the shell's own constants ("" when nothing names a placement).
static func _store_fp(chunk: float, n: int, canopy: Dictionary) -> String:
	if shell_fp == "" or "--no-shell-cache" in OS.get_cmdline_user_args():
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes([shell_fp, GenCache.salt(SELF), chunk, SHELL_CELL, n, canopy.hash()]))
	return ctx.finish().hex_encode()


## The stored arrays (key -> arrays) for `fp`, or {}.
static func _load_store(fp: String) -> Dictionary:
	if fp == "":
		return {}
	for packed: Variant in GenCache.load_vars(SHELL_KEY, SELF):
		if not (packed is Dictionary) or String((packed as Dictionary).get("fp", "")) != fp:
			continue
		var pd := packed as Dictionary
		if not (pd.get("z") is PackedByteArray and pd.has("n")):
			continue
		var bytes := (pd["z"] as PackedByteArray).decompress(int(pd["n"]), FileAccess.COMPRESSION_ZSTD)
		if bytes.is_empty():
			continue
		var v: Variant = bytes_to_var(bytes)
		if v is Dictionary:
			return v
	return {}


static func _save_store(fp: String, all: Dictionary) -> void:
	var bytes := var_to_bytes(all)
	GenCache.save_var(SHELL_KEY, SELF, {"fp": fp, "n": bytes.size(), "z": bytes.compress(FileAccess.COMPRESSION_ZSTD)})


## Release the shared materials (RealmFlora / Realm.release_caches: no engine resource outlives the tree).
static func release() -> void:
	_shell_mat = null
	_far_mat = null
	crown_tops.clear()
