extends Node
## Weirford: the mill's wheel turns. Its mesh nodes are modelled about the axle (Blender Y, which
## exports as Godot Z), so turning them about local Z spins the wheel. Slow; the turn is skipped while hidden.

var targets: Array[Node3D] = []
var rate := 0.5


func _ready() -> void:
	# (30 Nov: the project runs physics interpolation and this turns the wheel from _process: an interpolated node moved
	# between ticks is drawn at the tick rate, so the wheel stepped instead of turning. Off for the turning nodes.)
	for t in targets:
		if is_instance_valid(t):
			t.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	for t in targets:
		if is_instance_valid(t) and t.is_visible_in_tree():
			t.rotate_object_local(Vector3(0, 0, 1), rate * delta)
