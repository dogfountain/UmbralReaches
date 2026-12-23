extends SkeletonModifier3D
## A corpse keeps its legs above the ground. The shared library's death clips drop the body flat and one leg ends 25-29 cm under
## the floor, toes first: a limb cut off at the ground (10 Dec critic round 2, S1-3: "check all foes' feet on the ground in idle,
## walk and death"; measured on the Wretch, Gaunt and Husk). While the rig is dead a leg that dips under the floor is SWUNG up, never
## re-solved: the shin turns about the knee (the shortest arc) until the lower of the ankle and the ball of the foot is MARGIN above
## the rig's floor, then, if it still cannot reach, the whole leg turns about the hip. Each bone keeps its own twist, so no knee
## pinches (the round-3 critic's candy-wrapper knees came from the two-bone solve this replaces). It is `active` only once the body
## has fallen (ClipRig.collapse): a living foe on a slope or a stair has its feet legitimately below its own origin.
## No class_name (project rule): const AaaFloor := preload("res://core/enemy/aaa_floor.gd")

const MARGIN := 0.02             ## metres the lower of the ankle and the ball of the foot stays above the floor (the rig's own y 0)
const LEG := ["UpperLeg", "LowerLeg", "Foot", "Toes"]

var rig: Node3D                  ## the ClipRig: its origin is the floor
var _legs: Array[PackedInt32Array] = []
var _twist: PackedFloat32Array = []   ## per leg: the foot's turn about the leg axis last pass, kept unwrapped so the shares never jump


## Puts the (idle) modifier on `sk` for `rig`; null when the skeleton has no humanoid legs.
static func attach(sk: Skeleton3D, owner_rig: Node3D) -> SkeletonModifier3D:
	var f: Variant = (load("res://core/enemy/aaa_floor.gd") as GDScript).new()
	f.name = "FloorLegs"
	f.rig = owner_rig
	f.active = false
	sk.add_child(f)
	for side: String in ["Left", "Right"]:
		var ids := PackedInt32Array()
		for nm: String in LEG:
			ids.append(sk.find_bone(side + nm))
		if not ids.has(-1):
			f._legs.append(ids)
	if f._legs.is_empty():
		f.queue_free()
		return null
	f._twist.resize(f._legs.size())
	return f


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or rig == null:
		return
	# in the rig's own frame: the floor is the plane the body lies on (a corpse leans onto the slope it fell on: enemy_fall.gd)
	var xf := rig.global_transform.orthonormalized().affine_inverse() * sk.global_transform
	var floor_y := MARGIN
	for i in _legs.size():
		_untwist(sk, _legs[i], i)
		_raise(sk, _legs[i], xf, floor_y)


## The library's death clips leave the thigh and the shin each twisted up to 180 degrees about their own length against the bone
## above (the skin matrices, read in a lab): the knee and the hip pinch into a candy wrapper, a shin folds into a flat wedge (round 3,
## F-01; the foes' legs read whole in round 2). Each bone keeps the DIRECTION it points but loses its twist against its parent (the
## shortest swing from its rest axis to where it points), so the knee and the ankle stay where the clip put them. The foot keeps its own
## orientation, so the turn the leg lost (up to 180 degrees) is shared evenly by the hip, the knee and the ankle: three 60 degree
## turns skin as a leg, one 180 degree turn at the ankle skins as a wrung rag.
func _untwist(sk: Skeleton3D, leg: PackedInt32Array, idx: int) -> void:
	var hip := sk.get_bone_parent(leg[0])
	if hip < 0:
		return
	var sh := _skin(sk, hip)
	var st := _skin(sk, leg[0])
	var ss := _skin(sk, leg[1])
	var sf := _skin(sk, leg[2])
	var foot := sk.get_bone_global_pose(leg[2]).basis.orthonormalized()
	var a_t := (sk.get_bone_global_rest(leg[1]).origin - sk.get_bone_global_rest(leg[0]).origin).normalized()
	var a_s := (sk.get_bone_global_rest(leg[2]).origin - sk.get_bone_global_rest(leg[1]).origin).normalized()
	var swing_t := Basis(Quaternion(a_t, (sh.inverse() * (st * a_t)).normalized()))
	var st2 := sh * swing_t
	var swing_s := Basis(Quaternion(a_s, (st2.inverse() * (ss * a_s)).normalized()))
	var q := ((st2 * swing_s).inverse() * sf).get_rotation_quaternion()
	q = q if q.w >= 0.0 else -q
	var n := 2.0 * atan2(a_s.dot(Vector3(q.x, q.y, q.z)), q.w)
	var run := n + TAU * roundf((_twist[idx] - n) / TAU)    # the turn the clip made, followed through +-180 without a pop
	n = run if absf(run) < 3.67 else n                      # a leg that spun on past 210 degrees is let back to its short way round
	_twist[idx] = n
	st2 = st2 * Basis(Quaternion(a_t, n / 3.0))    # the thigh's share turns the knee's axis too: aim the shin again from here
	swing_s = Basis(Quaternion(a_s, (st2.inverse() * (ss * a_s)).normalized()))
	var ss2 := st2 * swing_s * Basis(Quaternion(a_s, n / 3.0))
	var bt := st2 * sk.get_bone_global_rest(leg[0]).basis.orthonormalized()
	var bs := ss2 * sk.get_bone_global_rest(leg[1]).basis.orthonormalized()
	sk.set_bone_pose_rotation(leg[0], (sk.get_bone_global_pose(hip).basis.orthonormalized().inverse() * bt).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[1], (bt.inverse() * bs).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[2], (bs.inverse() * foot).get_rotation_quaternion())


