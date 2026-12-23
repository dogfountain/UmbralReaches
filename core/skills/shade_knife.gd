extends Node3D
## One of the Shade Knives (skill_knives.gd): a blade of void thrown from the staff's sweep. It flies straight,
## bends toward a foe ahead of it (`seek` rad/s), and on the first body or stone it meets bursts: a blow and a
## Mark, and at rank III a small blast. Drawn as a long crystal of shaped energy with a smoky trail.
## Preload by path (no class_name).
const FoeIndex := preload("res://core/enemy/foe_index.gd")
const Aim := preload("res://core/skills/aim.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const CombatState := preload("res://core/skills/combat_state.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const SPEED := 24.0
const LIFE := 0.8
const HIT_R := 0.45                ## the blade's own width: it lands on the whole of a body, feet to crown
const VOID := Color(1.2, 0.5, 3.0)

var dir := Vector3.FORWARD
var dmg := 0.6
var marks := 1
var seek := 2.5
var blast := 0.0                 ## rank III: burst radius (0 = none)
var by: Node3D
var wake := 0                    ## 0 none, 1 an ember stream, 2 stream and a wisp of smoke (set by the cast: seven blades stay light)
var lead := false                ## carries the impact's light, shock and soot mark
var scan := 0                    ## ticks to its next look for a foe (the cast spreads the fan's: one look a tick, not seven)
var _age := 0.0
var _target: Node3D
var _mesh: Node3D
var _stream: RealHost.Slot
var _wisp := 0.0
var _done := false
static var _ball: SphereShape3D


func _ready() -> void:
	_mesh = KnifeFx.blade(self)                         # a blade of shadow (core/vfx/real/skills/knife_fx.gd)
	if wake > 0:
		_stream = KnifeFx.wake(self)
	look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age >= LIFE:
		_burst(global_position, null)
		return
	scan -= 1
	if scan <= 0:
		scan = 6
		_target = Aim.nearest(get_tree(), global_position + dir * 4.0, 5.0, {}, global_position)
	if _target != null and is_instance_valid(_target) and seek > 0.0:
		var want := (Aim.on_body(_target, global_position) - global_position).normalized()
		if want.dot(dir) > 0.3:
			dir = dir.slerp(want, clampf(seek * delta, 0.0, 1.0)).normalized()
	var step := dir * SPEED * delta
	var space := Phys.try_space(self)
	if space:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step, Layers.WORLD)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			_burst(hit.position, null, hit.normal)
			return
	global_position += step
	if wake > 1:
		_wisp -= delta
		if _wisp <= 0.0:
			_wisp = TickPhase.next(_wisp, 0.16)
			KnifeFx.wisp(global_position, dir)
	look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var foe := _touched(space)
	if foe != null:
		_burst(global_position, foe)


## The living foe whose body the blade is in now (the bolt's own test, on the hurtbox layer; one point at the chest let
## every blade through the great ones, whose chest is 3 to 6 m up).
func _touched(space: PhysicsDirectSpaceState3D) -> Enemy:
	if space == null:
		return null
	if _ball == null:
		_ball = SphereShape3D.new()
		_ball.radius = HIT_R
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball
	q.transform = Transform3D(Basis.IDENTITY, global_position)
	q.collision_mask = Layers.HURTBOX
	for hit in space.intersect_shape(q, 4):
		var e := hit.collider as Enemy
		if e != null and e.is_alive():
			return e
	return null


func _burst(at: Vector3, e: Enemy, n := Vector3.ZERO) -> void:
	_done = true
	KnifeFx.impact(at, n if n != Vector3.ZERO else -dir, e != null, lead)
	StaffSfx.play("bolt_hit", at, -6.0, 1.4)
	if e != null:
		CombatState.strike(e, dmg, &"umbral", by)       # crits, Sundered, the damage feed (WAN-13, 30 Nov)
		if is_instance_valid(e):
			e.add_mark(marks)
	if blast > 0.0:
		KnifeFx.blast(at, blast)
		for node in FoeIndex.around(get_tree(), at, blast + 2.5):
			var o := node as Enemy
			if o != null and o != e and o.is_alive() and o.global_position.distance_to(at) <= blast:
				CombatState.strike(o, dmg * 0.5, &"umbral", by)
	if _stream != null:
		RealFx.stream_stop(_stream)
		_stream = null
	_mesh.visible = false
	get_tree().create_timer(0.4, false, true).timeout.connect(queue_free)
