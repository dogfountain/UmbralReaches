class_name DressedProps
extends RefCounted
## Dresses the braziers with the Blender brazier model and stands menhirs for the henge.

const BRAZIER := "res://art/models/brazier.glb"
const MENHIR := "res://art/models/menhir.glb"
const MENHIR_H := 3.2
const Check := preload("res://core/debug/check.gd")


static func dress_brazier(node: Node3D) -> void:
	if node == null:
		push_error("DRESS brazier node null")
		return
	if node.has_meta("dressed"):
		return
	var base := node.get_node_or_null("Base") as MeshInstance3D
	var bowl := node.get_node_or_null("Bowl") as MeshInstance3D
	var model := Check.attach_glb(node, BRAZIER, "DressedBrazier")
	if model == null:
		return
	node.set_meta("dressed", true)
	# the plinth in the kit's masonry, not the zone's stone (normal scale 2.35, metallic, rim: lit by the fire it broke up into black
	# glitter with green sparks at the first fire the wanderer meets; polish, 20 Nov)
	_paint(model, "Plinth", OssKit.mat("stone") if base != null else null)
	# the bowl in the kit's wrought iron, not a flat near-black (it read as a glossy black dish; map audit, 18 Nov)
	_paint(model, "Bowl", OssKit.mat("iron") if bowl != null else null)
	if base != null:
		base.visible = false
	if bowl != null:
		bowl.visible = false
	_solidify_brazier(node, model)
	for gi in node.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).ignore_occlusion_culling = true
		(gi as GeometryInstance3D).visibility_range_end = 0.0
	# the coal bed: the model's own (EmberCoals) drawn by the scene's Coals node, whose material brazier.gd dims when the fire is out
	# (the model's coals were emissive on their own and glowed in a cold brazier too; W32, 30 Nov)
	var coals := node.get_node_or_null("Coals") as MeshInstance3D
	var bed := model.find_child("EmberCoals*", true, false) as MeshInstance3D
	if coals != null and bed != null and node.is_inside_tree():
		coals.mesh = bed.mesh
		coals.transform = node.global_transform.affine_inverse() * bed.global_transform
		bed.visible = false
	elif coals != null:
		coals.position = Vector3(0.0, 1.18, 0.0)
		coals.scale = Vector3(0.65, 1.0, 0.65)
	var flame := node.get_node_or_null("Flame") as GPUParticles3D
	if flame != null:
		flame.position.y = 1.62
		flame.visibility_aabb = AABB(Vector3(-1.6, -0.4, -1.6), Vector3(3.2, 3.4, 3.2))
		flame.ignore_occlusion_culling = true
		flame.visibility_range_end = 0.0
		var draw := flame.draw_pass_1
		if draw is QuadMesh:
			var q := draw as QuadMesh
			# (24 Nov lighting pass) 56 soft discs of 0.62 x 0.78 m stacked additively blew out into one smooth orange egg over
			# the bowl. (W32, 30 Nov: still a blinding orange column round the cards.) Now a dim heat halo low round the flame's foot:
			# the fire's shape is the cards'.
			q.size = Vector2(0.4, 0.46)
			flame.amount = 12
			var mat := q.material as StandardMaterial3D
			if mat:
				mat = mat.duplicate()
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
				mat.albedo_color = Color(0.42, 0.15, 0.035)
				q.material = mat
		if flame.get_node_or_null("Cards") == null:
			_fire_cards(flame)
	var shape := node.get_node_or_null("Body/Shape") as CollisionShape3D
	if shape != null and shape.shape is CylinderShape3D:
		var cyl := shape.shape as CylinderShape3D
		cyl.radius = 0.58
		cyl.height = 1.5
		shape.position.y = 0.75


