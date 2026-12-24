extends Node
## THE WEATHER'S COVER ON EVERY PROP, BUILDING AND MODEL (docs/world_aaa/weather_world.md). The world's hand-written shaders (the ground,
## the grass and leaves, the bark, the rocks, the water, the people) call surface_cover.gdshaderinc themselves; everything else in the
## Realm is a StandardMaterial3D, from the imported Blender GLBs (the glTF importer makes them) and the code-built kits. A StandardMaterial3D
## cannot read the cover, so each one becomes a ShaderMaterial of ONE master PBR shader with the cover in it (cover_master.gdshader's code,
## made per render state: cull mode, alpha scissor, vertex colour, triplanar (local or world), shadows, texture filter and repeat), its
## parameters copied over:
## albedo colour and texture, roughness and metallic with their texture channels, normal map and scale, ambient occlusion, emission (add
## or multiply), UV1 scale and offset, scissor threshold. The same PBR terms the engine's own BaseMaterial3D shader computes, so a dry night
## looks as it did.
##
## When: every MeshInstance3D and MultiMeshInstance3D that enters the tree is looked at once at the end of its frame (builders set their
## materials just after add_child), as FadeGuard does; a material is converted once and shared (the cache is keyed on the material), and a
## mesh resource's own surfaces are converted in place (so every instance of a GLB shares one). Left as they are: transparent and
## additive materials, unshaded ones, billboards, detail, refraction, subsurface, clearcoat, anisotropy, height maps,
## distance and proximity fades, per-vertex shading, a bed of coals (`can`), and anything already a ShaderMaterial. `--no-cover-mat` leaves
## everything alone (A/B).
##
## WHAT BURNS, OVER THE STORM'S AIR: the haze pass (weather_fx.gd) hazes a flame by the depth of the land behind it. A material whose shader
## includes wx_haze.gdshaderinc dims itself instead, and is lifted over that pass here (OVER_AIR); the particles' StandardMaterial3D
## (Vfx's sparks, dust and trails) are remade as a shader that does (`to_through`).
## Cost: one extra uniform branch per pixel on a clear night; the cover's reads while a cover lies. Variants made so far are listed by
## `shaders()` for the loading cover (stream_warm.gd draws each once). Load by path (no class_name).

const NodeHooks := preload("res://core/util/node_hooks.gd")
const MASTER := "res://core/weather/cover_master.gdshader"
const CHECK_PER_FRAME := 400

static var _shaders := {}                ## variant key -> Shader
static var _mats := {}                   ## StandardMaterial3D (instance id) -> ShaderMaterial
static var _mesh_done := {}              ## Mesh (instance id) -> true
static var _src := ""
static var _hazed := {}                  ## Shader (instance id) -> it dims itself by the storm's haze
static var _through := {}                ## render state -> the particle shader for it (to_through)
const HAZE_INC := "res://core/weather/wx_haze.gdshaderinc"
const OVER_AIR := 12                     ## added to such a material's render priority: 0 .. 10 come over the air pass (10) in their own order
static var converted := 0                ## (tests, the report)
static var skipped := 0

var _queue: Array = []


static func attach(root: Node) -> void:
	var tree := root.get_tree()
	if tree == null or root.has_meta(&"cover_materials") or "--no-cover-mat" in OS.get_cmdline_user_args():
		return
	root.set_meta(&"cover_materials", true)
	var n := (load("res://core/weather/cover_materials.gd") as GDScript).new() as Node
	n.name = "CoverMaterials"
	root.add_child(n)


func _ready() -> void:
	NodeHooks.watch(self, &"GeometryInstance3D", _on_added)      # one node_added hook for the tree (core/util/node_hooks.gd, perf audit PERF-8)
	# whatever was built before this node existed
	_scan.call_deferred(get_tree().root)


func _exit_tree() -> void:
	reset()


func _scan(n: Node) -> void:
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		_queue.append(weakref(c))


func _on_added(n: Node) -> void:
	if n is MeshInstance3D or n is MultiMeshInstance3D or n is GPUParticles3D:
		_queue.append(weakref(n))


func _process(_dt: float) -> void:
	var k := 0
	while not _queue.is_empty() and k < CHECK_PER_FRAME:
		var w: WeakRef = _queue.pop_back()
		var n: Variant = w.get_ref()
		k += 1
		if n is GeometryInstance3D and is_instance_valid(n):
			cover(n as GeometryInstance3D)


