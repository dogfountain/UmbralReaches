extends SkeletonModifier3D
## A living face on a shared-skeleton (UmbralHumanoid) body: blinks, eyes that look at you, brows and lids that follow an emotion,
## a jaw and mouth that follow the voice, breathing in the nostrils and the lids. It is a SkeletonModifier3D under the Skeleton3D:
## it runs after the clips (and after LegIK, CharacterRig's clip mixer ...) every rendered frame and writes only the Head / Neck
## (a small additive look), LeftEye / RightEye, Jaw bones and the face blend shapes it finds; nothing else. Dormant until a model
## with those bones or shapes lands: with none of them it does nothing (check `ready_for_face()`).
##
## Layers, in the order they run (so they do not overwrite each other): emotion -> gaze (head, then eyes) -> blink -> speech -> breath.
##   look     look_at_node / look_at_point / look_ahead; the neck and head take a share, the eyes the rest, within limits; saccades and
##            micro-saccades ride on top; a blink follows a big gaze shift or a quick head turn; a speaker glances away at a phrase's start
##   blink    random 2-6 s (an emotion scales the rate), 15 % double, a closing 70 ms and an opening 140 ms (slower with drooping lids)
##   emote    calm, joy, fear, anger, grief, hollow, wary (face_data.gd): damped blends of the blend shape channels and the extras
##   speak    pulse(len, amp, stress) is one syllable of babble (the voice's own timing: npc_voice.syllable calls it through FaceBus);
##            speak_for(seconds) babbles a rhythm of its own when there is no audio (a cutscene line); the jaw bone and jawOpen follow the
##            syllable's envelope, a viseme is picked per syllable, plosive onsets close the lips first, stress lifts the brows
## Performance: only a live rig works (FaceDirector keeps the 4 nearest awake); a dormant one is put back to its rest pose once, then its
## modifier is switched off. Nothing here allocates per frame (scalars and preallocated packed arrays).
## The names of bones and shapes, and the axes the model must be built to, are in docs/world_aaa/faces_hands.md.
## No class_name (project rule): const FaceRig := preload("res://core/face/face_rig.gd")

const FaceData := preload("res://core/face/face_data.gd")
const HandRig := preload("res://core/face/hand_rig.gd")
const FaceBus := preload("res://core/face/face_bus.gd")

enum Slot { NECK, HEAD, EYE_L, EYE_R, JAW }
const BONES: Array[String] = ["Neck", "Head", "LeftEye", "RightEye", "Jaw"]

## the model's frame in the Head bone's local space (the spec: +Z forward, +Y up, so +X to the character's left)
var forward := Vector3.BACK
var up := Vector3.UP
var yaw_limit := 1.9                ## beyond this (rad, off the head's own forward) the face looks ahead instead
var head_share := 0.55              ## how much of a look the neck and head take (the eyes the rest)
var neck_share := 0.3               ## ...and the neck's part of the head's share
var head_max := 0.9                 ## yaw the neck and head may add, radians
var eye_yaw_max := 0.62
var eye_pitch_max := 0.42
var jaw_max := 0.30                 ## radians of Jaw at jawOpen 1
var jaw_sign := 1.0
var eye_range := 14.0               ## metres: a look target farther away is ignored
var breath_rate := 1.0
var talking := false                ## set by FaceBus (the dialogue's speaker) or speak_for
var always := false                 ## a cutscene actor: the director keeps it awake
var live := true : set = set_live
var hands: HandRig                  ## the HandRig, when one was attached
var host: Node3D                    ## the node whose position ranks it for the director
var rng := RandomNumberGenerator.new()

var _sk: Skeleton3D
var _bone := PackedInt32Array()
var _src: Array[Quaternion] = []
var _out: Array[Quaternion] = []
var _have := PackedByteArray()
var _meshes: Array[MeshInstance3D] = []
var _shape: Array[PackedInt32Array] = []      ## per mesh: blend shape index per channel (-1 absent)
var _written := PackedFloat32Array()          ## last weight set per channel (skip unchanged)
var _has_shapes := false
var _t_us := 0
var _amt := 1.0                               ## how much of the face is on: eased to 0 when the rig drops out of the awake set, never a step
var _open_v := 0.0                            ## spring velocities (critically damped springs: no snap, no overshoot)
var _head_v := Vector2.ZERO
var _eye_v := Vector2.ZERO
var _sac_v := Vector2.ZERO
var _sp_p := Vector2.ZERO                     ## out of _spring2
var _sp_v := Vector2.ZERO
var _prev_mode := Node.PROCESS_MODE_INHERIT as Node.ProcessMode

