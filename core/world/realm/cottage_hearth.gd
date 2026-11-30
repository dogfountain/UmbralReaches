extends RefCounted
## A cottage's fire (no class_name: preload by path), for the West Marches' houses (realm_pois_west_marches.gd), in the
## house's local frame (+z the front, `b` its yaw). The chimney breast, its firebox and the plaster lining are the house's
## model now (tools/blender/props_w2/weirford_houses.py hearth(): the same sizes, FLOOR / OPEN_W / OPEN_H / PIER below):
##  - fire(): logs on iron dogs, a bed of coals, crossed flame cards (the brazier's shader), a few rising
##    embers and the room's fire light.

const FLOOR := 0.66                 ## top of the floor slab (the house model's floor)
const OPEN_W := 1.0                 ## the firebox opening
const OPEN_H := 0.95
const PIER := 0.65

## The fire itself. `host` owns every node; the fire sits in the breast's firebox. `s`: the house's scale about
## `base` (scale_pilot.gd): the firebox is that much bigger and further from the foot, and so is the fire.
static func fire(host: Node3D, base: Vector3, b: Basis, d: float, t: float, cx: float, id: String, s := 1.0) -> void:
	var zb := -d * 0.5 + t + 0.35
	var root := Node3D.new()
	root.name = id + "Hearth"
	host.add_child(root)
	root.global_transform = Transform3D(b.scaled(Vector3.ONE * s), base + b * (Vector3(cx, FLOOR, zb) * s))
	var iron := _iron()
	var wood := _wood()
	# andirons: two low iron dogs with a bar
	for sx: float in [-0.36, 0.36]:
		root.add_child(_mesh(_box(Vector3(0.05, 0.16, 0.05)), iron, Vector3(sx, 0.08, 0.1)))
		root.add_child(_mesh(_box(Vector3(0.05, 0.05, 0.4)), iron, Vector3(sx, 0.14, -0.05)))
	# logs: two across the dogs, one laid on top
	var cyl := _log_mesh()
	var lg1 := _mesh(cyl, wood, Vector3(0, 0.2, -0.02))
	lg1.rotation = Vector3(0, 0, PI * 0.5)
	root.add_child(lg1)
	var lg2 := _mesh(cyl, wood, Vector3(0.04, 0.2, 0.17))
	lg2.rotation = Vector3(0.05, 0.1, PI * 0.5)
	root.add_child(lg2)
	var lg3 := _mesh(cyl, wood, Vector3(-0.05, 0.32, 0.07))
	lg3.rotation = Vector3(0.0, -0.35, PI * 0.5 + 0.08)
	root.add_child(lg3)
	# the coals: a mottled red-orange bed under the logs. (30 Nov: 0.14 deep from the floor, was 0.05: the house's
	# hearthstone (weirford_houses.py hearth(), 0.09 thick) runs 0.35 m into the firebox and buried the bed's front half,
	# so only a sliver glowed at the back; the logs (underside 0.13) now sit in the embers.)
	root.add_child(_mesh(_box(Vector3(0.86, 0.14, 0.5)), _coal(), Vector3(0, 0.07, -0.02)))
	# the flame: two crossed cards on the brazier's own shader
	var qm := _flame_card()
	if qm != null:
		for i in 2:
			var f := _mesh(qm, null, Vector3(0, 0.55, -0.02))
			f.rotation.y = float(i) * PI * 0.5 + 0.35
			f.ignore_occlusion_culling = true
			root.add_child(f)
	# (30 Nov: the draught lifts embers: gravity +0.3, was -0.35, which dropped them back onto the logs within 0.2 m)
	var em := Vfx.emitter(Color(1.0, 0.5, 0.14), {"count": 7, "life": 1.4, "speed": Vector2(0.25, 0.6), "size": 0.03, "gravity": 0.3, "radius": 0.2, "additive": true, "spread": 20.0})
	if em != null:
		em.name = "Sparks"
		root.add_child(em)
		em.position = Vector3(0, 0.45, 0)
		em.emitting = true
	# the light: in the firebox's mouth, so the walls and floor take it
	Interiors.light(host, id + "Fire", root.global_position + b * (Vector3(0, 0.55, 0.45) * s), Interiors.FIRE, 1.05, 5.0 * s, false, 0.14).set_meta(&"fire", true)


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _mesh(m: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	if mat != null:
		mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A hung lantern about the size of a hand: a ring and chain, an iron cap and foot, a glass body that glows.
## Origin at the glass's centre.
static func lantern() -> Node3D:
	var n := Node3D.new()
	var iron := _iron()
	var glass := _glass()
	var body := CylinderMesh.new()
	body.top_radius = 0.06
	body.bottom_radius = 0.05
	body.height = 0.16
	body.radial_segments = 6
	body.rings = 1
	n.add_child(_mesh(body, glass, Vector3.ZERO))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.01
	cap.bottom_radius = 0.085
	cap.height = 0.07
	cap.radial_segments = 6
	cap.rings = 1
	n.add_child(_mesh(cap, iron, Vector3(0, 0.115, 0)))
	var foot := CylinderMesh.new()
	foot.top_radius = 0.055
	foot.bottom_radius = 0.04
	foot.height = 0.03
	foot.radial_segments = 6
	foot.rings = 1
	n.add_child(_mesh(foot, iron, Vector3(0, -0.095, 0)))
	n.add_child(_mesh(_box(Vector3(0.008, 0.3, 0.008)), iron, Vector3(0, 0.3, 0)))      # the chain up to the beam
	return n


# (30 Nov: every house's fire and every room's lantern made its own materials and meshes, and each fire baked a 64x64
# noise image for its coals on the main thread: one shared set now. Resources, so no session_state entry is needed.)
static var _mats := {}


static func _shared(key: String, make: Callable) -> Resource:
	var r: Resource = _mats.get(key)
	if r == null:
		r = make.call()
		_mats[key] = r
	return r


static func _iron() -> Material:
	return _shared("iron", func() -> Resource:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.1, 0.1, 0.11)
		m.roughness = 0.6
		m.metallic = 0.6
		return m) as Material


