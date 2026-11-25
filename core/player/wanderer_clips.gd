extends RefCounted
## The wanderer on authored clips: a skinned model on the shared UmbralHumanoid skeleton (art/models/aaa/wanderer.glb), the
## shared keyframed library's "wanderer" archetype (AaaClips), mixed by hand (core/anim/clip_mixer.gd) from the stride
## phase, with layers, inertialized state changes, foot IK and cloth springs. CharacterRig owns one of these when
## available() and forwards its calls (animate, cast_pose, play_move, hurt_react, jump_start ...); with no model yet it
## is never made and the procedural body is exactly what it was. docs/world_aaa/animation_plan.md has the design.
##
## State graph (one base at a time, every switch inertialized): LOCO (cycles by speed and direction, contact-synced,
## phase by ground covered; turn loops by yaw), ONE (start, stop, pivot, landing), AIR (take-off over the air loops), MOVE
## (roll, hop, vault, climb, mantle, wall-kick, hard landing). Then overlays, the seat, idle acts, upper-body casts and
## blows, held poses, procedural nudges, foot IK with foot locks (LegIK + FootLock), cloth springs. Death holds over all.
## docs/world_aaa/animation_plan.md and docs/world_aaa/wanderer_clips.md have the design and the numbers.
## No class_name (project rule): const WandererClips := preload("res://core/player/wanderer_clips.gd")

const Mixer := preload("res://core/anim/clip_mixer.gd")
const LegIK := preload("res://core/anim/leg_ik.gd")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const FootLock := preload("res://core/anim/foot_lock.gd")
const GaitSync := preload("res://core/anim/gait_sync.gd")
const WandererGear := preload("res://core/player/wanderer_gear.gd")
const Spec := preload("res://core/player/wanderer_clip_spec.gd")
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const Smooth := preload("res://core/enemy/pose_smooth.gd")
const Idles := preload("res://core/player/wanderer_idles.gd")
const WMotion := preload("res://core/player/wanderer_motion.gd")
const RobeCover := preload("res://core/anim/robe_cover.gd")
const RobeSim := preload("res://core/anim/robe_sim.gd")
const WxState := preload("res://core/weather/wx_state.gd")

const MODEL_YAW := PI                 ## the glb faces +Z out of Blender; the rig faces -Z
const HARD_LAND := 11.0               ## m/s down
const MOD_DT_MAX := 1.0 / 30.0        ## the longest frame the modifiers (cloth springs) are stepped by
enum { S_LOCO, S_AIR, S_ONE, S_MOVE }

static var _ok := -1

var rig: Variant                      ## the CharacterRig (untyped: it reads the rig's own state)
var active := false
var model: Node3D
var skel: Skeleton3D
var mx: Mixer
var ik: LegIK
var clips := {}
var cloth: SpringBoneSimulator3D
var _arch := Spec.ARCH                ## the archetype played (his own set, or the library's when his is missing)

var _state := S_LOCO
var _t := 0.0
var _frame := -10
var _skel_in_rig := Transform3D.IDENTITY
# masks
var _m_upper := PackedFloat32Array()
var _m_lower := PackedFloat32Array()
# bones
var _b_hips := -1
var _b_spine := -1
var _b_chest := -1
var _b_uchest := -1
var _b_neck := -1
var _b_head := -1
var _b_foot := PackedInt32Array([-1, -1])
var _sock_bone := PackedInt32Array()
var _sock_node: Array[Node3D] = []
var _prop_staff := -1
var _prop_lantern := -1
# locomotion
var _gn := 0
var _g_speed := PackedFloat32Array()
var _g_clip: Array[Animation] = []          ## [gait * 4 + direction]
var _g_stride := PackedFloat32Array()
var _gw := PackedFloat32Array()             ## gait weights (+ idle last), damped
var _gt := PackedFloat32Array()
var _dw := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
var _dt4 := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
var _phase := 0.0
var _phase_prev := 0.0
var _g_duty := PackedFloat32Array()        ## [gait * 4 + direction]: the share of a cycle a foot is down
var _sync := false
var _ebar := 0.0
var _ang_f := 99.0                          ## the travel direction the strafe weights follow (rate-limited)
const DIR_RATE := 7.0                       ## rad/s: how fast that direction may swing
var _b_toes := PackedInt32Array([-1, -1])
var _locks := FootLock.new()
var _balls := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _ankles := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _hipj := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _b_thigh := PackedInt32Array([-1, -1])
const LOOK := "res://core/player/wanderer_look.gd"
var look = null                             ## the model's glow drivers (when its script is in), by path: not preloaded
var _dead := false                          ## hollowed: the collapse holds until revive()
var _dead_t := 0.0
var _idle_t := 0.0
var _turn_ph := 0.0
var _turn_w := 0.0
var _turn_side := 1.0
var _yaw_prev := 0.0
var _yaw_rate := 0.0
var _lv_prev := Vector3.ZERO
var _acc_l := Vector3.ZERO                  ## the body-local acceleration of this tick
var _spd_hi := 0.0
var _still_t := 0.0
var _speed_prev := 0.0
var _cool := 0.0
# one-shot
var _os: Animation
var _os_t := 0.0
var _os_rate := 1.0
var _os_exit := -1.0
var _os_phase := -1.0
# air
var _was_floor := true
var _vy_prev := 0.0
var _air_t := 0.0
var _aw := PackedFloat32Array([0.0, 0.0, 1.0, 0.0, 0.0])   ## rise, apex... (see _air): rise, fall, apex, far, takeoff
var _jump_t := -1.0
var _jump_clip: Animation                   ## the take-off playing (jump_up, or jump_run off a run)
var _tuck_t := -1.0
var _hips_k := 1.0                          ## this model's pelvis height over the library's (its strides scale by it)
var _dip := 0.0
var _dip_v := 0.0
# moves
var _mv: Animation
var _mv_t := -1.0
var _mv_len := 0.5
var _mv_phase := -1.0
# overlays: hang, steep, slide, beam, glide, ride
var _ov := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _ov_clip: Array[Animation] = []
var _ov_t := 0.0
var _shimmy := 0.0
# upper layers
var _c_clip: Animation
var _c_kind := &""
var _c_t := -1.0
var _c_len := 0.4
var _c_w := 0.0
var _c_planted := false
var _c2_clip: Animation
var _c2_t := 0.0
var _c2_len := 0.4
var _c2_w := 0.0
var _c2_planted := false
var _h_clip: Animation
var _h_t := -1.0
var _h_w := 0.0
var _h_full := false
var _guard_w := 0.0
var _charge_w := 0.0
var _wind_w := 0.0
var _act: Animation
var _act_t := -1.0
var _act_w := 0.0
var _act_wv := 0.0                           ## (layer weights eased on critically damped springs: their speed starts from zero,
var _ov_v := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])   ##  so a layer fading in never kicks the lantern or the hem)
var _hold_v := PackedFloat32Array([0.0, 0.0, 0.0])
# procedural
var _lean := Vector2.ZERO
var _lean_v := Vector2.ZERO
var _look := Vector2.ZERO
var _look_v := Vector2.ZERO
var _twist := 0.0
var _twist_v := 0.0
var _kick := Vector2.ZERO
var _kick_v := Vector2.ZERO
var _tuck := 0.0
# foot IK
var _ik_dy := PackedFloat32Array([0.0, 0.0])
var _ik_n := PackedVector3Array([Vector3.UP, Vector3.UP])
var _ik_hdy := 0.0
var _ik_w := 0.0
var _ik_excl: Array[RID] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _turn_deg := 90.0
var _still_prev := 0.0
var _ov_in := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
## The weather on him, read from WxState each tick (never written); a review scene may stand in for it with
## {dir: Vector2, strength, gale, turbulence, w: {kind: weight}} (empty: WxState).
var wx_force := {}
static var unweight_legs := true            ## (a review may keep the glb's own robe weights to compare: --leg-weights)
static var robe_sim := true                 ## the coat's skirt as real cloth (core/anim/robe_sim.gd); false: the round-8 robe chains
                                            ## and RobeCover (a review's --chains, the before)
