extends SkeletonModifier3D
## Soft body collision for the cloth chains of core/anim/cloth_springs.gd, run after the SpringBoneSimulator3D.
## The engine's own spring colliders project a penetrating bone out in one tick, and the correction grows with the frame rate (an
## impulse over 1/dt^2): the robe popped at 60 Hz and far worse at 120 and 144. Here the springs run free and this modifier only keeps
## the cloth visually outside the body: for each cloth bone's tail and middle it measures the penetration of the body capsules, and the
## push that results goes through a critically damped spring (the displacement can never jump: its acceleration is bounded by
## omega^2 x the penetration), then the bone is turned so its tail sits on the pushed point. The simulation state is untouched, so
## when the leg moves away the cloth eases back to where the springs hold it.
## The capsules are sized to the skeleton itself (limb lengths and widths), not to a generic 1.8 m body.
## No allocations after setup: the state lives in preallocated arrays, vectors are value types.
## No class_name (project rule): const ClothCollide := preload("res://core/anim/cloth_collide.gd")

const OMEGA := 20.0                    ## spring rate (rad/s): a push settles in about 0.15 s; the acceleration it can cause is bounded by OMEGA^2 x the push (32 was tried: the robe popped again)
const MAX_PUSH := 0.12                 ## metres: never displace a bone's tail further than this
const GROUND_Y := -0.01                ## the floor in skeleton space (feet on the origin); the engine's plane projected a sinking hem in one tick

var _sk: Skeleton3D
var _hips := -1
## capsule colliders: bone index, radius, half length of the segment along the bone's Y (0: a sphere), centre offset along Y
var _cb := PackedInt32Array()
var _cr := PackedFloat32Array()
var _ch := PackedFloat32Array()
var _co := PackedFloat32Array()
var _cname: Array[StringName] = []
## cloth bones in parent-first order: bone index, length, thickness, mask of colliders it meets
var _bone := PackedInt32Array()
var _len := PackedFloat32Array()
var _thick := PackedFloat32Array()
var _mask: Array[PackedInt32Array] = []
var _ground := PackedByteArray()        ## 1: this bone also meets the floor
var _c0 := PackedVector3Array()        ## scratch, a frame: each collider capsule's start and axis vector (once per capsule, not per cloth bone)
var _cs := PackedVector3Array()
var _x := PackedVector3Array()         ## smoothed push per cloth bone (skeleton space)
var _v := PackedVector3Array()
var max_pen := 0.0                     ## largest penetration seen (m) before the push, and the largest push applied: for the review scene
var max_shift := 0.0
var cost_usec := 0                      ## total time spent here and the number of updates (the review scene prints the mean)
var updates := 0
var max_resid := 0.0                    ## the deepest bit still inside after the soft push (a moving leg is met a few frames late)


## A bone's rest position in the skeleton's space (zero when the bone is missing).
static func _rest_at(sk: Skeleton3D, n: String) -> Vector3:
	var i := sk.find_bone(n)
	return sk.get_bone_global_rest(i).origin if i >= 0 else Vector3.ZERO


## Body capsules from the skeleton's rest pose: radii and lengths follow the limb lengths and the shoulder and hip widths.
static func body_colliders(sk: Skeleton3D) -> Array:
	var out: Array = []                # [bone name, radius, half length, offset along the bone]
	var hip_w: float = _rest_at(sk, "LeftUpperLeg").distance_to(_rest_at(sk, "RightUpperLeg"))
	var sh_w: float = _rest_at(sk, "LeftUpperArm").distance_to(_rest_at(sk, "RightUpperArm"))
	var ul: float = _rest_at(sk, "LeftUpperLeg").distance_to(_rest_at(sk, "LeftLowerLeg"))
	var ll: float = _rest_at(sk, "LeftLowerLeg").distance_to(_rest_at(sk, "LeftFoot"))
	var ua: float = _rest_at(sk, "LeftUpperArm").distance_to(_rest_at(sk, "LeftLowerArm"))
	var hips_len: float = _rest_at(sk, "Hips").distance_to(_rest_at(sk, "Spine"))
	var spine_len: float = _rest_at(sk, "Spine").distance_to(_rest_at(sk, "Chest"))
	var chest_len: float = _rest_at(sk, "Chest").distance_to(_rest_at(sk, "UpperChest"))
	var head_len: float = _rest_at(sk, "Head").distance_to(_rest_at(sk, "Neck")) + 0.1
	out.append(["Hips", 0.62 * hip_w, 0.0, 0.5 * hips_len])
	out.append(["Spine", 0.30 * sh_w, 0.5 * spine_len, 0.5 * spine_len])
	out.append(["Chest", 0.36 * sh_w, 0.5 * chest_len, 0.5 * chest_len])
	for s in ["Left", "Right"]:
		out.append([s + "UpperLeg", 0.19 * ul, 0.5 * ul - 0.19 * ul, 0.5 * ul])
		out.append([s + "LowerLeg", 0.15 * ll, 0.5 * ll - 0.15 * ll, 0.5 * ll])
		out.append([s + "UpperArm", 0.16 * ua, 0.5 * ua - 0.16 * ua, 0.5 * ua])
	out.append(["Head", 0.55 * head_len, 0.0, 0.5 * head_len])
	return out


