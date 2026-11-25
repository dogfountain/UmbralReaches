extends SkeletonModifier3D
## Limbs planted on the ground: a two-bone solve per chain (thigh, shin, foot; a horse's up, low, fetlock) that moves the
## end bone by what the ground under it asks, a hips shift that sinks (or lifts) the body to the lowest (highest) foot,
## and the foot turned to the slope. It runs after the clip is written (every rendered frame, as SkeletonModifier3D).
##
## The owner probes the ground on its tick and hands over the numbers (set_tick); this node does no physics:
##   hips_dy      world metres the hips move (a step down sinks the body to the lowest foot)
##   foot_dy[i]   world metres chain i's end bone is to be higher than the clip has it WHERE IT IS PLANTED (the ground's
##                height under it minus the rig's ground plane), faded out as the foot lifts in the clip (fade_lo..fade_hi
##                metres above `plane_y`), so a swinging foot is not dragged to the floor
##   normal[i]    the ground's normal under the foot (the foot's sole turns to it, by the same weight)
## The tick's numbers are drawn between the last two ticks when `interp` is on (the rig is stepped on physics ticks).
##
## Idempotent: the bones it moves are remembered, with the pose the owner wrote; if the owner did not write them again
## since (a rig stepped on ticks, drawn on frames) they are put back before solving, so nothing accumulates.
## The knee keeps the side the clip bent it to (the pole is the knee's offset from the hip-foot line; when the clip's leg
## is straight, the pole of the rest pose). No class_name (project rule): const LegIK := preload("res://core/anim/leg_ik.gd")

var weight := 1.0
var interp := true
var plane_y := 0.0                   ## world y of the ground the clip was keyed on (the rig's origin when it stands level)
var fade_lo := 0.08                  ## end bone height above the plane (clip) where the offset starts to fade...
var fade_hi := 0.3                   ## ...and where it is gone
var align_feet := true
var hips := -1

var _up := PackedInt32Array()
var _low := PackedInt32Array()
var _end := PackedInt32Array()
var _l1 := PackedFloat32Array()
var _l2 := PackedFloat32Array()
var _pole0: Array[Vector3] = []      ## rest pole per chain, skeleton space
var _n := 0
var _ends := PackedVector3Array()     ## scratch: the clip's end bone positions and orientations
var _eq: Array[Quaternion] = []
var _hdy_prev := 0.0
var _hdy := 0.0
var _fdy_prev := PackedFloat32Array()
var _fdy := PackedFloat32Array()
var _nrm_prev := PackedVector3Array()
var _nrm := PackedVector3Array()
var _lk_prev := PackedVector3Array()          ## foot locks (set_lock): each end bone moved by this, skeleton space
var _lk := PackedVector3Array()
var _toe := PackedInt32Array()                ## set_hold: ball bone, world point and whether it is held, per chain
var _hold_w := PackedVector3Array()
var _hold_on := PackedByteArray()
# idempotence: the pose the owner wrote and the pose this node left, for each bone it moves
var _tb := PackedInt32Array()
var _src: Array[Quaternion] = []
var _out: Array[Quaternion] = []
var _src_hp := Vector3.ZERO
var _out_hp := Vector3.INF
var _have := false


## Add a chain by bone names; false when a bone is missing.
func add_chain(sk: Skeleton3D, up: String, low: String, end: String) -> bool:
	var a := sk.find_bone(up)
	var b := sk.find_bone(low)
	var c := sk.find_bone(end)
	if a < 0 or b < 0 or c < 0:
		return false
	var ga := sk.get_bone_global_rest(a).origin
	var gb := sk.get_bone_global_rest(b).origin
	var gc := sk.get_bone_global_rest(c).origin
	_up.append(a)
	_low.append(b)
	_end.append(c)
	_l1.append((gb - ga).length())
	_l2.append((gc - gb).length())
	var line := (gc - ga).normalized()
	var pole := (gb - ga) - line * (gb - ga).dot(line)
	_pole0.append(pole.normalized() if pole.length() > 0.004 else Vector3(0.0, 0.0, 1.0))
	_n += 1
	_ends.append(Vector3.ZERO)
	_eq.append(Quaternion.IDENTITY)
	_fdy_prev.append(0.0)
	_fdy.append(0.0)
	_nrm_prev.append(Vector3.UP)
	_nrm.append(Vector3.UP)
	_tb.append(a)
	_tb.append(b)
	_tb.append(c)
	_src.append(Quaternion.IDENTITY)
	_src.append(Quaternion.IDENTITY)
	_src.append(Quaternion.IDENTITY)
	_out.append(Quaternion.IDENTITY)
	_out.append(Quaternion.IDENTITY)
	_out.append(Quaternion.IDENTITY)
	return true


