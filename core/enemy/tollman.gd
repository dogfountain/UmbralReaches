extends Spitter
## Tollman (r31, docs/enshrouded/enemies.md): a hooded bell-ringer in the Chanter's rags, a
## hand-bell of black iron on its staff. It does not fight you. It calls.
##   sighted  the moment it sees you it turns and runs for its pack (or just away), and starts to
##            ring: a gold ring spreads on the ground round it and the bell tolls three times
##            (2.4 s). Nothing about the toll hurts -- there is no red.
##   the toll  if it finishes, every hollowed within 34 m wakes and hunts you past its leash for a
##            while (Enemy.toll): the camp beyond the rise comes too.
##   interrupt  any blow on it while it rings spoils the toll (and staggers it). The bell is its
##            weak point. Kill it first, or get to it first.
##   clang   close in on it and it swings the bell: a short disc fills round it, then a clang.
## It rings again 14 s after a toll (or 4 s after a spoiled one). Light-averse; two blows kill it.
## No class_name (project rule): the spawner and Tiers load it by path.

const KinLook := preload("res://core/enemy/kin_look.gd")
const AaaHand := preload("res://core/enemy/aaa_hand.gd")
const GruntModel := preload("res://core/enemy/grunt_model.gd")
const RING := 2.4
const TOLL_R := 34.0
const CLANG_TELL := 0.6
const CLANG_R := 2.3
const BRASS := Color(1.9, 1.35, 0.45)      ## the clang's footprint warned on the ground, bright enough to read as a fill
const GOLD := Color(1.1, 0.78, 0.28)      ## the sound's footprint: under the bloom threshold, not a ward
var look_kind := "chanter"

var _toll_cd := 0.0
var _clang_cd := 1.5
var _act: StringName = &""
var _rings := 0
var _run_t := 0.0
var tolls := 0                     ## completed tolls (tests read it)
var _bell: Node3D
var _swing_axis := Vector3.BACK              ## the axis the bell rocks on while it tolls (its node's own)
static var _mat: ShaderMaterial
static var _bell_mesh: Mesh
static var _bell_mat: Material


func _init() -> void:
	super._init()
	max_hp = 2
	hp = 2.0
	walk_speed = 3.1
	chase_range = 16.0
	hunt_leash = 18.0
	kite_min = 8.0
	kite_max = 13.0
	fire_range = 0.0                   # it never spits
	token_pool = &"melee"              # its clang is a blow: it queues with the Husks as before, not with the casters
	poise = 0.8
	hp_bar_y = 2.1
	can_call = false
	weak_socket = "hand_r"
	weak_offset = Vector3(0.0, -0.2, 0.02)
	weak_r = 0.07


func voice_family() -> String:
	return "tollman"


func _build() -> void:
	name = "Tollman"
	if fit_aaa(&"tollman"):
		_hang_bell()
		return
	attach_rig()
	posture({"hunch": 0.5, "crouch": 0.2, "arm_reach": 0.2, "head_jut": 0.7, "sway": 0.6, "twitch": 0.25, "splay": 0.08})
	if _rig:
		_rig.scale = Vector3(0.92, 1.0, 0.92)
	var modelled := GruntModel.dress(_rig, &"tollman")        # its own model, bell and all
	set_flesh(modelled if not modelled.is_empty() else KinLook.dress(self, "chanter"))
	# its own copy of the Chanter's look: ember-gold where the Chanter is corpse-green
	if _mat == null and not _flesh.is_empty() and _flesh[0].material_override is ShaderMaterial:
		_mat = (_flesh[0].material_override as ShaderMaterial).duplicate() as ShaderMaterial
		_mat.set_shader_parameter("rim_col", Color(0.9, 0.62, 0.3))
		_mat.set_shader_parameter("rim_amount", 0.2)
		_mat.set_shader_parameter("emit_pulse", 0.0)
	if _mat:
		for mi in _flesh:
			if is_instance_valid(mi):
				mi.material_override = _mat
	# the hand-bell, hung from the staff's head
	var hand := _rig.socket("hand_r") if _rig else null
	if hand and hand.get_node_or_null("Bell") != null:
		_bell = hand.get_node("Bell") as Node3D
	elif hand:
		if _bell_mesh == null:
			_bell_mesh = ProcMesh.cyl(0.035, 0.11, 0.17, 12, 2)
			_bell_mat = ProcMesh.std_mat(Color(0.12, 0.1, 0.09), 0.45, 0.8)
		var bell := MeshInstance3D.new()
		bell.name = "Bell"
		bell.mesh = _bell_mesh
		bell.material_override = _bell_mat
		bell.position = Vector3(0.0, -0.2, 0.02)            # hung from the fist, under the staff's head
		bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hand.add_child(bell)
		_bell = bell


