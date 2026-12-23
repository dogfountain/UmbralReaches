extends Node
## The ways through the wonders' own models, no world built: a body of the wanderer's size is swept where he has to pass.
##   - every cave's door lets him in from the stair and out again (its rock once closed the doorway from inside: he walked in through
##     the back of a one-sided wall and could not leave), and the outcrop over the stair's head leaves the way down open
##   godot --headless --path . res://zz/wonder_ways_test.tscn

const SCALE := 0.92                     ## Player.BODY_SCALE on main.tscn's capsule (0.35 x 1.7)
var bad: PackedStringArray = []
var _cap := CapsuleShape3D.new()


func _ready() -> void:
	Travel._busy = true
	_cap.radius = 0.35 * SCALE
	_cap.height = 1.7 * SCALE
	for i in 7:
		var at := Vector3(200.0 * float(i), 0.0, 0.0)
		_stand("wonder_cave_%d.glb" % i, at)
	_stand("wonder_cave_mouth.glb", Vector3(0.0, 0.0, 200.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in 7:
		var o := Vector3(200.0 * float(i), 0.0, 0.0)
		for u: float in [-0.8, 0.0, 0.8]:
			for y: float in [0.1, 0.9]:
				_sweep("cave %d, out by its door" % i, o + Vector3(u, y, 3.0), o + Vector3(u, y, -2.0))
				_sweep("cave %d, in by its door" % i, o + Vector3(u, y, -2.0), o + Vector3(u, y, 3.0))
	for u: float in [-1.0, 0.0, 1.0]:                      # the stair falls 0.6 m a metre from v 0
		_sweep("a cave's mouth, down its stair", Vector3(u, 0.1, 194.0), Vector3(u, 0.1, 200.0))
		_sweep("a cave's mouth, down its stair", Vector3(u, 0.1, 200.0), Vector3(u, -4.7, 208.0))
		_sweep("a cave's mouth, up its stair", Vector3(u, -4.7, 208.0), Vector3(u, 0.1, 200.0))
	for what in bad:
		print("FAIL ", what)
	print("WONDER WAYS %s" % ("PASS" if bad.is_empty() else "FAIL"))
	get_tree().quit(1 if not bad.is_empty() else 0)


func _stand(file: String, at: Vector3) -> void:
	var m := (load("res://art/models/" + file) as PackedScene).instantiate() as Node3D
	m.position = at
	add_child(m)
	if m.find_children("*", "StaticBody3D", true, false).is_empty():
		bad.append("%s has no body of its own" % file)


## His feet go from `a` to `b` in a straight line: does the way hold him up anywhere?
func _sweep(what: String, a: Vector3, b: Vector3) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _cap
	q.transform = Transform3D(Basis.IDENTITY, a + Vector3.UP * (_cap.height * 0.5))
	q.motion = b - a
	q.collision_mask = 0xFFFFFFFF
	var got := get_viewport().world_3d.direct_space_state.cast_motion(q)
	if got[0] < 0.999:
		var p := a.lerp(b, got[0])
		bad.append("%s: stopped at u %.1f y %.1f v %.2f" % [what, fposmod(p.x + 100.0, 200.0) - 100.0, p.y, p.z if p.z < 100.0 else p.z - 200.0])
