extends RefCounted
## A horse on authored clips: the keyframed gait library (art/models/horse_clips.glb, made on the horse skeleton by
## tools/blender/horse_anim.py) sampled at the STRIDE PHASE horse.gd already keeps (the hoofbeats, the rider's seat and the
## cycle are one clock, so a hoof is down when its sound plays and the ground slides back at the speed the horse runs), blended
## by speed over walk, trot, canter and gallop, with starts and halts, turns, the leap, idle acts, hoof IK on the ground and
## springs on the tail, mane and lantern. HorseRig forwards pose(), freq() and footfalls() here when available(); with no
## library it never makes one and the procedural gaits are what they were.
##
## Clip contract (names; every one optional but the four cycles):
##   idle, idle_shift, idle_stamp, idle_look, idle_snort, idle_shake      loop; one-shot acts a standing horse picks from
##   graze                          loop: head down to the grass, chewing (weighted by the head's graze 0..0.7)
##   walk, trot, canter, gallop     loops, cycle phase 0 = LEFT HIND plants (all four share it, so they blend by one phase)
##   start_walk, halt_walk, halt_trot, halt_canter, halt_gallop           one-shots out of and into standing
##   turn_l, turn_r                 loops: in place, stepping round (a cycle covers `degrees`)
##   leap_gather, leap_rise, leap_air, leap_fall, leap_land               poses weighted by the leap's state
##   rear, shake                    one-shots (act())
## Library rows (core/world/mount/horse_clip_data.gd, written by the Blender script; HClips.TABLE holds stand-ins until it
## lands): `stride` metres per cycle at size 1, `plant` the cycle fraction at which each leg [fl, fr, hl, hr] plants.
## Position tracks other than the root's are dropped (breeds differ in build) and the root's travel scales by the breed's size.
## No class_name (project rule): const HorseClips := preload("res://core/world/mount/horse_clips.gd")

const Mixer := preload("res://core/anim/clip_mixer.gd")
const LegIK := preload("res://core/anim/leg_ik.gd")
const Smooth := preload("res://core/enemy/pose_smooth.gd")

const LIB := "res://art/models/horse_clips.glb"
const LEGS := ["fl", "fr", "hl", "hr"]
const GAITS: Array[StringName] = [&"walk", &"trot", &"canter", &"gallop"]
## Stand-ins until the measured table lands: stride (m per cycle, size 1) and the cycle fraction each leg plants at.
const TABLE := {
	&"walk": {"stride": 1.3, "plant": [0.25, 0.75, 0.0, 0.5]},
	&"trot": {"stride": 2.9, "plant": [0.5, 0.0, 0.0, 0.5]},
	&"canter": {"stride": 3.3, "plant": [0.55, 0.28, 0.25, 0.0]},
	&"gallop": {"stride": 3.8, "plant": [0.48, 0.36, 0.0, 0.88]},
}
const GRAZE_K: Array[float] = [0.5, 0.62, 0.45]
const ACTS: Array[StringName] = [&"idle_shift", &"idle_stamp", &"idle_look", &"idle_snort", &"idle_shake"]

static var _lib := {}                      ## name -> Animation (the library, shared by every horse)
static var _root_rest := Vector3.ZERO      ## the library skeleton's root rest position
static var _ok := -1

var rig: Variant                           ## the HorseRig
var active := false
var mx: Mixer
var ik: LegIK
var _clips := {}
var _sk: Skeleton3D
var _off := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]   ## per gait: the plant offsets in HorseRig.footfalls' form
var _stride := PackedFloat32Array([1.3, 2.9, 3.3, 3.8])
var _gw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])      ## idle, walk, trot, canter, gallop
var _b_root := -1
var _b_hips := -1
var _b_barrel := -1
var _b_chest := -1
var _b_neck := PackedInt32Array([-1, -1, -1])
var _b_head := -1
var _b_ear := PackedInt32Array([-1, -1])
var _b_fet := PackedInt32Array([-1, -1, -1, -1])
var _rest_barrel := Vector3.ZERO
var _rest_barrel_q := Quaternion.IDENTITY
var _rest_hips_q := Quaternion.IDENTITY
var _t := 0.0
var _idle_t := 0.0
var _bank := 0.0
var _turn_s := 0.0
var _acc_s := 0.0
var _flick := 0.0
var _flick_t := 3.0
var _turn_ph := 0.0
var _air_w := 0.0
var _hi := 0.0                              ## recent top speed, decaying: what a halt has to shed
var _speed_prev := 0.0
var _os: Animation
var _os_t := 0.0
var _act: Animation
var _act_t := 0.0
var _act_w := 0.0
var _act_next := 6.0
var _still := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _ik_dy := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _ik_n := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
var _ik_hdy := 0.0
var _fet_h := 0.15


