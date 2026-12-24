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
const Foley := preload("res://core/vfx/foley.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const KINDS := {                      ## kind -> [boards, colour of its dust, sound]
	"crate": [6, Color(0.42, 0.31, 0.2, 1.0), "wood"], "barrel": [7, Color(0.36, 0.26, 0.17, 1.0), "wood"], "bucket": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"],
	"site_bucket_a": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"], "site_bucket_b": [3, Color(0.42, 0.31, 0.2, 1.0), "wood"], "bench": [4, Color(0.42, 0.31, 0.2, 1.0), "wood"],
	"crate_broken": [4, Color(0.42, 0.31, 0.2, 1.0), "wood"], "barrel_tipped": [6, Color(0.36, 0.26, 0.17, 1.0), "wood"], "prop_urn": [0, Color(0.5, 0.4, 0.31, 1.0), "stone"]}
const POOL := 48                      ## boards there are in all: the oldest are taken back (24 Dec: 24, and one blow that breaks MOST barrels throws 35: it took back its own as it threw them)
const FADE := 0.9                     ## s a board takes to go, each a little after the last
const CLATTER := 4                    ## landings one blow is heard by
const AFLOAT := 4.0                   ## m round a blow that water is looked for: boards float
const LIE_S := 16.0                   ## s they lie before they go
const MOST := 5                       ## props one blow breaks

static var _pool: Array = []          ## [RigidBody3D, MeshInstance3D, until (ms), Tween as it goes]
static var _next := 0
static var _loud := 0                 ## landings still to be heard from the last blow
static var _heard := 0                ## ms: the last one
static var _float: Node = null        ## holds up the boards in water (Afloat), asleep while there are none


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
	if r >= FELT:
		_throw_again(at, r, force, dir)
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
	var mat: Material = load("res://core/world/realm/site_props.gd").call(&"_prop_wood")      # (by the mesh's own UVs: wood() lies in the world's, and the grain swam through a flying board)
	const SIZES: Array[Vector3] = [Vector3(0.52, 0.03, 0.11), Vector3(0.38, 0.03, 0.09), Vector3(0.26, 0.035, 0.07)]
	var meshes: Array[Mesh] = []
	for i in SIZES.size():
		meshes.append(_splint(SIZES[i], i))
	var root := Node3D.new()
	root.name = "BreakBoards"
	host.add_child(root)
	WreckFire.warm(root)
	_float = Afloat.new()
	_float.name = "Afloat"
	_float.set(&"pool", _pool)
	root.add_child(_float)
	var feel := PhysicsMaterial.new()
	feel.friction = 0.8
	feel.bounce = 0.24                        # a dry board on hard ground hops once and rattles; it does not land dead
	for i in POOL:
		var rb := RigidBody3D.new()
		rb.collision_layer = 0
		rb.collision_mask = Layers.WORLD
		rb.mass = [1.1, 0.7, 0.45][i % 3]
		rb.physics_material_override = feel
		rb.linear_damp = 0.12
		rb.angular_damp = 0.7                     # (it lies down: with none a board spun on its corner for seconds)
		rb.max_contacts_reported = 1
		rb.body_entered.connect(_landed.bind(i))
		rb.freeze = true
		rb.can_sleep = true
		rb.visible = false
		rb.process_mode = Node.PROCESS_MODE_DISABLED
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = SIZES[i % 3].max(Vector3.ONE * 0.05)
		cs.shape = bs
		rb.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i % 3]
		mi.material_override = mat
		mi.visibility_range_end = 40.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		root.add_child(rb)
		_pool.append([rb, mi, 0, null])


