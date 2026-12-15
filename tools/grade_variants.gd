extends RefCounted
## Looks for tools/spot_shot.gd --vars= (1 Dec, "why is the game so grey"): each one a layer of the night's picture toggled, or a
## candidate change, applied at runtime and undone after its still, so one world load shoots every look of a spot.
##   cur        as it ships
##   nograde    the Grade layer hidden (no grade at all: saturation, hue pull, split tone, contrast, vignette)
##   gradeflat  the grade's saturation push at 1.0 (the rest of the grade kept)
##   nodepth    the depth fog off         novol   the froxel fog off       nohaze  the ground haze (fog height density) off
##   noaerial   the depth fog's sky colour (aerial perspective) off
##   aces       AgX -> ACES at the same exposure (how much the tonemap itself greys)
##   moonwhite  the moon's colour white   noamb   the ambient off
##   optA/optB/optC  the three candidates (see apply)
##   hide+<name glob>                 the Node3Ds of that name hidden (which layer draws a thing: hide+MistBanks)
##   sp+<shader file part>+<param>+<float>   that shader parameter on every drawn material of the shader (sp+flora_leaf+spec+0)
##                                    (it prints LOOK_SP with the count: 0 materials is a look that changed nothing, as the flora's were on
##                                    a warm flora cache on 15 Dec; after a flora rebuild the same look reached 24-32)
##   env                              prints the fog the still was taken in and the Gloom's level (LOOK_ENV: the summit's blue air, 15 Dec)
##   call+<name glob>+<method>+<text>  that method of those nodes with that text, left as it is (call+HengeRaid+set_mood+fight: the raid room's fight light)
##   kids+<name glob>                 prints those nodes' children (LOOK_KIDS: what there is to hide; hide+RiftPlume found the moor's dark mass)
## No class_name: preload by path.

const Atmosphere := preload("res://core/world/atmosphere.gd")

static var _saved := {}

## The weather fog's colour options (1 Dec, Luke: "the fog is grey, and not white and blue/purple like the night"). Each colour the
## weather's air is drawn in (the froxel fog's albedo, the depth fog's light, the weather air's haze and far sheets, the fog banks'
## volumes) keeps its luminance and takes `s` of the way from its own hue to `hue`, then x `lift`. The hues are the clear night's
## own: the moon (0.76, 0.83, 1.0), the sky's lilac (0.4, 0.46, 0.7) and violet (0.42, 0.3, 0.62).
const TINTS := {
	"optA": {"hue": Color(0.86, 0.9, 1.1), "s": 0.8, "lift": 1.2},       # pale moon-white, a breath of blue
	"optB": {"hue": Color(0.6, 0.62, 0.98), "s": 0.8, "lift": 1.05},     # moonlit lilac-blue
	"optC": {"hue": Color(0.46, 0.38, 0.86), "s": 0.9, "lift": 0.85},    # deep blue-violet, darker
}
static var _tint := {}
static var _src := {}           ## [obj, key] -> [the value its system wrote, what we wrote over it]


static func _lum(c: Color) -> float:
	return maxf(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b, 1e-4)


static func _tinted(c: Color) -> Color:
	var h: Color = _tint.hue
	var own := Color(c.r / _lum(c), c.g / _lum(c), c.b / _lum(c))
	var to := Color(h.r / _lum(h), h.g / _lum(h), h.b / _lum(h))
	var d := own.lerp(to, float(_tint.s)) * (_lum(c) * float(_tint.lift))
	return Color(d.r, d.g, d.b, c.a)


static func _read(o: Object, key: String) -> Variant:
	return (o as ShaderMaterial).get_shader_parameter(key.substr(1)) if key.begins_with("@") else o.get(key)


static func _write(o: Object, key: String, v: Variant) -> void:
	if key.begins_with("@"):
		(o as ShaderMaterial).set_shader_parameter(key.substr(1), v)
	else:
		o.set(key, v)