## Give one node's materials the cover.
static func cover(g: GeometryInstance3D) -> void:
	_lift(g.material_override)
	_lift(g.material_overlay)
	if g is GPUParticles3D:
		_sparks(g as GPUParticles3D)
		return
	if g.has_meta(&"no_cover"):
		return
	# a skinned mesh is a person or a beast: the people's cover (snow on the shoulders, wet cloth), never puddles
	var ch := g is MeshInstance3D and ((g as MeshInstance3D).skin != null or g.get_parent() is Skeleton3D)
	if g.material_override is StandardMaterial3D:
		var m := to_cover(g.material_override as StandardMaterial3D, ch)
		if m != null:
			g.material_override = m
		return
	if g.material_override != null:
		return
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
		var mi := g as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var so := mi.get_surface_override_material(s)
			_lift(so)
			if so is StandardMaterial3D:
				var m2 := to_cover(so as StandardMaterial3D, ch)
				if m2 != null:
					mi.set_surface_override_material(s, m2)
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		cover_mesh(mesh, ch)


static func cover_mesh(mesh: Mesh, ch := false) -> void:
	var id := mesh.get_instance_id()
	if _mesh_done.has(id):
		return
	_mesh_done[id] = true
	for s in mesh.get_surface_count():
		var sm := mesh.surface_get_material(s)
		_lift(sm)
		if sm is StandardMaterial3D:
			var m := to_cover(sm as StandardMaterial3D, ch)
			if m != null:
				mesh.surface_set_material(s, m)


## A material that dims itself by the storm's haze is drawn after the haze.
static func _lift(m: Material) -> void:
	var sm := m as ShaderMaterial
	if sm == null or sm.shader == null or sm.render_priority > 10:
		return
	var id := sm.shader.get_instance_id()
	if not _hazed.has(id):
		_hazed[id] = sm.shader.code.contains(HAZE_INC)
	if _hazed[id]:
		sm.render_priority += OVER_AIR


## A particle system's draw materials: lifted, or remade so that they can be.
static func _sparks(g: GPUParticles3D) -> void:
	if g.material_override is StandardMaterial3D:
		var m := to_through(g.material_override as StandardMaterial3D)
		if m != null:
			g.material_override = m
	for i in g.draw_passes:
		var mesh := g.get_draw_pass_mesh(i)
		if mesh == null or _mesh_done.has(mesh.get_instance_id()):
			continue
		_mesh_done[mesh.get_instance_id()] = true
		for s in mesh.get_surface_count():
			var sm := mesh.surface_get_material(s)
			_lift(sm)
			if sm is StandardMaterial3D:
				var m := to_through(sm as StandardMaterial3D)
				if m != null:
					mesh.surface_set_material(s, m)


## An unlit see-through particle StandardMaterial3D as a shader that dims itself by the storm's haze (cached), or null when it asks for
## something this does not draw. Its values are copied as they are now: not for a material that is animated.
static func to_through(m: StandardMaterial3D) -> ShaderMaterial:
	var id := -m.get_instance_id()                     # (apart from to_cover's keys)
	if _mats.has(id):
		return _mats[id]
	_mats[id] = null
	if m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or m.render_priority != 0 or m.next_pass != null:
		return null
	if m.blend_mode != BaseMaterial3D.BLEND_MODE_ADD and m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return null
	if m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED and m.billboard_mode != BaseMaterial3D.BILLBOARD_PARTICLES:
		return null
	if m.no_depth_test or m.proximity_fade_enabled or m.grow or m.fixed_size or m.use_point_size or m.refraction_enabled or m.uv1_triplanar or m.detail_enabled or m.vertex_color_is_srgb:
		return null
	if m.particles_anim_h_frames > 1 or m.particles_anim_v_frames > 1 or m.uv1_scale != Vector3.ONE or m.uv1_offset != Vector3.ZERO:
		return null
	if m.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED and m.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA:
		return null
	var key := "%d|%d|%d|%d|%s|%s|%s|%s" % [m.blend_mode, m.cull_mode, m.depth_draw_mode, m.billboard_mode, m.billboard_keep_scale, m.use_particle_trails, m.disable_fog, m.vertex_color_use_as_albedo]
	if not _through.has(key):
		var sh := Shader.new()
		sh.code = _through_code(m)
		_through[key] = sh
	var out := ShaderMaterial.new()
	out.shader = _through[key]
	out.resource_name = m.resource_name
	out.render_priority = OVER_AIR
	out.set_shader_parameter("albedo", m.albedo_color)
	out.set_shader_parameter("tex", m.albedo_texture)
	if m.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA:
		out.set_shader_parameter("near", Vector2(m.distance_fade_min_distance, m.distance_fade_max_distance))
	_mats[id] = out
	return out


