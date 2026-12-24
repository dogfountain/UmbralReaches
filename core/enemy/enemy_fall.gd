extends RefCounted
## A body lies along the ground it fell on. The death clips drop it flat, feet to hands 1.8 m: on a 20 degree bank that is 0.65 m
## of height, so its head hung in the air or lay in the hill. As it goes down the whole figure leans onto the plane under it.
## Statics on Enemy. Load by path (no class_name).

const LOOK := 0.2                     ## s between looks at the ground (a heavy blow slides it a couple of metres)
const LONG := 0.85                    ## m to its head and to its feet, and WIDE to either side, times its size
const WIDE := 0.4
const STEEPEST := deg_to_rad(38.0)    ## past this it would lie on a wall


## Each physics tick of the fall.
static func lie(e: Enemy, delta: float) -> void:
	if e._visual == null or e._rig == null or not e.is_on_floor() or e._dying < e._fall_for - 1.1:
		return                                # (no rig: the reliquary, a thing that breaks where it stands)
	if e._lie_up == Vector3.ZERO or int(e._dying / LOOK) != int((e._dying - delta) / LOOK):
		e._lie_up = _ground_up(e)
	var parent := e._visual.get_parent() as Node3D
	var up := (parent.global_basis.orthonormalized().inverse() * e._lie_up).normalized()
	e._visual.quaternion = e._visual.quaternion.slerp(Quaternion(Vector3.UP, up), 1.0 - exp(-6.0 * delta))


## The up of the plane through the ground under its head, its feet and its sides (its floor's own where one finds none).
static func _ground_up(e: Enemy) -> Vector3:
	var k := maxf(e._rig.scale.x, 0.5) if e._rig != null else 1.0
	var fwd := e._face.global_basis.z if e._face != null else e.global_basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	if fwd == Vector3.ZERO:
		return e.get_floor_normal()
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var space := e.get_world_3d().direct_space_state
	var at: Array[Vector3] = []
	for off: Vector3 in [fwd * LONG, -fwd * LONG, side * WIDE, -side * WIDE]:
		var p := e.global_position + off * k
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * k, p + Vector3.DOWN * 1.2 * k, Layers.WORLD, [e.get_rid()]))
		if hit.is_empty():
			return e.get_floor_normal()
		at.append(hit.position as Vector3)
	var up := (at[0] - at[1]).cross(at[2] - at[3]).normalized()
	up = up if up.y > 0.0 else -up
	var lean := up.angle_to(Vector3.UP)
	return up if lean <= STEEPEST else Vector3.UP.slerp(up, STEEPEST / lean)
