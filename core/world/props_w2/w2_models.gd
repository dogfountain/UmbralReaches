extends RefCounted
## THE WAVE-2 MODELS IN THE WORLD (docs/world_aaa/props_w2_blender.md). Every model of wave 2 is authored in Blender
## (tools/blender/props_w2/*.py, sources art/blender/props_w2/) and exported as a glb under art/models/props_w2/ that carries
## material NAMES only; this file dresses them:
##   w2s_<set>   a tiling PBR set (art/textures/r37_<set>_*) on the model's metric UVs x its baked vertex colour (AO x tone)
##   w2b_<name>  a unique bake (art/textures/props_w2/<name>_*) on UV0
##   w2c_<set>   a tiling set moved by the weather's wind (w2_cloth.gdshader: vertex alpha = how free it hangs)
##   w2e_<kind>  a light part (w2_glow.gdshader): window, glass, flame, rune, orb, coal; driven per instance by `lit`
## All of them read the weather's shared cover (core/weather/surface_cover.gdshaderinc: snow, rain and puddles, ash, frost). Nodes <x>_LOD1 / <x>_LOD2 are the model's
## decimated copies: place() hands them over by distance. <x>-colonly nodes are its collision (Godot's import makes them
## StaticBody3D): place() puts them on the WORLD layer and rebuilds them unscaled when the model is scaled.
## No class_name: preload by path.

const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const Shelter := preload("res://core/weather/shelter.gd")
const M := "res://art/models/props_w2/"
const T := "res://art/textures/"
const SURFACE := preload("res://core/world/props_w2/w2_surface.gdshader")
const CLOTH := preload("res://core/world/props_w2/w2_cloth.gdshader")
const GLOW := preload("res://core/world/props_w2/w2_glow.gdshader")
const GLASS := preload("res://core/world/props_w2/w2_glass.gdshader")

## set -> [porosity, metal_k, sky_fill, normal_k, rough_min]
## (rough_min: the photoscanned sets' gloss was a studio's: weathered planks and lime plaster read as pale glazed sheets under the
## night sky in the first captures, so each set keeps at least a weathered surface's roughness)
const SETS := {
	"stone": [0.6, 0.0, 0.05, 1.0, 0.62], "ashlar": [0.6, 0.0, 0.05, 1.0, 0.62], "hewn": [0.6, 0.0, 0.06, 0.6, 0.6],
	"timber": [0.65, 0.0, 0.12, 1.0, 0.7], "iron": [0.15, 0.35, 0.08, 0.8, 0.38], "wax": [0.1, 0.0, 0.1, 0.5, 0.45],
	"cloth": [0.8, 0.0, 0.12, 0.8, 0.8], "thatch": [0.7, 0.0, 0.1, 1.0, 0.75], "daub": [0.7, 0.0, 0.08, 0.8, 0.78],
	"slate": [0.3, 0.0, 0.14, 1.0, 0.5],
	"bounty": [0.6, 1.0, 0.07, 1.0, 0.68], "lamps": [0.5, 1.0, 0.07, 1.0, 0.6],      # (unique bakes in weathered wood: 0.46 and 0.35 as baked, a varnished post)
}
## light kind -> [colour, energy, flicker, grain, dark glass colour]
const GLOWS := {
	"window": [Color(1.0, 0.55, 0.22), 1.05, 0.2, 0.45, Color(0.05, 0.045, 0.04)],      ## (1 Dec: 3.2 was a flat orange slab over the 1.15 glow line; leaded lights now, PANES)
	"pane": [Color(1.0, 0.58, 0.26), 0.9, 0.15, 0.6, Color(0.07, 0.055, 0.04)],     ## small leaded panes lit from inside (the Salt Ship's stern windows, 1 Dec)
	"glass": [Color(1.0, 0.5, 0.18), 1.3, 0.3, 0.3, Color(0.35, 0.2, 0.08)],
	"flame": [Color(1.0, 0.52, 0.16), 7.0, 0.5, 0.2, Color(0.3, 0.12, 0.03)],
	"rune": [Color(0.45, 0.66, 1.0), 2.4, 0.08, 0.15, Color(0.05, 0.06, 0.09)],
	"orb": [Color(0.5, 0.7, 1.0), 2.6, 0.12, 0.1, Color(0.4, 0.5, 0.7)],
	"coal": [Color(1.0, 0.3, 0.07), 2.6, 0.35, 0.8, Color(0.08, 0.03, 0.02)],
}

## Lit windows drawn as leaded lights (w2_glow.gdshader `panes`: panes per metre across); the Salt Ship's small panes are each one
## light already (its own pane mesh), so they keep a faint leading only
const PANES := {"window": 4.5, "pane": 0.0}

static var _mats := {}
static var _scenes := {}


static func release() -> void:
	_mats.clear()
	_scenes.clear()


