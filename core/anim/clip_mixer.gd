extends RefCounted
## Mixes keyframed clips on a Skeleton3D by hand, so a rig can pose a body from a STRIDE PHASE or any clock it owns
## (an AnimationTree plays clips by time; a gait that must plant its feet to the ground covered, and a horse whose
## hoofbeats are timed off the same phase, need to say "sample this cycle at 0.37"). One mixer per skeleton.
##
## A frame is: begin() -> blend() the base clips (weights normalised) -> over() the layers (override, bone mask) ->
## add() additive clips -> procedural nudges (pre / rotate_global) -> commit(dt) -> and each rendered frame apply(f).
##   * Every discrete switch of a base state asks for inertialize(halflife): commit() then measures how far the new
##     pose is from the one last shown and decays that offset on a critically damped spring, so a state change never
##     pops whatever the two clips look like (Bollo/Holden inertialization; the offset keeps its own velocity from zero).
##   * commit() keeps the last two tick poses; apply(f) draws between them (a Skeleton3D's bones are not physics
##     interpolated: posed at 60 Hz they step on a 120 or 144 Hz screen).
## Allocation free after setup: value types in preallocated arrays; tracks are bound to bones once per Animation.
## Bones are found by the name after the last ":" of a track path ("%GeneralSkeleton:Hips" -> "Hips").
## No class_name (project rule): const ClipMixer := preload("res://core/anim/clip_mixer.gd")

static var NO_MASK := PackedFloat32Array()   # (no mask: every bone at 1)

class Bind:
	var rot := PackedInt32Array()
	var pos := PackedInt32Array()

var skel: Skeleton3D
var count := 0
## The skeleton's motion scale: a humanoid import (BoneMap, normalised position tracks) stores the Hips' track divided by
## the library's pelvis height and sets this to the model's; AnimationPlayer multiplies it back in, so does the mixer.
var motion_scale := 1.0
## Sample the clips' rotation and position tracks with cubic interpolation (set before the first blend). A glb's tracks
## come in linear: keys 33 ms apart drawn on 60-144 Hz ticks turn each bone's speed in a corner at every key (a faint
## stepping in a slow sway); cubic keeps the speed continuous through the keys. Sets the tracks on the Animation itself
## (shared by every mixer that plays it: one model's clips only).
var cubic := false
var index := {}                           ## bone name -> index
var parent := PackedInt32Array()
var rest_rot: Array[Quaternion] = []
var rest_pos := PackedVector3Array()
var rot: Array[Quaternion] = []           ## the pose being mixed (local rotations)
var pos := PackedVector3Array()
var pos_bones := PackedInt32Array()       ## bones whose position is ever animated (the hips; any bone a clip keys a position on)

var _w := PackedFloat32Array()            ## weight accumulated per bone by blend()
var _binds := {}                          ## Animation -> Bind
var _is_pos := PackedByteArray()
# the tick's final pose and the one before (what apply() draws between)
var _cur_rot: Array[Quaternion] = []
var _prev_rot: Array[Quaternion] = []
var _cur_pos := PackedVector3Array()
var _prev_pos := PackedVector3Array()
var _primed := false
# inertialization
var _pending := false
var _hl := 0.1
var _inert := 0.0                         ## seconds the offsets have decayed (0 = none running)
var _inert_end := 0.0
var _ref: Animation                       ## inertialize_from: the clip switched into, and its start and current times
var _ref_t := 0.0
var _ref_now := 0.0
var _orv := PackedVector3Array()          ## rotation offset per bone as a rotation vector (axis * angle) and its velocity
var _orv_v := PackedVector3Array()
var _opos := PackedVector3Array()
var _opos_v := PackedVector3Array()


