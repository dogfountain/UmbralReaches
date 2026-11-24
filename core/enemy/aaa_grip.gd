extends SkeletonModifier3D
## A fist closed round a held prop, and the prop kept upright in it (the Pilgrim's staff), on a shared-skeleton body
## (docs/characters/aaa_pipeline.md) after the library's clips: the hand's finger bones curl by `curl`, and the prop's bone
## (a Prop_ bone under the hand, the staff skinned to it) turns toward up by `upright`, so the staff stands in the fist
## like a walking staff whatever the hand does. The clips' own hand pose stays underneath (this adds to it).
## No class_name (project rule): const AaaGrip := preload("res://core/enemy/aaa_grip.gd")

const FINGERS := ["Index", "Middle", "Ring", "Little"]
const SEGMENTS := ["Proximal", "Intermediate", "Distal"]

var curl := 1.05                  ## radians each finger joint bends
var upright := 0.85               ## 0: the prop turns with the hand; 1: it stands straight up
var _ids := PackedInt32Array()
var _prop := -1
var _prop_axis := Vector3.UP      ## the prop's length in its bone's space (straight up at rest)


## Closes `side` ("Right"/"Left") hand of the ClipRig `rig`'s model and holds the bone `prop` upright in it.
static func fit(rig: Node, side: String, prop: String) -> Node:
	var found := rig.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var sk := found[0] as Skeleton3D
	var g: Variant = (load("res://core/enemy/aaa_grip.gd") as GDScript).new()
	g.name = "Grip" + side
	sk.add_child(g)
	g.setup(sk, side, prop)
	return g


func setup(sk: Skeleton3D, side: String, prop: String) -> void:
	_ids.clear()
	for f: String in FINGERS:
		for seg: String in SEGMENTS:
			var i := sk.find_bone(side + f + seg)
			if i >= 0:
				_ids.append(i)
	_prop = sk.find_bone(prop)
	if _prop >= 0:
		_prop_axis = (sk.get_bone_global_rest(_prop).basis.inverse() * Vector3.UP).normalized()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for i in _ids:
		# a finger bends about its own X (the profile's normalised rests put every finger's hinge on X)
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, curl))
	if _prop < 0:
		return
	var gp := sk.get_bone_global_pose(_prop)
	var cur := (gp.basis * _prop_axis).normalized()
	if cur.dot(Vector3.UP) < -0.99:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(cur, Vector3.UP), upright)
	var want := Basis(turn) * gp.basis.orthonormalized()
	var par := sk.get_bone_parent(_prop)
	var pb := sk.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(_prop, (pb.inverse() * want).get_rotation_quaternion())
