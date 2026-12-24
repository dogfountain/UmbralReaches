extends RefCounted
## Crates, barrels, buckets, benches and urns break when something strong meets them: a Nova's ring, a bursting Lance, the bolt that
## meets one, the staff, a foe thrown into them, a galloping horse, a great one's blow. The prop goes, its boards fly, bounce and lie there a while (Crimson Desert's fights leave
## the place wrecked; ours left every crate standing). Nothing comes out of them: warmth is earned elsewhere.
## A placer that draws a breakable kind by MultiMesh tells `draws()` which batches show the body's placements: shape i is instance i
## (prop_solids.gd). A strike is one shape query in the physics step. Load by path (no class_name).

const Blows := preload("res://core/world/reactive/blows.gd")
const WreckFire := preload("res://core/world/reactive/wreck_fire.gd")
const SHAKES := 2.0             ## m: one this wide shakes leaves out of the trees by it
const FELT := 1.0               ## m: a strike this wide also lays the grass down and swings what hangs (blows.gd); a horse's or a Husk's shoulder does not
const Phys := preload("res://core/util/phys.gd")
const KINDS := {                      ## kind -> [boards, colour of its dust, sound]
	"crate": [6, Color(0.42, 0.31, 0.2, 1.0), "wood"], "barrel": [7, Color(0.36, 0.26, 0.17, 1.0), "wood"], "bucket": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"],
	"site_bucket_a": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"], "site_bucket_b": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"], "bench": [4, Color(0.42, 0.31, 0.2, 1.0), "wood"],
	"crate_broken": [4, Color(0.42, 0.31, 0.2, 1.0), "wood"], "barrel_tipped": [6, Color(0.36, 0.26, 0.17, 1.0), "wood"], "prop_urn": [0, Color(0.5, 0.4, 0.31, 1.0), "stone"]}
const POOL := 24                      ## boards there are in all: the oldest are taken back
const LIE_S := 16.0                   ## s they lie before they go
const MOST := 5                       ## props one blow breaks

static var _pool: Array = []          ## [RigidBody3D, MeshInstance3D, until (ms)]
static var _next := 0


## `mmi` draws `body`'s placements of `kind`.
static func draws(body: Node, kind: String, mmi: MultiMeshInstance3D) -> void:
	if body == null or not KINDS.has(kind):
		return
	body.set_meta(&"breaks", kind)
	mmi.set_meta(&"live_pool", true)              # (its instances are written in play: the build's merges, splits and node-free draws leave it)
	var list: Array = body.get_meta(&"drawn", [])
	list.append(mmi)
	body.set_meta(&"drawn", list)


## A blow of `r` metres at `at`, pushing along `dir` (ZERO: outward) at `force` m/s. `fire`: what is wood and big enough burns a while (wreck_fire.gd).
static func strike(n: Node, at: Vector3, r: float, force: float, dir := Vector3.ZERO, fire := false) -> void:
	if n == null or not n.is_inside_tree():
		return
	if r >= FELT:
		Blows.add(at, r * 1.45, force / 7.0)
	if Phys.try_space(n) == null:
		var id := n.get_instance_id()
		Phys.at_tick(func() -> void:
			var m := instance_from_id(id) as Node
			if m != null and m.is_inside_tree() and Phys.try_space(m) != null:
				_strike(m, at, r, force, dir, fire))
		return
	_strike(n, at, r, force, dir, fire)


static func _strike(n: Node, at: Vector3, r: float, force: float, dir: Vector3, fire: bool) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Layers.SOLID
	if r >= SHAKES:
		Blows.leaves(Phys.try_space(n), at, r)
	var broke := 0
	var other: Array[RID] = []
	for ask in 5:                           # (a stall's or a wall's mesh gives a hit for each face: it is left out and the rest asked for again)
		if ask == 0:                        # from above first: a blow whose middle is INSIDE a crate meets only the backs of its boards, which the engine passes over
			q.transform.origin = at + Vector3.UP * (r * 0.7 + 0.3)
		else:
			q.transform.origin = at
		q.exclude = other
		var hits := Phys.try_space(n).intersect_shape(q, 24)
		for h: Dictionary in hits:
			var body := h.collider as StaticBody3D
			if body != null and body.has_meta(&"drawn"):
				if _break(body, int(h.shape), at, force, dir, fire and broke < 2):
					broke += 1
					if broke >= MOST:
						return
			elif not other.has(h.rid):
				other.append(h.rid)
		if hits.size() < 24 and ask > 0:
			return


## What `c`, a contact of a thrown body, met: true when it was one of these, and it broke.
static func hit(body: Node, shape: int, at: Vector3, force: float, dir: Vector3, fire := false) -> bool:
	return body is StaticBody3D and body.has_meta(&"drawn") and _break(body as StaticBody3D, shape, at, force, dir, fire)


