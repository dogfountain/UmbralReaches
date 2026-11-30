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
## (150 m at Medium) and the twin begins there, both with a dither fade (FADE_SELF over FAR_BAND), so the swap is never a pop. Beyond
## that the splat colours and normals are the vertices' own (the ground shader reads them per vertex), the twin casts no shadow (the
## moon's shadow reaches 44 m) and its edge has a skirt that hangs SKIRT m, so the slight sag between a 4 m edge and its 2 m neighbour
## shows no sky. Tiles keep their origin at their centre (a visibility range is measured to it). A tile an edit took cells out of
## (the Ossuary's door cut) has no twin and stays at full detail. --no-far-land turns the twins off (A/B).
## Off in headless runs (nothing is drawn) and with --no-terrain-tiles (A/B).
## Load by path (no class_name).

const TILE_CELLS := 32                    ## grid cells a tile side (the Realm's grid is 2 m: 64 m tiles)
const FAR_BAND := 30.0                    ## m: the dither crossfade between a tile and its coarse twin
const SKIRT := 3.0                        ## m: the coarse tile's edge hangs this far down (closes the sliver where it meets a 2 m tile)

var terrain: MeshInstance3D
var _layers := 1
var _queued := false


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
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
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
	if list.size() != cells_x * cells_z * 6 or cells_x % 2 != 0 or cells_z % 2 != 0 or "--no-far-land" in OS.get_cmdline_user_args():
		return                                                # a cut or odd tile: full detail at every distance
	var begin := StreamingQuality.land_far_begin()
	mi.visibility_range_end = begin
	mi.visibility_range_end_margin = FAR_BAND
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.add_to_group(Groups.CULL_SKIP)
	mi.set_meta(&"fade_end", true)                            # FadeGuard: a range the builder owns (no RANGE_K push, no re-band)
	var far := _twin(bv, bn, bc, bu, bu2, bw, bh)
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
	fi.visibility_range_begin_margin = FAR_BAND
	fi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	fi.set_meta(&"fade_end", true)
	fi.add_to_group(Groups.CULL_SKIP)
	add_child(fi)


## The tile's blocks of vertex data (bw x bh, row-major) on every second vertex, plus a skirt round the edge. Indices as
## GridMesh: [a, b, c, b, d, c] with a = (i, j), b = (i + 1, j), c = (i, j + 1), d = (i + 1, j + 1).
func _twin(bv: PackedVector3Array, bn: PackedVector3Array, bc: PackedColorArray, bu: PackedVector2Array,
		bu2: PackedVector2Array, bw: int, bh: int) -> ArrayMesh:
	var cw := (bw - 1) / 2 + 1
	var ch := (bh - 1) / 2 + 1
	var skirt_n := (cw - 1) * 2 + (ch - 1) * 2
	var total := cw * ch + skirt_n * 2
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
			var src := (j * 2) * bw + i * 2
			var dst := j * cw + i
			_copy(dst, src, v, n, c, u, u2, bv, bn, bc, bu, bu2, 0.0)
	var idx := PackedInt32Array()
	for j in ch - 1:
		for i in cw - 1:
			var a := j * cw + i
			var b := a + 1
			var cc := a + cw
			var d := cc + 1
			idx.append_array(PackedInt32Array([a, b, cc, b, d, cc]))
	# the skirt: each edge vertex's twin SKIRT m down; a strip per edge cell, wound both ways (the ground is one-sided)
	var k := cw * ch
	var edges: Array = []                                      # [[coarse index, ...] along each of the four sides]
	var top: Array = []
	var bot: Array = []
	var lef: Array = []
	var rig: Array = []
	for i in cw:
		top.append(i)
		bot.append((ch - 1) * cw + i)
	for j in ch:
		lef.append(j * cw)
		rig.append(j * cw + cw - 1)
	edges = [top, bot, lef, rig]
	for e: Array in edges:
		var base := k
		for q in e.size():
			var ci: int = e[q]
			var src_i: int = (ci / cw) * 2 * bw + (ci % cw) * 2
			_copy(k, src_i, v, n, c, u, u2, bv, bn, bc, bu, bu2, SKIRT)
			k += 1
		for q in e.size() - 1:
			var t0: int = e[q]
			var t1: int = e[q + 1]
			var s0 := base + q
			var s1 := base + q + 1
			idx.append_array(PackedInt32Array([t0, t1, s0, t1, s1, s0, t0, s0, t1, t1, s0, s1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	v.resize(k)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	if not bn.is_empty():
		n.resize(k)
		arr[Mesh.ARRAY_NORMAL] = n
	if not bc.is_empty():
		c.resize(k)
		arr[Mesh.ARRAY_COLOR] = c
	if not bu.is_empty():
		u.resize(k)
		arr[Mesh.ARRAY_TEX_UV] = u
	if not bu2.is_empty():
		u2.resize(k)
		arr[Mesh.ARRAY_TEX_UV2] = u2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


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