## The fire over the bowl (W32, 30 Nov: Luke, "the fire is blinding and doesn't look like a real fire"; it was two crossed cards of one
## soft tongue): a camera-facing card of three tongues on rising, warped noise (world/brazier_fire.gdshader), a smaller hot inner
## card low in it, embers lifting on the heat and a little smoke over the tips. All under `Cards`, which brazier.gd shows only while
## the fire is lit. Flame-local: the Flame node stands 1.62 m up; the coal bed's top is at 1.31.
const FIRE_SHADER := "res://world/brazier_fire.gdshader"
## [size, centre y, tongues, intensity, seed, speed, mid colour, tip colour]
## (1 Dec, after W51 cut the cards to 0.40/0.26/0.36: the flame went pink and dull over the night; its mids and tips are a
## fuller orange now, the colour raised, not the intensity sum: the core's red stays 1.02, under the 1.15 line)
const FIRE_CARDS := [
	[Vector2(0.95, 1.08), 0.19, 5.0, 0.40, 0.0, 1.0, Color(1.0, 0.38, 0.07), Color(0.55, 0.17, 0.03)],
	[Vector2(0.8, 0.92), 0.12, 4.0, 0.26, 7.3, 0.83, Color(1.0, 0.34, 0.06), Color(0.5, 0.15, 0.03)],      # (a second, offset: less regular)
	[Vector2(0.5, 0.62), -0.05, 1.0, 0.36, 3.7, 1.35, Color(1.0, 0.55, 0.14), Color(0.8, 0.3, 0.06)],
]


static func _fire_cards(flame: GPUParticles3D) -> void:
	var cards := fire_cards()
	if cards == null:
		return
	cards.visible = flame.emitting
	flame.add_child(cards)


## The brazier's flame (cards, sparks, smoke) as a free node, its origin 0.31 m over the coal bed's top: scale it for a hearth or a
## grate (the Keg's hearth, 1 Dec, section 3: it was a small orange particle blur).
static func fire_cards() -> Node3D:
	var shader: Shader = Check.res(FIRE_SHADER, Shader) as Shader
	if shader == null:
		push_error("DRESS missing brazier_fire.gdshader")
		return null
	var cards := Node3D.new()
	cards.name = "Cards"
	for c: Array in FIRE_CARDS:
		var q := QuadMesh.new()
		q.size = c[0]
		var sm := ShaderMaterial.new()
		sm.shader = shader
		sm.set_shader_parameter("tongues", c[2])
		sm.set_shader_parameter("intensity", c[3])
		sm.set_shader_parameter("seed", c[4])
		sm.set_shader_parameter("speed", c[5])
		sm.set_shader_parameter("c_mid", c[6])
		sm.set_shader_parameter("c_tip", c[7])
		q.material = sm
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.position = Vector3(0.0, float(c[1]), 0.0)
		mi.extra_cull_margin = 1.0                  # (the shader turns the card to the camera: its own box no longer holds it)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.ignore_occlusion_culling = true
		cards.add_child(mi)
	cards.add_child(_embers())
	cards.add_child(_smoke())
	return cards


