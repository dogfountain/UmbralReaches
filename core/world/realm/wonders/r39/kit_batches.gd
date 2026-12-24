extends RefCounted
## The kits' batches gathered once the Realm is built (perf regression, 21 Nov): a WonderKit draws each modelled prop as one MultiMesh
## per model part and each landmark's far fires as two batches of their own, so a yard, a region's signature props or a row of landmarks
## cost a draw a part and two a landmark. realm.gd calls both after FinalSeat (nothing moves these again). Build-time only.
## Load by path (no class_name).

const MeshMerge := preload("res://core/util/mesh_merge.gd")


## Once FinalSeat has set them on the settled ground (realm.gd), every kit's modelled props (one MultiMesh per model part: the
## yards' crates and barrels, the wonders' signature pieces) are baked into one mesh a material, vertex format, shadow and range per
## kit, at their centre, with the batches' ranges, groups and metas (perf regression, 21 Nov: a yard kit drew each part of each model
## as a draw). The same faces in the same places. A batch whose format a merged copy could not keep stays as it is. Returns the draws saved.
static func merge_seated(root: Node) -> int:
	var by := {}                                  # host id | material id | format | shadow | range -> [template MMI, [[Mesh, Transform3D], ...], [MMIs]]
	for n in root.get_tree().get_nodes_in_group(&"final_seat"):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.has_meta(&"live_pool") or not String(mmi.name).begins_with("Prop_"):
			continue
		var host := mmi.get_parent() as Node3D
		if host == null or not host.has_meta("wonder") or not root.is_ancestor_of(host):
			continue
		var mm := mmi.multimesh
		var mat: Material = mmi.material_override if mmi.material_override != null else mm.mesh.surface_get_material(0)
		var fmt := MeshMerge.part_format(mm.mesh)
		if mat == null or fmt < 0 or mm.transform_format != MultiMesh.TRANSFORM_3D or mm.use_colors or mm.use_custom_data:
			continue
		var key := "%d|%d|%d|%d|%.2f|%.2f|%d" % [host.get_instance_id(), mat.get_instance_id(), fmt, mmi.cast_shadow,
			mmi.visibility_range_end, mmi.visibility_range_end_margin, mmi.visibility_range_fade_mode]
		if not by.has(key):
			by[key] = [mmi, [], []]
		var buf: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer
		var count := mm.instance_count if mm.visible_instance_count < 0 else mini(mm.visible_instance_count, mm.instance_count)
		if buf.size() < count * 12:
			continue
		for i in count:
			var o := i * 12
			var xf := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
				Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			if absf(xf.basis.get_scale().x) < 0.001:
				continue                                  # (a cleared slot; a mirrored piece's scale reads negative: the docks' boats were lost here)
			(by[key][1] as Array).append([mm.mesh, mmi.transform * xf])
		(by[key][2] as Array).append(mmi)
	var saved := 0
	for key: String in by:
		var tpl := by[key][0] as MultiMeshInstance3D
		var list: Array = by[key][1]
		var batches: Array = by[key][2]
		if list.is_empty() or batches.size() < 2:
			continue                                  # (one batch: no draw to save)
		var ctr := Vector3.ZERO
		for e: Array in list:
			ctr += (e[1] as Transform3D).origin
		ctr /= float(list.size())
		var shifted: Array = []
		for e: Array in list:
			shifted.append([e[0], Transform3D(Basis.IDENTITY, -ctr) * (e[1] as Transform3D)])
		var m := MeshMerge.with_lods(MeshMerge.bake_parts(shifted))     # (the parts' own LODs were lost in the bake)
		if m == null:
			continue
		var host := tpl.get_parent() as Node3D
		var mi := MeshInstance3D.new()
		mi.name = "Props_" + String(tpl.name).trim_prefix("Prop_")
		mi.mesh = m
		mi.material_override = tpl.material_override if tpl.material_override != null else tpl.multimesh.mesh.surface_get_material(0)
		mi.cast_shadow = tpl.cast_shadow
		mi.layers = tpl.layers
		mi.visibility_range_begin = tpl.visibility_range_begin
		mi.visibility_range_begin_margin = tpl.visibility_range_begin_margin
		mi.visibility_range_end = tpl.visibility_range_end
		mi.visibility_range_end_margin = tpl.visibility_range_end_margin
		mi.visibility_range_fade_mode = tpl.visibility_range_fade_mode
		for mk in tpl.get_meta_list():
			mi.set_meta(mk, tpl.get_meta(mk))         # (FadeGuard's range_k / fade_orig: its ranges are already the guard's)
		for g in tpl.get_groups():
			if g != &"final_seat":
				mi.add_to_group(g)
		mi.set_meta(&"chunked", true)                 # (whole: the post-build pass would cut it back into cells)
		host.add_child(mi)
		mi.position = ctr
		for b: Variant in batches:
			(b as Node).get_parent().remove_child(b as Node)
			(b as Node).queue_free()
		saved += batches.size() - 1
	MeshMerge.forget()
	return saved


