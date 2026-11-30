extends RefCounted
## RockKit: the Realm's rocks, from the Blender rock library (docs/world_aaa/rocks_blender.md; tools/blender/rocks/).
##
## USAGE (no class_name: load by path)
##   const RockKit := preload("res://core/world/realm/rock_kit.gd")
##   var m := RockKit.boulder(seed, Vector3(2.2, 1.4, 1.8), "mossy")   # ArrayMesh, material on the surface
##   var c := RockKit.cliff(seed, Vector3(9.0, 6.0, 3.0), "granite")    # stratified cliff module; front = +Z
##   var b := RockKit.basalt_columns(seed, 3.0, 5.0)                    # hex column cluster
##   var s := RockKit.slab(seed, Vector3(0.9, 3.2, 0.5), "mossy", 0.3)  # menhir / upright / lintel / block / grave slab
##   var k := RockKit.cairn(seed, Vector3(0.95, 1.25, 0.9), "granite")
##   var shape := RockKit.collision_shape(m)                            # the variant's authored convex hull, scaled
##   RockKit.spawn(parent, m, xform)          # MeshInstance3D + StaticBody3D (WORLD) in one call
##   MultiMesh: mm.mesh = RockKit.boulder(...) works as is (the material lives on the surface; instance colours tint).
##   var mat := RockKit.material("ash")       # the old triplanar stone, for meshes of your own without the library's UVs
##
## The library: six families sculpted high in Blender, baked to game meshes with authored LOD0/1/2 and a convex hull each,
## one GLB + one atlas per family (art/models/rocks/<family>.glb, <family>_n.png, <family>_m.png, <family>.json):
##   stones (scatter, rubble), boulders, slabs (menhirs, trilithon uprights and lintels, blocks, grave slabs), cliffs
##   (stratified modules), basalt (column clusters, a column wall, chunks), cairns.
## A request picks the variant whose proportions are nearest (seed chooses among the nearest few, a quarter turn allowed) and
## scales it to the asked extents: size = full extents (x width, y height above ground, z depth), centred in x/z, base at
## y = 0 with the buried skirt below (so it seats on uneven ground). Styles are materials only (rock_baked.gdshader):
## granite, mossy (granite under moss), basalt, ash (sooty, a few live ember cracks), chalk.
##
## Caching: one mesh per (variant, quarter turn, style, size bucket ~12 % steps): calls with the same key return the SAME
## ArrayMesh (shared buffers, instancing-friendly). For scatter use a few sizes and vary yaw and scale per instance.
## Budgets (LOD0 as shipped, after the 25 Nov 10x pass; measured from art/models/rocks/*.glb, 30 Nov): scatter stones 40-44 tris,
## boulders 180-380, slabs 120-340, cliff modules 750-1,150, cairns ~150. The hero landmarks' rock is not the library's: it carries
## its own atlas (atlas_material; tools/blender/hero_rock_lib.py, 18-22k).

const SHADER := preload("res://core/world/realm/rock_kit.gdshader")
const BAKED := preload("res://core/world/realm/rock_baked.gdshader")
const LIB := "res://art/models/rocks/"
const TILES := "res://art/textures/rocks/"
const STYLES := ["granite", "basalt", "mossy", "ash", "chalk"]
const FAMILIES := ["stones", "boulders", "slabs", "cliffs", "basalt", "cairns"]
const T := "res://art/textures/"
const STONE_MAX := 1.0          ## a boulder request no extent of which reaches this is a scatter stone

