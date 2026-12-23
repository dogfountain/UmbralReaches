extends SkeletonModifier3D
## A fist closed round a held prop on a shared-skeleton body (docs/characters/aaa_pipeline.md), after the library's clips,
## every frame of every clip: the hand's finger bones curl by `curl` (on top of the clip's own hand pose). Options:
##   upright   the prop's bone (a Prop_ bone, the prop skinned to it) turns toward up by this much: the Pilgrim's staff
##             stands in the fist like a walking staff whatever the hand does (0: it turns with the hand). The hand
##             turns at the wrist to close round the staff where it stands: the model's fist closes about a level
##             axis (the library's rest), so a staff held upright through it needs the wrist turned up, not the staff
##             only (10 Dec: it stood through the side of a level fist)
##   seat      the fist's hollow, in the hand bone's frame, where the prop's bone is put (a Prop_ bone's origin is where the
##             modeller stood the prop, not where the fingers close: the Pilgrim's staff stood 2 cm toward the back of the hand and
##             ran through the hand and the wrist wrap once the wrist had turned it level; the Anchoress's lantern bail and chain
##             stood in the flat of an open palm). "fist" reads the hollow from the fingers once `curl` has closed them
##             (AaaHand.fist_center), "" leaves the bone where it is; the default is "fist" for an upright prop, "" otherwise.
##             The bone moves by the difference, so a clip that swings it keeps its swing
##   absolute  the fingers are put at their REST and curled by `curl` whatever the clip keys (a boss's hand that carries something:
##             its clips key an open or a swinging hand), not curled further from the clip's pose
##   drop      the prop lets go when the rig dies: its bone falls to the floor and lies down (the Bone Abbot's crozier hung level
##             in mid-air above his corpse, round 3 F-06), instead of riding the hand the death clip leaves raised
##   upright_in  the ClipRig states `upright` holds in (none: every state), eased in and out over a few frames: the Bulwark's
##             door-shield stands in its fist while it idles, walks and runs, and the blows, staggers and deaths carry it as their
##             clips key it (14 Dec: the mocap walk's wrist swung the shield flat across its front for a few frames)
##   steady    true: in the `upright_in` states the prop keeps the turn the idle clip gives it, in the body's own frame (turning
##             with its facing, not with a run's lean): its whole turn, not only its length (a door-shield's face tipped flat in
##             the mocap run with its length held up), by `upright`; it still rides the fist. In place of the length-only `upright`
##   keep_off  a bone ("Head") the prop's face must stay clear of: when a clip swings the prop in at it (the Bulwark's
##             door-shield across the helm in the soldier stagger), the prop slides out along its own face's normal
##             until the bone's sphere (keep_r metres round its centre, keep_up metres up the bone) clears it
## No class_name (project rule): const AaaGrip := preload("res://core/enemy/aaa_grip.gd")

const AaaHand := preload("res://core/enemy/aaa_hand.gd")

const FINGERS := ["Index", "Middle", "Ring", "Little"]
const SEGMENTS := ["Proximal", "Intermediate", "Distal"]

