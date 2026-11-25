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

const CLEAR := 0.085                    ## m: the leg's own girth plus the robe's lining
const SPAN := 0.2                       ## m to either side of a panel where a leg still counts as under it
const MAX_SWING := 1.25                 ## rad (a running heel kick goes far back)

var _root := PackedInt32Array()          ## each chain's root bone and its first child
var _child := PackedInt32Array()
var _legs := PackedInt32Array()          ## knee, ankle per leg
var _toes := PackedInt32Array()          ## the balls of the feet (a heel kicked up behind shows the boot's toe last)
var _sw := PackedFloat32Array()          ## the swing applied last frame, per chain (eased)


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
	for k in _root.size():
		var g0 := sk.get_bone_global_pose(_root[k])
		var r0 := g0.origin
		var d := sk.get_bone_global_pose(_child[k]).origin - r0
		var rad := Vector3(r0.x - centre.x, 0.0, r0.z - centre.z)
		if rad.length_squared() < 0.0001 or d.length_squared() < 0.000001:
			continue
		rad = rad.normalized()
		var tg := Vector3(-rad.z, 0.0, rad.x)
		var cur := atan2(d.x * rad.x + d.z * rad.z, -d.y)          # the panel's tilt outward as the springs left it
		var need := -1.0
		for p: Vector3 in pts:
			var v := p - r0
			var below := -v.y
			if below < 0.2:
				continue
			var w := 1.0 - smoothstep(SPAN * 0.35, SPAN, absf(v.dot(tg)))
			if w <= 0.001:
				continue
			need = maxf(need, (atan2(v.dot(rad) + CLEAR, below) - cur) * w)
		# the front panels open over a striding knee only a little: the coat's front split is meant to show the leg (the
		# model faces +z in its own space); the back and the sides cover fully
		var front := lerpf(1.0, 0.3, smoothstep(0.2, 0.75, rad.z))
		var target := minf(0.5 * (need + sqrt(need * need + 0.0016)) * front, MAX_SWING)
		# out at once when a leg pushes harder (never let it through), back eased
		_sw[k] = target if target > _sw[k] else lerpf(_sw[k], target, e)
		if _sw[k] < 0.002:
			continue
		var ax := Vector3.DOWN.cross(rad).normalized()
		var q := Quaternion(ax, _sw[k]) * g0.basis.get_rotation_quaternion()
		var par := sk.get_bone_parent(_root[k])
		var pq := sk.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
		sk.set_bone_pose_rotation(_root[k], (pq.inverse() * q).normalized())
