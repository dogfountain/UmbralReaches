extends RefCounted
## MeshMerge.merge_world again from a stored plan (core/world/post_cache.gd).
## Load by path: load("res://core/util/merge_replay.gd").run(root, plan)

const MeshMerge := preload("res://core/util/mesh_merge.gd")
const PostCache := preload("res://core/world/post_cache.gd")


## The pass again from a stored plan: the places are all found and checked before anything changes (null: the
## plan does not fit this tree, the pass runs in full), then the sources are cut into the pieces that stay, and each group's
## stored arrays become its mesh. No scan of the tree, no read of a mesh from the renderer, no bake.
static func run(root: Node, plan: Dictionary) -> Variant:
	var tree := root.get_tree()
	var srcs: Array = plan["src"]
	var nodes: Array = []
	for rec: Dictionary in srcs:
		var n := PostCache.resolve(root, rec["p"]) as MeshInstance3D
		if n == null or not (n.mesh is ArrayMesh) or n.mesh.get_surface_count() != int(rec["ns"]) or PostCache.mesh_sig(n.mesh) != int(rec["sig"]) \
				or n.get_script() != null or not n.visible or n.get_child_count() > 0 or not n.is_inside_tree():
			print("MERGE replay refused: source %d does not fit" % nodes.size())
			return null
		nodes.append(n)
	var grp: Array = plan["grp"]
	var found: Array = []                              # per group: [anchor, members] or null
	var skipped := 0
	for g: Dictionary in grp:
		var anchor := PostCache.resolve(root, g["a"]) as Node3D
		var ok := anchor != null and anchor.is_inside_tree()
		var virt := false
		var mem: Array = []
		var m_ips: Array = g["m"]
		var sgs: Array = g["sg"]
		for k in m_ips.size():
			var d: Variant = m_ips[k]
			if d is Vector2i:
				virt = true
				mem.append(d)
				continue
			if not ok:
				continue
			var mi := PostCache.resolve(root, d) as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.visible or mi.get_script() != null or not mi.is_inside_tree() \
					or (mi.get_child_count() > 0 and not MeshMerge._only_bodies(mi)) or PostCache.mesh_sig(mi.mesh) != int(sgs[k]):
				ok = false
				continue
			mem.append(mi)
		if not ok:
			if virt:
				print("MERGE replay refused: a group with split pieces does not fit")
				return null
			skipped += 1
			found.append(null)
			continue
		found.append([anchor, mem])
	if skipped > int(grp.size() * PostCache.MAX_BAD):
		print("MERGE replay refused: %d of %d groups do not fit" % [skipped, grp.size()])
		return null
	var lo_chk: Dictionary = plan["lo_arr"]
	for lk2: Variant in lo_chk:
		if not (lo_chk[lk2] is Array):
			print("MERGE replay refused: a piece's arrays are missing")
			return null
	# the sources go; the pieces that were left standing take their place at the end of the parent, as the split left them
	var lo_by_src := {}
	for e: Array in plan["lo"]:
		if not lo_by_src.has(int(e[0])):
			lo_by_src[int(e[0])] = []
		(lo_by_src[int(e[0])] as Array).append(int(e[1]))
	var lo_arr: Dictionary = plan["lo_arr"]
	# (30 Nov: a piece whose arrays the plan lacks was found only after earlier sources had already left the tree)
	for k2: int in lo_by_src:
		for si2: int in lo_by_src[k2]:
			if k2 < 0 or k2 >= nodes.size() or not lo_arr.has("%d|%d" % [int(srcs[k2]["mk"]), si2]):
				print("MERGE replay refused: a piece's arrays are missing")
				return null
	var sm_made := {}
	for k in nodes.size():
		var src := nodes[k] as MeshInstance3D
		var par := src.get_parent()
		for si: int in lo_by_src.get(k, []):
			var lk := "%d|%d" % [int(srcs[k]["mk"]), si]
			var sm: ArrayMesh = sm_made.get(lk)
			if sm == null:
				sm = surface_copy(src.mesh as ArrayMesh, si, lo_arr[lk])
				sm_made[lk] = sm
			par.add_child(piece(src, si, sm))
		par.remove_child(src)                          # (freed at the end: a group's name and ranges come from it until then)
	var slice := Time.get_ticks_usec()
	for gi in grp.size():
		if found[gi] == null:
			continue
		if Time.get_ticks_usec() - slice > MeshMerge._replay_slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
		var g: Dictionary = grp[gi]
		var anchor := (found[gi] as Array)[0] as Node3D
		var mem: Array = (found[gi] as Array)[1]
		if not is_instance_valid(anchor) or not anchor.is_inside_tree():
			continue
		var d0: Variant = mem[0]
		var first: MeshInstance3D
		var nm: String
		var mat: Material
		if d0 is Vector2i:
			first = nodes[(d0 as Vector2i).x]
			nm = "%s_s%d" % [first.name, (d0 as Vector2i).y]
			mat = MeshMerge._surface_mat(first, (d0 as Vector2i).y)
		else:
			first = d0
			nm = String(first.name)
			mat = MeshMerge.mat_of(first)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g["arr"], [], {}, int(g["fl"]))
		var out := make_out(first, MeshMerge._plural(nm), mat, mesh, Transform3D(Basis.IDENTITY, g["o"]), mem.size())
		for m: Variant in mem:
			if m is Vector2i:
				continue
			var mi := m as MeshInstance3D
			if not is_instance_valid(mi) or not mi.is_inside_tree():
				continue
			if mi.get_child_count() > 0:
				MeshMerge._hollow(mi)
				continue
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		anchor.add_child(out)
	for n: Variant in nodes:
		(n as Node).queue_free()
	MeshMerge._arr_cache.clear()
	MeshMerge._shader_ok.clear()
	MeshMerge._split_cache.clear()
	MeshMerge._split_of.clear()
	MeshMerge._surf_cache.clear()
	return plan["ret"]


