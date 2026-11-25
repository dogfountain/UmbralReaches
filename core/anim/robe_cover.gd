extends SkeletonModifier3D
## The robe kept over the legs (Luke, 25 Nov: "the trailing leg pokes out of the clothing mid-stride"). A long robe hangs from
## the hips on spring chains (Cloth_robe_<k>_<seg>, core/anim/cloth_springs.gd) that meet the legs only through soft capsules
## at the chains' own bones (core/anim/cloth_collide.gd): the skin between two chains has no collider, and a trailing shin went
## through the back panel. Run after the springs and the soft collision, this swings each panel about its root, outward, just
## far enough that the knee, the mid-shin and the ankle of any leg under it stay CLEAR inside it, as the pose is drawn (foot
## IK and holds included). The springs' own state is untouched, so when the leg comes forward the panel eases back to where
## they hold it. A soft maximum (no corner where a leg starts to touch) and an eased swing (no kick from the swing itself).
## Built by ClothSprings.attach when the skeleton has robe chains and legs. No allocations after setup.
## No class_name (project rule): const RobeCover := preload("res://core/anim/robe_cover.gd")

const FRONT := 0.35                     ## the front panels follow a striding or lifted knee this far (the coat is closed there now)
const BACK_ROOM := 0.07                 ## m: how far the back hem hangs out beyond its chains (wanderer_clothfix.py flared it)
const CLEAR := 0.06                     ## m: the leg's own girth plus the robe's lining
const SPAN := 0.2                       ## m to either side of a panel where a leg still counts as under it
const MAX_SWING := 1.25                 ## rad (a running heel kick goes far back)
const COUPLE := 0.3                     ## how far each robe bone is drawn toward its two neighbours' turn (the cloth between two
                                        ## chains is one piece: chains swinging apart stretched the skin between them)
const FOLD := [0.55, 0.35, 0.25]         ## the share of a panel's swing at each joint down its chain (more than 1 in all: a lower
                                        ## joint turns a shorter length)
const BEND := 0.35                      ## rad: the sharpest fold allowed at a joint down a robe chain
const SPREAD := 0.6                     ## a panel swung out over a leg takes its neighbours along this far

