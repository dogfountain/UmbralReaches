extends RefCounted
## What stands between the listener and a sound (the open moor against the other side of a hill or a wall). One ray from the camera
## to the emitter per one-shot, on the world layer only, at most three a physics frame (past them a sound takes the answer of a
## shut one beside it); a sound whose ray is stopped well short of it is turned down and darkened (Sfx applies both).
## No class_name. Load by path: const Occlusion := preload("res://core/audio/occlusion.gd")

const NEAR := 6.0                 ## closer than this nothing is occluded
const BUDGET := 3
static var _frame := -1
static var _left := 0
static var _shut: Array[Vector3] = []          ## the emitters this frame's rays found shut


## How many dB a sound at `at` loses to what is between it and the camera (0 when the way is open, or the budget is spent and no shut sound is beside it).
static func db(cam: Camera3D, at: Vector3) -> float:
	if cam == null or not cam.is_inside_tree():
		return 0.0
	var from := cam.global_position
	var d := from.distance_to(at)
	if d < NEAR:
		return 0.0
	var f := Engine.get_physics_frames()
	if f != _frame:
		_frame = f
		_left = BUDGET
		_shut.clear()
	# a hill or a wall takes the direct sound: 5 dB at the near edge, up to 14 dB far off (30 Nov, WX-18: 3-7 dB, when the one-shots
	# reached only 34 m; with the longer reaches a fight behind a ridge must read as behind it, not merely 4 dB down)
	var loss := clampf(5.0 + (d - NEAR) * 0.2, 5.0, 14.0)
	if _left <= 0:
		# the budget is spent: a sound within NEAR of one found shut this frame is behind the same hill (the fourth cry of a pack
		# and every one after it came through at full level)
		for p: Vector3 in _shut:
			if p.distance_to(at) < NEAR:
				return loss
		return 0.0
	_left -= 1
	var w := cam.get_world_3d()
	if w == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(from, at + Vector3.UP * 0.8, Layers.WORLD)
	var hit := w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	var hp: Vector3 = hit.position
	if hp.distance_to(at) < 1.5:
		return 0.0                       # the emitter's own ground
	if hp.distance_to(from) < 1.5 and hp.y < from.y and (hit.normal as Vector3).y > 0.5:
		return 0.0                       # the camera's own ground (a wall that near it still shuts out the next room)
	_shut.append(at)
	return loss
