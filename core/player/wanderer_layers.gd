extends RefCounted
## The wanderer's procedural layers over the mixed clips, moved out of core/player/wanderer_clips.gd (its length): the lean,
## a hit's kick, the twist toward the aim, the look-at and the landing's weight (procedural); the life layers and the cloth's
## and the weather's feel of the body (life); the feet's ground probes, IK and foot locks (ik_tick). Static; `wc` is the
## WandererClips, all on its mixer and state, exactly as before the move.
## Load by path (no class_name): const Layers := preload("res://core/player/wanderer_layers.gd")

const Smooth := preload("res://core/enemy/pose_smooth.gd")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")


## A rotation in the rig's axes (x right, y up, -z forward) as one in the skeleton's (the model is turned round).
static func rq(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(Vector3(-axis.x, axis.y, -axis.z), angle)


static func procedural(wc: Variant, lv: Vector3, acc: Vector3, speed: float, dt: float) -> void:
	# lean: into a turn (roll to the inside), into acceleration (forward), back when braking
	var run := clampf((speed - 3.0) / 4.5, 0.0, 1.0)
	var roll_t := clampf(wc._yaw_rate * speed * 0.014, -0.16, 0.16)
	var pitch_t := clampf(-acc.z * 0.012, -0.12, 0.2) + run * 0.05
	var sx := Smooth.spring(wc._lean.x, wc._lean_v.x, roll_t, 8.0, dt)
	var sy := Smooth.spring(wc._lean.y, wc._lean_v.y, pitch_t, 7.0, dt)
	wc._lean = Vector2(sx.x, sy.x)
	wc._lean_v = Vector2(sx.y, sy.y)
	var lean_q := rq(Vector3.BACK, wc._lean.x) * rq(Vector3.RIGHT, -wc._lean.y)
	wc.mx.rotate_global(wc._b_hips, Quaternion.IDENTITY.slerp(lean_q, 0.2))
	wc.mx.rotate_global(wc._b_spine, Quaternion.IDENTITY.slerp(lean_q, 0.35))
	wc.mx.rotate_global(wc._b_chest, Quaternion.IDENTITY.slerp(lean_q, 0.45))
	# a hit's kick (on top of the authored reaction): the torso and head rock off the blow on a spring
	var kx := Smooth.spring(wc._kick.x, wc._kick_v.x, 0.0, 14.0, dt)
	var ky := Smooth.spring(wc._kick.y, wc._kick_v.y, 0.0, 14.0, dt)
	wc._kick = Vector2(kx.x, ky.x)
	wc._kick_v = Vector2(kx.y, ky.y)
	if wc._kick.length_squared() > 0.00001:
		var kq := rq(Vector3.RIGHT, wc._kick.x * 0.05) * rq(Vector3.BACK, -wc._kick.y * 0.05)
		wc.mx.rotate_global(wc._b_chest, kq)
		wc.mx.rotate_global(wc._b_head, kq)
	# the upper body turned toward the aim (twist: + left), hips holding the run
	var tw := Smooth.spring(wc._twist, wc._twist_v, float(wc.rig.twist), 12.0, dt)
	wc._twist = tw.x
	wc._twist_v = tw.y
	if absf(wc._twist) > 0.002:
		wc.mx.rotate_global(wc._b_spine, rq(Vector3.UP, wc._twist * 0.3))
		wc.mx.rotate_global(wc._b_chest, rq(Vector3.UP, wc._twist * 0.4))
		wc.mx.rotate_global(wc._b_uchest, rq(Vector3.UP, wc._twist * 0.2))
	# look-at: the head leads the eyes' target, within what a neck allows
	var want := Vector2.ZERO
	var tp: Vector3 = wc.rig.look_at_point
	if tp == Vector3.INF:
		tp = wc.rig.idle_ctx.get("look", Vector3.INF)
	if tp != Vector3.INF and wc.rig._head != null:
		var d: Vector3 = wc.rig.global_basis.orthonormalized().inverse() * (tp - wc.rig._head.global_position)
		var yw := atan2(-d.x, -d.z)
		if absf(yw) < 1.7:
			want = Vector2(clampf(yw - wc._twist * 0.9, -1.0, 1.0), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.55, 0.55))
	var ly := Smooth.spring(wc._look.x, wc._look_v.x, want.x, 9.0, dt)
	var lp := Smooth.spring(wc._look.y, wc._look_v.y, want.y, 9.0, dt)
	wc._look = Vector2(ly.x, lp.x)
	wc._look_v = Vector2(ly.y, lp.y)
	if wc._look.length_squared() > 0.00001:
		wc.mx.rotate_global(wc._b_uchest, rq(Vector3.UP, wc._look.x * 0.12))
		wc.mx.rotate_global(wc._b_neck, rq(Vector3.UP, wc._look.x * 0.3) * rq(Vector3.RIGHT, wc._look.y * 0.35))
		wc.mx.rotate_global(wc._b_head, rq(Vector3.UP, wc._look.x * 0.45) * rq(Vector3.RIGHT, wc._look.y * 0.55))
	# the body's weight on a landing (a spring on the hips' height); the breath is WandererMotion's
	var ds := Smooth.spring(wc._dip, wc._dip_v, 0.0, 15.0, dt)
	wc._dip = ds.x
	wc._dip_v = ds.y
	if wc._b_hips >= 0 and absf(wc._dip) > 0.0005:
		var hp: Vector3 = wc.mx.pos[wc._b_hips]
		hp.y += wc._dip * 0.2
		wc.mx.pos[wc._b_hips] = hp


