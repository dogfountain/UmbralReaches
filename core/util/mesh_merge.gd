extends RefCounted
## Static props merged into fewer draws with nothing seen changing: the plain MeshInstance3D children of one
## parent that share a material, shadow mode, layers and draw range become one mesh (one per surface
## format), their transforms baked in. Positions go through the child's transform, normals through its
## inverse transpose and tangents through its basis (what the shader did per instance), so the pixels
## are the same; only the draw count drops.
## Left alone: children with a script, children of their own, a skeleton, instance shader parameters,
## no material_override, a hidden child, or a group of one.
## Load by path (no class_name): const MeshMerge := preload("res://core/util/mesh_merge.gd")


## Merge `parent`'s eligible children. Returns the draws saved.
static func merge_children(parent: Node3D) -> int:
	var groups := {}
	for c in parent.get_children():
		var mi := c as MeshInstance3D
		if not _eligible(mi):
			continue
		var key := _key(mi)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	var saved := 0
	for key: String in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var first := list[0] as MeshInstance3D
		var mesh := bake(list, parent)
		if mesh == null:
			continue
		var out := MeshInstance3D.new()
		out.name = _plural(String(first.name))
		out.mesh = mesh
		out.material_override = mat_of(first)
		out.cast_shadow = first.cast_shadow
		out.layers = first.layers
		out.gi_mode = first.gi_mode
		out.visibility_range_begin = first.visibility_range_begin
		out.visibility_range_begin_margin = first.visibility_range_begin_margin
		out.visibility_range_end = first.visibility_range_end
		out.visibility_range_end_margin = first.visibility_range_end_margin
		out.visibility_range_fade_mode = first.visibility_range_fade_mode
		out.extra_cull_margin = first.extra_cull_margin
		for g in first.get_groups():
			out.add_to_group(g)
		for mi: MeshInstance3D in list:
			parent.remove_child(mi)
			mi.queue_free()
		parent.add_child(out)
		saved += list.size() - 1
	return saved


static func _eligible(mi: MeshInstance3D, bodies := false) -> bool:
	if mi == null or mi.mesh == null or mi.get_script() != null or not mi.visible:
		return false
	if mi.get_child_count() > 0 and not (bodies and _only_bodies(mi)):
		return false
	if mi.skin != null or mi.mesh.get_surface_count() < 1 or (mi.mesh.get_surface_count() > 1 and not _one_material(mi)):
		return false
	if not (mi.mesh is PrimitiveMesh):                # (a box / sphere / cylinder is always triangles; it reports no type)
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES or mi.mesh.surface_get_format(si) & _OTHER:
				return false
	var mat := mat_of(mi)
	if mat == null or not safe_material(mat):
		return false
	if uses_model_normal(mat):
		var sc := mi.global_basis.get_scale()
		if not (is_equal_approx(sc.x, sc.y) and is_equal_approx(sc.y, sc.z)):
			return false
	if mi.has_meta(&"fade_end"):
		return false
	return true


## Children that are only physics (a rock's StaticBody3D and its shape): the merge puts a plain Node3D of the mesh's name and
## transform in its place with the bodies under it, so what stands on them or finds them by path still does.
static func _only_bodies(mi: MeshInstance3D) -> bool:
	for c in mi.get_children():
		if not (c is StaticBody3D) or c.get_script() != null:
			return false
	return true


## `mi` replaced by a plain Node3D with its name, place, metas and children (bodies): what the merged mesh stands in for.
static func _hollow(mi: MeshInstance3D) -> void:
	var par := mi.get_parent()
	var idx := mi.get_index()
	var ph := Node3D.new()
	ph.name = mi.name
	ph.transform = mi.transform
	for m in mi.get_meta_list():
		ph.set_meta(m, mi.get_meta(m))
	for c in mi.get_children():
		mi.remove_child(c)
		ph.add_child(c)
	par.remove_child(mi)
	par.add_child(ph)
	par.move_child(ph, idx)
	mi.queue_free()


const _OTHER := Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1 \
	| Mesh.ARRAY_FORMAT_CUSTOM2 | Mesh.ARRAY_FORMAT_CUSTOM3


## A mesh of several surfaces, each with a material of its own (a glTF prop: its wood, its iron), none overridden, each
## safe to merge: merge_world splits it into one mesh a surface (_split_surfaces) so each surface can join the other
## pieces of its material (fps pass, 20 Nov: 296 such props in the merge roots, ~100 of them in view on the Downs).
static func _splittable(mi: MeshInstance3D) -> bool:
	if mi == null or not (mi.mesh is ArrayMesh) or mi.get_script() != null or mi.get_child_count() > 0 or not mi.visible:
		return false
	if mi.skin != null or mi.material_override != null or mi.mesh.get_surface_count() < 2 or mi.has_meta(&"fade_end"):
		return false
	var am := mi.mesh as ArrayMesh
	for si in am.get_surface_count():
		var fmt := am.surface_get_format(si)
		if am.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES or fmt & _OTHER:
			return false
		# a compressed surface the split could not compress again the same way (normals without tangents) would draw in a
		# new vertex format: its pipelines compiled again at first sight (P7, 19 Nov)
		if (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) and bool(fmt & Mesh.ARRAY_FORMAT_NORMAL) != bool(fmt & Mesh.ARRAY_FORMAT_TANGENT):
			return false
		var m := _surface_mat(mi, si)
		if m == null or not safe_material(m):
			return false
		if uses_model_normal(m):
			var sc := mi.global_basis.get_scale()
			if not (is_equal_approx(sc.x, sc.y) and is_equal_approx(sc.y, sc.z)):
				return false
	return true


