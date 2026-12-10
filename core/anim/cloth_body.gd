extends SkeletonModifier3D
## The body, solid to the cloth (Luke, 26 Nov: "The whole robe cannot clip with the body at all", "No clipping, only the body moving
## the robe"). The last modifier of a clothed skeleton (ClothSprings.attach adds it after the springs, ClothCollide and RobeCover):
## once every force has moved the cloth (wind, gusts, rain weight, the body's travel, RobeCover), it reads the body's bones as
## drawn and writes the body's capsules (thighs, knees, shins, heels, feet, toes, pelvis, waist, chest, neck, head, upper arms,
## forearms, hands) into the cloth's materials, where every drawn vertex of a garment is pushed out of them on the GPU
## (core/anim/cloth_push.gdshaderinc, after the skinning: the cloth cannot be drawn inside the body whatever the bones did).
## The capsules are fitted to the body's own meshes at rest (each the 97th percentile of the skin's distance from its axis over the
## vertices that bone carries), once per skeleton (kept on the skeleton: a level-of-detail switch rebuilds this node, not the fit).
## Materials: the owner of the model puts the ShaderMaterials to drive in the skeleton's meta "cloth_push_mats" (an Array it may
## append to later) and the garments' names in "cloth_push_pads" (mesh name prefix -> thickness); see core/player/wanderer_look.gd.
## No allocations after setup. No class_name (project rule): const ClothBody := preload("res://core/anim/cloth_body.gd")

const SOFT := 0.012                      ## m: the width of the smooth contact (no crease where a leg starts to press)
const PCT := 0.9
const DEEP := 0.3                        ## a vertex nearer a capsule axis than this share of its radius is left to the bones (a push there tears the cloth across the limb)
const ROBE_WRAP := 0.025                 ## m the simulated skirt keeps further off a limb in the push (cloth_push.gdshaderinc)
const ROBE_WRAP_WALK := 0.012            ## ... off a thigh at a walk or standing (28 Nov: the full clearance turned triangles over the
                                         ## thighs: the dark pits, so -0.02; 9 Dec: at -0.02 the legs came through the coat in a stop,
                                         ## a landing, a crouch, a death: the trousers stand up to 3.7 cm out of the thighs' capsules,
                                         ## the boots' cuffs 2.8 cm out of the shins'); below the knee it keeps ROBE_WRAP
const THIGH_TOP := 0.08                  ## a raised thigh's capsule starts this far down it (round 11)
const THIGH_RAISE := Vector2(0.55, 1.1)  ## rad from its rest direction (with the hips): at rest 35% down, fully raised THIGH_TOP
const DEEP_FADE := Vector2(0.15, 0.45)   ## the push fades in over this share of the radius (a hard cut at DEEP tore the cloth between neighbours)
const FIT_MIN := 150                     ## body points a capsule needs to be fitted to the body's own mesh
const AREA_STEP := 0.03                  ## m: a leg capsule short of FIT_MIN vertices is fitted on samples this far apart over its
                                         ## triangles, each weighted by its area (26 Nov: the wanderer's 4x reduction left the thighs'
                                         ## trousers 71-74 vertices; the thighs fell back to the bone's line, 4-5 cm outside the trousers
                                         ## at the knee, and the raised inner knee came through the robe's front)

var _bone := PackedInt32Array()          ## per capsule: the bone that carries it, both ends in that bone's rest frame, the radius
var _la := PackedVector3Array()
var _lb := PackedVector3Array()
var _r := PackedFloat32Array()
var _la_up := PackedVector3Array()       ## a thigh's capsule start from near the hip joint (round 11: used as the thigh rises, below)
var _leg: Array[bool] = []               ## a leg's capsule (thigh, shin, boot, toes)
var _up_dir := PackedVector3Array()      ## a thigh's direction at rest (skeleton space; zero for every other capsule)
var _hips := -1
var _hips_rest_inv := Quaternion.IDENTITY
var _names: Array[StringName] = []
var _hood := PackedInt32Array()          ## the hood tail's bones and their rest turns (their swing is limited here)
var _hood_rest: Array[Quaternion] = []
const HOOD_LIM := 0.35                   ## rad
const HOOD_RATE := 5.0                   ## rad/s: the most a hood-tail bone turns (against its parent) in a second (round 9: its tip
                                         ## still jumped 5-6 cm in a frame at a sprint's footfall and a hard landing: a flick)
