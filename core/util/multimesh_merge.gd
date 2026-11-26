extends RefCounted
## MultiMeshes merged like the meshes (core/util/mesh_merge.gd), after them, in the same post-build pass
## (Atmosphere.post_build). Load by path (no class_name): const MultiMeshMerge := preload("res://core/util/multimesh_merge.gd")

const MeshMerge := preload("res://core/util/mesh_merge.gd")
const PostCache := preload("res://core/world/post_cache.gd")

## Metas a batch may carry and still merge (the render passes' and the build's own notes, done with by now).
const MM_METAS := {&"site_owned": true, &"range_k": true, &"fade_orig": true, &"chunked": true}


## MultiMeshes merged like the meshes (the CPU pass of 21 Nov: the places' batches of one prop, a stone or two each, a draw
## apiece): under `roots`, batches of one mesh that share the material, shadow, layers, range and fade, flags and instance
## format, whose boxes' centres fall in one cell (the meshes' rule: a fading batch's cell grows with its range, so it
## fades within about one band of where it did; one with no range CELL_FAR) and whose spread is within two cells, become
## one batch under their anchor: the same instances in the same places, one draw. Left alone as the meshes are: a script,
## children, a group the game looks up, a live pool, held by a script, animated, hidden; and instance uniforms, a custom
## box, a visible count of its own, a meta the game reads. Spread over frames. Returns [batches before, after].
static func merge(root: Node, roots: Array) -> Vector2i:
	var tree := root.get_tree()
	if PostCache.active:
		var plan := PostCache.load_plan("multimesh")
		if plan.is_empty():
			PostCache.note("multimesh", "miss")
		else:
			var tr := Time.get_ticks_usec()
			var got: Variant = await _replay(root, plan)
			if got is Vector2i:
				PostCache.note("multimesh", "hit")
				PostCache.ms["multimesh replay"] = (Time.get_ticks_usec() - tr) / 1000
				return got
			PostCache.note("multimesh", "refused")
	var recording := PostCache.active
	var slice := Time.get_ticks_usec()
	var cands := {}
	var root_ids := {}
	for rn: String in roots:
		var r := root.get_node_or_null(rn)
		if r == null:
			continue
		root_ids[r.get_instance_id()] = true
		for n in r.find_children("*", "MultiMeshInstance3D", true, false):
			if _mm_fit(n as MultiMeshInstance3D):
				cands[n.get_instance_id()] = n
	if cands.size() < 2:
		return Vector2i(cands.size(), cands.size())
	var ip0 := {}                                     # recording: where every candidate and the containers above one stand now
	if recording:
		PostCache.snapshot(cands, root, ip0)
	var held := {}
	await tree.process_frame
	await MeshMerge._drop_held(tree.root, cands, held)
	MeshMerge._drop_animated(root, roots, cands, held)
	await tree.process_frame
	# every batch's box, and the instances of each that could merge (when the build kept no cpu_buffer), read on the render
	# thread in one call: asked from here each waited for the renderer when it runs on its own thread (core/util/render_read.gd)
	var asks: Array = []
	var ask_ids: Array = []
	for id: int in cands.keys():
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree():
			continue
		var cm := c as MultiMeshInstance3D
		ask_ids.append(id)
		asks.append([cm.multimesh.get_rid(), cm.global_transform, _mm_cell(cm) * 2.0, cm.multimesh.has_meta("cpu_buffer")])
	var got: Variant = await RenderRead.run(tree, func() -> Array:
		var out: Array = []
		for q: Array in asks:
			var bx := RenderingServer.multimesh_get_aabb(q[0])
			var wb: AABB = (q[1] as Transform3D) * bx
			var fits := maxf(wb.size.x, wb.size.z) <= float(q[2])
			out.append([bx, RenderingServer.multimesh_get_buffer(q[0]) if fits and not bool(q[3]) else PackedFloat32Array()])
		return out)
	if not is_instance_valid(root):
		return Vector2i.ZERO
	var boxes := {}                                   # instance id -> the batch's own box
	var bufs := {}                                    # instance id -> its buffer as read
	if got is Array and (got as Array).size() == ask_ids.size():
		for k in ask_ids.size():
			var ans: Array = (got as Array)[k]
			boxes[ask_ids[k]] = ans[0]
			if not (ans[1] as PackedFloat32Array).is_empty():
				bufs[ask_ids[k]] = ans[1]
	slice = Time.get_ticks_usec()
	var anchors := {}
	var groups := {}
	for id: int in cands.keys():
		var c: Variant = cands[id]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree():
			continue
		var mmi := c as MultiMeshInstance3D
		var par := mmi.get_parent() as Node3D
		if par == null:
			continue
		var pid := par.get_instance_id()
		if not anchors.has(pid):
			anchors[pid] = MeshMerge._anchor(par, root_ids, held)
		var anchor: Node3D = anchors[pid]
		var own: AABB = boxes[id] if boxes.has(id) else mmi.multimesh.get_aabb()
		var box := mmi.global_transform * own
		var cs := _mm_cell(mmi)
		if maxf(box.size.x, box.size.z) > cs * 2.0:
			continue                                  # (a batch spread wider than two cells keeps its own box)
		var gc := box.get_center()
		var key := "%d|%s|%s|%.1f" % [anchor.get_instance_id(), _mm_key(mmi), Vector3i(floori(gc.x / cs), floori(gc.y / cs), floori(gc.z / cs)), cs]
		if not groups.has(key):
			groups[key] = [anchor]
		groups[key].append(mmi)
	var rec_groups: Array = []
	var before := 0
	var after := 0
	for key: String in groups:
		if Time.get_ticks_usec() - slice > MeshMerge._slice(tree):
			await tree.process_frame
			slice = Time.get_ticks_usec()
		var list: Array = (groups[key] as Array).slice(1)
		var parent := (groups[key] as Array)[0] as Node3D
		before += list.size()
		if list.size() < 2 or not is_instance_valid(parent) or list.any(func(m: Variant) -> bool: return not is_instance_valid(m) or not (m as Node).is_inside_tree()):
			after += list.size()
			continue
		var first := list[0] as MultiMeshInstance3D
		var src := first.multimesh
		var ctr := Vector3.ZERO
		var inv_p := parent.global_transform.affine_inverse()
		for m: MultiMeshInstance3D in list:
			var mid := m.get_instance_id()
			var mbox: AABB = boxes[mid] if boxes.has(mid) else m.multimesh.get_aabb()
			ctr += inv_p * (m.global_transform * mbox.get_center())
		ctr /= float(list.size())
		var origin := Transform3D(Basis.IDENTITY, ctr)
		var to_out := (parent.global_transform * origin).affine_inverse()
		var stride := 12 + (4 if src.use_colors else 0) + (4 if src.use_custom_data else 0)
		var srcs: Array = []                            # [buffer, instances, the batch's place in the merged one]
		var count := 0
		for m: MultiMeshInstance3D in list:
			var mm := m.multimesh
			var b: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") \
				else (bufs[m.get_instance_id()] if bufs.has(m.get_instance_id()) else mm.buffer)
			var n := mini(mm.instance_count, b.size() / stride)
			srcs.append([b, n, to_out * m.global_transform])
			count += n
		var buf := PackedFloat32Array()
		buf.resize(count * stride)                      # (filled in place: no growing, no temporary arrays a transform)
		var w := 0
		for sr: Array in srcs:
			var b: PackedFloat32Array = sr[0]
			var rel: Transform3D = sr[2]
			for i in int(sr[1]):
				var o := i * stride
				var xf := rel * Transform3D(Basis(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]),
					Vector3(b[o + 2], b[o + 6], b[o + 10])), Vector3(b[o + 3], b[o + 7], b[o + 11]))
				buf[w] = xf.basis.x.x
				buf[w + 1] = xf.basis.y.x
				buf[w + 2] = xf.basis.z.x
				buf[w + 3] = xf.origin.x
				buf[w + 4] = xf.basis.x.y
				buf[w + 5] = xf.basis.y.y
				buf[w + 6] = xf.basis.z.y
				buf[w + 7] = xf.origin.y
				buf[w + 8] = xf.basis.x.z
				buf[w + 9] = xf.basis.y.z
				buf[w + 10] = xf.basis.z.z
				buf[w + 11] = xf.origin.z
				for j in range(12, stride):
					buf[w + j] = b[o + j]
				w += stride
		if recording and ip0.has(parent.get_instance_id()):
			var mp: Array = []
			var sg: Array = []
			for m: MultiMeshInstance3D in list:
				mp.append(ip0.get(m.get_instance_id(), PackedInt32Array()))
				sg.append(sig(m))
			rec_groups.append({"a": ip0[parent.get_instance_id()], "m": mp, "sg": sg, "o": ctr, "buf": buf, "count": count})
		_emit(first, parent, list, origin, count, buf)
		after += 1
	if recording:
		PostCache.save_plan("multimesh", {"grp": rec_groups, "ret": Vector2i(before, after)})
	return Vector2i(before, after)