## Per style: the stone's tile, then rock_baked.gdshader's uniforms. Vibrant but dark: grey-violet granite, emerald moss,
## teal lichen, blue-black basalt, sooty ash with banked embers, pale chalk with ochre lichen.
const STYLE := {
	"granite": ["granite", {"tint": Color(0.96, 0.94, 1.0), "tint_alt": Color(0.8, 0.76, 0.76), "moss_amount": 0.32, "moss_bias": -0.12,
		"lichen_amount": 0.85, "lichen_tint": Color(0.28, 0.42, 0.38), "rough_base": 0.86}],
	"mossy": ["granite", {"tint": Color(0.9, 0.92, 0.94), "tint_alt": Color(0.74, 0.74, 0.72), "moss_amount": 1.0, "moss_bias": 0.06,
		"lichen_amount": 0.7, "lichen_tint": Color(0.34, 0.44, 0.32), "rough_base": 0.88}],
	"basalt": ["basalt", {"tint": Color(1.25, 1.28, 1.38), "tint_alt": Color(1.05, 1.05, 1.14), "moss_amount": 0.14, "moss_bias": -0.2,
		"lichen_amount": 0.3, "lichen_tint": Color(0.28, 0.42, 0.42), "rough_base": 0.74, "specular_amt": 0.46}],
	"ash": ["ash", {"tint": Color(1.0, 0.94, 0.94), "tint_alt": Color(0.82, 0.76, 0.78), "moss_amount": 0.0, "lichen_amount": 0.0,
		"rough_base": 0.9, "ember": 1.0, "soot": 0.5, "rim_amount": 0.14}],
	"chalk": ["chalk", {"tint": Color(0.94, 0.95, 0.96), "tint_alt": Color(0.84, 0.82, 0.78), "moss_amount": 0.3, "moss_bias": -0.1,
		"lichen_amount": 0.7, "lichen_tint": Color(0.62, 0.52, 0.24), "rough_base": 0.9}],
}

static var _meshes := {}                ## key -> ArrayMesh
static var _mats := {}                  ## family|style (library), style (triplanar), and their |fade twins -> Material
static var _shapes := {}                ## mesh -> Shape3D
static var _lib := {}                   ## family -> {variant -> template} ({} when the family's files are missing)
static var _hull_of := {}               ## library mesh -> its hull points, scaled
static var _fam_of := {}                ## library mesh -> [family, style]
static var _t_gen := 0


# --- public API --------------------------------------------------------------------------------

static func boulder(seed: int, size: Vector3, style: String) -> ArrayMesh:
	style = _style(style)
	if style == "basalt":
		return _lib_mesh("basalt", seed, size, style, [], ["columns", "wall"])
	if maxf(size.x, maxf(size.y, size.z)) < STONE_MAX:
		return _lib_mesh("stones", seed, size, style)
	return _lib_mesh("boulders", seed, size, style)


## A cliff module (front +Z): the stratified cliffs, or basalt's column wall.
static func cliff(seed: int, size: Vector3, style: String) -> ArrayMesh:
	style = _style(style)
	if style == "basalt":
		return _lib_mesh("basalt", seed, size, style, ["wall"])
	return _lib_mesh("cliffs", seed, size, style)


static func basalt_columns(seed: int, radius: float, height: float) -> ArrayMesh:
	return _lib_mesh("basalt", seed, Vector3(radius * 2.0, height, radius * 2.0), "basalt", ["columns"])


## Dressed / standing stone: menhirs (tapered, weathered, broken or rounded crowns), trilithon uprights (with a tenon) and
## lintels, cut blocks, flat plates, grave and wayside slabs. size = full extents (x width, y height, z thickness); base at
## y = 0. flat_front: a variant whose +Z face is a clean plane (inscriptions / rune meshes laid on it). taper >= 0.15
## prefers the tapered variants.
static func slab(seed: int, size: Vector3, style: String, taper := 0.25, flat_front := false) -> ArrayMesh:
	style = _style(style)
	return _lib_mesh("slabs", seed, size, style, ["flat_front"] if flat_front else [], [], "tapered" if taper >= 0.15 else "")


## A cairn: a broad footing stone and three to five smaller ones stacked on it. size: x/z footing, y total height.
static func cairn(seed: int, size: Vector3, style: String) -> ArrayMesh:
	return _lib_mesh("cairns", seed, size, _style(style))


