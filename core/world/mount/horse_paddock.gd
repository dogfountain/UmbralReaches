extends RefCounted
## A horse at its hitching post is not a statue (stables): it strolls the paddock. Unowned, unridden stock within a few
## metres of its post picks a point now and then, turns its head and body toward it at the breed's easing, walks there
## at a walk (the rig's own gait, paced by the ground covered: no skating), grazes a while, and does it again. A wanderer
## who comes within 4.5 m (to buy it) stops it and has it turn to face him. A forward ray turns it from fences and
## walls, and it only picks points it can walk to and turn round on (_room); the ground is followed with a ray, eased. While it strolls it draws itself every rendered frame (physics
## interpolation off on the node: moved in _process); when it is bought or ridden the mode is given back. Cost: one ray a
## few times a second per horse within 40 m of the camera; asleep beyond. Static; `h` is the Horse, `wd` its state.
const RANGE := 3.4                         ## how far from its post it strolls
const WALK := 0.95                         ## m/s
const NEAR_BUYER := 4.5
const SLEEP_R := 40.0


static func step(h: Variant, wd: Dictionary, dt: float) -> void:
	var node := h as Node3D
	# (30 Nov) whether it is owned is read once a second, not every frame (it walks the save's stable state)
	wd["own_t"] = float(wd.get("own_t", 0.0)) - dt
	if float(wd.own_t) <= 0.0:
		wd["own_t"] = 1.0
		wd["owned"] = h.owned()
	var live: bool = h.rider == null and not bool(wd.owned) and h.at_post and not h._air and float(h._land) <= 0.0 and float(h._gather) <= 0.0
	if not live:
		if bool(wd.get("off", false)):
			wd["off"] = false
			wd["moving"] = false
			node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
			node.reset_physics_interpolation()
		return
	var cam := node.get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(node.global_position) > SLEEP_R:
		wd["moving"] = false
		return
	if not wd.has("home"):
		wd["home"] = node.global_position
		wd["goal"] = node.global_position
		wd["wait"] = 2.0 + randf() * 6.0
		wd["ray"] = 0.0
	if not bool(wd.get("off", false)):
		wd["off"] = true
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var home: Vector3 = wd.home
	var pos := node.global_position
	var player: Node3D = wd.get("player") as Node3D if is_instance_valid(wd.get("player")) else null
	if player == null:
		player = node.get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D      # (found once and kept, not looked up every frame)
		wd["player"] = player
	var buyer := player != null and player.global_position.distance_to(pos) < NEAR_BUYER
	var want := 0.0
	var yaw_goal := node.global_rotation.y
	if buyer:
		# face the one who has come to buy: the head toward him, the body turning slowly
		var to := player.global_position - pos
		yaw_goal = atan2(-to.x, -to.z)
		wd["wait"] = maxf(float(wd.get("wait", 0.0)), 2.0)
		h.face(lerp_angle(node.global_rotation.y, yaw_goal, 1.0 - exp(-2.0 * dt)))     # (the node and drive()'s heading together: B1.1)
	elif bool(wd.get("picking", false)):
		pass                                    # (physics on its own thread: the next point is picked on the tick; it stands)
	elif float(wd.get("wait", 0.0)) > 0.0:
		wd["wait"] = float(wd.wait) - dt
		if float(wd.wait) <= 0.0:
			_repick(h, wd, home)
	else:
		var goal: Vector3 = wd.goal
		var to2 := Vector2(goal.x - pos.x, goal.z - pos.z)
		var d := to2.length()
		if d < 0.3:
			wd["wait"] = 7.0 + randf() * 14.0
			h._graze_t = 7.0                        # it puts its head down to the grass on arriving
		else:
			yaw_goal = atan2(-to2.x, -to2.y)
			var diff := absf(angle_difference(node.global_rotation.y, yaw_goal))
			h.face(lerp_angle(node.global_rotation.y, yaw_goal, 1.0 - exp(-2.6 * dt)))
			want = WALK * smoothstep(0.0, 1.2, d) * (1.0 - smoothstep(0.35, 0.9, diff))
			# a fence or a wall ahead: think again
			wd["ray"] = float(wd.get("ray", 0.0)) - dt
			if float(wd.ray) <= 0.0:
				wd["ray"] = 0.35
				if Phys.open():
					var fwd := Vector3(-sin(node.global_rotation.y), 0.0, -cos(node.global_rotation.y))
					var sp := Phys.space(node)
					var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.9, pos + Vector3.UP * 0.9 + fwd * 1.8, Layers.WORLD | Layers.PROPS, _own(node))
					if not sp.intersect_ray(q).is_empty():
						wd["goal"] = _pick(h, home)
						want = 0.0
				else:
					Phys.at_tick(Callable(h.late, &"paddock_fence"))
	h.speed = lerpf(float(h.speed), want, 1.0 - exp(-3.0 * dt))
	if float(h.speed) < 0.02 and want == 0.0:
		h.speed = 0.0
	wd["moving"] = float(h.speed) > 0.0
	if float(h.speed) > 0.0:
		var fwd2 := Vector3(-sin(node.global_rotation.y), 0.0, -cos(node.global_rotation.y))
		var np := pos + fwd2 * float(h.speed) * dt
		np.y = lerpf(pos.y, h.late.ground(np).y, 1.0 - exp(-8.0 * dt))
		node.global_position = np
		h._phase += TAU * h._rig.freq(float(h.speed)) * dt


