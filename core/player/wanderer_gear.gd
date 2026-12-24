extends RefCounted
## The wanderer's gear on authored clips (WandererClips): the staff orb's life, the lantern's flame and the cast burst's
## clock, the procedural pose's gear lines without the pose. Static; `r` is the CharacterRig.
## No class_name (project rule): const WandererGear := preload("res://core/player/wanderer_gear.gd")


const RobeRide := preload("res://core/anim/robe_ride.gd")
const RIDE_CLIPS: Array[StringName] = [&"ride_idle", &"ride_walk", &"ride_trot", &"ride_canter", &"ride_gallop"]
## Each seat clip's phase against the horse's stride (cycles; W92, 2 Dec: the horse's footfalls moved). The trot clip sits at 0.75
## of its cycle and rises at 0.25; the trot's bounce is lowest at each diagonal's midstance, 0.115 and 0.615 of the stride: he
## sits the second and rises on the first. The gallop's fore beats came 0.10 of a stride earlier: its clip with them.
const RIDE_PHASE: Array[float] = [0.0, 0.0, 0.135, 0.0, 0.10]


## The seat: the ride loops by the horse's gait (rig.ride_gait 0 idle .. 4 gallop) at the horse's own phase, the climb into
## it by `mount` (the same clip run backwards to get down). `mx` is the wanderer's ClipMixer, `t` its clock.
static func seat(mx: Variant, clips: Dictionary, r: Variant, t: float, w: float) -> void:
	# w: the seat's weight (the runtime eases it from r.ride)
	if w < 0.005:
		return
	var m: float = r.mount
	var mc: Animation = clips.get(&"mount_l") as Animation
	if m >= 0.0 and m < 1.0 and mc != null:
		mx.over(mc, m * mc.length, 1.0)
		return
	var g: float = clampf(r.ride_gait, 0.0, 4.0)
	var lo := int(minf(floorf(g), 3.0))
	var f := g - float(lo)
	var ca: Animation = clips.get(RIDE_CLIPS[lo]) as Animation
	var cb: Animation = clips.get(RIDE_CLIPS[lo + 1]) as Animation
	var ph: float = r.ride_phase
	if ca != null:
		mx.over(ca, t if lo == 0 else fposmod(ph + RIDE_PHASE[lo], 1.0) * ca.length, w)
	if cb != null:
		mx.over(cb, fposmod(ph + RIDE_PHASE[lo + 1], 1.0) * cb.length, w * f)


## The seat's last word in the tick (2 Dec): his pelvis in the saddle, his feet in the horse's own stirrups, his knees clear of
## its saddle. The seat's clips put his feet where a palfrey's stirrups were once: the boots stood 12 cm over the treads and 8 cm
## inside the horse's side, the knees in the saddle's flaps, and the gaits lifted his Hips off the saddle on his own rig. Run
## last, on the mixed pose: the Hips kept at the seat's own place (W99), then each leg solved (thigh, shin) so the ball of the
## boot's sole stands on its stirrup's tread, the boot outside the horse, the knee forward and out; the foot level, toes a
## little out. The tread is the breed's (core/anim/robe_ride.gd: from the barrel Horse hands the rig, `saddle`), in the rider's
## own frame: he is bound to the saddle, so nothing chases anything. `w`: the seat's weight.
const BOOT_OUT := 0.068                  ## the boot's middle outside the stirrup's iron (the rig's metres): the iron lies flat on the
                                         ## horse's side, half a boot and a finger out clears it
const BALL := Vector3(0.110, -0.050, 0.085)   ## the ball of the left boot's sole in the model at rest (G_BootL; the foot's bone
                                         ## stands 9 cm outside the boot and 12 cm over its sole)
const KNEE_POLE := Vector3(0.75, 0.2, 1.0)    ## where the knee points from the hip-to-ankle line: out, up, forward (his left's)
const TOE_OUT := 0.2                     ## rad


static var _seat_at := {}                ## the seat's clip (ride_idle) -> its Hips' place at its first frame (the mixer's metres)


