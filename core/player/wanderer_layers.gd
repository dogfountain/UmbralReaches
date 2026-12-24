extends RefCounted
## The wanderer's procedural layers over the mixed clips, moved out of core/player/wanderer_clips.gd (its length): the lean,
## a hit's kick, the twist toward the aim, the look-at and the landing's weight (procedural); the life layers and the cloth's
## and the weather's feel of the body (life); the feet's ground probes, IK and foot locks (ik_tick). Static; `wc` is the
## WandererClips, all on its mixer and state, exactly as before the move.
## Load by path (no class_name): const Layers := preload("res://core/player/wanderer_layers.gd")

const Smooth := preload("res://core/enemy/pose_smooth.gd")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const Gear := preload("res://core/player/wanderer_gear.gd")
const Spec := preload("res://core/player/wanderer_clip_spec.gd")
const SOLE := 0.045                 ## m: his boots' soles (heel to ball) lie this far under his own origin in the model: he stood in the floor


## A rotation in the rig's axes (x right, y up, -z forward) as one in the skeleton's (the model is turned round).
static func rq(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(Vector3(-axis.x, axis.y, -axis.z), angle)


static func procedural(wc: Variant, lv: Vector3, acc: Vector3, speed: float, dt: float) -> void:
	# lean: into a turn (roll to the inside), into acceleration (forward), back when braking
	var run := clampf((speed - 3.0) / 4.5, 0.0, 1.0)
	var roll_t := clampf(wc._yaw_rate * speed * 0.014, -0.16, 0.16)
	var pitch_t := clampf(-acc.z * 0.012, -0.12, 0.2) + run * 0.05
	var sx := Smooth.spring(wc._lean.x, wc._lean_v.x, roll_t, 8.0, dt)
	var sy := Smooth.spring(wc._lean.y, wc._lean_v.y, pitch_t, 7.0, dt)
	wc._lean = Vector2(sx.x, sy.x)
	wc._lean_v = Vector2(sx.y, sy.y)
	var lean_q := rq(Vector3.BACK, wc._lean.x) * rq(Vector3.RIGHT, -wc._lean.y)
	wc.mx.rotate_global(wc._b_hips, Quaternion.IDENTITY.slerp(lean_q, 0.2))
	wc.mx.rotate_global(wc._b_spine, Quaternion.IDENTITY.slerp(lean_q, 0.35))
	wc.mx.rotate_global(wc._b_chest, Quaternion.IDENTITY.slerp(lean_q, 0.45))
	# a hit's kick (on top of the authored reaction): the torso and head rock off the blow on a spring
	var kx := Smooth.spring(wc._kick.x, wc._kick_v.x, 0.0, 14.0, dt)
	var ky := Smooth.spring(wc._kick.y, wc._kick_v.y, 0.0, 14.0, dt)
	wc._kick = Vector2(kx.x, ky.x)
	wc._kick_v = Vector2(kx.y, ky.y)
	if wc._kick.length_squared() > 0.00001:
		var kv: Vector2 = ((wc._kick as Vector2) * 0.4).limit_length(0.21)          # (a plain blow about 5 degrees, never over 12: at a twentieth it could not be seen)
		var kq := rq(Vector3.RIGHT, kv.x) * rq(Vector3.BACK, -kv.y)
		wc.mx.rotate_global(wc._b_chest, kq)
		wc.mx.rotate_global(wc._b_head, kq)
	# hurt (WandererLife's `injured`): bowed over it, a hitch in the stride
	var inj: float = wc.rig.idle_ctx.get("injured", 0.0)
	if inj > 0.01:
		wc.mx.rotate_global(wc._b_spine, rq(Vector3.RIGHT, -0.12 * inj) * rq(Vector3.BACK, 0.06 * inj * sin(TAU * wc._phase) * clampf(speed / 3.0, 0.0, 1.0)))
		wc.mx.rotate_global(wc._b_head, rq(Vector3.RIGHT, -0.1 * inj))
	# the upper body turned toward the aim (twist: + left), hips holding the run
	var tw := Smooth.spring(wc._twist, wc._twist_v, float(wc.rig.twist), 12.0, dt)
	wc._twist = tw.x
	wc._twist_v = tw.y
	if absf(wc._twist) > 0.002:
		wc.mx.rotate_global(wc._b_spine, rq(Vector3.UP, wc._twist * 0.3))
		wc.mx.rotate_global(wc._b_chest, rq(Vector3.UP, wc._twist * 0.4))
		wc.mx.rotate_global(wc._b_uchest, rq(Vector3.UP, wc._twist * 0.2))
	# look-at: the head leads the eyes' target, within what a neck allows
	var want := Vector2.ZERO
	var tp: Vector3 = wc.rig.look_at_point
	var mark: Vector3 = wc.rig.idle_ctx.get("look", Vector3.INF)
	if tp == Vector3.INF:
		tp = mark
	elif wc.rig.look_idle and mark != Vector3.INF and wc._act != null and int(wc.rig._ia_last) == 8:
		tp = mark                                              # the act that looks at a landmark looks at it, not where the view does
		wc.rig.idle_ctx["look_done"] = mark
	if tp != Vector3.INF and wc.rig._head != null:
		var d: Vector3 = wc.rig.global_basis.orthonormalized().inverse() * (tp - wc.rig._head.global_position)
		var yw := atan2(-d.x, -d.z)
		if absf(yw) < 1.7:
			want = Vector2(clampf(yw - wc._twist * 0.9, -1.0, 1.0), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.55, 0.55))
	var ly := Smooth.spring(wc._look.x, wc._look_v.x, want.x, 9.0, dt)
	var lp := Smooth.spring(wc._look.y, wc._look_v.y, want.y, 9.0, dt)
	wc._look = Vector2(ly.x, lp.x)
	wc._look_v = Vector2(ly.y, lp.y)
	if wc._look.length_squared() > 0.00001:
		wc.mx.rotate_global(wc._b_uchest, rq(Vector3.UP, wc._look.x * 0.12))
		wc.mx.rotate_global(wc._b_neck, rq(Vector3.UP, wc._look.x * 0.3) * rq(Vector3.RIGHT, wc._look.y * 0.35))
		wc.mx.rotate_global(wc._b_head, rq(Vector3.UP, wc._look.x * 0.45) * rq(Vector3.RIGHT, wc._look.y * 0.55))
	# the body's weight on a landing (a spring on the hips' height); the breath is WandererMotion's
	var ds := Smooth.spring(wc._dip, wc._dip_v, 0.0, 15.0, dt)
	wc._dip = ds.x
	wc._dip_v = ds.y
	wc._lift = SOLE * (1.0 - maxf(wc._ov[5], wc._ov[0]))         # (not in the saddle, nor by his hands from a ledge)
	if wc._b_hips >= 0:
		var hp: Vector3 = wc.mx.pos[wc._b_hips]
		hp.y += wc._dip * 0.2 + wc._lift
		wc.mx.pos[wc._b_hips] = hp