static func _through_code(m: StandardMaterial3D) -> String:
	var modes: Array[String] = ["blend_add" if m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD else "blend_mix", "unshaded", "shadows_disabled",
		["cull_back", "cull_front", "cull_disabled"][m.cull_mode], ["depth_draw_opaque", "depth_draw_always", "depth_draw_never"][m.depth_draw_mode]]
	if m.use_particle_trails:
		modes.append("particle_trails")
	if m.disable_fog:
		modes.append("fog_disabled")
	var v := ""
	if m.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES:
		v = """	float c = cos(INSTANCE_CUSTOM.x), s = sin(INSTANCE_CUSTOM.x);
	mat4 turned = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3])
		* mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
"""
		if m.billboard_keep_scale:
			v += "	VERTEX *= vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));\n"
	return """shader_type spatial;
render_mode %s;
#include "%s"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 near = vec2(-1.0, 0.0);
void vertex() {
%s}
void fragment() {
	vec4 a = albedo * texture(tex, UV)%s;
	ALBEDO = a.rgb;
	ALPHA = a.a * smoothstep(near.x, near.y, length(VERTEX)) * wx_through(VERTEX, INV_VIEW_MATRIX);
}
""" % [", ".join(modes), HAZE_INC, v, " * COLOR" if m.vertex_color_use_as_albedo else ""]


## Whether the master shader draws this material as the engine would.
static func can(m: BaseMaterial3D) -> bool:
	# a bed of coals (its ember mask is drawn in code: Brazier.ember_mask) is lit and put out through its own material, and holds no snow
	if m.emission_enabled and m.emission_texture != null and m.emission_texture.resource_path == "":
		return false
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		return false
	if m.has_meta(&"no_cover"):
		return false
	if m.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	if m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or m.uv2_triplanar or m.detail_enabled:
		return false
	if m.refraction_enabled or m.subsurf_scatter_enabled or m.backlight_enabled or m.clearcoat_enabled:
		return false
	if m.rim_enabled and m.rim_texture != null:
		return false
	if m.anisotropy_enabled or m.heightmap_enabled or m.grow or m.proximity_fade_enabled or m.no_depth_test or m.use_point_size:
		return false
	if m.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED or m.fixed_size or m.use_particle_trails:
		return false
	if m.diffuse_mode != BaseMaterial3D.DIFFUSE_BURLEY or (m.specular_mode != BaseMaterial3D.SPECULAR_SCHLICK_GGX and m.specular_mode != BaseMaterial3D.SPECULAR_DISABLED):
		return false
	if m.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY or m.vertex_color_use_as_albedo and m.vertex_color_is_srgb:
		return false
	if m.next_pass != null or m.render_priority != 0:
		return false
	return true


static func _key(m: BaseMaterial3D) -> String:
	return "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [1 if _is_cloth(m) else 0, (2 if m.uv1_world_triplanar else 1) if m.uv1_triplanar else 0, m.cull_mode, 1 if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0, 1 if m.vertex_color_use_as_albedo else 0,
		1 if m.disable_receive_shadows else 0, 1 if m.specular_mode == BaseMaterial3D.SPECULAR_DISABLED else 0, m.texture_filter, 1 if m.texture_repeat else 0, 1 if m.rim_enabled else 0]


## The world's one cloth (west_marches_kit.gd's "cloth", by its map: caches and merges carry no meta): its shader lets go of what hangs free
## (core/world/reactive/cloth_free.gd).
static func _is_cloth(m: BaseMaterial3D) -> bool:
	return m.vertex_color_use_as_albedo and m.albedo_texture != null and m.albedo_texture.resource_path.ends_with("r37_cloth_albedo.png")


