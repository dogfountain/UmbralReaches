extends RefCounted
## The AAA wanderer's materials in game (art/models/aaa/wanderer.glb): the tiled weave detail on the cloth and the old glow drivers.
##
## The glb carries baked, shared StandardMaterial3Ds (WA_Cloth, WA_Gear, WA_Skin, WA_Glass, WA_Orb ...). setup() duplicates the four that
## need driving ONCE per model instance (so the imported resources are never touched and everything is freed with the model) and sets:
##   * WA_Cloth: a fine linen weave (multiply albedo + detail normal, tiled by UV2: metres / WEAVE_TILE) over the baked woollens: the macro
##     variation (fading, grime, folds) is baked, the thread-level detail is tiled, so it holds up at 1 m and does not alias at 5 m;
##   * the glow drivers of the old shaders (wanderer_gear.gdshader, wanderer_orb.gdshader), as emission multipliers:
##     rune_boost on the trims (WA_Cloth) and the staff's runes (WA_Gear), lantern_glow on the glass (WA_Glass), orb_boost on the orb (WA_Orb).
## Level of detail: the glb carries G_<part>_LOD1 (50% of the triangles) and _LOD2 (25%) beside the full G_<part>; setup() gives each its
## visibility range (LOD0 under D1, LOD1 D1..D2, LOD2 beyond D2, no fade, a 1.5 m margin against flicker) and update_lod() switches the
## cloth chains (ClothSprings.set_lod: 21 chains, then 17, then 9) at the same distances, with hysteresis.
## tick() writes four floats; no allocations. CharacterRig computes the values (character_rig.gd: lantern light energy / 1.85, _rune,
## (_gesture + _cast_glow) * 0.35 + charge * 0.2); wanderer_clips.gd _gear() is the place to call it.
## No class_name (project rule): const WLook := preload("res://core/player/wanderer_look.gd")

const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const ClothBody := preload("res://core/anim/cloth_body.gd")
const D1 := 12.0                       ## metres from the camera where LOD1 starts
const D2 := 26.0                       ## and LOD2
const UV2_TILES := 2.2
## (30 Nov, CAM-23) the lens may come right in against a wall now (the boom's 0.3 m minimum): what of him lies nearer the lens
## than NEAR_FULL dissolves in a pixel dither (a discard in the opaque pass, never the alpha pipeline), gone inside NEAR_GONE.
const NEAR_GONE := 0.3
const NEAR_FULL := 0.7
const WEAVE := "res://art/models/aaa/wanderer_weave.png"
const WEAVE_N := "res://art/models/aaa/wanderer_weave_n.png"

var cloth: StandardMaterial3D                 ## the glb's WA_Cloth, duplicated: the values (the meshes draw cloth_sm, its shader twin)
var cloth_sm: ShaderMaterial                  ## WA_Cloth as core/player/wanderer_cloth.gdshader: the garments pushed out of the body
var gear: StandardMaterial3D
var glass: StandardMaterial3D
var orb: StandardMaterial3D
var _orb_emission := Color.WHITE              ## the glb's own orb emission (the Hollow Core's violet), put back by tint_orb(null)
var _e_cloth := 1.0
var _e_gear := 1.0
var _e_glass := 1.0
var _e_orb := 1.0
var lod := 0
const SNOW := "res://core/player/wanderer_snow.gdshader"
const CLOTH_SHADER := "res://core/player/wanderer_cloth.gdshader"
## The garments the body pushes (core/anim/cloth_body.gd, core/anim/cloth_push.gdshaderinc) and each one's thickness over what is
## under it (m): the coat over the tunic, the mantle and the hood over the coat, the sleeves and their bell cuffs over the arms.
## The trousers (G_Thigh, G_Shin) are the body here: they are not pushed, they push.
## The body the capsules are fitted to (core/anim/cloth_body.gd): skin, hair, trousers, boots, gloves (not the satchel, the belt
## gear, the staff or the lantern, which hang off him).
const BODY_MESHES: Array[String] = ["G_BodyHead", "G_Hair", "G_Thigh", "G_Shin", "G_Boot", "G_Glove"]
const ARM_FROM := 0.6                  ## the upper arm's capsule starts this far down it (it leaves the coat's shoulder at 0.3-0.45)
const ARM_R := 0.066                   ## m: and is the sleeve's own inside (tools/blender/aaa/wanderer_sleeves.py UP_R 0.084, its folds 0.074)
const PUSH_PADS := {"G_Coat": 0.004, "G_Tunic": 0.002, "G_Mantle": 0.004, "G_Hood": 0.004, "G_Tail": 0.004, "G_Sleeve": 0.003, "G_Bell": 0.003}
## The legs under the robe dyed dark (the cloth shader's `dye`: the atlas has the trousers plain grey and the wraps pale cream;
## they show where the robe parts or lifts: in the saddle, a sprint, a strafe): charcoal wool, dark brown wraps.
const DYES := {"G_Thigh": Color(0.43, 0.39, 0.38), "G_Shin": Color(0.43, 0.34, 0.28)}
var _alb_cloth := Color.WHITE                 ## the cloth's and the gear's own albedo and roughness (the weather scales them)
var _rough_cloth := 1.0
var _spec_cloth := 0.5
var _alb_gear := Color.WHITE
var _rough_gear := 1.0
var _snow_mat: ShaderMaterial
var _push_mats: Array = []                    ## the materials core/anim/cloth_body.gd writes the body's capsules into (skeleton meta)
var _wet := -1.0
var _snow := -1.0