## The life layers (core/player/wanderer_motion.gd) over everything mixed so far, and the cloth's feel of the body's motion
## and the weather's wind.
static func life(wc: Variant, vel: Vector3, lv: Vector3, acc: Vector3, speed: float, on_floor: bool, dt: float) -> void:
	var moving := 0.0
	for i in wc._gn:
		moving += wc._gw[i]
	moving *= wc._dw[0]                                      # the gait layers are a forward walk's (the strafes and backing keep theirs)
	var taken := maxf(maxf(wc._c_w, wc._c2_w), maxf(wc._h_w, maxf(wc._guard_w, maxf(wc._wind_w, wc._charge_w))))
	taken = maxf(taken, float(wc.rig.ride))
	for k in 5:
		taken = maxf(taken, wc._ov[k])
	if wc._state == wc.S_AIR or wc._state == wc.S_MOVE or wc._dead:
		taken = 1.0
	var calm := 1.0 - clampf(taken, 0.0, 1.0)              # (an idle act leaves him his legs)
	taken = maxf(taken, wc._act_w * 0.85)
	var busy: bool = wc.rig.look_at_point != Vector3.INF or wc.rig.idle_ctx.get("look", Vector3.INF) != Vector3.INF
	var hand: Vector3 = wc._bone_xf(wc._b_hand_r).origin if wc._b_hand_r >= 0 else Vector3.ZERO
	wc.motion.air_t = wc._air_t if wc._state == wc.S_AIR else -1.0
	wc.motion.air_vy = vel.y
	wc.motion.air_arms = 1.0 - clampf(maxf(maxf(wc._c_w, wc._c2_w), wc._h_w), 0.0, 1.0)
	wc.motion.tick(lv, acc, wc._yaw_rate, wc._phase, moving, 1.0 if wc._state == wc.S_LOCO else 0.0, 1.0 - clampf(taken, 0.0, 1.0), calm, wc._still_t,
		on_floor, wc.rig.global_transform, hand, busy, wc.wx_force, dt)
	# the cloth is simulated about the hips (a lunge does not fling it): the body's travel and its changes of speed reach
	# it as a force (the hem trails a walk, swings on past a stop), with the weather's wind
	var aw: Vector3 = (vel - wc._vw_prev) / dt
	wc._vw_prev = vel
	aw.y = 0.0
	if aw.length() > 60.0:
		aw = aw.normalized() * 60.0
	wc._aw_f = wc._aw_f.lerp(aw, 1.0 - exp(-18.0 * dt))
	var sb := wc.skel.get_node_or_null(^"Cloth") as SpringBoneSimulator3D       # (a level-of-detail switch rebuilds it)
	if sb != null:
		ClothSprings.weather(sb, wc.motion.cloth_wind - Vector3(vel.x, 0.0, vel.z) * 0.08 - wc._aw_f * 0.03, wc.motion.soak)
	if wc.robe != null:                                    # the skirt feels the weather's wind and the wet itself (its own air)
		wc.robe.wind = wc.motion.robe_wind
		wc.robe.turb = wc.motion.robe_turb
		wc.robe.soak = wc.motion.soak
	if wc.look != null:                                    # (WandererLook: it has weather())
		wc.look.weather(wc.motion.soak, wc.motion.snow)