## Every kit's far-seen fires (its Flames and FireHalos batches with no range: "a fire is still a fire from afar") gathered into one
## MultiMesh a kind, halo size and FAR_CELL cell under FarFires (perf regression, 21 Nov: two batches a landmark, drawn to the horizon,
## 20-30 draws from any rise once cull_scatter stopped deleting them). The same cards in the same places; only the culling is coarser.
## The cell (the Realm in about four, the camps' fires too: batch_ranged_fires) only sets what the frustum culls whole: a fire with no
## range is drawn to the far plane whatever its batch, so a larger cell costs only the cards behind the camera (a few hundred quads).
const FAR_CELL := 384.0


static func merge_far_fires(root: Node) -> int:
	var groups := {}                              # kind | card size and offset | cell -> [material, card, [Transform3D (world)], {batches}]
	for host in root.find_children("*", "Node3D", true, false):
		if not host.has_meta("wonder"):
			continue
		for ch in host.get_children():
			var mmi := ch as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or not (String(mmi.name) in ["Flames", "FireHalos"]):
				continue
			if mmi.visibility_range_end > 0.0 or mmi.visibility_range_begin > 0.0 or not mmi.visible:
				continue
			var mm := mmi.multimesh
			var qm := mm.mesh as QuadMesh
			if qm == null or mm.transform_format != MultiMesh.TRANSFORM_3D or mm.use_colors or mm.use_custom_data:
				continue
			var buf: PackedFloat32Array = mm.get_meta("cpu_buffer") if mm.has_meta("cpu_buffer") else mm.buffer
			if buf.size() < mm.instance_count * 12:
				continue
			var gx := mmi.global_transform
			for i in mm.instance_count:
				var o := i * 12
				var xf := gx * Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]), Vector3(buf[o + 2], buf[o + 6], buf[o + 10])),
					Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
				var key := "%s|%d|%s|%s|%d|%d" % [mmi.name, mmi.material_override.get_instance_id() if mmi.material_override else 0, qm.size, qm.center_offset,
					floori(xf.origin.x / FAR_CELL), floori(xf.origin.z / FAR_CELL)]
				if not groups.has(key):
					groups[key] = [mmi.material_override, qm, [], {}]
				(groups[key][2] as Array).append(xf)
				(groups[key][3] as Dictionary)[mmi] = true
	if groups.is_empty():
		return 0
	var holder := Node3D.new()
	holder.name = "FarFires"
	root.add_child(holder)
	var gone := {}
	for key: String in groups:
		var g: Array = groups[key]
		var xfs: Array = []
		var hinv := holder.global_transform.affine_inverse()
		for xf: Transform3D in g[2]:
			xfs.append(hinv * xf)                     # (world -> the holder's space)
		var ctr := Vector3.ZERO
		for xf: Transform3D in xfs:
			ctr += xf.origin
		ctr /= float(xfs.size())
		var local: Array = []
		for xf: Transform3D in xfs:
			local.append(Transform3D(xf.basis, xf.origin - ctr))
		var out := OssKit.multimesh(g[1] as Mesh, local, g[0] as Material, false)     # (the first batch's card: each kit made its own of one size)
		out.name = String(key.get_slice("|", 0))
		out.set_meta(&"site_owned", true)
		out.set_meta(&"chunked", true)            # (whole: the post-build pass would cut it back into small cells)
		holder.add_child(out)
		out.position = ctr
		for b: Variant in g[3]:
			gone[b] = true
	for b: Variant in gone:
		(b as Node).get_parent().remove_child(b as Node)
		(b as Node).queue_free()
	return gone.size() - groups.size()