static func available() -> bool:
	if _ok < 0:
		_ok = 1 if ResourceLoader.exists(LIB) else 0
	return _ok == 1


func setup(r: Variant) -> bool:
	rig = r
	_sk = rig.skel
	if _sk == null or not _load():
		return false
	for nm in _lib:
		_clips[nm] = _lib[nm]
	for g in GAITS.size():
		var t: Dictionary = TABLE[GAITS[g]]
		_stride[g] = float(t.stride)
		var plant: Array = t.plant
		for i in 4:
			_off[g][i] = fposmod(-float(plant[i]), 1.0)
	mx = Mixer.new()
	mx.setup(_sk)
	_b_root = mx.bone("root")
	_b_hips = mx.bone("hips")
	_b_barrel = mx.bone("barrel")
	_b_chest = mx.bone("chest")
	_b_neck = PackedInt32Array([mx.bone("neck1"), mx.bone("neck2"), mx.bone("neck3")])
	_b_head = mx.bone("head")
	_b_ear = PackedInt32Array([mx.bone("ear_r"), mx.bone("ear_l")])
	for i in 4:
		_b_fet[i] = mx.bone(LEGS[i] + "_fet")
	if _b_barrel >= 0:
		var gb := _sk.get_bone_global_rest(_b_barrel)
		_rest_barrel = gb.origin
		_rest_barrel_q = gb.basis.orthonormalized().get_rotation_quaternion()
	if _b_hips >= 0:
		_rest_hips_q = _sk.get_bone_global_rest(_b_hips).basis.orthonormalized().get_rotation_quaternion()
	if _b_fet[0] >= 0:
		_fet_h = _sk.get_bone_global_rest(_b_fet[0]).origin.y
	_ik_setup()
	_springs()
	_ray.collision_mask = Layers.WORLD
	active = true
	return true


## The library, once for every horse: clips by name, the position tracks but the root's dropped.
func _load() -> bool:
	if not _lib.is_empty():
		return true
	var ps := load(LIB) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate()
	var found := inst.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		inst.free()
		return false
	var ap := found[0] as AnimationPlayer
	var lsk := inst.find_children("*", "Skeleton3D", true, false)
	if not lsk.is_empty():
		var rb := (lsk[0] as Skeleton3D).find_bone("root")
		if rb >= 0:
			_root_rest = (lsk[0] as Skeleton3D).get_bone_rest(rb).origin
	for nm in ap.get_animation_list():
		var a := ap.get_animation(nm)
		for i in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_type(i) == Animation.TYPE_POSITION_3D and not String(a.track_get_path(i)).ends_with(":root"):
				a.remove_track(i)
		var plain := StringName(String(nm).get_slice("/", String(nm).get_slice_count("/") - 1))
		a.loop_mode = Animation.LOOP_LINEAR if (plain in GAITS or plain in [&"idle", &"graze", &"turn_l", &"turn_r", &"leap_air"]) else Animation.LOOP_NONE
		_lib[plain] = a
	inst.free()
	return _lib.has(&"walk") and _lib.has(&"gallop")


func _ik_setup() -> void:
	var m := LegIK.new()
	m.name = "HoofIK"
	m.hips = _b_root
	m.interp = false                                  # posed on the frame it is drawn (or the tick, riderless): no blend
	var ok := true
	for l: String in LEGS:
		ok = m.add_chain(_sk, l + "_up", l + "_low", l + "_fet") and ok
	if not ok:
		m.free()
		return
	m.fade_lo = _fet_h + 0.04
	m.fade_hi = _fet_h + 0.2
	_sk.add_child(m)
	ik = m