## The merged batch of `list` under `parent`: `first`'s material, ranges, flags, groups and metas, `buf` its instances (`count` of them).
## The batches it is made of go.
static func _emit(first: MultiMeshInstance3D, parent: Node3D, list: Array, origin: Transform3D, count: int, buf: PackedFloat32Array) -> void:
	var src := first.multimesh
	var out_mm := MultiMesh.new()
	out_mm.transform_format = MultiMesh.TRANSFORM_3D
	out_mm.use_colors = src.use_colors
	out_mm.use_custom_data = src.use_custom_data
	out_mm.mesh = src.mesh
	out_mm.instance_count = count
	out_mm.buffer = buf
	out_mm.set_meta("cpu_buffer", buf)              # (what reads it later reads this, not the renderer)
	var out := MultiMeshInstance3D.new()
	out.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (umbral-donts)
	out.name = MeshMerge._plural(String(first.name))
	out.multimesh = out_mm
	out.transform = origin
	out.material_override = first.material_override
	out.material_overlay = first.material_overlay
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
	out.transparency = first.transparency
	for m in first.get_meta_list():
		out.set_meta(m, first.get_meta(m))       # the fade guard's range_k / fade_orig: already applied
	out.set_meta(&"merged", list.size())
	for g in first.get_groups():
		out.add_to_group(g)
	for m: MultiMeshInstance3D in list:
		m.get_parent().remove_child(m)
		m.queue_free()
	parent.add_child(out)


