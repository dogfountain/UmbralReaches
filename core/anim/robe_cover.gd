extends SkeletonModifier3D
## The robe moved by the legs (Luke, 25-26 Nov: "the trailing leg pokes out of the clothing mid-stride", "The front leg phases
## through the robe, it doesn't push it out of the way", "No clipping, only the body moving the robe"). A long robe hangs from the
## hips on spring chains (Cloth_robe_<k>_<seg>, core/anim/cloth_springs.gd); the springs meet the legs only through soft capsules
## at the chains' own bones (core/anim/cloth_collide.gd), and the chain line hangs 3-6 cm outside the cloth it carries, so a
## knee went through the front panel and a heel through the back. Run after the springs and the soft collision, this turns each
## panel's segments outward, root first, just far enough that the legs' capsules (core/anim/cloth_body.gd: thighs, knees, shins,
## heels, feet, fitted to his trousers and boots) stay inside the CLOTH: each chain's clearance is the leg's own radius plus how far
## the coat's inner face hangs inside the chain there (measured on the coat at rest) plus a lining. Every panel does it, the
## front ones included: a striding knee carries the front of the coat forward and up over the thigh, and the cloth below the knee
## hangs from it (each joint keeps only part of the turn above it: wool drapes, it is not a board); a heel kicked back carries the
## back hem out over the boot (the back chains also cover a heel or toe a little below their hem). A leg near the split between
## two chains pushes both (the coat's own weights say which chains carry the cloth at each angle round him).
## Out at once (the leg is never let through) on a soft maximum (no corner when a leg starts to touch); back with weight: each
## segment's lift falls back on a damped spring carrying the speed the leg gave it (no snap). The springs' own state is untouched.
## core/anim/cloth_body.gd then pushes every drawn vertex out of the body on the GPU (the last step): this keeps the garment's
## shape right so that push is a few millimetres, not a tent. Built by ClothSprings.attach when the skeleton has robe chains and
## legs. No allocations after setup.
## No class_name (project rule): const RobeCover := preload("res://core/anim/robe_cover.gd")

const ClothBody := preload("res://core/anim/cloth_body.gd")

const LINING := 0.005                   ## m: and a lining (the bones keep the cloth this clear of the leg's axis plus...
const RHO := 0.35                       ## ...this share of its radius: the rest of the leg presses INTO the cloth, which the GPU push
                                        ## (core/anim/cloth_body.gd) wraps round it: a knee outlined in the wool, not a coat held off
                                        ## the legs like a bell
const MAX_SWING := 2.8                  ## rad: the most a panel is turned out from hanging (a knee tucked to the chest in a roll)
const COUPLE := 0.3                     ## how far each robe bone is drawn toward its two neighbours' turn (the cloth between two
                                        ## chains is one piece: chains swinging apart stretched the skin between them)
const BEND := 0.35                      ## rad: the sharpest fold the springs' coupling allows at a joint down a robe chain
const SPREAD := 1.0                     ## the neighbours' share in a chain's lift (a smooth field round the skirt, see step 2)
const OWN := 0.8                        ## a chain never lifts less than this of what its own legs ask (the GPU push does the rest)
const FOLD_LIM := 0.3                   ## rad: the sharpest fold the drape makes at a joint down a chain
const KEEP_FRONT := 0.15                ## the share of the lift above a joint the cloth below keeps: the front drapes over the knee,
const KEEP_BACK := 0.85                 ## the back swings out over a heel nearly as one panel
const HEM_REACH := 0.06                 ## m below its hem where a back chain still covers a heel or toe kicked up behind
const W_FULL := 0.4                     ## a chain carrying this share of the cloth at a leg point's angle must clear it fully, one
const W_SOME := 0.15                    ## carrying less than this not at all (that cloth is its neighbours'; the GPU push does the rest)
const OMEGA := 7.5                      ## rad/s: the lift falls back on this spring (heavy wool: about half a second)
const ZETA := 0.85
const SOFT := 0.04                      ## rad: the width of the soft maximum

