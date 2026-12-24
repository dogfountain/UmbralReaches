extends RefCounted
## Aim helpers for the learned spells (r28): where the staff is, where the crosshair looks, the foe
## nearest the crosshair, and the ground under it. Static; preload by path.

const FoeIndex := preload("res://core/enemy/foe_index.gd")


static func muzzle(p: Node3D) -> Vector3:
	var rig: Variant = p.get("_visual")
	if rig is Object and (rig as Object).has_method("muzzle"):
		return (rig as Object).call("muzzle")
	return p.global_position + Vector3.UP * 1.5


static func forward(p: Node3D) -> Vector3:
	var cam := p.get_viewport().get_camera_3d() if p.is_inside_tree() else null
	if cam == null:
		return -p.global_basis.z
	return -cam.global_basis.z.normalized()


static func chest(e: Node3D) -> Vector3:
	var h: Variant = e.get("hp_bar_y")
	return e.global_position + Vector3.UP * (float(h) * 0.55 if h != null else 1.0)


static func clear(p: Node3D, a: Vector3, b: Vector3) -> bool:
	var space := p.get_world_3d().direct_space_state
	if space == null:
		return true
	var ex: Array[RID] = []
	if p is CollisionObject3D:
		ex.append((p as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(a, b, Layers.WORLD, ex)
	return space.intersect_ray(q).is_empty()


## The locked foe, when it is alive, within `reach` of the staff at `from` and in sight: a lock is the aim, wherever the
## camera looks (locked on, it looks below its target).
static func locked(p: Node3D, from: Vector3, reach: float) -> Node3D:
	var pl := p as Player
	var lk := pl.targeting.lock_target() if pl != null and pl.targeting != null else null
	if lk == null or not lk.is_alive() or on_body(lk, from).distance_to(from) > reach:
		return null
	return lk if clear(p, from, chest(lk)) or clear(p, from, on_body(lk, from)) else null


## The point of a foe's body level with `from` (between its shins and the top of its bar): the chest of a great one is
## 3 to 6 m up, out of any cone and any reach of a wanderer standing at its feet.
static func on_body(e: Node3D, from: Vector3) -> Vector3:
	var h: Variant = e.get("hp_bar_y")
	var y := e.global_position.y
	return Vector3(e.global_position.x, clampf(from.y, y + 0.4, y + maxf(float(h) * 0.9 if h != null else 1.6, 0.5)), e.global_position.z)


## Which way a throw from the staff goes: the bolt's own aim (the lock's chest, else what the crosshair rests on).
static func throw_dir(p: Node3D, from: Vector3) -> Vector3:
	var pl := p as Player
	return pl.casting._combat_aim(from) if pl != null and pl.casting != null and pl._cam != null else forward(p)


## The locked foe, else the living foe best lined up with the crosshair: within `reach` of the staff and `cone`
## (cosine) of the aim, in clear sight; skips ids in `skip`. null if none.
static func pick(p: Node3D, reach: float, cone: float, skip := {}) -> Node3D:
	var from := muzzle(p)
	var lk := locked(p, from, reach)
	if lk != null and not skip.has(lk.get_instance_id()):
		return lk
	var aim := forward(p)
	var best: Node3D = null
	var best_s := -INF
	for e in FoeIndex.around(p.get_tree(), from, reach):
		if skip.has(e.get_instance_id()) or (e.has_method("is_alive") and not e.call("is_alive")):
			continue
		# the cone is measured to the part of the body the aim passes nearest, not to one point of it
		var c := chest(e)
		var feet := e.global_position + Vector3.UP * 0.4
		var pt := Geometry3D.get_closest_points_between_segments(from, from + aim * reach, feet, feet + (c - feet) * 1.6)[1]
		var to := pt - from
		var d := to.length()
		if d > reach:
			continue
		var dt := (to / d).dot(aim) if d > 0.05 else 1.0
		if dt < cone:
			continue
		var score := dt * 4.0 - d / reach        # lined up first, then near
		if score > best_s and (clear(p, from, c) or clear(p, from, pt)):
			best_s = score
			best = e
	return best


## The nearest living foe to `at` within `r`, skipping ids in `skip`. `eye`: only a foe seen from there (no wall or
## floor between), for what leaps, forks or dives on from one place to the next.
static func nearest(tree: SceneTree, at: Vector3, r: float, skip := {}, eye := Vector3.INF) -> Node3D:
	var best: Node3D = null
	var best_d := r
	for e in FoeIndex.around(tree, at, r):
		if skip.has(e.get_instance_id()) or (e.has_method("is_alive") and not e.call("is_alive")):
			continue
		var d := e.global_position.distance_to(at)
		if d < best_d and (eye == Vector3.INF or Skill.line_clear(Phys.try_space(e), eye, e)):
			best_d = d
			best = e
	return best


## A ray that passes the living (foes stand on the props' layer) and stops on the ground or a prop; {} for nothing.
static func ground_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, ex: Array[RID] = []) -> Dictionary:
	if space == null:
		return {}
	var skip: Array[RID] = ex.duplicate()
	for i in 8:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.PROPS, skip))
		if hit.is_empty() or not hit.collider is CharacterBody3D:
			return hit
		skip.append(hit.rid)
	return {}


## Where the crosshair meets the ground (a foe under it: the ground at its feet), no further than `reach` from the
## wanderer (the ground below that point when the look goes past it or into the sky).
static func ground_at_aim(p: Node3D, reach: float) -> Vector3:
	var space := p.get_world_3d().direct_space_state
	var cam := p.get_viewport().get_camera_3d()
	var from := cam.global_position if cam else muzzle(p)
	var dir := forward(p)
	var ex: Array[RID] = []
	if p is CollisionObject3D:
		ex.append((p as CollisionObject3D).get_rid())
	var at := from + dir * (reach + from.distance_to(p.global_position))
	if space:
		var q := PhysicsRayQueryParameters3D.create(from, at, Layers.WORLD | Layers.PROPS, ex)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			at = (hit.collider as Node3D).global_position if hit.collider is CharacterBody3D else hit.position
	var flat := Vector3(at.x - p.global_position.x, 0.0, at.z - p.global_position.z)
	if flat.length() > reach:
		flat = flat.normalized() * reach
	# looking into the sky the point can be far overhead: always come down to the ground under it
	var top := minf(maxf(at.y, p.global_position.y) + 4.0, p.global_position.y + 12.0)
	at = Vector3(p.global_position.x + flat.x, top, p.global_position.z + flat.z)
	if space:
		var hit2 := ground_ray(space, at, at + Vector3.DOWN * 40.0, ex)
		if not hit2.is_empty():
			return hit2.position
	return at
