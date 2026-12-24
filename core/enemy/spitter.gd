class_name Spitter
extends Enemy
## Fragile ranged harasser. Keeps 6-10 m away, strafes, swells its throat sac for a visible
## windup and spits one slow teal orb. One bolt kills it; the threat is being ignored.
## Pack support: it keeps a melee packmate between itself and you when it can. When you are far,
## or out of its line of sight (behind cover), it lobs instead: a glob on a high arc, its landing
## disc filling under you from the moment the sac swells, and a pool of acid where it lands.
## A Nova near it makes it spit back at once.

const Tiers := preload("res://core/life/encounters/tiers.gd")

@export var kite_min := 6.0
@export var kite_max := 10.0
@export var fire_range := 15.0
@export var spit_windup := 0.6
@export var spit_cooldown := 2.4
@export var spit_gloom := 10.0

var _shot_cd := 1.0
var _strafe := 1.0
var _strafe_t := 0.0
var _shut_t := 0.0           ## s since something stood in its way, counted down: a wall or a lip at its back
var _sac: MeshInstance3D
var _swell := -1.0                ## the sac as last written (-1: not yet)
var _lobbing := false
@export var lob_windup := 0.7
@export var lob_flight := 1.0
const LOB_R := 1.7

static var _sac_mesh: SphereMesh


func _init() -> void:
	max_hp = 1
	glow_col = SpitOrb.TEAL
	hp = 1.0
	walk_speed = 2.8
	chase_range = 16.0
	hunt_leash = 16.0
	strike_range = 0.0          # never melees
	strike_gloom = 0.0
	light_averse = true
	hp_bar_y = 1.9
	role = &"support"
	can_call = false
	mass = 0.8
	token_pool = &"shot"               ## two shots wind up at once, as two blows do: a pack of casters fired as one (the Gaunt's darts keep their own)
	pool_max = 2


func voice_family() -> String:
	return "gurgle"


func _on_nova_near() -> void:
	_shot_cd = minf(_shot_cd, 0.25)
	_shaken_t = 0.0


const AaaClipRig := preload("res://core/enemy/clip_rig.gd")
const AaaModels := preload("res://core/enemy/grunt_model.gd")
## The shared humanoid's joints for the sockets the fight asks for (docs/characters/aaa_pipeline.md). The family's
## carried things sit on Prop_ bones of its model (the sac, the Chanter's light, the Tollman's bell): aaa_point finds them.
const AAA_SOCKETS := {"pelvis": "Hips", "body": "Spine", "chest": "UpperChest", "front": "UpperChest", "head": "Head",
	"muzzle": "Jaw", "hand_l": "LeftHand", "hand_r": "RightHand",
	"shoulder_l": "LeftUpperArm", "shoulder_r": "RightUpperArm"}       # (the shoulder sockets the variants' pauldrons ride: variants.gd)
const SAC_AT := Vector3(0.0, 0.25, -0.13)        ## the sac on the procedural rig's chest socket


## Puts the kind on its shared-skeleton model (tools/blender/aaa_chars/<kind>.py) when it has one: true when it did.
func fit_aaa(kind: StringName) -> bool:
	var model := AaaModels.aaa_model(kind)
	if model == "":
		return false
	AaaClipRig.fit(self, model, kind, AAA_SOCKETS, {"archetype": AaaModels.aaa_archetype(kind), "keep_look": true})
	return true


## The shared-skeleton model's skeleton, null on a procedural rig.
func aaa_skeleton() -> Skeleton3D:
	return (_rig as AaaClipRig).model_skeleton() if _rig is AaaClipRig else null


## Where a bone of a shared-skeleton model (a Prop_ bone, an eye) is, in `sock`'s space as the rig stands now; Vector3.INF
## when the rig has no such socket or bone (the procedural rigs). `rest_point` (in the model's rest space) is a point riding
## that bone instead of its joint: the centre of a prop's mesh.
func aaa_point(sock: String, bone: String, rest_point := Vector3.INF) -> Vector3:
	var sk := aaa_skeleton()
	if _rig == null or _rig.socket(sock) == null or sk == null or sk.find_bone(bone) < 0:
		return Vector3.INF
	return aaa_xform(sock, bone) * (rest_point if rest_point != Vector3.INF else sk.get_bone_global_rest(sk.find_bone(bone)).origin)


## The map from the model's rest space (where its meshes are bound) into `sock`'s space, for what rides `bone` as the rig
## stands now: the identity transform when there is no such socket or bone.
func aaa_xform(sock: String, bone: String) -> Transform3D:
	var at := _rig.socket(sock) if _rig else null
	var sk := aaa_skeleton()
	if at == null or sk == null or sk.find_bone(bone) < 0:
		return Transform3D()
	var i := sk.find_bone(bone)
	return at.transform.affine_inverse() * _rig.global_transform.affine_inverse() * sk.global_transform \
			* sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()