## The life layers (core/player/wanderer_motion.gd) over everything mixed so far, and the cloth's feel of the body's motion
## and the weather's wind.
static func life(wc: Variant, vel: Vector3, lv: Vector3, acc: Vector3, speed: float, on_floor: bool, dt: float) -> void:
	var moving := 0.0
	for i in wc._gn:
		moving += wc._gw[i]
	moving *= wc._dw[0]                                      # the gait layers are a forward walk's (the strafes and backing keep theirs)
	var taken := maxf(maxf(wc._c_w, wc._h_w), maxf(wc._guard_w, maxf(wc._wind_w, wc._charge_w)))
	taken = maxf(taken, float(wc.rig.ride))
	for k in 5:
		taken = maxf(taken, wc._ov[k])
	if wc._state == wc.S_AIR or wc._state == wc.S_MOVE or wc._dead:
		taken = 1.0
	var calm := 1.0 - clampf(taken, 0.0, 1.0)              # (an idle act leaves him his legs)
	taken = maxf(taken, wc._act_w * 0.85)
	var busy: bool = (wc.rig.look_at_point != Vector3.INF and not wc.rig.look_idle) or wc.rig.idle_ctx.get("look", Vector3.INF) != Vector3.INF
	var hand: Vector3 = wc._bone_xf(wc._b_hand_r).origin if wc._b_hand_r >= 0 else Vector3.ZERO
	wc.motion.air_t = wc._air_t if wc._state == wc.S_AIR else -1.0
	wc.motion.air_vy = vel.y
	wc.motion.air_arms = 1.0 - clampf(maxf(wc._c_w, wc._h_w), 0.0, 1.0)
	wc.motion.tick(lv, acc, wc._yaw_rate, wc._phase, moving, 1.0 if wc._state == wc.S_LOCO else 0.0, 1.0 - clampf(taken, 0.0, 1.0), calm, wc._still_t,
		on_floor, wc.rig.global_transform, hand, busy, wc.wx_force, dt)
	# the cloth is simulated about the hips (a lunge does not fling it): the body's travel and its changes of speed reach
	# it as a force (the hem trails a walk, swings on past a stop), with the weather's wind
	var aw: Vector3 = (vel - wc._vw_prev) / dt
	wc._vw_prev = vel
	aw.y = 0.0
	if aw.length() > 60.0:
		aw = aw.normalized() * 60.0
	wc._aw_f = wc._aw_f.lerp(aw, 1.0 - exp(-18.0 * dt))
	var sb := wc.skel.get_node_or_null(^"Cloth") as SpringBoneSimulator3D       # (a level-of-detail switch rebuilds it)
	if sb != null:
		ClothSprings.weather(sb, wc.motion.cloth_wind - Vector3(vel.x, 0.0, vel.z) * 0.08 - wc._aw_f * 0.03, wc.motion.soak)
	if wc.robe != null:                                    # the skirt feels the weather's wind and the wet itself (its own air)
		wc.robe.wind = wc.motion.robe_wind
		wc.robe.turb = wc.motion.robe_turb
		wc.robe.soak = wc.motion.soak
	if wc.look != null:                                    # (WandererLook: it has weather())
		wc.look.weather(wc.motion.soak, wc.motion.snow)