static func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## The material for a glb material name (w2s_ / w2b_ / w2c_ / w2e_), cached. Null for a name of another scheme.
static func mat(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var kind := name.get_slice("_", 0)
	var rest := name.substr(kind.length() + 1).get_slice(".", 0)
	var m: ShaderMaterial = null
	match kind:
		"w2s", "w2c", "w2b":
			m = ShaderMaterial.new()
			m.shader = CLOTH if kind == "w2c" else SURFACE
			var base := (T + "props_w2/%s_" % rest) if kind == "w2b" else (T + "r37_%s_" % rest)
			if kind != "w2b" and ResourceLoader.exists(T + "props_w2/w2set_%s_albedo.png" % rest):
				base = T + "props_w2/w2set_%s_" % rest          # the photoscanned set (tools/blender/props_w2/w2_sets.py) over the hand-made one
			m.set_shader_parameter(&"albedo_tex", _tex(base + "albedo.png"))
			m.set_shader_parameter(&"normal_tex", _tex(base + "normal.png"))
			m.set_shader_parameter(&"orm_tex", _tex(base + "orm.png"))
			var p: Array = SETS.get(rest, [0.5, 1.0 if kind == "w2b" else 0.0, 0.07, 1.0, 0.45 if kind == "w2b" else 0.0])
			if kind == "w2c":
				m.set_shader_parameter(&"sky_fill", float(p[2]))
			else:
				m.set_shader_parameter(&"rough_min", float(p[4]))
				m.set_shader_parameter(&"use_vcol", 0.0 if kind == "w2b" else 1.0)
				m.set_shader_parameter(&"porosity", float(p[0]))
				m.set_shader_parameter(&"metal_k", float(p[1]))
				m.set_shader_parameter(&"sky_fill", float(p[2]))
				m.set_shader_parameter(&"normal_k", float(p[3]))
		"w2e":
			var g: Array = GLOWS.get(rest, GLOWS.glass)
			m = ShaderMaterial.new()
			m.shader = GLASS if rest == "glass" else GLOW
			m.set_shader_parameter(&"glow_col", g[0])
			m.set_shader_parameter(&"energy", float(g[1]))
			m.set_shader_parameter(&"flick", float(g[2]))
			m.set_shader_parameter(&"glass_col", g[4])
			if rest != "glass":
				m.set_shader_parameter(&"grain", float(g[3]))
			if PANES.has(rest):
				m.set_shader_parameter(&"panes", float(PANES[rest]))
	if m != null:
		m.resource_name = name
	_mats[name] = m
	return m


static func scene(file: String) -> PackedScene:
	if not _scenes.has(file):
		_scenes[file] = load(M + file) as PackedScene if ResourceLoader.exists(M + file) else null
	return _scenes[file]


## Dress one MeshInstance3D's surfaces by their material names. Returns true when any surface is a light part.
static func dress_mesh(mi: MeshInstance3D) -> bool:
	var glow := false
	var mesh := mi.mesh
	if mesh == null:
		return false
	# the mesh itself carries the dressed materials too: mesh_chunks.gd's cached chunks of a big piece take the SOURCE mesh's
	# materials, not the node's overrides (the Salt Ship and the Chain Span drew in the glTF's plain white placeholders from
	# the second run on)
	dressed(mesh)
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		if src == null:
			continue
		var m := mat(src.resource_name)
		if m != null:
			mi.set_surface_override_material(s, m)
			if mesh.get_surface_count() == 1:
				mi.material_override = m          # (one material a piece: whatever pass copies the node keeps it)
			if src.resource_name.begins_with("w2e_"):
				glow = true
	return glow


## A copy of `mesh` with the dressed materials set on its surfaces (for a MultiMesh, which takes no per-surface override).
## The imported mesh itself is dressed (no copy: one mesh in memory however many draw it); a dressed material carries its
## name, so dress_mesh() still reads it on a later instance of the same scene.
static func dressed(mesh: Mesh) -> Mesh:
	for s in mesh.get_surface_count():
		var src := mesh.surface_get_material(s)
		if src != null:
			var m := mat(src.resource_name)
			if m != null and m != src:
				mesh.surface_set_material(s, m)
	return mesh


## The model's visual meshes in the glb's own frame: [{name, mesh (dressed), xf}], LODs and collision left out unless asked.
static func parts(file: String, with_lods := false) -> Array:
	var key := "parts:%s:%s" % [file, with_lods]
	if _mats.has(key):
		return _mats[key]
	var out: Array = []
	var ps := scene(file)
	if ps == null:
		return out
	var root := ps.instantiate() as Node3D
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if (not with_lods and nm.contains("_LOD")) or mi.get_parent() is StaticBody3D:
			continue
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != root and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		out.append({"name": nm, "mesh": dressed(mi.mesh), "xf": xf})
	root.free()
	_mats[key] = out
	return out


## Instance `file` under `parent` at `xf` (world), dressed. opts:
##   scale (Vector3, about the origin: the colliders are rebuilt unscaled), shadow (bool, true), lod ([lod0_end, lod1_end] metres,
##   default [40, 110]), far (the last LOD's end, 0 = never), lit (the light parts' `lit`, default 1), layer (collision layer,
##   default Layers.WORLD), keep (a node-name prefix: only those visuals and bodies stay)
static func place(parent: Node3D, file: String, xf: Transform3D, opts := {}) -> Node3D:
	var ps := scene(file)
	if ps == null:
		push_warning("w2_models: no %s" % file)
		return null
	var root := ps.instantiate() as Node3D
	root.name = String(opts.get("name", file.get_basename()))
	parent.add_child(root)
	var sc: Vector3 = opts.get("scale", Vector3.ONE)
	root.global_transform = Transform3D(xf.basis * Basis.from_scale(sc), xf.origin)
	var keep := String(opts.get("keep", ""))
	var lod: Array = opts.get("lod", [40.0, 110.0])
	var far := float(opts.get("far", 0.0))
	var lit := float(opts.get("lit", 1.0))
	var shadow := bool(opts.get("shadow", true))
	var lod_names := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if nm.contains("_LOD"):
			lod_names[nm.get_slice("_LOD", 0)] = true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if mi.get_parent() is StaticBody3D:
			continue
		if keep != "" and not nm.begins_with(keep):
			mi.queue_free()
			continue
		var glow := dress_mesh(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (glow or not shadow) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if glow:
			mi.set_instance_shader_parameter(&"lit", lit)
		var level := 0
		if nm.contains("_LOD"):
			level = int(nm.get_slice("_LOD", 1).left(1))
		var has_lods := lod_names.has(nm.get_slice("_LOD", 0))
		if has_lods:
			var begin := 0.0 if level == 0 else float(lod[level - 1])
			var end := float(lod[level]) if level < 2 else far
			mi.visibility_range_begin = begin
			mi.visibility_range_end = end
			mi.visibility_range_begin_margin = begin * 0.08
			mi.visibility_range_end_margin = end * 0.08
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		elif far > 0.0:
			mi.visibility_range_end = far
			mi.visibility_range_end_margin = far * 0.08
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var layer := int(opts.get("layer", Layers.WORLD))
	for b in root.find_children("*", "StaticBody3D", true, false):
		var body := b as StaticBody3D
		if keep != "" and not String(body.name).begins_with(keep):
			body.queue_free()
			continue
		body.collision_layer = layer
		body.collision_mask = 0
		for c in body.get_children():
			if c is MeshInstance3D:
				c.queue_free()
			elif c is CollisionShape3D and (c as CollisionShape3D).shape is ConcavePolygonShape3D:
				((c as CollisionShape3D).shape as ConcavePolygonShape3D).backface_collision = true   # a hull, a gable: solid from either side
	if not sc.is_equal_approx(Vector3.ONE):
		unscale_bodies(root, xf)
	if Shelter.roofed(file):
		Shelter.roof_of(parent, root)               # its drawn roof, which its own collision leaves out (the rain's shelter finds it)
	if bool(opts.get("solid", true)) and root.find_children("*", "StaticBody3D", true, false).is_empty():
		# a model with no -colonly of its own collides with its drawn LOD0 (1 Dec, the collide audit: Weirford's watch hut was walked through)
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var soft := false                          # (cloth that the wind moves and the light parts: never solid)
			for si in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
				var sm := mi.mesh.surface_get_material(si)
				soft = soft or (sm != null and (sm.resource_name.begins_with("w2c") or sm.resource_name.begins_with("w2e")))
			if not soft and not String(mi.name).contains("_LOD") and mi.mesh != null and not mi.is_queued_for_deletion():
				PropSolids.trimesh(mi, "ModelSolid", parent)
	return root


## A scaled model's colliders, rebuilt at the scaled size in unscaled bodies (a body is never left scaled).
static func unscale_bodies(root: Node3D, unscaled: Transform3D) -> void:
	for n in root.find_children("*", "StaticBody3D", true, false):
		var body := n as StaticBody3D
		var shapes: Array = []
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs == null or not (cs.shape is ConcavePolygonShape3D):
				continue
			var src := cs.shape as ConcavePolygonShape3D
			var gx := cs.global_transform
			# (one native pass over the array: the loop in script was a call a vertex for every scaled model placed)
			var faces: PackedVector3Array = (unscaled.affine_inverse() * gx) * src.get_faces()
			if gx.basis.determinant() < 0.0:
				for i in range(0, faces.size() - 2, 3):
					var t := faces[i + 1]
					faces[i + 1] = faces[i + 2]
					faces[i + 2] = t
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(faces)
			shapes.append([cs, sh])
		body.global_transform = unscaled
		for pair: Array in shapes:
			(pair[0] as CollisionShape3D).shape = pair[1]
			(pair[0] as CollisionShape3D).transform = Transform3D.IDENTITY


## Every light part under `root` set to `v` (0 dark .. 1 lit).
static func set_lit(root: Node, v: float) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s)
			if m is ShaderMaterial and ((m as ShaderMaterial).shader == GLOW or (m as ShaderMaterial).shader == GLASS):
				mi.set_instance_shader_parameter(&"lit", v)
				break