# emotion
var _emo := PackedFloat32Array()
var _emo_to := PackedFloat32Array()
var _emo_hold := -1.0
var _emo_name := "calm"
# gaze
var _node: Node3D
var _pt := Vector3.INF
var _gaze_w := 0.0                            ## 0 looking ahead .. 1 on the target
var _head := Vector2.ZERO                     ## yaw, pitch the neck and head carry now
var _eye := Vector2.ZERO
var _sac := Vector2.ZERO                      ## saccade offset now
var _sac_to := Vector2.ZERO
var _sac_at := 0.4
var _away := 0.0                              ## a glance away: seconds left
var _away_v := Vector2.ZERO
var _want := Vector2.ZERO
var _t := 0.0
var _gyaw_prev := 0.0
# blink
var _blink_t := -1.0
var _blink_at := 1.5
var _blink_len := 0.21
var _double := false
var _blink := 0.0
# speech
var _syl_t := -1.0
var _syl_len := 0.13
var _syl_amp := 0.0
var _syl_mbp := false
var _syl_vis := 0
var _open := 0.0                              ## smoothed mouth opening 0..1
var _vis := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
var _closure := 0.0
var _last_pulse := -10.0                    ## the last syllable of a real voice (babble leaves it: _babble)
var _last_syl := -10.0                      ## ... and the last of either: a gap after it is a new phrase
var _speak_left := 0.0
var _word_t := 0.0
var _word_len := 0.3
var _pause := 0.0
var _babble_stress := 0.5
var _beat := 0.0
var _beat_to := 0.0
var _phrase_gap := 0.0
var _breath := 0.0
var _w := PackedFloat32Array()                ## the channel values being built this frame


## Fit a face to `host`'s skeleton (a Skeleton3D under it, found by search or given). Returns the rig, or null when there is no
## skeleton. `opts`: seed (int), emotion (String), hands (bool, default true), forward (Vector3), jaw_sign (float), hand_sign (float).
static func attach(host_node: Node3D, sk: Skeleton3D = null, opts := {}) -> Node:
	if sk == null:
		var found := host_node.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return null
		sk = found[0] as Skeleton3D
	var r: Variant = (load("res://core/face/face_rig.gd") as GDScript).new()
	r.name = "FaceRig"
	r.host = host_node
	if opts.has("forward"):
		r.forward = opts["forward"]
	r.jaw_sign = float(opts.get("jaw_sign", 1.0))
	r.rng.seed = int(opts.get("seed", hash(str(host_node.name))))
	sk.add_child(r)
	r.setup(sk)
	r.emote(String(opts.get("emotion", "calm")), 1.0, -1.0, true)
	if bool(opts.get("hands", true)):
		r.hands = HandRig.fit(sk, float(opts.get("hand_sign", 1.0)), r.rng.randi()) as HandRig
	FaceBus.register(host_node, r)
	return r


func setup(sk: Skeleton3D) -> void:
	_sk = sk
	_bone.resize(BONES.size())
	_have.resize(BONES.size())
	_src.resize(BONES.size())
	_out.resize(BONES.size())
	for i in BONES.size():
		_bone[i] = sk.find_bone(BONES[i])
		_src[i] = Quaternion.IDENTITY
		_out[i] = Quaternion.IDENTITY
	_emo.resize(FaceData.EMO_N)
	_emo_to.resize(FaceData.EMO_N)
	_w.resize(FaceData.CH)
	_written.resize(FaceData.CH)
	_written.fill(-1.0)
	_bind_shapes(sk)
	_blink_at = rng.randf_range(0.6, 3.5)
	_t = rng.randf() * 20.0
	_t_us = Time.get_ticks_usec()
	active = ready_for_face()


## True when there is anything to drive (an eye or jaw bone, or a face blend shape).
func ready_for_face() -> bool:
	return _has_shapes or _bone[Slot.JAW] >= 0 or _bone[Slot.EYE_L] >= 0 or _bone[Slot.EYE_R] >= 0