func setup(sk: Skeleton3D) -> void:
	skel = sk
	motion_scale = sk.motion_scale
	count = sk.get_bone_count()
	parent.resize(count)
	rest_rot.resize(count)
	rest_pos.resize(count)
	rot.resize(count)
	pos.resize(count)
	_cur_rot.resize(count)
	_prev_rot.resize(count)
	_cur_pos.resize(count)
	_prev_pos.resize(count)
	_w.resize(count)
	_is_pos.resize(count)
	_orv.resize(count)
	_orv_v.resize(count)
	_opos.resize(count)
	_opos_v.resize(count)
	for i in count:
		index[sk.get_bone_name(i)] = i
		parent[i] = sk.get_bone_parent(i)
		rest_rot[i] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
		rest_pos[i] = sk.get_bone_rest(i).origin
		rot[i] = rest_rot[i]
		pos[i] = rest_pos[i]
		_cur_rot[i] = rest_rot[i]
		_prev_rot[i] = rest_rot[i]
		_cur_pos[i] = rest_pos[i]
		_prev_pos[i] = rest_pos[i]
	var hips: int = index.get("Hips", -1)
	if hips >= 0:
		_mark_pos(hips)


func bone(nm: String) -> int:
	return index.get(nm, -1)


func _mark_pos(i: int) -> void:
	if _is_pos[i] == 0:
		_is_pos[i] = 1
		pos_bones.append(i)


## A mask over the bones: `weights` maps bone names to a weight; every bone below one of them (its descendants) takes
## the weight of the nearest named ancestor, unless it is named itself. Bones outside the tree get 0.
func make_mask(weights: Dictionary) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	m.resize(count)
	for i in count:                       # parents come before children in a glTF skeleton
		var nm := skel.get_bone_name(i)
		if weights.has(nm):
			m[i] = float(weights[nm])
		elif parent[i] >= 0:
			m[i] = m[parent[i]]
	return m


## A mask with every bone but those named (and their descendants) at 1.
func make_mask_except(names: Array) -> PackedFloat32Array:
	var m := PackedFloat32Array()
	m.resize(count)
	for i in count:
		var nm := skel.get_bone_name(i)
		if names.has(nm):
			m[i] = 0.0
		elif parent[i] >= 0:
			m[i] = m[parent[i]]
		else:
			m[i] = 1.0
	return m


static func wrap_time(a: Animation, t: float) -> float:
	var l := a.length
	if l <= 0.0001:
		return 0.0
	if a.loop_mode == Animation.LOOP_LINEAR:
		return fposmod(t, l)
	return clampf(t, 0.0, l)


func _bind(a: Animation) -> Bind:
	var b: Bind = _binds.get(a)
	if b != null:
		return b
	b = Bind.new()
	b.rot.resize(count)
	b.pos.resize(count)
	b.rot.fill(-1)
	b.pos.fill(-1)
	for t in a.get_track_count():
		var ty := a.track_get_type(t)
		if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
			continue
		var path := String(a.track_get_path(t))
		var bi: int = index.get(path.substr(path.rfind(":") + 1), -1)
		if bi < 0:
			continue
		if cubic and a.track_get_key_count(t) > 2:
			a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
		if ty == Animation.TYPE_ROTATION_3D:
			b.rot[bi] = t
		else:
			b.pos[bi] = t
			_mark_pos(bi)
	_binds[a] = b
	return b


func begin() -> void:
	for i in count:
		rot[i] = rest_rot[i]
		pos[i] = rest_pos[i]
		_w[i] = 0.0


## Base layer: `a` at time `t` with weight `w`, weights normalised over every blend() of the frame (per bone, so a clip
## that keys only some bones, or a mask, leaves the rest to the others).
func blend(a: Animation, t: float, w: float, mask := NO_MASK) -> void:
	if a == null or w <= 0.0001:
		return
	var b := _bind(a)
	t = wrap_time(a, t)
	var masked := mask.size() == count
	for i in count:
		var bw := w * mask[i] if masked else w
		if bw <= 0.0001:
			continue
		var tr := b.rot[i]
		var q: Quaternion = a.rotation_track_interpolate(tr, t) if tr >= 0 else rest_rot[i]
		var pt := b.pos[i]
		var ws := _w[i]
		if ws <= 0.0:
			rot[i] = q
			if pt >= 0:
				pos[i] = a.position_track_interpolate(pt, t) * motion_scale
		else:
			var f := bw / (ws + bw)
			rot[i] = rot[i].slerp(q, f)
			if pt >= 0:
				pos[i] = pos[i].lerp(a.position_track_interpolate(pt, t) * motion_scale, f)
		_w[i] = ws + bw