func chain_count() -> int:
	return _n


## The tick's numbers: call once per physics tick with the hips shift and each chain's offset and ground normal.
func set_tick(hips_dy: float, foot_dy: PackedFloat32Array, normal: PackedVector3Array) -> void:
	_hdy_prev = _hdy
	_hdy = hips_dy
	for i in _n:
		_fdy_prev[i] = _fdy[i]
		_fdy[i] = foot_dy[i]
		_nrm_prev[i] = _nrm[i]
		_nrm[i] = normal[i]


## Foot locks for the tick (after set_tick): chain i's end bone is carried by lock[i] (skeleton space, metres) so a foot
## the owner holds planted in the world stays there while the clips blend under it. Owners that never call it lock nothing.
## Balls held on world points (after set_lock, each tick): chain i's ball bone (`toes`) is put exactly on hold[i] in
## every drawn frame while on[i] is 1; otherwise set_lock's offset applies (a release, a step).
func set_hold(toes: PackedInt32Array, hold: PackedVector3Array, on: PackedByteArray) -> void:
	if _toe.size() != _n:
		_toe.resize(_n)
		_hold_w.resize(_n)
		_hold_on.resize(_n)
	for i in _n:
		_toe[i] = toes[i]
		_hold_w[i] = hold[i]
		_hold_on[i] = on[i]


func set_lock(lock: PackedVector3Array) -> void:
	if _lk.size() != _n:
		_lk.resize(_n)
		_lk_prev.resize(_n)
	for i in _n:
		_lk_prev[i] = _lk[i]
		_lk[i] = lock[i]


## Forget the numbers (a teleport, a mount): no offset, no blend from the old ones.
func reset_tick() -> void:
	_lk.fill(Vector3.ZERO)
	_lk_prev.fill(Vector3.ZERO)
	_hdy = 0.0
	_hdy_prev = 0.0
	for i in _n:
		_fdy[i] = 0.0
		_fdy_prev[i] = 0.0
		_nrm[i] = Vector3.UP
		_nrm_prev[i] = Vector3.UP


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _n == 0:
		return
	# 1. what the owner wrote since this node last left the bones as it did: keep it; else put the owner's pose back
	for k in _tb.size():
		var b := _tb[k]
		var cur := sk.get_bone_pose_rotation(b)
		if _have and cur.is_equal_approx(_out[k]):
			sk.set_bone_pose_rotation(b, _src[k])
		else:
			_src[k] = cur
	if hips >= 0:
		var hp := sk.get_bone_pose_position(hips)
		if _have and _out_hp != Vector3.INF and hp.is_equal_approx(_out_hp):
			sk.set_bone_pose_position(hips, _src_hp)
		else:
			_src_hp = hp
	_have = true
	var f := Engine.get_physics_interpolation_fraction() if interp else 1.0
	var hdy := lerpf(_hdy_prev, _hdy, f)
	var wt := weight * get_influence()
	var any := absf(hdy) > 0.0005
	var locked := _lk.size() == _n
	for i in _n:
		if absf(lerpf(_fdy_prev[i], _fdy[i], f)) > 0.0005:
			any = true
		if (locked and (_lk[i].length_squared() > 0.0000001 or _lk_prev[i].length_squared() > 0.0000001)) or (_hold_on.size() == _n and _hold_on[i] == 1):
			any = true
	if wt > 0.001 and any:
		_solve(sk, hdy, f, wt)
	for k in _tb.size():
		_out[k] = sk.get_bone_pose_rotation(_tb[k])
	if hips >= 0:
		_out_hp = sk.get_bone_pose_position(hips)