func _bind_shapes(sk: Skeleton3D) -> void:
	_meshes.clear()
	_shape.clear()
	_has_shapes = false
	for m in sk.get_parent().find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or mi.get_blend_shape_count() == 0:
			continue
		var idx := PackedInt32Array()
		idx.resize(FaceData.CH)
		var any := false
		for c in FaceData.CH:
			idx[c] = mi.find_blend_shape_by_name(FaceData.NAMES[c])
			any = any or idx[c] >= 0
		if any:
			_meshes.append(mi)
			_shape.append(idx)
			_has_shapes = true


func set_live(on: bool) -> void:
	if live == on:
		return
	live = on
	if _sk == null:
		return
	if on:
		_t_us = Time.get_ticks_usec()
		active = ready_for_face()
	if hands != null:
		hands.live = on            # going to sleep is a fade (see _process_modification), the modifier switches off when it is done


## Put the bones this rig moves back to the pose the clip wrote, and zero the shapes (once, when it falls asleep).
func rest_pose() -> void:
	if _sk == null:
		return
	for i in BONES.size():
		if _bone[i] >= 0 and _have[i] == 1 and _sk.get_bone_pose_rotation(_bone[i]).is_equal_approx(_out[i]):
			_sk.set_bone_pose_rotation(_bone[i], _src[i])
		_have[i] = 0
	for k in _meshes.size():
		for c in FaceData.CH:
			if _shape[k][c] >= 0:
				_meshes[k].set_blend_shape_value(_shape[k][c], 0.0)
	_written.fill(-1.0)


# --- cues (the cutscene hooks; FaceBus.cue routes by name) ----------------------------------------

func look_at_node(n: Node3D) -> void:
	_node = n
	_pt = Vector3.INF


func look_at_point(p: Vector3) -> void:
	_pt = p
	_node = null


func look_ahead() -> void:
	_node = null
	_pt = Vector3.INF


## Emotion by name, `intensity` 0..1 of the preset; `hold` seconds then back to calm (-1: stay); `snap` skips the blend.
func emote(emo: String, intensity := 1.0, hold := -1.0, snap := false) -> void:
	var p := FaceData.emotion(emo)
	_emo_name = emo if FaceData.has_emotion(emo) else "calm"
	for i in FaceData.EMO_N:
		_emo_to[i] = p[i] * intensity
		if snap:
			_emo[i] = _emo_to[i]
	_emo_hold = hold


## Keep the skeleton processing while the tree is paused (the dialogue's pause freezes the clip; the face goes on).
func set_awake(on: bool) -> void:
	if _sk == null or on == always:
		return
	always = on
	if on:
		_prev_mode = _sk.process_mode
		_sk.process_mode = Node.PROCESS_MODE_ALWAYS
		live = true
	else:
		_sk.process_mode = _prev_mode


## A glance aside and back (a cutscene beat of thought).
func glance_away() -> void:
	_away = rng.randf_range(0.6, 1.2)
	_away_v = Vector2(rng.randf_range(0.3, 0.55) * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(0.0, 0.2))


func blink_now() -> void:
	if _blink_t < 0.0:
		_start_blink()


## Babble for `seconds` with a rhythm of its own (a cutscene line with no audio, or an audio the voice does not pulse for).
func speak_for(seconds: float) -> void:
	_speak_left = maxf(_speak_left, seconds)
	_pause = 0.0
	if not talking:
		_phrase_start()
	talking = true


func shut_up() -> void:
	_speak_left = 0.0
	talking = false


## One syllable of voice: `length` seconds, `amp` 0..1 how wide, `stress` 0..1 (a stressed word lifts the brows and the hands).
func pulse(length: float, amp := 0.7, stress := 0.3) -> void:
	if _last_syl < _t - 0.6:
		_phrase_start()
	_last_syl = _t
	_last_pulse = _t
	_syl_t = 0.0
	_syl_len = clampf(length, 0.07, 0.4)
	_syl_amp = clampf(amp, 0.15, 1.0)
	_beat_to = maxf(_beat_to, stress)
	_pick_viseme()
	if hands != null:
		hands.beat(stress)