## The next point now (single-threaded, or on a tick), else on the next physics tick with the horse standing meanwhile.
static func _repick(h: Variant, wd: Dictionary, home: Vector3) -> void:
	if Phys.open():
		wd["goal"] = _pick(h, home)
		return
	wd["picking"] = true
	Phys.at_tick(Callable(h.late, &"paddock_pick"))


## A point within the paddock that is not a cliff: the ground there no more than half a metre from the post's.
## None in six: it stays where it is and grazes on.
static func _pick(h: Variant, home: Vector3) -> Vector3:
	var node := h as Node3D
	var pos := node.global_position
	var rail := _rail(node, home)
	for _i in 6:
		var a := randf() * TAU
		var p := home + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.2, RANGE)
		var g: Vector3 = h._ground(p)
		if absf(g.y - home.y) < 0.5 and _off_rail(rail, pos, g) and _room(node, pos, g, h._scale()):
			return g
	return pos


const TURN := 1.15                         ## m, a horse of scale 1: what its nose and rump sweep when it turns on the spot


## Room for the horse at `to` (it turns there to its next point: the whole circle its nose and rump sweep) and along the walk there,
## a shoulder's width either side. One shape and two rays, on the tick, once a pick.
static func _room(node: Node3D, from: Vector3, to: Vector3, sc: float) -> bool:
	var sp := Phys.space(node)
	if sp == null:
		return true
	var q := PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = TURN * sc
	cyl.height = 0.9
	q.shape = cyl
	q.transform = Transform3D(Basis.IDENTITY, to + Vector3.UP * 1.15)
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.exclude = _own(node)
	if not sp.intersect_shape(q, 1).is_empty():
		return false
	var side := (to - from).cross(Vector3.UP).normalized() * 0.4 * sc
	for s: float in [-1.0, 1.0]:
		var up := Vector3.UP * 0.9 + side * s
		if not sp.intersect_ray(PhysicsRayQueryParameters3D.create(from + up, to + up, Layers.WORLD | Layers.PROPS, q.exclude)).is_empty():
			return false
	return true


## The horse's own body (horse_body.gd), which is never in its way.
static func _own(node: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	var body := node.get_node_or_null("HorseBody") as CollisionObject3D
	if body != null:
		out.append(body.get_rid())
	return out


## The rail it is tied at (a stables' post beside its home), or null.
static func _rail(node: Node3D, home: Vector3) -> Node3D:
	for n in node.get_tree().get_nodes_in_group(&"map_marker"):
		if n is Node3D and String(n.get_meta(&"map_kind", "")) == "vendor" and (n as Node3D).global_position.distance_to(home) < 2.0:
			return n as Node3D
	return null


## Does a walk from `from` to `to` keep on the horse's side of its rail (its local +z), a flank's width clear?
static func _off_rail(rail: Node3D, from: Vector3, to: Vector3) -> bool:
	if rail == null:
		return true
	var side := signf(rail.to_local(from).z)
	return rail.to_local(to).z * (side if side != 0.0 else 1.0) > TURN