func _build() -> void:
	name = "Spitter"
	if not fit_aaa(_kind(&"spitter")):
		attach_rig()
		posture({"hunch": 0.5, "crouch": 0.6, "arm_reach": 0.5, "head_jut": 1.0, "sway": 0.7, "twitch": 0.6, "splay": 0.45})
		if _rig:
			_rig.scale = Vector3(0.86, 0.94, 0.86)
		set_flesh(EnemyBody.dress(_rig, _kind(&"spitter")))
	var chest: Node3D = _rig.socket("chest") if _rig else null
	if chest:
		if _sac_mesh == null:
			_sac_mesh = SphereMesh.new()
			_sac_mesh.radius = 0.085
			_sac_mesh.height = 0.15
			_sac_mesh.radial_segments = 24
			_sac_mesh.rings = 12
			# r30: a lit membrane with the light inside (it was an unshaded cyan disc on the chest)
			var mm := ShaderMaterial.new()
			mm.shader = preload("res://core/enemy/sac_membrane.gdshader")
			_sac_mesh.material = mm
		_sac = MeshInstance3D.new()
		_sac.name = "Sac"
		_sac.mesh = _sac_mesh
		var at := aaa_point("chest", "Prop_sac")         # a modelled throat cradle holds it (its Prop_sac bone)
		_sac.position = at * Vector3(0.55, 1.0, 0.55) if at != Vector3.INF else SAC_AT    # sunk back toward the neck's axis, not hung before the chin (round 3, F-04/07)
		_sac.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chest.add_child(_sac)
		_weak = _sac                             # r31: the swollen sac is its weak point
		weak_r = 0.14


## The windup: the sac swells (see _physics_process), the body rears, and a narrow lane fills
## along the line it will spit down -- sidestep out of it.
func _on_state(next: int) -> void:
	if next != WINDUP:
		super._on_state(next)
		return
	special_tell(&"lob" if _lobbing else &"spit", _cur_wind())     # (30 Nov: audit EN-9) its own tell, not the shared windup
	_glint = 1.0
	begin_cast("Acid Lob" if _lobbing else spit_cast, _cur_wind(), true)   # r33: a cast bar; a blow breaks it
	say("windup", global_position + Vector3.UP, -2.0, _voice_pitch())
	if _p and _lobbing:
		var target := _lob_target()
		set_meta(&"lob_at", target)
		AttackKit.zone(self, target, lob_windup + lob_flight, spit_gloom * 1.2, {"radius": LOB_R, "color": AttackKit.ACID, "fx": "acid", "release": lob_windup,
			"on_land": AttackKit.linger.bind(target, LOB_R * 0.85, 3.2, 3.0 * Tiers.dmg_of(self), 0.5, Color(0.2, 1.1, 0.75))})   # static: lands even if the spitter is dead by then
	elif _p:
		var to := _p.global_position - global_position
		to.y = 0.0
		_danger = SpellFx.danger(global_position, spit_windup, {"rect": Vector2(0.55, to.length() * 0.5 + 0.6), "yaw": atan2(-to.x, -to.z), "color": Color(0.3, 1.6, 1.1)})


## r33: the name its spit's cast bar shows (an elite names its own).
var spit_cast := "Bile Spit"


func can_cast() -> bool:
	# no new spit at someone sheltering in light; one who strikes from it is shot back at (30 Nov: audit EN-5, Enemy._provoke)
	return super.can_cast() and (_lit_t <= 2.5 or _siege_t > 0.0)


func _chases_directly() -> bool:
	return false


func _exact_windup() -> bool:
	return false                                 # its WINDUP ends in a spit or a lob (_think)


func _cur_wind() -> float:
	return lob_windup if _lobbing else spit_windup


## Where a lob comes down: where you are, plus a little of where you are going.
func _lob_target() -> Vector3:
	var pv := Vector3(_p.velocity.x, 0.0, _p.velocity.z)
	var at := _p.global_position + pv * (lob_windup + lob_flight) * 0.35
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, Layers.WORLD))
	return (hit.position as Vector3) if not hit.is_empty() else _p.global_position


## Does it let him go? Past the reach and the leash a blow or a bell stretches for every kind, sheltered in any light it is not
## besieging, or walled off from him for good. (`far`: a kind's own longer leash.)
func _lets_go(from_home: float, far := 1.0) -> bool:
	return _dist > _chase_reach() or from_home > _leash_now() * far or (_lit_t > 2.5 and _siege_t <= 0.0) or (_nav != null and _nav.balked())