func _phrase_start() -> void:
	if rng.randf() < 0.3 and _blink_t < 0.0:
		_start_blink()
	if rng.randf() < 0.35 and talking:
		_away = rng.randf_range(0.5, 1.1)                # a glance up and aside while it finds the words
		_away_v = Vector2(rng.randf_range(0.25, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(0.05, 0.25))


func _pick_viseme() -> void:
	var r := rng.randf()
	var acc := 0.0
	_syl_vis = 0
	for k in FaceData.VISEME_W.size():
		acc += float(FaceData.VISEME_W[k])
		if r <= acc:
			_syl_vis = k
			break
	# the five open vowels are V_AA..V_U (0..4); the sixth pick is the lip-teeth shape
	_syl_mbp = rng.randf() < 0.22 and _syl_vis != 5


# --- the frame --------------------------------------------------------------------------------------

func _process_modification() -> void:
	if _sk == null:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _t_us) * 1.0e-6, 0.0, 0.1)
	_t_us = now
	if dt <= 0.0:
		dt = 1.0 / 60.0
	_t += dt
	# fade in with the awake set, out when it leaves: the face eases to the clip's pose over about half a second, then sleeps
	_amt = lerpf(_amt, 1.0 if live else 0.0, 1.0 - exp(-dt * 6.0))
	if not live and _amt < 0.01:
		_amt = 0.0
		rest_pose()
		active = false
		return
	_emotion(dt)
	_speech(dt)
	_gaze(dt)
	_blinking(dt)
	_breathing(dt)
	_apply_shapes()


## One critically damped spring step for a Vector2 (position p, velocity v, target t, frequency w): the result is in _sp_p and _sp_v.
func _spring2(p: Vector2, v: Vector2, t: Vector2, w: float, dt: float) -> void:
	var n := maxi(1, ceili(w * dt * 2.0))            # substeps keep the integrator stable at any frame time
	var h := dt / float(n)
	for i in n:
		v += (t - p) * (w * w * h) - v * (2.0 * w * h)
		p += v * h
	_sp_p = p
	_sp_v = v


func _base(slot: int) -> Quaternion:
	var cur := _sk.get_bone_pose_rotation(_bone[slot])
	if _have[slot] == 1 and cur.is_equal_approx(_out[slot]):
		cur = _src[slot]                                  # the owner did not write it again this frame: undo ours first
	_src[slot] = cur
	return cur


func _put(slot: int, q: Quaternion) -> void:
	_sk.set_bone_pose_rotation(_bone[slot], q)
	_out[slot] = q
	_have[slot] = 1


func _emotion(dt: float) -> void:
	if _emo_hold >= 0.0:
		_emo_hold -= dt
		if _emo_hold < 0.0:
			emote("calm")
	var k := 1.0 - exp(-dt * maxf(1.0, 4.0 + _emo_to[FaceData.X_SPEED]))
	for i in FaceData.EMO_N:
		_emo[i] = lerpf(_emo[i], _emo_to[i], k)
	_beat = lerpf(_beat, _beat_to, 1.0 - exp(-dt * 12.0))
	_beat_to = maxf(0.0, _beat_to - dt * 3.0)
	for c in FaceData.CH:
		_w[c] = _emo[c]