static func _surface_mat(mi: MeshInstance3D, si: int) -> Material:
	return mi.get_surface_override_material(si) if mi.get_surface_override_material(si) != null else mi.mesh.surface_get_material(si)


static var _split_cache := {}           ## "mesh id|surface" -> that surface alone (shared by every copy of the prop)


## `mi` as one sibling a surface (same place, ranges, flags, metas and groups), drawing that surface's material as its
## override; `mi` is freed. The pieces are what merge_world groups by material.
static func _split_surfaces(mi: MeshInstance3D) -> Array[MeshInstance3D]:
	var am := mi.mesh as ArrayMesh
	var par := mi.get_parent()
	var out: Array[MeshInstance3D] = []
	for si in am.get_surface_count():
		var key := "%d|%d" % [am.get_instance_id(), si]
		var sm: ArrayMesh = _split_cache.get(key)
		if sm == null:
			var arrays := _surf(am, si)
			var fmt := am.surface_get_format(si)
			var keep := (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0 and (arrays[Mesh.ARRAY_NORMAL] != null) == (arrays[Mesh.ARRAY_TANGENT] != null)
			sm = ArrayMesh.new()
			sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if keep else 0)
			_split_cache[key] = sm
			_surf_cache[sm] = {0: arrays}                 # (its arrays are these: not read back from the renderer)
		var p := MeshInstance3D.new()
		p.name = "%s_s%d" % [mi.name, si]
		p.mesh = sm
		p.material_override = _surface_mat(mi, si)
		p.transform = mi.transform
		p.cast_shadow = mi.cast_shadow
		p.layers = mi.layers
		p.gi_mode = mi.gi_mode
		p.lod_bias = mi.lod_bias
		p.visibility_range_begin = mi.visibility_range_begin
		p.visibility_range_begin_margin = mi.visibility_range_begin_margin
		p.visibility_range_end = mi.visibility_range_end
		p.visibility_range_end_margin = mi.visibility_range_end_margin
		p.visibility_range_fade_mode = mi.visibility_range_fade_mode
		p.extra_cull_margin = mi.extra_cull_margin
		p.ignore_occlusion_culling = mi.ignore_occlusion_culling
		for m in mi.get_meta_list():
			p.set_meta(m, mi.get_meta(m))           # (FadeGuard's range_k: its ranges are already the guard's)
		for g in mi.get_groups():
			p.add_to_group(g)
		par.add_child(p)
		out.append(p)
	par.remove_child(mi)
	mi.queue_free()
	return out


## A mesh of several surfaces that all draw with one override material (the summit's painted glTF pieces): each surface was
## a draw of the same material, so its surfaces join into one (_joined) when they share a vertex format.
static func _one_material(mi: MeshInstance3D) -> bool:
	if mi.material_override == null or not (mi.mesh is ArrayMesh):
		return false
	var am := mi.mesh as ArrayMesh
	for si in range(1, am.get_surface_count()):
		if am.surface_get_format(si) != am.surface_get_format(0):
			return false
	return true


## The material the mesh draws with: its override, else its surface's.
static func mat_of(mi: MeshInstance3D) -> Material:
	if mi.material_override != null:
		return mi.material_override
	if mi.get_surface_override_material(0) != null:
		return mi.get_surface_override_material(0)
	return mi.mesh.surface_get_material(0)


## The mesh's vertex-array presence bits (normal, tangent, colour, UV, UV2) from its surface format: no read of the arrays
## (an ArrayMesh's come from the renderer, a wait for it with the renderer on its own thread: 91 of them at load, 22 Nov).
static func _fmt_bits(m: Mesh) -> int:
	var fmt := 0
	if m is ArrayMesh:
		var f := (m as ArrayMesh).surface_get_format(0)
		for k in [Mesh.ARRAY_FORMAT_NORMAL, Mesh.ARRAY_FORMAT_TANGENT, Mesh.ARRAY_FORMAT_COLOR, Mesh.ARRAY_FORMAT_TEX_UV, Mesh.ARRAY_FORMAT_TEX_UV2]:
			fmt = fmt * 2 + (1 if f & k else 0)
		return fmt
	var a: Array = _arrays(m)
	for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		fmt = fmt * 2 + (1 if a[k] != null else 0)
	return fmt


static func _key(mi: MeshInstance3D) -> String:
	var fmt := _fmt_bits(mi.mesh)
	fmt = fmt * 2 + (1 if _compressed(mi.mesh) else 0)
	return "%d|%d|%d|%d|%.3f|%.3f|%.3f|%.3f|%d|%.3f|%d|%s" % [mat_of(mi).get_instance_id(), mi.cast_shadow, mi.layers, mi.gi_mode,
		mi.visibility_range_begin, mi.visibility_range_begin_margin, mi.visibility_range_end, mi.visibility_range_end_margin,
		mi.visibility_range_fade_mode, mi.extra_cull_margin, fmt, str(mi.get_groups())]


static var _arr_cache := {}
static var _surf_cache := {}            ## ArrayMesh -> {surface: its arrays} as prefetch() read them on the render thread


static func _arrays(m: Mesh) -> Array:
	if _arr_cache.has(m):
		return _arr_cache[m]
	var a: Array = _surf(m, 0) if m is PrimitiveMesh or m.get_surface_count() == 1 else _joined(m as ArrayMesh)
	_arr_cache[m] = a
	return a


## Surface `si` of `m`: as prefetched, else read now (with the renderer on its own thread a read from here waits for it).
static func _surf(m: Mesh, si: int) -> Array:
	var per: Dictionary = _surf_cache.get(m, {})
	if per.has(si):
		return per[si]
	return (m as PrimitiveMesh).get_mesh_arrays() if m is PrimitiveMesh else m.surface_get_arrays(si)


