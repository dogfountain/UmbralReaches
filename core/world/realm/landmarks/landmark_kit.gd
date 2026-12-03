extends RefCounted
## The shared hand of the three signature landmarks (no class_name: preload by path). What every builder here needs and
## the engine does not give it:
##   place()    a Blender model (art/models/landmarks/<name>.glb, its collision as `-colonly` nodes, set names
##              `<part>__<set>`: west_marches_kit.gd's convention) with its far silhouette (<name>_far.glb, meshes at the
##              file's root, vertex colour carrying the colour identity), dressed at the landmarks' one EXPOSURE with a moon rim;
##              returns null (and warns) when the file is not there
##   light()    one unshadowed light with a distance fade, classed for LightPolicy
##   voice()    a looping 3D sound with occlusion (landmark_voice.gd)
##   emit()     a GPU particle emitter (quad, additive, soft)
## Everything runs once at Realm build time; nothing here runs per frame except the voice's quarter-second look.

const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const Voice := preload("res://core/world/realm/landmarks/landmark_voice.gd")
const RockKit := preload("res://core/world/realm/rock_kit.gd")
const DIR := "landmarks/"
## The landmarks' ONE lift for their dressed sets (masonry, timber, iron): the night grade swallows dressed stone, and every landmark
## answers it with this same number and RIM, not a private factor each (30 Nov, the assets audit: x1.18-1.36 here, x1.25-1.6 at the
## Upward Falls, x1.5-2.3 at the Sky Chain, x2 on the Moonbridge's rock, so no two landmarks were the same stone under one moon).
## The library's rock (RockKit: the cliffs and arches) takes no lift at all: it is the stone of every boulder beside it.
const EXPOSURE := 1.4
const RIM := 0.7

static var _soft: Texture2D = null


static func has_model(file: String) -> bool:
	return ResourceLoader.exists(WestKit.M + DIR + file)


## `xf` is the model's world frame. `near_end` is where the near model hands over to the far one. `tint` multiplies each set's
## albedo (EXPOSURE), `rim` adds a rim light (RIM).
static func place(host: Node3D, name: String, xf: Transform3D, near_end := 170.0, tint := Color(EXPOSURE, EXPOSURE, EXPOSURE), rim := RIM) -> Node3D:
	if not has_model(name + ".glb"):
		# (a warning, not a print: a missing model passed every test silently, which is how hermit_camp stayed missing)
		push_warning("LANDMARK %s: art/models/%s%s.glb is missing, skipped" % [host.name, DIR, name])
		return null
	var near := WestKit.place(host, DIR + name + ".glb", xf)
	if near == null:
		return null
	near.name = "Model_" + name
	dress(near, tint, rim)
	if has_model(name + "_far.glb"):
		var ps := WestKit.scene(DIR + name + "_far.glb")
		if ps != null:
			var far_root := ps.instantiate() as Node3D
			for mi in far_root.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.mesh != null:
					FarDetail.register(near, m.mesh, m.transform, near_end, FarDetail.far_material(), false)
			far_root.free()
	FarDetail.near_ends(near, near_end, maxf(8.0, near_end * 0.12))
	return near


## The hero rock of a landmark model (its `*__rock*` meshes: the Moonbridge's arch, the Falling Mountain's cliff) drawn as the rock
## library is drawn (rock_baked.gdshader over the model's own baked atlas `atlas`, res path without _n.png / _m.png:
## tools/blender/hero_rock_lib.py) in `style`, so it is the same stone as every outcrop and boulder beside it, with no albedo lift
## (30 Nov, the assets audit ART-1/ART-5: the old triplanar RockKit stone lifted 1.25x and 2x). A model built before the atlas
## (no UVs) falls back to RockKit's triplanar stone in the same style, unlifted. `extra`: rock_baked uniforms over the style's.
static func hero_rock(model: Node3D, atlas: String, style: String, extra := {}) -> void:
	var m: Material = RockKit.atlas_material(atlas, style, extra)
	if m == null:
		m = RockKit.material(style)
	for n in model.find_children("*__rock*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = m


## Every dressed set under `root` lifted by `tint` with a rim, one copy per source material (keyed by the material itself: a name key
## cut at its first "_" made every `w2s_*` set one material).
static func dress(root: Node3D, tint := Color(EXPOSURE, EXPOSURE, EXPOSURE), rim := RIM) -> void:
	var lit := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		if m == null:
			continue
		var key: StandardMaterial3D = m
		if not lit.has(key):
			var d := m.duplicate() as StandardMaterial3D
			d.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g, m.albedo_color.b * tint.b, m.albedo_color.a)
			if rim > 0.0:
				d.rim_enabled = true
				d.rim = rim
				d.rim_tint = 0.9
			lit[key] = d
		mi.material_override = lit[key]


