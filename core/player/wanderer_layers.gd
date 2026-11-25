extends RefCounted
## The wanderer's procedural layers over the mixed clips, moved out of core/player/wanderer_clips.gd (its length): the lean,
## a hit's kick, the twist toward the aim, the look-at and the landing's weight (procedural); the life layers and the cloth's
## and the weather's feel of the body (life); the feet's ground probes, IK and foot locks (ik_tick). Static; `wc` is the
## WandererClips, all on its mixer and state, exactly as before the move.
## Load by path (no class_name): const Layers := preload("res://core/player/wanderer_layers.gd")

const Smooth := preload("res://core/enemy/pose_smooth.gd")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")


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
		var kq := rq(Vector3.RIGHT, wc._kick.x * 0.05) * rq(Vector3.BACK, -wc._kick.y * 0.05)
		wc.mx.rotate_global(wc._b_chest, kq)
		wc.mx.rotate_global(wc._b_head, kq)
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
	if tp == Vector3.INF:
		tp = wc.rig.idle_ctx.get("look", Vector3.INF)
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
	if wc._b_hips >= 0 and absf(wc._dip) > 0.0005:
		var hp: Vector3 = wc.mx.pos[wc._b_hips]
		hp.y += wc._dip * 0.2
		wc.mx.pos[wc._b_hips] = hp


## The life layers (core/player/wanderer_motion.gd) over everything mixed so far, and the cloth's feel of the body's motion
## and the weather's wind.
static func life(wc: Variant, vel: Vector3, lv: Vector3, acc: Vector3, speed: float, on_floor: bool, dt: float) -> void:
	var moving := 0.0
	for i in wc._gn:
		moving += wc._gw[i]
	moving *= wc._dw[0]                                      # the gait layers are a forward walk's (the strafes and backing keep theirs)
	var taken := maxf(maxf(wc._c_w, wc._c2_w), maxf(wc._h_w, maxf(wc._guard_w, maxf(wc._wind_w, wc._charge_w))))
	taken = maxf(taken, float(wc.rig.ride))
	for k in 5:
		taken = maxf(taken, wc._ov[k])
	if wc._state == wc.S_AIR or wc._state == wc.S_MOVE or wc._dead:
		taken = 1.0
	var calm := 1.0 - clampf(taken, 0.0, 1.0)              # (an idle act leaves him his legs)
	taken = maxf(taken, wc._act_w * 0.85)
	var busy: bool = wc.rig.look_at_point != Vector3.INF or wc.rig.idle_ctx.get("look", Vector3.INF) != Vector3.INF
	var hand: Vector3 = wc._bone_xf(wc._b_hand_r).origin if wc._b_hand_r >= 0 else Vector3.ZERO
	wc.motion.air_t = wc._air_t if wc._state == wc.S_AIR else -1.0
	wc.motion.air_vy = vel.y
	wc.motion.air_arms = 1.0 - clampf(maxf(maxf(wc._c_w, wc._c2_w), wc._h_w), 0.0, 1.0)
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
	wc.ik.plane_y = origin.y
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
		wc._balls[0] = wc._bone_xf(wc._b_toes[0]).origin
		wc._balls[1] = wc._bone_xf(wc._b_toes[1]).origin
		for j in 2:
			wc._ankles[j] = wc._bone_xf(wc._b_foot[j]).origin
			wc._hipj[j] = wc._bone_xf(wc._b_thigh[j]).origin
		wc._locks.update(wc._balls, wc.rig.global_transform, wc.skel.global_basis, wc._hips_k, on and not wc._dead, dt, wc._ankles, wc._hipj)
		wc.ik.set_lock(wc._locks.sk)
		wc.ik.set_hold(wc._b_toes, wc._locks.at, wc._locks.on)        # held balls put exactly on their points in every drawn frame