## Tail, mane and the lantern hang on springs (the clips leave them at rest); heavier breeds swing later and softer.
func _springs() -> void:
	var sb := SpringBoneSimulator3D.new()
	sb.name = "Secondary"
	_sk.add_child(sb)
	var rows: Array = []
	for fam: Array in [["tail0", "tail3", 0.5], ["mane1", "mane3", 0.45], ["lantern", "lantern", 0.2]]:
		if _sk.find_bone(fam[0]) >= 0 and _sk.find_bone(fam[1]) >= 0:
			rows.append(fam)
	if rows.is_empty():
		sb.queue_free()
		return
	var heft: float = rig.heft
	sb.setting_count = rows.size()
	for k in rows.size():
		var row: Array = rows[k]
		sb.set_root_bone_name(k, row[0])
		sb.set_end_bone_name(k, row[1])
		sb.set_extend_end_bone(k, true)
		sb.set_end_bone_direction(k, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
		sb.set_end_bone_length(k, maxf(_sk.get_bone_rest(_sk.find_bone(row[1])).origin.length(), 0.05))
		sb.set_radius(k, 0.03)
		sb.set_stiffness(k, float(row[2]) / sqrt(heft))
		sb.set_drag(k, 0.35)
		sb.set_gravity(k, 3.0)
		sb.set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_BONE)
		sb.set_center_bone_name(k, "hips" if _b_hips >= 0 else "root")


# --- what horse.gd asks ---------------------------------------------------------------------------------------------

## Weights over idle, walk, trot, canter, gallop for a ground speed: a function of speed alone, so the cycle's phase rate
## (freq) and the pose agree.
func weights(speed: float, out: PackedFloat32Array) -> void:
	out.fill(0.0)
	var walk: float = rig.walk_s
	var trot: float = rig.trot_s
	var gal: float = rig.gallop_s
	var can := lerpf(trot, gal, 0.5)
	if speed < 1.0:
		var u := smoothstep(0.1, 1.0, speed)
		out[0] = 1.0 - u
		out[1] = u
	elif speed <= walk:
		out[1] = 1.0
	elif speed <= trot:
		var u2 := smoothstep(walk, walk + (trot - walk) * 0.55, speed)
		out[1] = 1.0 - u2
		out[2] = u2
	elif speed <= can:
		var u3 := smoothstep(trot, trot + (can - trot) * 0.6, speed)
		out[2] = 1.0 - u3
		out[3] = u3
	elif speed <= gal:
		var u4 := smoothstep(can, can + (gal - can) * 0.7, speed)
		out[3] = 1.0 - u4
		out[4] = u4
	else:
		out[4] = 1.0


## Strides per second at `speed`.
func freq(speed: float) -> float:
	weights(speed, _gw)
	var s := 0.0
	var tot := 0.0
	for g in 4:
		s += _gw[g + 1] * _stride[g]
		tot += _gw[g + 1]
	if tot < 0.01:
		return 0.0
	return speed / maxf(s / tot * float(rig.size), 0.5)


## 0 standing .. 4 gallop as a number the rider's seat clips blend by.
func gait_index(speed: float) -> float:
	weights(speed, _gw)
	return _gw[1] + 2.0 * _gw[2] + 3.0 * _gw[3] + 4.0 * _gw[4]


func footfalls(ph0: float, ph1: float, speed: float) -> Array[int]:
	var out: Array[int] = []
	if speed < 0.6 or ph1 <= ph0:
		return out
	weights(speed, _gw)
	var best := 1
	for g in range(1, 5):
		if _gw[g] > _gw[best]:
			best = g
	var off: Array = _off[best - 1]
	for i in 4:
		var o: float = off[i]
		if floorf(ph1 / TAU + o) > floorf(ph0 / TAU + o):
			out.append(i)
	return out


# --- the pose --------------------------------------------------------------------------------------------------------------

func pose(ph: float, speed: float, graze: float, dt: float, accel: Vector2) -> void:
	var sdt := maxf(dt, 0.001)
	_t += dt
	weights(speed, _gw)
	var cyc := fposmod(ph / TAU, 1.0)
	mx.begin()
	_hi = maxf(speed, _hi * exp(-1.2 * sdt))
	var halting := _os != null
	if halting:
		_os_t += dt
		if _os_t >= _os.length or speed > 1.5:
			_os = null
			halting = false
			mx.inertialize(0.12)
		else:
			mx.blend(_os, _os_t, 1.0)
	if not halting:
		if _hi > 2.0 and speed < 0.4 and _speed_prev >= 0.4:
			var hn := &"halt_gallop" if _hi > rig.trot_s * 1.4 else (&"halt_canter" if _hi > rig.trot_s else (&"halt_trot" if _hi > rig.walk_s * 1.2 else &"halt_walk"))
			var a: Animation = _clips.get(hn) as Animation
			if a == null:
				a = _clips.get(&"halt_walk") as Animation
			if a != null:
				_os = a
				_os_t = 0.0
				_hi = 0.0
				mx.inertialize(0.08)
				mx.blend(a, 0.0, 1.0)
				halting = true
		elif speed >= 0.4 and _speed_prev < 0.2 and _clips.has(&"start_walk"):
			_os = _clips[&"start_walk"]
			_os_t = 0.0
			mx.inertialize(0.08)
			mx.blend(_os, 0.0, 1.0)
			halting = true
	if not halting:
		_cycles(cyc, speed, sdt)
	_leap(sdt)
	_head_and_body(speed, graze, sdt, accel)
	_acts(speed, graze, sdt)
	if _b_root >= 0:                                       # the root's travel is the library's horse's: scaled to this breed
		var rb := mx.rest_pos[_b_root]
		var rp := mx.pos[_b_root]
		if not rp.is_equal_approx(rb):
			mx.pos[_b_root] = rb + (rp - _root_rest) * float(rig.size)
	mx.commit(sdt)
	mx.apply(1.0)
	_outputs(speed)
	_hooves(sdt)
	_speed_prev = speed