## The old triplanar stone (rock_kit.gdshader, vertex colours optional) for meshes of your own that carry no library UVs
## (the rift's rocks). Library meshes carry their own material.
static func material(style: String) -> Material:
	style = _style(style)
	if _mats.has(style):
		return _mats[style]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var pre := "rockkit_" if ResourceLoader.exists(T + "rockkit_albedo.png") else "rock_"
	m.set_shader_parameter("albedo_tex", load(T + pre + "albedo.png"))
	m.set_shader_parameter("normal_tex", load(T + pre + "normal.png"))
	m.set_shader_parameter("rough_tex", load(T + pre + "rough.png"))
	if ResourceLoader.exists(T + "rockkit_mask.png"):
		m.set_shader_parameter("mask_tex", load(T + "rockkit_mask.png"))
	m.set_shader_parameter("moss_tex", load(T + "ground_albedo.png"))
	m.set_shader_parameter("moss_normal", load(T + "ground_normal.png"))
	m.set_shader_parameter("detail_normal", load(T + "micro_normal.png"))
	# (30 Nov, the visuals audit VIS-2 / LL-56: the old stone's tints leaned blue, x1.6 in the shader, one more cool push on the night:
	# near-neutral greys now, the moon and the grade bring the cool)
	match style:
		"granite":
			_p(m, {"tint": Color(0.62, 0.63, 0.66), "tint_alt": Color(0.52, 0.52, 0.54), "lichen": 0.45,
				"moss_amount": 0.18, "moss_bias": -0.12, "rough_base": 0.84, "vcol_lichen": 1.0})
		"mossy":
			_p(m, {"tint": Color(0.56, 0.58, 0.58), "tint_alt": Color(0.47, 0.48, 0.48), "lichen": 0.6,
				"moss_amount": 1.0, "moss_bias": 0.05, "rough_base": 0.88, "vcol_lichen": 1.0})
		"basalt":
			_p(m, {"tint": Color(0.37, 0.38, 0.42), "tint_alt": Color(0.28, 0.29, 0.31), "lichen": 0.15,
				"moss_amount": 0.1, "moss_bias": -0.2, "rough_base": 0.72, "specular_amt": 0.45,
				"normal_strength": 0.9, "tex_scale": 0.42})
		"ash":
			_p(m, {"tint": Color(0.36, 0.34, 0.36), "tint_alt": Color(0.24, 0.22, 0.23), "lichen": 0.0,
				"moss_amount": 0.0, "rough_base": 0.9, "ember": 1.0, "soot": 0.55, "rim_amount": 0.18,
				"tex_scale": 0.38})
		"chalk":
			# (30 Nov, the assets audit: chalk fell back to the granite here although the downs are chalk country) pale, ochre lichen
			_p(m, {"tint": Color(0.78, 0.78, 0.76), "tint_alt": Color(0.66, 0.64, 0.6), "lichen": 0.5, "lichen_tint": Color(0.62, 0.52, 0.24),
				"moss_amount": 0.25, "moss_bias": -0.1, "rough_base": 0.9, "vcol_lichen": 1.0})
	_mats[style] = m
	return m