var curl := 1.25                  ## radians each finger joint bends
var upright := 0.85
var upright_in: Array = []       ## ClipRig states `upright` holds in ([]: all)
var steady := false
var _steady_off := Quaternion.IDENTITY   ## the prop's turn in the idle clip, in the skeleton's frame
var _steady_n := 0                ## idle frames seen before that turn is taken (the clip settled on the body)
var _up_w := 1.0                  ## how far `upright` holds now (eased toward 1 in those states, 0 out of them)
var absolute := false
var drop := false
var owner_rig = null              ## the ClipRig (for `drop`: it is dead when its `_dead` is set)
var _fall := 0.0
var keep_r := 0.18
var keep_up := 0.1
var _ids := PackedInt32Array()
var _prop := -1
var _prop_axis := Vector3.UP      ## the prop's length in its bone's space (straight up at rest)
var _keep := -1
var _fore := -1                   ## the forearm the prop is strapped to (the prop's face looks away from its axis)
var _hand := -1
var _hollow := Vector3.RIGHT      ## the axis the fingers close round, in the hand bone's space, toward the thumb (knuckle line)
var _seat := Vector3.INF          ## where the fist closes, in the hand bone's space (INF: the prop stays where it is)
var _seat_off := Vector3.ZERO     ## _seat less the prop bone's rest position: what the bone is moved by
var _axes := {}                   ## finger bone -> the axis it bends about, in its own frame (AaaHand.curl_axes)
var _thumb := {}                  ## thumb bone -> rotation: the thumb folded across the fingers (option "thumb"), else the clip's own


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
	g.absolute = bool(opts.get("absolute", false))
	g.drop = bool(opts.get("drop", false))
	g.upright_in = opts.get("upright_in", [])
	if not g.upright_in.is_empty():
		g._up_w = 0.0
	if bool(opts.get("thumb", false)):
		g._thumb = AaaHand.relaxed(sk, side)    # (round 3, a): a closed fist, not a "C" with the thumb out
	g.owner_rig = rig
	g.keep_r = float(opts.get("keep_r", 0.18))
	g.keep_up = float(opts.get("keep_up", 0.1))
	sk.add_child(g)
	g.setup(sk, side, prop, String(opts.get("keep_off", "")))
	g.steady = bool(opts.get("steady", false))
	if String(opts.get("seat", "fist" if g.upright > 0.0 else "")) == "fist" and g._prop >= 0 and sk.get_bone_parent(g._prop) == g._hand:
		g._seat = AaaHand.fist_center(sk, side, g.curl)
		g._seat_off = g._seat - sk.get_bone_rest(g._prop).origin if g._seat != Vector3.INF else Vector3.ZERO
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
	_axes = AaaHand.curl_axes(sk, side)
	_keep = sk.find_bone(keep_off) if keep_off != "" else -1
	_fore = sk.find_bone(side + "LowerArm")
	_hand = sk.find_bone(side + "Hand")
	var ix := sk.find_bone(side + "IndexProximal")
	var lt := sk.find_bone(side + "LittleProximal")
	if _hand >= 0 and ix >= 0 and lt >= 0:
		var knuckles := sk.get_bone_global_rest(ix).origin - sk.get_bone_global_rest(lt).origin
		_hollow = (sk.get_bone_global_rest(_hand).basis.orthonormalized().inverse() * knuckles).normalized()


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for i in _ids:
		# a finger bends about its own X, toward the palm at positive angles (the profile's normalised rests: checked in a close strip)
		var base := sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion() if absolute else sk.get_bone_pose_rotation(i)
		sk.set_bone_pose_rotation(i, base * Quaternion(_axes.get(i, Vector3.RIGHT), curl))
	for i: int in _thumb:
		sk.set_bone_pose_rotation(i, _thumb[i])
	if _prop < 0:
		return
	if drop and owner_rig != null and owner_rig._dead:
		_let_fall(sk)
		return
	if _seat != Vector3.INF:
		sk.set_bone_pose_position(_prop, sk.get_bone_pose_position(_prop) + _seat_off)        # the prop's bone to the fist's hollow
	var par := sk.get_bone_parent(_prop)
	var pg := sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY
	if not upright_in.is_empty():
		var on: bool = owner_rig != null and not owner_rig._dead and upright_in.has(owner_rig._state)
		_up_w = move_toward(_up_w, 1.0 if on else 0.0, delta / 0.14)
	var up := upright * _up_w
	if steady and _steady_n == 0:                      # (the turn the idle clip keys, read from its keys: a foe spawned into a chase never idles)
		_steady_n = 1
		_steady_off = _idle_turn(sk)
	if up > 0.0 and steady:
		var gq := sk.get_bone_global_pose(_prop).basis.orthonormalized().get_rotation_quaternion()
		var turn := gq.slerp(_steady_off, up)
		sk.set_bone_pose_rotation(_prop, pg.basis.orthonormalized().get_rotation_quaternion().inverse() * turn)
	elif up > 0.0:
		var gp := sk.get_bone_global_pose(_prop)
		var cur := (gp.basis * _prop_axis).normalized()
		if cur.dot(Vector3.UP) > -0.99:
			var want := cur.slerp(Vector3.UP, up)
			_close_round(sk, want)
			pg = sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY     # (the hand carried the prop's bone with it)
			gp = sk.get_bone_global_pose(_prop)
			cur = (gp.basis * _prop_axis).normalized()
			var turn := Quaternion(cur, want)
			sk.set_bone_pose_rotation(_prop, (pg.basis.orthonormalized().inverse() * Basis(turn) * gp.basis.orthonormalized()).get_rotation_quaternion())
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