## Probe the ground under each foot (two rays a tick, as the procedural gait does) and hand the offsets to the IK.
static func ik_tick(wc: Variant, on_floor: bool, dt: float) -> void:
	if wc.ik == null:
		return
	var legs_free: bool = wc.rig.hang < 0.05 and wc.rig.steep < 0.3 and wc.rig.slide < 0.5 and wc.rig.ride < 0.3 and wc._state != wc.S_MOVE
	var on: bool = on_floor and legs_free and wc._state != wc.S_AIR
	var origin: Vector3 = wc.rig.global_position
	wc.ik.plane_y = origin.y
	var space: PhysicsDirectSpaceState3D = Phys.try_space(wc.rig) if on else null
	var a := 1.0 - exp(-16.0 * dt)
	var lowest := 0.0
	var first := true
	for i in 2:
		var dy := 0.0
		var n := Vector3.UP
		if space != null:
			var bx: Vector3 = wc._bone_xf(wc._b_foot[i]).origin
			var p: Vector3 = wc.rig.global_transform * bx
			wc._ray.from = Vector3(p.x, origin.y + 0.7, p.z)
			wc._ray.to = Vector3(p.x, origin.y - 0.9, p.z)
			var hit := space.intersect_ray(wc._ray)
			if not hit.is_empty() and (hit.normal as Vector3).y >= 0.5:
				dy = clampf((hit.position as Vector3).y - origin.y, -0.45, 0.45)
				n = hit.normal
		wc._ik_dy[i] = lerpf(wc._ik_dy[i], dy, a)
		wc._ik_n[i] = wc._ik_n[i].lerp(n, a).normalized()
		lowest = wc._ik_dy[i] if first else minf(lowest, wc._ik_dy[i])
		first = false
	wc._ik_hdy = lerpf(wc._ik_hdy, clampf(lowest, -0.35, 0.2), 1.0 - exp(-10.0 * dt))
	wc.ik.set_tick(wc._ik_hdy + wc.motion.bob, wc._ik_dy, wc._ik_n)    # (the gait's pelvis bob: planted feet stay put)
	if wc._b_toes[0] >= 0 and wc._b_toes[1] >= 0:             # feet held where they came down (core/anim/foot_lock.gd)
		wc._balls[0] = wc._bone_xf(wc._b_toes[0]).origin
		wc._balls[1] = wc._bone_xf(wc._b_toes[1]).origin
		for j in 2:
			wc._ankles[j] = wc._bone_xf(wc._b_foot[j]).origin
			wc._hipj[j] = wc._bone_xf(wc._b_thigh[j]).origin
		wc._locks.update(wc._balls, wc.rig.global_transform, wc.skel.global_basis, wc._hips_k, on and not wc._dead, dt, wc._ankles, wc._hipj)
		wc.ik.set_lock(wc._locks.sk)
		wc.ik.set_hold(wc._b_toes, wc._locks.at, wc._locks.on)        # held balls put exactly on their points in every drawn frame


const FACE_AT := Vector3(0.0, 0.05, 0.04)       ## the void face in the Head bone's space (the cowl's opening), and its size: a
const FACE_K := Vector3(1.0, 0.9, 0.6)          ## head's, inside the hood's walls (9 Dec: the hood is fitted to his head in the mesh,
                                                ## tools/blender/aaa/wanderer_hoodfix.py fit(); 1.2 x 1.1 came through its sides and crown,
                                                ## and at its full depth the void stood out of the opening past the brim, seen from the side)