## The library's look (rock_baked.gdshader) for a hero mesh baked to an atlas of its OWN (`atlas` = its path without the _n.png /
## _m.png suffix: the same packing as a family's, tools/blender/rocks/rocks.py bake), in a style: the Falling Mountain's cliff and the
## Moonbridge's arch are the same stone as the outcrops and boulders round them. `extra`: uniforms over the style's (rim_amount ...).
static func atlas_material(atlas: String, style: String, extra := {}) -> Material:
	style = _style(style)
	var key := "atlas|%s|%s|%s" % [atlas, style, str(extra)]
	if _mats.has(key):
		return _mats[key]
	if not ResourceLoader.exists(atlas + "_n.png"):
		return null
	var m := ShaderMaterial.new()
	m.shader = BAKED
	m.set_shader_parameter("atlas_n", load(atlas + "_n.png"))
	m.set_shader_parameter("atlas_m", load(atlas + "_m.png"))
	var st: Array = STYLE[style]
	m.set_shader_parameter("tile_albedo", load(TILES + "rk_%s_albedo.png" % st[0]))
	m.set_shader_parameter("tile_detail", load(TILES + "rk_%s_detail.png" % st[0]))
	m.set_shader_parameter("moss_albedo", load(TILES + "rk_moss_albedo.png"))
	m.set_shader_parameter("moss_detail", load(TILES + "rk_moss_detail.png"))
	_p(m, st[1])
	_p(m, extra)
	_mats[key] = m
	return m


## A library family's material in a style (what its meshes carry on their surface).
static func lib_material(fam: String, style: String) -> Material:
	style = _style(style)
	var key := fam + "|" + style
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = BAKED
	m.set_shader_parameter("atlas_n", load(LIB + fam + "_n.png"))
	m.set_shader_parameter("atlas_m", load(LIB + fam + "_m.png"))
	var st: Array = STYLE[style]
	m.set_shader_parameter("tile_albedo", load(TILES + "rk_%s_albedo.png" % st[0]))
	m.set_shader_parameter("tile_detail", load(TILES + "rk_%s_detail.png" % st[0]))
	m.set_shader_parameter("moss_albedo", load(TILES + "rk_moss_albedo.png"))
	m.set_shader_parameter("moss_detail", load(TILES + "rk_moss_detail.png"))
	_p(m, st[1])
	_mats[key] = m
	return m


## The same stone, dissolving near the camera (a fine dither from 3.5 m in, gone at 1.2 m): for the great stones the
## camera is let through (group CAMERA_PASS on their bodies) so a fight beside one keeps the wanderer and the foe in view
## instead of a wall of granite (map audit MA3, the henge's 16 stones). Its own shader: the discard would cost every
## other rock its early depth test. `mesh`: the library mesh it goes on (its family's atlas); without one, the triplanar stone.
static func fade_material(style: String, mesh: Mesh = null) -> Material:
	style = _style(style)
	var fam := ""
	if mesh != null and _fam_of.has(mesh):
		fam = String((_fam_of[mesh] as Array)[0])
	var key := (fam + "|" if fam != "" else "") + style + "|fade"
	if _mats.has(key):
		return _mats[key]
	var src: Shader = BAKED if fam != "" else SHADER
	var base := (lib_material(fam, style) if fam != "" else material(style)) as ShaderMaterial
	var sh := _fade_shader(src)
	var m := ShaderMaterial.new()
	m.shader = sh
	for u: Dictionary in RenderingServer.get_shader_parameter_list(src.get_rid()):
		m.set_shader_parameter(u.name, base.get_shader_parameter(u.name))
	_mats[key] = m
	return m


static var _fades := {}


static func _fade_shader(src: Shader) -> Shader:
	if _fades.has(src):
		return _fades[src]
	# the dither goes in at the head of fragment(): found by pattern, not by exact text (30 Nov, the assets audit: a replace of
	# "void fragment() {" became a silent no-op the day the shader was reformatted, and the henge's stones blocked the camera again)
	var re := RegEx.create_from_string("void\\s+fragment\\s*\\(\\s*\\)\\s*\\{")
	var hit := re.search(src.code)
	if hit == null:
		push_error("RockKit: no fragment() in %s: the camera fade is off" % src.resource_path)
		_fades[src] = src
		return src
	var sh := Shader.new()
	sh.code = src.code.left(hit.get_end()) + """
	{
		float cam_k = smoothstep(1.2, 3.5, length(VERTEX));
		float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (ign > cam_k) {
			discard;
		}
	}""" + src.code.substr(hit.get_end())
	_fades[src] = sh
	return sh