## The master shader for a render state (made once).
static func shader_for(m: BaseMaterial3D) -> Shader:
	var key := _key(m)
	if _shaders.has(key):
		return _shaders[key]
	if _src == "":
		_src = (load(MASTER) as Shader).code
	var cull: String = ["cull_back", "cull_front", "cull_disabled"][m.cull_mode]
	var modes := "blend_mix, depth_draw_opaque, %s, diffuse_burley, %s" % [cull, "specular_disabled" if m.specular_mode == BaseMaterial3D.SPECULAR_DISABLED else "specular_schlick_ggx"]
	if m.disable_receive_shadows:
		modes += ", shadows_disabled"
	var filt: String = ["filter_nearest", "filter_linear", "filter_nearest_mipmap", "filter_linear_mipmap", "filter_nearest_mipmap_anisotropic", "filter_linear_mipmap_anisotropic"][clampi(m.texture_filter, 0, 5)]
	var rep := "repeat_enable" if m.texture_repeat else "repeat_disable"
	var code := _src.replace("render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;", "render_mode %s;" % modes)
	code = code.replace("filter_linear_mipmap_anisotropic, repeat_enable", "%s, %s" % [filt, rep])
	if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		code = code.replace("// #define COVER_SCISSOR", "#define COVER_SCISSOR")
	if m.vertex_color_use_as_albedo:
		code = code.replace("// #define COVER_VCOL", "#define COVER_VCOL")
	if m.rim_enabled:
		code = code.replace("// #define COVER_RIM", "#define COVER_RIM")
	if m.uv1_triplanar:
		code = code.replace("// #define COVER_TRI\n", "#define COVER_TRI\n")
		if m.uv1_world_triplanar:
			code = code.replace("// #define COVER_TRI_WORLD", "#define COVER_TRI_WORLD")
	if _is_cloth(m):
		code = code.replace("// #define COVER_CLOTH", "#define COVER_CLOTH")
	var sh := Shader.new()
	sh.code = code
	_shaders[key] = sh
	return sh


## The ShaderMaterial for a StandardMaterial3D (cached), or null when the master shader cannot draw it.
static func to_cover(m: StandardMaterial3D, character := false) -> ShaderMaterial:
	var id := m.get_instance_id() * 2 + (1 if character else 0)
	if _mats.has(id):
		return _mats[id]
	if not can(m):
		_mats[id] = null
		skipped += 1
		return null
	var sm := ShaderMaterial.new()
	sm.shader = shader_for(m)
	sm.resource_name = m.resource_name
	sm.set_shader_parameter("albedo", m.albedo_color)
	sm.set_shader_parameter("texture_albedo", m.albedo_texture)
	sm.set_shader_parameter("roughness", m.roughness)
	sm.set_shader_parameter("texture_roughness", m.roughness_texture)
	sm.set_shader_parameter("rough_ch", _ch(m.roughness_texture_channel))
	sm.set_shader_parameter("metallic", m.metallic)
	sm.set_shader_parameter("texture_metallic", m.metallic_texture)
	sm.set_shader_parameter("metallic_ch", _ch(m.metallic_texture_channel))
	sm.set_shader_parameter("specular", m.metallic_specular)
	sm.set_shader_parameter("use_normal", m.normal_enabled and m.normal_texture != null)
	sm.set_shader_parameter("texture_normal", m.normal_texture)
	sm.set_shader_parameter("normal_scale", m.normal_scale)
	sm.set_shader_parameter("use_ao", m.ao_enabled and m.ao_texture != null)
	sm.set_shader_parameter("texture_ao", m.ao_texture)
	sm.set_shader_parameter("ao_ch", _ch(m.ao_texture_channel))
	sm.set_shader_parameter("ao_light_affect", m.ao_light_affect)
	sm.set_shader_parameter("use_emission", m.emission_enabled)
	sm.set_shader_parameter("emission", m.emission)
	sm.set_shader_parameter("emission_energy", m.emission_energy_multiplier * (m.emission_intensity / 1000.0 if ProjectSettings.get_setting("rendering/lights_and_shadows/use_physical_light_units", false) else 1.0))
	sm.set_shader_parameter("texture_emission", m.emission_texture)
	sm.set_shader_parameter("emission_mul", m.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY)
	sm.set_shader_parameter("uv1_scale", m.uv1_scale)
	sm.set_shader_parameter("uv1_offset", m.uv1_offset)
	sm.set_shader_parameter("uv1_blend_sharpness", m.uv1_triplanar_sharpness)
	sm.set_shader_parameter("alpha_scissor", m.alpha_scissor_threshold)
	sm.set_shader_parameter("cover_mode", 1 if character else 0)
	if m.rim_enabled:
		sm.set_shader_parameter("rim", m.rim)
		sm.set_shader_parameter("rim_tint", m.rim_tint)
	if m.roughness_texture != null:
		sm.set_shader_parameter("rough_min", float(GLOSSY.get(m.roughness_texture.resource_path.get_file(), 0.0)))
	sm.set_shader_parameter("plain", 1.0 if not character and is_plain(m) else 0.0)
	# the close-up grain a plaster asks for and how much of its stains' contrast it gives up (cover_master.gdshader): by its meta, and
	# for the lime daub and the abbey's bone-white render by their maps (they reach here from caches and merges that carry no meta)
	var tex := m.albedo_texture.resource_path.get_file() if m.albedo_texture != null else ""
	var daub := tex == "r37_daub_albedo.png" or tex == "oss_abbey_Oss_Bone_albedo.png"
	sm.set_shader_parameter("micro", float(m.get_meta(&"cover_micro", 1.0 if daub else 0.0)))
	sm.set_shader_parameter("calm", float(m.get_meta(&"cover_calm", 0.3 if daub else 0.0)))
	_mats[id] = sm
	converted += 1
	return sm