const HEAD_C := Vector3(0.0, 1.72, 0.04)       ## the head's centre in the model at rest (the hood's lining faces it)


## The void face (CharacterRig._build_face) rides the head socket, which follows this model's Head bone: its +Z is his front (the
## procedural head's was -Z), so it sat 9 cm behind the bone, in the back of the hood, and the model's own head and face showed in
## the cowl (Luke, 1 Dec: "there should be black mist covering the wanderer's face"). Turned round, set to fill the cowl's opening,
## the head under the hood not drawn (its meshes stay: the cloth's capsules fit them). The hood sits on his head in the mesh
## itself since 9 Dec (Luke: "why is the hood so much higher than the face"): the Head bone was posed at 0.85 to draw the cowl
## smaller, which shrank it toward his neck and still left its crown 14 cm over his own.
static func void_face(wc: Variant) -> void:
	var face := wc.rig._head.get_node_or_null(^"Face") as MeshInstance3D if wc.rig._head != null else null
	if face == null:
		return
	face.transform = Transform3D(Basis(Vector3.UP, PI).scaled(FACE_K), FACE_AT)
	var fm := face.mesh as SphereMesh
	if fm != null:
		fm.height = 0.3                              # (0.17 cut the void's top and bottom off before its fade: void_face.gdshader's 0.14)
	for mi: MeshInstance3D in (wc.model as Node).find_children("G_*", "MeshInstance3D", true, false):
		var part := String(mi.name).get_slice("_LOD", 0)
		# (G_Tail, 2 Dec: the hood's tail, a flat strip down the middle of its back, read as a faceted fold: the back is smooth cloth)
		if part in ["G_BodyHead", "G_Hair", "G_Eyes", "G_Irises", "G_Glints", "G_Tail"]:
			mi.visible = false
		elif String(mi.name) == "G_Hood":
			# (its lining is out of the mesh since 2 Dec, tools/blender/aaa/wanderer_hoodfix.py back(): nothing is marked black any more;
			# the plane closes the opening, the hood is its outer wall and its two trim bands)
			_face_plane(mi)
	# (the crown is whole in the mesh since 2 Dec: tools/blender/aaa/wanderer_hoodfix.py sewed the outer wall's seam and the hole at
	# its pole, so the black lid that hid them from below is gone)


