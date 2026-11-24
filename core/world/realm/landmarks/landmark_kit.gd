extends RefCounted
## The shared hand of the three signature landmarks (no class_name: preload by path). What every builder here needs and
## the engine does not give it:
##   place()    a Blender model (art/models/landmarks/<name>.glb, its collision as `-colonly` nodes, set names
##              `<part>__<set>`: west_marches_kit.gd's convention) with its far silhouette (<name>_far.glb, meshes at the
##              file's root, vertex colour carrying the colour identity), dressed a shade lighter and cooler with a rim;
##              returns null and does nothing when the file is not there yet (the models are authored later)
##   light()    one unshadowed light with a distance fade, classed for LightPolicy
##   voice()    a looping 3D sound with occlusion (landmark_voice.gd)
##   emit()     a GPU particle emitter (quad, additive, soft)
## Everything runs once at Realm build time; nothing here runs per frame except the voice's quarter-second look.

const WestKit := preload("res://core/world/realm/west_marches_kit.gd")
const Voice := preload("res://core/world/realm/landmarks/landmark_voice.gd")
const DIR := "landmarks/"

static var _soft: Texture2D = null


static func has_model(file: String) -> bool:
	return ResourceLoader.exists(WestKit.M + DIR + file)


## `xf` is the model's world frame. `near_end` is where the near model hands over to the far one. `tint` multiplies each set's
## albedo (the night grade swallows dressed stone: the landmarks stand a shade lighter and cooler), `rim` adds a rim light.
static func place(host: Node3D, name: String, xf: Transform3D, near_end := 170.0, tint := Color(1.18, 1.22, 1.36), rim := 0.7) -> Node3D:
	if not has_model(name + ".glb"):
		print("LANDMARK %s: art/models/%s%s.glb not authored yet, skipped" % [host.name, DIR, name])
		return null
	var near := WestKit.place(host, DIR + name + ".glb", xf)
	if near == null:
		return null
	near.name = "Model_" + name
	_dress(near, tint, rim)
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


static func _dress(root: Node3D, tint: Color, rim: float) -> void:
	var lit := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		if m == null:
			continue
		var key := String(mi.name).get_slice("__", 1).get_slice(".", 0).get_slice("_", 0)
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


## A flat disc/plane card with a shader material (shadows off, never culled by the cull pass).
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
static func ribbon(pts: Array, widths: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	var run := 0.0
	for i in pts.size():
		var p: Vector3 = pts[i]
		if i > 0:
			run += p.distance_to(pts[i - 1])
		var hw := float(widths[i]) * 0.5
		verts.append(p + Vector3(-hw, 0.0, 0.0))
		verts.append(p + Vector3(hw, 0.0, 0.0))
		uvs.append(Vector2(0.0, run))
		uvs.append(Vector2(1.0, run))
		nrm.append(Vector3.BACK)
		nrm.append(Vector3.BACK)
		if i > 0:
			var b := (i - 1) * 2
			idx.append_array(PackedInt32Array([b, b + 1, b + 2, b + 1, b + 3, b + 2]))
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