## A broken board: weathered faces, both ends torn to pale splinters. (24 Dec: a plain box, and with no vertex colour under a material whose
## albedo is lifted for the props' dark baked ones, so every board of a wreck lay there chalk white.)
static func _splint(size: Vector3, seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 411 + seed_v
	var h := size * 0.5
	const TEETH := 5
	var near: Array[Vector2] = []             # along z at each end: (z, how far in the end is torn)
	var ends: Array = []
	for e in 2:
		near = []
		for i in TEETH:
			near.append(Vector2(lerpf(-h.z, h.z, float(i) / (TEETH - 1)), rng.randf_range(0.0, 0.02) if i % 2 == e else rng.randf_range(0.04, 0.09)))
		ends.append(near)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var old := Color(0.17, 0.135, 0.1)
	var raw := Color(0.34, 0.25, 0.16)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color) -> void:
		var n := (c - a).cross(b - a).normalized()
		for v: Array in [[a, ca], [b, cb], [c, cb], [a, ca], [c, cb], [d, ca]]:
			st.set_normal(n)
			st.set_color(v[1])
			st.set_uv(Vector2((v[0] as Vector3).x + (v[0] as Vector3).y, (v[0] as Vector3).z + (v[0] as Vector3).y) * 2.0)
			st.add_vertex(v[0])
	for i in TEETH - 1:
		for y: float in [h.y, -h.y]:
			var l0 := Vector3(-h.x + ends[0][i].y, y, ends[0][i].x)
			var l1 := Vector3(-h.x + ends[0][i + 1].y, y, ends[0][i + 1].x)
			var r0 := Vector3(h.x - ends[1][i].y, y, ends[1][i].x)
			var r1 := Vector3(h.x - ends[1][i + 1].y, y, ends[1][i + 1].x)
			var ml0 := Vector3(-h.x + 0.12 * size.x + 0.06, y, l0.z)
			var ml1 := Vector3(ml0.x, y, l1.z)
			var mr0 := Vector3(-ml0.x, y, l0.z)
			var mr1 := Vector3(-ml0.x, y, l1.z)
			if y > 0.0:
				quad.call(l1, ml1, ml0, l0, raw, old)
				quad.call(ml1, mr1, mr0, ml0, old, old)
				quad.call(mr1, r1, r0, mr0, old, raw)
			else:
				quad.call(l0, ml0, ml1, l1, raw, old)
				quad.call(ml0, mr0, mr1, ml1, old, old)
				quad.call(mr0, r0, r1, mr1, old, raw)
		var a := Vector3(-h.x + ends[0][i].y, h.y, ends[0][i].x)
		var b := Vector3(-h.x + ends[0][i + 1].y, h.y, ends[0][i + 1].x)
		quad.call(a, a - Vector3.UP * size.y, b - Vector3.UP * size.y, b, raw, raw)
		a = Vector3(h.x - ends[1][i].y, h.y, ends[1][i].x)
		b = Vector3(h.x - ends[1][i + 1].y, h.y, ends[1][i + 1].x)
		quad.call(b, b - Vector3.UP * size.y, a - Vector3.UP * size.y, a, raw, raw)
	for z: float in [-h.z, h.z]:
		var k := 0 if z < 0.0 else TEETH - 1
		var a := Vector3(-h.x + ends[0][k].y, h.y, z)
		var b := Vector3(h.x - ends[1][k].y, h.y, z)
		if z < 0.0:
			quad.call(b, b - Vector3.UP * size.y, a - Vector3.UP * size.y, a, old, old)
		else:
			quad.call(a, a - Vector3.UP * size.y, b - Vector3.UP * size.y, b, old, old)
	st.generate_tangents()
	return st.commit()


static func _boards(near: Node, at: Vector3, out: Vector3, force: float, n: int) -> void:
	if _pool.is_empty() or not is_instance_valid(_pool[0][0]):
		warm(near.get_tree().current_scene)
	var until := Time.get_ticks_msec() + int(LIE_S * 1000.0)
	_loud = CLATTER
	if is_instance_valid(_float) and _by_water(at):
		_float.set_physics_process(true)
	for i in n:
		var row: Array = _pool[_next]
		_next = (_next + 1) % POOL
		row[2] = until
		if row[3] != null and (row[3] as Tween).is_valid():
			(row[3] as Tween).kill()               # (thrown again as it went: the old fade went on and took the new board out of the air)
		row[3] = null
		var rb: RigidBody3D = row[0]
		rb.contact_monitor = true
		rb.linear_damp = 0.12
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
	var k := 0
	for row: Array in _pool:
		if not is_instance_valid(row[0]) or not (row[0] as RigidBody3D).visible or int(row[2]) > now or row[3] != null:
			continue
		var rb: RigidBody3D = row[0]
		rb.freeze = true
		rb.contact_monitor = false
		var tw := rb.create_tween()
		row[3] = tw
		tw.tween_interval(0.13 * float(k % 7))      # one after another, not the whole wreck in one breath
		k += 1
		tw.tween_property(row[1], "scale", Vector3.ONE * 0.02, FADE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			rb.visible = false
			rb.process_mode = Node.PROCESS_MODE_DISABLED)


