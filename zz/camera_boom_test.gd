extends Node
## The follow camera stays on the wanderer's side of the stone: with his back to a wall, and behind him a doorway
## as the view swings across it. The walls stand on their own floor high over the night, so nothing else is in the way.
##   godot --headless --path . res://zz/camera_boom_test.tscn
const UP := Vector3(0.0, 300.0, 0.0)

var main: Node
var frames := 0
var started := false
var fails := 0


func _ready() -> void:
	Travel._busy = true
	main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)


func _physics_process(_d: float) -> void:
	frames += 1
	if started:
		return
	if frames > 3600 * 3:
		print("BOOM FAIL the Realm never built")
		get_tree().quit(1)
		return
	if frames < 300 or not main.has_meta("realm_done"):
		return
	started = true
	_run()


func _run() -> void:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Player
	_box(Vector3(20.0, 1.0, 20.0), Vector3(0.0, -0.5, 0.0))
	p.velocity = Vector3.ZERO
	p.global_position = UP + Vector3(0.0, 0.05, 0.0)
	# a wall 0.6 m behind him
	var wall := _box(Vector3(8.0, 5.0, 0.4), Vector3(0.0, 2.5, 0.8))
	await _look(p, 0.0, "back to a wall")
	wall.queue_free()
	# a doorway 1.2 m wide, 2.4 high, 1.2 m behind him
	for side: float in [-1.0, 1.0]:
		_box(Vector3(3.4, 5.0, 0.4), Vector3(side * 2.3, 2.5, 1.4))
	_box(Vector3(1.2, 2.6, 0.4), Vector3(0.0, 3.7, 1.4))
	for yaw: float in [0.0, 0.3, 0.6, 0.9, 0.0, -0.3, -0.6, -0.9]:
		await _look(p, yaw, "doorway, view turned %.1f" % yaw)
	print("BOOM TEST %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	main.add_child(b)
	b.global_position = UP + at
	return b


func _look(p: Player, yaw: float, what: String) -> void:
	p.camera_ctl.set_view(yaw, 0.0)
	for i in 90:
		await get_tree().physics_frame
	await get_tree().process_frame
	await Phys.window(get_tree())
	var cam := p.get_viewport().get_camera_3d().global_position
	var pivot := (p.get_node("CameraRig/Pitch/SpringArm") as Node3D).global_position
	var space := p.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, cam, Layers.WORLD))
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.1                  # (the near plane's reach)
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, cam)
	q.collision_mask = Layers.WORLD
	var inside := not space.intersect_shape(q, 1).is_empty()
	if not hit.is_empty() or inside:
		fails += 1
		print("BOOM FAIL %s: the lens is %s (camera %s, pivot %s)" % [what, "in the wall" if inside else "behind it", cam - UP, pivot - UP])
	else:
		print("BOOM ok %s: %.2f m out" % [what, cam.distance_to(pivot)])
