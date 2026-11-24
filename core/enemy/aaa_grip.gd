extends SkeletonModifier3D
## A fist closed round a held prop on a shared-skeleton body (docs/characters/aaa_pipeline.md), after the library's clips,
## every frame of every clip: the hand's finger bones curl by `curl` (on top of the clip's own hand pose). Options:
##   upright   the prop's bone (a Prop_ bone, the prop skinned to it) turns toward up by this much: the Pilgrim's staff
##             stands in the fist like a walking staff whatever the hand does (0: it turns with the hand)
##   keep_off  a bone ("Head") the prop's face must stay clear of: when a clip swings the prop in at it (the Bulwark's
##             door-shield across the helm in the soldier stagger), the prop slides out along its own face's normal
##             until the bone's sphere (keep_r metres round its centre, keep_up metres up the bone) clears it
## No class_name (project rule): const AaaGrip := preload("res://core/enemy/aaa_grip.gd")

const FINGERS := ["Index", "Middle", "Ring", "Little"]
const SEGMENTS := ["Proximal", "Intermediate", "Distal"]

var curl := 1.25                  ## radians each finger joint bends
var upright := 0.85
var keep_r := 0.18
var keep_up := 0.1
var _ids := PackedInt32Array()
var _prop := -1
var _prop_axis := Vector3.UP      ## the prop's length in its bone's space (straight up at rest)
var _keep := -1
var _fore := -1                   ## the forearm the prop is strapped to (the prop's face looks away from its axis)
var _hand := -1


## Closes `side` ("Right"/"Left") hand of the ClipRig `rig`'s model round the bone `prop` ("" for none).
static func fit(rig: Node, side: String, prop: String, opts := {}) -> Node:
	var found := rig.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return null
	var sk := found[0] as Skeleton3D
	var g: Variant = (load("res://core/enemy/aaa_grip.gd") as GDScript).new()
	g.name = "Grip" + side
	g.curl = float(opts.get("curl", 1.25))
	g.upright = float(opts.get("upright", 0.85))
	g.keep_r = float(opts.get("keep_r", 0.18))
	g.keep_up = float(opts.get("keep_up", 0.1))
	sk.add_child(g)
	g.setup(sk, side, prop, String(opts.get("keep_off", "")))
	return g


func setup(sk: Skeleton3D, side: String, prop: String, keep_off := "") -> void:
	_ids.clear()
	for f: String in FINGERS:
		for seg: String in SEGMENTS:
			var i := sk.find_bone(side + f + seg)
			if i >= 0:
				_ids.append(i)
	_prop = sk.find_bone(prop) if prop != "" else -1
	if _prop >= 0:
		_prop_axis = (sk.get_bone_global_rest(_prop).basis.inverse() * Vector3.UP).normalized()
	_keep = sk.find_bone(keep_off) if keep_off != "" else -1
	_fore = sk.find_bone(side + "LowerArm")
	_hand = sk.find_bone(side + "Hand")


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for i in _ids:
		# a finger bends about its own X, toward the palm at positive angles (the profile's normalised rests: checked in a close strip)
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, curl))
	if _prop < 0:
		return
	var par := sk.get_bone_parent(_prop)
	var pg := sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY
	if upright > 0.0:
		var gp := sk.get_bone_global_pose(_prop)
		var cur := (gp.basis * _prop_axis).normalized()
		if cur.dot(Vector3.UP) > -0.99:
			var turn := Quaternion.IDENTITY.slerp(Quaternion(cur, Vector3.UP), upright)
			var want := Basis(turn) * gp.basis.orthonormalized()
			sk.set_bone_pose_rotation(_prop, (pg.basis.orthonormalized().inverse() * want).get_rotation_quaternion())
	if _keep >= 0 and _fore >= 0 and _hand >= 0:
		var p := sk.get_bone_global_pose(_prop).origin
		var a := sk.get_bone_global_pose(_fore).origin
		var b := sk.get_bone_global_pose(_hand).origin
		var ab := b - a
		var q := a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var n := p - q
		if n.length() < 1e-4:
			return
		n = n.normalized()                                  # the prop's face looks away from the forearm it is strapped to
		var kp := sk.get_bone_global_pose(_keep)
		var h := kp.origin + kp.basis.y.normalized() * keep_up
		var s := (h - p).dot(n)                             # the head's centre measured off the prop's face
		var lateral := ((h - p) - n * s).length()
		if s > -keep_r and lateral < 0.6:
			var push := (s + keep_r) * clampf(1.0 - (lateral - 0.45) / 0.15, 0.0, 1.0)
			sk.set_bone_pose_position(_prop, pg.affine_inverse() * (p + n * push))