var _seg := []                           ## per chain: its bones root down (PackedInt32Array)
var _rest_q: Array[Quaternion] = []      ## each of those bones' rest rotation, chain by chain, segment by segment
var _q: Array[Quaternion] = []           ## scratch: their parent-space turn this frame
var _split := -1                         ## the pair (k, k+1 mod n) that is the coat's front split: never coupled
var _base := PackedInt32Array()          ## per chain: the index of its first segment in the per-segment arrays
var _ldir := PackedVector3Array()        ## per segment: the bone's direction down the chain, in its own frame, and its length
var _len := PackedFloat32Array()
var _drop := PackedFloat32Array()        ## per segment: how far below the chain's root its head hangs at rest (m)
var _inset := PackedFloat32Array()       ## per segment and at the hem (n + 1 per chain): how far the coat's inner face is inside the
                                         ## chain line at that joint, at rest (m; negative where the cloth hangs outside it)
var _wt := PackedFloat32Array()          ## per chain x ANG bins: the share of the coat each chain carries at that angle round him
var _back := PackedFloat32Array()        ## per chain: how much it faces behind (0 front .. 1 back), at rest
var _sw := PackedFloat32Array()          ## per segment: the lift applied (rad, beyond the springs' pose and the drape), its speed
var _sv := PackedFloat32Array()
var _tg := PackedFloat32Array()          ## scratch: per segment, the lift wanted this frame
var _cf := PackedFloat32Array()          ## scratch: per segment, the springs' swing taken out while the body tumbles
var _rest_gq: Array[Quaternion] = []   ## per segment: its global turn at rest (a tumbling body eases the panels toward it)
var _rneed := PackedFloat32Array()       ## per segment: what the cover would ask of the garment at rest (subtracted: the cut is neutral)
var _rest_mode := false
var _gq: Array[Quaternion] = []          ## scratch: per segment, its global turn as the springs left it
var _lb := PackedInt32Array()            ## leg capsules: bone, both ends in its rest frame, radius
var _la := PackedVector3Array()
var _lz := PackedVector3Array()
var _lr := PackedFloat32Array()
var _pts := PackedVector3Array()         ## scratch: this frame's leg points, their radius, their angle bin
var _prad := PackedFloat32Array()
var _pbin := PackedInt32Array()
var _wk := PackedFloat32Array()          ## scratch: per leg point, the share of the coat the chain being solved carries there (once a chain, not once a segment)
var _hips := -1
var _calm := 0.0                         ## 0..1: how far the springs' swing is faded out (the hips turning fast)
var _hq_prev := Quaternion.IDENTITY
var _hips_rest_q := Quaternion.IDENTITY

const ANG := 72
const IST := 8                           ## stride of _inset per chain (its joints and the hem)
const SAMPLES := {"UpperLeg": [0.3, 0.55, 0.8, 1.0], "LowerLeg": [0.0, 0.33, 0.66, 1.0], "Foot": [0.0, 0.5, 1.0], "Toes": [1.0]}