## The shared-skeleton model's hand-bell (tools/blender/aaa_chars/tollman.py: the mesh "Bell", weighted to Prop_hand_r)
## hung from the fist as a node of its own, so it swings: "Bell" under the hand socket, pivot at the fist, the mesh under it.
func _hang_bell() -> void:
	var src := _rig.find_child("Bell", true, false) as MeshInstance3D
	var hand := _rig.socket("hand_r")
	var sk := aaa_skeleton()
	if src == null or hand == null or sk == null or sk.find_bone("Prop_hand_r") < 0:
		return
	var xf := aaa_xform("hand_r", "Prop_hand_r")
	var pivot := Node3D.new()
	pivot.name = "Bell"
	pivot.position = aaa_point("hand_r", "Prop_hand_r")
	hand.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.name = "BellMesh"
	mi.mesh = src.mesh
	mi.transform = Transform3D(Basis(), -pivot.position) * xf
	for i in src.get_surface_override_material_count():
		mi.set_surface_override_material(i, src.get_surface_override_material(i))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pivot.add_child(mi)
	var fist: Vector3 = AaaHand.fist_center(sk, "Right")
	var shift := Vector3.ZERO
	if fist != Vector3.INF:      # the bell and its swing point to the fist's hollow, the fingers on its handle and not in its globe (round 3, F-16)
		var at := aaa_point("hand_r", "Prop_hand_r", sk.get_bone_global_rest(sk.find_bone("RightHand")) * fist)
		shift = at - pivot.position
		pivot.position = at
	if src.get_surface_override_material_count() > 0 and src.get_surface_override_material(0) is ShaderMaterial:
		mi.set_instance_shader_parameter(&"pulse_phase", randf() * TAU)
	var flesh: Array[MeshInstance3D] = []
	for m in _flesh:
		if m != src:
			flesh.append(m)
	if mi.get_surface_override_material(0) is ShaderMaterial:
		flesh.append(mi)
	set_flesh(flesh)
	src.get_parent().remove_child(src)
	src.queue_free()
	_bell = pivot
	# it rocks across its own hanging line, about the fist
	var hang := (xf.basis * Vector3(0.0, 0.0, -1.0)).normalized()             # the bell's axis (Blender +Y in the glb's space)
	_swing_axis = hang.cross(Vector3.UP).normalized() if absf(hang.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var mid := aaa_point("hand_r", "Prop_hand_r", src.mesh.get_aabb().get_center())
	if mid != Vector3.INF:
		weak_offset = mid + shift


func _bell_at() -> Vector3:
	return _bell.global_position if is_instance_valid(_bell) else global_position + Vector3.UP * 2.0


func _think() -> void:
	_update_separation()
	_update_detour()
	var step := 1.0 / think_hz
	_toll_cd = maxf(0.0, _toll_cd - step)
	_clang_cd = maxf(0.0, _clang_cd - step)
	_strafe_t -= step
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.2, 2.2)
		_strafe = -_strafe
	if _p == null:
		_hold_post(_home_planar())
		return
	var from_home := _home_planar()
	match _state:
		IDLE:
			if _notices():
				_run_t = 1.2                      # first it runs a few steps, then it rings
				_set_state(CHASE)
			else:
				_calm_t = maxf(0.0, _calm_t - step)
				_hold_post(from_home)
		CHASE:
			_run_t = maxf(0.0, _run_t - step)
			if _lets_go(from_home, 1.5):
				_go_home(from_home)
			elif _clang_cd <= 0.0 and _dist < 2.6 and _take_token():
				_start_clang()
			elif _run_t <= 0.0 and _toll_cd <= 0.0 and can_cast() and _dist < chase_range * 1.6:
				_start_toll()
			elif _run_t > 0.0:
				_run_off()
			else:
				_kite()
		SPECIAL:
			_special_think()
		RECOVER:
			_wish = Vector3.ZERO
			if _state_t >= 0.5:
				_set_state(CHASE)
		_:
			_set_state(CHASE)


## Away from you, toward its nearest packmate if it has one.
func _run_off() -> void:
	var away := -_to / maxf(_dist, 0.001)
	if is_instance_valid(_shield_ally) and _shield_ally.is_alive():
		var to_ally := _shield_ally.global_position - global_position
		to_ally.y = 0.0
		if to_ally.length() > 2.0:
			away = (away + to_ally.normalized() * 1.2).normalized()
	_wish = _detour if _detour != Vector3.ZERO else away
	_face_dir = _to / maxf(_dist, 0.001)
	if LightGrid.is_lit(global_position):
		_wish *= 0.45


func _on_state(next: int) -> void:
	if next == SPECIAL or next == WINDUP:
		return
	super._on_state(next)