func _cycles(cyc: float, speed: float, dt: float) -> void:
	_idle_t += dt
	if _gw[0] > 0.01:
		mx.blend(_clips.get(&"idle") as Animation, _idle_t, _gw[0])
	for g in 4:
		var w := _gw[g + 1]
		if w > 0.01:
			var a: Animation = _clips.get(GAITS[g]) as Animation
			if a == null:
				a = _clips.get(&"walk") as Animation
			mx.blend(a, cyc * a.length, w)
	# turning in place: the stepping loop by the yaw covered
	var ty: float = rig.turn
	if speed < 0.5 and absf(ty) > 0.25:
		var tl: Animation = _clips.get(&"turn_l" if ty > 0.0 else &"turn_r") as Animation
		if tl != null:
			_turn_ph = fposmod(_turn_ph + absf(ty) * dt * 57.2958 / 90.0, 1.0)
			mx.over(tl, _turn_ph * tl.length, smoothstep(0.25, 0.8, absf(ty)) * (1.0 - smoothstep(0.2, 0.5, speed)))


func _leap(dt: float) -> void:
	_air_w = lerpf(_air_w, float(rig.air), 1.0 - exp(-18.0 * dt))
	var vy: float = rig.vy
	var gather: float = rig.gather
	if gather > 0.01:
		mx.over(_clips.get(&"leap_gather") as Animation, 0.0, gather)
	if _air_w > 0.01:
		var rise := clampf(vy / 7.0, 0.0, 1.0)
		var fall := clampf(-vy / 5.0, 0.0, 1.0)
		var air: Animation = _clips.get(&"leap_air") as Animation
		mx.over(air, _t, _air_w)
		mx.over(_clips.get(&"leap_rise") as Animation, 0.0, _air_w * rise)
		mx.over(_clips.get(&"leap_fall") as Animation, 0.0, _air_w * fall)
	var land: float = rig.land
	if land > 0.01:
		mx.over(_clips.get(&"leap_land") as Animation, 0.0, land)


## The body's lean into turns, the haunches coiled by a start and sat by a halt, the neck and head by the graze.
func _head_and_body(speed: float, graze: float, dt: float, accel: Vector2) -> void:
	_acc_s = lerpf(_acc_s, accel.x, 1.0 - exp(-6.0 * dt))
	_turn_s = lerpf(_turn_s, float(rig.turn), 1.0 - exp(-9.0 * dt))
	var acc := clampf(_acc_s / 6.0, -1.0, 1.0)
	var bank_want := clampf(atan(speed * _turn_s / 9.8) * 0.9, -0.2, 0.2)
	_bank = lerpf(_bank, bank_want, 1.0 - exp(-5.0 * dt))
	# rig axes: x right, y up, -z forward (+ roll leans right, + pitch noses up); the library's horse faces the same way
	mx.rotate_global(_b_barrel, Quaternion(Vector3.FORWARD, _bank * 0.6))
	mx.rotate_global(_b_hips, Quaternion(Vector3.FORWARD, _bank * 0.3) * Quaternion(Vector3.RIGHT, 0.07 * maxf(acc, 0.0) + 0.09 * maxf(-acc, 0.0)))
	var lead := _turn_s * 0.28
	for k in 3:
		mx.rotate_global(_b_neck[k], Quaternion(Vector3.UP, lead * (0.2 + 0.1 * minf(k, 1))))
	if graze > 0.01:
		var gr: Animation = _clips.get(&"graze") as Animation
		if gr != null:
			mx.over(gr, _t, clampf(graze / 0.7, 0.0, 1.0))
		else:
			for k in 3:
				mx.rotate_global(_b_neck[k], Quaternion(Vector3.RIGHT, -graze * GRAZE_K[k]))
	mx.rotate_global(_b_head, Quaternion(Vector3.RIGHT, 0.2 * maxf(-acc, 0.0) - 0.05 * maxf(acc, 0.0)))
	# an ear flicks now and then, laid back with speed
	_flick_t -= dt
	if _flick_t <= 0.0:
		_flick_t = randf_range(2.0, 6.0)
		_flick = 1.0
	_flick = maxf(0.0, _flick - dt * 3.0)
	mx.rotate_global(_b_ear[0], Quaternion(Vector3.RIGHT, sin(_flick * 9.0) * 0.18 * _flick - 0.15 * clampf(speed / float(rig.gallop_s), 0.0, 1.0)))
	mx.rotate_global(_b_ear[1], Quaternion(Vector3.RIGHT, sin(_flick * 7.0) * 0.1 * _flick))


