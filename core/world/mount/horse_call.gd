extends RefCounted
## A horse's run to a whistle (30 Nov: moved out of horse.gd, which the lint holds under 1000 lines; the code is as it was). On the
## physics tick while it runs: five short looks pick a way round what is ahead, and after 1.6 s without getting anywhere
## (or a run of 45 s) and it gives up and comes to stand beside her (Horse.land_beside: horse_arrive.gd). Static; `h` is the
## Horse. Load by path (no class_name).

const StepUp := preload("res://core/enemy/step_up.gd")
const BRAKE := 6.0                ## m/s^2: the pace it may still carry this near to her
const HorseBond := preload("res://core/world/mount/horse_bond.gd")
const Arrive := preload("res://core/world/mount/horse_arrive.gd")
const Paddock := preload("res://core/world/mount/horse_paddock.gd")


static func run(h: Variant, dt: float) -> void:
	var node := h as Node3D
	if h._call_who == null:
		return
	if h.rider != null or not is_instance_valid(h._call_who):
		h._stop_call()
		return
	h._space = node.get_world_3d().direct_space_state
	h._call_t += dt
	var who: Node3D = h._call_who
	var to: Vector3 = who.global_position - node.global_position
	to.y = 0.0
	var dist := to.length()
	var left := dist - float(h.CALL_STOP)
	if left < 0.05 and float(h.speed) < 0.3:
		h._stop_call()
		return
	# getting nowhere is measured on the ground covered: under a metre in 1.6 s while still well short of her
	h._stuck_t += dt
	var stuck := false
	if left <= 2.0 or h._stuck_t >= 1.6:
		stuck = left > 2.0 and node.global_position.distance_to(h._stuck_from) < 1.0
		h._stuck_t = 0.0
		h._stuck_from = node.global_position
	if h._call_t > float(h.CALL_GIVE_UP) or stuck:
		h._arrive_beside()
		return
	var dir := to / maxf(dist, 0.001)
	var base := node.global_position + Vector3.UP * 0.9
	var pick := dir
	var free := false
	# as the ridden probe and a rival look: props and people too, a shoulder's width either side
	var skip: Array[RID] = Paddock._own(node)
	if who is CollisionObject3D:
		skip.append((who as CollisionObject3D).get_rid())
	var space: PhysicsDirectSpaceState3D = h._space
	var half := 0.35 * float(h._scale())
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var d := dir.rotated(Vector3.UP, turn)
		var side := d.cross(Vector3.UP) * half
		var clear := true
		for off: Vector3 in [side, -side]:
			var q := PhysicsRayQueryParameters3D.create(base + off, base + off + d * 2.4, Layers.WORLD | Layers.PROPS, skip)
			clear = clear and space.intersect_ray(q).is_empty()
		if clear:
			pick = d
			free = true
			break
	var wading := StepUp.water_depth(node.global_position) > 0.05 and not bool(h._d.get("wade", false))
	var top := float(h._d.gallop) * HorseBond.mult(String(h.breed))
	var want := minf(top, float(h._d.walk)) if wading else (top if dist > 14.0 else float(h._d.trot))
	want = minf(want, sqrt(2.0 * BRAKE * maxf(left + 0.1, 0.0)))       # brought up short of her in its own stride, legs and all
	if not free or left < 0.0:
		want = 0.0
	h.speed = move_toward(h.speed, want, (14.0 if left < 0.0 else 7.0) * dt)
	h._yaw = lerp_angle(h._yaw, atan2(-pick.x, -pick.z), 1.0 - exp(-7.0 * dt))
	var yaw: float = h._yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var np := node.global_position + fwd * float(h.speed) * dt
	var g: Vector3 = h._ground(np)
	if g.y - node.global_position.y > float(h._d.climb) + 0.5 or node.global_position.y - g.y > 4.0:      # a wall of earth, or a drop: it takes neither
		np = node.global_position
	else:
		# at the pace of the slope it is running (eased on an average, it ran knee deep uphill and hung in the air down)
		np.y = move_toward(node.global_position.y, g.y, (float(h.speed) * 0.8 + 1.0) * dt)
	node.global_position = np
	node.global_basis = Basis(Vector3.UP, yaw)
	h._phase_prev = h._phase
	h._phase += TAU * h._rig.freq(h.speed) * dt
	h._accel = Vector2((h.speed - h._speed_prev) / maxf(dt, 0.001), 0.0)
	h._speed_prev = h.speed
	h._hooves(dt)


## Gave up on the way: it comes to stand beside the wanderer, on clear ground out of view where there is such a place.
static func give_up(h: Variant) -> void:
	var who: Node3D = h._call_who
	h._stop_call()
	if who == null:
		return
	if not land(h, who):
		Events.toast.emit("%s cannot find a way to you here." % HorseBond.name_of(String(h.breed)))


## Set the horse down beside `who` (the whistle from afar, or a run that got stuck): horse_arrive.gd, facing her, with the
## physics interpolation reset so it is not drawn for a tick between where it was (up to 320 m off) and where it lands, the
## heading with the node's (Horse.face). False when no spot near her will take a horse.
static func land(h: Variant, who: Node3D) -> bool:
	var node := h as Node3D
	var spot: Vector3 = Arrive.spot(node, who, float(h._scale()))
	if spot == Vector3.INF:
		return false
	var to := who.global_position - spot
	node.global_position = spot
	h.face(atan2(-to.x, -to.z))
	h.speed = 0.0
	h._tilt = Vector2.ZERO
	h._tilt_prev = Vector2.ZERO
	h.at_post = false
	node.reset_physics_interpolation()
	return true