## Duplicate and wire the materials of `model` (the instanced wanderer.glb). Returns false when none of them is found.
func setup(model: Node) -> bool:
	var by_name := {}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null or not String(m.resource_name).begins_with("WA_"):
				continue
			var key := String(m.resource_name)
			if not by_name.has(key):
				var d := m.duplicate() as StandardMaterial3D
				d.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER     # the near-lens fade (CAM-23)
				d.distance_fade_min_distance = NEAR_GONE
				d.distance_fade_max_distance = NEAR_FULL
				by_name[key] = d
			mi.set_surface_override_material(i, by_name[key])
	for mi: MeshInstance3D in model.find_children("G_*_LOD*", "MeshInstance3D", true, false):
		var lv := 1 if String(mi.name).contains("_LOD1") else 2
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.visibility_range_begin = D1 if lv == 1 else D2
		mi.visibility_range_begin_margin = 1.5
		mi.visibility_range_end = D2 if lv == 1 else 0.0
		mi.visibility_range_end_margin = 1.5
		var base := model.find_child(String(mi.name).substr(0, String(mi.name).find("_LOD")), true, false) as MeshInstance3D
		if base != null:
			base.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			base.visibility_range_end = D1
			base.visibility_range_end_margin = 1.5
	cloth = by_name.get("WA_Cloth")
	gear = by_name.get("WA_Gear")
	glass = by_name.get("WA_Glass")
	orb = by_name.get("WA_Orb")
	_rune_sent = -1.0                    # (new materials: the next tick writes them all)
	_orb_sent = -1.0
	if cloth != null:
		_e_cloth = cloth.emission_energy_multiplier
		_alb_cloth = cloth.albedo_color
		_rough_cloth = cloth.roughness
		_spec_cloth = cloth.metallic_specular
		if ResourceLoader.exists(WEAVE):
			cloth.detail_enabled = true
			cloth.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			cloth.detail_albedo = load(WEAVE) as Texture2D
			if ResourceLoader.exists(WEAVE_N):
				cloth.detail_normal = load(WEAVE_N) as Texture2D
			cloth.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			cloth.uv2_scale = Vector3(UV2_TILES, UV2_TILES, 1.0)           # UV2 is metres / 0.30; x2.2 = a 0.136 m tile, threads of about 1 mm
		_push_material(model)
	if gear != null:
		_e_gear = gear.emission_energy_multiplier
		_alb_gear = gear.albedo_color
		_rough_gear = gear.roughness
		# leather and wood do not mirror the sky (28 Nov: the baldric across his chest read as a grey band at the glb's 0.5); metal
		# takes its shine from its albedo, not from this, so the buckles and iron keep theirs
		gear.metallic_specular = minf(gear.metallic_specular, 0.18)
	if glass != null:
		_e_glass = glass.emission_energy_multiplier
	if orb != null:
		_e_orb = orb.emission_energy_multiplier
		_orb_emission = orb.emission
	return not by_name.is_empty()


