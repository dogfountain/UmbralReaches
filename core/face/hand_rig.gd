extends SkeletonModifier3D
## Detailed hands on the shared skeleton (UmbralHumanoid): the fifteen finger bones of each hand curl and spread to a named pose,
## blended (never switched) by what the hand holds and what the body is doing, with a living fidget on top and small gestures that
## follow a speaker's babble. A SkeletonModifier3D under the Skeleton3D, after the clips every rendered frame. It writes the finger
## bones, the Hand (wrist) and LowerArm bones (only a few hundredths of a radian while gesturing), nothing else. It supersedes the
## finger curl of the model branch's AaaGrip; the prop's own bone (upright / keep_off) stays that script's business.
##
## Poses (face_data.gd HAND_POSES): relaxed, fist, grip_staff, grip_lantern, grip_tool, point, open_speech, open_palm, claw, tense.
##   hold(side, "staff"|"lantern"|"tool"|"weapon"|"none")   a hand closed round a prop, until released
##   pose(side, name)         a forced pose (pointing, an offered palm) until clear_pose; a held prop wins over it
##   set_state(name)          what the body is doing (the clips' state): free hands take attack = fist, hurt = tense ... (STATE_POSE)
##   beat(stress)             FaceRig calls it on every syllable; a stressed one may start a gesture (a wrist beat, a palm turned up, the
##                            fingers opening, a flick), small and varied, one hand mostly, never two in a row alike, 0.7-2.2 s apart
##   gesture(side, kind, amp) one gesture on purpose (a cutscene "emote")
## Finger axes (the spec in docs/world_aaa/faces_hands.md): each finger bone's local +X bends it toward the palm, local +Z spreads it away
## from the middle finger on the LEFT hand (the right hand mirrors: spread_right_sign); the wrist's local +X flexes toward the palm and +Y
## rolls it about the forearm. `hand_sign` flips all flexion for a rig built the other way round.
## Nothing allocates per frame. No class_name (project rule): const HandRig := preload("res://core/face/hand_rig.gd")

const FaceData := preload("res://core/face/face_data.gd")

const LEFT := 0
const RIGHT := 1
const BOTH := 2
const FINGER_BONES := 15
const SLOTS := 17              ## per side: 15 finger bones, the hand (15), the lower arm (16)

var live := true : set = set_live
var hand_sign := 1.0
var spread_right_sign := -1.0
var fidget := 1.0              ## 0 freezes the small life in the fingers
var rng := RandomNumberGenerator.new()

var _sk: Skeleton3D
var _bone := PackedInt32Array()        # SLOTS * 2
var _src: Array[Quaternion] = []
var _out: Array[Quaternion] = []
var _have := PackedByteArray()
var _cur := PackedFloat32Array()       # POSE_N * 2
var _vel := PackedFloat32Array()       # their spring velocities
var _amt := 1.0                        ## eased 0..1: the hands fade back to the clip when the rig leaves the awake set
var _tgt := PackedFloat32Array()
var _held: Array[String] = ["", ""]
var _forced: Array[String] = ["", ""]
var _state := "idle"
var _t := 0.0
var _t_us := 0
var _cool := 0.5
var _last_kind := -1
var _g_t := PackedFloat32Array([-1.0, -1.0])
var _g_len := PackedFloat32Array([1.0, 1.0])
var _g_amp := PackedFloat32Array([0.0, 0.0])
var _g_kind := PackedInt32Array([0, 0])
var _g_sgn := PackedFloat32Array([1.0, 1.0])
var _g_e := PackedFloat32Array([0.0, 0.0])
var _phase := PackedFloat32Array()     # fidget phases per bone


## Fit hands to `sk`. Returns the rig, or null when the skeleton has no finger bones.
static func fit(sk: Skeleton3D, sign := 1.0, seed_v := 0) -> Node:
	if sk.find_bone("LeftIndexProximal") < 0 and sk.find_bone("RightIndexProximal") < 0:
		return null
	var h: Variant = (load("res://core/face/hand_rig.gd") as GDScript).new()
	h.name = "HandRig"
	h.hand_sign = sign
	h.rng.seed = seed_v
	sk.add_child(h)
	h.setup(sk)
	return h