## A point light with a distance fade, classed for LightPolicy (`cls`: lamp, fill, hero_fill ...). Not shadowed.
static func light(host: Node3D, nm: String, at: Vector3, col: Color, energy: float, range_m: float, cls: StringName, fade_begin := 60.0, fade_len := 18.0, fog := 0.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = nm
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.2
	l.light_specular = 0.3
	l.light_volumetric_fog_energy = fog
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = fade_begin
	l.distance_fade_length = fade_len
	l.set_meta(&"light_class", cls)
	l.set_meta(&"base", {"e": energy, "r": range_m, "a": 1.2})
	host.add_child(l)
	l.global_position = at
	return l


static func voice(host: Node3D, nm: String, at: Vector3, stream: AudioStream, db: float, unit: float, reach: float) -> Node3D:
	var v := Voice.new()
	v.name = nm
	v.stream = stream
	v.level_db = db
	v.unit = unit
	v.reach = reach
	host.add_child(v)
	v.global_position = at
	return v


static func soft_tex() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft = t
	return _soft


static func ramp(a: float, peak: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, peak), Color(1, 1, 1, peak * a), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## An additive billboard quad of `size` and colour `col` (soft: a radial falloff), for a particle emitter's draw pass.
static func quad(size: Vector2, col: Color, soft := true) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 1.2
	m.distance_fade_max_distance = 4.0
	if soft:
		m.albedo_texture = soft_tex()
	q.material = m
	return q


## A world-space emitter at `at` that stops drawing past `range_end` metres (0: never). `aabb` is its visibility box.
static func emit(parent: Node3D, nm: String, at: Vector3, amount: int, life: float, pm: ParticleProcessMaterial, mesh: Mesh, aabb: AABB, range_end := 0.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = nm
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.explosiveness = 0.0
	p.local_coords = false
	p.visibility_aabb = aabb
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		p.visibility_range_end = range_end
		p.visibility_range_end_margin = range_end * 0.1
		p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	return p


## A flat disc/plane card with a shader material (shadows off, never culled by the cull pass). `at` is a WORLD point (the card keeps
## its parent's rotation): a caller in a local frame passes `frame * local`.
static func card(parent: Node3D, nm: String, mesh: Mesh, mat: Material, at: Vector3, visible_end := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(Groups.CULL_SKIP)
	if visible_end > 0.0:
		mi.visibility_range_end = visible_end
		mi.visibility_range_end_margin = visible_end * 0.1
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)
	mi.global_position = at
	return mi


static func shader_mat(path: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path) as Shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## A vertical ribbon through `pts` (local, top to bottom), `widths[i]` across at each along local X, facing local +Z:
## UV.x across 0..1, UV.y the metres along the path (what fall_sheet.gdshader reads).
static func ribbon(pts: Array, widths: Array, bow := 0.0) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	var run := 0.0
	var cols := 2 if bow == 0.0 else 9       # (1 Dec, the tour: a flat two-vertex sheet read as a thin plane from the side) `bow` bellies it out
	for i in pts.size():
		var p: Vector3 = pts[i]
		if i > 0:
			run += p.distance_to(pts[i - 1])
		var hw := float(widths[i]) * 0.5
		for c in cols:
			var sx := float(c) / float(cols - 1) * 2.0 - 1.0
			verts.append(p + Vector3(sx * hw, 0.0, bow * hw * (1.0 - sx * sx)))
			uvs.append(Vector2((sx + 1.0) * 0.5, run))
			nrm.append(Vector3(2.0 * bow * sx, 0.0, 1.0).normalized())
		if i > 0:
			for c in cols - 1:
				var b := (i - 1) * cols + c
				idx.append_array(PackedInt32Array([b, b + 1, b + cols, b + 1, b + cols + 1, b + cols]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## `ribbon`'s length (the sum of its segments).
static func ribbon_len(pts: Array) -> float:
	var s := 0.0
	for i in range(1, pts.size()):
		s += (pts[i] as Vector3).distance_to(pts[i - 1])
	return s


## A tinted fog volume (an ellipsoid of `size`, centred at `at`): the teal at the falls, the violet at the arch.
static func fog(parent: Node3D, nm: String, at: Vector3, size: Vector3, albedo: Color, emission: Color, density: float) -> FogVolume:
	var f := FogVolume.new()
	f.name = nm
	f.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	f.size = size
	var m := FogMaterial.new()
	m.albedo = albedo
	m.emission = emission
	m.density = density
	m.edge_fade = 0.35
	f.material = m
	parent.add_child(f)
	f.global_position = at
	return f