## Probe the ground under each foot (two rays a tick, as the procedural gait does) and hand the offsets to the IK.
static func ik_tick(wc: Variant, on_floor: bool, dt: float) -> void:
	if wc.ik == null:
		return
	var legs_free: bool = wc.rig.hang < 0.05 and wc.rig.steep < 0.3 and wc.rig.slide < 0.5 and wc.rig.ride < 0.3 and wc._state != wc.S_MOVE
	var on: bool = on_floor and legs_free and wc._state != wc.S_AIR
	var origin: Vector3 = wc.rig.global_position
	var lift: float = wc._lift * wc.rig.scale.y
	wc.ik.plane_y = origin.y + lift                          # (where the clips' ground is, with the soles stood up on the floor)
	var space: PhysicsDirectSpaceState3D = Phys.try_space(wc.rig) if on else null
	var a := 1.0 - exp(-16.0 * dt)
	var lowest := 0.0
	var first := true
	for i in 2:
		var dy := 0.0
		var n := Vector3.UP
		if space != null:
			var bx: Vector3 = wc._bone_xf(wc._b_foot[i]).origin
			var p: Vector3 = wc.rig.global_transform * bx
			wc._ray.from = Vector3(p.x, origin.y + 0.7, p.z)
			wc._ray.to = Vector3(p.x, origin.y - 0.9, p.z)
			var hit := space.intersect_ray(wc._ray)
			if not hit.is_empty() and (hit.normal as Vector3).y >= 0.5:
				dy = clampf((hit.position as Vector3).y - origin.y, -0.45, 0.45)
				n = hit.normal
		wc._ik_dy[i] = lerpf(wc._ik_dy[i], dy, a)
		wc._ik_n[i] = wc._ik_n[i].lerp(n, a).normalized()
		lowest = wc._ik_dy[i] if first else minf(lowest, wc._ik_dy[i])
		first = false
	wc._ik_hdy = lerpf(wc._ik_hdy, clampf(lowest, -0.35, 0.2), 1.0 - exp(-10.0 * dt))
	wc.ik.set_tick(wc._ik_hdy + wc.motion.bob, wc._ik_dy, wc._ik_n)    # (the gait's pelvis bob: planted feet stay put)
	if wc._b_toes[0] >= 0 and wc._b_toes[1] >= 0:             # feet held where they came down (core/anim/foot_lock.gd)
		wc._balls[0] = wc._bone_xf(wc._b_toes[0]).origin - Vector3.UP * wc._lift
		wc._balls[1] = wc._bone_xf(wc._b_toes[1]).origin - Vector3.UP * wc._lift
		for j in 2:
			wc._ankles[j] = wc._bone_xf(wc._b_foot[j]).origin
			wc._hipj[j] = wc._bone_xf(wc._b_thigh[j]).origin
		wc._locks.update(wc._balls, wc.rig.global_transform, wc.skel.global_basis, wc._hips_k, on and not wc._dead, dt, wc._ankles, wc._hipj)
		wc.ik.set_lock(wc._locks.sk)
		wc.ik.set_hold(wc._b_toes, wc._locks.at, wc._locks.on)        # held balls put exactly on their points in every drawn frame