## Baked prop atlases whose wood and stone came out varnished: they were baked from the photoscans' own roughness (0.45 for weathered
## timber, a lit studio's; w2_models.gd gives those sets a floor, the bakes had none), so every yard fence, grave, fire ring and heap of
## litter shone like wet plastic by a fire. Roughness map -> the bottom of the range its roughness is moved into. By file, as the plaster's grain is.
const GLOSSY := {"easyfences_orm.png": 0.48, "easygraves_orm.png": 0.48, "easyclutter_orm.png": 0.45, "easyfires_orm.png": 0.45, "easyclues_orm.png": 0.45}


## A flat colour with no map at all, lit as a surface: hoops and hinges, bronze, rope, net, hide. It takes the master's procedural pits,
## rust and mottle. Not glass or water (glossy and still), a black void behind an opening, a light part, or the wanderer's own gear.
static func is_plain(m: StandardMaterial3D) -> bool:
	if m.albedo_texture != null or m.roughness_texture != null or m.metallic_texture != null or m.emission_enabled or (m.normal_enabled and m.normal_texture != null):
		return false
	var c := m.albedo_color
	var nm := m.resource_name
	return maxf(c.r, maxf(c.g, c.b)) > 0.03 and m.roughness > 0.3 and not (nm.begins_with("Hero") or nm.begins_with("Staff") or nm.begins_with("WA_") or nm.begins_with("SH_"))


static func _ch(c: int) -> Vector4:
	match c:
		BaseMaterial3D.TEXTURE_CHANNEL_RED:
			return Vector4(1, 0, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
			return Vector4(0, 1, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE:
			return Vector4(0, 0, 1, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA:
			return Vector4(0, 0, 0, 1)
	return Vector4(0.333, 0.333, 0.333, 0)


## Every master-shader variant made so far, plus the common ones, as materials (the loading cover draws each once: stream_warm.gd).
static func warm_materials() -> Array[Material]:
	var out: Array[Material] = []
	var base := StandardMaterial3D.new()
	base.uv1_triplanar = true
	base.uv1_world_triplanar = true
	shader_for(base)
	base.uv1_triplanar = false
	base.uv1_world_triplanar = false
	# the kit's masonry (OssKit after RealmAssets.material_pass): world-triplanar, anisotropic, tinted, with a lit rim
	var kit := StandardMaterial3D.new()
	kit.uv1_triplanar = true
	kit.uv1_world_triplanar = true
	kit.vertex_color_use_as_albedo = true
	kit.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for rim in [false, true]:
		for cull in [BaseMaterial3D.CULL_BACK, BaseMaterial3D.CULL_DISABLED]:
			kit.rim_enabled = rim
			kit.cull_mode = cull
			shader_for(kit)
	for cull in [BaseMaterial3D.CULL_BACK, BaseMaterial3D.CULL_DISABLED]:
		for sc in [false, true]:
			for vc in [false, true]:
				base.cull_mode = cull
				base.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if sc else BaseMaterial3D.TRANSPARENCY_DISABLED
				base.vertex_color_use_as_albedo = vc
				shader_for(base)
	base.cull_mode = BaseMaterial3D.CULL_DISABLED
	base.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	base.vertex_color_use_as_albedo = true
	base.albedo_texture = load("res://art/textures/r37_cloth_albedo.png")
	shader_for(base)
	for key: String in _shaders:
		var sm := ShaderMaterial.new()
		sm.shader = _shaders[key]
		out.append(sm)
	return out


## Forget everything (a night torn down: the materials belong to its build).
static func reset() -> void:
	_mats.clear()
	_mesh_done.clear()
	_hazed.clear()