## A black face across the cowl's opening (2 Dec, Luke: "why can I see the inner sides of the robe head", "and bottom of the
## opening"): a fan from the brim band's inner edge, 12 mm behind it and 4 mm under the band, skinned with the band's own weights
## (it moves and shrinks with the hood); the sphere void stays behind it for depth. Seen from the side or back the hood hides it.
static func _face_plane(mi: MeshInstance3D) -> void:
	var src := mi.mesh as ArrayMesh
	if src == null:
		return
	var arr := src.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var bpv := bones.size() / maxi(v.size(), 1)
	var c := Vector2(0.0, 1.68)                  # (the opening's middle: it spans 1.54 to 1.82 m on the fitted hood)
	const SECT := 48
	var pick := PackedInt32Array()
	pick.resize(SECT)
	pick.fill(-1)
	for i in v.size():
		# the opening's edge: forward of the head, the vertex nearest the opening's middle (2 Dec: any of them: the lining is out of
		# the mesh; asked to face forward, the band's vertices at the opening's sides, which face sideways, were passed over and the
		# rim there took the top's radius: black crescents outside the band)
		if v[i].z < 0.09 or v[i].y < 1.5:
			continue
		var d := Vector2(v[i].x, v[i].y) - c
		var s := int(fposmod(d.angle(), TAU) / TAU * SECT) % SECT
		if pick[s] < 0 or d.length() < (Vector2(v[pick[s]].x, v[pick[s]].y) - c).length():
			pick[s] = i
	# (9 Dec) where the band has no vertex in a sector the nearest one is the wall's, further out: the black stood past the band
	# there as a wedge. A sector 15% outside the nearer of its neighbours is left to them, as an empty one is
	var r0 := PackedFloat32Array()
	r0.resize(SECT)
	for s in SECT:
		r0[s] = (Vector2(v[pick[s]].x, v[pick[s]].y) - c).length() if pick[s] >= 0 else INF
	for s in SECT:
		var near := INF
		for step: int in [-1, 1]:
			for k in range(1, SECT):
				var o := r0[posmod(s + step * k, SECT)]
				if o < INF:
					near = minf(near, o)
					break
		if r0[s] > near * 1.15:
			pick[s] = -1
	var zf := PackedFloat32Array()            # (how far forward the band's inner edge stands, per sector)
	zf.resize(SECT)
	# the rim: a point in every sector (2 Dec: with the lining's edge out of the mesh the band's own vertices are 5-8 cm apart; a
	# sector with none was skipped, the fan cut straight across and the cowl stood open beside the black): each takes the
	# opening's edge from its own vertex or between its neighbours', the way round is evened, and the rim lies 12 mm behind it
	var rad := PackedFloat32Array()
	var from := PackedInt32Array()
	rad.resize(SECT)
	from.resize(SECT)
	var have := 0
	for s in SECT:
		have += int(pick[s] >= 0)
	if have < 8:
		return
	for s in SECT:                               # (a sector with no vertex: between its neighbours that have one)
		var a := 0
		while pick[(s - a + SECT) % SECT] < 0:
			a += 1
		var b := 0
		while pick[(s + b) % SECT] < 0:
			b += 1
		var qa := pick[(s - a + SECT) % SECT]
		var qb := pick[(s + b) % SECT]
		var t := float(a) / float(maxi(a + b, 1))
		rad[s] = lerpf((Vector2(v[qa].x, v[qa].y) - c).length(), (Vector2(v[qb].x, v[qb].y) - c).length(), t)
		zf[s] = lerpf(v[qa].z, v[qb].z, t)
		from[s] = qa if a <= b else qb
	var pv := PackedVector3Array()
	var pb := PackedInt32Array()
	var pw := PackedFloat32Array()
	var top := -1                                # (the rim's highest vertex: the centre takes its weights, mostly the Head's)
	for s in SECT:
		var i := from[s]
		var r := (rad[(s + SECT - 1) % SECT] + 2.0 * rad[s] + rad[(s + 1) % SECT]) * 0.25 + 0.004
		var z := (zf[(s + SECT - 1) % SECT] + 2.0 * zf[s] + zf[(s + 1) % SECT]) * 0.25
		var ang := (s + 0.5) / SECT * TAU
		pv.append(Vector3(c.x + cos(ang) * r, c.y + sin(ang) * r, z - 0.012))
		for k in bpv:
			pb.append(bones[i * bpv + k])
			pw.append(wts[i * bpv + k])
		if top < 0 or v[i].y > v[top].y:
			top = i
	var rim := pv.size()
	if rim < 8:
		return
	var ctr := Vector3.ZERO
	for p in pv:
		ctr += p
	ctr /= rim
	ctr.z -= 0.03
	pv.append(ctr)
	for k in bpv:
		pb.append(bones[top * bpv + k])
		pw.append(wts[top * bpv + k])
	var nrm := PackedVector3Array()
	nrm.resize(pv.size())
	nrm.fill(Vector3.BACK)
	var ix := PackedInt32Array()
	for k in rim:
		ix.append_array([rim, k, (k + 1) % rim])
	var fa := []
	fa.resize(Mesh.ARRAY_MAX)
	fa[Mesh.ARRAY_VERTEX] = pv
	fa[Mesh.ARRAY_NORMAL] = nrm
	fa[Mesh.ARRAY_BONES] = pb
	fa[Mesh.ARRAY_WEIGHTS] = pw
	fa[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if bpv == 8 else 0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.BLACK
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, mat)
	var face := MeshInstance3D.new()
	face.name = "G_HoodFace"
	face.mesh = am
	face.skin = mi.skin
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.get_parent().add_child(face)
	face.transform = mi.transform
	face.skeleton = mi.skeleton