## Every surface's arrays of `meshes` (ArrayMeshes and PrimitiveMeshes), read on the render thread in one call and kept for _surf: the merge
## reads each prop mesh's arrays, and asked one by one from the main thread each waited for the renderer when it runs on
## its own thread (core/util/render_read.gd).
static func prefetch(tree: SceneTree, meshes: Array) -> void:
	var asks: Array = []
	var list: Array = []
	for m: Variant in meshes:
		if (m is ArrayMesh or m is PrimitiveMesh) and not _surf_cache.has(m) and not _arr_cache.has(m):
			list.append(m)
			asks.append([(m as Mesh).get_rid(), (m as Mesh).get_surface_count()])
	if asks.is_empty():
		return
	var got: Variant = await RenderRead.run(tree, func() -> Array:
		var out: Array = []
		for q: Array in asks:
			var per: Array = []
			for si in int(q[1]):
				per.append(RenderingServer.mesh_surface_get_arrays(q[0], si))
			out.append(per)
		return out)
	if not (got is Array) or (got as Array).size() != list.size():
		return
	for k in list.size():
		var per := {}
		var arrs: Array = (got as Array)[k]
		for si in arrs.size():
			per[si] = arrs[si]
		_surf_cache[list[k]] = per


## A mesh's surfaces as one surface's arrays (one override material draws them all: _one_material).
static func _joined(m: ArrayMesh) -> Array:
	var out: Array = _surf(m, 0).duplicate()
	if out[Mesh.ARRAY_INDEX] == null:
		out[Mesh.ARRAY_INDEX] = _seq(0, (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	for si in range(1, m.get_surface_count()):
		var a := _surf(m, si)
		var base := (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if out[k] != null and a[k] != null:
				out[k] = out[k] + a[k]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else _seq(0, (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		var shifted := PackedInt32Array()
		shifted.resize(ix.size())
		for k in ix.size():
			shifted[k] = ix[k] + base
		out[Mesh.ARRAY_INDEX] = (out[Mesh.ARRAY_INDEX] as PackedInt32Array) + shifted
	return out


static func _seq(from: int, n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(n)
	for k in n:
		out[k] = from + k
	return out


## Does the mesh draw from compressed attributes (a glTF import: 16-bit positions, octahedral normals and tangents)?
## The merged mesh keeps the same vertex format, so it draws with the pipelines its pieces already compiled (19 Nov:
## merged plain-float copies of compressed props were a second vertex format for every material they used, ~960
## pipelines compiled in the frame the merged meshes first drew, 120-140 ms).
static func _compressed(m: Mesh) -> bool:
	return m is ArrayMesh and ((m as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0


## "Stem3" -> "Stems", "Rock" -> "Rocks" (the name rules in atmosphere.gd read words, not numbers).
static func _plural(n: String) -> String:
	var i := n.length()
	while i > 0 and n[i - 1] >= "0" and n[i - 1] <= "9":
		i -= 1
	var base := n.substr(0, i) if i > 0 else n
	return base + "s" if not base.ends_with("s") else base


## One ArrayMesh from single-surface meshes in `parent`'s space.
static func bake(list: Array, parent: Node3D, origin := Transform3D.IDENTITY) -> ArrayMesh:
	var parts: Array = []
	var inv := origin.affine_inverse()
	for mi: MeshInstance3D in list:
		parts.append([mi.mesh, inv * (mi.transform if mi.get_parent() == parent else parent.global_transform.affine_inverse() * mi.global_transform)])
	return bake_parts(parts)


## A mesh's vertex format as the merge keys it (normals, tangents, colours, UV, UV2, compressed), or -1 when a merged copy
## could not keep it (not triangles, bones or custom channels, or compressed normals without tangents: the copy would be a
## new vertex format, its pipelines compiled at first sight, P7). Pieces of one format and material bake into one draw.
static func part_format(m: Mesh) -> int:
	if m == null or m.get_surface_count() < 1:
		return -1
	if not (m is PrimitiveMesh):
		for si in m.get_surface_count():
			if m.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES or m.surface_get_format(si) & _OTHER:
				return -1
	var a: Array = _arrays(m)
	if a.size() < Mesh.ARRAY_MAX or a[Mesh.ARRAY_VERTEX] == null:
		return -1                                 # (no arrays to read: a mesh the renderer holds no data for)
	var fmt := 0
	for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		fmt = fmt * 2 + (1 if a[k] != null else 0)
	if _compressed(m) and (a[Mesh.ARRAY_NORMAL] != null) != (a[Mesh.ARRAY_TANGENT] != null):
		return -1
	return fmt * 2 + (1 if _compressed(m) else 0)


## Surface `si` of `am` alone, in its own vertex format (cached: every copy of a module shares it), for a bake by material.
static func surface_mesh(am: ArrayMesh, si: int) -> ArrayMesh:
	if am.get_surface_count() == 1:
		return am
	var key := "%d|%d" % [am.get_instance_id(), si]
	var sm: ArrayMesh = _split_cache.get(key)
	if sm == null:
		var arrays := _surf(am, si)
		var keep := (am.surface_get_format(si) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0 and (arrays[Mesh.ARRAY_NORMAL] != null) == (arrays[Mesh.ARRAY_TANGENT] != null)
		sm = ArrayMesh.new()
		sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if keep else 0)
		_split_cache[key] = sm
	return sm


## `m` (one surface) with a LOD chain from the importer's simplifier, in its own vertex format (its compression kept: no new
## pipelines). A baked mesh has none of its pieces' LODs: far off, every piece drew all its triangles, each a pixel or less.
static func with_lods(m: ArrayMesh) -> ArrayMesh:
	if m == null or m.get_surface_count() != 1:
		return m
	var arrays := m.surface_get_arrays(0)
	if arrays.size() < Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_INDEX] == null:
		return m
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if _compressed(m) else 0)
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	return out if out != null and out.get_surface_count() == 1 else m


## Drop the bake's copies of meshes' arrays and the split surfaces (a bake outside the world pass calls this when it is done:
## they were kept for the whole night otherwise). Safe at any time: a later bake reads them again.
static func forget() -> void:
	_arr_cache.clear()
	_split_cache.clear()
	_surf_cache.clear()


## One ArrayMesh from [[Mesh, Transform3D], ...]: each mesh's surface (or its surfaces joined: one material) placed by its
## transform, in the vertex format of the first (null when the pieces' formats differ). Positions go through the transform,
## normals through its inverse transpose, tangents through its basis: the pixels are the instances' own.
static func bake_parts(parts: Array) -> ArrayMesh:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var first: Array = _arrays((parts[0] as Array)[0] as Mesh)
	if first.size() < Mesh.ARRAY_MAX:
		return null
	var has_n: bool = first[Mesh.ARRAY_NORMAL] != null
	var has_t: bool = first[Mesh.ARRAY_TANGENT] != null
	var has_c: bool = first[Mesh.ARRAY_COLOR] != null
	var has_uv: bool = first[Mesh.ARRAY_TEX_UV] != null
	var has_uv2: bool = first[Mesh.ARRAY_TEX_UV2] != null
	for pt: Array in parts:
		var a: Array = _arrays(pt[0] as Mesh)
		if a.size() < Mesh.ARRAY_MAX or a[Mesh.ARRAY_VERTEX] == null:
			return null
		var xf: Transform3D = pt[1]
		var nb := xf.basis.inverse().transposed()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if (a[Mesh.ARRAY_NORMAL] != null) != has_n or (a[Mesh.ARRAY_TANGENT] != null) != has_t or (a[Mesh.ARRAY_COLOR] != null) != has_c \
				or (a[Mesh.ARRAY_TEX_UV] != null) != has_uv or (a[Mesh.ARRAY_TEX_UV2] != null) != has_uv2:
			return null
		var base := pos.size()
		for p in v:
			pos.append(xf * p)
		if has_n:
			for n: Vector3 in a[Mesh.ARRAY_NORMAL]:
				nrm.append((nb * n).normalized())
		if has_t:
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for k in range(0, t.size(), 4):
				var tv := (xf.basis * Vector3(t[k], t[k + 1], t[k + 2])).normalized()
				tan.append_array([tv.x, tv.y, tv.z, t[k + 3] * (1.0 if xf.basis.determinant() >= 0.0 else -1.0)])
		if has_c:
			col.append_array(a[Mesh.ARRAY_COLOR])
		if has_uv:
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
		if has_uv2:
			uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
		var ix: Variant = a[Mesh.ARRAY_INDEX]
		var flip := xf.basis.determinant() < 0.0
		if ix == null:
			for k in range(0, v.size(), 3):
				if flip:
					idx.append_array([base + k, base + k + 2, base + k + 1])
				else:
					idx.append_array([base + k, base + k + 1, base + k + 2])
		else:
			var ii: PackedInt32Array = ix
			for k in range(0, ii.size(), 3):
				if flip:
					idx.append_array([base + ii[k], base + ii[k + 2], base + ii[k + 1]])
				else:
					idx.append_array([base + ii[k], base + ii[k + 1], base + ii[k + 2]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	if has_n:
		arr[Mesh.ARRAY_NORMAL] = nrm
	if has_t:
		arr[Mesh.ARRAY_TANGENT] = tan
	if has_c:
		arr[Mesh.ARRAY_COLOR] = col
	if has_uv:
		arr[Mesh.ARRAY_TEX_UV] = uv
	if has_uv2:
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if _compressed((parts[0] as Array)[0] as Mesh) and has_n == has_t else 0
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return m


## A material whose look does not depend on the instance: opaque (sorted transparency would reorder), no
## billboards, no object-space triplanar, no per-object dither fade; a shader that never reads the node's
## position or matrix, instance uniforms, or alpha.
static func safe_material(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			return false
		if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.grow or b.proximity_fade_enabled:
			return false
		if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar):
			return false
		if b.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER or b.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA:
			return false
		if b.next_pass != null:
			return false
		return true
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null or (m as ShaderMaterial).next_pass != null:
			return false
		if _shader_ok.has(sh):
			return bool(_shader_ok[sh])
		var code := _strip_world(shader_flat(sh))
		if String(sh.resource_path).ends_with("rock_baked.gdshader"):
			code = code.replace("MODEL_NORMAL_MATRIX*NORMAL", "W")        # (the baked normals went through the inverse transpose already)
		var ok := true
		for word in BAD_WORDS:
			if code.contains(word):
				ok = false
				break
		_shader_ok[sh] = ok
		return ok
	return false


static var _flat_cache := {}


## A shader as the compiler sees it for the purposes of the checks here: comments gone, `#include`s (ShaderInclude resources) expanded
## once each, `#ifdef` / `#ifndef` / `#else` blocks resolved against the `#define`s (the weather's master shaders are generated per
## state: COVER_SCISSOR, COVER_TRI_WORLD), spaces dropped. An include that cannot be loaded stays as "#include" (not safe). The
## shaders with includes (the weather cover on every prop: 3,500+ meshes, 24 Nov) were refused wholesale before, for the text of their
## unused branches and includes.
static func shader_flat(sh: Shader) -> String:
	if _flat_cache.has(sh):
		return _flat_cache[sh]
	var out := PackedStringArray()
	_flatten(sh.code, {}, {}, out)
	var flat := "\n".join(out).replace(" ", "").replace("\t", "").replace("\r", "")
	_flat_cache[sh] = flat
	return flat


static var _block_comment: RegEx


static func _flatten(code: String, defs: Dictionary, seen: Dictionary, out: PackedStringArray) -> void:
	if _block_comment == null:
		_block_comment = RegEx.create_from_string("/\\*[\\s\\S]*?\\*/")
	code = _block_comment.sub(code, " ", true)
	var stack: Array = []                         # [parent active, this branch's condition, known]
	var active := true
	for raw: String in code.split("\n"):
		var ci := raw.find("//")
		var q1 := raw.find("\"")
		if ci > q1 and q1 >= 0:                            # a "//" inside a quoted path ("res://...") is not a comment
			var q2 := raw.find("\"", q1 + 1)
			ci = raw.find("//", q2 + 1) if q2 >= 0 else -1
		var t := (raw.substr(0, ci) if ci >= 0 else raw).replace("\t", " ").strip_edges()
		if t.begins_with("#"):
			var parts := t.split(" ", false)
			var d: String = parts[0]
			var nm: String = parts[1] if parts.size() > 1 else ""
			if d == "#ifdef" or d == "#ifndef":
				var cond: bool = defs.has(nm) == (d == "#ifdef")
				stack.append([active, cond, true])
				active = active and cond
			elif d == "#if" or d == "#elif":
				stack.append([active, true, false])      # (not evaluated: both branches count)
			elif d == "#else" and not stack.is_empty():
				var top: Array = stack.back()
				active = bool(top[0]) and (not bool(top[1]) or not bool(top[2]))
			elif d == "#endif" and not stack.is_empty():
				active = bool((stack.pop_back() as Array)[0])
			elif active and d == "#define":
				defs[nm] = true
			elif active and d == "#include":
				var path := t.substr(t.find("\"") + 1)
				path = path.substr(0, path.find("\""))
				if seen.has(path):
					continue
				seen[path] = true
				var inc: Variant = load(path) if ResourceLoader.exists(path) else null
				if inc is ShaderInclude:
					_flatten((inc as ShaderInclude).code, defs, seen, out)
				else:
					out.append("#include")
			continue
		if active:
			out.append(t)


static var _shader_ok := {}
const BAD_WORDS := ["MODEL_MATRIX", "NODE_POSITION", "INSTANCE", "instance uniform", "ALPHA", "MODELVIEW", "MODEL_NORMAL",
	"OBJECT", "#include", "skip_vertex_transform", "world_vertex_coords"]


## A shader's code without the world-space transforms of the vertex and normal (MODEL_MATRIX * vec4(VERTEX, 1.0),
## MODEL_MATRIX * vec4(NORMAL, 0.0)): a merged mesh gives the same world values (its pieces are uniformly
## scaled: uses_model_normal() pieces are checked for that).
static func _strip_world(code: String) -> String:
	var c := code.replace(" ", "")
	c = c.replace("MODEL_MATRIX*vec4(VERTEX,1.0)", "W").replace("MODEL_MATRIX*vec4(NORMAL,0.0)", "W").replace("mat3(MODEL_MATRIX)*NORMAL", "W")
	if c.contains("ALPHA_SCISSOR_THRESHOLD"):
		c = c.replace("ALPHA_SCISSOR_THRESHOLD", "").replace("ALPHA=a.a;", "")   # (an alpha scissor draws opaque: what the standard materials allow)
	return c.replace("instanceuniform", "instance uniform")


## Does the shader take the normal through MODEL_MATRIX (right only under uniform scale)?
static func uses_model_normal(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader != null \
		and (m as ShaderMaterial).shader.code.replace(" ", "").contains("MODEL_MATRIX*vec4(NORMAL,0.0)")


static func _mat_why(m: Material) -> String:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: return "std transparency %d" % b.transparency
		if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED: return "std billboard"
		if b.grow: return "std grow"
		if b.proximity_fade_enabled: return "std proximity"
		if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar): return "std triplanar"
		if b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED: return "std distance fade %d" % b.distance_fade_mode
		if b.next_pass != null: return "std next_pass"
		return "std ?"
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null: return "shader null"
		if (m as ShaderMaterial).next_pass != null: return "shader next_pass"
		var code := _strip_world(shader_flat(sh))
		for word in BAD_WORDS:
			if code.contains(word):
				return "shader %s: %s" % [String(sh.resource_path).get_file(), word]
		return "shader ?"
	return m.get_class()
const CELL := 6.0                   ## ranged pieces merge within a cell this size: each still fades within ~4 m of where it did
const CELL_FAR := 64.0              ## pieces with no range (never fade): only frustum culling coarsens (24 m until the
                                    ## fps pass: Weirford's, the South Marches' and Hearthward's far pieces stood one a cell)
## A fading piece's cell grows with its range (fps pass, 20 Nov: at 6 m the whole Realm's candidates made 2956 -> 2617
## draws): a tenth of its range end, so its fade starts at most about one fade band (FadeGuard: 0.15 of the range) from
## where it did, and it still fades. The near half of a stand-in swap and a stand-in keep CELL: their cuts must meet.
const CELL_K := 0.1
const CELL_MAX := 16.0


static func _cell(mi: MeshInstance3D) -> float:
	if mi.visibility_range_end <= 0.0 and mi.visibility_range_begin <= 0.0:
		return CELL_FAR
	var par := mi.get_parent()
	if mi.visibility_range_begin > 0.0 or mi.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED \
			or (par != null and bool(par.get_meta(&"fade_standin", false))):
		return CELL
	return clampf(mi.visibility_range_end * CELL_K, CELL, CELL_MAX)
const MAX_TRIS := 3000              ## a heavier mesh keeps its own draw (and its LODs)
const MAX_TRIS_ROCK := 1500         ## the rock library's meshes carry authored LODs the merged mesh does not: only the small ones join


static func _tri_cap(mi: MeshInstance3D) -> int:
	var m := mat_of(mi)
	return MAX_TRIS_ROCK if _rock_material(m) else MAX_TRIS


static func _rock_material(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader != null and String((m as ShaderMaterial).shader.resource_path).ends_with("rock_baked.gdshader")


## The world pass (Atmosphere.post_build, after ranges and shadows are final): under each of `roots`, every
## eligible mesh is merged with its neighbours by material, shadow, range, layers and cell. A mesh any script
## holds (a property, an array or dictionary in one) or that is in a group is left as it is: something
## may move, hide or swap it. Returns [meshes before, draws after].
## Across parents (16 Nov, frame pacing): a mesh's group is not its parent but its ANCHOR, the first ancestor a
## script could touch. From the parent it climbs through plain Node3Ds (no script, no group, no meta, held by no
## script, visible) and stops at the first that is not one, or at the merge root. The merged mesh hangs under the
## anchor, so whatever moves, hides or frees the anchor (an Area streamed out, a door, a quest prop's holder)
## still moves, hides or frees it; the plain nodes in between are only containers no script reaches. Per parent the
## pass made 3,156 meshes into 2,971 draws; across parents 3,029 into 2,771 (16 Nov). With no hierarchy limit at all
## the same meshes would make 2,693 (`--merge-why` prints this ceiling): the rest differ by material, range or cell.
## Spread over frames (19 Nov): the pass ran in one frame, 850 ms under the loading cover (the bar froze) and a
## 120-140 ms frame ~6 s in wherever the night runs without the cover (the harnesses); now it yields whenever a
## frame's share (SLICE_US) is spent. Callers await it.
const SLICE_US := 2000
const SLICE_COVER_US := 24000         ## under the loading screen


## The slice a frame's work may take: big under the loading screen (its frames are hidden), small in play.
static func _slice(tree: SceneTree) -> int:
	return SLICE_COVER_US if tree.get_first_node_in_group(&"loading_screen") != null else SLICE_US


static func merge_world(root: Node, roots: Array) -> Vector2i:
	var tree := root.get_tree()
	var slice := Time.get_ticks_usec()
	var cands := {}
	var multi := {}                                   # candidates of several surfaces: split into one mesh a surface
	var root_ids := {}
	for rn: String in roots:
		var r := root.get_node_or_null(rn)
		if r == null:
			continue
		root_ids[r.get_instance_id()] = true
		for n in r.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var split := not _eligible(mi, true) and _splittable(mi)
			if not (split or _eligible(mi, true)) or mi.get_parent() is not Node3D or not _plain_groups(mi) or mi.get_meta_list().has(&"far_detail"):
				continue
			if _tris(mi.mesh) > _tri_cap(mi) or not mi.is_visible_in_tree():
				continue
			cands[mi.get_instance_id()] = mi
			if split:
				multi[mi.get_instance_id()] = true
	if "--merge-why" in OS.get_cmdline_user_args():
		var why := {}
		for rn: String in roots:
			var r := root.get_node_or_null(rn)
			if r == null:
				continue
			for n in r.find_children("*", "MeshInstance3D", true, false):
				var w := _why(n as MeshInstance3D)
				why[w] = int(why.get(w, 0)) + 1
		print("MERGE why: ", why)
	if cands.is_empty():
		return Vector2i.ZERO
	var n0 := cands.size()
	var held := {}
	await tree.process_frame
	await _drop_held(root.get_tree().root, cands, held)
	await tree.process_frame
	slice = Time.get_ticks_usec()
	for id: int in cands.keys():
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree() or (c as Node).get_parent() == null:
			cands.erase(id)                           # (freed or taken out while the pass waited a frame)
	_drop_animated(root, roots, cands, held)
	var meshes := {}
	for id: int in cands:
		meshes[(cands[id] as MeshInstance3D).mesh] = true
	await prefetch(tree, meshes.keys())
	for id: int in cands.keys():
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree() or (c as Node).get_parent() == null:
			cands.erase(id)                           # (freed or taken out while the renderer answered)
	if "--merge-why" in OS.get_cmdline_user_args():
		print("MERGE held by scripts: %d of %d" % [n0 - cands.size(), n0])
	var n_split := 0
	for id: int in multi:
		if not cands.has(id):
			continue                                  # (held, animated or freed: left whole)
		var mi := cands[id] as MeshInstance3D
		cands.erase(id)
		for piece in _split_surfaces(mi):
			cands[piece.get_instance_id()] = piece
		n_split += 1
	if "--merge-why" in OS.get_cmdline_user_args():
		print("MERGE split %d props of several surfaces into one mesh a surface" % n_split)
	var across := not ("--merge-per-parent" in OS.get_cmdline_user_args())   # A/B: the old per-parent grouping
	var anchors := {}                                 # parent id -> anchor (climbed once per parent)
	var groups := {}
	for id: int in cands:
		var mi := cands[id] as MeshInstance3D
		var par := mi.get_parent() as Node3D
		var anchor: Node3D = par
		if across:
			var pid := par.get_instance_id()
			if not anchors.has(pid):
				anchors[pid] = _anchor(par, root_ids, held)
			anchor = anchors[pid]
		var gc := mi.global_transform * mi.mesh.get_aabb().get_center()
		var cs := _cell(mi)
		var cell := Vector3i(floori(gc.x / cs), floori(gc.y / cs), floori(gc.z / cs))
		var key := "%d|%s|%s|%.1f" % [anchor.get_instance_id(), _key(mi), cell, cs]
		if not groups.has(key):
			groups[key] = [anchor]
		groups[key].append(mi)
	if "--merge-why" in OS.get_cmdline_user_args():
		var free_keys := {}                           # the ceiling: every candidate grouped by key and cell alone
		var stops := {}                               # where climbs stopped, by reason
		for id: int in cands:
			var mi := cands[id] as MeshInstance3D
			var gc := mi.global_transform * mi.mesh.get_aabb().get_center()
			var cs := _cell(mi)
			free_keys["%s|%s|%.1f" % [_key(mi), Vector3i(floori(gc.x / cs), floori(gc.y / cs), floori(gc.z / cs)), cs]] = true
		for pid: int in anchors:
			var a := anchors[pid] as Node3D
			var why := "merge root" if root_ids.has(a.get_instance_id()) else ("held" if held.has(a.get_instance_id()) else \
				("script " + String((a.get_script() as Script).resource_path).get_file() if a.get_script() != null else \
				("class " + a.get_class() if a.get_class() != "Node3D" else ("groups" if not a.get_groups().is_empty() else \
				("meta " + str(a.get_meta_list().slice(0, 2)) if not a.get_meta_list().is_empty() else ("hidden" if not a.visible else "?"))))))
			stops[why] = int(stops.get(why, 0)) + 1
		var top := stops.keys()
		top.sort_custom(func(x: Variant, y: Variant) -> bool: return int(stops[x]) > int(stops[y]))
		var parts := PackedStringArray()
		for k: Variant in top.slice(0, 14):
			parts.append("%s %d" % [k, stops[k]])
		print("MERGE ceiling (no anchors): %d candidates -> %d draws; groups by anchor: %d; climbs stop at: %s" % [cands.size(), free_keys.size(), groups.size(), ", ".join(parts)])
	var before := 0
	var after := 0
	var climbed := 0
	for key: String in groups:
		if Time.get_ticks_usec() - slice > _slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
		var list: Array = (groups[key] as Array).slice(1)
		var parent := (groups[key] as Array)[0] as Node3D
		if not is_instance_valid(parent) or not parent.is_inside_tree() or list.any(func(m: Variant) -> bool: return not is_instance_valid(m) or not (m as Node).is_inside_tree()):
			before += list.size()
			after += list.size()
			continue                                  # (a frame passed: something freed or moved a piece of this group)
		before += list.size()
		if list.size() < 2 and (list[0] as MeshInstance3D).mesh.get_surface_count() < 2:
			after += 1
			continue
		var inv := parent.global_transform.affine_inverse()
		var ctr := Vector3.ZERO
		for mi: MeshInstance3D in list:
			ctr += inv * (mi.global_transform * mi.mesh.get_aabb().get_center())
			if mi.get_parent() != parent:
				climbed += 1
		ctr /= float(list.size())
		var origin := Transform3D(Basis.IDENTITY, ctr)
		var mesh := bake(list, parent, origin)
		if mesh == null:
			after += list.size()
			continue
		var first := list[0] as MeshInstance3D
		var out := MeshInstance3D.new()
		out.name = _plural(String(first.name))
		out.mesh = mesh
		out.transform = origin
		out.material_override = mat_of(first)
		out.cast_shadow = first.cast_shadow
		out.layers = first.layers
		out.gi_mode = first.gi_mode
		out.lod_bias = first.lod_bias
		out.visibility_range_begin = first.visibility_range_begin
		out.visibility_range_begin_margin = first.visibility_range_begin_margin
		out.visibility_range_end = first.visibility_range_end
		out.visibility_range_end_margin = first.visibility_range_end_margin
		out.visibility_range_fade_mode = first.visibility_range_fade_mode
		out.extra_cull_margin = first.extra_cull_margin
		out.ignore_occlusion_culling = first.ignore_occlusion_culling
		for m in first.get_meta_list():
			out.set_meta(m, first.get_meta(m))       # the fade guard's range_k / fade_orig: already applied
		out.set_meta(&"merged", list.size())
		for mi: MeshInstance3D in list:
			if mi.get_child_count() > 0:
				_hollow(mi)
				continue
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		parent.add_child(out)
		after += 1
	if "--merge-why" in OS.get_cmdline_user_args():
		print("MERGE across parents: %d meshes joined a group under an ancestor" % climbed)
	# the pass's caches go with it: every merged piece's vertex arrays, keyed by the piece's Mesh, were kept for the
	# whole night (a copy nothing reads again, and meshes held past the renderer at quit); merge_children refills them
	_arr_cache.clear()
	_shader_ok.clear()
	_split_cache.clear()
	_surf_cache.clear()                               # (and the read-ahead: prefetch)
	return Vector2i(before, after)


## An AnimationPlayer / AnimationTree moves nodes by path: every mesh under its root node stays as it is, and that
## root stops any climb (a windlass, a bell, a lift built from a glTF with its clips).
static func _drop_animated(root: Node, roots: Array, cands: Dictionary, held: Dictionary) -> void:
	for rn: String in roots:
		var r := root.get_node_or_null(rn)
		if r == null:
			continue
		for a in r.find_children("*", "AnimationMixer", true, false):
			var top := (a as AnimationMixer).get_node_or_null((a as AnimationMixer).root_node)
			if top == null:
				top = a.get_parent()
			if top == null:
				continue
			held[top.get_instance_id()] = true
			for m in top.find_children("*", "MeshInstance3D", true, false):
				cands.erase(m.get_instance_id())


## The node a mesh under `par` merges under: climb from `par` while the node is a plain container (exactly a
## Node3D, no script, no group, no meta, visible, held by no script) and not a merge root; stop at the first node
## that is not, which is where the merged mesh goes.
static func _anchor(par: Node3D, root_ids: Dictionary, held: Dictionary) -> Node3D:
	var n: Node3D = par
	while _plain_node(n) and not root_ids.has(n.get_instance_id()) and not held.has(n.get_instance_id()):
		var up := n.get_parent() as Node3D
		if up == null or not _uniform(up):
			break                                     # (a shader turning normals by MODEL_MATRIX is right only under uniform scale)
		n = up
	return n


static func _uniform(n: Node3D) -> bool:
	var sc := n.global_basis.get_scale()
	return is_equal_approx(sc.x, sc.y) and is_equal_approx(sc.y, sc.z)


static func _plain_node(n: Node3D) -> bool:
	return n.get_class() == "Node3D" and n.get_script() == null and n.visible and n.get_groups().is_empty() \
		and n.get_meta_list().is_empty()


static func _why(mi: MeshInstance3D) -> String:
	if mi.mesh == null: return "no mesh"
	if mi.get_script() != null: return "script"
	if mi.get_child_count() > 0 and not _only_bodies(mi): return "children"
	if not mi.visible: return "hidden"
	if mi.mesh.get_surface_count() != 1 and not _one_material(mi): return "split" if _splittable(mi) else "surfaces"
	var mat := mat_of(mi)
	if mat == null: return "no material"
	if not safe_material(mat): return "material " + _mat_why(mat)
	if not _plain_groups(mi): return "groups " + str(mi.get_groups())
	if _tris(mi.mesh) > _tri_cap(mi): return "tris"
	if not _eligible(mi, true): return "other"
	return "ok"


## Only the render passes' own groups (a mesh some system finds by group is left as it is).
static func _plain_groups(mi: Node) -> bool:
	for g in mi.get_groups():
		if not String(g).begins_with("cull_"):
			return false
	return true


static func _tris(m: Mesh) -> int:
	var am := m as ArrayMesh
	if am == null:
		return 0                                  # a primitive (box, sphere): small
	var t := 0
	for si in am.get_surface_count():
		var n := am.surface_get_array_index_len(si)
		t += (n if n > 0 else am.surface_get_array_len(si)) / 3
	return t


## Candidates some script holds are not merged: every scripted node's own variables (an Object, or one in
## an Array / Dictionary, two levels deep).
static func _drop_held(top: Node, cands: Dictionary, held := {}) -> void:
	var by := {}
	var vars_of := {}                                 # Script -> the names of its variables that can hold an Object
	var tree := top.get_tree()
	var slice := Time.get_ticks_usec()
	for n in top.find_children("*", "", true, false):
		if Time.get_ticks_usec() - slice > _slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
		if not is_instance_valid(n):
			continue
		var sc: Variant = n.get_script()
		if sc == null or String(n.name) == "FadeGuard":
			continue                                  # (the fade guard tracks every instance; a freed one leaves it)
		if not vars_of.has(sc):
			vars_of[sc] = _object_vars(n)
		var before := cands.size()
		for v: StringName in vars_of[sc]:
			_drop_in(n.get(v), cands, 0, held)
		if before != cands.size():
			var k := String((n.get_script() as Script).resource_path).get_file()
			by[k] = int(by.get(k, 0)) + before - cands.size()
	if "--merge-why" in OS.get_cmdline_user_args():
		print("MERGE held by: ", by)


## A script's variables that can hold an Object (untyped, Object, Array, Dictionary), looked up once per script:
## the scan used to walk every scripted node's whole property list (~1.4 s of the post-build pass, perf critique
## 16 Nov); ints, floats, strings, vectors and packed arrays can hold no mesh.
static func _object_vars(n: Node) -> Array[StringName]:
	var out: Array[StringName] = []
	# the script's own list (its variables and its bases'): the node's whole list also asked the renderer for a mesh's or a
	# canvas item's instance uniforms, a wait for the render thread on its own thread (22 Nov)
	var sc := n.get_script() as Script
	for p in (sc.get_script_property_list() if sc != null else n.get_property_list()):
		if not (int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var t := int(p.type)
		if t == TYPE_NIL or t == TYPE_OBJECT or t == TYPE_ARRAY or t == TYPE_DICTIONARY:
			out.append(StringName(p.name))
	return out


static func _drop_in(v: Variant, cands: Dictionary, depth: int, held: Dictionary) -> void:
	# typeof + is_instance_valid(Variant): `v is Object` / cast on a freed instance errors
	match typeof(v):
		TYPE_OBJECT:
			if is_instance_valid(v):
				var id := (v as Object).get_instance_id()
				cands.erase(id)
				held[id] = true                       # a held container stops a mesh's climb (_anchor)
		TYPE_ARRAY:
			if depth < 2:
				for e: Variant in (v as Array):
					_drop_in(e, cands, depth + 1, held)
		TYPE_DICTIONARY:
			if depth < 2:
				var d: Dictionary = v
				for k: Variant in d:
					_drop_in(k, cands, depth + 1, held)
					_drop_in(d[k], cands, depth + 1, held)
