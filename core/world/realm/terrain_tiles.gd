extends Node
## The Realm's terrain drawn in tiles (perf critique, 16 Nov). RealmLand builds Zone/Terrain as ONE mesh over the
## whole Realm (1110 x 822 m since the 24 Nov spread, RealmLayout.BOUNDS; terrain to RealmLayout.OUTER; a 2 m grid): one mesh cannot be culled in part, so every frame the
## main pass drew all of it and the moon's shadow drew it again for each of its two splits, though the moon's
## shadow reaches only tens of metres (perf_tour census: Zone ~450-600k shadow primitives at every view, ~160-270k
## in the main pass). Here the same vertices are cut into TILE x TILE m tiles that draw and cast the moon shadow;
## the frustum and each shadow split keep only the tiles they touch. The ground looks and shadows the same: the
## tiles are the terrain's own triangles, under its own transform, with its own material, layers and flags.
##
## Zone/Terrain itself stays (TerrainStamp, the Ossuary's cut, the scorch map, its occluder child and the probes
## all find it by name and read or write its mesh): it keeps its data, casts no shadow and is on no render layer.
## Any later edit of its mesh (clear_surfaces + add_surface_from_arrays, e.g. the Ossuary's counting-door cut after
## the build) emits the mesh's `changed`, and the tiles are cut again from the new arrays (once a frame at most).
##
## FAR LAND (Luke, 24 Nov: the Realm spread 1.5x, ~2x the triangles; the cell counts follow RealmLand's grid; "no pop-in, no stutter"): a tile with all its
## cells also gets a COARSE TWIN on every second grid vertex (a 4 m grid, a quarter of the triangles, the same heights where the
## vertices coincide, so the land's shape is not touched, only its sampling). The 2 m tile ends at StreamingQuality.land_far_begin()
## (150 m at Medium) and the twin begins there. Beyond that the splat colours and normals are the vertices' own (the ground shader
## reads them per vertex) and the twin casts no shadow (the moon's shadow reaches 44 m).
## GEOMORPH (30 Nov, the visuals audit LL-26): the swap used to be a 30 m band where BOTH tiles dithered (FADE_SELF each), so inside
## it neither drew some pixels (the magenta strips of PROBLEMS.md), and the twin's odd sag needed a 3 m skirt. Now every 2 m tile
## carries, per vertex, where that vertex lies on the 4 m surface (its height step, normal, splat weights: CUSTOM0..2) and the ground
## shader eases its odd vertices onto the 4 m plane by the vertex's distance from the camera (realm_ground.gdshaderinc, the
## `land_morph` global). A vertex is fully on the 4 m plane by `begin - R`, where R is its farthest distance from the centre of any
## tile it belongs to (+ MORPH_SAFE): the engine swaps a tile at its box's centre, so when a tile swaps all of its vertices, and every
## vertex of an edge it shares with a 4 m neighbour, already lie exactly on the twin. The swap is a plain cut at `begin` (no fade,
## no margin, both boxes the same so both test one centre), with nothing to see. The twin keeps a short skirt (SKIRT, 3 m before):
## a morphed 2 m edge meets a 4 m one at T-junctions, on the line to a float's rounding, which a rasteriser can still split by a pixel. A tile an edit took cells out of (the
## Ossuary's door cut), or an odd one at the Realm's edge, has no twin and stays at 2 m, but morphs too, so its edge meets a 4 m
## neighbour without a crack. --no-far-land turns the twins and the morph off (A/B).
## Off in headless runs (nothing is drawn) and with --no-terrain-tiles (A/B).
## Load by path (no class_name).

const FarShadow := preload("res://core/world/realm/far_shadow.gd")
const TILE_CELLS := 32                    ## grid cells a tile side (the Realm's grid is 2 m: 64 m tiles)
const MORPH_BAND := 24.0                  ## m: a vertex eases from the 2 m surface onto the 4 m one over this distance
const MORPH_SAFE := 2.0                   ## m: the camera the shader reads (flora_cam) may lag the drawn one by a frame's motion
const SKIRT := 0.5                        ## m: the twin's edge hangs this far down (closes T-junction pinholes); both boxes include it