var _hood_q: Array[Quaternion] = []      ## each hood-tail bone's turn as last drawn
var _hood_us := 0
var cap_a := PackedVector4Array()        ## this frame's capsules in the skeleton's (= the meshes') space: ends, radius, softness
var cap_b := PackedVector4Array()
var cap_ww := PackedFloat32Array()       ## per capsule: the coat's clearance off it at a walk (cloth_push.gdshaderinc cap_ww)


## The body's capsules as [bone name, end a, end b (rest, skeleton space), radius], fitted to `sk`'s body meshes (every skinned
## mesh under it that is not a garment named in the meta "cloth_push_pads"; `fit` false: the radii from the limbs' lengths, no
## mesh read: a robed foe spawning must not pay for it). Cached on the skeleton.
## A bone's rest position in the skeleton's space (zero when the bone is missing).
static func _rest_at(sk: Skeleton3D, n: String) -> Vector3:
	var i := sk.find_bone(n)
	return sk.get_bone_global_rest(i).origin if i >= 0 else Vector3.ZERO


static func capsules(sk: Skeleton3D, fit := true) -> Array:
	if sk.has_meta(&"cloth_body_caps"):
		return sk.get_meta(&"cloth_body_caps")
	var defs: Array = []                 # [bone, a, b, fallback radius]
	var ul: float = _rest_at(sk, "LeftUpperLeg").distance_to(_rest_at(sk, "LeftLowerLeg"))
	var hips: Vector3 = _rest_at(sk, "Hips")
	var lh: Vector3 = _rest_at(sk, "LeftUpperLeg")
	var rh: Vector3 = _rest_at(sk, "RightUpperLeg")
	var hy := lerpf(hips.y, lh.y, 0.5)
	defs.append(["Hips", Vector3(lh.x * 0.55, hy, hips.z), Vector3(rh.x * 0.55, hy, hips.z), 0.12])
	if sk.find_bone("Spine") >= 0 and sk.find_bone("Chest") >= 0:
		defs.append(["Spine", _rest_at(sk, "Spine"), _rest_at(sk, "Chest"), 0.12])
	var la: Vector3 = _rest_at(sk, "LeftUpperArm")
	var ra: Vector3 = _rest_at(sk, "RightUpperArm")
	var cb := "UpperChest" if sk.find_bone("UpperChest") >= 0 else "Chest"
	var cy: float = lerpf(_rest_at(sk, "Chest").y, _rest_at(sk, cb).y, 0.5)
	var cz: float = _rest_at(sk, cb).z
	defs.append([cb, Vector3(la.x * 0.45, cy, cz), Vector3(ra.x * 0.45, cy, cz), 0.13])
	if sk.find_bone("Neck") >= 0 and sk.find_bone("Head") >= 0:
		defs.append(["Neck", _rest_at(sk, "Neck"), _rest_at(sk, "Head"), 0.06])
	if sk.find_bone("Head") >= 0:
		var hd: Vector3 = _rest_at(sk, "Head")
		defs.append(["Head", hd + Vector3(0, 0.04, 0), hd + Vector3(0, 0.16, 0), 0.1])
	for s in ["Left", "Right"]:
		var kn: Vector3 = _rest_at(sk, s + "LowerLeg")
		var an: Vector3 = _rest_at(sk, s + "Foot")
		# the thigh from a third of the way down (round 9; 18% before): its round end at the joint stood out of the hip into the coat's waist, and over it the coat bulged
		defs.append([s + "UpperLeg", _rest_at(sk, s + "UpperLeg").lerp(kn, 0.35), kn, 0.19 * ul])
		defs.append([s + "LowerLeg", kn, an, 0.15 * ul])
		if sk.find_bone(s + "Toes") >= 0:
			var ball: Vector3 = _rest_at(sk, s + "Toes")
			var fwd := Vector3(ball.x - an.x, 0.0, ball.z - an.z).normalized()
			# the heel: behind the ankle, low (refined by the fit below: the boot's hindmost point)
			defs.append([s + "Foot", an + Vector3(0, -0.025, 0) - fwd * 0.03, ball + Vector3(0, 0.02, 0), 0.05])
			defs.append([s + "Toes", ball + Vector3(0, 0.015, 0), ball + fwd * 0.07 + Vector3(0, 0.015, 0), 0.035])
		defs.append([s + "UpperArm", _rest_at(sk, s + "UpperArm"), _rest_at(sk, s + "LowerArm"), 0.055])
		defs.append([s + "LowerArm", _rest_at(sk, s + "LowerArm"), _rest_at(sk, s + "Hand"), 0.045])
		var hand: Vector3 = _rest_at(sk, s + "Hand")
		var fa: Vector3 = (hand - _rest_at(sk, s + "LowerArm")).normalized()
		defs.append([s + "Hand", hand, hand + fa * 0.08, 0.04])
	var out: Array = []
	if fit:
		out = _fit(sk, defs)
	else:
		for d: Array in defs:
			out.append([d[0], d[1], d[2], d[3]])
	sk.set_meta(&"cloth_body_caps", out)
	return out