## One colour tinted over what its own system last wrote (a value that is not ours is a new source).
static func _over(o: Object, key: String) -> void:
	if o == null:
		return
	var cur: Variant = _read(o, key)
	if not (cur is Color or cur is Vector3):
		return
	var c: Color = cur if cur is Color else Color((cur as Vector3).x, (cur as Vector3).y, (cur as Vector3).z)
	var k := [o, key]
	if not _src.has(k) or not (_src[k][1] as Color).is_equal_approx(c):
		_src[k] = [cur, Color.BLACK]
	var sc: Variant = _src[k][0]
	var t := _tinted(sc if sc is Color else Color((sc as Vector3).x, (sc as Vector3).y, (sc as Vector3).z))
	_src[k][1] = t
	_write(o, key, t if cur is Color else Vector3(t.r, t.g, t.b))


## Every frame while an option is on (spot_shot runs last in the frame: night_air, weather_fx and the banks have written theirs).
static func tick(n: Node) -> void:
	if _tint.is_empty():
		return
	var env := _env(n)
	_over(env, "volumetric_fog_albedo")
	_over(env, "fog_light_color")
	for fx in n.get_tree().root.find_children("*", "Node", true, false):
		var sc: Script = fx.get_script()
		if sc != null and sc.resource_path == "res://core/weather/weather_fx.gd":
			var am: Variant = fx.get("_air_mat")
			if am is ShaderMaterial:
				_over(am, "@hcol")
				_over(am, "@scol")
	for fv in n.get_tree().root.find_children("*", "FogVolume", true, false):
		var m := (fv as FogVolume).material
		if m is FogMaterial and (m as FogMaterial).albedo.s < 0.35:     # the grey and pale banks (the regions' teal and amber keep theirs)
			_over(m, "albedo")
		elif m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter("alb") != null:
			_over(m, "@alb")


static func _env(n: Node) -> Environment:
	var w := n.get_tree().root.find_world_3d()
	return w.environment if w != null else null


static func _grade(n: Node) -> CanvasLayer:
	return n.get_tree().root.find_child("Grade", true, false) as CanvasLayer


static func _region(n: Node) -> Node:
	for c in n.get_tree().root.find_children("*", "Node", true, false):
		var s: Script = c.get_script()
		if s != null and s.resource_path.ends_with("night_life/region_grade.gd"):
			return c
	return null


## obj.key = v, remembered for the undo.
static func _put(obj: Object, key: String, v: Variant) -> void:
	if obj == null:
		return
	if not _saved.has([obj, key]):
		_saved[[obj, key]] = obj.get(key)
	obj.set(key, v)


static func _param(m: ShaderMaterial, key: String, v: Variant) -> void:
	if not _saved.has([m, "@" + key]):
		_saved[[m, "@" + key]] = m.get_shader_parameter(key)
	m.set_shader_parameter(key, v)


## The grade's saturation base (region_grade.gd scales it by biome and eases toward it): set and arrived at at once.
static func _sat(n: Node, base: float, warm: float) -> void:
	var rect := _grade(n).get_node("Rect") as ColorRect
	var m := rect.material as ShaderMaterial
	var rg := _region(n)
	_param(m, "warm_saturation", warm)
	if rg != null:
		_put(rg, "_base_sat", base)
		rg.call("_choose")
		rg.set("_sat", rg.get("_goal_sat"))
		_param(m, "saturation", rg.get("_goal_sat"))
	else:
		_param(m, "saturation", base)