## The bone's skin rotation: its pose turn against its rest, in the skeleton's space.
func _skin(sk: Skeleton3D, bone: int) -> Basis:
	return sk.get_bone_global_pose(bone).basis.orthonormalized() * sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()


func _raise(sk: Skeleton3D, leg: PackedInt32Array, xf: Transform3D, floor_y: float) -> void:
	var h := xf * sk.get_bone_global_pose(leg[0]).origin
	var k := xf * sk.get_bone_global_pose(leg[1]).origin
	var a := xf * sk.get_bone_global_pose(leg[2]).origin
	var t := xf * sk.get_bone_global_pose(leg[3]).origin
	if minf(a.y, t.y) >= floor_y - 0.002:
		return
	var wb := xf.basis.orthonormalized()
	var thigh := sk.get_bone_global_pose(leg[0]).basis.orthonormalized()    # read before any pose is set
	var shin := sk.get_bone_global_pose(leg[1]).basis.orthonormalized()
	var q1 := _swing(k, [a, t], floor_y, h)
	a = k + q1 * (a - k)
	t = k + q1 * (t - k)
	var q2 := _swing(h, [k, a, t], floor_y, h)
	if q1 != Quaternion.IDENTITY:
		_turn(sk, leg[1], thigh, shin, wb, q1)
	if q2 != Quaternion.IDENTITY:
		var hips := sk.get_bone_parent(leg[0])
		_turn(sk, leg[0], sk.get_bone_global_pose(hips).basis.orthonormalized() if hips >= 0 else Basis.IDENTITY, thigh, wb, q2)


## The world turn about `pivot` (the shortest arc) that lifts the lowest of `pts` to `floor_y`; identity when none is under it.
## A leg hanging straight down is swung away from `away` (the hip).
func _swing(pivot: Vector3, pts: Array, floor_y: float, away: Vector3) -> Quaternion:
	var low: Vector3 = pts[0]
	for p: Vector3 in pts:
		if p.y < low.y:
			low = p
	if low.y >= floor_y - 0.002:
		return Quaternion.IDENTITY
	var v := low - pivot
	var r := v.length()
	if r < 0.01:
		return Quaternion.IDENTITY
	var ty := minf(floor_y - pivot.y, r * 0.98)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() < 0.02:
		flat = Vector3(pivot.x - away.x, 0.0, pivot.z - away.z)
	flat = flat.normalized() if flat.length() > 1e-4 else Vector3.FORWARD
	var to := flat * sqrt(maxf(r * r - ty * ty, 0.0)) + Vector3.UP * ty
	return Quaternion(v / r, to / r)


## Bone `bone` turned by the world rotation `q`: its pose from its parent's global basis `pb` and its own old global basis `old`.
func _turn(sk: Skeleton3D, bone: int, pb: Basis, old: Basis, wb: Basis, q: Quaternion) -> void:
	var qs := (wb.inverse() * Basis(q) * wb).get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, (pb.inverse() * Basis(qs) * old).get_rotation_quaternion())
