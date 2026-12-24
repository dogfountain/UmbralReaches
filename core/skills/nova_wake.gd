class_name NovaWake
extends Node3D
## The Wake variant's lingering field: marks every living enemy inside once per second.

const TickPhase := preload("res://core/util/tick_phase.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

var _r := 4.6
var _life := 3.0
var _tick := 0.0


func setup(radius: float, life: float) -> void:
	_r = radius
	_life = life
	WakeFx.open(global_position, radius, life)


func _physics_process(delta: float) -> void:
	_life -= delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, 1.0)
		WakeFx.tick(global_position, _r)
		var space := get_world_3d().direct_space_state
		for node in FoeIndex.around(get_tree(), global_position, _r):
			var e := node as Enemy
			if e == null or not e.is_alive():
				continue
			var d := e.global_position - global_position
			if Vector2(d.x, d.z).length() <= _r and absf(d.y) < 2.5 and Skill.line_clear(space, global_position + Vector3.UP * 1.1, e):
				e.add_mark(1)
	if _life <= 0.0:
		queue_free()