## The robe's skin without the legs (call once on the instanced model, before anything duplicates its meshes): a robe vertex
## weighted partly to a thigh or a shin is pulled toward the leg while the panel it hangs from swings out over it (the
## springs, this modifier), and the skin between them stretched (the review's --stretch: knees and hem edges +100% and more in
## a walk). The leg's share goes to the robe chain that vertex already follows most (or the hips), so the panel carries it.
## Meshes named in `parts` (LODs included); returns the number of vertices changed.
static func unweight_legs(model: Node, parts: PackedStringArray) -> int:
	var changed := 0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var hit := false
		for part in parts:
			if String(mi.name).begins_with(part):
				hit = true
		if not hit or mi.skin == null or not (mi.mesh is ArrayMesh):
			continue
		var sk := mi.skin
		var leg := PackedByteArray()
		var robe := PackedByteArray()
		var hips := -1
		for b in sk.get_bind_count():
			var bn := String(sk.get_bind_name(b))
			leg.append(1 if bn.ends_with("UpperLeg") or bn.ends_with("LowerLeg") or bn.ends_with("Foot") or bn.ends_with("Toes") else 0)
			robe.append(1 if bn.begins_with("Cloth_robe") else 0)
			if bn == "Hips":
				hips = b
		var src := mi.mesh as ArrayMesh
		var dst := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var per := bo.size() / maxi(n, 1)
			if per > 0:
				for i in n:
					var lw := 0.0
					var best := -1
					var bw := 0.0
					var other := -1
					var ow := 0.0
					for k in per:
						var j := i * per + k
						if we[j] <= 0.0:
							continue
						if leg[bo[j]] == 1:
							lw += we[j]
						elif robe[bo[j]] == 1 and we[j] > bw:
							best = k
							bw = we[j]
						elif we[j] > ow:
							other = k
							ow = we[j]
					if lw <= 0.0:
						continue
					var to := best if best >= 0 else other
					for k in per:
						var j := i * per + k
						if we[j] > 0.0 and leg[bo[j]] == 1:
							we[j] = 0.0
					if to >= 0:
						we[i * per + to] += lw
					elif hips >= 0:
						for k in per:                       # a vertex on the legs alone: onto the hips
							if we[i * per + k] <= 0.0:
								bo[i * per + k] = hips
								we[i * per + k] = lw
								break
					changed += 1
				arr[Mesh.ARRAY_BONES] = bo
				arr[Mesh.ARRAY_WEIGHTS] = we
			dst.add_surface_from_arrays(src.surface_get_primitive_type(si), arr, [], {}, src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			dst.surface_set_material(si, src.surface_get_material(si))
			dst.surface_set_name(si, src.surface_get_name(si))
		mi.mesh = dst
	return changed


## The robe's chains as one piece of cloth: each bone's turn (from its rest, in its parent's space, as the springs left it) is
## drawn COUPLE of the way toward the mean of its two neighbours' (the front split excepted), so neighbouring panels cannot
## swing far apart and stretch the skin they share. Root bones share the hips as parent; deeper ones compare like for like.
func _couple(sk: Skeleton3D) -> void:
	var n := _seg.size()
	var i := 0
	var base := PackedInt32Array()
	for c in n:
		base.append(i)
		var bones: PackedInt32Array = _seg[c]
		for s in bones.size():
			_q[i] = sk.get_bone_pose_rotation(bones[s]) * _rest_q[i].inverse()
			i += 1
	for c in n:
		var bones: PackedInt32Array = _seg[c]
		var l := (c - 1 + n) % n
		var r := (c + 1) % n
		var use_l := l != _split
		var use_r := c != _split
		if not use_l and not use_r:
			continue
		for s in bones.size():
			var own := _q[base[c] + s]
			var acc := Quaternion(0.0, 0.0, 0.0, 0.0)
			var cnt := 0
			for side in [l, r]:
				if (side == l and not use_l) or (side == r and not use_r):
					continue
				var nb: PackedInt32Array = _seg[side]
				if s >= nb.size():
					continue
				var q := _q[base[side] + s]
				if q.dot(own) < 0.0:
					q = -q
				acc = Quaternion(acc.x + q.x, acc.y + q.y, acc.z + q.z, acc.w + q.w)
				cnt += 1
			if cnt == 0:
				continue
			var mean := acc.normalized()
			var d := own.slerp(mean, COUPLE)
			if s > 0 and d.get_angle() > BEND:            # a fold no sharper than BEND at a joint down the chain: the skin
				d = Quaternion.IDENTITY.slerp(d, BEND / d.get_angle())   # over a sharp one stretched like an elbow's
			sk.set_bone_pose_rotation(bones[s], (d * _rest_q[base[c] + s]).normalized())




func setup(sk: Skeleton3D) -> bool:
	_hips = sk.find_bone("Hips")
	if _hips < 0:
		return false
	_hips_rest_q = sk.get_bone_global_rest(_hips).basis.get_rotation_quaternion()
	var c := 0
	while sk.find_bone("Cloth_robe_%d_0" % c) >= 0 and sk.find_bone("Cloth_robe_%d_1" % c) >= 0:
		var bones := PackedInt32Array()
		var s := 0
		while sk.find_bone("Cloth_robe_%d_%d" % [c, s]) >= 0:
			var b := sk.find_bone("Cloth_robe_%d_%d" % [c, s])
			bones.append(b)
			_rest_q.append(sk.get_bone_rest(b).basis.get_rotation_quaternion())
			_q.append(Quaternion.IDENTITY)
			s += 1
		_seg.append(bones)
		c += 1
	if _seg.is_empty():
		return false
	# the legs: the body's capsules (fitted to his trousers and boots where the model's owner asked for the fit)
	for cap: Array in ClothBody.capsules(sk, sk.has_meta(&"cloth_push_pads")):
		var nm := String(cap[0])
		for k: String in SAMPLES:
			if nm.ends_with(k) and (nm.begins_with("Left") or nm.begins_with("Right")):
				var bi := sk.find_bone(nm)
				var inv := sk.get_bone_global_rest(bi).affine_inverse()
				for t: float in SAMPLES[k]:
					_lb.append(bi)
					_la.append(inv * (cap[1] as Vector3))
					_lz.append(inv * (cap[2] as Vector3))
					_lr.append(float(cap[3]))
					_prad.append(t)            # the point's place along its capsule
	if _lb.is_empty():
		return false
	_pts.resize(_lb.size())
	_pbin.resize(_lb.size())
	# the chains at rest: each segment's direction and length, how far below the root it hangs
	var o := sk.get_bone_global_rest(_hips).origin
	for ci in _seg.size():
		var bones: PackedInt32Array = _seg[ci]
		_base.append(_ldir.size())
		var top := sk.get_bone_global_rest(bones[0]).origin
		for s in bones.size():
			var b := bones[s]
			var off: Vector3
			if s + 1 < bones.size():
				off = sk.get_bone_rest(bones[s + 1]).origin
			else:
				off = _rest_q[_ldir.size()].inverse() * sk.get_bone_rest(b).origin       # the springs' extended end (from the parent)
			_ldir.append(off.normalized())
			_len.append(off.length())
			_drop.append(top.y - sk.get_bone_global_rest(b).origin.y)
		var r0 := top - o
		_back.append(smoothstep(0.0, 0.8, -r0.z / maxf(Vector2(r0.x, r0.z).length(), 0.001)))
	var n := _ldir.size()
	_sw.resize(n)
	_sw.fill(0.0)
	_sv.resize(n)
	_sv.fill(0.0)
	_tg.resize(n)
	_cf.resize(n)
	_cf.fill(0.0)
	_gq.resize(n)
	# the front split (a coat of twelve or more chains is cut open there, its two sides skinned apart): the neighbouring pair
	# straddling the front, never coupled nor sharing a lift
	_split = -1
	if _seg.size() >= 12:
		var best := -INF
		var hz := sk.get_bone_global_rest(_hips).origin
		for ci in _seg.size():
			var a := sk.get_bone_global_rest((_seg[ci] as PackedInt32Array)[0]).origin - hz
			var b := sk.get_bone_global_rest((_seg[(ci + 1) % _seg.size()] as PackedInt32Array)[0]).origin - hz
			if signf(a.x) != signf(b.x) and a.z + b.z > best:
				best = a.z + b.z
				_split = ci
	_rneed.resize(n)
	for ci in _seg.size():
		for b: int in _seg[ci]:
			_rest_gq.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion())
	_rneed.fill(0.0)
	_geometry(sk)
	_rest_mode = true                    # the rest pass: what the garment as cut would be asked (see _rneed)
	_step(sk, 0.0)
	_rest_mode = false
	return true