const HEAD_OVER := 0.2                 ## m: the Head bone's height at which the hood, upside down, just touches the ground


## The dodge roll. The clip throws his arms out over his head as he goes over: the staff went 1.4 m into the ground, his hands and hood 0.3.
## He holds it across his chest instead (the guard's arms: it lies along the line he rolls about), and his hips rise by
## what his head would be under.
static func tuck_roll(wc: Variant) -> void:
	if wc._mv != wc.clips.get(Spec.MOVES[&"roll"]):
		return
	var u: float = wc._mv_t / wc._mv_len
	wc.mx.over(wc.clips.get(Spec.HOLD_GUARD) as Animation, 0.0, smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.8, 1.0, u)), wc._m_arms)
	var low: float = HEAD_OVER - (wc._bone_xf(wc._b_head) as Transform3D).origin.y
	if low > 0.0:
		var hp: Vector3 = wc.mx.pos[wc._b_hips]
		hp.y += low
		wc.mx.pos[wc._b_hips] = hp
	# what is left of the staff's dip as he comes round is taken out of its tilt (its head went 9 cm in, the orb with it)
	if wc._prop_staff < 0:
		return
	var st: Transform3D = wc._bone_xf(wc._prop_staff)
	var was := st.basis.y.normalized()
	var along := was
	for end: Vector2 in [Vector2(STAFF.y, ORB_R), Vector2(STAFF.x, 0.02)]:         # (its end, and how high over the ground that must stay)
		if st.origin.y + along.y * end.x < end.y:
			var y := clampf((end.y - st.origin.y) / end.x, -0.95, 0.95)
			var flat := Vector2(along.x, along.z).normalized() * sqrt(1.0 - y * y)
			along = Vector3(flat.x, y, flat.y)
	_lay_staff(wc, was, along)


## Turn the staff in his hand from lying along `was` to `along` (the rig's axes).
static func _lay_staff(wc: Variant, was: Vector3, along: Vector3) -> void:
	if along.dot(was) < 0.99999:
		var back := (wc._skel_in_rig as Transform3D).basis.inverse()
		wc.mx.rotate_global(wc._prop_staff, Quaternion((back * was).normalized(), (back * along).normalized()))


## What his hands and his staff meet (one a wanderer: WandererClips.room).
class Room extends RefCounted:
	var ahead := FAR                       ## the stone the last ray found ahead of him, and that eased (the rig's metres from his middle)
	var clear := FAR
	var was := Vector3.INF                 ## where he hung a tick ago
	var off := PackedFloat32Array([0.0, 0.0])        ## each hand's hold along the ledge against where the clip has it (left, right)
	var from := PackedFloat32Array([0.0, 0.0])       ## a reach's start, its end and its clock (-1: holding)
	var to := PackedFloat32Array([0.0, 0.0])
	var t := PackedFloat32Array([-1.0, -1.0])


