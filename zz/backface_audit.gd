extends RefCounted
## INVISIBLE TRIANGLES, FOUND BY LOOKING (Luke, 29 Nov: "go through stills of all the landmarks to ensure no invis triangles").
## A triangle the game does not draw is a single-sided face seen from behind: a flipped face, a missing face or an open edge lets
## the eye see the back of the far wall, which the renderer culls, so the sky or the ground shows through the model. This look-dev
## pass makes that visible: every MeshInstance3D whose materials are all single-sided and opaque is drawn with one unshaded
## grey material (lit by its normal so the form reads) and a second pass that draws its BACK faces magenta where no front face
## stands nearer. Any magenta in a still is a place the game shows a hole. Two-sided, cut-out and transparent materials (leaf cards, glass,
## water, cloth) keep their own: their back faces are meant to show. MultiMeshes (flora) are left alone.
## Used by zz/free_shots.gd --backface-audit (and --landmarks: the views round every named landmark, STANDS).

const CODE := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
void fragment() {
	float l = 0.18 + 0.5 * clamp(dot(NORMAL, normalize(vec3(0.3, 0.8, 0.5))), 0.0, 1.0);
	ALBEDO = vec3(l, l, l * 1.05);
}
"""
## The back faces, as the base's next pass: drawn only where no front face of anything stands nearer. They are pushed 0.3 %
## of their distance away from the eye first, so a face's own twin (a two-sided banner, a doubled shell) at the same depth
## hides them: only a back face with nothing in front of it, a true hole, shows.
const BACK := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, skip_vertex_transform;
instance uniform int audit_id = 0;
void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 1.003;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	// magenta, carrying the mesh's id: G = 1 + 2 * (id & 63), B = 192 + (id >> 6 & 63) (sRGB levels of 255; read with the
	// grade, glow and fog off, as --backface-audit sets them). ALBEDO is linear and the screen sRGB: the levels go in linear.
	vec3 c = vec3(1.0, float(1 + 2 * (audit_id & 63)) / 255.0, float(192 + ((audit_id >> 6) & 63)) / 255.0);
	ALBEDO = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
"""

static var _mat: ShaderMaterial = null
static var overridden := 0
static var ids: Array[String] = []         ## audit_id -> the mesh's path (printed to <out>/backface_ids.txt)
static var skipped := 0


static func _single_sided(m: Material) -> bool:
	if m == null:
		return true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.cull_mode == BaseMaterial3D.CULL_BACK and b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			return true
		var c := sh.code
		if "cull_disabled" in c or "cull_front" in c or "blend_" in c or "depth_draw_never" in c:
			return false
		if c.find("ALPHA =") >= 0 or c.find("ALPHA=") >= 0 or c.find("ALPHA_SCISSOR_THRESHOLD") >= 0:
			return false
		# an include may carry the render mode: read it too
		for inc in RegEx.create_from_string('#include "([^"]+)"').search_all(c):
			var path := inc.get_string(1)
			if ResourceLoader.exists(path):
				var t := FileAccess.get_file_as_string(path)
				if "cull_disabled" in t or t.find("ALPHA =") >= 0:
					return false
		return true
	return false


static func _take(n: Node) -> void:
	var mi := n as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	if mi.material_override != null and mi.material_override == _mat:
		return
	if mi.material_override != null:
		if not _single_sided(mi.material_override):
			skipped += 1
			return
	else:
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)
			if not _single_sided(m):
				skipped += 1
				return
	mi.material_override = _mat
	mi.set_instance_shader_parameter(&"audit_id", ids.size() % 4096)
	ids.append(str(mi.get_path()))
	overridden += 1


