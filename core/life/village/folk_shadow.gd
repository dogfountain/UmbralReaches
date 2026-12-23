extends RefCounted
## The authored folk's shadow from one merged, lower-LOD stand-in (10 Dec, 4K pass; VShadow's idea for the FolkModel bodies).
## A body's casting pieces (skin, top, legs, hood: folk_model.gd _dress) were 5-12k triangles and four to seven draws each in
## every shadow map; their opaque pieces now cast nothing and one shadow-only mesh on the same skeleton casts for them: each
## piece's first LOD with at most SHARE of its triangles, merged into one surface (the vertices those LODs use only), drawn
## double-sided (wanderer_shadow.gdshader: the cloth pieces are single sheets). Alpha-cut pieces (hair, fringes) keep casting
## themselves (their scissored outline). Cached per set of pieces, in memory and on disk (GenCache): the village's bodies share a few dozen, and
## a merge reads every piece back from the renderer and walks its vertices in script.
## Load by path (no class_name): const FolkShadow := preload("res://core/life/village/folk_shadow.gd")

const SHARE := 0.4
const SHADER := "res://core/player/wanderer_shadow.gdshader"
const SELF := "res://core/life/village/folk_shadow.gd"
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const Outfits := preload("res://core/life/village/folk_outfits.gd")

static var _mem := {}                    ## the body and its pieces' names -> the merged ArrayMesh
static var _mat: ShaderMaterial


static func release() -> void:
	_mem.clear()
	_mat = null


## The stand-in for the casting pieces of `model` (FolkModel.shown) on `body`, or null when fewer than two can be merged.
static func attach(model: Node, body: StringName) -> MeshInstance3D:
	if "--no-folk-shadow" in OS.get_cmdline_user_args():          # (debug A/B: the pieces cast as before)
		return null
	var parts: Array[MeshInstance3D] = []
	var sk: Skeleton3D = null
	for mi: MeshInstance3D in model.get("shown"):
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or mi.skin == null or mi.mesh == null \
				or mi.mesh.get_surface_count() != 1 or not mi.transform.is_equal_approx(Transform3D.IDENTITY):
			continue
		var m := mi.material_override as BaseMaterial3D
		if m != null and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if sk == null:
			sk = mi.get_parent() as Skeleton3D
		if sk == null or mi.get_parent() != sk or (not parts.is_empty() and mi.skin != parts[0].skin):
			continue
		parts.append(mi)
	if parts.size() < 2:
		return null
	# (the made pieces are cut to what is worn with them: the whole outfit is in the key. A headless run may have no LODs to merge: its own entry)
	var key := "folk_shadow|%s|%d|%d|%s|" % [body, Outfits.source(body), GenCache.salt(Outfits.SELF), DisplayServer.get_name() == "headless"]
	for mi in parts:
		key += String(mi.name) + ","
	for mi: MeshInstance3D in model.get("shown"):
		key += "|" + String(mi.name)
	var mesh: ArrayMesh = _mem.get(key)
	if mesh == null:
		mesh = GenCache.load_mesh(key, SELF)
		if mesh == null:
			mesh = _merged(parts)
			GenCache.save_mesh(key, SELF, mesh)
		_mem[key] = mesh
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER) as Shader
		_mat.set_shader_parameter(&"near_gone", -1.0)      # (no near-lens fade: the folk's materials have none)
		_mat.set_shader_parameter(&"near_full", 0.0)
	var p := MeshInstance3D.new()
	p.name = "FolkShadow"
	p.mesh = mesh
	p.skin = parts[0].skin
	p.material_override = _mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	p.extra_cull_margin = parts[0].extra_cull_margin
	p.visibility_range_end = parts[0].visibility_range_end
	p.visibility_range_end_margin = parts[0].visibility_range_end_margin
	for mi in parts:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sk.add_child(p)
	p.skeleton = NodePath("..")
	return p


static func _merged(parts: Array[MeshInstance3D]) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var levels: Array = []                   # per part: [[edge length, indices]...], the picked LOD first (edge 0)
	var remaps: Array = []
	var edges := {}
	for mi in parts:
		var a := mi.mesh.surface_get_arrays(0)
		var lv := _lods(mi.mesh, a[Mesh.ARRAY_INDEX])
		var sv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var sb: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var sw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := sb.size() / maxi(sv.size(), 1)
		var remap := {}
		for l: Array in lv:
			edges[float(l[0])] = true
			for i: int in l[1]:
				if not remap.has(i):
					remap[i] = v.size()
					v.append(sv[i])
					n.append(sn[i])
					for k in 4:
						b.append(sb[i * per + k] if k < per else 0)
						w.append(sw[i * per + k] if k < per else 0.0)
		levels.append(lv)
		remaps.append(remap)
	# one index list per edge length: each part at its deepest level not past it (the shadow pass picks by edge length, as it did
	# for the pieces: a far body casts a tenth, not the near third)
	var keys := edges.keys()
	keys.sort()
	var lods := {}
	var idx := PackedInt32Array()
	for e: float in keys:
		var at := PackedInt32Array()
		for pi in parts.size():
			var use: PackedInt32Array = levels[pi][0][1]
			for l: Array in levels[pi]:
				if float(l[0]) <= e:
					use = l[1]
			var remap: Dictionary = remaps[pi]
			for i in use:
				at.append(int(remap[i]))
		if e == 0.0:
			idx = at
		else:
			lods[e] = at
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_BONES] = b
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
	return out


## `mesh`'s first LOD with at most SHARE of its indices `own` (edge 0), then its deeper LODs [edge length, indices]; just
## [[0, own]] when it has none (or no renderer: headless).
static func _lods(mesh: Mesh, own: PackedInt32Array) -> Array:
	var out: Array = []
	var sd: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var base: PackedByteArray = sd.get("index_data", PackedByteArray())
	if not own.is_empty() and not base.is_empty():
		var stride := base.size() / own.size()               # 2 or 4 bytes an index
		for l: Variant in sd.get("lods", []):
			var data: PackedByteArray = (l as Dictionary).get("index_data", PackedByteArray())
			var cnt: int = data.size() / stride
			if out.is_empty() and cnt > int(float(own.size()) * SHARE):
				continue
			var ids := PackedInt32Array()
			ids.resize(cnt)
			for i in cnt:
				ids[i] = data.decode_u16(i * 2) if stride == 2 else data.decode_u32(i * 4)
			out.append([0.0 if out.is_empty() else float((l as Dictionary).get("edge_length", 0.0)), ids])
	if out.is_empty():
		out.append([0.0, own])
	return out
