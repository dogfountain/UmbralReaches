extends RefCounted
## Where a whistled horse comes to stand (30 Nov, NPC-8; split from horse.gd, which is kept under the lint's 1000 lines). It came
## 3 m to the world's +Z of the wanderer, facing yaw 0 (the whistle read the Player root's basis, which never turns: the turn is
## her Visual's), so it popped in ahead of her when she faced south, and only the ground under it was tested, so it could stand
## in a trunk or a wall. Now: spots 3.2 and 4.6 m from her, tried first where the camera cannot see them (beside and behind her
## as the camera looks), then anywhere round her; each must have ground within 2 m of hers and level enough under the fore and
## hind hooves, no water, room for the body (two capsules, fore and hind, against the world and props) and a clear line to her
## at chest height. On the physics tick (its rays and shape tests). Static; `h` is the Horse. Load by path (no class_name).

const RealmLand := preload("res://core/world/realm/realm_land.gd")


## The ground a horse of scale `sc` can stand on beside `who`, facing her; INF when none will do.
static func spot(h: Node3D, who: Node3D, sc: float) -> Vector3:
	var sp := Phys.space(h)
	if sp == null or who == null:
		return Vector3.INF
	var at := who.global_position
	var cam := h.get_viewport().get_camera_3d()
	var look := Vector3(0.0, 0.0, -1.0)
	if cam != null:
		look = at - cam.global_position
	else:
		var vis := who.get_node_or_null("Visual") as Node3D
		if vis != null:
			look = -vis.global_basis.z
	look.y = 0.0
	look = look.normalized() if look.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
	var skip: Array[RID] = []
	for b: Node in [who, h.get_node_or_null("HorseBody")]:            # neither of them is in the horse's way
		if b is CollisionObject3D:
			skip.append((b as CollisionObject3D).get_rid())
	var q := _body(sc, skip)
	# beside and a little behind her as the camera sees her, then her flanks, then the whole ring
	var angles: Array[float] = [2.0, -2.0, 1.6, -1.6, 2.4, -2.4, 2.9, -2.9, 1.2, -1.2]
	for k in 12:
		angles.append(TAU * float(k) / 12.0)
	for pass_i in 2:
		for r: float in [3.2, 4.6]:
			for a: float in angles:
				var p := at + look.rotated(Vector3.UP, a) * r
				if pass_i == 0 and cam != null and cam.is_position_in_frustum(p + Vector3.UP * 1.2):
					continue                                  # first pass: only where the camera cannot see it arrive
				var g := _ok(sp, q, at, p, sc, skip)
				if g != Vector3.INF:
					return g
	return Vector3.INF


## The ground at `p` if a horse of scale `sc` facing `face` fits there, in the open from `at` (a race's place on the line), else INF.
static func fits(h: Node3D, p: Vector3, at: Vector3, face: Vector3, sc: float, skip: Array[RID]) -> Vector3:
	var sp := Phys.space(h)
	if sp == null:
		return Vector3.INF
	return _ok(sp, _body(sc, skip), at, p, sc, skip, face)


## The room a horse's end takes: a capsule, tested fore and hind.
static func _body(sc: float, skip: Array[RID]) -> PhysicsShapeQueryParameters3D:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42 * sc
	shape.height = 1.3 * sc
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.exclude = skip
	return q


## The ground at `p` if a horse facing `at` from there (or `face`) fits, else INF.
static func _ok(sp: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, at: Vector3, p: Vector3, sc: float, skip: Array[RID], face := Vector3.ZERO) -> Vector3:
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, at.y + 4.0, p.z), Vector3(p.x, at.y - 8.0, p.z), Layers.WORLD))
	if hit.is_empty():
		return Vector3.INF
	var g: Vector3 = hit.position
	if absf(g.y - at.y) > 2.0 or RealmLand.in_water(g.x, g.z):
		return Vector3.INF
	var fwd := face if face != Vector3.ZERO else Vector3(at.x - g.x, 0.0, at.z - g.z).normalized()
	var half := (q.shape as CapsuleShape3D).height * 0.5
	for o: float in [0.85, -0.8]:
		var e := g + fwd * o * sc
		var h2 := sp.intersect_ray(PhysicsRayQueryParameters3D.create(e + Vector3.UP * 3.0, e + Vector3.DOWN * 4.0, Layers.WORLD))
		if h2.is_empty() or absf((h2.position as Vector3).y - g.y) > 0.6:
			return Vector3.INF                               # a lip, a ditch or a slope a horse would not stand on
		q.transform = Transform3D(Basis.IDENTITY, (h2.position as Vector3) + Vector3.UP * (0.4 + half))
		if not sp.intersect_shape(q, 1).is_empty():
			return Vector3.INF                               # a trunk, a wall, a post, a person
	var line := PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.1, at + Vector3.UP * 1.1, Layers.WORLD | Layers.PROPS)
	line.exclude = skip
	if not sp.intersect_ray(line).is_empty():
		return Vector3.INF                                   # not on the far side of a wall from her
	return g