func _start_toll() -> void:
	_act = &"toll"
	_rings = 0
	_drive = Vector3.ZERO
	_wish = Vector3.ZERO
	_set_state(SPECIAL)
	begin_cast("Toll of the Dark", RING, true)            # r33: the cast bar; any blow breaks it
	special_tell(&"toll", RING)                   # (30 Nov: audit EN-9) the bell swung high, swaying under it
	_glint = 1.0
	Hints.once(&"tollman", "A Tollman rings for the dark. Hit it before the third toll, or everything in earshot comes.")
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.5), "it rings", GOLD)


func _start_clang() -> void:
	_act = &"clang"
	_clang_cd = 4.0
	_drive = Vector3.ZERO
	_set_state(SPECIAL)
	special_tell(&"clang", CLANG_TELL)
	_glint = 1.0
	AttackKit.zone(self, global_position, CLANG_TELL, 14.0 * Tiers.dmg_of(self), {"radius": CLANG_R, "fx": "slam", "color": BRASS})


func _special_think() -> void:
	_wish = Vector3.ZERO
	_face_dir = _to / maxf(_dist, 0.001)
	match _act:
		&"toll":
			# three tolls across the ring, each a spreading gold ring on the ground (no red: no harm)
			var due := int(_state_t / (RING / 3.0))
			if due > _rings and _rings < 3:
				_rings += 1
				_toll_fx(_rings)
			if _state_t >= RING:
				_finish_toll()
		&"clang":
			if _state_t >= CLANG_TELL:
				Sfx.play_stream(Synth.get_stream("block"), _bell_at(), 2.0, 0.55)
				if _rig is HunchRig:                    # (a clip rig swings by itself, to land with the disc)
					(_rig as HunchRig).strike()
				_set_state(RECOVER)
				_state_t = -0.2
		_:
			_set_state(RECOVER)


func _toll_fx(k: int) -> void:
	var at := _bell_at()
	var bell := EnemyAudio.kit("bell")
	if bell != null:
		Sfx.play_stream(bell, at, 2.0 + float(k) * 2.0, 1.0 - 0.05 * float(k), 0.01)
	else:
		Sfx.chime("boss", at, 0.0 + float(k) * 2.0, 0.42)
	Sfx.play_stream(Synth.get_stream("block"), at, -6.0, 0.4)
	Vfx.ring(global_position + Vector3.UP * 0.1, 3.0 + 4.0 * float(k), GOLD, 0.9, 0.08, Vector3.UP, 1.2)
	Vfx.ring(at, 0.6, GOLD, 0.35, 0.04, Vector3.BACK, 1.0)
	Vfx.light(at, Color(1.0, 0.7, 0.3), 2.0, 6.0, 0.4)
	if _rig and _rig.has_method("flinch"):
		_rig.call("flinch", 0.25, 0.6)               # the bell's weight pulls it over at each stroke; the long call goes on under it


func _finish_toll() -> void:
	tolls += 1
	_toll_cd = 14.0
	var n := EnemyPack.toll(get_tree(), global_position, TOLL_R, self)     # (14 Dec: moved to enemy_pack.gd)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.7), "the toll is rung", GOLD, true)
	Vfx.ring(global_position + Vector3.UP * 0.15, TOLL_R, Color(0.9, 0.65, 0.22), 1.4, 0.12, Vector3.UP, 0.8)    # the earshot, dim, under the bloom
	Sfx.play_stream(Synth.get_stream("roar"), global_position + Vector3.UP * 2.0, -4.0, 1.3)
	if n > 0:
		Events.toast.emit("The toll is rung. Everything in earshot is coming.")
	_set_state(RECOVER)


## r33: the toll broken by a blow (Enemy.interrupt): spoiled, and it reels.
func _on_cast_interrupted(n: String) -> void:
	if n != "Toll of the Dark" or not is_alive():
		return
	_toll_cd = 4.0
	_stagger_cd = 0.0
	stagger()
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 1.3), "the toll is spoiled", Color(1.0, 0.8, 0.5))


## A blow while it rings spoils the toll and staggers it.
func take_hit(dmg: float, from: Node = null) -> void:
	var ringing := _state == SPECIAL and _act == &"toll"
	super.take_hit(dmg, from)
	if ringing and is_alive() and _state == SPECIAL:
		_toll_cd = 4.0
		_stagger_cd = 0.0
		stagger()
		HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.9), "the toll is spoiled", Color(1.0, 0.8, 0.5))
	elif ringing and is_alive():
		_toll_cd = 4.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_instance_valid(_bell) and _state == SPECIAL and _act == &"toll":
		_bell.basis = Basis(_swing_axis, sin(_state_t * 14.0) * 0.6)
	elif is_instance_valid(_bell):
		_bell.basis = Basis()