func _go_home(from_home: float) -> void:
	if _lit_t > 2.5:
		_calm_t = 3.5                            # sheltered in light: it gives up the chase like a melee body
	elif _nav != null and _nav.spend_balk():
		_calm_t = 5.0
	_set_state(IDLE)
	_hold_post(from_home)


## The cast it was making was broken: the arms come down (a blow too light to stagger it left them up, and then it threw nothing).
func _on_cast_interrupted(_n: String) -> void:
	if _rig is AaaClipRig:
		(_rig as AaaClipRig).release()


## Ground it can spring or step to, up to `reach` m along `dir`: dry, level enough, unlit, about as high as here and with no wall
## on the way; Vector3.INF when there is none.
func _clear_spot(dir: Vector3, reach: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var p := global_position + dir * reach
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 6.0, Layers.WORLD))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.78 or absf((hit.position as Vector3).y - global_position.y) > 3.0:
		return Vector3.INF
	var at: Vector3 = hit.position
	if LightGrid.is_lit(at) or StepUp.water_depth(at) > 0.4:
		return Vector3.INF
	var up := Vector3.UP * 1.1
	return at if space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + up, at + up, Layers.WORLD)).is_empty() else Vector3.INF


func _think() -> void:
	_update_separation()
	_update_detour()
	var step := 1.0 / think_hz
	_shot_cd = maxf(0.0, _shot_cd - step)
	_strafe_t -= step
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.2, 2.2)
		_strafe = -_strafe
	if _p == null and not _on_threat:
		_hold_post(_home_planar())
		return
	var from_home := _home_planar()
	match _state:
		IDLE:
			# the calm it was given is kept (as the Tollman and the Chanter keep theirs), and one sheltering in light is left be:
			# a Spitter that gives up on a wanderer in a ward (below) would chase again on the next think and give up on the one
			# after, ten times a second, each turn a bark and a call to its pack
			_calm_t = maxf(0.0, _calm_t - step)
			if _notices():
				_set_state(CHASE)
			else:
				_hold_post(from_home)
		CHASE:
			if _lets_go(from_home):
				_go_home(from_home)
			elif _shot_cd <= 0.0 and can_cast() and _dist <= fire_range and (_on_threat or _strike_clear(_p)) and (has_meta(&"elite_id") or _take_token(_lands_in())):   # (an elite caster fires on its own turn)
				_wish = Vector3.ZERO
				_face_dir = _to / maxf(_dist, 0.001)
				_lobbing = _dist > kite_max + 1.5 and randf() < 0.5 and not has_meta(&"elite_id")
				_set_state(WINDUP)
			elif _shot_cd <= 0.0 and can_cast() and _dist <= fire_range and not _on_threat and not has_meta(&"elite_id") and _take_token(_lands_in()):
				# no line on you (cover, a rise): lob over it
				_wish = Vector3.ZERO
				_face_dir = _to / maxf(_dist, 0.001)
				_lobbing = true
				_set_state(WINDUP)
			else:
				_kite()
		WINDUP:
			_wish = Vector3.ZERO
			_face_dir = _to / maxf(_dist, 0.001)
			if _state_t >= _cur_wind():
				if _lobbing:
					_lob()
				else:
					_spit()
				_shot_cd = spit_cooldown + randf_range(-0.3, 0.4) + (0.6 if _lobbing else 0.0)
				_set_state(RECOVER)
		RECOVER:
			_wish = Vector3.ZERO
			if _state_t >= 0.5:
				_set_state(CHASE)
		_:
			_set_state(CHASE)


## When the shot it is about to tell must be dodged (Enemy._take_token): an orb or a lob is walked out of, at any moment.
func _lands_in() -> float:
	return -1.0


func _kite() -> void:
	if _dist < 0.05:
		_wish = Vector3.ZERO
		return
	_shut_t = 0.8 if _at_lip or is_on_wall() else maxf(0.0, _shut_t - 1.0 / think_hz)
	if _shut_t >= 0.8 and _strafe_t < 1.0:
		_strafe = -_strafe                       # that way is shut: it tries the other (a second at least each way)
		_strafe_t = 2.0
	var dir := _to / _dist
	var side := Vector3(-dir.z, 0.0, dir.x) * _strafe
	if _p != null and is_instance_valid(_shield_ally) and _shield_ally.is_alive() and _dist >= kite_min * 0.8:
		# keep a packmate between us: the spot 3.5 m behind it, on the line from you
		var a := _shield_ally.global_position
		var back := a - _p.global_position
		back.y = 0.0
		if back.length() > 1.0 and back.length() < 13.0:
			var go := a + back.normalized() * 3.5 - global_position
			go.y = 0.0
			if go.length() > 1.2:
				_wish = (go.normalized() * 0.85 + side * 0.25).normalized()
				if light_averse and LightGrid.is_lit(global_position):
					_wish *= 0.45
				return
	if _dist < kite_min:                         # cornered it slips out along the wall or the edge, not harder back against it
		_wish = side if _shut_t > 0.0 else (-dir * 0.85 + side * 0.4).normalized()
	elif _dist > kite_max:
		_wish = _detour if _detour != Vector3.ZERO else (dir * 0.85 + side * 0.3).normalized()     # (walled off: the way round)
	else:
		_wish = side
	if light_averse and LightGrid.is_lit(global_position):
		_wish *= 0.45