var _root := PackedInt32Array()          ## each chain's root bone and its first child
var _child := PackedInt32Array()
var _legs := PackedInt32Array()          ## knee, ankle per leg
var _toes := PackedInt32Array()          ## the balls of the feet (a heel kicked up behind shows the boot's toe last)
var _sw := PackedFloat32Array()          ## the swing applied last frame, per chain (eased)
var _seg := []                           ## per chain: its bones root down (PackedInt32Array)
var _rest_q: Array[Quaternion] = []      ## each of those bones' rest rotation, chain by chain, segment by segment
var _q: Array[Quaternion] = []           ## scratch: their parent-space turn this frame
var _tgt := PackedFloat32Array()         ## scratch: each chain's wanted swing
var _split := -1                         ## the pair (k, k+1 mod n) that is the coat's front split: never coupled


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
	var k := 0
	while sk.find_bone("Cloth_robe_%d_0" % k) >= 0 and sk.find_bone("Cloth_robe_%d_1" % k) >= 0:
		_root.append(sk.find_bone("Cloth_robe_%d_0" % k))
		_child.append(sk.find_bone("Cloth_robe_%d_1" % k))
		k += 1
	for s in ["Left", "Right"]:
		var kn := sk.find_bone(s + "LowerLeg")
		var an := sk.find_bone(s + "Foot")
		if kn < 0 or an < 0:
			return false
		_legs.append(kn)
		_legs.append(an)
		_toes.append(sk.find_bone(s + "Toes"))
	_sw.resize(_root.size())
	_sw.fill(0.0)
	_tgt.resize(_root.size())
	var front := -INF
	for c in _root.size():
		var bones := PackedInt32Array()
		var s := 0
		while sk.find_bone("Cloth_robe_%d_%d" % [c, s]) >= 0:
			var b := sk.find_bone("Cloth_robe_%d_%d" % [c, s])
			bones.append(b)
			_rest_q.append(sk.get_bone_rest(b).basis.get_rotation_quaternion())
			_q.append(Quaternion.IDENTITY)
			s += 1
		_seg.append(bones)
		# the front split: the neighbouring pair whose midpoint is furthest forward (the model faces +z)
		var a := sk.get_bone_global_rest(_root[c]).origin
		var b2 := sk.get_bone_global_rest(_root[(c + 1) % _root.size()]).origin
		if (a.z + b2.z) * 0.5 > front and _root.size() > 2:
			front = (a.z + b2.z) * 0.5
			_split = c
	_split = -1       # the cloth pass closed the coat's front over the thighs: the two front chains move as one piece too
	return not _root.is_empty()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _root.is_empty():
		return
	var pts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for l in 2:
		var kn := sk.get_bone_global_pose(_legs[l * 2]).origin
		var an := sk.get_bone_global_pose(_legs[l * 2 + 1]).origin
		pts[l * 4] = kn
		pts[l * 4 + 1] = kn.lerp(an, 0.55)
		pts[l * 4 + 2] = an
		pts[l * 4 + 3] = sk.get_bone_global_pose(_toes[l]).origin if _toes[l] >= 0 else an
	var hips := sk.find_bone("Hips")
	var centre := sk.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
	var e := 1.0 - exp(-30.0 * maxf(get_process_delta_time(), 0.001))
	_couple(sk)
	_tgt.fill(0.0)
	for k in _root.size():
		var g0 := sk.get_bone_global_pose(_root[k])
		var r0 := g0.origin
		var d := sk.get_bone_global_pose(_child[k]).origin - r0
		var rad := Vector3(r0.x - centre.x, 0.0, r0.z - centre.z)
		if rad.length_squared() < 0.0001 or d.length_squared() < 0.000001:
			continue
		rad = rad.normalized()
		var tg := Vector3(-rad.z, 0.0, rad.x)
		var cur := atan2(d.dot(rad), -d.y)                        # the panel's tilt outward as the springs left it
		var need := -1.0
		# the coat's back hangs out past its chains (the cloth pass flared it, BACK_FLARE in wanderer_clothfix.py): the chain need
		# not reach as far there
		var clear := CLEAR - BACK_ROOM * smoothstep(0.3, 0.8, -rad.z)
		for p: Vector3 in pts:
			var v := p - r0
			var below := -v.y
			if below < 0.2:
				continue
			var w := 1.0 - smoothstep(SPAN * 0.35, SPAN, absf(v.dot(tg)))
			if w <= 0.001:
				continue
			need = maxf(need, (atan2(v.dot(rad) + clear, below) - cur) * w)
		# the front panels do not open over a striding knee: the coat's front split is meant to show the leg (the
		# model faces +z in its own space); the back and the sides cover fully
		var front := lerpf(1.0, FRONT, smoothstep(0.2, 0.75, rad.z))
		_tgt[k] = minf(0.5 * (need + sqrt(need * need + 0.0016)) * front, MAX_SWING)
	var n := _root.size()
	for k in n:
		# a panel swung out takes its neighbours part of the way (the skin between them is not torn apart)
		var nb := 0.0
		if k != _split:
			nb = maxf(nb, _tgt[(k + 1) % n])
		if (k - 1 + n) % n != _split:
			nb = maxf(nb, _tgt[(k - 1 + n) % n])
		var target := maxf(_tgt[k], nb * SPREAD)
		# out at once when a leg pushes harder (never let it through), back eased
		_sw[k] = target if target > _sw[k] else lerpf(_sw[k], target, e)
	for k in n:
		var g0 := sk.get_bone_global_pose(_root[k])
		var r0 := g0.origin
		var rad := Vector3(r0.x - centre.x, 0.0, r0.z - centre.z)
		if rad.length_squared() < 0.0001:
			continue
		rad = rad.normalized()
		if _sw[k] < 0.002:
			continue
		# the swing goes down the chain (a share at each joint, root first): the panel folds out over the leg like heavy cloth,
		# not turned as one board from the hips
		var ax := Vector3.DOWN.cross(rad).normalized()
		var bones: PackedInt32Array = _seg[k]
		for s in bones.size():
			var f: float = FOLD[mini(s, FOLD.size() - 1)]
			var gq := sk.get_bone_global_pose(bones[s]).basis.get_rotation_quaternion()
			var q := Quaternion(ax, _sw[k] * f) * gq
			var par := sk.get_bone_parent(bones[s])
			var pq := sk.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
			sk.set_bone_pose_rotation(bones[s], (pq.inverse() * q).normalized())