## The coat at rest, measured once per skeleton (kept on it: a level-of-detail switch rebuilds this node): which chains carry the
## cloth at each angle round him (the coat's own weights), and how far its inner face hangs inside each chain at each joint.
## Without the coat mesh (or for a model whose owner did not ask for it): neighbouring chains share by angle, a 4 cm inset.
func _geometry(sk: Skeleton3D) -> void:
	var nc := _seg.size()
	var o := sk.get_bone_global_rest(_hips).origin
	var key := &"robe_cover_geo"
	if sk.has_meta(key):
		var geo: Array = sk.get_meta(key)
		_wt = geo[0]
		_inset = geo[1]
		return
	var phi := PackedFloat32Array()
	for ci in nc:
		var r0 := sk.get_bone_global_rest((_seg[ci] as PackedInt32Array)[0]).origin - o
		phi.append(atan2(r0.x, r0.z))
	# the joints' rest points, the hem's at the end of each chain
	var joints: Array = []
	for ci in nc:
		var bones: PackedInt32Array = _seg[ci]
		var js := PackedVector3Array()
		for s in bones.size():
			js.append(sk.get_bone_global_rest(bones[s]).origin)
		var last := sk.get_bone_global_rest(bones[bones.size() - 1])
		var i := _base[ci] + bones.size() - 1
		js.append(last.origin + last.basis.get_rotation_quaternion() * _ldir[i] * _len[i])
		joints.append(js)
	_wt.resize(nc * ANG)
	_wt.fill(0.0)
	_inset.resize(nc * IST)
	_inset.fill(0.04)
	var tot := PackedFloat32Array()
	tot.resize(ANG)
	tot.fill(0.0)
	var coat: MeshInstance3D = null
	if sk.has_meta(&"cloth_push_pads"):
		var most := 0
		for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
			if mi.skin == null or String(mi.name).contains("_LOD"):
				continue
			var k := 0
			for b in mi.skin.get_bind_count():
				if String(mi.skin.get_bind_name(b)).begins_with("Cloth_robe"):
					k += 1
			if String(mi.name).contains("Coat"):            # (every garment's skin lists every bone: the coat by its name first)
				k += 100000
			if k > most:
				most = k
				coat = mi
	var inner: Array = []                   # per chain, per joint: the smallest radius of the cloth near it (plain Arrays: a
	for ci in nc:                           # packed array taken out of an Array is a copy)
		var a: Array = []
		a.resize((joints[ci] as PackedVector3Array).size())
		a.fill(INF)
		inner.append(a)
	if coat != null:
		var arr := coat.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / maxi(v.size(), 1)
		var chain := PackedInt32Array()
		var mt: Array[Transform3D] = []
		for b in coat.skin.get_bind_count():
			var bn := String(coat.skin.get_bind_name(b))
			var bi := sk.find_bone(bn)
			chain.append(int(bn.get_slice("_", 2)) if bn.begins_with("Cloth_robe") else -1)
			mt.append(sk.get_bone_global_rest(bi) * coat.skin.get_bind_pose(b) if bi >= 0 else Transform3D.IDENTITY)
		var cw := PackedFloat32Array()
		cw.resize(nc)
		for i in v.size():
			var p := Vector3.ZERO
			cw.fill(0.0)
			var rw := 0.0
			for k in per:
				var w := we[i * per + k]
				if w > 0.0:
					p += (mt[bo[i * per + k]] * v[i]) * w
					var ch := chain[bo[i * per + k]]
					if ch >= 0 and ch < nc:
						cw[ch] += w
						rw += w
			var d := p - o
			var f := atan2(d.x, d.z)
			var r := Vector2(d.x, d.z).length()
			if rw > 0.3 and d.y < -0.1:
				var bin := int(floor((f + PI) / TAU * ANG)) % ANG
				for ch in nc:
					_wt[ch * ANG + bin] += cw[ch]
				tot[bin] += rw
			for ch in nc:
				if absf(angle_difference(f, phi[ch])) > 0.15:
					continue
				var js: PackedVector3Array = joints[ch]
				for j in js.size():
					if absf(p.y - js[j].y) < (0.04 if j + 1 < js.size() else 0.07):
						inner[ch][j] = minf(inner[ch][j], r)
	for bin in ANG:
		var f := (float(bin) + 0.5) / ANG * TAU - PI
		if tot[bin] < 0.5:                   # no cloth measured there: neighbouring chains share by angle
			tot[bin] = 0.0
			for ch in nc:
				_wt[ch * ANG + bin] = exp(-pow(angle_difference(f, phi[ch]) / 0.5, 2.0))
				tot[bin] += _wt[ch * ANG + bin]
		for ch in nc:
			_wt[ch * ANG + bin] /= maxf(tot[bin], 1e-6)
	for ch in nc:
		var js: PackedVector3Array = joints[ch]
		for j in js.size():
			var rin: float = inner[ch][j]
			if rin < INF:
				_inset[ch * IST + j] = Vector2(js[j].x - o.x, js[j].z - o.z).length() - rin
	sk.set_meta(key, [_wt, _inset])