## The merged mesh's node: `first`'s ranges, flags and metas, the material `mat`, named `name`, `count` pieces in one. Not added yet.
static func make_out(first: MeshInstance3D, name: String, mat: Material, mesh: ArrayMesh, origin: Transform3D, count: int) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = name
	out.mesh = mesh
	out.transform = origin
	out.material_override = mat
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
		out.set_meta(m, first.get_meta(m))           # the fade guard's range_k / fade_orig: already applied
	out.set_meta(&"merged", count)
	return out


## Surface `si` of `am` as a mesh of its own from `arrays` (its attribute compression kept when it can be: see _splittable).
static func surface_copy(am: ArrayMesh, si: int, arrays: Array) -> ArrayMesh:
	var fmt := am.surface_get_format(si)
	var keep := (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0 and (arrays[Mesh.ARRAY_NORMAL] != null) == (arrays[Mesh.ARRAY_TANGENT] != null)
	var sm := ArrayMesh.new()
	sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if keep else 0)
	return sm


## The piece of `mi` that draws surface `si` (`sm`): a sibling in the same place, with the same ranges, flags, metas and groups.
static func piece(mi: MeshInstance3D, si: int, sm: ArrayMesh) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.name = "%s_s%d" % [mi.name, si]
	p.mesh = sm
	p.material_override = MeshMerge._surface_mat(mi, si)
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
	return p


## The stored plan of this night's merge applied, or null (a miss, or a plan that does not fit: the pass runs in full).
static func attempt(root: Node) -> Variant:
	var plan := PostCache.load_plan("merge")
	if plan.is_empty():
		PostCache.note("merge", "miss")
		return null
	var tr := Time.get_ticks_usec()
	var got: Variant = await run(root, plan)
	PostCache.note("merge", "hit" if got is Vector2i else "refused")
	if got is Vector2i:
		PostCache.ms["merge replay"] = (Time.get_ticks_usec() - tr) / 1000
	return got


## The mesh of a bake's [arrays, flags] (null for []).
static func mesh_of(baked: Array) -> ArrayMesh:
	if baked.is_empty():
		return null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, baked[0], [], {}, int(baked[1]))
	return m