var robe: RobeSim = null                    ## the skirt's cloth, when the model carries it
var life := true                            ## the life layers on (a review may switch them off to compare)
var motion := WMotion.new()                 ## the life layers over the clips (gait, breath, weight, inertia, staff, weather)
var _b_hand_r := -1
var _vw_prev := Vector3.ZERO                ## world velocity last tick, and the world acceleration (filtered) the cloth feels
var _aw_f := Vector3.ZERO
var _b_lglass := PackedInt32Array([-1, -1])   ## the lantern's swinging chain (bail, foot): its light rides the glass between them


## True when the wanderer's model and its clip library are in the project.
static func available() -> bool:
	if _ok < 0:
		_ok = 1 if ResourceLoader.exists(Spec.MODEL) and (AaaClips.has(Spec.ARCH) or AaaClips.has(Spec.LIB_ARCH)) else 0
	return _ok == 1


func setup(r: Variant) -> bool:
	rig = r
	_arch = Spec.ARCH if AaaClips.has(Spec.ARCH) else Spec.LIB_ARCH       # his own set (baked on his skeleton) when it is in
	clips = AaaClips.clips(_arch)
	if not Spec.missing(clips).is_empty():
		push_warning("WandererClips: the library lacks %s" % str(Spec.missing(clips)))
		return false
	var ps := load(Spec.MODEL) as PackedScene
	if ps == null:
		return false
	model = ps.instantiate() as Node3D
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		model.free()
		return false
	model.name = "AaaModel"
	model.rotation.y = MODEL_YAW
	if unweight_legs and not robe_sim:                     # the robe hangs from its chains, not from the legs (robe_cover.gd)
		RobeCover.unweight_legs(model, PackedStringArray(["G_Coat"]))
	rig.add_child(model)
	if ResourceLoader.exists(LOOK):                        # the model's glow drivers and LODs (the model branch's wanderer_look.gd)
		look = (load(LOOK) as GDScript).new()
		look.setup(model)
	skel = found[0] as Skeleton3D
	mx = Mixer.new()
	mx.cubic = true                                     # his clips: speed continuous through the 30 fps keys
	mx.setup(skel)
	_skel_in_rig = rig.global_transform.affine_inverse() * skel.global_transform if rig.is_inside_tree() else Transform3D(Basis(Vector3.UP, MODEL_YAW), Vector3.ZERO) * skel.transform
	var hb := skel.find_bone("Hips")
	if hb >= 0:                                         # strides are metres for the skeleton they were keyed on: scale to this body
		_hips_k = maxf(skel.get_bone_global_rest(hb).origin.y, 0.3) / AaaClips.reference_hips(_arch)
	_bones()
	_gaits()
	_overlay_clips()
	_turn_deg = maxf(float(AaaClips.clip_info(_arch, &"turn_l").get(&"degrees", 90.0)), 10.0)
	_ik_setup()                                         # before the cloth: the springs see the legs where the IK put them
	if robe_sim and skel.has_meta(&"cloth_push_mats") and skel.get_node_or_null(^"G_Coat") != null:
		skel.set_meta(&"robe_sim", "G_Coat")             # the skirt as cloth (ClothSprings.attach builds core/anim/robe_sim.gd)
	cloth = ClothSprings.attach(skel)
	robe = skel.get_node_or_null(^"RobeSim") as RobeSim
	# the modifiers (foot IK, cloth springs, soft collision) are stepped by frame() with the frame's time capped: the springs
	# integrate per call, so one long frame (a load, a hitch) flung the lantern and the hem and they rang for half a second
	skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	motion.setup(mx, clips)
	_b_lglass = PackedInt32Array([skel.find_bone("Cloth_lantern_0_0"), skel.find_bone("Cloth_lantern_0_1")])
	if rig._lantern_light != null and _b_lglass[0] >= 0 and _b_lglass[1] >= 0:
		rig._lantern_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF    # placed each drawn frame
	_b_hand_r = mx.bone("RightHand")
	active = true
	if rig._skel != null:
		rig._skel.visible = false                       # the procedural body's merged mesh: the model replaces it
	return true


func _bones() -> void:
	_b_hips = mx.bone("Hips")
	_b_spine = mx.bone("Spine")
	_b_chest = mx.bone("Chest")
	_b_uchest = mx.bone("UpperChest")
	if _b_uchest < 0:
		_b_uchest = _b_chest
	_b_neck = mx.bone("Neck")
	_b_head = mx.bone("Head")
	_b_foot[0] = mx.bone("LeftFoot")
	_b_foot[1] = mx.bone("RightFoot")
	_b_toes = PackedInt32Array([mx.bone("LeftToes"), mx.bone("RightToes")])
	_b_thigh = PackedInt32Array([mx.bone("LeftUpperLeg"), mx.bone("RightUpperLeg")])
	_locks.setup(skel, _b_toes, _skel_in_rig, PackedInt32Array([_b_thigh[0], mx.bone("LeftLowerLeg"), _b_foot[0], _b_thigh[1],
		mx.bone("RightLowerLeg"), _b_foot[1]]))                # each model's own toe height is its ground contact, its legs' reach
	_prop_staff = mx.bone(Spec.BONE_STAFF)
	_prop_lantern = mx.bone(Spec.BONE_LANTERN)
	_m_upper = mx.make_mask({"Hips": 0.0, "Spine": 0.55, "Chest": 1.0, "LeftUpperLeg": 0.0, "RightUpperLeg": 0.0, "Prop_Staff": 1.0, "Prop_Lantern": 1.0})
	_m_lower = mx.make_mask({"Hips": 1.0, "Spine": 0.45, "Chest": 0.0, "LeftUpperLeg": 1.0, "RightUpperLeg": 1.0})
	for k: String in Spec.SOCKET_BONES:
		var n: Node3D = rig.socket(k)
		var bi: int = mx.bone(Spec.SOCKET_BONES[k])
		if n != null and bi >= 0:
			_sock_node.append(n)
			_sock_bone.append(bi)