## Wire the modifier under `sk` (after the spring simulator, so it runs after it). `chains`: [[bone names root..tip], thickness, [collider bone names]].
func setup(sk: Skeleton3D, colliders: Array, chains: Array) -> void:
	_sk = sk
	_hips = sk.find_bone("Hips")
	for c: Array in colliders:
		var bi := sk.find_bone(c[0])
		if bi < 0:
			continue
		_cb.append(bi)
		_cr.append(float(c[1]))
		_ch.append(maxf(float(c[2]), 0.0))
		_co.append(float(c[3]))
		_cname.append(StringName(c[0]))
	for ch: Array in chains:
		var names: Array = ch[0]
		var mask := PackedInt32Array()
		for i in _cname.size():
			if (ch[2] as Array).has(String(_cname[i])):
				mask.append(i)
		for k in names.size():
			var bi := sk.find_bone(names[k])
			if bi < 0:
				continue
			var ln := 0.0
			if k + 1 < names.size() and sk.find_bone(names[k + 1]) >= 0:
				ln = sk.get_bone_rest(sk.find_bone(names[k + 1])).origin.length()
			elif k > 0:
				ln = sk.get_bone_rest(bi).origin.length()           # the last bone: as long as its own offset from the parent
			else:
				ln = 0.15
			_bone.append(bi)
			_len.append(ln)
			_thick.append(float(ch[1]))
			_mask.append(mask)
			_ground.append(1 if (ch[2] as Array).has("ground") else 0)
	_x.resize(_bone.size())
	_v.resize(_bone.size())


func _process_modification_with_delta(delta: float) -> void:
	if _sk == null or delta <= 0.0:
		return
	var t0 := Time.get_ticks_usec()
	var dt := minf(delta, 1.0 / 20.0)
	var e := exp(-OMEGA * dt)
	var hp := _sk.get_bone_global_pose(_hips).origin if _hips >= 0 else Vector3.ZERO
	var nco := _cb.size()
	if _c0.size() != nco:
		_c0.resize(nco)
		_cs.resize(nco)
	for ci in nco:
		var cg := _sk.get_bone_global_pose(_cb[ci])
		var cy := cg.basis.y.normalized()
		_c0[ci] = cg.origin + cy * (_co[ci] - _ch[ci])
		_cs[ci] = cy * (2.0 * _ch[ci])
	for n in _bone.size():
		var bi := _bone[n]
		var g := _sk.get_bone_global_pose(bi)
		var head := g.origin
		var ax := g.basis.y.normalized()
		var tail := head + ax * _len[n]
		var mid := head + ax * (_len[n] * 0.5)
		var push := Vector3.ZERO
		var best := 0.0
		for ci: int in _mask[n]:
			var c0 := _c0[ci]
			var seg := _cs[ci]
			for k in 2:
				var p: Vector3 = tail if k == 0 else mid
				var t := 0.0
				var sl := seg.length_squared()
				if sl > 1e-8:
					t = clampf((p - c0).dot(seg) / sl, 0.0, 1.0)
				var d := p - (c0 + seg * t)
				var dl := d.length()
				var pen := _cr[ci] + _thick[n] - dl
				if pen > best and dl > 1e-5:
					best = pen
					push = d / dl * pen
		if _ground[n] == 1:
			for k in 2:
				var gy: float = (tail if k == 0 else mid).y
				var gp := GROUND_Y + _thick[n] - gy
				if gp > best:
					best = gp
					var out := Vector3(head.x - hp.x, 0.0, head.z - hp.z)       # up and outward: a hem lying on the floor curls away from the body
					push = (Vector3.UP + (out.normalized() if out.length_squared() > 1e-8 else Vector3.ZERO)) * gp
		max_pen = maxf(max_pen, best)
		if push.length() > MAX_PUSH:
			push = push.normalized() * MAX_PUSH
		# critically damped follow of the target push (closed form, stable at any dt)
		var y := _x[n] - push
		var tmp := (_v[n] + OMEGA * y) * dt
		_x[n] = (y + tmp) * e + push
		_v[n] = (_v[n] - OMEGA * tmp) * e
		var shift := _x[n]
		max_shift = maxf(max_shift, shift.length())
		if best > 0.0 and push.length_squared() > 1e-10:
			max_resid = maxf(max_resid, best - shift.dot(push.normalized()))
		if shift.length_squared() < 1e-10:
			continue
		# turn the bone so its tail moves by the part of the push that is across the bone
		var want := (ax * _len[n] + shift - ax * shift.dot(ax)).normalized()
		var rot := Quaternion(ax, want)
		var par := _sk.get_bone_parent(bi)
		var pb := _sk.get_bone_global_pose(par).basis if par >= 0 else Basis.IDENTITY
		var nb := Basis(rot) * g.basis
		_sk.set_bone_pose_rotation(bi, (pb.inverse() * nb).get_rotation_quaternion())
	cost_usec += Time.get_ticks_usec() - t0
	updates += 1