## An override layer: the pose moves toward the clip by `w` (times the mask) on top of whatever is mixed so far.
func over(a: Animation, t: float, w: float, mask := NO_MASK) -> void:
	if a == null or w <= 0.0001:
		return
	var b := _bind(a)
	t = wrap_time(a, t)
	var masked := mask.size() == count
	for i in count:
		var f := w * mask[i] if masked else w
		if f <= 0.0001:
			continue
		var tr := b.rot[i]
		var q: Quaternion = a.rotation_track_interpolate(tr, t) if tr >= 0 else rest_rot[i]
		rot[i] = rot[i].slerp(q, minf(f, 1.0))
		var pt := b.pos[i]
		if pt >= 0:
			pos[i] = pos[i].lerp(a.position_track_interpolate(pt, t) * motion_scale, minf(f, 1.0))


## An additive layer: what the clip does at `t` over its own pose at `ref_t` (its first frame by default) is added.
func add(a: Animation, t: float, w: float, mask := NO_MASK, ref_t := 0.0) -> void:
	if a == null or w <= 0.0001:
		return
	var b := _bind(a)
	t = wrap_time(a, t)
	ref_t = wrap_time(a, ref_t)
	var masked := mask.size() == count
	for i in count:
		var f := w * mask[i] if masked else w
		if f <= 0.0001:
			continue
		var tr := b.rot[i]
		if tr >= 0:
			var q := a.rotation_track_interpolate(tr, t)
			var r := a.rotation_track_interpolate(tr, ref_t)
			rot[i] = rot[i] * Quaternion.IDENTITY.slerp(r.inverse() * q, f)
		var pt := b.pos[i]
		if pt >= 0:
			pos[i] += (a.position_track_interpolate(pt, t) - a.position_track_interpolate(pt, ref_t)) * (f * motion_scale)


## Rotate a bone in its parent's space: q * local.
func pre(i: int, q: Quaternion) -> void:
	if i >= 0:
		rot[i] = q * rot[i]