func _gaits() -> void:
	var names: Array[StringName] = []
	for g in Spec.GAITS:
		if clips.has(g):
			names.append(g)
	_gn = names.size()
	_g_speed.resize(_gn)
	_g_stride.resize(_gn * 4)
	_g_duty.resize(_gn * 4)
	_g_clip.resize(_gn * 4)
	_gw.resize(_gn + 1)
	_gt.resize(_gn + 1)
	_gw[_gn] = 1.0
	for i in _gn:
		var fwd: Animation = clips[names[i]]
		var info := AaaClips.clip_info(_arch, names[i])
		_g_speed[i] = float(info.get(&"speed", 1.5 + 1.5 * i)) * _hips_k
		for d in 4:
			var nm := StringName(String(names[i]) + Spec.DIR_SUFFIX[d])
			var a: Animation = clips.get(nm, fwd)
			_g_clip[i * 4 + d] = a
			var di := AaaClips.clip_info(_arch, nm)
			_g_stride[i * 4 + d] = float(di.get(&"stride", info.get(&"stride", 1.0))) * _hips_k
			_g_duty[i * 4 + d] = float(di.get(&"duty", info.get(&"duty", -1.0)))


func _overlay_clips() -> void:
	_ov_clip.resize(6)
	var k := 0
	for key: StringName in [&"hang", &"steep", &"slide", &"beam", &"glide"]:
		_ov_clip[k] = clips.get(Spec.OVERLAYS[key]) as Animation
		k += 1


func _ik_setup() -> void:
	var m := LegIK.new()
	m.name = "FootIK"
	m.hips = _b_hips
	var ok := m.add_chain(skel, "LeftUpperLeg", "LeftLowerLeg", "LeftFoot")
	ok = m.add_chain(skel, "RightUpperLeg", "RightLowerLeg", "RightFoot") and ok
	if not ok:
		m.free()
		return
	skel.add_child(m)
	ik = m
	var body := rig.get_parent() as CollisionObject3D
	if body != null:
		_ik_excl.append(body.get_rid())
	_ray.collision_mask = 1 | 16
	_ray.exclude = _ik_excl


# --- the calls CharacterRig forwards -----------------------------------------------------------------------------------

func jump() -> void:
	_jump_t = 0.0
	_jump_clip = clips.get(&"jump_run" if _lv_prev.length() > 3.0 and clips.has(&"jump_run") else &"jump_up") as Animation
	_state = S_AIR
	_air_t = 0.0
	mx.inertialize(0.07)


func tuck() -> void:
	_tuck_t = 0.0


## A cast, strike or interaction pose (CharacterRig.cast_pose): `len` and `peak` are the rig's gameplay numbers.
func cast(kind: StringName, len: float, peak: float) -> void:
	var row: Array = Spec.CASTS.get(kind, [])
	if row.is_empty():
		return
	var a: Animation = Spec.pick(clips, row[0])
	if a == null:
		return
	if kind == _c_kind and _c_t >= 0.0 and _c_w > 0.05:
		_c_t = minf(_c_t, peak)                 # a repeat while the last is still out: pick up from the held beat
		return
	if _c_clip != null and _c_t >= 0.0:          # the one before fades out under the new
		_c2_clip = _c_clip
		_c2_t = _c_t
		_c2_len = _c_len
		_c2_w = _c_w
		_c2_planted = _c_planted
	_c_clip = a
	_c_kind = kind
	_c_t = 0.0
	_c_len = maxf(len, 0.1)
	_c_planted = bool(row[1])


func move(kind: StringName, len: float, side: float) -> void:
	var nm: StringName = Spec.MOVES.get(kind, &"")
	if nm == &"":
		return
	var a: Animation = clips.get(StringName(String(nm) + ("_l" if side < 0.0 else "_r"))) as Animation
	if a == null:
		a = Spec.pick(clips, nm)
	if a == null:
		return
	_mv = a
	_mv_t = 0.0
	_mv_len = maxf(len, 0.05)
	_mv_phase = float(AaaClips.clip_info(_arch, nm).get(&"phase_out", -1.0))
	_state = S_MOVE
	_os = null
	mx.inertialize(0.08)


## Death (Player hollowed): the collapse plays once and holds on the ground until revive().
func die() -> void:
	if _dead or not clips.has(&"death"):
		return
	_dead = true
	_dead_t = 0.0
	_c_t = -1.0
	_c_w = 0.0
	_c2_clip = null
	_h_t = -1.0
	_act = null
	mx.inertialize(0.06)


## Back on his feet (the respawn has already moved him): the idle, eased in.
func revive() -> void:
	if not _dead:
		return
	_dead = false
	_state = S_LOCO
	_mv = null
	_os = null
	if ik != null:
		ik.reset_tick()
	_locks.clear()
	if robe != null:                                    # the respawn moved him: the skirt starts again as cut
		robe.reset()
	mx.inertialize(0.15)


func cancel() -> void:
	if _state == S_MOVE or _state == S_ONE:
		_state = S_LOCO
		mx.inertialize(0.1)
	_mv = null
	_mv_t = -1.0
	_os = null
	_c_t = -1.0
	_c_w = 0.0
	_h_t = -1.0


## A blow taken: `dir` is body-local (x right, y forward) where it came from; `amount` its weight.
func hit(dir: Vector2, amount: float) -> void:
	var heavy := amount >= 18.0
	var nm := &"hit_f"
	if dir.y < -0.6:
		nm = &"hit_b"
	elif absf(dir.x) > 0.5:
		nm = &"hit_r" if dir.x > 0.0 else &"hit_l"
	if heavy:
		nm = StringName(String(nm).replace("hit_", "hit_heavy_"))
	var a: Animation = Spec.pick(clips, nm)
	_kick_v += Vector2(dir.y, dir.x) * (5.0 + amount * 0.12)
	if a == null:
		return
	_h_clip = a
	_h_t = 0.0
	_h_full = heavy
	if heavy:
		mx.inertialize(0.04)


func bump(rise: float) -> void:
	_dip_v -= clampf(rise, 0.0, 0.4) * 1.4


# --- the tick ----------------------------------------------------------------------------------------------------------