## Each capsule fitted to the body at rest. Where the body's own meshes cover it (the trousers, boots, gloves, the head): the
## vertices whose main bone carries it, nearest to it among that bone's capsules, give its axis (the skin's centre line: the
## wanderer's legs hang inside the skeleton's, by up to 9 cm at the ankle) and its radius (the 95th percentile of their distance
## from that axis); the foot's capsule reaches back to the boot's heel. Where no body mesh is (his torso and arms are clothed
## through: the tunic, the coat, the mantle and the sleeves are the outermost skin there), the capsule is the space the garments
## leave inside them at rest: its radius the 2nd percentile of their distance less their thickness, never more than the
## fallback (and never under half of it), so the cloth at rest is not pushed and only what goes deeper than it hangs is.
static func _fit(sk: Skeleton3D, defs: Array) -> Array:
	var pads: Dictionary = sk.get_meta(&"cloth_push_pads", {})
	var body_names: PackedStringArray = sk.get_meta(&"cloth_body_meshes", PackedStringArray())   # the body's own meshes (all when unset)
	var pts: Array = []                  # per capsule: body points (plain Arrays: a packed array taken out of an Array is a copy)
	var inner: Array = []                # per capsule: the garments' distance less their thickness
	var apts: Array = []                 # per leg capsule: area samples over the body's triangles, and their weights (m2)
	var aw: Array = []
	for d in defs:
		pts.append([])
		inner.append([])
		apts.append([])
		aw.append([])
	var by_bone := {}
	for i in defs.size():
		var bi := sk.find_bone(defs[i][0])
		if not by_bone.has(bi):
			by_bone[bi] = []
		(by_bone[bi] as Array).append(i)
	var g0: Array[Transform3D] = []
	for i in sk.get_bone_count():
		g0.append(sk.get_bone_global_rest(i))
	var legs := {}                       # leg bone -> its capsule (the legs carry one each)
	for i in defs.size():
		var dn := String(defs[i][0])
		if (dn.ends_with("UpperLeg") or dn.ends_with("LowerLeg")) and sk.find_bone(dn) >= 0:
			legs[sk.find_bone(dn)] = i
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		var pad := -1.0
		for k: String in pads:
			if nm.begins_with(k):
				pad = float(pads[k])
		if nm.contains("_LOD") or mi.skin == null or mi.mesh == null:
			continue
		if pad < 0.0 and not body_names.is_empty():
			var hit := false
			for k: String in body_names:
				if nm.begins_with(k):
					hit = true
			if not hit:
				continue
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / maxi(v.size(), 1)
		if per == 0:
			continue
		var bmap := PackedInt32Array()
		var mt: Array[Transform3D] = []
		for b in mi.skin.get_bind_count():
			var bn := mi.skin.get_bind_name(b)
			var bi := sk.find_bone(bn) if bn != &"" else mi.skin.get_bind_bone(b)
			bmap.append(bi)
			mt.append(g0[bi] * mi.skin.get_bind_pose(b) if bi >= 0 else Transform3D.IDENTITY)
		var vp := PackedVector3Array()       # (a body mesh: every vertex at rest and its main bone, for the area samples)
		var vb := PackedInt32Array()
		if pad < 0.0:
			vp.resize(v.size())
			vb.resize(v.size())
		for i in range(0, v.size(), 1 if pad < 0.0 else 2):
			var p := Vector3.ZERO
			var top := -1
			var tw := 0.0
			for k in per:
				var w := we[i * per + k]
				if w > 0.0:
					p += (mt[bo[i * per + k]] * v[i]) * w
					if w > tw:
						tw = w
						top = bmap[bo[i * per + k]]
			if pad < 0.0:
				vp[i] = p
				vb[i] = top
			if pad >= 0.0:                   # a garment: the capsule it hangs nearest
				var bc := -1
				var bd := INF
				for ci in defs.size():
					var a: Vector3 = defs[ci][1]
					var ab: Vector3 = defs[ci][2] - a
					var dd := p.distance_to(a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0))
					if dd < bd:
						bd = dd
						bc = ci
				if bc >= 0:
					(inner[bc] as Array).append(bd - pad)
				continue
			if not by_bone.has(top):
				continue
			var best := -1
			var bdist := INF
			for ci: int in by_bone[top]:
				var a: Vector3 = defs[ci][1]
				var ab: Vector3 = defs[ci][2] - a
				var dd := p.distance_to(a + ab * clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0))
				if dd < bdist:
					bdist = dd
					best = ci
			if best >= 0:
				(pts[best] as Array).append(p)
		if pad < 0.0 and arr[Mesh.ARRAY_INDEX] != null:
			_area_samples(vp, vb, arr[Mesh.ARRAY_INDEX], legs, apts, aw)
	var out: Array = []
	var foot_shift := {}
	for i in defs.size():
		var a: Vector3 = defs[i][1]
		var b: Vector3 = defs[i][2]
		var r: float = defs[i][3]
		var ps: Array = pts[i]
		var pw: Array = []                  # (the samples' weights: empty, each point counts once)
		var nm := String(defs[i][0])
		if ps.size() < FIT_MIN and (apts[i] as Array).size() >= FIT_MIN:
			ps = apts[i]                     # a leg whose mesh is too sparse to count: its surface, by area
			pw = aw[i]
		if nm.ends_with("Toes") and foot_shift.has(nm.trim_suffix("Toes")):
			a += foot_shift[nm.trim_suffix("Toes")]           # the toes go where the boot is (as the foot did)
			b += foot_shift[nm.trim_suffix("Toes")]
		if nm.ends_with("Foot") and ps.size() >= 150:
			# the boot's foot: its sole below the ankle, moved across (not tilted: the shaft above would tip it into the ground)
			var ab := b - a
			var l2 := maxf(ab.length_squared(), 1e-8)
			var off := Vector3.ZERO
			var low: Array = []
			var ys := Vector2(INF, -INF)
			for p: Vector3 in ps:
				if p.y < a.y + 0.03:
					var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
					var d := p - (a + ab * t)
					off += Vector3(d.x, 0.0, d.z)
					ys = Vector2(minf(ys.x, d.y), maxf(ys.y, d.y))
					low.append(p)
			if low.size() > 50:
				off /= low.size()
				off -= ab.normalized() * off.dot(ab.normalized())
				# (9 Dec, W1) and down to the boot's mid-height: at the ankle's it measured the sole 9.4 cm off its axis, a ball round
				# the boot that threw the coat's hem up over the feet in a crouch, a bow, a fall (the push's most turned triangles)
				var mid := Vector3(0.0, minf((ys.x + ys.y) * 0.5, 0.0), 0.0)
				a += off + mid
				b += off + mid
				foot_shift[nm.trim_suffix("Foot")] = off
				ps = low
		if ps.size() >= 50 and (nm.ends_with("Foot") or ps.size() >= FIT_MIN):
			# the skin's centre line: the mean offset from the axis over each half of the span, the line through both
			var ab := b - a if not nm.ends_with("Foot") else Vector3.ZERO
			var l2 := maxf(ab.length_squared(), 1e-8)
			var c := [Vector3.ZERO, Vector3.ZERO]
			var tt := [0.0, 0.0]
			var n := [0, 0]
			var sw := [0.0, 0.0]
			for j in ps.size():
				var p: Vector3 = ps[j]
				var t := (p - a).dot(ab) / l2
				if t < 0.05 or t > 0.95:
					continue
				var h := 0 if t < 0.5 else 1
				var wj: float = pw[j] if not pw.is_empty() else 1.0
				c[h] += (p - ab * t) * wj
				tt[h] += t * wj
				n[h] += 1
				sw[h] += wj
			if n[0] > 20 and n[1] > 20:
				var t0: float = tt[0] / sw[0]
				var t1: float = tt[1] / sw[1]
				var p0: Vector3 = (c[0] as Vector3) / sw[0] + ab * t0
				var p1: Vector3 = (c[1] as Vector3) / sw[1] + ab * t1
				var dir := (p1 - p0) / maxf(t1 - t0, 0.05)
				a = p0 - dir * t0
				b = a + dir
			var ds: Array = []
			var fw := (b - a).normalized()
			var heel := Vector3.INF
			ab = b - a
			l2 = maxf(ab.length_squared(), 1e-8)
			for j in ps.size():
				var p: Vector3 = ps[j]
				var t := (p - a).dot(ab) / l2
				if t > 0.08 and t < 0.92:
					ds.append(Vector2(p.distance_to(a + ab * t), pw[j] if not pw.is_empty() else 1.0))
				if String(defs[i][0]).ends_with("Foot") and (heel == Vector3.INF or p.dot(fw) < heel.dot(fw)):
					heel = p
			if ds.size() >= 20 and pw.is_empty():
				ds.sort()
				r = ds[int(PCT * (ds.size() - 1))].x
			elif ds.size() >= 20:
				ds.sort()                        # (by distance: the radius under which PCT of the samples' area lies)
				var tot := 0.0
				for e: Vector2 in ds:
					tot += e.y
				var run := 0.0
				for e: Vector2 in ds:
					run += e.y
					r = e.x
					if run >= PCT * tot:
						break
			if heel != Vector3.INF:             # the foot's capsule reaches back to the heel (its rounded end on the boot's heel)
				var back := (a - heel).dot(fw) - r
				if back > 0.0:
					a -= fw * back
		elif (inner[i] as Array).size() >= 30:
			var ds: Array = inner[i]
			ds.sort()
			r = clampf(ds[int(0.02 * (ds.size() - 1))], 0.5 * r, r)
		out.append([defs[i][0], a, b, r])
	return out