## Sparks lifting off the coals on the heat, wandering, gold to red, gone in under two seconds.
static func _embers(r := 0.28, n := 14, v := 1.0, dot := 0.022) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Embers"
	p.amount = n
	p.lifetime = 1.8
	p.randomness = 0.5
	p.position = Vector3(0.0, -0.26 * r / 0.28, 0.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = r
	m.direction = Vector3.UP
	m.spread = 18.0
	m.initial_velocity_min = 0.6 * v
	m.initial_velocity_max = 1.5 * v
	m.gravity = Vector3(0.0, 0.35, 0.0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.2
	m.turbulence_noise_scale = 1.6
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.15
	m.scale_min = 0.6
	m.scale_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.8, 0.45, 1.0))
	g.add_point(0.45, Color(1.0, 0.42, 0.08, 0.9))
	g.set_color(g.get_point_count() - 1, Color(0.55, 0.07, 0.02, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(dot, dot)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.7)
	mat.albedo_texture = _soft_dot()             # (a bare quad drew every spark as a square pixel)
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 4.0, 3.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## The fire's sparks sized for a lamp or a coal (1 Dec: the lamps kept the old flame): `r` the bed's radius, `n` sparks, `v` their
## rise; the sprite shrinks with the bed. Emitting from the start: the caller turns it off while cold.
static func embers(r: float, n: int, v: float) -> GPUParticles3D:
	return _embers(r, n, v, 0.022 * clampf(r / 0.14, 0.45, 1.0))


## A soft round puff, white in the middle falling to nothing at the rim: the sparks' and the smoke's sprite (64 px; one a fire, not a
## static, so nothing outlives the renderer at quit).
static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = g
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.width = 64
	dot.height = 64
	return dot


## A thin drift of smoke over the tongues' tips: a few slow, growing, turning puffs, faint and dark.
static func _smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 7
	p.lifetime = 3.6
	p.position = Vector3(0.0, 0.62, 0.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.14
	m.direction = Vector3.UP
	m.spread = 10.0
	m.initial_velocity_min = 0.25
	m.initial_velocity_max = 0.45
	m.gravity = Vector3(0.0, 0.12, 0.0)
	m.damping_min = 0.05
	m.damping_max = 0.15
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -20.0
	m.angular_velocity_max = 20.0
	m.scale_min = 0.8
	m.scale_max = 1.2
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.45))
	c.add_point(Vector2(1.0, 1.6))
	var ct := CurveTexture.new()
	ct.curve = c
	m.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(0.16, 0.15, 0.14, 0.0))
	g.add_point(0.25, Color(0.16, 0.15, 0.14, 0.2))
	g.set_color(g.get_point_count() - 1, Color(0.12, 0.12, 0.12, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.4
	mat.albedo_texture = _soft_dot()             # (a bare quad drew the smoke as grey squares over the fire: the first after-still)
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-2.0, -0.5, -2.0), Vector3(4.0, 5.0, 4.0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _place_menhir(parent: Node, foot: Vector3, yaw: float, height: float, mat: Material, face: Vector3, face_center: bool) -> void:
	if parent == null:
		push_error("DRESS menhir parent null")
		return
	var model := Check.attach_glb(parent, MENHIR, "Menhir%d" % parent.get_child_count())
	if model == null:
		return
	model.global_position = foot
	model.scale = Vector3.ONE * clampf(height / MENHIR_H, 0.75, 1.7)
	if face_center and Vector2(face.x - foot.x, face.z - foot.z).length() > 0.4:
		var target := Vector3(face.x, foot.y, face.z)
		model.look_at(target, Vector3.UP)
		model.rotate_y(PI)
	else:
		model.rotation.y = yaw
	var stone: Material = StoneBodies.material_for(parent)
	_paint(model, "Stone", stone if stone != null else mat)
	StoneBodies.solidify(model as Node3D)
	_moss(model as Node3D, height)


static func _moss(model: Node3D, height: float) -> void:
	if model == null or model.get_node_or_null("MossSkirt") != null:
		return
	var moss := StandardMaterial3D.new()
	moss.albedo_color = Color(0.14, 0.22, 0.16)
	moss.albedo_texture = load("res://art/textures/ground_albedo.png")
	moss.normal_enabled = true
	moss.normal_texture = load("res://art/textures/ground_normal.png")
	moss.roughness = 0.92
	moss.uv1_triplanar = true
	moss.uv1_world_triplanar = true
	moss.uv1_scale = Vector3(0.7, 0.7, 0.7)
	moss.uv1_triplanar_sharpness = 4.0
	var h := clampf(height * 0.12, 0.18, 0.42)
	ProcMesh.mesh(model, "MossSkirt", ProcMesh.cyl(0.42, 0.58, h, 12, 1), moss, Vector3(0.0, h * 0.35, 0.0), Vector3.ZERO, false)
	ProcMesh.mesh(model, "Lichen", ProcMesh.sphere(0.16, 0.08, 8, 4), moss, Vector3(0.18, height * 0.35, 0.12), Vector3.ZERO, false)


static func _paint(model: Node, prefix: String, mat: Material) -> void:
	if mat == null:
		return
	var n := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).begins_with(prefix):
			(node as MeshInstance3D).material_override = mat
			n += 1
	if n == 0:
		push_error("DRESS %s: no mesh begins with '%s'" % [model.name, prefix])


## The braziers were ghosts: you walked straight through plinth and bowl. A cylinder on the PROPS
## layer (player and enemies collide, the camera arm ignores it) sized from the dressed model.
static func _solidify_brazier(node: Node3D, model: Node) -> void:
	if node.get_node_or_null("BrazierBody") != null or not node.is_inside_tree():
		return
	var bb := node.global_transform.affine_inverse() * WorldLanes.bounds(model)
	if bb.size.y < 0.2:
		return
	var body := StaticBody3D.new()
	body.name = "BrazierBody"
	body.collision_layer = Layers.PROPS | Layers.SOLID
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = clampf(minf(bb.size.x, bb.size.z) * 0.36, 0.2, 0.6)
	cyl.height = bb.size.y
	cs.shape = cyl
	cs.position = Vector3(bb.get_center().x, bb.position.y + bb.size.y * 0.5, bb.get_center().z)
	body.add_child(cs)
	node.add_child(body)