func tick(vel: Vector3, on_floor: bool, dt: float) -> void:
	if dt <= 0.0 or mx == null:
		return
	_t += dt
	var body: Basis = rig.global_basis.orthonormalized()
	var lv := body.inverse() * Vector3(vel.x, 0.0, vel.z)
	var speed := lv.length()
	var yaw: float = rig.global_rotation.y
	var dyaw := wrapf(yaw - _yaw_prev, -PI, PI)
	_yaw_prev = yaw
	_yaw_rate = lerpf(_yaw_rate, dyaw / dt, 1.0 - exp(-14.0 * dt))
	var acc := (lv - _lv_prev) / dt
	_acc_l = acc
	_lv_prev = lv
	_cool = maxf(_cool - dt, 0.0)
	_spd_hi = maxf(speed, _spd_hi * exp(-1.6 * dt))
	_still_prev = _still_t
	_still_t = _still_t + dt if speed < 0.25 else 0.0
	var ang := atan2(lv.x, -lv.z) if speed > 0.3 else 0.0

	if _dead:                                           # the collapse, held on its last frame; nothing layered over it
		_dead_t += dt
		mx.begin()
		var dc: Animation = clips[&"death"]
		mx.blend(dc, minf(_dead_t, dc.length), 1.0)
		mx.commit(dt)
		_sockets()
		_ik_tick(on_floor, dt)
		_frame = Engine.get_physics_frames()
		return
	_ground_events(vel, on_floor, speed, ang, dt)
	mx.begin()
	match _state:
		S_AIR:
			_air(vel.y, dt)
		S_ONE:
			_one_shot(lv, speed, dt)
		S_MOVE:
			_move_tick(speed, dt)
		_:
			_loco(lv, speed, dyaw, dt)
	_overlays(speed, dt)
	# the seat eased in and out (a mount or dismount that sets ride at once snapped him out of the saddle in a frame)
	var rw := float(rig.ride)
	_ov[5] = lerpf(_ov[5], rw, 1.0 - exp(-10.0 * dt)) if absf(rw - _ov[5]) > 0.002 else rw
	WandererGear.seat(mx, clips, rig, _t, _ov[5])
	_acts(speed, on_floor, dt)
	_upper(speed, dt)
	_hold(dt)
	_procedural(lv, acc, speed, dt)
	if life:
		_life(vel, lv, acc, speed, on_floor, dt)
	else:
		motion.bob = 0.0
		mx.rotate_global(_b_chest, _rq(Vector3.RIGHT, -sin(_t * 1.55) * 0.008))     # (the breath before the layers)
	mx.commit(dt)
	_sockets()
	_ik_tick(on_floor, dt)
	_speed_prev = speed
	_vy_prev = vel.y
	_was_floor = on_floor
	_frame = Engine.get_physics_frames()


## Draw the pose between the last two ticks (CharacterRig._process).
func frame() -> void:
	if mx == null:
		return
	var live: bool = (rig.render_placed or rig.is_physics_interpolated_and_enabled()) and Engine.get_physics_frames() - _frame < 2
	mx.apply(Engine.get_physics_interpolation_fraction() if live else 1.0)
	if ik != null:
		ik.interp = live        # the foot IK's tick numbers (locks, ground) drawn at the same point as the pose: a hold
		                        # drawn a tick behind the pose it corrects slid the foot by a tick of the clip's motion
	if robe != null:                                    # the skirt's cloth steps the frame's real time (it substeps; a stall
		robe.step_dt = rig.get_process_delta_time()          # past 0.25 s resets it to the cut)
	skel.advance(clampf(rig.get_process_delta_time(), 0.0, MOD_DT_MAX))
	# the lantern's light swings with its glass (the spring chain under the bail), not with the hand: the light on the robe
	# and the ground moves as the lantern does
	if _b_lglass[0] >= 0 and _b_lglass[1] >= 0 and _prop_lantern >= 0 and rig._lantern_light != null:
		var g := skel.get_bone_global_pose(_b_lglass[0]).origin.lerp(skel.get_bone_global_pose(_b_lglass[1]).origin, 0.6)
		rig._lantern_light.position = skel.get_bone_global_pose(_prop_lantern).affine_inverse() * g


# --- base states --------------------------------------------------------------------------------------------------------

func _ground_events(vel: Vector3, on_floor: bool, speed: float, ang: float, dt: float) -> void:
	if _state == S_MOVE:
		return
	if on_floor and (not _was_floor or (_state == S_AIR and _air_t > 0.3)):     # touchdown (or a jump that never left the floor)
		var impact := maxf(-_vy_prev, 0.0)
		var nm := &""
		if impact >= HARD_LAND:
			nm = &"land_hard"
		elif impact >= 6.0:
			nm = &"land_soft"
		elif impact >= 3.0:
			nm = &"land_light"
		if speed > 3.5 and nm != &"" and clips.has(StringName(String(nm) + "_run")):
			nm = StringName(String(nm) + "_run")
		_dip_v -= clampf(impact / 12.0, 0.0, 1.0) * (0.5 if clips.has(nm) else 1.4)
		_jump_t = -1.0
		if nm != &"" and clips.has(nm):
			_begin_one(nm, 1.0, 0.07, dt)
		else:
			_state = S_LOCO
			mx.inertialize(0.12)
		return
	if not on_floor and _was_floor and _state != S_AIR:    # walked off an edge (a jump has already set AIR)
		_state = S_AIR
		_air_t = 0.0
		_os = null
		mx.inertialize(0.15)
		return
	if _state != S_LOCO or not on_floor or _cool > 0.0:
		return
	# starts, stops and pivots out of the locomotion
	if _speed_prev < 0.3 and speed >= 0.55 and _still_prev >= 0.1:
		var sn := &"start_f"
		if ang > 2.3 or ang < -2.3:
			# a reversal: the clip that turns the way the facing is going round (start_b left, start_b_r right); the
			# stick's side when the facing has not moved yet
			var right := _yaw_rate < -0.05 if absf(_yaw_rate) > 0.05 else ang > 0.0
			sn = &"start_b_r" if right and clips.has(&"start_b_r") and not rig.lock else &"start_b"
		elif ang > 0.8:
			sn = &"start_r"
		elif ang < -0.8:
			sn = &"start_l"
		if rig.lock and sn != &"start_f":                  # locked on: the push without the turn, into the strafe
			sn = StringName("l" + String(sn))
		if clips.has(sn):
			_begin_one(sn, 1.0, 0.05, dt)
			_os_phase = float(AaaClips.clip_info(_arch, sn).get(&"phase_out", 0.0))
			motion.start_kick(speed)                    # (round 9: the weight thrown into the first step)
			return
	if _spd_hi > 1.2 and speed < 0.6 and _speed_prev >= 0.6:      # (round 7: a walk stops on its feet too, was 2.4)
		var kind := &"stop_run" if _spd_hi > 5.8 else (&"stop_jog" if _spd_hi > 3.6 else &"stop_walk")
		var foot := StringName(String(kind) + ("_l" if _phase >= 0.5 else "_r"))     # the foot in the air plants next
		if not clips.has(foot):
			foot = kind
		if clips.has(foot):
			_begin_one(foot, 1.0, 0.06, dt)
			if _os_exit < 0.0:
				_os_exit = _os.length * 0.8
			motion.stop_kick(_spd_hi)                   # (round 9: he settles over the planted feet, and shifts his weight soon)
			_spd_hi = 0.0
			return
	if speed < 0.25 and _speed_prev >= 0.25 and _spd_hi > 0.5:     # a stroll halting under the stop clips' speed
		motion.stop_kick(_spd_hi)
	# a reversal at speed: the pivot is planned from the moment the run starts to turn back (the body still going forward),
	# which is when the push against the run is harder than any brake (the Player's brake is 14/s + 8 m/s^2)
	var against := -_acc_l.dot(_lv_prev / speed) if speed > 0.01 else 0.0
	var rev := speed > 2.0 and against > 14.0 * speed + 30.0
	if (rev or (speed > 2.0 and (ang > 2.0 or ang < -2.0))) and not rig.lock:
		var pn := &"pivot_l" if (_acc_l.x < 0.0 if rev else ang < 0.0) else &"pivot_r"
		if clips.has(pn):
			_begin_one(pn, 1.0, 0.05, dt)
			_cool = 0.6