func _speech(dt: float) -> void:
	var voiced := _t - _last_pulse < 0.5
	if _speak_left > 0.0:
		_speak_left -= dt
		if not voiced:
			_babble(dt)
		if _speak_left <= 0.0 and not voiced:
			talking = false
	if _syl_t >= 0.0:
		_syl_t += dt
		if _syl_t > _syl_len:
			_syl_t = -1.0
	var tgt := 0.0
	var close := 0.0
	var vis_i := _syl_vis
	if _syl_t >= 0.0:
		var u := _syl_t / _syl_len
		tgt = _syl_amp * sin(PI * clampf(u, 0.0, 1.0)) ** 0.8
		if _syl_mbp:
			close = 1.0 - smoothstep(0.0, 0.3, u)         # a plosive: the lips meet, then part
			tgt *= smoothstep(0.15, 0.4, u)
	var w_open := 30.0 if tgt > _open else 17.0               # quick to open, slower to close: no stepping between syllables
	_spring2(Vector2(_open, 0.0), Vector2(_open_v, 0.0), Vector2(tgt, 0.0), w_open, dt)
	_open = clampf(_sp_p.x, 0.0, 1.0)
	_open_v = _sp_v.x
	_closure = lerpf(_closure, close, 1.0 - exp(-dt * 40.0))
	for k in 7:
		var want := 0.0
		if k == vis_i and k < 6:
			want = _open
		elif k == 6:
			want = _closure
		_vis[k] = lerpf(_vis[k], want, 1.0 - exp(-dt * 30.0))
	var jaw := clampf(_open * 0.85 + _emo[FaceData.JAW_OPEN] + 0.012 * maxf(sin(_breath), 0.0) * breath_rate, 0.0, 1.0)
	_w[FaceData.JAW_OPEN] = jaw
	_w[FaceData.V_AA] = _vis[0]
	_w[FaceData.V_E] = _vis[1]
	_w[FaceData.V_I] = _vis[2]
	_w[FaceData.V_O] = _vis[3]
	_w[FaceData.V_U] = _vis[4]
	_w[FaceData.V_FV] = _vis[5]
	_w[FaceData.V_MBP] = _vis[6]
	_w[FaceData.MOUTH_CLOSE] = _closure * 0.6
	_w[FaceData.PUCKER] = maxf(_w[FaceData.PUCKER], _vis[4] * 0.5 + _vis[3] * 0.25)
	_w[FaceData.FUNNEL] = maxf(_w[FaceData.FUNNEL], _vis[3] * 0.45)
	# a stressed word lifts the brows a little, and the corners of the mouth follow the vowel's width
	_w[FaceData.BROW_INNER_UP] = minf(1.0, _w[FaceData.BROW_INNER_UP] + 0.18 * _beat)
	_w[FaceData.BROW_OUT_UP_L] = minf(1.0, _w[FaceData.BROW_OUT_UP_L] + 0.14 * _beat)
	_w[FaceData.BROW_OUT_UP_R] = minf(1.0, _w[FaceData.BROW_OUT_UP_R] + 0.14 * _beat)
	var wide := _vis[1] * 0.3 + _vis[2] * 0.4
	_w[FaceData.STRETCH_L] = minf(1.0, _w[FaceData.STRETCH_L] + wide)
	_w[FaceData.STRETCH_R] = minf(1.0, _w[FaceData.STRETCH_R] + wide)
	if _bone[Slot.JAW] >= 0:
		var q := _base(Slot.JAW)
		_put(Slot.JAW, Quaternion(up.cross(forward).normalized(), jaw * jaw_max * jaw_sign * _amt) * q)


## Words and pauses of a babble with no audio: the rhythm of npc_life's talk(): 2-4 syllable words, short gaps, now and then a breath.
func _babble(dt: float) -> void:
	_word_t += dt
	if _pause > 0.0:
		_pause -= dt
		return
	if _syl_t >= 0.0:
		return
	if _word_t > 0.13 * rng.randf_range(0.8, 1.2):
		_word_t = 0.0
		_word_len -= 0.13
		if _word_len <= 0.0:
			_word_len = rng.randf_range(0.18, 0.5)
			_babble_stress = 1.0 if rng.randf() < 0.3 else rng.randf_range(0.2, 0.6)
			_pause = rng.randf_range(0.35, 0.8) if rng.randf() < 0.18 else rng.randf_range(0.03, 0.09)
		var was := _last_pulse
		pulse(0.13 * rng.randf_range(0.85, 1.2), 0.45 + 0.5 * _babble_stress, _babble_stress)
		_last_pulse = was


func _undo(slot: int) -> void:
	var b := _bone[slot]
	if b >= 0 and _have[slot] == 1 and _sk.get_bone_pose_rotation(b).is_equal_approx(_out[slot]):
		_sk.set_bone_pose_rotation(b, _src[slot])
	_have[slot] = 0