## The bone's rotation in the skeleton's space, from the mixed local rotations.
func global_rot(i: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	while i >= 0:
		q = rot[i] * q
		i = parent[i]
	return q


## Turn a bone by `r`, a rotation about the SKELETON's axes (up, side, forward): a lean or a look that is the same
## whatever the clip has done to the bones above it. Its children follow, as they would a hand's turn.
func rotate_global(i: int, r: Quaternion) -> void:
	if i < 0:
		return
	var pg := global_rot(parent[i]).normalized() if parent[i] >= 0 else Quaternion.IDENTITY
	rot[i] = (pg.inverse() * r * pg * rot[i]).normalized()     # (layered turns drift off unit length; slerp needs it)


## The next commit() measures the offset between the pose last shown and the one now mixed, and decays it with a
## half life (s). Call it when a base state is switched (not for a continuous blend).
func inertialize(halflife := 0.12) -> void:
	_pending = true
	_hl = maxf(halflife, 0.02)
	_ref = null


## As inertialize(), for a switch into `a` that is mixed this tick at `t_now` but starts at `t_ref` (a one-shot begun on
## this tick plays from t = dt): the offset is measured against the pose as it would be with `a` at `t_ref`, so what the
## clip itself does in its first tick (a planted foot held still in the world while the body turns under it) is shown,
## not decayed away with the switch.
func inertialize_from(halflife: float, a: Animation, t_ref: float, t_now: float) -> void:
	inertialize(halflife)
	_ref = a
	_ref_t = t_ref
	_ref_now = t_now


func is_inertializing() -> bool:
	return _inert > 0.0 or _pending


## Finish the tick: apply the inertialization offsets and keep the pose for apply(). `dt` is the tick's length.
func commit(dt: float) -> void:
	if _pending and _primed:
		var rb: Bind = _bind(_ref) if _ref != null else null
		var tr0 := wrap_time(_ref, _ref_t) if _ref != null else 0.0
		var tr1 := wrap_time(_ref, _ref_now) if _ref != null else 0.0
		for i in count:
			var r := rot[i]
			if rb != null and rb.rot[i] >= 0:              # this pose with the clip's own first tick taken back out
				r = r * _ref.rotation_track_interpolate(rb.rot[i], tr1).inverse() * _ref.rotation_track_interpolate(rb.rot[i], tr0)
			var q := _cur_rot[i] * r.inverse()
			if q.w < 0.0:
				q = -q
			var s := sqrt(maxf(1.0 - q.w * q.w, 0.0))
			_orv[i] = Vector3(q.x, q.y, q.z) / s * (2.0 * acos(clampf(q.w, -1.0, 1.0))) if s > 0.00001 else Vector3.ZERO
			_orv_v[i] = Vector3.ZERO
		for k in pos_bones.size():
			var j := pos_bones[k]
			var p := pos[j]
			if rb != null and rb.pos[j] >= 0:
				p += (_ref.position_track_interpolate(rb.pos[j], tr0) - _ref.position_track_interpolate(rb.pos[j], tr1)) * motion_scale
			_opos[j] = _cur_pos[j] - p
			_opos_v[j] = Vector3.ZERO
		_ref = null
		_inert = 0.0001
		_inert_end = _hl * 9.0
	_pending = false
	if _inert > 0.0:
		var y := 2.7725887 / _hl * 0.5            # 4 ln 2 / halflife, over two: the critically damped decay rate
		var e := exp(-y * dt)
		for i in count:
			var x := _orv[i]
			var v := _orv_v[i]
			var j1 := v + x * y
			x = e * (x + j1 * dt)
			v = e * (v - j1 * y * dt)
			_orv[i] = x
			_orv_v[i] = v
			var l := x.length()
			if l > 0.00001:
				rot[i] = Quaternion(x / l, l) * rot[i]
		for k in pos_bones.size():
			var j := pos_bones[k]
			var x2 := _opos[j]
			var v2 := _opos_v[j]
			var j2 := v2 + x2 * y
			x2 = e * (x2 + j2 * dt)
			v2 = e * (v2 - j2 * y * dt)
			_opos[j] = x2
			_opos_v[j] = v2
			pos[j] += x2
		_inert += dt
		if _inert > _inert_end:
			_inert = 0.0
	# keep the tick: the last one becomes the one before
	var t_rot := _prev_rot
	_prev_rot = _cur_rot
	_cur_rot = t_rot
	for k in pos_bones.size():                # (packed arrays copy on write: no swap, copy the few bones)
		var j := pos_bones[k]
		_prev_pos[j] = _cur_pos[j]
		_cur_pos[j] = pos[j]
	for i in count:
		_cur_rot[i] = rot[i]
	if not _primed:
		for i in count:
			_prev_rot[i] = _cur_rot[i]
		for k in pos_bones.size():
			var j := pos_bones[k]
			_prev_pos[j] = _cur_pos[j]
		_primed = true


## Write the pose to the skeleton: the last two ticks blended by `f` (the physics interpolation fraction; 1 = the latest).
func apply(f: float) -> void:
	if not _primed:
		return
	if f >= 0.999:
		for i in count:
			skel.set_bone_pose_rotation(i, _cur_rot[i])
		for k in pos_bones.size():
			var j := pos_bones[k]
			skel.set_bone_pose_position(j, _cur_pos[j])
	else:
		for i in count:
			skel.set_bone_pose_rotation(i, _prev_rot[i].slerp(_cur_rot[i], f))
		for k in pos_bones.size():
			var j := pos_bones[k]
			skel.set_bone_pose_position(j, _prev_pos[j].lerp(_cur_pos[j], f))