## Area samples of a body mesh's triangles that touch a leg (`legs`: bone -> its capsule): the centres of the triangle's n x n
## sub-triangles (edges about AREA_STEP), each given to the bone of its nearest corner and weighted by its area (appended to `apts`
## and `aw` per capsule).
static func _area_samples(vp: PackedVector3Array, vb: PackedInt32Array, ix: PackedInt32Array, legs: Dictionary, apts: Array,
		aw: Array) -> void:
	for t in range(0, ix.size() - 2, 3):
		var i0 := ix[t]
		var i1 := ix[t + 1]
		var i2 := ix[t + 2]
		if not (legs.has(vb[i0]) or legs.has(vb[i1]) or legs.has(vb[i2])):
			continue
		var a := vp[i0]
		var e1 := vp[i1] - a
		var e2 := vp[i2] - a
		var n := maxi(ceili(maxf(maxf(e1.length(), e2.length()), (e2 - e1).length()) / AREA_STEP), 1)
		var w := 0.5 * e1.cross(e2).length() / float(n * n)
		if w <= 0.0:
			continue
		for u0 in n:
			for v0 in n - u0:
				for flip in 2:                   # (the upright sub-triangle at (u0, v0), then the inverted one beside it)
					if flip == 1 and u0 + v0 >= n - 1:
						continue
					var f := (2.0 if flip == 1 else 1.0) / 3.0
					var u := (u0 + f) / n
					var v := (v0 + f) / n
					var b0 := 1.0 - u - v
					var bone := vb[i0] if b0 >= u and b0 >= v else (vb[i1] if u >= v else vb[i2])
					if not legs.has(bone):
						continue
					var ci: int = legs[bone]
					(apts[ci] as Array).append(a + e1 * u + e2 * v)
					(aw[ci] as Array).append(w)