## A batch's cheap identity for a plan's check: its instances, mesh and vertex format.
static func sig(m: MultiMeshInstance3D) -> int:
	var mm := m.multimesh
	return hash([mm.instance_count, PostCache.mesh_sig(mm.mesh), mm.use_colors, mm.use_custom_data, m.get_class()])



## The pass again from a stored plan (post_cache.gd; mesh_merge.gd _replay): each stored group's batches found by their place and
## checked, merged into the stored instances. A group any of whose batches does not fit is left as it is.
static func _replay(root: Node, plan: Dictionary) -> Variant:
	var tree := root.get_tree()
	var grp: Array = plan["grp"]
	var found: Array = []
	var skipped := 0
	for g: Dictionary in grp:
		var anchor := PostCache.resolve(root, g["a"]) as Node3D
		var ok := anchor != null and anchor.is_inside_tree()
		var mem: Array = []
		var sgs: Array = g["sg"]
		var ips: Array = g["m"]
		for k in ips.size():
			if not ok:
				break
			var m := PostCache.resolve(root, ips[k]) as MultiMeshInstance3D
			if m == null or not _mm_fit(m) or sig(m) != int(sgs[k]):
				ok = false
				break
			mem.append(m)
		if not ok:
			skipped += 1
			found.append(null)
		else:
			found.append([anchor, mem])
	if skipped > int(grp.size() * PostCache.MAX_BAD):
		print("MULTIMESH replay refused: %d of %d groups do not fit" % [skipped, grp.size()])
		return null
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
		if not is_instance_valid(anchor) or not anchor.is_inside_tree() or mem.any(func(m: Variant) -> bool: return not is_instance_valid(m) or not (m as Node).is_inside_tree()):
			continue
		_emit(mem[0] as MultiMeshInstance3D, anchor, mem, Transform3D(Basis.IDENTITY, g["o"]), int(g["count"]), g["buf"])
	return plan["ret"]