func _gaze(dt: float) -> void:
	# the owner's pose back first, so the look is measured from the clip's head, not from our own turn of last frame
	_undo(Slot.NECK)
	_undo(Slot.HEAD)
	_undo(Slot.EYE_L)
	_undo(Slot.EYE_R)
	var hb := _bone[Slot.HEAD]
	var ex := _emo[FaceData.X_JITTER] + 1.0
	# where to look: the target's direction in the head's own frame (its animated pose, before our additive turn)
	var want := Vector2.ZERO
	var w_to := 0.0
	var tgt := Vector3.INF
	if _node != null and is_instance_valid(_node):
		tgt = _node.global_position
	elif _pt != Vector3.INF:
		tgt = _pt
	var gh := Transform3D.IDENTITY
	if hb >= 0:
		gh = _sk.get_bone_global_pose(hb)
	var hbas := gh.basis.orthonormalized()
	var right := up.cross(forward)
	var eye_o := gh.origin + hbas * (up * 0.07 + forward * 0.08)
	if tgt != Vector3.INF:
		var local := _sk.global_transform.affine_inverse() * tgt
		var d := hbas.inverse() * (local - eye_o)
		var dist := d.length()
		if dist > 0.05 and dist < eye_range:
			d /= dist
			var yaw := atan2(d.dot(right), d.dot(forward))
			if absf(yaw) < yaw_limit:
				want = Vector2(yaw, asin(clampf(d.dot(up), -1.0, 1.0)))
				w_to = 1.0
	_gaze_w = lerpf(_gaze_w, w_to, 1.0 - exp(-dt * 3.0))
	# resting gaze: the emotion's pitch bias, a slow drift, and a glance away while thinking
	var drift := Vector2(sin(_t * 0.37) * 0.05 + sin(_t * 0.91 + 1.3) * 0.03, sin(_t * 0.53 + 0.7) * 0.03) * ex
	var rest := Vector2(drift.x, drift.y + _emo[FaceData.X_PITCH])
	if _away > 0.0:
		_away -= dt
		rest += _away_v
		want = want.lerp(want + _away_v * 0.6, 1.0)
	want = rest.lerp(want + Vector2(0.0, _emo[FaceData.X_PITCH] * 0.5), _gaze_w)
	# saccades: the eyes jump a little, the interval shorter in speech and the size set by the emotion's jitter
	_sac_at -= dt
	if _sac_at <= 0.0:
		_sac_at = rng.randf_range(0.35, 1.6) / maxf(ex, 0.25) * (0.7 if talking else 1.0)
		var big := 0.07 if tgt != Vector3.INF else 0.14
		_sac_to = Vector2(rng.randf_range(-big, big), rng.randf_range(-big * 0.6, big * 0.6)) * ex
		if tgt != Vector3.INF and rng.randf() < 0.3:      # between the eyes and the mouth of whoever it looks at
			_sac_to.y = -0.09 * ex
	_spring2(_sac, _sac_v, _sac_to, 26.0, dt)
	_sac = _sp_p
	_sac_v = _sp_v
	# the micro-saccade tremor, a few hundredths of a degree
	var micro := Vector2(sin(_t * 23.0) * sin(_t * 7.3), sin(_t * 19.0 + 1.0) * sin(_t * 5.9)) * 0.004 * ex
	# the neck and head carry their share (slower than the eyes), the eyes the rest
	var hy := clampf(want.x * head_share, -head_max, head_max)
	var hp := clampf(want.y * head_share * 0.6, -0.35, 0.35)
	_spring2(_head, _head_v, Vector2(hy, hp), 4.0, dt)
	_head = _sp_p
	_head_v = _sp_v
	var res := want + _sac + micro - _head
	var tgt_eye := Vector2(clampf(res.x, -eye_yaw_max, eye_yaw_max), clampf(res.y, -eye_pitch_max, eye_pitch_max))
	var prev_eye := _eye
	_spring2(_eye, _eye_v, tgt_eye, 20.0, dt)
	_eye = _sp_p
	_eye_v = _sp_v
	# a blink follows a big gaze shift or a quick head turn
	var jump := (_eye - prev_eye).length() / maxf(dt, 0.001)
	var turn := absf(_head.x - _gyaw_prev) / maxf(dt, 0.001)
	_gyaw_prev = _head.x
	if (jump > 5.0 or turn > 1.3) and _blink_t < 0.0 and _blink_at - _t < 3.0 and rng.randf() < 0.05:
		_start_blink()
	# write: neck and head additive on the clip's pose, then the eyes in the (moved) head's frame
	if hb >= 0 and (absf(_head.x) > 0.0005 or absf(_head.y) > 0.0005 or _have[Slot.HEAD] == 1):
		var nk := _bone[Slot.NECK]
		var rs := gh.basis.orthonormalized()
		var ns := neck_share
		if nk >= 0:
			_turn_bone(Slot.NECK, rs, _head * ns * _amt)
		_turn_bone(Slot.HEAD, rs, _head * (1.0 - ns) * _amt)
	var el := _bone[Slot.EYE_L]
	var er := _bone[Slot.EYE_R]
	if el >= 0 or er >= 0:
		var qe := Quaternion(up, _eye.x * _amt) * Quaternion(right, -_eye.y * _amt)
		if el >= 0:
			_put(Slot.EYE_L, qe * _base(Slot.EYE_L))
		if er >= 0:
			_put(Slot.EYE_R, qe * _base(Slot.EYE_R))
	# the lids follow the eyes' pitch: looking down lowers the upper lid, up lifts it
	var lid := -_eye.y * 0.35
	_w[FaceData.BLINK_L] = clampf(_w[FaceData.BLINK_L] + lid, 0.0, 1.0)
	_w[FaceData.BLINK_R] = clampf(_w[FaceData.BLINK_R] + lid, 0.0, 1.0)