func _begin_one(nm: StringName, rate: float, halflife: float, dt: float) -> void:
	_state = S_ONE
	_os = clips[nm]
	_os_t = 0.0
	_os_rate = rate
	var info := AaaClips.clip_info(_arch, nm)
	_os_phase = float(info.get(&"phase_out", -1.0))      # a clip that ends in a cycle (start, pivot, running landing)
	_os_exit = float(info.get(&"exit", -1.0))
	mx.inertialize_from(halflife, _os, 0.0, dt * rate)  # the clip plays from dt this tick: its own first tick is shown


func _one_shot(lv: Vector3, speed: float, dt: float) -> void:
	_os_t += dt * _os_rate
	if _os == null or _os_t >= _os.length or (_os_exit > 0.0 and _os_t >= _os_exit and speed > 1.2):
		if _os_phase >= 0.0:
			_phase = _os_phase
		_os = null
		_state = S_LOCO
		_cool = 0.15
		mx.inertialize(0.08)
		_loco(lv, speed, 0.0, dt)
		return
	mx.blend(_os, _os_t, 1.0)


func _loco(lv: Vector3, speed: float, dyaw: float, dt: float) -> void:
	var n := _gn
	# gait weights by speed: idle <-> the slowest cycle, then neighbours on the ladder
	_gt.fill(0.0)
	if n == 0 or speed < 0.05:
		_gt[n] = 1.0
	elif speed < _g_speed[0]:
		var u := speed / _g_speed[0]
		_gt[0] = u
		_gt[n] = 1.0 - u
	else:
		var placed := false
		for i in n - 1:
			if speed <= _g_speed[i + 1]:
				var u2 := smoothstep(0.0, 1.0, (speed - _g_speed[i]) / maxf(_g_speed[i + 1] - _g_speed[i], 0.01))
				_gt[i] = 1.0 - u2
				_gt[i + 1] = u2
				placed = true
				break
		if not placed:
			_gt[n - 1] = 1.0
	var a := 1.0 - exp(-12.0 * dt)
	var moving := 0.0
	for i in n + 1:
		_gw[i] = lerpf(_gw[i], _gt[i], a)
		if i < n:
			moving += _gw[i]
	# direction weights (front, back, left, right) from where he travels against where he faces; the direction itself is
	# turned toward the stick's at a limited rate, so a swing of the stick walks the feet round rather than swapping them
	if speed > 0.3:
		var want_ang := atan2(lv.x, -lv.z)
		if _ang_f > 9.0:
			_ang_f = want_ang
		var dang := wrapf(want_ang - _ang_f, -PI, PI)
		_ang_f = wrapf(_ang_f + clampf(dang * (1.0 - exp(-14.0 * dt)), -DIR_RATE * dt, DIR_RATE * dt), -PI, PI)
		var ang := _ang_f
		var c := cos(ang)
		var s := sin(ang)
		_dt4[0] = maxf(c, 0.0) * maxf(c, 0.0)
		_dt4[1] = maxf(-c, 0.0) * maxf(-c, 0.0)
		_dt4[2] = maxf(-s, 0.0) * maxf(-s, 0.0)
		_dt4[3] = maxf(s, 0.0) * maxf(s, 0.0)
		var tot := _dt4[0] + _dt4[1] + _dt4[2] + _dt4[3]
		for d in 4:
			_dt4[d] /= maxf(tot, 0.0001)
	for d in 4:
		_dw[d] = lerpf(_dw[d], _dt4[d], a)
	# the phase: ground covered over the blended stride. Cycles of one class (all running, or all walking) are also synced
	# by their foot contacts: each is sampled where its own lift-offs fall at the blend's (touchdowns are at 0 and 0.5 in
	# every cycle), and the phase runs so the blended stance foot travels exactly at the ground speed.
	if moving > 0.02:
		var stride := 0.0
		var wsum := 0.0
		var ebar := 0.0
		var lsum := 0.0
		var run_c := 0
		var walk_c := 0
		for i in n:
			for d in 4:
				var wd0 := _gw[i] * _dw[d]
				var k := i * 4 + d
				stride += wd0 * _g_stride[k]
				if wd0 < 0.01:
					continue
				var du := _g_duty[k]
				if du >= 0.5:
					walk_c += 1
				else:
					run_c += 1
				wsum += wd0
				ebar += wd0 * GaitSync.event(du)
				lsum += wd0 * _g_stride[k] * du
		stride /= moving
		_sync = (run_c == 0 or walk_c == 0) and wsum > 0.0 and _g_duty[0] > 0.0
		_ebar = ebar / maxf(wsum, 0.0001)
		var rate := speed / maxf(stride, 0.2)
		if _sync:
			var dbar := _ebar if run_c > 0 else _ebar + 0.5
			rate = speed * dbar / maxf(lsum / wsum, 0.05)
		_phase_prev = _phase
		_phase = fposmod(_phase + rate * dt, 1.0)
		if speed > 0.8 and floorf(_phase * 2.0) != floorf(_phase_prev * 2.0) and _was_floor:
			rig._footstep(speed)
	_idle_t += dt
	var idle: Animation = clips.get(&"idle_tired") if float(rig.idle_ctx.get("tired", 0.0)) > 0.5 and clips.has(&"idle_tired") else clips[&"idle"]
	mx.blend(idle, _idle_t, _gw[n])
	for i in n:
		if _gw[i] < 0.01:
			continue
		for d in 4:
			var wd := _gw[i] * _dw[d]
			if wd < 0.01:
				continue
			var clip := _g_clip[i * 4 + d]
			mx.blend(clip, (GaitSync.local(_phase, _ebar, _g_duty[i * 4 + d]) if _sync else _phase) * clip.length, wd)
	# turning on the spot: the turn loop plays by the yaw covered, the feet stepping round
	_turn_side = signf(dyaw) if absf(dyaw) > 0.0001 else _turn_side     # a still frame never flips the loop's side
	var tl: Animation = clips.get(&"turn_l" if _turn_side > 0.0 else &"turn_r") as Animation
	var want := smoothstep(0.5, 2.0, absf(_yaw_rate)) * (1.0 - smoothstep(0.2, 0.6, speed))
	_turn_w = lerpf(_turn_w, want if tl != null else 0.0, 1.0 - exp(-10.0 * dt))
	if tl != null and _turn_w > 0.01:
		_turn_ph = fposmod(_turn_ph + absf(dyaw) * 57.2958 / _turn_deg, 1.0)
		mx.over(tl, _turn_ph * tl.length, _turn_w)