var terrain: MeshInstance3D
var _layers := 1
var _queued := false
var _morph := false                       ## the twins and the geomorph are on (not --no-far-land)
var _tx := 0
var _tz := 0
var _centres := PackedVector3Array()      ## each tile's box centre (terrain space), as the engine measures its visibility range
var _has := PackedByteArray()             ## 1 where a tile was made


## Once the Realm is built (realm.gd). Safe to call again: a second call finds the tiles already there.
static func attach(root: Node) -> void:
	if DisplayServer.get_name() == "headless" or "--no-terrain-tiles" in OS.get_cmdline_user_args():
		return
	var t := root.get_node_or_null("Zone/Terrain") as MeshInstance3D
	if t == null or not (t.mesh is ArrayMesh) or t.get_node_or_null("TerrainTiles") != null:
		return
	var n: Node = (load("res://core/world/realm/terrain_tiles.gd") as GDScript).new()
	n.name = "TerrainTiles"
	n.set("terrain", t)
	t.add_child(n)


func _ready() -> void:
	_layers = terrain.layers
	terrain.mesh.changed.connect(_queue)
	_cut()


func _queue() -> void:
	if not _queued:
		_queued = true
		_cut.call_deferred()


## Cut the terrain's current arrays into tiles. The grid is row-major (RealmLand's GNX x GNZ, its meta "grid");
## each triangle goes to the tile of its cell's lowest corner, so a tile's vertices are one (TILE_CELLS + 1)^2 block.
## Cells an edit took out (missing triangles) stay out.
func _cut() -> void:
	_queued = false
	if not is_instance_valid(terrain) or terrain.mesh == null:
		return
	var g: Variant = terrain.get_meta(&"grid") if terrain.has_meta(&"grid") else null
	if not (g is Array) or (g as Array).size() < 5:
		return
	var nx := int(g[3])
	var nz := int(g[4])
	var a: Array = terrain.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if verts.size() != nx * nz:
		return
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var tx := ceili(float(nx - 1) / TILE_CELLS)
	var tz := ceili(float(nz - 1) / TILE_CELLS)
	var t0 := Time.get_ticks_msec()
	_morph = not "--no-far-land" in OS.get_cmdline_user_args()
	RenderingServer.global_shader_parameter_set(&"land_morph", Vector2(StreamingQuality.land_far_begin() if _morph else 0.0, MORPH_BAND))
	# a counting sort: each triangle's tile, the tiles' counts and offsets, then the indices grouped by tile
	var ntri := idx.size() / 3
	var tid := PackedInt32Array()
	tid.resize(ntri)
	var cnt := PackedInt32Array()
	cnt.resize(tx * tz)
	cnt.fill(0)
	for t in ntri:
		var p := t * 3
		var lo := mini(idx[p], mini(idx[p + 1], idx[p + 2]))
		var hi_i := maxi(idx[p] % nx, maxi(idx[p + 1] % nx, idx[p + 2] % nx))
		var ci := hi_i - 1                                   # the cell's column (its corners are ci and ci + 1)
		var cj := lo / nx                                    # its row (the lowest index is on the cell's top row)
		var ti := mini(cj / TILE_CELLS, tz - 1) * tx + mini(ci / TILE_CELLS, tx - 1)
		tid[t] = ti
		cnt[ti] += 1
	var off := PackedInt32Array()
	off.resize(tx * tz + 1)
	off[0] = 0
	for k in tx * tz:
		off[k + 1] = off[k] + cnt[k] * 3
	var fill := off.duplicate()
	var grouped := PackedInt32Array()
	grouped.resize(idx.size())
	for t in ntri:
		var w := fill[tid[t]]
		grouped[w] = idx[t * 3]
		grouped[w + 1] = idx[t * 3 + 1]
		grouped[w + 2] = idx[t * 3 + 2]
		fill[tid[t]] = w + 3
	for c in get_children():
		c.free()
	var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	# every tile's box centre first: a vertex's morph distance needs the centres of all the tiles it belongs to
	_tx = tx
	_tz = tz
	_centres.resize(tx * tz)
	_has.resize(tx * tz)
	_has.fill(0)
	for tj in tz:
		for tl in tx:
			var k := tj * tx + tl
			if cnt[k] == 0:
				continue
			_has[k] = 1
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for j in range(tj * TILE_CELLS, mini(tj * TILE_CELLS + TILE_CELLS, nz - 1) + 1):
				for i in range(tl * TILE_CELLS, mini(tl * TILE_CELLS + TILE_CELLS, nx - 1) + 1):
					var p := verts[j * nx + i]
					lo = lo.min(p)
					hi = hi.max(p)
			lo.y -= SKIRT                                      # the boxes the tiles are given (_tile: custom_aabb, the skirt in it)
			_centres[k] = (lo + hi) * 0.5
	for tj in tz:
		for tl in tx:
			var k := tj * tx + tl
			if cnt[k] == 0:
				continue
			var list := grouped.slice(off[k], off[k + 1])
			var i0 := tl * TILE_CELLS
			var j0 := tj * TILE_CELLS
			var bw := mini(TILE_CELLS, nx - 1 - i0) + 1
			var bh := mini(TILE_CELLS, nz - 1 - j0) + 1
			_tile(tl, tj, i0, j0, bw, bh, nx, list, verts, nrm, col, uv, uv2)
	# the far moon shadows (VIS-4) from the same grid: made again with every cut, as the tiles are (the children were freed above)
	var fs := FarShadow.new()
	var up := terrain.get_parent()
	while up != null and fs.moon == null:
		fs.moon = up.get_node_or_null(^"Moon") as DirectionalLight3D      # the night's Moon (Main/Moon; Terrain is Main/Zone/Terrain)
		up = up.get_parent()
	fs.setup(verts, nx, nz, float(g[0]), float(g[1]), float(g[2]), terrain.get_parent().find_children("TerrainRing*", "MeshInstance3D", false, false))
	add_child(fs)
	# (30 Nov: the geomorph's per-vertex data is GDScript work over every vertex; this line prices it on the target machine)
	print("TERRAIN_TILES %d tiles cut in %d ms (geomorph %s)" % [get_child_count(), Time.get_ticks_msec() - t0, "on" if _morph else "off"])
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if terrain.layers != 0:
		# Drawn by the tiles; still in the tree for its readers. The render instance is hidden while its layers go to 0, then
		# shown again (perf audit PERF-3, 30 Nov). By now the whole-Realm terrain is paired with every light in the Realm, and
		# in Forward+ a layer change does not unpair geometry from lights (renderer_scene_cull.cpp instance_set_layer_mask):
		# each light freed later then kept a stale pair, the engine's "BUG, indexing did not unpair geometries from light"
		# twice a light (664 lines at every quit), and the terrain kept pointers to freed lights. Hidden, it unpairs while its
		# old layers still match the lights' masks; shown with layers 0, it pairs with no light. Only the render instance is
		# toggled, not `visible`: that would hide its TerrainOccluder child (atmosphere.gd) for good, and the occlusion with it.
		var ri := terrain.get_instance()
		RenderingServer.instance_set_visible(ri, false)
		terrain.layers = 0
		RenderingServer.instance_set_visible(ri, terrain.is_visible_in_tree())