## Add yaw/pitch (head-frame radians) to bone `slot` as a world-axis turn about the head's own up/right axes.
func _turn_bone(slot: int, hb: Basis, yp: Vector2) -> void:
	var b := _bone[slot]
	var q := _base(slot)
	var par := _sk.get_bone_parent(b)
	var gp := (_sk.get_bone_global_pose(par).basis.orthonormalized()) if par >= 0 else Basis.IDENTITY
	var gb := gp * Basis(q)
	var right := up.cross(forward)
	var delta := Quaternion(hb * up, yp.x) * Quaternion(hb * right, -yp.y)
	_put(slot, (gp.inverse() * Basis(delta) * gb).get_rotation_quaternion())


func _start_blink() -> void:
	_blink_t = 0.0
	_blink_len = (0.21 + 0.1 * _emo[FaceData.X_DROOP]) * rng.randf_range(0.9, 1.15)


func _blinking(dt: float) -> void:
	var mult := maxf(0.2, 1.0 + _emo[FaceData.X_BLINK])
	if _blink_t >= 0.0:
		_blink_t += dt
		var u := _blink_t / _blink_len
		if u >= 1.0:
			_blink_t = -1.0
			_blink = 0.0
			if _double:
				_double = false
				_blink_at = _t + 0.12
			else:
				var mean := 3.2 if not talking else 2.3
				_blink_at = _t + (1.2 + (rng.randf() + rng.randf()) * (mean - 1.0)) / mult
				_double = rng.randf() < 0.15
		else:
			# a quick close (a third of it), a slower open: an eased V
			_blink = smoothstep(0.0, 0.33, u) if u < 0.33 else 1.0 - smoothstep(0.33, 1.0, u)
	elif _t >= _blink_at:
		_start_blink()
	var droop := _emo[FaceData.X_DROOP]
	var lids := maxf(_blink, droop)
	_w[FaceData.BLINK_L] = clampf(maxf(_w[FaceData.BLINK_L], lids) * (1.0 - _w[FaceData.WIDE_L] * 0.6), 0.0, 1.0)
	_w[FaceData.BLINK_R] = clampf(maxf(_w[FaceData.BLINK_R], lids) * (1.0 - _w[FaceData.WIDE_R] * 0.6), 0.0, 1.0)
	# squint follows a blink slightly, as the cheeks rise with the lids
	_w[FaceData.CHEEK_L] = minf(1.0, _w[FaceData.CHEEK_L] + _blink * 0.12)
	_w[FaceData.CHEEK_R] = minf(1.0, _w[FaceData.CHEEK_R] + _blink * 0.12)


func _breathing(dt: float) -> void:
	_breath += dt * 1.55 * breath_rate
	var b := maxf(sin(_breath), 0.0)
	_w[FaceData.SNEER_L] = minf(1.0, _w[FaceData.SNEER_L] + 0.06 * b * breath_rate)
	_w[FaceData.SNEER_R] = minf(1.0, _w[FaceData.SNEER_R] + 0.06 * b * breath_rate)


func _apply_shapes() -> void:
	if not _has_shapes:
		return
	for c in FaceData.CH:
		var v := clampf(_w[c], 0.0, 1.0) * _amt
		if absf(v - _written[c]) < 0.003:
			continue
		_written[c] = v
		for k in _meshes.size():
			var i := _shape[k][c]
			if i >= 0:
				_meshes[k].set_blend_shape_value(i, v)