## The staff core's colour in the orb the model draws (L-18, 30 Nov: OrbCore tinted only the hidden procedural body's orb,
## so with the model in, the light, flare and motes changed and the orb itself stayed violet). `c` is the core's HDR
## colour, normalised here (the emission multiplier keeps its brightness); null puts the glb's own back.
func tint_orb(c: Variant) -> void:
	if orb == null:
		return
	if not (c is Color):
		orb.emission = _orb_emission
		return
	var col := c as Color
	var top := maxf(col.r, maxf(col.g, col.b))
	orb.emission = Color(col.r / top, col.g / top, col.b / top) if top > 0.0 else _orb_emission


## WA_Cloth as a ShaderMaterial (core/player/wanderer_cloth.gdshader: the same textures and values) on every surface that drew it,
## each garment given its thickness (PUSH_PADS, an instance parameter; the trousers none) and the material handed to the skeleton
## (meta "cloth_push_mats"), where core/anim/cloth_body.gd writes the body's capsules into it every drawn frame.
func _push_material(model: Node) -> void:
	if not ResourceLoader.exists(CLOTH_SHADER):
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	cloth_sm = ShaderMaterial.new()
	cloth_sm.shader = load(CLOTH_SHADER) as Shader
	var c := cloth
	cloth_sm.set_shader_parameter(&"albedo", c.albedo_color)
	cloth_sm.set_shader_parameter(&"texture_albedo", c.albedo_texture)
	cloth_sm.set_shader_parameter(&"texture_orm", c.roughness_texture)       # one ORM: occlusion R, roughness G, metal B
	cloth_sm.set_shader_parameter(&"roughness", c.roughness)
	cloth_sm.set_shader_parameter(&"metallic", c.metallic)
	cloth_sm.set_shader_parameter(&"specular", c.metallic_specular)
	cloth_sm.set_shader_parameter(&"texture_normal", c.normal_texture)
	cloth_sm.set_shader_parameter(&"normal_scale", c.normal_scale)
	cloth_sm.set_shader_parameter(&"texture_emission", c.emission_texture)
	cloth_sm.set_shader_parameter(&"emission", c.emission)
	cloth_sm.set_shader_parameter(&"emission_energy", c.emission_energy_multiplier)
	cloth_sm.set_shader_parameter(&"detail_on", 1.0 if c.detail_enabled else 0.0)
	cloth_sm.set_shader_parameter(&"texture_detail_albedo", c.detail_albedo)
	cloth_sm.set_shader_parameter(&"texture_detail_normal", c.detail_normal)
	cloth_sm.set_shader_parameter(&"uv1_scale", c.uv1_scale)
	cloth_sm.set_shader_parameter(&"uv1_offset", c.uv1_offset)
	cloth_sm.set_shader_parameter(&"uv2_scale", c.uv2_scale)
	cloth_sm.set_shader_parameter(&"uv2_offset", c.uv2_offset)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var used := false
		for i in mi.mesh.get_surface_count():
			if mi.get_surface_override_material(i) == cloth:
				mi.set_surface_override_material(i, cloth_sm)
				used = true
		if not used:
			continue
		var pad := -1.0
		for k: String in PUSH_PADS:
			if String(mi.name).begins_with(k):
				pad = PUSH_PADS[k]
		mi.set_instance_shader_parameter(&"push_pad", pad)
		if String(mi.name).begins_with("G_Bell"):         # (the bell sleeves' inside drawn dark: wanderer_cloth.gdshader)
			mi.set_instance_shader_parameter(&"inside_dark", 1.0)
		for k: String in DYES:                            # (the legs under the robe, dark: wanderer_cloth.gdshader `dye`)
			if String(mi.name).begins_with(k):
				mi.set_instance_shader_parameter(&"dye", DYES[k])
	_push_mats.append(cloth_sm)
	sk.set_meta(&"cloth_push_pads", PUSH_PADS)
	sk.set_meta(&"cloth_body_meshes", PackedStringArray(BODY_MESHES))
	sk.set_meta(&"cloth_push_mats", _push_mats)
	if not sk.has_meta(&"cloth_arm_fit"):
		# his upper arms as the cloth has them (W98): he has no arm under the sleeve, so the fit took the arm's radius from the tightest
		# cloth near it and its line from the shoulder's joint, which lies INSIDE the coat's shoulder (the coat's own cloth there was
		# "inside the body" in every pose, and more of it each time the cloth round the arm changed: 3,900 -> 6,500 when the old
		# sleeves' narrow end was cut away). The arm is the sleeve's: from where it has left the coat's shoulder to the elbow, as
		# thick as the sleeve is inside: the mantle rides on a raised sleeve, the coat's side gives way to a sleeve laid on it
		sk.set_meta(&"cloth_arm_fit", true)
		for arm: Array in ClothBody.capsules(sk):
			if String(arm[0]).ends_with("UpperArm"):
				arm[1] = (arm[1] as Vector3).lerp(arm[2] as Vector3, ARM_FROM)
				arm[3] = ARM_R