func setup(sk: Skeleton3D) -> void:
	_sk = sk
	_bone.resize(SLOTS * 2)
	_src.resize(SLOTS * 2)
	_out.resize(SLOTS * 2)
	_have.resize(SLOTS * 2)
	_phase.resize(FINGER_BONES * 2)
	var n := 0
	for s in 2:
		var side := "Left" if s == LEFT else "Right"
		for d in 5:
			for seg in 3:
				var nm: String = side + str(FaceData.DIGITS[d]) + _seg_name(d, seg)
				_bone[s * SLOTS + d * 3 + seg] = sk.find_bone(nm)
				_phase[s * FINGER_BONES + d * 3 + seg] = rng.randf() * TAU
				n += 1
		_bone[s * SLOTS + 15] = sk.find_bone(side + "Hand")
		_bone[s * SLOTS + 16] = sk.find_bone(side + "LowerArm")
	for i in SLOTS * 2:
		_src[i] = Quaternion.IDENTITY
		_out[i] = Quaternion.IDENTITY
	_cur.resize(FaceData.POSE_N * 2)
	_vel.resize(FaceData.POSE_N * 2)
	_tgt.resize(FaceData.POSE_N * 2)
	var rest := FaceData.hand_pose("relaxed")
	for s in 2:
		for i in FaceData.POSE_N:
			_cur[s * FaceData.POSE_N + i] = rest[i]
	_t = rng.randf() * 30.0
	_t_us = Time.get_ticks_usec()


static func _seg_name(digit: int, seg: int) -> String:
	if digit == 0:
		return ["Metacarpal", "Proximal", "Distal"][seg]
	return ["Proximal", "Intermediate", "Distal"][seg]


func set_live(on: bool) -> void:
	if live == on:
		return
	live = on
	if _sk != null and on:
		_t_us = Time.get_ticks_usec()
		active = true


# --- the cues ---------------------------------------------------------------------------------------------

func hold(side: int, prop: String) -> void:
	var pn: String = String(FaceData.PROP_POSE.get(prop, ""))
	for s in _sides(side):
		_held[s] = pn


func pose(side: int, pose_name: String) -> void:
	for s in _sides(side):
		_forced[s] = pose_name


func clear_pose(side := BOTH) -> void:
	for s in _sides(side):
		_forced[s] = ""


func set_state(state_name: String) -> void:
	_state = state_name


func is_free(side: int) -> bool:
	return _held[side] == ""


## A syllable passed: `stress` 0..1. May start a small gesture on a free hand.
func beat(stress: float) -> void:
	if _cool > 0.0 or _sk == null or not live:
		return
	if rng.randf() > (0.6 if stress > 0.55 else 0.1):
		return
	var s := rng.randi() % 2
	if not is_free(s):
		s = 1 - s
		if not is_free(s):
			return
	var k := rng.randi() % 4
	if k == _last_kind:
		k = (k + 1 + rng.randi() % 3) % 4
	gesture(s, k, rng.randf_range(0.35, 0.8) * (0.7 + 0.5 * stress))
	if rng.randf() < 0.2 and is_free(1 - s):
		gesture(1 - s, (k + 1) % 4, rng.randf_range(0.25, 0.5))


func gesture(side: int, kind: int, amp := 0.6) -> void:
	for s in _sides(side):
		if not is_free(s):
			continue
		_g_t[s] = 0.0
		_g_len[s] = rng.randf_range(0.55, 1.1)
		_g_amp[s] = amp
		_g_kind[s] = kind
		_g_sgn[s] = 1.0 if rng.randf() < 0.5 else -1.0
	_last_kind = kind
	_cool = rng.randf_range(0.7, 2.2)


func _sides(side: int) -> Array[int]:
	if side == BOTH:
		return [LEFT, RIGHT]
	return [side]


# --- the frame ----------------------------------------------------------------------------------------------

func _process_modification() -> void:
	if _sk == null:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _t_us) * 1.0e-6, 0.0, 0.1)
	_t_us = now
	if dt <= 0.0:
		dt = 1.0 / 60.0
	_t += dt
	_amt = lerpf(_amt, 1.0 if live else 0.0, 1.0 - exp(-dt * 6.0))
	if not live and _amt < 0.01:
		_amt = 0.0
		for i in SLOTS * 2:
			_undo(i)
		active = false
		return
	_cool -= dt
	for s in 2:
		_side(s, dt)