func _air(vy: float, dt: float) -> void:
	_air_t += dt
	var rise := clampf(vy / 4.0, 0.0, 1.0)
	var fall := clampf(-vy / 5.0, 0.0, 1.0)
	var far := smoothstep(9.0, 14.0, -vy)
	var a := 1.0 - exp(-14.0 * dt)
	_aw[0] = lerpf(_aw[0], rise, a)
	_aw[1] = lerpf(_aw[1], fall * (1.0 - far), a)
	_aw[2] = lerpf(_aw[2], maxf(1.0 - maxf(rise, fall), 0.0), a)
	_aw[3] = lerpf(_aw[3], fall * far, a)
	mx.blend(Spec.pick(clips, &"air_rise"), _air_t, _aw[0])
	mx.blend(clips[&"air_fall"], _air_t, _aw[1])
	mx.blend(Spec.pick(clips, &"air_apex"), _air_t, _aw[2])
	mx.blend(Spec.pick(clips, &"air_fall_far"), _air_t, _aw[3])
	if _jump_t >= 0.0:
		var ju: Animation = _jump_clip
		if ju == null:
			_jump_t = -1.0
		else:
			_jump_t += dt
			mx.over(ju, _jump_t, 1.0 - smoothstep(ju.length * 0.7, ju.length, _jump_t))
			if _jump_t >= ju.length:
				_jump_t = -1.0
	if _tuck_t >= 0.0:
		var dj: Animation = clips.get(&"double_jump") as Animation
		if dj == null:
			_tuck_t = -1.0
		else:
			_tuck_t += dt
			mx.over(dj, _tuck_t, 1.0 - smoothstep(dj.length * 0.6, dj.length, _tuck_t))
			if _tuck_t >= dj.length:
				_tuck_t = -1.0


func _move_tick(speed: float, dt: float) -> void:
	_mv_t += dt
	if _mv == null or _mv_t >= _mv_len:
		_mv = null
		_mv_t = -1.0
		_state = S_LOCO
		if _mv_phase >= 0.0 and speed > 1.5:             # a move that ends in the run's stance hands to it in step
			_phase = _mv_phase
			for i in _gn + 1:
				_gw[i] = 0.0
			_gw[mini(2, _gn - 1)] = 1.0
			mx.inertialize(0.06)
			_loco(Vector3(0.0, 0.0, -speed), speed, 0.0, dt)
			return
		mx.inertialize(0.12)
		mx.blend(clips[&"idle"], _idle_t, 1.0)
		return
	mx.blend(_mv, _mv_t / _mv_len * _mv.length, 1.0)


# --- layers over the base -----------------------------------------------------------------------------------------------

func _overlays(speed: float, dt: float) -> void:
	_ov_in[0] = rig.hang
	_ov_in[1] = rig.steep
	_ov_in[2] = rig.slide
	_ov_in[3] = rig.beam
	_ov_in[4] = rig.glide
	var a := 1.0 - exp(-14.0 * dt)
	_ov_t += dt
	for k in 5:
		var so := Smooth.spring(_ov[k], _ov_v[k], _ov_in[k], 22.0, dt)
		_ov[k] = clampf(so.x, 0.0, 1.0)
		_ov_v[k] = so.y
		var clip := _ov_clip[k]
		if clip != null and _ov[k] > 0.01:
			if k == 3:                                      # the beam: arms out over a walk that keeps walking
				_layer(clip, fposmod(_ov_t, clip.length) / clip.length, _ov[k], 1.0 - smoothstep(0.3, 1.0, speed))
			else:
				mx.over(clip, _ov_t, _ov[k])
	_shimmy = lerpf(_shimmy, float(rig.hang_shimmy), a)
	if _ov[0] > 0.01 and absf(_shimmy) > 0.05:
		var sh: Animation = clips.get(&"hang_shimmy_r" if _shimmy > 0.0 else &"hang_shimmy_l") as Animation
		if sh != null:
			mx.over(sh, _ov_t, _ov[0] * absf(_shimmy))



func _acts(speed: float, on_floor: bool, dt: float) -> void:
	# idle acts: after a while standing, one of the ten (chosen by the night round him) plays over the body
	var still: bool = on_floor and speed < 0.2 and _c_t < 0.0 and rig.hang < 0.01 and rig.ride < 0.01 and not rig.lock and _state == S_LOCO
	rig._still = rig._still + dt if still else 0.0
	if _act == null:
		if still and rig._still > rig._ia_next:
			var k: int = Idles._choose(rig, rig.idle_ctx)
			var a: Animation = clips.get(Spec.IDLE_ACTS[k]) as Animation
			rig._ia_last = k
			rig._ia_next = rig._still + rig._rng.randf_range(4.0, 9.0)
			if a != null:
				_act = a
				_act_t = 0.0
		return
	_act_t += dt
	var u := _act_t / maxf(_act.length, 0.1)
	var tgt := 1.0 if still and u < 0.8 else 0.0
	var sa := Smooth.spring(_act_w, _act_wv, tgt, 11.0 if tgt > 0.5 else 13.0, dt)
	_act_w = clampf(sa.x, 0.0, 1.0)
	_act_wv = sa.y
	if u >= 1.0 or (not still and _act_w < 0.01):
		_act = null
		_act_w = 0.0
		_act_wv = 0.0
		return
	mx.over(_act, _act_t, _act_w)


func _upper(speed: float, dt: float) -> void:
	var lower := 1.0 - smoothstep(0.4, 2.0, speed)
	if _c2_clip != null:
		_c2_t += dt
		_c2_w = lerpf(_c2_w, 0.0, 1.0 - exp(-16.0 * dt))
		if _c2_w < 0.01 or _c2_t >= _c2_len:
			_c2_clip = null
		else:
			_layer(_c2_clip, _c2_t / _c2_len, _c2_w, lower if _c2_planted else 0.0)
	if _c_t >= 0.0:
		_c_t += dt
		var u := _c_t / _c_len
		_c_w = lerpf(_c_w, 1.0 if u < 0.8 else 0.0, 1.0 - exp(-(24.0 if u < 0.8 else 12.0) * dt))
		rig._cast_glow = sin(clampf(u, 0.0, 1.0) * PI)
		rig._cast_k = _c_w
		if u >= 1.0 or (u > 0.8 and _c_w < 0.01):
			_c_t = -1.0
			_c_w = 0.0
			rig._cast_glow = 0.0
			rig._cast_k = 0.0
		else:
			_layer(_c_clip, u, _c_w, lower if _c_planted else 0.0)
	if _h_t >= 0.0:
		_h_t += dt
		var hl := _h_clip.length
		_h_w = lerpf(_h_w, 1.0 if _h_t < hl * 0.7 else 0.0, 1.0 - exp(-(24.0 if _h_t < hl * 0.7 else 10.0) * dt))
		if _h_t >= hl or (_h_t > hl * 0.7 and _h_w < 0.01):
			_h_t = -1.0
			_h_w = 0.0
		elif _h_full:
			mx.over(_h_clip, _h_t, _h_w)
		else:
			_layer(_h_clip, _h_t / hl, _h_w, 0.0)