static func apply(n: Node, look: String, on: bool) -> void:
	if not on:
		for k: Array in _saved:
			var obj: Object = k[0]
			var key: String = k[1]
			if key.begins_with("@"):
				(obj as ShaderMaterial).set_shader_parameter(key.substr(1), _saved[k])
			else:
				obj.set(key, _saved[k])
		_saved.clear()
		_tint = {}
		for k: Array in _src:          # every tinted colour back to what its own system wrote
			_write(k[0], k[1], _src[k][0])
		_src.clear()
		var rg := _region(n)
		if rg != null:
			rg.call("_choose")
		return
	var env := _env(n)
	var moon := n.get_tree().root.find_child("Moon", true, false) as DirectionalLight3D
	match look:
		"nograde":
			_put(_grade(n), "visible", false)
		"gradeflat":
			_sat(n, 1.0, 1.0)
		"nodepth":
			_put(env, "fog_enabled", false)
		"novol":
			_put(env, "volumetric_fog_enabled", false)
		"nohaze":
			_put(env, "fog_height_density", 0.0)
		"noaerial":
			_put(env, "fog_aerial_perspective", 0.0)
		"aces":
			_put(env, "tonemap_mode", Environment.TONE_MAPPER_ACES)
		"moonwhite":
			_put(moon, "light_color", Color(1, 1, 1))
		"noamb":
			_put(env, "ambient_light_energy", 0.0)
		"optA", "optB", "optC":
			_tint = TINTS[look]
		"env":                                                  # prints the air this still was taken in (LOOK_ENV: whose fog is it?)
			var gw := n.get_tree().root.find_child("GloomWorld", true, false)
			print("LOOK_ENV fog light %s x %.2f, depth %.0f..%.0f curve %.2f density %.4f, sky affect %.2f, aerial %.2f; volumetric %s density %.4f albedo %s emission %s x %.2f; gloom %s" % [
				env.fog_light_color, env.fog_light_energy, env.fog_depth_begin, env.fog_depth_end, env.fog_depth_curve, env.fog_density, env.fog_sky_affect,
				env.fog_aerial_perspective, env.volumetric_fog_enabled, env.volumetric_fog_density, env.volumetric_fog_albedo, env.volumetric_fog_emission,
				env.volumetric_fog_emission_energy, ("level %.2f severity %.2f" % [gw.get("level"), gw.get("severity")]) if gw != null else "(no GloomWorld node)"])
		_:
			var bits := look.split("+")
			if bits[0] == "hide" and bits.size() >= 2:           # hide+<node name glob>: those nodes hidden (which layer draws a thing)
				for h in n.get_tree().root.find_children(bits[1], "Node3D", true, false):
					_put(h, "visible", false)
			elif bits[0] == "sp" and bits.size() >= 4:           # sp+<shader file part>+<param>+<float>: on every drawn material of that shader
				var sms := _shader_mats(n, bits[1])
				print("LOOK_SP %s: %d materials" % [look, sms.size()])
				for m: ShaderMaterial in sms:
					_param(m, bits[2], float(bits[3]))
			elif bits[0] == "call" and bits.size() >= 4:         # call+<node name glob>+<method>+<text>: that method of those nodes, with that text (it stays)
				for h in n.get_tree().root.find_children(bits[1], "", true, false):
					if h.has_method(bits[2]):
						print("LOOK_CALL %s.%s(%s)" % [h.get_path(), bits[2], bits[3]])
						h.call(bits[2], bits[3])
			elif bits[0] == "kids" and bits.size() >= 2:           # kids+<node name glob>: those nodes' children by name (what there is to hide)
				for h in n.get_tree().root.find_children(bits[1], "Node3D", true, false):
					var names := PackedStringArray()
					for c in h.get_children():
						names.append("%s(%d)" % [c.name, c.get_child_count()])
					print("LOOK_KIDS %s: %s" % [h.get_path(), ", ".join(names)])


## Every ShaderMaterial drawn in the tree whose shader's file name holds `part` (overrides, mesh and MultiMesh surfaces).
static func _shader_mats(n: Node, part: String) -> Array:
	var out := {}
	for g in n.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = [(g as GeometryInstance3D).material_override]
		var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if g is MeshInstance3D:
			for i in (g as MeshInstance3D).get_surface_override_material_count():
				mats.append((g as MeshInstance3D).get_surface_override_material(i))
		if mesh != null:
			for i in mesh.get_surface_count():
				mats.append(mesh.surface_get_material(i))
		for m: Variant in mats:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null and part in (m as ShaderMaterial).shader.resource_path.get_file():
				out[m] = true
	return out.keys()