const HAND_STEP := 0.12                ## m: a hold left this far behind is let go for the next ...
const HAND_LEAD := 0.16                ## ... this far ahead of him
const HAND_T := 0.2                    ## s: the reach


## Along a ledge hand over hand: each hand stays on its hold while the body goes by it, then reaches for the next, one at a time (the clip's
## own hands ride with the body: he glided along with them skating on the lip).
static func hands(wc: Variant, dt: float) -> void:
	var r: Room = wc.room
	var w: float = wc._ov[0]
	if w < 0.02:
		r.was = Vector3.INF
		r.off.fill(0.0)
		r.t.fill(-1.0)
		return
	var rig: Node3D = wc.rig
	var by := (rig.global_position - r.was).dot(rig.global_basis.x) / rig.global_basis.x.length_squared() if r.was != Vector3.INF else 0.0
	r.was = rig.global_position
	if absf(by) > 0.1:                      # (the catch itself, a teleport)
		by = 0.0
	var dir := signf(by) if absf(by) > 0.001 else 0.0
	for i in 2:
		var up := 0.0
		if r.t[i] >= 0.0:
			r.t[i] += dt / HAND_T
			var u := minf(r.t[i], 1.0)
			r.off[i] = lerpf(r.from[i], r.to[i], u * u * (3.0 - 2.0 * u))
			up = sin(PI * u) * 0.05
			if u >= 1.0:
				r.t[i] = -1.0
		else:
			r.off[i] -= by
			if r.t[1 - i] < 0.0 and (r.off[i] * dir < -HAND_STEP or (dir == 0.0 and absf(r.off[i]) > 0.04)):
				r.t[i] = 0.0
				r.from[i] = r.off[i]
				r.to[i] = HAND_LEAD * dir
		if absf(r.off[i]) > 0.002 or up > 0.0:
			var side := "Left" if i == 0 else "Right"
			_reach(wc, wc.mx.bone(side + "UpperArm"), wc.mx.bone(side + "LowerArm"), wc.mx.bone(side + "Hand"), Vector3(r.off[i], up, up) * w)


