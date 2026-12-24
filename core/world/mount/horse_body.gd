extends AnimatableBody3D
## A horse is something to walk round, as the villagers are (villager.gd "Body"): it was walked straight through. A capsule lying along its
## barrel, on Layers.PROPS as the folk's: the wanderer and other horses stop at it, the camera arm and the ground rays pass. Off
## while it is ridden or put away: under a rider the way round things is horse_move.gd's. Load by path (no class_name).

const Horse := preload("res://core/world/mount/horse.gd")

var _horse: Horse
var _shape: CollisionShape3D


static func add(h: Horse) -> void:
	h.add_child((load("res://core/world/mount/horse_body.gd") as GDScript).new(h) as Node)


func _init(h: Horse) -> void:
	_horse = h
	name = "HorseBody"
	sync_to_physics = false
	collision_layer = Layers.PROPS
	collision_mask = 0
	var sc := h._scale()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.31 * sc
	cap.height = 1.9 * sc
	_shape = CollisionShape3D.new()
	_shape.shape = cap
	_shape.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.92 * sc, 0.0))      # chest to croup, at the barrel's height
	add_child(_shape)


func _physics_process(_dt: float) -> void:
	var off := _horse.rider != null or not _horse.visible
	if _shape.disabled != off:
		_shape.disabled = off
