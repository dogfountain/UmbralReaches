class_name Lava
extends Area3D
## The molten floor of the chasm. Touching it burns (a big Gloom hit) and throws you back to
## the last ground you stood on; it only Hollows you if that burn fills the Gloom bar.
## The bone bridge's broken span and the Ember Rift islands need a miss to cost, not reload.

const LAVA_GLOOM := 35.0
const LIFT := 1.2                       ## the volume reaches this far over the fire, so the wanderer is in it before his feet are
const FEET := 0.15                      ## feet this near the fire (or under it) are in it: not the basalt that stands clear of it

var _in: Array[Node3D] = []             ## who is in the volume (looked at each tick: a second fall inside the burn's own second went unburned)


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitoring = true
	monitorable = false
	set_physics_process(false)
	body_entered.connect(func(b: Node3D) -> void:
		if b.is_in_group(Groups.PLAYER) and not _in.has(b):
			_in.append(b)
			set_physics_process(true))
	body_exited.connect(func(b: Node3D) -> void:
		_in.erase(b)
		set_physics_process(not _in.is_empty()))
	var shape := get_node_or_null("Shape") as CollisionShape3D
	if shape:
		shape.position.y += LIFT
	_reveal()


func _reveal() -> void:
	var group := get_parent()
	if group == null:
		return
	for node in group.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		gi.ignore_occlusion_culling = true
		gi.visibility_range_end = 0.0
		gi.extra_cull_margin = 80.0
		if gi is MeshInstance3D:
			(gi as MeshInstance3D).custom_aabb = AABB(Vector3(-52.0, -10.0, -80.0), Vector3(104.0, 36.0, 160.0))
	var surface := group.get_node_or_null("Surface") as MeshInstance3D
	if surface != null:
		var mat := surface.material_override as ShaderMaterial
		if mat:
			mat = mat.duplicate() as ShaderMaterial
			# a river of crust rafts with fire between them, not an orange honeycomb: darker plates, thinner seams, a
			# deeper red, the white-hot kept for the open channel (the scorched rim round it carries the volcano now)
			# (its colours and glow: the one lava look, world/zones/lava_look.gdshaderinc: 5.8, (1, 0.24, 0.035), (1, 0.6, 0.18) were set here)
			mat.set_shader_parameter("plate_dark", 0.16)
			mat.set_shader_parameter("crack_width", 0.34)
			mat.set_shader_parameter("plate_stretch", 0.55)
			surface.material_override = mat
	for node in group.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		light.light_energy = 5.4
		light.omni_range = 48.0
		light.set_meta("light_class", "lava")


func _physics_process(_delta: float) -> void:
	var y := _level()
	for b in _in.duplicate():
		if is_instance_valid(b) and b.global_position.y < y + FEET:
			_on_body_entered(b)


## The fire's own height (world): the volume's top less its lift.
func _level() -> float:
	var shape := get_node_or_null("Shape") as CollisionShape3D
	if shape == null or not (shape.shape is BoxShape3D):
		return INF
	return shape.global_position.y + (shape.shape as BoxShape3D).size.y * 0.5 - LIFT


## What the fire does to the wanderer in it, each tick his feet are (Player's own burn spaces the hits).
func _on_body_entered(body: Node3D) -> void:
	if body.has_method("lava_burn"):
		body.lava_burn(LAVA_GLOOM)
	elif body.has_method("hollow"):
		Events.toast.emit("The molten dark takes you.")
		body.hollow()


## The kit's "lava" (OssKit.mat caches it; 1 Dec, the tour: the Ember Cave's seams were kit "glow", an orange leaded checker): the one
## lava look (world/zones/lava.gdshader) at a kit box's scale, its plates laid on each face's own plane, no swell, the lake's tuning above.
static func kit_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/zones/lava.gdshader")
	# half cooled everywhere (heat_z1 .. heat_z0 spans the world 2000 times over): crust with fire in its cracks, not a white-hot plate (the
	# first try, molten, blew out white under the bloom)
	for kv: Array in [["upright_too", true], ["swell", 0.0], ["noise_scale", 0.22], ["plate_dark", 0.16], ["crack_width", 0.34], ["heat_z1", -1.0e6], ["heat_z0", 1.0e6]]:
		m.set_shader_parameter(kv[0], kv[1])
	return m