## Convex collision: a library mesh's authored hull (scaled with it), else the mesh's own convex shape. Cached per mesh.
static func collision_shape(mesh: Mesh) -> Shape3D:
	if mesh == null:
		return null
	if _shapes.has(mesh):
		return _shapes[mesh]
	var s: Shape3D
	if _hull_of.has(mesh):
		var c := ConvexPolygonShape3D.new()
		c.points = _hull_of[mesh]
		s = c
	else:
		s = mesh.create_convex_shape(true, true)
	_shapes[mesh] = s
	return s


## Convenience: a MeshInstance3D (+ StaticBody3D on the WORLD layer with the convex shape) under
## `parent` at `xform` (global if parent is in the tree). vis_end > 0 sets a fading visibility range.
static func spawn(parent: Node, mesh: Mesh, xform: Transform3D, collide := true, vis_end := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Rock"
	mi.mesh = mesh
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = vis_end * 0.15
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)
	if mi.is_inside_tree():
		mi.global_transform = xform
	else:
		mi.transform = xform
	if collide:
		var body := StaticBody3D.new()
		body.name = "RockBody"
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = collision_shape(mesh)
		body.add_child(cs)
		mi.add_child(body)
	return mi


## Triangle count of LOD0 (all surfaces).
static func tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## One small mesh per family and style the night uses, for the loading screen's warm-up (night_life/world_warm.gd): every
## library material compiled behind the cover, the henge's fade twin too.
static func warm_set() -> Array[Mesh]:
	var out: Array[Mesh] = []
	for st: String in ["granite", "mossy", "basalt", "ash", "chalk"]:
		out.append(boulder(11, Vector3(0.7, 0.6, 0.7), st))          # (chalk: the Downs' scatter, realm_flora.gd)
	for st: String in ["granite", "mossy", "basalt", "ash"]:
		out.append(boulder(12, Vector3(1.8, 1.2, 1.5), st))
	for st: String in ["granite", "mossy"]:
		out.append(slab(1, Vector3(0.9, 3.2, 0.5), st))
		out.append(cliff(1, Vector3(12.0, 8.5, 4.5), st))
		out.append(cairn(1, Vector3(0.95, 1.25, 0.9), st))
	out.append(cliff(1, Vector3(8.0, 6.0, 3.0), "ash"))
	out.append(basalt_columns(1, 2.0, 5.0))
	return out


## The library's families present (GLB + metadata + atlas), for checks.
static func families_present() -> Array[String]:
	var out: Array[String] = []
	for f: String in FAMILIES:
		if not _family(f).is_empty():
			out.append(f)
	return out


# --- the library ------------------------------------------------------------------------------

## A family's variants as templates: LOD0, LOD1 and LOD2 concatenated in one vertex buffer (each LOD its own index array),
## centred in x/z, their extents, their LOD errors (m), their hull points and tags. {} when the family's files are missing.
static func _family(fam: String) -> Dictionary:
	if _lib.has(fam):
		return _lib[fam]
	var out := {}
	_lib[fam] = out
	var glb := LIB + fam + ".glb"
	var jp := LIB + fam + ".json"
	if not ResourceLoader.exists(glb) or not FileAccess.file_exists(jp):
		push_warning("RockKit: the rock library's %s family is missing (%s)" % [fam, glb])
		return out
	var t0 := Time.get_ticks_usec()
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(jp))
	var scene := load(glb) as PackedScene
	if not (meta is Dictionary) or scene == null:
		push_warning("RockKit: could not read the %s family" % fam)
		return out
	var root := scene.instantiate()
	var by := {}
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		by[String(mi.name)] = mi
	for vn: String in (meta as Dictionary).get("variants", {}):
		var d: Dictionary = meta.variants[vn]
		if not (by.has(vn + "_LOD0") and by.has(vn + "_LOD1") and by.has(vn + "_LOD2") and by.has(vn + "_hull")):
			push_warning("RockKit: %s lacks a LOD or its hull" % vn)
			continue
		var t := _template(by, vn)
		t.tags = d.get("tags", [])
		var errs: Array = d.get("lod_err", [0.01, 0.03])
		t.err = Vector2(maxf(float(errs[0]), 0.001), maxf(float(errs[1]), 0.003))
		t.name = vn
		out[vn] = t
	root.free()
	Realm.prof_add("gen: rocklib", t0)
	return out