static func stirrups(wc: Variant, w: float) -> void:
	var r: Variant = wc.rig
	var sad: Vector3 = r.saddle
	var m: float = r.mount
	if m >= 0.0 and m < 1.0 and w >= 0.005 and bool(r.mount_mirror):
		_mirror_climb(wc.mx, wc.skel)
	if m >= 0.0 and m < 1.0:
		w *= smoothstep(0.86, 1.0, m)      # (the climb's own clip poses the body; the last of it hands over)
	if w < 0.005:
		return
	var mx: Variant = wc.mx
	# the pelvis stays in the saddle (W99, 2 Dec: horse and rider are one body, he is bound to the saddle's bone): the gaits'
	# clips lifted his Hips off it on his own rig (a trot's posting 5-6 cm, the gallop 8) and a landing's dip sank them; the
	# Hips keep the seat's own place whatever was mixed, their turns (the lean, the roll of the walk) stay
	var idle: Animation = wc.clips.get(RIDE_CLIPS[0]) as Animation
	if idle != null and wc._b_hips >= 0:
		if not _seat_at.has(idle):
			_seat_at[idle] = Vector3.INF
			for t in idle.get_track_count():
				if idle.track_get_type(t) == Animation.TYPE_POSITION_3D and String(idle.track_get_path(t)).ends_with(":Hips"):
					_seat_at[idle] = idle.position_track_interpolate(t, 0.0) * float(mx.motion_scale)
		var at: Vector3 = _seat_at[idle]
		if at != Vector3.INF:
			mx.pos[wc._b_hips] = (mx.pos[wc._b_hips] as Vector3).lerp(at, w)
	if sad.x <= 0.0 or wc._b_thigh[0] < 0 or wc._b_foot[0] < 0:
		return
	var sk: Skeleton3D = wc.skel
	var k: float = maxf((r as Node3D).scale.y, 0.01)
	var tr := RobeRide.tread(sad, k)                    # (his skeleton's space: his left is +x, his front +z)
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0                # (-1 his left)
		var hip: int = wc._b_thigh[i]
		var foot: int = wc._b_foot[i]
		var shin: int = mx.parent[foot]
		if shin < 0 or mx.parent[shin] != hip:
			continue
		var fr := sk.get_bone_global_rest(foot)
		var ball := Vector3(BALL.x * -sd, BALL.y, BALL.z) - fr.origin         # (skeleton space: his left is +x)
		var turn := Basis(Vector3.UP, TOE_OUT * -sd)
		var tread := Vector3(-sd * (tr.x + BOOT_OUT), tr.y, tr.z)
		var ankle := tread - turn * ball
		var hx := _pose_xf(mx, hip)
		var l1 := sk.get_bone_global_rest(shin).origin.distance_to(sk.get_bone_global_rest(hip).origin)
		var l2 := fr.origin.distance_to(sk.get_bone_global_rest(shin).origin)
		var ax := ankle - hx.origin
		var d := clampf(ax.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
		ax = ax.normalized()
		var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var pole := Vector3(KNEE_POLE.x * -sd, KNEE_POLE.y, KNEE_POLE.z)
		pole = (pole - ax * pole.dot(ax)).normalized()
		var knee := hx.origin + ax * a + pole * sqrt(maxf(l1 * l1 - a * a, 0.0))
		var q0: Quaternion = mx.rot[hip]
		var q1: Quaternion = mx.rot[shin]
		var q2: Quaternion = mx.rot[foot]
		mx.rotate_global(hip, Quaternion((_pose_xf(mx, shin).origin - hx.origin).normalized(), (knee - hx.origin).normalized()))
		var kx := _pose_xf(mx, shin)
		mx.rotate_global(shin, Quaternion((_pose_xf(mx, foot).origin - kx.origin).normalized(), (hx.origin + ax * d - kx.origin).normalized()))
		mx.rotate_global(foot, (turn * fr.basis).get_rotation_quaternion() * (mx.global_rot(foot) as Quaternion).inverse())
		if w < 0.995:
			mx.rot[hip] = q0.slerp(mx.rot[hip], w)
			mx.rot[shin] = q1.slerp(mx.rot[shin], w)
			mx.rot[foot] = q2.slerp(mx.rot[foot], w)


## The climb from the horse's off side: the one climb clip, mirrored in the trunk and legs (the arms and what they carry
## stay as keyed). Each bone takes its partner's turn from rest, mirrored across the body's middle plane.
const MIRRORED: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg",
	"RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes"]      # (parents first)


static func _mirror_climb(mx: Variant, sk: Skeleton3D) -> void:
	var to := {}                                       # bone -> the global turn it is to have
	for nm: String in MIRRORED:
		var i: int = mx.bone(nm)
		var j: int = mx.bone(nm.replace("Left", "Right") if nm.begins_with("Left") else nm.replace("Right", "Left"))
		if i < 0 or j < 0:
			continue
		var d := _pose_xf(mx, j).basis.get_rotation_quaternion() * sk.get_bone_global_rest(j).basis.get_rotation_quaternion().inverse()
		to[i] = Quaternion(d.x, -d.y, -d.z, d.w) * sk.get_bone_global_rest(i).basis.get_rotation_quaternion()
	var hips: int = mx.bone("Hips")
	if hips >= 0:
		var at := _pose_xf(mx, hips).origin
		mx.pos[hips] = _pose_xf(mx, mx.parent[hips]).affine_inverse() * Vector3(-at.x, at.y, at.z)
	for i: int in to:
		mx.rot[i] = _pose_xf(mx, mx.parent[i]).basis.get_rotation_quaternion().inverse() * (to[i] as Quaternion)