## lantern_glow (1 = the resting flicker), rune_boost (0..1, casting wakes the runes), orb_boost (0..~1).
func tick(lantern_glow: float, rune_boost: float, orb_boost: float) -> void:
	var rune := 1.0 + rune_boost * 2.5
	if rune != _rune_sent:                      # (the cloth and gear glow changes only while a cast wakes the runes: not four material writes a tick at rest)
		_rune_sent = rune
		if cloth != null:
			cloth.emission_energy_multiplier = _e_cloth * rune
			if cloth_sm != null:
				cloth_sm.set_shader_parameter(&"emission_energy", _e_cloth * rune)
		if gear != null:
			gear.emission_energy_multiplier = _e_gear * rune
	if glass != null:
		glass.emission_energy_multiplier = _e_glass * lantern_glow
	if orb != null and orb_boost != _orb_sent:
		_orb_sent = orb_boost
		orb.emission_energy_multiplier = _e_orb * (0.9 + orb_boost) / 0.9


var _rune_sent := -1.0
var _orb_sent := -1.0


## The weather on his clothes (WandererMotion's soak and snow, 0..1, eased there): soaked wool goes darker and takes a wet
## sheen (the leather a little too); snow lies pale on what faces the sky (a pass over the cloth, only while there is snow).
## Writes only when a value moved (a few floats); the snow pass is made once, on the first snow.
func weather(soak: float, snow: float) -> void:
	if cloth == null:
		return
	if absf(soak - _wet) > 0.004:
		_wet = soak
		cloth.albedo_color = _alb_cloth * lerpf(1.0, 0.62, soak)
		cloth.roughness = _rough_cloth * lerpf(1.0, 0.78, soak)
		cloth.metallic_specular = lerpf(_spec_cloth, 0.56, soak)
		if cloth_sm != null:
			cloth_sm.set_shader_parameter(&"albedo", cloth.albedo_color)
			cloth_sm.set_shader_parameter(&"roughness", cloth.roughness)
			cloth_sm.set_shader_parameter(&"specular", cloth.metallic_specular)
		if gear != null:
			gear.albedo_color = _alb_gear * lerpf(1.0, 0.85, soak)
			gear.roughness = _rough_gear * lerpf(1.0, 0.8, soak)
	if absf(snow - _snow) > 0.004:
		_snow = snow
		if snow > 0.01:
			if _snow_mat == null and ResourceLoader.exists(SNOW):
				_snow_mat = ShaderMaterial.new()
				_snow_mat.shader = load(SNOW) as Shader
				_push_mats.append(_snow_mat)              # the snow lies on the cloth as drawn: pushed out of the body too
			if _snow_mat != null:
				_snow_mat.set_shader_parameter(&"snow", snow)
				cloth.next_pass = _snow_mat
				if cloth_sm != null:
					cloth_sm.next_pass = _snow_mat
		else:
			cloth.next_pass = null
			if cloth_sm != null:
				cloth_sm.next_pass = null


## The cloth chains' level for the camera distance `dist` (call a few times a second); rebuilds the simulator only when the level changes.
func update_lod(sk: Skeleton3D, dist: float) -> void:
	var want := lod
	if dist > D2 + 1.5:
		want = 2
	elif dist < D2 - 1.5 and dist > D1 + 1.5:
		want = 1
	elif dist < D1 - 1.5:
		want = 0
	if want != lod:
		lod = want
		ClothSprings.set_lod(sk, lod)


