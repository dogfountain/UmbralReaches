extends Node3D
## Does the engine itself grow an object per rendered frame with a 3D camera up? A bare scene (a camera, one mesh), the
## object count printed every 5 s for 20 s, then quit.
##   godot --path . res://tools/cam_leak.tscn [--render-thread safe]
var t := 0.0
var next := 5.0


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 0, 4)
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	add_child(mi)


func _process(d: float) -> void:
	t += d
	if t >= next:
		next += 5.0
		print("CAMLEAK t %.0f s objects %d fps %.0f" % [t, Performance.get_monitor(Performance.OBJECT_COUNT), Engine.get_frames_per_second()])
	if t > 21.0:
		get_tree().quit()