## A bone's place in the skeleton's space as the mixer has it this tick.
static func _pose_xf(mx: Variant, i: int) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while i >= 0:
		xf = Transform3D(Basis(mx.rot[i] as Quaternion), mx.pos[i]) * xf
		i = mx.parent[i]
	return xf


const BAG_OUT := 0.025                   ## m: in the saddle the bag rides this far out, on the cloth over his thigh's root


## The bag at his hip hangs from its strap: in the saddle it stays plumb when his pelvis tips, and lies on the cloth over his
## thigh (2 Dec: it is fixed to the Hips' socket; the gallop's crouch turns them 0.31 rad forward and the bag's top corner went
## 5 cm into the cloth over his thigh, which runs out to the knee there: it read as a patch torn out of the robe; turned to
## lie along that cloth its back end sank instead). On foot it is the pelvis' as before.
static func _bag(r: Variant) -> void:
	var bag := r._equipped.get("satchel") as Node3D
	var wc: Variant = r.wclips
	if bag == null or wc == null or wc._b_hips < 0 or not (bag.get_parent() is Node3D):
		return
	var w: float = wc._ov[5]
	if w <= 0.0 and not bag.has_meta(&"hung"):
		return
	if not bag.has_meta(&"hung"):
		bag.set_meta(&"hung", Transform3D(Basis(bag.quaternion), bag.position))
	var x0: Transform3D = bag.get_meta(&"hung")
	var q0 := x0.basis.get_rotation_quaternion()
	var tipped := ((r as Node3D).global_basis.inverse() * (bag.get_parent() as Node3D).global_basis).get_rotation_quaternion()
	var plumb: Quaternion = ((wc._skel_in_rig as Transform3D).basis * (wc.skel as Skeleton3D).get_bone_global_rest(wc._b_hips).basis).get_rotation_quaternion()
	bag.quaternion = q0.slerp(tipped.inverse() * plumb * q0, w)
	bag.position = x0.origin + Vector3(BAG_OUT * signf(x0.origin.x) * w, 0.0, 0.0)
	if w <= 0.0:
		bag.remove_meta(&"hung")


static func tick(r: Variant, speed: float, delta: float) -> void:
	_bag(r)
	if r._staff and r._orb and r._orb_light:
		# the gear's own orb node rides the orb that is drawn (the model's): its star, motes and light, and the swing's trail read from it,
		# stood 0.22 m over the staff's head
		r._orb.global_position = r.global_transform * (r.wclips._bone_xf(r.wclips._prop_orb) as Transform3D).origin
		r._orb.rotation.y += delta * 1.5
		if r._tip_hist.size() >= r.TIP_HIST:
			r._tip_hist.remove_at(0)
		r._tip_hist.append(r._orb.global_position)
		r._orb_light.light_energy = 1.3 + sin(r._t * 3.1) * 0.15 + (r._gesture + r._cast_glow) * 3.5 + r.charge * (4.0 + sin(r._t * 31.0) * 0.6) \
				+ r.heat * r.heat * 1.4 * (1.0 + sin(r._t * 19.0) * 0.3)      # the staff running hot (WAN-7, 30 Nov)
		r._orb.scale = Vector3.ONE * (1.0 + r.charge * 0.7)
		var flare := snappedf(clampf(r._gesture + r._cast_glow + r.charge * 0.6, 0.0, 1.0), 0.02)
		if r._flare != null and flare != r._flare_sent:
			r._flare_sent = flare
			r._flare.set_instance_shader_parameter("flare_boost", flare)
		if r._trail:
			var run := clampf((speed - r.walk_speed * 0.85) / maxf(r.sprint_speed - r.walk_speed, 0.2), 0.0, 1.0)
			r._trail.amount_ratio = lerpf(1.0, 0.16, run)
			r._trail.lifetime = lerpf(1.15, 0.38, run)
	if r._lantern_light:
		# x the worn glass's brightness (meta "gear_energy", 1 with none: WAN-15, 30 Nov; GearRuntime set the energy itself and
		# this line wrote over it every tick, so only the glass's tint survived)
		r._lantern_light.light_energy = (1.15 + sin(r._t * 13.0) * 0.05 + sin(r._t * 7.3) * 0.035) * (1.0 + 0.4 * float(r.idle_ctx.get("dark", 0.0))) \
				* float(r._lantern_light.get_meta(&"gear_energy", 1.0))
	if r._burst_t >= 0.0:
		r._burst_t += delta
		if r._burst_t > 1.1 and r._burst and r._burst_on:
			r._burst_on = false
			RenderRead.particles_shown(r._burst, false)
			r._burst_t = -1.0