static func _template(by: Dictionary, vn: String) -> Dictionary:
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var TG := PackedFloat32Array()
	var U := PackedVector2Array()
	var lods: Array[PackedInt32Array] = []
	for k in 3:
		var mi: MeshInstance3D = by["%s_LOD%d" % [vn, k]]
		var a := mi.mesh.surface_get_arrays(0)
		var xf := mi.transform
		var base := V.size()
		V.append_array(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		N.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		TG.append_array(a[Mesh.ARRAY_TANGENT] as PackedFloat32Array)
		U.append_array(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		var ix := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
		if base > 0:
			for i in ix.size():
				ix[i] += base
		lods.append(ix)
	var hm: MeshInstance3D = by[vn + "_hull"]
	var hull: PackedVector3Array = hm.transform * (hm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	# extents from LOD0: centred in x/z, height above the ground (y = 0)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in lods[0].size():
		var v := V[lods[0][i]]
		lo = lo.min(v)
		hi = hi.max(v)
	var c := Vector3((lo.x + hi.x) * 0.5, 0.0, (lo.z + hi.z) * 0.5)
	return {"v": V, "n": N, "t": TG, "uv": U, "lods": lods, "hull": hull, "ext": Vector3(hi.x - lo.x, maxf(hi.y, 0.05), hi.z - lo.z), "c": c}


## Pick a variant for `size` (nearest proportions; the seed chooses among the nearest few), scale it, cache it.
static func _lib_mesh(fam: String, seed: int, size: Vector3, style: String, need: Array = [], avoid: Array = [], prefer := "") -> ArrayMesh:
	var b := _bucket(size)
	var lib := _family(fam)
	if lib.is_empty():
		return _missing(fam, size, style)
	var cands: Array = []                     # [score, name, quarter turn]
	var want := Vector2(log(maxf(size.x, 0.05) / maxf(size.y, 0.05)), log(maxf(size.z, 0.05) / maxf(size.y, 0.05)))
	for vn: String in lib:
		var t: Dictionary = lib[vn]
		var ok := true
		for tag: String in need:
			if not (t.tags as Array).has(tag):
				ok = false
		for tag: String in avoid:
			if (t.tags as Array).has(tag):
				ok = false
		if not ok:
			continue
		var e: Vector3 = t.ext
		var pen := 0.0 if prefer == "" or (t.tags as Array).has(prefer) else 0.35
		for q in 2:
			var ex := e.z if q == 1 else e.x
			var ez := e.x if q == 1 else e.z
			var have := Vector2(log(ex / e.y), log(ez / e.y))
			cands.append([absf(have.x - want.x) + absf(have.y - want.y) + pen + 0.02 * q, vn, q])
	if cands.is_empty():
		return _missing(fam, size, style)
	cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var best := float(cands[0][0])
	var pool: Array = []
	var seen := {}
	for cd: Array in cands:
		if float(cd[0]) > best + 0.5 or pool.size() >= 4:
			break
		if seen.has(cd[1]):
			continue                          # one entry a variant (its better turn)
		seen[cd[1]] = true
		pool.append(cd)
	var pick: Array = pool[posmod(seed, pool.size())]
	var key := "%s|%s|%d|%s|%s" % [fam, pick[1], pick[2], style, str(b)]
	if _meshes.has(key):
		return _meshes[key]
	return _build(fam, lib[pick[1]], int(pick[2]) == 1, _unbucket(b), style, key)


static func _build(fam: String, t: Dictionary, turn: bool, size: Vector3, style: String, key: String) -> ArrayMesh:
	_t_gen = Time.get_ticks_usec()
	var e: Vector3 = t.ext
	var r := Basis(Vector3.UP, PI * 0.5) if turn else Basis.IDENTITY
	var er := Vector3(e.z, e.y, e.x) if turn else e
	var sc := Vector3(size.x / er.x, size.y / er.y, size.z / er.z)
	var bs := Basis.from_scale(sc) * r
	var xf := Transform3D(bs, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -t.c)
	var nb := Transform3D(bs.inverse().transposed(), Vector3.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = xf * (t.v as PackedVector3Array)
	arrays[Mesh.ARRAY_NORMAL] = nb * (t.n as PackedVector3Array)          # (normals are stored octahedral: any length encodes)
	var tg: PackedFloat32Array = (t.t as PackedFloat32Array).duplicate()
	for i in range(0, tg.size(), 4):
		var v := bs * Vector3(tg[i], tg[i + 1], tg[i + 2])
		tg[i] = v.x
		tg[i + 1] = v.y
		tg[i + 2] = v.z
	arrays[Mesh.ARRAY_TANGENT] = tg
	arrays[Mesh.ARRAY_TEX_UV] = t.uv
	var lods: Array = t.lods
	arrays[Mesh.ARRAY_INDEX] = lods[0]
	var k := (sc.x + sc.y + sc.z) / 3.0
	var err: Vector2 = t.err
	var mesh := ArrayMesh.new()
	# a LOD with as many indices as LOD0 is refused by the server (an error a rock); a variant too small to simplify keeps fewer LODs.
	# Each LOD must also be smaller than the last one kept (30 Nov, the assets audit: basalt columns_01-03 and cairns 02-03 shipped a
	# LOD2 larger than their LOD1, and it was kept: more triangles at the far LOD than the middle one)
	var lod_dict := {}
	var last: int = (lods[0] as PackedInt32Array).size()
	for li in [1, 2]:
		var nl: int = (lods[li] as PackedInt32Array).size()
		if nl < last:
			lod_dict[(err.x if li == 1 else err.y) * k] = lods[li]
			last = nl
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lod_dict)
	mesh.surface_set_material(0, lib_material(fam, style))
	mesh.resource_name = key
	_meshes[key] = mesh
	_hull_of[mesh] = xf * (t.hull as PackedVector3Array)
	_fam_of[mesh] = [fam, style]
	Realm.prof_add("gen: rockkit", _t_gen)
	return mesh


## A family's files are missing (a broken checkout): a plain box of the asked size rather than nothing, and a warning.
static func _missing(fam: String, size: Vector3, style: String) -> ArrayMesh:
	var key := "missing|%s|%s|%s" % [fam, style, str(_bucket(size))]
	if _meshes.has(key):
		return _meshes[key]
	var bm := BoxMesh.new()
	bm.size = size
	var mesh := ArrayMesh.new()
	var a := bm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i].y += size.y * 0.5
	a[Mesh.ARRAY_VERTEX] = v
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, material(style))
	mesh.resource_name = key
	_meshes[key] = mesh
	return mesh


# --- helpers ----------------------------------------------------------------------------------

static func _style(s: String) -> String:
	return s if s in STYLES else "granite"


static func _bucket(size: Vector3) -> Vector3i:
	var l := log(1.12)
	return Vector3i(roundi(log(maxf(size.x, 0.1)) / l), roundi(log(maxf(size.y, 0.1)) / l), roundi(log(maxf(size.z, 0.1)) / l))


static func _unbucket(b: Vector3i) -> Vector3:
	return Vector3(pow(1.12, b.x), pow(1.12, b.y), pow(1.12, b.z))


static func _p(m: ShaderMaterial, d: Dictionary) -> void:
	for k: String in d:
		m.set_shader_parameter(k, d[k])