## One upper-body clip at fraction `u` of its length; its legs too (`lower` 0..1) when planted.
func _layer(a: Animation, u: float, w: float, lower: float) -> void:
	mx.over(a, u * a.length, w, _m_upper)
	if lower > 0.01:
		mx.over(a, u * a.length, w * lower, _m_lower)


func _hold(dt: float) -> void:
	var sg := Smooth.spring(_guard_w, _hold_v[0], float(rig.guard), 26.0, dt)
	_guard_w = clampf(sg.x, 0.0, 1.0)
	_hold_v[0] = sg.y
	var sw := Smooth.spring(_wind_w, _hold_v[1], float(rig.wind), 26.0, dt)
	_wind_w = clampf(sw.x, 0.0, 1.0)
	_hold_v[1] = sw.y
	if _guard_w > 0.01:
		mx.over(clips.get(Spec.HOLD_GUARD) as Animation, _t, _guard_w, _m_upper)
	if _wind_w > 0.01:
		mx.over(clips.get(Spec.HOLD_WIND) as Animation, _t, _wind_w, _m_upper)
	var sc := Smooth.spring(_charge_w, _hold_v[2], smoothstep(0.0, 0.3, float(rig.charge)), 26.0, dt)
	_charge_w = clampf(sc.x, 0.0, 1.0)
	_hold_v[2] = sc.y
	if _charge_w > 0.01:
		mx.over(clips.get(Spec.HOLD_CHARGE) as Animation, _t, _charge_w, _m_upper)


# --- procedural layers ----------------------------------------------------------------------------------------------------

## A rotation in the rig's axes (x right, y up, -z forward) as one in the skeleton's (the model is turned round).
static func _rq(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(Vector3(-axis.x, axis.y, -axis.z), angle)


func _procedural(lv: Vector3, acc: Vector3, speed: float, dt: float) -> void:
	# lean: into a turn (roll to the inside), into acceleration (forward), back when braking
	var run := clampf((speed - 3.0) / 4.5, 0.0, 1.0)
	var roll_t := clampf(_yaw_rate * speed * 0.014, -0.16, 0.16)
	var pitch_t := clampf(-acc.z * 0.012, -0.12, 0.2) + run * 0.05
	var sx := Smooth.spring(_lean.x, _lean_v.x, roll_t, 8.0, dt)
	var sy := Smooth.spring(_lean.y, _lean_v.y, pitch_t, 7.0, dt)
	_lean = Vector2(sx.x, sy.x)
	_lean_v = Vector2(sx.y, sy.y)
	var lean_q := _rq(Vector3.BACK, _lean.x) * _rq(Vector3.RIGHT, -_lean.y)
	mx.rotate_global(_b_hips, Quaternion.IDENTITY.slerp(lean_q, 0.2))
	mx.rotate_global(_b_spine, Quaternion.IDENTITY.slerp(lean_q, 0.35))
	mx.rotate_global(_b_chest, Quaternion.IDENTITY.slerp(lean_q, 0.45))
	# a hit's kick (on top of the authored reaction): the torso and head rock off the blow on a spring
	var kx := Smooth.spring(_kick.x, _kick_v.x, 0.0, 14.0, dt)
	var ky := Smooth.spring(_kick.y, _kick_v.y, 0.0, 14.0, dt)
	_kick = Vector2(kx.x, ky.x)
	_kick_v = Vector2(kx.y, ky.y)
	if _kick.length_squared() > 0.00001:
		var kq := _rq(Vector3.RIGHT, _kick.x * 0.05) * _rq(Vector3.BACK, -_kick.y * 0.05)
		mx.rotate_global(_b_chest, kq)
		mx.rotate_global(_b_head, kq)
	# the upper body turned toward the aim (twist: + left), hips holding the run
	var tw := Smooth.spring(_twist, _twist_v, float(rig.twist), 12.0, dt)
	_twist = tw.x
	_twist_v = tw.y
	if absf(_twist) > 0.002:
		mx.rotate_global(_b_spine, _rq(Vector3.UP, _twist * 0.3))
		mx.rotate_global(_b_chest, _rq(Vector3.UP, _twist * 0.4))
		mx.rotate_global(_b_uchest, _rq(Vector3.UP, _twist * 0.2))
	# look-at: the head leads the eyes' target, within what a neck allows
	var want := Vector2.ZERO
	var tp: Vector3 = rig.look_at_point
	if tp == Vector3.INF:
		tp = rig.idle_ctx.get("look", Vector3.INF)
	if tp != Vector3.INF and rig._head != null:
		var d: Vector3 = rig.global_basis.orthonormalized().inverse() * (tp - rig._head.global_position)
		var yw := atan2(-d.x, -d.z)
		if absf(yw) < 1.7:
			want = Vector2(clampf(yw - _twist * 0.9, -1.0, 1.0), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.55, 0.55))
	var ly := Smooth.spring(_look.x, _look_v.x, want.x, 9.0, dt)
	var lp := Smooth.spring(_look.y, _look_v.y, want.y, 9.0, dt)
	_look = Vector2(ly.x, lp.x)
	_look_v = Vector2(ly.y, lp.y)
	if _look.length_squared() > 0.00001:
		mx.rotate_global(_b_uchest, _rq(Vector3.UP, _look.x * 0.12))
		mx.rotate_global(_b_neck, _rq(Vector3.UP, _look.x * 0.3) * _rq(Vector3.RIGHT, _look.y * 0.35))
		mx.rotate_global(_b_head, _rq(Vector3.UP, _look.x * 0.45) * _rq(Vector3.RIGHT, _look.y * 0.55))
	# the body's weight on a landing (a spring on the hips' height); the breath is WandererMotion's
	var ds := Smooth.spring(_dip, _dip_v, 0.0, 15.0, dt)
	_dip = ds.x
	_dip_v = ds.y
	if _b_hips >= 0 and absf(_dip) > 0.0005:
		var hp := mx.pos[_b_hips]
		hp.y += _dip * 0.2
		mx.pos[_b_hips] = hp