func _spit() -> void:
	if _p == null and not _on_threat:
		return
	var from := muzzle_point(1.45)
	var aim := _spit_aim(from)
	var orb := SpitOrb.launch(get_tree().current_scene, from, aim - from, spit_gloom * dmg_mult)     # (14 Dec: audit 17) its ramp
	if orb != null:
		orb.at_ward = _on_threat
	Sfx.play_stream(EnemyAudio.kit("spit"), from, -4.0)
	Vfx.light(from, SpitOrb.TEAL, 1.2, 3.0, 0.12, 0)
	Vfx.burst(from, SpitOrb.TEAL, {"count": 14, "life": 0.3, "speed": Vector2(1.0, 3.0), "size": 0.05, "dir": (aim - from).normalized(), "spread": 30.0, "gravity": -6.0})


const MUZZLE_FWD := 0.4        ## m: a shot leaves at least this far in front of the body's centre

## Where a shot leaves: the sac (or `up` m above the feet), never behind the front of the body. The windup
## rears the chest back, and the sac with it, so a raw sac position put the orb at its back.
func muzzle_point(up: float) -> Vector3:
	var m := _sac.global_position if _sac else global_position + Vector3.UP * up
	var fwd := Vector3.ZERO
	if _face_dir.length_squared() > 0.01:
		fwd = Vector3(_face_dir.x, 0.0, _face_dir.z).normalized()
	elif _face:
		fwd = Vector3(-_face.global_basis.z.x, 0.0, -_face.global_basis.z.z).normalized()
	var along := (m - global_position).dot(fwd)
	if along < MUZZLE_FWD:
		m += fwd * (MUZZLE_FWD - along)
	return m


## The point the orb is thrown at: where you are plus half your run over its flight (the lane follows it).
func _spit_aim(from: Vector3) -> Vector3:
	if _on_threat:
		var t := _threat_node()
		var at := (t.global_position if t != null else global_position + _to) + Vector3.UP * 1.0
		return at + Vector3.UP * 0.5 * SpitOrb.SAG * pow(from.distance_to(at) / SpitOrb.SPEED, 2.0)
	var aim := _p.global_position + Vector3.UP * 1.05
	var t := from.distance_to(aim) / SpitOrb.SPEED
	var pv := Vector3(_p.velocity.x, 0.0, _p.velocity.z)
	aim += pv * t * 0.5                                 # half lead: a straight line still dodges it
	aim.y += 0.5 * SpitOrb.SAG * t * t                  # cancel the droop
	return aim


## Each windup frame the lane is laid along the line the orb will fly (it reads true to the last moment).
func _aim_lane() -> void:
	var from := global_position
	var d := _spit_aim(global_position + Vector3.UP * 1.45) - from
	d.y = 0.0
	if d.length() < 0.3:
		return
	var half := Vector2(0.55, d.length() * 0.5 + 0.6)
	var b := Basis(Vector3.UP, atan2(-d.x, -d.z))
	_danger.global_transform = Transform3D(b * Basis.from_scale(Vector3(half.x, 1.0, half.y)), from + Vector3.UP * 0.08 + b * Vector3(0.0, 0.0, -half.y))
	_danger.set_instance_shader_parameter(&"size_m", half)


## The glob leaves on a high arc toward the disc that has been filling since the sac swelled.
func _lob() -> void:
	var to: Vector3 = get_meta(&"lob_at", _p.global_position if _p else global_position)
	var from := muzzle_point(1.45)
	AttackKit.lob(from, to, lob_flight, AttackKit.ACID)
	Sfx.play_stream(EnemyAudio.kit("spit"), from, -3.0, 0.75)
	_lobbing = false


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _state == WINDUP and not _lobbing and (_p != null or _on_threat) and is_instance_valid(_danger) and _hitstop == 0:
		_aim_lane()
	if _sac:
		var swell := clampf(_state_t / _cur_wind(), 0.0, 1.0) if _state == WINDUP else 0.0
		if swell == 0.0 and _swell == 0.0:
			return                                   # (at rest: its size and glow were written every tick of the night, for nothing)
		_swell = swell
		_sac.scale = Vector3.ONE * (1.0 + swell * 0.9 + sin(_state_t * 30.0) * 0.08 * swell)
		_sac.set_instance_shader_parameter(&"swell", swell)