## Move the hand at the end of an arm by `by` (the rig's axes): the elbow keeps to its side, the hand keeps its turn.
static func _reach(wc: Variant, up: int, low: int, end: int, by: Vector3) -> void:
	if up < 0 or low < 0 or end < 0:
		return
	var mx: Variant = wc.mx
	var a := Gear._pose_xf(mx, up).origin
	var b := Gear._pose_xf(mx, low).origin
	var c := Gear._pose_xf(mx, end).origin
	var turn: Quaternion = mx.global_rot(end)
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var line := c + (wc._skel_in_rig as Transform3D).basis.inverse() * by - a
	var d := clampf(line.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	line = line.normalized()
	var pole := (b - a) - line * (b - a).dot(line)
	if pole.length_squared() < 0.000001:
		return
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var elbow := a + line * x + pole.normalized() * sqrt(maxf(l1 * l1 - x * x, 0.0))
	mx.rotate_global(up, Quaternion((b - a).normalized(), (elbow - a).normalized()))
	var b2 := Gear._pose_xf(mx, low).origin
	mx.rotate_global(low, Quaternion((Gear._pose_xf(mx, end).origin - b2).normalized(), (a + line * d - b2).normalized()))
	mx.rotate_global(end, turn * (mx.global_rot(end) as Quaternion).inverse())


const FAR := 2.2                       ## m ahead of him: past this nothing he holds reaches
const ORB_R := 0.1                     ## m: kept between the staff's line and the stone (the orb and its rings)
const STAFF := Vector2(-1.02, 1.365)   ## its foot and its head along its own length, from the grip
const HAND_IN := -0.25                 ## m: where the idle's hand is, before him


## The staff kept out of the stone in front of him: its head stands 0.45 m ahead at rest, 1.1 at a run and 2 at the end of a throw, and his body
## stops 0.35 from a wall. As the stone comes nearer than the clip needs, the arm comes in to the idle's carry and the staff is stood up in
## it. On a ledge the wall is right there: it hangs down his own side of it, and lies along the lip while he climbs. A staff blow keeps its swing.
static func staff_room(wc: Variant, on_floor: bool, dt: float) -> void:
	if wc._prop_staff < 0:
		return
	var r: Room = wc.room
	var climb: float = wc._mv_t / wc._mv_len if wc._state == wc.S_MOVE and wc._mv == wc.clips.get(Spec.MOVES[&"climb"]) else -1.0
	var ledge: bool = wc.rig.hang > 0.5 or (climb >= 0.0 and climb < 0.6)
	if ledge:
		r.clear = wc.rig.hang_gap
	else:
		if wc._state == wc.S_MOVE or wc._ov[5] > 0.01 or wc.rig.slide > 0.1:
			r.ahead = FAR
		elif Engine.get_physics_frames() % 2 == 0:
			r.ahead = _stone(wc)
		r.clear = lerpf(r.clear, r.ahead, 1.0 - exp(-18.0 * dt))
	var mx: Variant = wc.mx
	var st: Transform3D = wc._bone_xf(wc._prop_staff)
	# (the soles' lift, taken out of the staff along its own length: its foot stays where it was over the floor)
	if on_floor:
		var slip: float = wc._lift * clampf(st.basis.y.y, 0.0, 1.0)
		mx.pos[wc._prop_staff] = (mx.pos[wc._prop_staff] as Vector3) - (mx.rot[wc._prop_staff] as Quaternion) * Vector3.UP * slip
	var strikes: bool = wc._c_t >= 0.0 and (String(wc._c_kind).begins_with("strike") or wc._c_kind == &"heavy")
	if r.clear > FAR - 0.05 and climb < 0.0 or strikes and not ledge:
		return
	var lim := ORB_R - r.clear                      # nothing of it further forward than this (his front is -z)
	var hand: Vector3 = wc._bone_xf(wc._b_hand_r).origin
	if not ledge and hand.z < lim:
		mx.over(wc.clips[&"idle"], wc._idle_t, clampf((lim - hand.z) / maxf(HAND_IN - hand.z, 0.05), 0.0, 1.0), wc._m_arm_r)
	st = wc._bone_xf(wc._prop_staff)
	var was := st.basis.y.normalized()
	var along := was
	if climb >= 0.0:
		along = along.slerp(Vector3.RIGHT, smoothstep(0.08, 0.24, climb) * (1.0 - smoothstep(0.68, 0.86, climb)))
	for end: float in [STAFF.y, STAFF.x]:
		if st.origin.z + along.z * end < lim:
			var z := clampf((lim - st.origin.z) / end, -1.0, 1.0)
			var flat := Vector2(along.x, along.y).normalized() if absf(along.z) < 0.995 else Vector2.DOWN      # (Vector2.DOWN is +y: thrust straight out, it is stood up)
			flat *= sqrt(1.0 - z * z)
			along = Vector3(flat.x, flat.y, z)
	_lay_staff(wc, was, along)


## How far ahead of his shoulder the way is clear (the rig's metres, FAR at most). A foe in the way is what he is there to strike.
static func _stone(wc: Variant) -> float:
	var space: PhysicsDirectSpaceState3D = Phys.try_space(wc.rig)
	if space == null:
		return wc.room.ahead
	var xf: Transform3D = wc.rig.global_transform
	wc._ray.from = xf * Vector3(0.2, 1.25, 0.0)
	wc._ray.to = xf * Vector3(0.2, 1.25, -FAR)
	var hit := space.intersect_ray(wc._ray)
	if hit.is_empty():
		return FAR
	var body := hit.collider as Node
	return FAR if body != null and body.is_in_group(Groups.ENEMY) else ((hit.position as Vector3) - (wc._ray.from as Vector3)).length() / wc.rig.scale.y


const FACE_AT := Vector3(0.0, 0.05, 0.04)       ## the void face in the Head bone's space (the cowl's opening), and its size: a
const FACE_K := Vector3(1.0, 0.9, 0.6)          ## head's, inside the hood's walls (9 Dec: the hood is fitted to his head in the mesh,
                                                ## tools/blender/aaa/wanderer_hoodfix.py fit(); 1.2 x 1.1 came through its sides and crown,
                                                ## and at its full depth the void stood out of the opening past the brim, seen from the side)
const HEAD_C := Vector3(0.0, 1.72, 0.04)       ## the head's centre in the model at rest (the hood's lining faces it)


## The void face (CharacterRig._build_face) rides the head socket, which follows this model's Head bone: its +Z is his front (the
## procedural head's was -Z), so it sat 9 cm behind the bone, in the back of the hood, and the model's own head and face showed in
## the cowl (Luke, 1 Dec: "there should be black mist covering the wanderer's face"). Turned round, set to fill the cowl's opening,
## the head under the hood not drawn (its meshes stay: the cloth's capsules fit them). The hood sits on his head in the mesh
## itself since 9 Dec (Luke: "why is the hood so much higher than the face"): the Head bone was posed at 0.85 to draw the cowl
## smaller, which shrank it toward his neck and still left its crown 14 cm over his own.
static func void_face(wc: Variant) -> void:
	var face := wc.rig._head.get_node_or_null(^"Face") as MeshInstance3D if wc.rig._head != null else null
	if face == null:
		return
	face.transform = Transform3D(Basis(Vector3.UP, PI).scaled(FACE_K), FACE_AT)
	var fm := face.mesh as SphereMesh
	if fm != null:
		fm.height = 0.3                              # (0.17 cut the void's top and bottom off before its fade: void_face.gdshader's 0.14)
	for mi: MeshInstance3D in (wc.model as Node).find_children("G_*", "MeshInstance3D", true, false):
		var part := String(mi.name).get_slice("_LOD", 0)
		# (G_Tail, 2 Dec: the hood's tail, a flat strip down the middle of its back, read as a faceted fold: the back is smooth cloth)
		if part in ["G_BodyHead", "G_Hair", "G_Eyes", "G_Irises", "G_Glints", "G_Tail"]:
			mi.visible = false
		elif String(mi.name) == "G_Hood":
			# (its lining is out of the mesh since 2 Dec, tools/blender/aaa/wanderer_hoodfix.py back(): nothing is marked black any more;
			# the plane closes the opening, the hood is its outer wall and its two trim bands)
			_face_plane(mi)
	# (the crown is whole in the mesh since 2 Dec: tools/blender/aaa/wanderer_hoodfix.py sewed the outer wall's seam and the hole at
	# its pole, so the black lid that hid them from below is gone)


## A black face across the cowl's opening (2 Dec, Luke: "why can I see the inner sides of the robe head", "and bottom of the
## opening"): a fan from the brim band's inner edge, 12 mm behind it and 4 mm under the band, skinned with the band's own weights
## (it moves and shrinks with the hood); the sphere void stays behind it for depth. Seen from the side or back the hood hides it.
static func _face_plane(mi: MeshInstance3D) -> void:
	var src := mi.mesh as ArrayMesh
	if src == null:
		return
	var arr := src.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var bpv := bones.size() / maxi(v.size(), 1)
	var c := Vector2(0.0, 1.68)                  # (the opening's middle: it spans 1.54 to 1.82 m on the fitted hood)
	const SECT := 48
	var pick := PackedInt32Array()
	pick.resize(SECT)
	pick.fill(-1)
	for i in v.size():
		# the opening's edge: forward of the head, the vertex nearest the opening's middle (2 Dec: any of them: the lining is out of
		# the mesh; asked to face forward, the band's vertices at the opening's sides, which face sideways, were passed over and the
		# rim there took the top's radius: black crescents outside the band)
		if v[i].z < 0.09 or v[i].y < 1.5:
			continue
		var d := Vector2(v[i].x, v[i].y) - c
		var s := int(fposmod(d.angle(), TAU) / TAU * SECT) % SECT
		if pick[s] < 0 or d.length() < (Vector2(v[pick[s]].x, v[pick[s]].y) - c).length():
			pick[s] = i
	# (9 Dec) where the band has no vertex in a sector the nearest one is the wall's, further out: the black stood past the band
	# there as a wedge. A sector 15% outside the nearer of its neighbours is left to them, as an empty one is
	var r0 := PackedFloat32Array()
	r0.resize(SECT)
	for s in SECT:
		r0[s] = (Vector2(v[pick[s]].x, v[pick[s]].y) - c).length() if pick[s] >= 0 else INF
	for s in SECT:
		var near := INF
		for step: int in [-1, 1]:
			for k in range(1, SECT):
				var o := r0[posmod(s + step * k, SECT)]
				if o < INF:
					near = minf(near, o)
					break
		if r0[s] > near * 1.15:
			pick[s] = -1
	var zf := PackedFloat32Array()            # (how far forward the band's inner edge stands, per sector)
	zf.resize(SECT)
	# the rim: a point in every sector (2 Dec: with the lining's edge out of the mesh the band's own vertices are 5-8 cm apart; a
	# sector with none was skipped, the fan cut straight across and the cowl stood open beside the black): each takes the
	# opening's edge from its own vertex or between its neighbours', the way round is evened, and the rim lies 12 mm behind it
	var rad := PackedFloat32Array()
	var from := PackedInt32Array()
	rad.resize(SECT)
	from.resize(SECT)
	var have := 0
	for s in SECT:
		have += int(pick[s] >= 0)
	if have < 8:
		return
	for s in SECT:                               # (a sector with no vertex: between its neighbours that have one)
		var a := 0
		while pick[(s - a + SECT) % SECT] < 0:
			a += 1
		var b := 0
		while pick[(s + b) % SECT] < 0:
			b += 1
		var qa := pick[(s - a + SECT) % SECT]
		var qb := pick[(s + b) % SECT]
		var t := float(a) / float(maxi(a + b, 1))
		rad[s] = lerpf((Vector2(v[qa].x, v[qa].y) - c).length(), (Vector2(v[qb].x, v[qb].y) - c).length(), t)
		zf[s] = lerpf(v[qa].z, v[qb].z, t)
		from[s] = qa if a <= b else qb
	var pv := PackedVector3Array()
	var pb := PackedInt32Array()
	var pw := PackedFloat32Array()
	var top := -1                                # (the rim's highest vertex: the centre takes its weights, mostly the Head's)
	for s in SECT:
		var i := from[s]
		var r := (rad[(s + SECT - 1) % SECT] + 2.0 * rad[s] + rad[(s + 1) % SECT]) * 0.25 + 0.004
		var z := (zf[(s + SECT - 1) % SECT] + 2.0 * zf[s] + zf[(s + 1) % SECT]) * 0.25
		var ang := (s + 0.5) / SECT * TAU
		pv.append(Vector3(c.x + cos(ang) * r, c.y + sin(ang) * r, z - 0.012))
		for k in bpv:
			pb.append(bones[i * bpv + k])
			pw.append(wts[i * bpv + k])
		if top < 0 or v[i].y > v[top].y:
			top = i
	var rim := pv.size()
	if rim < 8:
		return
	var ctr := Vector3.ZERO
	for p in pv:
		ctr += p
	ctr /= rim
	ctr.z -= 0.03
	pv.append(ctr)
	for k in bpv:
		pb.append(bones[top * bpv + k])
		pw.append(wts[top * bpv + k])
	var nrm := PackedVector3Array()
	nrm.resize(pv.size())
	nrm.fill(Vector3.BACK)
	var ix := PackedInt32Array()
	for k in rim:
		ix.append_array([rim, k, (k + 1) % rim])
	var fa := []
	fa.resize(Mesh.ARRAY_MAX)
	fa[Mesh.ARRAY_VERTEX] = pv
	fa[Mesh.ARRAY_NORMAL] = nrm
	fa[Mesh.ARRAY_BONES] = pb
	fa[Mesh.ARRAY_WEIGHTS] = pw
	fa[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if bpv == 8 else 0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.BLACK
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, mat)
	var face := MeshInstance3D.new()
	face.name = "G_HoodFace"
	face.mesh = am
	face.skin = mi.skin
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.get_parent().add_child(face)
	face.transform = mi.transform
	face.skeleton = mi.skeleton