## The prop bone's turn in the skeleton's frame at the idle clip's first key: each bone up the chain at its keyed turn (its rest
## where the clip keys none).
func _idle_turn(sk: Skeleton3D) -> Quaternion:
	# the keyed idle's hold, not the mocap idle's: a man's free arm hangs the shield sideways, a wing off the flank (14 Dec)
	var anim: Animation = null
	if owner_rig != null and owner_rig.archetype != &"":
		anim = preload("res://core/enemy/aaa_clips.gd").keyed(owner_rig.archetype, &"idle")
	var q := Quaternion.IDENTITY
	var b := _prop
	while b >= 0:
		var r := sk.get_bone_rest(b).basis.orthonormalized().get_rotation_quaternion()
		if anim != null:
			var t := anim.find_track(NodePath("%%%s:%s" % [sk.name, sk.get_bone_name(b)]), Animation.TYPE_ROTATION_3D)   # the library's tracks name the skeleton by its unique name
			if t >= 0:
				r = anim.rotation_track_interpolate(t, 0.0)
		q = r * q
		b = sk.get_bone_parent(b)
	return q


## The hand turned at the wrist so its fist's hollow lies along `dir` (thumb toward it): the shortest turn from where the clip has it.
## A hollow within 25 degrees of the OPPOSITE way has no shortest turn (two half-turns tie, and the old code left the hand as the
## clip had it, a pop when the arm swung through): there the hand rolls about its forearm instead, blended across the band.
func _close_round(sk: Skeleton3D, dir: Vector3) -> void:
	if _hand < 0:
		return
	var gh := sk.get_bone_global_pose(_hand)
	var h := (gh.basis * _hollow).normalized()
	var d := h.dot(dir)
	var q := Quaternion(h, dir) if d > -0.9999 else Quaternion.IDENTITY
	if d < -0.6 and _fore >= 0:
		var fa := (gh.origin - sk.get_bone_global_pose(_fore).origin).normalized()
		var axis := fa - h * fa.dot(h)
		if axis.length() > 0.2:
			axis = axis.normalized()
			var flat := dir - axis * dir.dot(axis)
			var qr := Quaternion(axis, h.signed_angle_to(flat.normalized(), axis)) if flat.length() > 0.01 else q
			q = qr if d <= -0.9999 else q.slerp(qr, smoothstep(-0.6, -0.95, d))
	var par := sk.get_bone_parent(_hand)
	var pb := sk.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(_hand, (pb.inverse() * Basis(q) * gh.basis.orthonormalized()).get_rotation_quaternion())


## The dead hand's prop: its bone falls to the rig's floor and its length lies flat.
func _let_fall(sk: Skeleton3D) -> void:
	_fall = minf(_fall + get_process_delta_time() * 1.6, 1.0)
	var par := sk.get_bone_parent(_prop)
	var pg := sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY
	var gp := sk.get_bone_global_pose(_prop)
	var o := gp.origin
	o.y = lerpf(o.y, sk.to_local(Vector3(0.0, owner_rig.global_position.y + 0.12, 0.0)).y, _fall * _fall)
	var ax := (gp.basis * _prop_axis).normalized()
	var flat := Vector3(ax.x, 0.0, ax.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.RIGHT
	var turn := Quaternion(ax, ax.slerp(flat, _fall))
	sk.set_bone_pose_position(_prop, pg.affine_inverse() * o)
	sk.set_bone_pose_rotation(_prop, (pg.basis.orthonormalized().inverse() * Basis(turn) * gp.basis.orthonormalized()).get_rotation_quaternion())