## A blow finds the last one's boards lying there: they jump again, away from it.
static func _throw_again(at: Vector3, r: float, force: float, dir: Vector3) -> void:
	for row: Array in _pool:
		if not is_instance_valid(row[0]) or not (row[0] as RigidBody3D).visible or row[3] != null:
			continue
		var rb: RigidBody3D = row[0]
		var off := rb.global_position - at
		var d := off.length()
		if d > r * 1.2 or absf(off.y) > r:
			continue
		var out := dir if dir != Vector3.ZERO else Vector3(off.x, 0.0, off.z).normalized()
		var k := force * (1.0 - 0.7 * d / (r * 1.2)) * randf_range(0.25, 0.55) / (0.5 + rb.mass)
		rb.sleeping = false
		rb.linear_velocity += out * k + Vector3.UP * k * randf_range(0.4, 0.8)
		rb.angular_velocity += Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))


## A board comes down: the first few of a blow are heard, not all in one tick, softer the slower it falls.
static func _landed(_on: Node, i: int) -> void:
	var rb := (_pool[i] as Array)[0] as RigidBody3D if i < _pool.size() else null
	if rb == null or not is_instance_valid(rb):
		return
	rb.set_deferred(&"contact_monitor", false)     # (once a throw)
	var now := Time.get_ticks_msec()
	var v := rb.linear_velocity.length()
	if _loud <= 0 or now - _heard < 70 or v < 0.8:
		return
	_loud -= 1
	_heard = now
	Sfx.play_stream(Foley.take("step_wood"), rb.global_position, clampf(-17.0 + v * 1.6, -16.0, -7.0), 1.45 - 0.35 * rb.mass, 0.12)


static func _by_water(at: Vector3) -> bool:
	for off: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		if RL.in_water(at.x + off.x * AFLOAT, at.z + off.y * AFLOAT):
			return true
	return false


## The boards that fall in water ride on it, bob and drift (they went to the bottom and lay there). Runs only after a blow by water.
class Afloat extends Node:
	var pool: Array = []

	func _ready() -> void:
		set_physics_process(false)

	func _physics_process(_dt: float) -> void:
		var any := false
		for row: Array in pool:
			var rb := row[0] as RigidBody3D
			if not is_instance_valid(rb) or not rb.visible or rb.freeze:
				continue
			any = true
			var p := rb.global_position
			if not RL.in_water(p.x, p.z):
				continue
			var deep: float = RL.water_y_at(p.x, p.z) - p.y
			if deep < -0.06:
				continue
			if rb.linear_damp < 1.0:                        # just in: it rings the water, and the water holds it back from now on
				rb.linear_damp = 2.2
				if Blows.drops.size() < 8:
					Blows.drops.append(Vector3(p.x, p.z, 0.25))
			rb.sleeping = false
			var flat := rb.global_basis.y * (1.0 if rb.global_basis.y.y >= 0.0 else -1.0)
			rb.apply_central_force(Vector3.UP * rb.mass * 9.8 * clampf(1.0 + deep * 9.0, 0.0, 2.2) + Vector3(WxState.dir.x, 0.0, WxState.dir.y) * rb.mass * WxState.strength * 0.7)
			rb.apply_torque(flat.cross(Vector3.UP) * rb.mass * 0.12 - rb.angular_velocity * rb.mass * 0.03)
		if not any:
			set_physics_process(false)


static func release() -> void:
	WreckFire.release()
	_pool.clear()
	_float = null
	_next = 0