func setup(sk: Skeleton3D) -> bool:
	if not sk.has_meta(&"cloth_push_mats"):
		return false
	for c: Array in capsules(sk):
		var bi := sk.find_bone(c[0])
		if bi < 0:
			continue
		var inv := sk.get_bone_global_rest(bi).affine_inverse()
		_bone.append(bi)
		_names.append(StringName(c[0]))
		_la.append(inv * (c[1] as Vector3))
		_lb.append(inv * (c[2] as Vector3))
		_r.append(float(c[3]))
		# a thigh raised forward (a sprint's knee at the hip) brings its top third out under the coat's belt rows, where the capsule
		# started a third of the way down (its round top stood out of the hip at rest): it starts near the joint as the thigh rises
		var up := String(c[0]).ends_with("UpperLeg")
		var hip := sk.get_bone_global_rest(bi).origin
		_la_up.append(inv * hip.lerp(c[2] as Vector3, THIGH_TOP) if up else inv * (c[1] as Vector3))
		_up_dir.append(((c[2] as Vector3) - hip).normalized() if up else Vector3.ZERO)
		var nm := String(c[0])
		_leg.append(nm.ends_with("UpperLeg") or nm.ends_with("LowerLeg") or nm.ends_with("Foot") or nm.ends_with("Toes"))
		cap_ww.append(ROBE_WRAP_WALK if up else ROBE_WRAP)
	_hips = sk.find_bone("Hips")
	if _hips >= 0:
		_hips_rest_inv = sk.get_bone_global_rest(_hips).basis.get_rotation_quaternion().inverse()
	cap_a.resize(_bone.size())
	cap_b.resize(_bone.size())
	for i in sk.get_bone_count():
		if String(sk.get_bone_name(i)).begins_with("Cloth_hood_"):
			_hood.append(i)
			_hood_rest.append(sk.get_bone_rest(i).basis.get_rotation_quaternion())
			_hood_q.append(sk.get_bone_rest(i).basis.get_rotation_quaternion())
	return not _bone.is_empty()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# the hood's tail: its spring flicked up into a bulge at the crown at a sprint and on landings; each bone's turn from its rest
	# is held under HOOD_LIM on a soft knee (past it only a quarter of the excess goes through: no stop, no corner)
	var hood_max := HOOD_RATE * clampf(get_process_delta_time(), 0.0, 0.1) if _hood_us > 0 else 0.0
	_hood_us = 1
	for k in _hood.size():
		var b := _hood[k]
		var d := sk.get_bone_pose_rotation(b) * _hood_rest[k].inverse()
		if d.w < 0.0:
			d = -d
		var a := d.get_angle()
		if a > HOOD_LIM:
			var keep := HOOD_LIM + (a - HOOD_LIM) * 0.25
			sk.set_bone_pose_rotation(b, (Quaternion.IDENTITY.slerp(d, keep / a) * _hood_rest[k]).normalized())
		# and no faster than HOOD_RATE from where it was drawn last frame (the spring's flick is smoothed, not cut)
		var q := sk.get_bone_pose_rotation(b)
		var step := _hood_q[k].angle_to(q)
		if step > hood_max and hood_max > 0.0:
			q = _hood_q[k].slerp(q, hood_max / step)
			sk.set_bone_pose_rotation(b, q)
		_hood_q[k] = q
	var hq := Quaternion.IDENTITY
	if _hips >= 0:
		hq = sk.get_bone_global_pose(_hips).basis.get_rotation_quaternion() * _hips_rest_inv
	for i in _bone.size():
		var g := sk.get_bone_global_pose(_bone[i])
		var a := g * _la[i]
		var b := g * _lb[i]
		if _up_dir[i] != Vector3.ZERO:
			var raise := smoothstep(THIGH_RAISE.x, THIGH_RAISE.y, (hq * _up_dir[i]).angle_to((b - g.origin).normalized()))
			if raise > 0.0:
				a = a.lerp(g * _la_up[i], raise)
		cap_a[i] = Vector4(a.x, a.y, a.z, _r[i])
		cap_b[i] = Vector4(b.x, b.y, b.z, -SOFT if _leg[i] else SOFT)       # (negative: a leg, cloth_push.gdshaderinc)
	for m: ShaderMaterial in sk.get_meta(&"cloth_push_mats", []):
		m.set_shader_parameter(&"cap_a", cap_a)
		m.set_shader_parameter(&"cap_b", cap_b)
		m.set_shader_parameter(&"cap_n", _bone.size())
		m.set_shader_parameter(&"cap_ww", cap_ww)