func _solve(sk: Skeleton3D, hdy: float, f: float, wt: float) -> void:
	var sxf := sk.global_transform
	var dxf := sk.get_global_transform_interpolated().affine_inverse()    # world -> skeleton, as this frame is drawn
	var sq := sxf.basis.orthonormalized().get_rotation_quaternion()
	var up_sk := sxf.basis.inverse() * Vector3.UP                  # one world metre up, in the skeleton's space
	# the clip's end bone heights and orientations, before anything moves
	for i in _n:
		var ge := sk.get_bone_global_pose(_end[i])
		_ends[i] = ge.origin
		_eq[i] = ge.basis.orthonormalized().get_rotation_quaternion()
	if hips >= 0 and absf(hdy) > 0.0005:
		var par := sk.get_bone_parent(hips)
		var pb := sk.get_bone_global_pose(par).basis if par >= 0 else Basis.IDENTITY
		sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) + pb.inverse() * (up_sk * (hdy * wt)))
	for i in _n:
		var h_clip := (sxf * _ends[i]).y - plane_y
		var fade := 1.0 - smoothstep(fade_lo, fade_hi, h_clip)
		var w := wt * fade
		var dy := lerpf(_fdy_prev[i], _fdy[i], f)
		var gu := sk.get_bone_global_pose(_up[i])
		var gl := sk.get_bone_global_pose(_low[i])
		var ge2 := sk.get_bone_global_pose(_end[i])
		var A := gu.origin
		var B := gl.origin
		var C := ge2.origin
		var T := C + up_sk * ((dy - hdy) * w) if w > 0.001 else C
		if _hold_on.size() == _n and _hold_on[i] == 1 and _toe[i] >= 0:
			# a held ball: the ankle goes wherever puts the ball on its world point in THIS drawn pose (an offset taken
			# at the tick and drawn between ticks misses it by the foot's own turn: a foot spinning on its ball wobbled)
			var dw := _hold_w[i] - dxf.affine_inverse() * sk.get_bone_global_pose(_toe[i]).origin
			dw.y = 0.0                                  # along the ground only: the clip keeps the foot's height
			T += (dxf.basis * dw) * wt
		elif _lk.size() == _n:
			T += _lk_prev[i].lerp(_lk[i], f) * wt
		var to := T - A
		var dist := to.length()
		var moved := (T - C).length_squared() > 0.0000001
		if dist > 0.001 and moved:
			var l1 := _l1[i]
			var l2 := _l2[i]
			var d := clampf(dist, absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
			var dir := to / dist
			var kb := B - A
			var pole := kb - dir * kb.dot(dir)
			if pole.length_squared() < 0.00002:
				pole = _pole0[i] - dir * _pole0[i].dot(dir)
			pole = pole.normalized()
			var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
			var K := A + dir * (l1 * cos_a) + pole * (l1 * sqrt(1.0 - cos_a * cos_a))
			var tgt := A + dir * d
			var gq := gu.basis.orthonormalized().get_rotation_quaternion()
			var pu := sk.get_bone_parent(_up[i])
			var pq := sk.get_bone_global_pose(pu).basis.orthonormalized().get_rotation_quaternion() if pu >= 0 else Quaternion.IDENTITY
			var q1 := Quaternion((B - A).normalized(), (K - A).normalized())
			sk.set_bone_pose_rotation(_up[i], pq.inverse() * q1 * gq)
			var gl2 := sk.get_bone_global_pose(_low[i])
			var C2 := sk.get_bone_global_pose(_end[i]).origin
			var q2 := Quaternion((C2 - gl2.origin).normalized(), (tgt - gl2.origin).normalized())
			var uq := sk.get_bone_global_pose(_up[i]).basis.orthonormalized().get_rotation_quaternion()
			var lq := gl2.basis.orthonormalized().get_rotation_quaternion()
			sk.set_bone_pose_rotation(_low[i], uq.inverse() * q2 * lq)
		if align_feet and w > 0.001:
			var n := _nrm_prev[i].lerp(_nrm[i], f).normalized()
			var al := sq.inverse() * Quaternion(Vector3.UP, n) * sq
			al = Quaternion.IDENTITY.slerp(al, w)
			var want := al * _eq[i]
			var lw := sk.get_bone_global_pose(_low[i]).basis.orthonormalized().get_rotation_quaternion()
			sk.set_bone_pose_rotation(_end[i], lw.inverse() * want)