static func _break(body: StaticBody3D, shape: int, from: Vector3, force: float, dir: Vector3, fire := false) -> bool:
	var cs := body.shape_owner_get_owner(body.shape_find_owner(shape)) as CollisionShape3D
	if cs == null or cs.disabled or cs.has_meta(&"broken"):
		return false
	var per := int(body.get_meta(&"per", 1))
	@warning_ignore("integer_division")
	var i := cs.get_index() / per
	for k in per:
		var part := body.get_child(i * per + k) as CollisionShape3D
		part.set_meta(&"broken", true)
		part.set_deferred("disabled", true)
	var gone := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0.0, -80.0, 0.0))
	for m: Variant in body.get_meta(&"drawn"):
		if is_instance_valid(m) and (m as MultiMeshInstance3D).multimesh != null and i < (m as MultiMeshInstance3D).multimesh.instance_count:
			(m as MultiMeshInstance3D).multimesh.set_instance_transform(i, gone)
	var k: Array = KINDS[body.get_meta(&"breaks")]
	var at := cs.global_position
	var out := dir if dir != Vector3.ZERO else at - from
	out = Vector3(out.x, 0.0, out.z).normalized() if Vector2(out.x, out.z).length() > 0.05 else Vector3.FORWARD
	EnemyAudio.hit(String(k[2]), at, 4.0, 1.0)
	Vfx.burst(at, k[1], {"count": 14, "life": 0.6, "speed": Vector2(1.5, 4.5), "size": 0.05, "gravity": -9.0, "additive": false})
	_boards(body, at, out, force, int(k[0]))
	if fire and String(k[2]) == "wood" and int(k[0]) >= 4:
		WreckFire.light_at(body, at)
	return true


# --- the boards ---------------------------------------------------------------------------------------------------

## Make the pool ahead of the first blow (site_dress.gd, as the squares are dressed).
static func warm(host: Node) -> void:
	if host == null or not _pool.is_empty() and is_instance_valid(_pool[0][0]):
		return
	_pool.clear()
	var mat: Material = load("res://core/world/realm/site_props.gd").wood()
	var meshes: Array[Mesh] = []
	for size: Vector3 in [Vector3(0.52, 0.03, 0.11), Vector3(0.38, 0.03, 0.09), Vector3(0.26, 0.035, 0.07)]:
		var bm := BoxMesh.new()
		bm.size = size
		meshes.append(bm)
	var root := Node3D.new()
	root.name = "BreakBoards"
	host.add_child(root)
	WreckFire.warm(root)
	for i in POOL:
		var rb := RigidBody3D.new()
		rb.collision_layer = 0
		rb.collision_mask = Layers.WORLD
		rb.mass = 0.8
		rb.freeze = true
		rb.can_sleep = true
		rb.visible = false
		rb.process_mode = Node.PROCESS_MODE_DISABLED
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = (meshes[i % 3] as BoxMesh).size.max(Vector3.ONE * 0.05)
		cs.shape = bs
		rb.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i % 3]
		mi.material_override = mat
		mi.visibility_range_end = 40.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		root.add_child(rb)
		_pool.append([rb, mi, 0])


static func _boards(near: Node, at: Vector3, out: Vector3, force: float, n: int) -> void:
	if _pool.is_empty() or not is_instance_valid(_pool[0][0]):
		warm(near.get_tree().current_scene)
	var until := Time.get_ticks_msec() + int(LIE_S * 1000.0)
	for i in n:
		var row: Array = _pool[_next]
		_next = (_next + 1) % POOL
		row[2] = until
		var rb: RigidBody3D = row[0]
		var side := out.rotated(Vector3.UP, randf_range(-0.9, 0.9))
		rb.process_mode = Node.PROCESS_MODE_INHERIT
		rb.freeze = false
		rb.sleeping = false
		rb.global_transform = Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)), at + Vector3(randf_range(-0.25, 0.25), randf_range(0.0, 0.35), randf_range(-0.25, 0.25)))
		rb.reset_physics_interpolation()
		rb.linear_velocity = side * force * randf_range(0.35, 0.8) + Vector3.UP * randf_range(1.5, 3.6)
		rb.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
		(row[1] as MeshInstance3D).scale = Vector3.ONE
		rb.visible = true
	near.get_tree().create_timer(LIE_S + 0.1).timeout.connect(_clear, CONNECT_ONE_SHOT)


## Boards whose time is up shrink away; none is freed.
static func _clear() -> void:
	var now := Time.get_ticks_msec()
	for row: Array in _pool:
		if not is_instance_valid(row[0]) or not (row[0] as RigidBody3D).visible or int(row[2]) > now:
			continue
		var rb: RigidBody3D = row[0]
		rb.freeze = true
		var tw := rb.create_tween()
		tw.tween_property(row[1], "scale", Vector3.ONE * 0.02, 0.5)
		tw.tween_callback(func() -> void:
			rb.visible = false
			rb.process_mode = Node.PROCESS_MODE_DISABLED)


static func release() -> void:
	WreckFire.release()
	_pool.clear()
	_next = 0