## The life layers (core/player/wanderer_motion.gd) over everything mixed so far, and the cloth's feel of the body's motion
## and the weather's wind.
func _life(vel: Vector3, lv: Vector3, acc: Vector3, speed: float, on_floor: bool, dt: float) -> void:
	var moving := 0.0
	for i in _gn:
		moving += _gw[i]
	moving *= _dw[0]                                      # the gait layers are a forward walk's (the strafes and backing keep theirs)
	var taken := maxf(maxf(_c_w, _c2_w), maxf(_h_w, maxf(_guard_w, maxf(_wind_w, _charge_w))))
	taken = maxf(taken, float(rig.ride))
	for k in 5:
		taken = maxf(taken, _ov[k])
	if _state == S_AIR or _state == S_MOVE or _dead:
		taken = 1.0
	var calm := 1.0 - clampf(taken, 0.0, 1.0)              # (an idle act leaves him his legs)
	taken = maxf(taken, _act_w * 0.85)
	var busy: bool = rig.look_at_point != Vector3.INF or rig.idle_ctx.get("look", Vector3.INF) != Vector3.INF
	var hand := _bone_xf(_b_hand_r).origin if _b_hand_r >= 0 else Vector3.ZERO
	motion.air_t = _air_t if _state == S_AIR else -1.0
	motion.air_vy = vel.y
	motion.air_arms = 1.0 - clampf(maxf(maxf(_c_w, _c2_w), _h_w), 0.0, 1.0)
	motion.tick(lv, acc, _yaw_rate, _phase, moving, 1.0 if _state == S_LOCO else 0.0, 1.0 - clampf(taken, 0.0, 1.0), calm, _still_t,
		on_floor, rig.global_transform, hand, busy, wx_force, dt)
	# the cloth is simulated about the hips (a lunge does not fling it): the body's travel and its changes of speed reach
	# it as a force (the hem trails a walk, swings on past a stop), with the weather's wind
	var aw := (vel - _vw_prev) / dt
	_vw_prev = vel
	aw.y = 0.0
	if aw.length() > 60.0:
		aw = aw.normalized() * 60.0
	_aw_f = _aw_f.lerp(aw, 1.0 - exp(-18.0 * dt))
	var sb := skel.get_node_or_null(^"Cloth") as SpringBoneSimulator3D       # (a level-of-detail switch rebuilds it)
	if sb != null:
		ClothSprings.weather(sb, motion.cloth_wind - Vector3(vel.x, 0.0, vel.z) * 0.08 - _aw_f * 0.03, motion.soak)
	if robe != null:                                    # the skirt feels the weather's wind and the wet itself (its own air)
		robe.wind = motion.robe_wind
		robe.turb = motion.robe_turb
		robe.soak = motion.soak
	if look != null and look.has_method(&"weather"):
		look.weather(motion.soak, motion.snow)


## The rig's socket nodes (the gameplay's hand, head, chest, staff, lantern) follow their bones, in rig space.
func _sockets() -> void:
	var rg: Transform3D = rig.global_transform
	for k in _sock_node.size():
		_sock_node[k].global_transform = rg * _bone_xf(_sock_bone[k])
	if _prop_staff >= 0 and rig._staff != null:
		rig._staff.global_transform = rg * _bone_xf(_prop_staff)
	if _prop_lantern >= 0 and rig._lantern != null:
		rig._lantern.global_transform = rg * _bone_xf(_prop_lantern)


## A bone's transform in rig space from the mixed pose of this tick.
func _bone_xf(i: int) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var j := i
	while j >= 0:
		xf = Transform3D(Basis(mx.rot[j]), mx.pos[j]) * xf
		j = mx.parent[j]
	return _skel_in_rig * xf


# --- feet ------------------------------------------------------------------------------------------------------------------

## Probe the ground under each foot (two rays a tick, as the procedural gait does) and hand the offsets to the IK.
func _ik_tick(on_floor: bool, dt: float) -> void:
	if ik == null:
		return
	var legs_free: bool = rig.hang < 0.05 and rig.steep < 0.3 and rig.slide < 0.5 and rig.ride < 0.3 and _state != S_MOVE
	var on := on_floor and legs_free and _state != S_AIR
	var origin: Vector3 = rig.global_position
	ik.plane_y = origin.y
	var space: PhysicsDirectSpaceState3D = Phys.try_space(rig) if on else null
	var a := 1.0 - exp(-16.0 * dt)
	var lowest := 0.0
	var first := true
	for i in 2:
		var dy := 0.0
		var n := Vector3.UP
		if space != null:
			var bx := _bone_xf(_b_foot[i]).origin
			var p: Vector3 = rig.global_transform * bx
			_ray.from = Vector3(p.x, origin.y + 0.7, p.z)
			_ray.to = Vector3(p.x, origin.y - 0.9, p.z)
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty() and (hit.normal as Vector3).y >= 0.5:
				dy = clampf((hit.position as Vector3).y - origin.y, -0.45, 0.45)
				n = hit.normal
		_ik_dy[i] = lerpf(_ik_dy[i], dy, a)
		_ik_n[i] = _ik_n[i].lerp(n, a).normalized()
		lowest = _ik_dy[i] if first else minf(lowest, _ik_dy[i])
		first = false
	_ik_hdy = lerpf(_ik_hdy, clampf(lowest, -0.35, 0.2), 1.0 - exp(-10.0 * dt))
	ik.set_tick(_ik_hdy + motion.bob, _ik_dy, _ik_n)    # (the gait's pelvis bob: planted feet stay put)
	if _b_toes[0] >= 0 and _b_toes[1] >= 0:             # feet held where they came down (core/anim/foot_lock.gd)
		_balls[0] = _bone_xf(_b_toes[0]).origin
		_balls[1] = _bone_xf(_b_toes[1]).origin
		for j in 2:
			_ankles[j] = _bone_xf(_b_foot[j]).origin
			_hipj[j] = _bone_xf(_b_thigh[j]).origin
		_locks.update(_balls, rig.global_transform, skel.global_basis, _hips_k, on and not _dead, dt, _ankles, _hipj)
		ik.set_lock(_locks.sk)
		ik.set_hold(_b_toes, _locks.at, _locks.on)        # held balls put exactly on their points in every drawn frame


# --- the rig's tick -------------------------------------------------------------------------------------------------------

## CharacterRig.animate on clips: the clips pose the model; the rig's clocks, landing sound and gear (WandererGear) run on.
func animate(vel: Vector3, on_floor: bool, delta: float) -> void:
	var r: Variant = rig
	r._vy = vel.y
	if on_floor and not r._was_floor:
		r._land = clampf(-r._prev_vel.y / 9.0, 0.25, 1.0)
		if r._land > 0.3:
			r._landing_sfx(r._land)
	r._was_floor = on_floor
	r._land = move_toward(r._land, 0.0, delta * 2.4)
	r._prev_vel = vel
	if r._gesture_t >= 0.0:
		r._gesture_t += delta
		r._gesture = sin(smoothstep(0.0, 1.0, clampf(r._gesture_t / 1.05, 0.0, 1.0)) * PI)
		if r._gesture_t > 1.05:
			r._gesture_t = -1.0
			r._gesture = 0.0
	if r._cast_t >= 0.0:
		r._cast_t += delta
		if r._cast_t >= r._cast_len:
			r._cast_t = -1.0
	if r._mv_t >= 0.0:
		r._mv_t += delta
		if r._mv_t >= r._mv_len:
			r._mv_t = -1.0
	tick(vel, on_floor, delta)
	WandererGear.tick(rig, Vector2(vel.x, vel.z).length(), delta)
	if look != null and rig._lantern_light != null:
		look.tick(rig._lantern_light.light_energy / 1.85, rig._rune, (rig._gesture + rig._cast_glow) * 0.35 + rig.charge * 0.2)
