extends Node3D
## Slow bob and spin for rift debris. Uses accumulated delta so Movie Maker captures are deterministic.

const TickPhase := preload("res://core/util/tick_phase.gd")
const FAR := 110.0                      ## metres from the eye beyond which it naps

@export var amplitude := 0.6
@export var period := 7.0
@export var spin := 0.05

var _base := Vector3.ZERO
var _phase := 0.0
var _t := 0.0
var _check := 0.0
var _nap: SceneTreeTimer = null


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # r36 smooth: moved in _process, drawn as set (interpolated, it judders between ticks)
	_base = position
	_check = TickPhase.first(self, 0.5)
	_phase = fmod(position.x * 1.7 + position.z * 0.9, TAU)


## Far from the eye it naps: an engine timer wakes it for the next look, and its clock takes the time it slept.
func _process(delta: float) -> void:
	_t += delta
	_check -= delta
	if _check <= 0.0:
		_check = TickPhase.next(_check, 0.5)
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(global_position) > FAR * FAR:
			set_process(false)
			_nap = get_tree().create_timer(_check, false)
			_nap.timeout.connect(_wake.bind(_nap), CONNECT_ONE_SHOT)     # one-shot: the bind of the timer into its own signal would hold it forever
			return
	position.y = _base.y + sin(_t * TAU / period + _phase) * amplitude
	rotate_y(spin * delta)


func _wake(tm: SceneTreeTimer) -> void:
	if tm != _nap:
		return
	var slept := _check - maxf(tm.time_left, 0.0)
	_nap = null
	_t += slept
	rotate_y(spin * slept)
	_check = 0.0
	set_process(true)