func _tile(tl: int, tj: int, i0: int, j0: int, bw: int, bh: int, nx: int, list: PackedInt32Array,
		verts: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray, uv: PackedVector2Array,
		uv2: PackedVector2Array) -> void:
	var bv := PackedVector3Array()
	bv.resize(bw * bh)
	var origin := (verts[j0 * nx + i0] + verts[(j0 + bh - 1) * nx + i0 + bw - 1]) * 0.5
	origin.y = 0.0
	var bn := PackedVector3Array()
	var bc := PackedColorArray()
	var bu := PackedVector2Array()
	var bu2 := PackedVector2Array()
	if not nrm.is_empty():
		bn.resize(bw * bh)
	if not col.is_empty():
		bc.resize(bw * bh)
	if not uv.is_empty():
		bu.resize(bw * bh)
	if not uv2.is_empty():
		bu2.resize(bw * bh)
	for j in bh:
		for i in bw:
			var src := (j0 + j) * nx + i0 + i
			var dst := j * bw + i
			bv[dst] = verts[src] - origin
			if not bn.is_empty():
				bn[dst] = nrm[src]
			if not bc.is_empty():
				bc[dst] = col[src]
			if not bu.is_empty():
				bu[dst] = uv[src]
			if not bu2.is_empty():
				bu2[dst] = uv2[src]
	var li := PackedInt32Array()
	li.resize(list.size())
	for k in list.size():
		var v := list[k]
		li[k] = (v / nx - j0) * bw + (v % nx - i0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = bv
	arr[Mesh.ARRAY_INDEX] = li
	if not bn.is_empty():
		arr[Mesh.ARRAY_NORMAL] = bn
	if not bc.is_empty():
		arr[Mesh.ARRAY_COLOR] = bc
	if not bu.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = bu
	if not bu2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = bu2
	var fmt := 0
	if _morph:
		fmt = _morph_arrays(arr, bv, bn, bc, bu, bu2, bw, bh, i0, j0, origin)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainTile_%d_%d" % [tl, tj]                # "Terrain*": Atmosphere's cull pass and FadeGuard leave it unranged
	mi.mesh = m
	mi.material_override = terrain.material_override
	mi.layers = _layers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = terrain.gi_mode
	mi.extra_cull_margin = terrain.extra_cull_margin
	mi.ignore_occlusion_culling = terrain.ignore_occlusion_culling
	mi.lod_bias = terrain.lod_bias
	mi.position = origin
	add_child(mi)
	var cells_x := bw - 1
	var cells_z := bh - 1
	if list.size() != cells_x * cells_z * 6 or cells_x % 2 != 0 or cells_z % 2 != 0 or not _morph:
		return                                                # a cut or odd tile: 2 m at every distance (morphed, see the header)
	var begin := StreamingQuality.land_far_begin()
	# a plain cut at `begin` (the geomorph has already laid every vertex on the twin's surface): no fade, no margin
	mi.visibility_range_end = begin
	mi.visibility_range_end_margin = 0.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.add_to_group(Groups.CULL_SKIP)
	mi.set_meta(&"fade_end", true)                            # FadeGuard: a range the builder owns (no RANGE_K push, no re-band)
	var far := _twin(bv, bn, bc, bu, bu2, bw, bh)
	# one box for both (the 2 m tile's, down to the skirt): both swap on one centre, on the same frame
	var box := m.get_aabb()
	box = box.merge(AABB(box.position - Vector3(0.0, SKIRT, 0.0), Vector3(box.size.x, 0.0, box.size.z)))
	m.custom_aabb = box
	far.custom_aabb = box
	var fi := MeshInstance3D.new()
	fi.name = mi.name + "_far"
	fi.mesh = far
	fi.material_override = terrain.material_override
	fi.layers = _layers
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fi.gi_mode = terrain.gi_mode
	fi.extra_cull_margin = terrain.extra_cull_margin
	fi.ignore_occlusion_culling = terrain.ignore_occlusion_culling
	fi.lod_bias = terrain.lod_bias                            # (as the near tile: LL-27)
	fi.position = origin
	fi.visibility_range_begin = begin
	fi.visibility_range_begin_margin = 0.0
	fi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	fi.set_meta(&"fade_end", true)
	fi.add_to_group(Groups.CULL_SKIP)
	add_child(fi)


## The tile's blocks of vertex data (bw x bh, row-major) on every second vertex, plus a short skirt round the edge. Indices as
## GridMesh: [a, b, c, b, d, c] with a = (i, j), b = (i + 1, j), c = (i, j + 1), d = (i + 1, j + 1).
func _twin(bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, bu: PackedVector2Array,
		bu2: PackedVector2Array, bw: int, bh: int) -> ArrayMesh:
	var cw := (bw - 1) / 2 + 1
	var ch := (bh - 1) / 2 + 1
	var skirt_n := cw * 2 + ch * 2
	var total := cw * ch + skirt_n
	var v := PackedVector3Array()
	v.resize(total)
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	if not bn.is_empty():
		n.resize(total)
	if not bc.is_empty():
		c.resize(total)
	if not bu.is_empty():
		u.resize(total)
	if not bu2.is_empty():
		u2.resize(total)
	for j in ch:
		for i in cw:
			_copy(j * cw + i, (j * 2) * bw + i * 2, v, n, c, u, u2, bv, bn, bc, bu, bu2, 0.0)
	var idx := PackedInt32Array()
	idx.resize((cw - 1) * (ch - 1) * 6)
	var o := 0
	for j in ch - 1:
		for i in cw - 1:
			var a := j * cw + i
			idx[o] = a
			idx[o + 1] = a + 1
			idx[o + 2] = a + cw
			idx[o + 3] = a + 1
			idx[o + 4] = a + cw + 1
			idx[o + 5] = a + cw
			o += 6
	# the skirt: each edge vertex's twin SKIRT m down; a strip per edge cell, wound both ways (the ground is one-sided)
	var k := cw * ch
	var top: Array[int] = []
	var bot: Array[int] = []
	var lef: Array[int] = []
	var rig: Array[int] = []
	for i in cw:
		top.append(i)
		bot.append((ch - 1) * cw + i)
	for j in ch:
		lef.append(j * cw)
		rig.append(j * cw + cw - 1)
	for e: Array in [top, bot, lef, rig]:
		var base := k
		for q in e.size():
			var ci: int = e[q]
			_copy(k, (ci / cw) * 2 * bw + (ci % cw) * 2, v, n, c, u, u2, bv, bn, bc, bu, bu2, SKIRT)
			k += 1
		for q in e.size() - 1:
			var t0: int = e[q]
			var t1: int = e[q + 1]
			var s0 := base + q
			var s1 := base + q + 1
			idx.append_array(PackedInt32Array([t0, t1, s0, t1, s1, s0, t0, s0, t1, t1, s0, s1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	if not bn.is_empty():
		arr[Mesh.ARRAY_NORMAL] = n
	if not bc.is_empty():
		arr[Mesh.ARRAY_COLOR] = c
	if not bu.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = u
	if not bu2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = u2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## The geomorph's per-vertex data (header): where each vertex of a 2 m tile lies on the 4 m surface, as the twin triangulates it
## ([a, b, c, b, d, c]: each 4 m cell is cut along its (i + 2, j) - (i, j + 2) diagonal). A vertex on an odd column and even row
## sits on a 4 m edge along x: its target is the mean of its x neighbours; odd row, even column: of its z neighbours; odd both: the
## middle of the 4 m cell's diagonal, the mean of (i + 1, j - 1) and (i - 1, j + 1). Even both: a twin vertex, no step. A vertex
## without its whole stencil in the block (an odd row or column at the Realm's edge) keeps its own place. The tile's i0, j0 are
## even (TILE_CELLS), so a vertex's parity in the block is its parity in the Realm's grid, and two tiles sharing an edge compute
## the same targets for it.
##   CUSTOM0 (RGBA float):  x the height step to the target (terrain space, m), y the vertex's R (header) + MORPH_SAFE (0 on a twin
##                          vertex: it never moves), zw the target normal's x and z (its y is up: the shader rebuilds it)
##   CUSTOM1 (RGBA8 unorm): the target's COLOR (splat weights 0-3)
##   CUSTOM2 (RGBA8 unorm): the target's UV, UV2 (splat weights 4-7, each 0..1)
## (24 bytes a vertex, ~5.5 MB for the whole Realm. 8 bits for a weight is under 0.002 of difference at the swap.)
## Returns the surface format flags for the three custom arrays (stored in `arr`).
func _morph_arrays(arr: Array, bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, bu: PackedVector2Array,
		bu2: PackedVector2Array, bw: int, bh: int, i0: int, j0: int, origin: Vector3) -> int:
	var n := bw * bh
	var c0 := PackedFloat32Array()
	c0.resize(n * 4)
	c0.fill(0.0)
	var c1 := PackedByteArray()
	c1.resize(n * 4)
	c1.fill(0)
	var c2 := PackedByteArray()
	c2.resize(n * 4)
	c2.fill(0)
	var has_n := not bn.is_empty()
	var has_c := not bc.is_empty()
	var has_u := not bu.is_empty()
	var has_u2 := not bu2.is_empty()
	for j in bh:
		var oj := j % 2 == 1
		for i in bw:
			var oi := i % 2 == 1
			if not oi and not oj:
				continue                                          # a twin vertex: R 0, the shader leaves it be
			var k := j * bw + i
			var ka := k
			var kb := k
			if oi and not oj:
				if i + 1 >= bw:
					continue
				ka = k - 1
				kb = k + 1
			elif oj and not oi:
				if j + 1 >= bh:
					continue
				ka = k - bw
				kb = k + bw
			else:
				if i + 1 >= bw or j + 1 >= bh:
					continue
				ka = k - bw + 1                                   # (i + 1, j - 1)
				kb = k + bw - 1                                   # (i - 1, j + 1)
			var p := bv[k]
			var o4 := k * 4
			c0[o4] = (bv[ka].y + bv[kb].y) * 0.5 - p.y
			c0[o4 + 1] = _reach(i0 + i, j0 + j, p + origin) + MORPH_SAFE
			if has_n:
				var nr := (bn[ka] + bn[kb]).normalized()
				c0[o4 + 2] = nr.x
				c0[o4 + 3] = nr.z
			if has_c:
				var cc := (bc[ka] + bc[kb]) * 0.5
				c1[o4] = clampi(roundi(cc.r * 255.0), 0, 255)
				c1[o4 + 1] = clampi(roundi(cc.g * 255.0), 0, 255)
				c1[o4 + 2] = clampi(roundi(cc.b * 255.0), 0, 255)
				c1[o4 + 3] = clampi(roundi(cc.a * 255.0), 0, 255)
			if has_u:
				var q1 := (bu[ka] + bu[kb]) * 0.5
				c2[o4] = clampi(roundi(q1.x * 255.0), 0, 255)
				c2[o4 + 1] = clampi(roundi(q1.y * 255.0), 0, 255)
			if has_u2:
				var q2 := (bu2[ka] + bu2[kb]) * 0.5
				c2[o4 + 2] = clampi(roundi(q2.x * 255.0), 0, 255)
				c2[o4 + 3] = clampi(roundi(q2.y * 255.0), 0, 255)
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	arr[Mesh.ARRAY_CUSTOM2] = c2
	return (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)


## The farthest a grid vertex (gi, gj; at `p`, terrain space) lies from the box centre of any tile that holds it (one to four
## tiles: a vertex on a tile's border belongs to both sides).
func _reach(gi: int, gj: int, p: Vector3) -> float:
	var r := 0.0
	for tj in range(maxi((gj - 1) / TILE_CELLS, 0), mini(gj / TILE_CELLS, _tz - 1) + 1):
		if gj < tj * TILE_CELLS or gj > tj * TILE_CELLS + TILE_CELLS:
			continue
		for tl in range(maxi((gi - 1) / TILE_CELLS, 0), mini(gi / TILE_CELLS, _tx - 1) + 1):
			if gi < tl * TILE_CELLS or gi > tl * TILE_CELLS + TILE_CELLS:
				continue
			var k := tj * _tx + tl
			if _has[k] == 1:
				r = maxf(r, p.distance_to(_centres[k]))
	return r


static func _copy(dst: int, src: int, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, u: PackedVector2Array,
		u2: PackedVector2Array, bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, bu: PackedVector2Array,
		bu2: PackedVector2Array, drop: float) -> void:
	v[dst] = bv[src] - Vector3(0.0, drop, 0.0)
	if not bn.is_empty():
		n[dst] = bn[src]
	if not bc.is_empty():
		c[dst] = bc[src]
	if not bu.is_empty():
		u[dst] = bu[src]
	if not bu2.is_empty():
		u2[dst] = bu2[src]