## The camps' fires (camp_dress.gd) gathered across their kits into one MultiMesh a kind, card and FAR_CELL cell under `parent`/Fires
## (perf regression, 21 Nov: each camp kit drew its flames and its halos as two batches of its own, ranged from the kit's fires, so
## every kit within ~400 m was two draws: 10-30 from a rise). Each entry: [kind ("Flames" | "FireHalos"), card (QuadMesh), material,
## Transform3D (world), Vector3: where that kit's own batch measured its range from (the centre of its box, world)]. Every card keeps
## its kit's range: the shader (candle_flame / candle_halo, instance uniforms far_end and far_band, the centre in the custom data)
## draws it whole to far_end from that centre, fades it out over the band past it and draws nothing beyond, as the engine's self fade
## did for the kit's batch. The batch is culled whole only once every card in it is past its range. Returns the batches made.
static func batch_ranged_fires(parent: Node3D, fires: Array, far_end: float, band: float) -> int:
	var groups := {}                              # kind | card size and offset | cell -> [entries]
	for f: Array in fires:
		var card := f[1] as QuadMesh
		var o := (f[3] as Transform3D).origin
		var key := "%s|%s|%s|%d|%d" % [f[0], card.size, card.center_offset, floori(o.x / FAR_CELL), floori(o.z / FAR_CELL)]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(f)
	if groups.is_empty() or not is_instance_valid(parent):
		return 0
	var holder := Node3D.new()
	holder.name = "Fires"
	parent.add_child(holder)
	var hx := holder.global_transform
	var hinv := hx.affine_inverse()
	for key: String in groups:
		var list: Array = groups[key]
		var card := list[0][1] as QuadMesh
		var ctr := Vector3.ZERO
		for f: Array in list:
			ctr += hinv * (f[3] as Transform3D).origin
		ctr /= float(list.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true                 # (set before the count: the kit's centre, read by the shader)
		mm.mesh = card
		mm.instance_count = list.size()
		var cb := card.get_aabb()
		var box := AABB()
		for i in list.size():
			var lx := Transform3D(Basis.IDENTITY, -ctr) * hinv * (list[i][3] as Transform3D)
			mm.set_instance_transform(i, lx)
			var kc := list[i][4] as Vector3
			mm.set_instance_custom_data(i, Color(kc.x, kc.y, kc.z, 0.0))
			box = lx * cb if i == 0 else box.merge(lx * cb)
		var mmi := MultiMeshInstance3D.new()
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # static: interpolating a MultiMesh makes its add wait on the GPU (zz/stream_probe.gd)
		mmi.name = String(list[0][0])
		mmi.multimesh = mm
		mmi.material_override = list[0][2] as Material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta(&"fade_end", true)           # (the fade guard leaves it: each card's range is its shader's)
		mmi.set_meta(&"site_owned", true)
		mmi.set_meta(&"chunked", true)            # (whole: the post-build pass would cut it back into small cells)
		holder.add_child(mmi)
		mmi.position = ctr
		mmi.set_instance_shader_parameter(&"far_end", far_end)
		mmi.set_instance_shader_parameter(&"far_band", band)
		# culled whole (no engine fade) once the camera is past every card's reach: the batch's box centre is what the engine
		# measures from, so its range is the reach plus the farthest kit centre from it
		var bc := hx * (ctr + box.get_center())
		var far := 0.0
		for f: Array in list:
			far = maxf(far, bc.distance_to(f[4] as Vector3))
		mmi.visibility_range_end = far_end + band + far
	return groups.size()
