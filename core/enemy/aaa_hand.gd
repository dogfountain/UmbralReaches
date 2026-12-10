extends RefCounted
## The hand of a foe or boss that carries nothing, as a person lets it hang: the thumb folded in against the curled fingers.
## The library's clips (and the bosses' own) key the thumb once, as a rest, and on the normalised skeletons that key reads as a
## thumbs-up: the thumb straight out of a loose fist with its claw to the sky (10 Dec critic round 2, S1-1: every humanoid foe
## and the bosses). The pose is a CONSTANT in the hand's own frame, so it is solved once at the skeleton's rest, from bone
## directions alone (no assumption about a model's bone axes: the foes' normalised rests and the bosses' own are both read),
## and ClipRig lays the three rotations over the clip each frame, as it does for a gripped hand's fingers.
## No class_name (project rule): const AaaHand := preload("res://core/enemy/aaa_hand.gd")

const THUMB := ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]
## The three thumb segments' unit directions in the hand's frame (x toward the thumb side, y along the fingers, z out of the palm):
## from the wrist's thumb side along the curled index finger, its tip closing toward the palm (chosen from a six-way close-up lab on
## the Spitter's and the Wretch's hands: a thumb leaving the hand sideways, whatever the palm component, still read as a thumbs-up).
static var RELAXED: Array = [Vector3(0.30, 0.40, 0.87), Vector3(0.05, 0.30, 0.95), Vector3(-0.30, 0.15, 0.94)]    # (round 3, F-06: the tip lies across the curled index, not out past the fingers)


## The hand's frame at the skeleton's rest: columns x toward the thumb, y along the fingers, z out of the palm.
static func frame(sk: Skeleton3D, side: String) -> Basis:
	var hand := sk.find_bone(side + "Hand")
	var mid := sk.find_bone(side + "MiddleProximal")
	var ix := sk.find_bone(side + "IndexProximal")
	var lt := sk.find_bone(side + "LittleProximal")
	if hand < 0 or mid < 0 or ix < 0 or lt < 0:
		return Basis()
	var fing := (sk.get_bone_global_rest(mid).origin - sk.get_bone_global_rest(hand).origin).normalized()
	var across := sk.get_bone_global_rest(ix).origin - sk.get_bone_global_rest(lt).origin
	var rad := (across - fing * across.dot(fing)).normalized()           # toward the thumb
	var palm := rad.cross(fing) if side == "Right" else fing.cross(rad)   # out of the palm
	return Basis(rad, fing, palm)


## The rotations (bone index -> local rotation) that lay `side`'s ("Left"/"Right") thumb along `dirs` (RELAXED), solved at the
## skeleton's rest. Empty when the skeleton has no such hand.
static func relaxed(sk: Skeleton3D, side: String, dirs: Array = RELAXED) -> Dictionary:
	var ids: Array[int] = []
	for nm: String in THUMB:
		ids.append(sk.find_bone(side + nm))
	var hand := sk.find_bone(side + "Hand")
	if hand < 0 or ids.has(-1) or frame(sk, side) == Basis():
		return {}
	var fr := frame(sk, side)
	# each segment's own direction in its bone's frame: toward the next bone's origin; the last continues the chain's line
	var dl: Array[Vector3] = [sk.get_bone_rest(ids[1]).origin.normalized(), sk.get_bone_rest(ids[2]).origin.normalized()]
	dl.append(sk.get_bone_rest(ids[2]).basis.orthonormalized().inverse() * dl[1])
	var out := {}
	var par := sk.get_bone_global_rest(hand).basis.orthonormalized()
	for k in 3:
		var gb := par * sk.get_bone_rest(ids[k]).basis.orthonormalized()
		var cur := (gb * dl[k]).normalized()
		var want := (fr * (dirs[k] as Vector3).normalized()).normalized()
		var nb := Basis(Quaternion(cur, want)) * gb
		out[ids[k]] = (par.inverse() * nb).get_rotation_quaternion()
		par = nb
	return out


## The axis each finger bone bends about toward the palm, in that bone's own frame. The shared skeletons' rests are normalised (it is
## the bone's X on both hands) and a boss's own are not (the Anchoress's hand bone has its X toward the thumb on the left and away
## from it on the right, and her fingers hang): solved from the rest, as the thumb is, so one curl serves both.
static func curl_axes(sk: Skeleton3D, side: String) -> Dictionary:
	var out := {}
	var fr := frame(sk, side)
	if fr == Basis():
		return out
	var around := fr.x * (1.0 if side == "Right" else -1.0)      # (around x fing = palm: the right hand's thumb side, the left's far side)
	for f: String in ["Index", "Middle", "Ring", "Little"]:
		for seg: String in ["Proximal", "Intermediate", "Distal"]:
			var i := sk.find_bone(side + f + seg)
			if i >= 0:
				var a := sk.get_bone_global_rest(i).basis.orthonormalized().inverse() * around
				out[i] = Vector3.RIGHT if a.dot(Vector3.RIGHT) > 0.98 else a.normalized()
	return out


## Where the fingers of a fist modelled round a prop close on: the mean of the four fingers' joint circles, in the hand bone's own
## frame (the knuckle row's middle, the hollow's depth). `curl` closes the fingers further first, as AaaGrip will (radians a joint,
## about their own bend axis): an open hand (the Anchoress's) has a hollow once it is curled. Vector3.INF when there is no circle.
static func fist_center(sk: Skeleton3D, side: String, curl := 0.0) -> Vector3:
	var hand := sk.find_bone(side + "Hand")
	if hand < 0:
		return Vector3.INF
	var inv := sk.get_bone_global_rest(hand).affine_inverse()
	var bend := (inv.basis * (frame(sk, side).x * (1.0 if side == "Right" else -1.0))).normalized()
	var sum := Vector3.ZERO
	var n := 0
	for f: String in ["Index", "Middle", "Ring", "Little"]:
		var p: Array[Vector3] = []
		for seg: String in ["Proximal", "Intermediate", "Distal"]:
			var i := sk.find_bone(side + f + seg)
			if i >= 0:
				p.append(inv * sk.get_bone_global_rest(i).origin)
		if p.size() == 3:
			if curl != 0.0:
				var s1 := Quaternion(bend, curl) * (p[1] - p[0])
				var s2 := Quaternion(bend, 2.0 * curl) * (p[2] - p[1])
				p[1] = p[0] + s1
				p[2] = p[1] + s2
			var ab := p[1] - p[0]
			var ac := p[2] - p[0]
			var nrm := ab.cross(ac)
			if nrm.length() > 0.0004:        # three joints on a line (an open hand) make no circle
				sum += p[0] + nrm.cross(ac.length_squared() * ab - ab.length_squared() * ac) / (2.0 * nrm.length_squared())
				n += 1
	return sum / n if n > 0 else Vector3.INF