static func _mm_fit(mmi: MultiMeshInstance3D) -> bool:
	if mmi == null or mmi.get_class() != "MultiMeshInstance3D" or mmi.get_script() != null or mmi.get_child_count() > 0:
		return false
	if String(mmi.name).contains("_cell_"):
		return false                                  # (a cell the render pass cut on purpose: its culling, an area's occlusion)
	if not mmi.is_visible_in_tree() or not _plain_groups_build(mmi) or mmi.get_parent() is not Node3D or mmi.transparency > 0.0:
		return false                                  # (an instance transparency draws blended: sorted as one, it would change)
	for m in mmi.get_meta_list():
		if not MM_METAS.has(m):
			return false
	var mm := mmi.multimesh
	if mm == null or mm.mesh == null or mm.instance_count < 1 or mm.visible_instance_count != -1 \
			or mm.transform_format != MultiMesh.TRANSFORM_3D or mm.custom_aabb.size != Vector3.ZERO or mmi.custom_aabb.size != Vector3.ZERO:
		return false
	if mmi.material_overlay != null:
		return false
	if mmi.material_override != null:
		return _mm_material_ok(mmi.material_override)
	for s in mm.mesh.get_surface_count():
		if not _mm_material_ok(mm.mesh.surface_get_material(s)):
			return false
	return true


const MM_BAD_WORDS := ["NODE_POSITION", "INSTANCE_ID", "instance uniform", "ALPHA", "OBJECT", "#include"]


## A material a merged batch draws the same: every instance's MODEL_MATRIX is the product it was (the batch's place times
## the instance's), but the node's own position moves (NODE_POSITION, an object-dither fade), the instance index changes
## (INSTANCE_ID hashes) and a blended material would sort against its neighbours as one.
static func _mm_material_ok(m: Material) -> bool:
	var cur := m
	var depth := 0
	while cur != null and depth < 4:
		if cur is BaseMaterial3D:
			var b := cur as BaseMaterial3D
			if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR \
					and b.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				return false
			if b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED:
				return false
		elif cur is ShaderMaterial:
			var sh := (cur as ShaderMaterial).shader
			if sh == null:
				return false
			var code := MeshMerge.shader_flat(sh).replace("ALPHA_SCISSOR_THRESHOLD", "").replace("ALPHA=a.a;", "") if sh.code.contains("ALPHA_SCISSOR_THRESHOLD") \
				else MeshMerge.shader_flat(sh)                 # (includes expanded, unused branches gone: the weather's cover shaders)
			code = code.replace("instanceuniform", "instance uniform")
			for w: String in MM_BAD_WORDS:
				if code.contains(w):
					return false
		else:
			return false
		cur = cur.next_pass
		depth += 1
	return true                                   # (no material: the mesh's default draws the same)


## Only the render passes' groups and the build's (final_seat: FinalSeat and KitBatches, in the Realm build).
static func _plain_groups_build(n: Node) -> bool:
	for g in n.get_groups():
		if not String(g).begins_with("cull_") and g != &"final_seat":
			return false
	return true


static func _mm_key(mmi: MultiMeshInstance3D) -> String:
	var mm := mmi.multimesh
	return "%.3f|%d|%d|%d|%d|%d|%d|%.3f|%.3f|%.3f|%.3f|%d|%.3f|%.3f|%d|%d%d|%s" % [mmi.transparency, mm.mesh.get_instance_id(),
		mmi.material_override.get_instance_id() if mmi.material_override else 0, mmi.material_overlay.get_instance_id() if mmi.material_overlay else 0,
		mmi.cast_shadow, mmi.layers, mmi.gi_mode, mmi.visibility_range_begin, mmi.visibility_range_begin_margin, mmi.visibility_range_end,
		mmi.visibility_range_end_margin, mmi.visibility_range_fade_mode, mmi.extra_cull_margin, mmi.lod_bias, int(mmi.ignore_occlusion_culling),
		int(mm.use_colors), int(mm.use_custom_data), str(mmi.get_groups())]


## The meshes' cell rule (_cell) for a batch.
static func _mm_cell(g: GeometryInstance3D) -> float:
	if g.visibility_range_end <= 0.0 and g.visibility_range_begin <= 0.0:
		return MeshMerge.CELL_FAR
	var par := g.get_parent()
	if g.visibility_range_begin > 0.0 or g.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED \
			or (par != null and bool(par.get_meta(&"fade_standin", false))):
		return MeshMerge.CELL
	return clampf(g.visibility_range_end * MeshMerge.CELL_K, MeshMerge.CELL, MeshMerge.CELL_MAX)