## A standing horse shifts, stamps, looks, snorts and shakes now and then.
func _acts(speed: float, graze: float, dt: float) -> void:
	var still := speed < 0.2 and graze < 0.2 and _os == null
	_still = _still + dt if still else 0.0
	if _act == null:
		if still and _still > _act_next:
			_act = _clips.get(ACTS[randi() % ACTS.size()]) as Animation
			_act_t = 0.0
			_act_next = _still + randf_range(5.0, 12.0)
		return
	_act_t += dt
	var u := _act_t / maxf(_act.length, 0.1)
	_act_w = lerpf(_act_w, 1.0 if (still and u < 0.85) else 0.0, 1.0 - exp(-8.0 * dt))
	if u >= 1.0 or (not still and _act_w < 0.01):
		_act = null
		_act_w = 0.0
		return
	mx.over(_act, _act_t, _act_w)


## A one-shot the rider's world asks for by name (rear, shake): plays once over the body.
func act(kind: StringName) -> void:
	var a: Animation = _clips.get(kind) as Animation
	if a != null:
		_act = a
		_act_t = 0.0
		_act_w = 0.0
		_still = 999.0


## What the rider's seat reads (HorseRig's own outputs): the back's rise, pitch and roll, the gallop's rock.
func _outputs(speed: float) -> void:
	if _b_barrel < 0:
		return
	var gb := _sk.get_bone_global_pose(_b_barrel)
	var dy := gb.origin.y - _rest_barrel.y
	rig.last_dy = dy
	rig.seat_dy = dy
	var e := Basis(gb.basis.orthonormalized().get_rotation_quaternion() * _rest_barrel_q.inverse()).get_euler()
	rig.body_pitch = e.x
	rig.body_roll = -e.z
	if _b_hips >= 0:
		var eh := Basis(_sk.get_bone_global_pose(_b_hips).basis.orthonormalized().get_rotation_quaternion() * _rest_hips_q.inverse()).get_euler()
		rig.rock = clampf(eh.x * 9.0, -1.0, 1.0) * _gw[4]


## Probe the ground under each hoof (four rays a tick, when `rig.ik_on`: ridden or near the camera) for the IK.
func _hooves(dt: float) -> void:
	if ik == null:
		return
	var origin: Vector3 = rig.global_position
	ik.plane_y = origin.y
	var space: PhysicsDirectSpaceState3D = Phys.try_space(rig) if bool(rig.ik_on) else null
	var a := 1.0 - exp(-14.0 * dt)
	var lowest := 0.0
	for i in 4:
		var dy := 0.0
		var n := Vector3.UP
		if space != null and _b_fet[i] >= 0:
			var p: Vector3 = rig.global_transform * _sk.get_bone_global_pose(_b_fet[i]).origin
			_ray.from = Vector3(p.x, origin.y + 0.8, p.z)
			_ray.to = Vector3(p.x, origin.y - 1.0, p.z)
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty() and (hit.normal as Vector3).y >= 0.6:
				dy = clampf((hit.position as Vector3).y - origin.y, -0.5, 0.5)
				n = hit.normal
		_ik_dy[i] = lerpf(_ik_dy[i], dy, a)
		_ik_n[i] = _ik_n[i].lerp(n, a).normalized()
		lowest = _ik_dy[i] if i == 0 else minf(lowest, _ik_dy[i])
	_ik_hdy = lerpf(_ik_hdy, clampf(lowest, -0.4, 0.15), 1.0 - exp(-8.0 * dt))
	ik.set_tick(_ik_hdy, _ik_dy, _ik_n)
