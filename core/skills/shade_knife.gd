extends Node3D
## One of the Shade Knives (skill_knives.gd): a blade of void thrown from the staff's sweep. It flies straight,
## bends toward a foe ahead of it (`seek` rad/s), and on the first body or stone it meets bursts: a blow and a
## Mark, and at rank III a small blast. Drawn as a long crystal of shaped energy with a smoky trail.
## Preload by path (no class_name).
const CastFx := preload("res://core/vfx/cast_fx.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Aim := preload("res://core/skills/aim.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")

const SPEED := 24.0
const LIFE := 0.8
const HIT_R := 0.55
const VOID := Color(1.2, 0.5, 3.0)

var dir := Vector3.FORWARD
var dmg := 0.6
var marks := 1
var seek := 1.5
var blast := 0.0                 ## rank III: burst radius (0 = none)
var by: Node3D
var _age := 0.0
var _target: Node3D
var _scan := 0
var _mesh: MeshInstance3D
var _trail: GPUParticles3D
var _done := false


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.mesh = CastFx._spike_mesh()
	_mesh.material_override = CastFx._emat(2, VOID, 2.4, Vector3(0.0, 2.0, 0.0), 3.0)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)          # the spike's +Y along the flight (-Z)
	_mesh.scale = Vector3(0.07, 0.55, 0.07)
	add_child(_mesh)
	_trail = Vfx.emitter(Color(0.9, 0.4, 2.6), {"count": 24, "life": 0.3, "speed": Vector2(0.0, 0.2), "size": 0.06, "gravity": 0.0, "radius": 0.04, "trail": 0.12})
	if _trail:
		add_child(_trail)
	look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age >= LIFE:
		_burst(global_position, null)
		return
	_scan -= 1
	if _scan <= 0:
		_scan = 6
		_target = Aim.nearest(get_tree(), global_position + dir * 4.0, 5.0)
	if _target != null and is_instance_valid(_target) and seek > 0.0:
		var want := (Aim.chest(_target) - global_position).normalized()
		if want.dot(dir) > 0.3:
			dir = dir.slerp(want, clampf(seek * delta, 0.0, 1.0)).normalized()
	var step := dir * SPEED * delta
	var space := Phys.try_space(self)
	if space:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step, Layers.WORLD)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			_burst(hit.position, null)
			return
	global_position += step
	look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	for node in FoeIndex.around(get_tree(), global_position, HIT_R + 2.5):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		if Aim.chest(e).distance_to(global_position) <= HIT_R + 0.35:
			_burst(global_position, e)
			return


func _burst(at: Vector3, e: Enemy) -> void:
	_done = true
	CastFx.hit(at, -dir, VOID, 0.7)
	StaffSfx.play("bolt_hit", at, -6.0, 1.4)
	if e != null:
		e.take_hit(dmg, by)
		e.add_mark(marks)
	if blast > 0.0:
		CastFx.orb(at, 0.15, blast, VOID, 0.3, 2.6)
		for node in FoeIndex.around(get_tree(), at, blast + 2.5):
			var o := node as Enemy
			if o != null and o != e and o.is_alive() and o.global_position.distance_to(at) <= blast:
				o.take_hit(dmg * 0.5, by)
	if _trail:
		_trail.emitting = false
	_mesh.visible = false
	get_tree().create_timer(0.4, false, true).timeout.connect(queue_free)