## (10 Dec, 4K pass) The authored model's shadow proxies, the 26 Nov scheme the procedural body had (character_rig.gd _shadow_proxy):
## every part casts nothing itself and two skinned, shadow-only stand-ins on the same skeleton cast for it: the moon's from the
## parts' LOD1 (half the triangles) on LightPolicy.MOON_PROXY_LAYER, the hand lantern's from their LOD2 on LANTERN_PROXY_LAYER.
## The parts were ~37k triangles in ~28 draws in every shadow view, the lantern's six cube faces included. The coat stands in as
## itself (its LOD mesh and cloth material: the skirt's shadow follows the robe simulation); the rest is merged into one mesh a
## light, drawn double-sided with the near-lens fade (wanderer_shadow.gdshader). Call after the robe simulation has embedded the
## coat (WandererClips.setup). `--no-shadow-proxy` (debug A/B) keeps the parts casting as before.
func shadow_proxies(model: Node) -> void:
	if "--no-shadow-proxy" in OS.get_cmdline_user_args():
		return
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	var coat := String(sk.get_meta(&"robe_sim", "G_Coat"))
	var moon: Array[MeshInstance3D] = []
	var lant: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in sk.find_children("G_*", "MeshInstance3D", false, false):
		var nm := String(mi.name)
		if nm.contains("_LOD") or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or mi.skin == null:
			continue
		var l1 := sk.get_node_or_null(NodePath(nm + "_LOD1")) as MeshInstance3D
		var l2 := sk.get_node_or_null(NodePath(nm + "_LOD2")) as MeshInstance3D
		for x: MeshInstance3D in [mi, l1, l2]:
			if x != null:
				x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not mi.visible:
			continue                                 # (the parts WandererLayers hides: the head, hair, eyes, the hood's tail)
		var m1 := l1 if l1 != null else mi
		var m2 := l2 if l2 != null else m1
		if nm == coat or not mi.transform.is_equal_approx(Transform3D.IDENTITY) or (not moon.is_empty() and m1.skin != moon[0].skin):
			_proxy_copy(sk, m1, LightPolicy.MOON_PROXY_LAYER)
			_proxy_copy(sk, m2, LightPolicy.LANTERN_PROXY_LAYER)
		else:
			moon.append(m1)
			lant.append(m2)
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADOW_SHADER) as Shader
	mat.set_shader_parameter(&"near_gone", NEAR_GONE)
	mat.set_shader_parameter(&"near_full", NEAR_FULL)
	for pair: Array in [["MoonShadowProxy", moon, LightPolicy.MOON_PROXY_LAYER], ["LanternShadowProxy", lant, LightPolicy.LANTERN_PROXY_LAYER]]:
		var srcs: Array[MeshInstance3D] = pair[1]
		if srcs.is_empty():
			continue
		var p := _shadow_only(sk, String(pair[0]), _merged(srcs), srcs[0].skin, int(pair[2]))
		p.material_override = mat


const SHADOW_SHADER := "res://core/player/wanderer_shadow.gdshader"


## A shadow-only twin of `src` (same mesh, skin and materials, so the coat's robe embedding and push still shape it).
func _proxy_copy(sk: Skeleton3D, src: MeshInstance3D, layer: int) -> void:
	var p := _shadow_only(sk, String(src.name) + "_Shadow", src.mesh, src.skin, layer)
	p.transform = src.transform
	for s in src.mesh.get_surface_count():
		p.set_surface_override_material(s, src.get_active_material(s))
	var robe: Variant = src.get_instance_shader_parameter(&"robe_on")
	if robe != null:
		p.set_instance_shader_parameter(&"robe_on", robe)


func _shadow_only(sk: Skeleton3D, nm: String, mesh: Mesh, skin: Skin, layer: int) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.name = nm
	p.mesh = mesh
	p.skin = skin
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	p.layers = layer
	p.extra_cull_margin = 1.0                    # (a raised staff or a swung hem reaches out of the rest bounds, as on the procedural body)
	sk.add_child(p)
	p.skeleton = NodePath("..")
	return p


## The first surface of each mesh as one skinned surface (all share the model's one Skin and four weights a vertex).
static func _merged(srcs: Array[MeshInstance3D]) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var b := PackedInt32Array()
	var w := PackedFloat32Array()
	var idx := PackedInt32Array()
	for mi in srcs:
		var a := mi.mesh.surface_get_arrays(0)
		var base := v.size()
		var iv: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var at := idx.size()
		idx.append_array(iv)
		for k in range(at, idx.size()):
			idx[k] += base
		v.append_array(a[Mesh.ARRAY_VERTEX])
		n.append_array(a[Mesh.ARRAY_NORMAL])
		b.append_array(a[Mesh.ARRAY_BONES])
		w.append_array(a[Mesh.ARRAY_WEIGHTS])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_BONES] = b
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