static func _wood() -> Material:
	return _shared("wood", func() -> Resource:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.13, 0.08)
		m.roughness = 0.95
		m.emission_enabled = true
		m.emission = Color(1.0, 0.3, 0.06)
		m.emission_energy_multiplier = 0.25
		return m) as Material


static func _coal() -> Material:
	return _shared("coal", func() -> Resource:
		var nz := FastNoiseLite.new()
		nz.seed = 11
		nz.frequency = 0.09
		var timg := nz.get_image(64, 64, false, false, true)
		timg.convert(Image.FORMAT_RGB8)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.05, 0.02)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.32, 0.07)
		m.emission_texture = ImageTexture.create_from_image(timg)
		m.emission_energy_multiplier = 1.05
		return m) as Material


static func _glass() -> Material:
	return _shared("glass", func() -> Resource:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.62, 0.28)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.68, 0.32)
		m.emission_energy_multiplier = 0.38
		return m) as Material


static func _log_mesh() -> Mesh:
	return _shared("log", func() -> Resource:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.075
		cyl.height = 0.78
		cyl.radial_segments = 8
		cyl.rings = 1
		return cyl) as Mesh


## The flame's quad with the brazier shader on it (null if the shader is missing).
static func _flame_card() -> QuadMesh:
	if _mats.has("flame"):
		return _mats["flame"] as QuadMesh
	var shader := load("res://world/brazier_flame.gdshader") as Shader
	var qm: QuadMesh = null
	if shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = shader
		sm.set_shader_parameter(&"intensity", 0.8)
		qm = QuadMesh.new()
		qm.size = Vector2(0.74, 0.86)
		qm.material = sm
	_mats["flame"] = qm
	return qm