## The bone that carries capsule `i` (the review's report).
func cap_name(i: int) -> String:
	return String(_names[i]) if i >= 0 and i < _names.size() else "-"


## The shader's push (cloth_push.gdshaderinc) on the CPU: `p` (skeleton space) out of these capsules, for a garment `pad` thick.
static func push(p: Vector3, pad: float, ca: PackedVector4Array, cb: PackedVector4Array, nrm := Vector3.ZERO) -> Vector3:
	var deep_out := nrm != Vector3.ZERO      # (the simulated skirt: deep inside a limb it leaves along its normal, as the shader)
	for it in 3:
		for i in ca.size():
			var a := Vector3(ca[i].x, ca[i].y, ca[i].z)
			var ab := Vector3(cb[i].x, cb[i].y, cb[i].z) - a
			var leg := deep_out and cb[i].w < 0.0     # (the coat's deep push and wrap: the legs only, as the shader)
			var r := ca[i].w + pad + (ROBE_WRAP if leg else 0.0)
			var k := absf(cb[i].w)
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
			var c := a + ab * t
			var d := p - c
			var l := d.length()
			if l >= r + k:
				continue
			var h := maxf(k - absf(l - r), 0.0) / k
			var q: Vector3
			if leg:                              # (the coat: always along its surface's normal, marched out, as the shader; round 12)
				var tn := 0.0
				for j in 6:
					var qq := p + nrm * tn
					var dq := qq.distance_to(a + ab * clampf((qq - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0))
					if dq >= r:
						break
					tn += r - dq + 0.002
				tn = minf(tn, r + k)
				q = p + nrm * (tn + (k * 0.25 if l < r else h * h * k * 0.25))
			else:
				var fade := smoothstep(DEEP_FADE.x * ca[i].w, DEEP_FADE.y * ca[i].w, l)     # (the shader's smooth fade deep inside)
				if fade <= 0.0:
					continue
				var dir := d / l if l > 1e-5 else nrm
				q = c + dir * lerpf(l, maxf(l, r) + h * h * k * 0.25, fade)
			p = q
	return p


## (9 Dec, W1) Where capsule a-b (radius rr) must start for none of `pts` to lie inside it: its top end moved down its axis, at
## most t_max of its length (RobeSim: a thigh raised in a crouch, a bend, a landing or a fall swelled its collider's top through
## the coat's pinned waist row by up to 9 cm; no cloth under the belt could leave it within its length).
static func clear_of(a: Vector3, b: Vector3, rr: float, pts: PackedVector3Array, t_max: float) -> Vector3:
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 1e-8)
	var t0 := 0.0
	for p in pts:
		var d := p - a
		var u := d.dot(ab) / l2
		var q := rr * rr - (d - ab * u).length_squared()
		if q > 0.0:
			t0 = maxf(t0, u + sqrt(q / l2))
	return a + ab * minf(t0, t_max)


## (9 Dec, W1) A boot's capsule (its lower end's axis at height `lo`, radius rr) sat on the floor at `ground`: the radius that
## spans the floor to its top (at least half of rr; its ends then go up to that radius over the floor). Fitted round the boot it
## reached 7-8 cm under the floor: the skirt's hem on the floor beside a boot was pushed down and out, the floor put it back up
## inside, and the body's push threw the hem up over the boot (RobeSim's boots: the hem curled over the feet).
static func floor_r(lo: float, rr: float, ground: float) -> float:
	return clampf((lo + rr - ground) * 0.5, rr * 0.5, rr)


## How deep `p` lies inside the nearest of these capsules (m; 0 when outside all), and which (index).
static func depth(p: Vector3, ca: PackedVector4Array, cb: PackedVector4Array) -> Vector2:
	var best := 0.0
	var which := -1
	for i in ca.size():
		var a := Vector3(ca[i].x, ca[i].y, ca[i].z)
		var ab := Vector3(cb[i].x, cb[i].y, cb[i].z) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
		var pen := ca[i].w - p.distance_to(a + ab * t)
		if pen > best:
			best = pen
			which = i
	return Vector2(best, which)
