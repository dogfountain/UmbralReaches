class_name MageStatue
extends Node3D
## The summit monument: a weathered stone mage, hooded and long-bearded, in a folded robe under a heavy mantle, his right
## hand gripping a tall staff whose claw head holds a living orb, his left held out open over the stair in a casting
## gesture. Octagonal pedestal of dressed stone with a band of cut runes burning cold blue, candles burnt down on its step.
## Modelled in Blender (tools/blender/props_w2/summit_mage.py: an SDF sculpture baked onto a 22k-triangle game mesh at 2K;
## art/models/props_w2/summit_mage.glb), dressed by core/world/props_w2/w2_models.gd (it darkens in the rain, rimes in frost).
## Here: the orb's light, breath and motes, and the collision.
##
## Local frame: feet of the figure at y = PEDESTAL_H, facing -Z (rotate the node to aim it).

const W2 := preload("res://core/world/props_w2/w2_models.gd")
const PEDESTAL_H := 1.55
const FILE := "summit_mage.glb"

var _orb: Node3D
var _orb_light: OmniLight3D
var _orb_y := 0.0
var _t := 0.0


func _ready() -> void:
	var m := W2.place(self, FILE, global_transform if is_inside_tree() else Transform3D.IDENTITY, {"name": "Model", "lod": [45.0, 140.0]})
	if m != null:
		m.transform = Transform3D.IDENTITY
		_orb = m.find_child("Orb", true, false) as Node3D
	_build_orb()
	_build_collision()


func _build_orb() -> void:
	if _orb == null:
		return
	_orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # it breathes every rendered frame
	_orb_y = _orb.position.y
	_orb_light = OmniLight3D.new()
	_orb_light.name = "OrbLight"
	_orb_light.light_color = Color(0.55, 0.7, 1.0)
	_orb_light.light_energy = 1.6
	_orb_light.omni_range = 6.5                  # (reaches his face in the hood's mouth, 1.3 m off: the orb lights it)
	_orb_light.light_volumetric_fog_energy = 0.0
	_orb_light.shadow_enabled = false
	_orb_light.set_meta(&"light_class", "fill")
	_orb.add_child(_orb_light)
	# the rune band's cold glow, thrown up the robe and under the hood from the pedestal's front (the runes themselves are
	# the model's lit grooves; this is the light they would cast)
	var rune := OmniLight3D.new()
	rune.name = "RuneLight"
	rune.light_color = Color(0.45, 0.62, 1.0)
	rune.light_energy = 1.1
	rune.omni_range = 8.0
	rune.omni_attenuation = 0.8
	rune.light_volumetric_fog_energy = 0.0
	rune.shadow_enabled = false
	rune.set_meta(&"light_class", "fill")
	add_child(rune)
	rune.position = Vector3(0.0, PEDESTAL_H + 0.3, -1.9)
	var motes := Vfx.emitter(Color(0.7, 0.9, 1.8), {"count": 26, "life": 2.2, "speed": Vector2(0.05, 0.25), "size": 0.035, "gravity": -0.25, "radius": 0.35, "swirl": 1.2, "turbulence": true})
	_orb.add_child(motes)
	motes.emitting = true


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "StatueBody"
	body.collision_layer = Layers.WORLD
	add_child(body)
	var base := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.7
	cyl.height = PEDESTAL_H
	base.shape = cyl
	base.position = Vector3(0, PEDESTAL_H * 0.5, 0)
	body.add_child(base)
	var fig := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.85
	cap.height = 4.6
	fig.shape = cap
	fig.position = Vector3(0, PEDESTAL_H + 2.3, 0)
	body.add_child(fig)


func _process(delta: float) -> void:
	_t += delta
	if _orb_light:
		_orb_light.light_energy = 1.5 + 0.25 * sin(_t * 1.7) + 0.1 * sin(_t * 5.3)
		_orb.position.y = _orb_y + sin(_t * 1.1) * 0.02