func _side(s: int, dt: float) -> void:
	var N := FaceData.POSE_N
	var o := s * N
	var held := _held[s] != ""
	var pname := _held[s] if held else (_forced[s] if _forced[s] != "" else String(FaceData.STATE_POSE.get(_state, "relaxed")))
	var a := FaceData.hand_pose(pname)
	# the gesture's envelope and what it opens the fingers toward
	var e := 0.0
	var gk := _g_kind[s]
	if _g_t[s] >= 0.0:
		_g_t[s] += dt
		var u := _g_t[s] / _g_len[s]
		if u >= 1.0 or held:
			_g_t[s] = -1.0
		else:
			e = pow(sin(PI * pow(u, 0.7)), 2.0) * _g_amp[s]
	_g_e[s] = lerpf(_g_e[s], e, 1.0 - exp(-dt * 18.0))
	e = _g_e[s]
	var open := FaceData.hand_pose("open_palm" if gk == 1 else "open_speech")
	var fb := 0.0
	if gk == 1:
		fb = 0.7 * e
	elif gk == 2:
		fb = 0.9 * e
	elif gk == 3:
		fb = 0.6 * e
	var fid := fidget * (0.3 if held else 1.0)
	for i in N:
		var v := a[i]
		if fb > 0.0:
			v = lerpf(v, open[i], fb)
		# the small life: a finger drifts a few hundredths of a radian, out of step with its neighbours
		if i % 4 != 3:
			v += sin(_t * (0.35 + 0.021 * float(i)) + _phase[s * FINGER_BONES + (i / 4) * 3 + i % 4]) * 0.035 * fid
		_tgt[o + i] = v
	# a critically damped spring per number: a grip closes and a hand opens without a snap or an overshoot
	var w := 14.0 if held else 9.0
	var n := maxi(1, ceili(w * dt * 2.0))
	var h := dt / float(n)
	for i in N:
		var p := _cur[o + i]
		var v := _vel[o + i]
		var t := _tgt[o + i]
		for j in n:
			v += (t - p) * (w * w * h) - v * (2.0 * w * h)
			p += v * h
		_cur[o + i] = p
		_vel[o + i] = v
	var sp_sign := 1.0 if s == LEFT else spread_right_sign
	for i in FINGER_BONES:
		var b := _bone[s * SLOTS + i]
		if b < 0:
			continue
		var d := i / 3
		var seg := i % 3
		var q := _base(s * SLOTS + i)
		q = q * Quaternion(Vector3.RIGHT, _cur[o + d * 4 + seg] * hand_sign * _amt)
		if seg == 0:
			q = q * Quaternion(Vector3.BACK, _cur[o + d * 4 + 3] * sp_sign * _amt)
		_put(s * SLOTS + i, q)
	# the wrist and forearm: only while a gesture moves them
	var wb := _bone[s * SLOTS + 15]
	var ab := _bone[s * SLOTS + 16]
	if wb >= 0:
		var wq := _base(s * SLOTS + 15)
		if e > 0.002:
			var sg := _g_sgn[s]
			var flex := 0.0
			var roll := 0.0
			match gk:
				0:
					flex = 0.32 * e
				1:
					roll = 0.5 * e * sg
				2:
					flex = -0.15 * e
				3:
					roll = 0.25 * e * sg
					flex = 0.1 * e
			wq = wq * Quaternion(Vector3.RIGHT, flex * hand_sign * _amt) * Quaternion(Vector3.UP, roll * _amt)
		_put(s * SLOTS + 15, wq)
	if ab >= 0:
		var aq := _base(s * SLOTS + 16)
		if e > 0.002:
			aq = aq * Quaternion(Vector3.RIGHT, (0.16 if gk != 3 else 0.08) * e * hand_sign * _amt)
		_put(s * SLOTS + 16, aq)


func _base(slot: int) -> Quaternion:
	var cur := _sk.get_bone_pose_rotation(_bone[slot])
	if _have[slot] == 1 and cur.is_equal_approx(_out[slot]):
		cur = _src[slot]                       # the owner did not write it again this frame (a rig stepped on ticks): undo ours
	_src[slot] = cur
	return cur


func _put(slot: int, q: Quaternion) -> void:
	_sk.set_bone_pose_rotation(_bone[slot], q)
	_out[slot] = q
	_have[slot] = 1


func _undo(slot: int) -> void:
	var b := _bone[slot]
	if b >= 0 and _have[slot] == 1 and _sk.get_bone_pose_rotation(b).is_equal_approx(_out[slot]):
		_sk.set_bone_pose_rotation(b, _src[slot])
	_have[slot] = 0