## The inset (m) of chain `c`'s cloth at `drop` metres below its root (linear between its joints, the hem's at the end).
func _inset_at(c: int, drop: float) -> float:
	var bones: PackedInt32Array = _seg[c]
	var n := bones.size()
	var b0 := _base[c]
	var prev_d := 0.0
	var prev_i := _inset[c * IST]
	for j in range(1, n + 1):
		var dj: float
		if j < n:
			dj = _drop[b0 + j]
		else:
			dj = _drop[b0 + n - 1] + _len[b0 + n - 1]
		var ij := _inset[c * IST + mini(j, IST - 1)]
		if drop <= dj:
			return lerpf(prev_i, ij, clampf((drop - prev_d) / maxf(dj - prev_d, 0.001), 0.0, 1.0))
		prev_d = dj
		prev_i = ij
	return prev_i


func _process_modification_with_delta(delta: float) -> void:
	_step(get_skeleton(), delta)


## A bone's global pose as drawn, or at rest (the rest pass of setup: what the cover would ask of the garment as it was cut).
func _gp(sk: Skeleton3D, b: int) -> Transform3D:
	return sk.get_bone_global_rest(b) if _rest_mode else sk.get_bone_global_pose(b)


func _step(sk: Skeleton3D, delta: float) -> void:
	if sk == null or _seg.is_empty():
		return
	var dt := clampf(delta, 0.0, 1.0 / 30.0)
	if not _rest_mode:
		_couple(sk)
	var hp := _gp(sk, _hips)
	var hq := hp.basis.get_rotation_quaternion() * _hips_rest_q.inverse()
	# a tumbling body (a roll, a hard fall): the springs fling the panels anywhere round the hips (they are simulated about them),
	# and a panel thrown up off the legs left them bare; while the hips turn fast the panels are held round him as they hang
	# (the springs' swing faded out, in about 0.1 s, given back over half a second), the legs still lifting them
	if dt > 0.0:
		var spin := (hq * _hq_prev.inverse()).get_angle() / dt
		var want := smoothstep(4.0, 9.0, spin)
		_calm = lerpf(_calm, want, 1.0 - exp(-(12.0 if want > _calm else 2.2) * dt))
	_hq_prev = hq
	var up := hq * Vector3.UP
	var fw := hq * Vector3(0, 0, 1)               # the model faces +z in its own space
	var rt := up.cross(fw).normalized()
	var o := hp.origin
	var down := -up
	# the legs as drawn: points along each capsule, their radius, the angle round him they are at
	for i in _lb.size():
		var g := _gp(sk, _lb[i])
		var p := (g * _la[i]).lerp(g * _lz[i], _prad[i])
		_pts[i] = p
		var d := p - o
		_pbin[i] = int(floor((atan2(d.dot(rt), d.dot(fw)) + PI) / TAU * ANG)) % ANG
	var nc := _seg.size()
	# 1. each chain's wanted lift per segment, root down, in the chain's own plane (its radius out from him, and down him)
	for c in nc:
		var bones: PackedInt32Array = _seg[c]
		var b0 := _base[c]
		var j0 := _gp(sk, bones[0]).origin
		var radv := j0 - o
		radv -= up * radv.dot(up)
		if radv.length_squared() < 1e-6:
			continue
		var rad := radv.normalized()
		var keep := lerpf(KEEP_FRONT, KEEP_BACK, _back[c])
		var hx := 0.0
		var hy := 0.0
		var ext := 0.0
		if _wk.size() != _pts.size():
			_wk.resize(_pts.size())
		for k in _pts.size():
			_wk[k] = smoothstep(W_SOME, W_FULL, _wt[c * ANG + _pbin[k]])
		for s in bones.size():
			var i := b0 + s
			var gq := _gp(sk, bones[s]).basis.get_rotation_quaternion()
			if _calm > 0.001:                # a tumbling body: the springs' swing (any way, sideways too) eased toward hanging as cut
				gq = gq.slerp(hq * _rest_gq[i], _calm)
			_gq[i] = gq
			var dv := gq * _ldir[i]
			var dr := dv.dot(rad)
			var dd := dv.dot(down)
			var cur := atan2(dr, dd)
			var l := _len[i] * sqrt(dr * dr + dd * dd)
			# the segment keeps part of the turn above it, never folding sharper than FOLD_LIM against it (linear skin over a
			# sharp fold stretched like an elbow's)
			_cf[i] = 0.0
			var base := cur + _cf[i] + maxf(keep * ext, ext - FOLD_LIM)
			var reach := l * maxf(cos(base), 0.15)
			if s == bones.size() - 1:
				reach += HEM_REACH * _back[c]
			var need := -INF
			for k in _pts.size():
				var w := _wk[k]
				if w < 0.02:
					continue
				var v := _pts[k] - j0
				var py := v.dot(down)
				var dy := py - hy
				if dy < (-0.6 if s == 0 else 0.01) or dy > reach:     # (a thigh raised to the waist or a knee tucked to the chest in a roll)
					continue
				var vx := v.dot(rad) - hx
				# the point inside the panel by the clearance, measured ACROSS the panel (not level: a panel lifted over a thigh
				# raised to the waist lies above it, its cloth hanging under the chain toward the thigh): the panel's outward
				# normal at a turn t is (cos t, -sin t), so (vx, dy).(cos t, -sin t) <= -clear gives t >= acos(-clear / R) - phi
				var clear := RHO * _lr[k] + _inset_at(c, py) + LINING
				var rr := sqrt(vx * vx + dy * dy)
				if rr <= clear + 0.005:
					continue
				var tq := acos(clampf(-clear / rr, -1.0, 1.0)) - atan2(dy, vx)
				need = maxf(need, (tq - base) * w)
			# only what a move asks beyond the garment as it hangs at rest (where the cut already lies on the trousers, that is
			# the cut, not a leg pushing): without this every panel stood out at rest and the skirt stretched round its hem
			if _rest_mode:
				_rneed[i] = maxf(need, 0.0)
			elif need > -INF:
				need -= _rneed[i]
			var lift := 0.0
			if need > -INF:
				lift = minf(0.5 * (need + sqrt(need * need + SOFT * SOFT)), maxf(MAX_SWING - base, 0.0))     # (a panel the springs threw in under a leg may come back further)
			_tg[i] = lift
			var t := base + lift
			hx += l * sin(t)
			hy += l * cos(t)
			ext = t - cur
	if _rest_mode:
		return
	# 2. a lifted panel takes its neighbours along (the skin between them is not torn apart); 3. out at once, back with weight
	for c in nc:
		var bones: PackedInt32Array = _seg[c]
		var cl: int = (c - 1 + nc) % nc
		var cr: int = (c + 1) % nc
		for s in bones.size():
			var i := _base[c] + s
			# the lift shared smoothly with the neighbouring chains (one piece of cloth: a lone lifted chain sheared the skin
			# between them), never across the front split, and never below OWN of what this chain's own legs ask
			var tl := _tg[_base[cl] + s] if s < (_seg[cl] as PackedInt32Array).size() and cl != _split else _tg[i]
			var tr := _tg[_base[cr] + s] if s < (_seg[cr] as PackedInt32Array).size() and c != _split else _tg[i]
			var t := maxf(OWN * _tg[i], 0.5 * _tg[i] + SPREAD * 0.5 * (tl + tr))
			if t >= _sw[i]:
				_sv[i] = minf(0.5 * (t - _sw[i]) / maxf(dt, 0.001), 2.5) if dt > 0.0 else 0.0
				_sw[i] = t
			elif dt > 0.0:
				var a := -OMEGA * OMEGA * (_sw[i] - t) - 2.0 * ZETA * OMEGA * _sv[i]
				_sv[i] += a * dt
				_sw[i] += _sv[i] * dt
				if _sw[i] < t:
					_sw[i] = t
					_sv[i] = maxf(_sv[i], 0.0)
	# 4. the turns, root down: each segment keeps part of the lift above it and adds its own
	var hips_q := hp.basis.get_rotation_quaternion()
	for c in nc:
		var bones: PackedInt32Array = _seg[c]
		var b0 := _base[c]
		var any := false
		for s in bones.size():
			if _sw[b0 + s] > 0.0005 or _calm > 0.001:
				any = true
		if not any:
			continue
		var radv := sk.get_bone_global_pose(bones[0]).origin - o
		radv -= up * radv.dot(up)
		if radv.length_squared() < 1e-6:
			continue
		var ax := down.cross(radv.normalized()).normalized()
		var keep := lerpf(KEEP_FRONT, KEEP_BACK, _back[c])
		var par := sk.get_bone_parent(bones[0])
		var pq := sk.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 and par != _hips else hips_q
		var e := 0.0
		for s in bones.size():
			var i := b0 + s
			e = maxf(keep * e, e - FOLD_LIM) + _sw[i] + _cf[i]
			var nq := Quaternion(ax, e) * _gq[i]
			sk.set_bone_pose_rotation(bones[s], (pq.inverse() * nq).normalized())
			pq = nq
