extends RefCounted
## Stair stepping for a CharacterBody3D (Enemy): move_and_slide climbs no step at all, while the nav mesh climbs 0.625 m
## (RealmNav.MAX_CLIMB, so the stairs stay on it). A foe sent up the Fen postern's stair stood at the foot of its first
## 0.4 m riser for 15 s (nav_test, 23 Nov). After a move that a wall stopped: if there is head room STEP_H up, room to go
## on at that height, and floor to stand on under it within that drop, the body is set on the step. Only blocked moves
## pay for it (three test_moves).
## Load by path (no class_name): const StepUp := preload("res://core/enemy/step_up.gd")

const STEP_H := 0.45              ## the highest riser stepped (the stairs' 0.36-0.41 m; a 0.6 m ledge is a climb)
const PROBE := 0.3                ## how far ahead the step is looked for


## After move_and_slide: `want` is the horizontal velocity asked for before it. True when the body was set on a step.
static func try(body: CharacterBody3D, want: Vector3) -> bool:
	var flat := Vector3(want.x, 0.0, want.z)
	if flat.length() < 0.5 or not body.is_on_wall() or body.get_wall_normal().y > 0.3:
		return false
	if not _static_wall(body):
		return false                          # a body (the wanderer lunging in, another foe), not a riser: a foe stood on her
	var fwd := flat.normalized() * PROBE
	var xf := body.global_transform
	if body.test_move(xf, Vector3.UP * STEP_H):
		return false                          # no head room
	var up := xf.translated(Vector3.UP * STEP_H)
	if body.test_move(up, fwd):
		return false                          # a wall, not a step: still blocked at the raised height
	var ahead := up.translated(fwd)
	var hit := KinematicCollision3D.new()
	if not body.test_move(ahead, Vector3.DOWN * (STEP_H + 0.05), hit) or hit.get_normal().y < 0.7:
		return false                          # nothing to stand on over there (an edge, a slope too steep)
	if hit.get_collider() is CharacterBody3D or hit.get_collider() is RigidBody3D:
		return false                          # the top of a body is no step
	body.global_position = ahead.origin + hit.get_travel()
	body.velocity.y = 0.0
	return true


## The move was stopped by the world (a StaticBody: stairs, walls, rock), not by a moving body.
static func _static_wall(body: CharacterBody3D) -> bool:
	for i in body.get_slide_collision_count():
		var c := body.get_slide_collision(i)
		if c.get_normal().y <= 0.3 and c.get_collider() is StaticBody3D:
			return true
	return false