## Write the id -> mesh table (call once the tour is done: streamed meshes join it as they load).
static func dump(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	for i in ids.size():
		f.store_line("%d %s" % [i, ids[i]])


## The colours exact: no grade layer, no tonemap curve, glow, fog or adjustments (the back faces' ids must read back).
static func plain(tree: SceneTree) -> void:
	for c in tree.root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var we := tree.root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we != null and we.environment != null:
		var e := we.environment
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.tonemap_exposure = 1.0
		e.tonemap_white = 1.0
		e.glow_enabled = false
		e.fog_enabled = false
		e.volumetric_fog_enabled = false
		e.adjustment_enabled = false
		e.ssao_enabled = false
		e.ssil_enabled = false
		e.ssr_enabled = false
	# the flora is not on trial and stands between the camera and the landmarks: the woods' MultiMeshes and trees go
	var fl := tree.root.find_child("RealmFlora", true, false) as Node3D
	if fl != null and fl.visible:
		fl.visible = false


static func apply(tree: SceneTree) -> void:
	if _mat == null:
		var sh := Shader.new()
		sh.code = CODE
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		var bs := Shader.new()
		bs.code = BACK
		var bm := ShaderMaterial.new()
		bm.shader = bs
		_mat.next_pass = bm
	for n in tree.root.find_children("*", "MeshInstance3D", true, false):
		_take(n)
	if not tree.node_added.is_connected(_take):
		tree.node_added.connect(_take)      # (streamed regions and late props)
	print("BACKFACE AUDIT %d meshes drawn two-sided, %d kept their own (two-sided, cut-out or clear)" % [overridden, skipped])


## The named landmarks' stands (from the WONDER lines of a Realm build, 29 Nov): name, x, z, look-at height over the ground,
## distance, eye height over the look-at, and the bearings to look from. Their models stream in near the camera, so a box taken at
## build time misses them: these are fixed.
const STANDS := [
	["sky_chain", 37.4, -174.4, 10.0, 60.0, 15.0, [40, 130, 220, 310]],
	["upward_falls", -317.0, -40.7, 25.0, 50.0, 10.0, [40, 130, 220, 310]],
	["star_crater", 267.0, 202.4, 10.0, 60.0, 15.0, [40, 130, 220, 310]],
	["falling_mountain", -352.0, -165.0, 20.0, 90.0, 20.0, [40, 130, 220, 310]],
	["drowned_tower", 322.0, -2.0, 12.0, 35.0, 6.0, [40, 130, 220, 310]],
	["moonbridge", 0.0, 330.6, 18.0, 45.0, 8.0, [40, 130, 220, 310]],
	["the_sleeper", 190.0, 530.0, 8.0, 80.0, 15.0, [40, 130, 220, 310]],
	["hollow_king", 321.2, 508.0, 20.0, 55.0, 10.0, [40, 130, 220, 310]],
	["salt_ship", 391.6, 280.3, 8.0, 40.0, 6.0, [40, 130, 220, 310]],
	["chain_span", -495.0, 13.5, 5.0, 60.0, 10.0, [40, 130, 220, 310]],
	["warden1", -360.4, 71.0, 10.0, 25.0, 5.0, [60, 240]],
	["warden2", -213.5, 23.7, 10.0, 25.0, 5.0, [60, 240]],
	["warden3", -137.6, 37.2, 10.0, 25.0, 5.0, [60, 240]],
	["warden4", 177.1, 71.2, 10.0, 25.0, 5.0, [60, 240]],
	["warden5", 262.5, 114.4, 10.0, 25.0, 5.0, [60, 240]],
	["warden6", 353.9, 71.3, 10.0, 25.0, 5.0, [60, 240]],
	["gate_henge", -98.0, -33.0, 12.0, 45.0, 8.0, [0, 120, 240]],
	["gate_hierarch", -262.0, 246.0, 12.0, 45.0, 8.0, [0, 120, 240]],
	["gate_anchorhold", 306.0, -173.0, 12.0, 45.0, 8.0, [0, 120, 240]],
]


## free_shots' stand-off views for every stand and bearing.
static func landmark_views() -> Array:
	var views: Array = []
	for st: Array in STANDS:
		for yaw: int in st[6]:
			views.append(["%s_%03d" % [st[0], yaw], Vector3(st[1], st[4], st[2]), Vector3(st[1], st[3], st[2]), st[5], float(yaw)])
	return views
