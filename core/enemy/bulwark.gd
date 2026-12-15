extends Husk
## Bulwark: a husk behind a door-shield (plank, iron bands, a skull boss). Blows from in front
## land on the shield (a dull knock, sparks, "blocked") until it breaks; blows from the flank or
## behind go through. It turns slowly while the shield is up, so the answer is to circle it, to
## riposte it (a staggered Bulwark has dropped its guard), or to break the shield (a Lance does
## it fast). Shield gone, it is a plain brute: quicker, angrier.
## It guards its pack's casters, rakes with the shield edge, and rushes shield-first down a lane.
## No class_name (project rule): the spawner preloads it.

const KinLook := preload("res://core/enemy/kin_look.gd")
const AaaGrip := preload("res://core/enemy/aaa_grip.gd")
## The left fist on the shield (tools/foe_reel.gd fits the same): kept off the helm, held as the idle holds it while it idles and moves
const SHIELD_GRIP := {"upright": 1.0, "steady": true, "upright_in": [&"idle", &"walk", &"run", &"sprint"], "seat": "", "keep_off": "Head"}
const SHIELD_HP := 6.0
const GUARD_ARC := 0.55         ## dot of facing vs. the blow's source above which the shield takes it

var shield_hp := SHIELD_HP
var _shield: MeshInstance3D


func _init() -> void:
	super._init()
	max_hp = 12
	hp = float(max_hp)
	walk_speed = 2.0
	strike_gloom = 30.0
	strike_range = 1.6
	strike_arc = 55.0
	windup_time = 0.65
	poise = 4.5
	mass = 2.0
	can_slam = false
	charge_windup = 1.0
	turn_rate = 3.0
	hp_bar_y = 1.95


func _build() -> void:
	name = "Bulwark"
	# its plated body on the shared skeleton (aaa_chars/bulwark.py): the door-shield is the mesh Kin_shield_hand_l, skinned
	# to the bone Prop_shield under the left forearm (its socket "shield")
	var aaa := _fit_aaa(&"bulwark", {"shield": "Prop_shield"})
	if not aaa:
		attach_rig()
		posture({"hunch": 0.22, "crouch": 0.3, "arm_reach": 0.1, "head_jut": 0.3, "limp": 0.3, "sway": 0.25, "twitch": 0.15, "splay": 0.42})
		if _rig:
			_rig.scale = Vector3(1.12, 0.92, 1.12)
	var col := get_node_or_null("Collision") as CollisionShape3D
	if col and col.shape is CapsuleShape3D:
		var cap := col.shape as CapsuleShape3D
		cap.height = CAPSULE_H * 0.92
		cap.radius = 0.42
		col.position.y = cap.height * 0.5
	if not aaa:
		set_flesh(KinLook.dress(self, "bulwark"))
	else:
		# the left fist closed on the shield's grip bar; the shield kept off the helm when a clip swings it in, and stood
		# held as the idle holds it while it idles and moves (the mocap walk's and run's wrist swung it flat, 14 Dec)
		AaaGrip.fit(_rig, "Left", "Prop_shield", SHIELD_GRIP)
	if _rig:
		_shield = _rig.find_child("Kin_shield_*", true, false) as MeshInstance3D


## Where the shield is now: its bone's socket on the shared body (a skinned mesh's own origin is the model's feet), the
## part itself on the procedural rig.
func _shield_at() -> Vector3:
	var s := _rig.socket("shield") if _rig else null
	return s.global_position if s != null else _shield.global_position


## The shield's transform as drawn: a skinned shield's rest geometry carried by its bone's pose (the mesh node itself
## stays at the model's origin); the part's own transform on the procedural rig.
func _shield_xf() -> Transform3D:
	var sk := _shield.get_node_or_null(_shield.skeleton) as Skeleton3D
	if sk == null or _shield.skin == null:
		return _shield.global_transform
	var skin := _shield.skin
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		if b >= 0 and sk.get_bone_name(b) == "Prop_shield":
			return sk.global_transform * sk.get_bone_global_pose(b) * skin.get_bind_pose(i)
	return _shield.global_transform


func has_shield() -> bool:
	return is_instance_valid(_shield) and shield_hp > 0.0


## In front, guard up: the shield takes it. Reeling (staggered, riposted) the guard is down.
func _absorb(dmg: float, from: Node) -> float:
	if not has_shield() or _state == DEAD or not (from is Node3D) or _face == null:
		return dmg
	if _state == RECOVER and _state_t < 0.0:
		return dmg
	var d := (from as Node3D).global_position - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return dmg
	var fwd := -_face.global_basis.z
	fwd.y = 0.0
	if fwd.normalized().dot(d.normalized()) < GUARD_ARC:
		return dmg
	shield_hp -= dmg * (2.0 if dmg >= 3.0 else 1.0)
	var at := _shield_at()
	Sfx.play_stream(Synth.get_stream("block"), at, -3.0 + minf(dmg, 3.0), 1.0 - minf(dmg, 3.0) * 0.06)
	Vfx.burst(at, Color(2.2, 1.2, 0.5), {"count": 14, "life": 0.3, "speed": Vector2(3.0, 7.0), "size": 0.03, "gravity": -9.0, "trail": 0.05, "dir": d.normalized(), "spread": 70.0})
	Vfx.burst(at, Color(0.3, 0.22, 0.15), {"count": 6, "life": 0.5, "speed": Vector2(1.0, 3.0), "size": 0.05, "gravity": -9.0, "additive": false})
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.35), "blocked", Color(0.7, 0.7, 0.75))
	if from is MagicBolt or from is Player:
		Hints.once(&"bulwark", "The shield turns blows from the front. Heavy blows splinter its boards and a full Lance breaks them; or go round it.")
	_hitstop = 2
	_flash = 0.05
	if _rig and _rig.has_method("flinch"):
		_rig.call("flinch", 0.25, 0.0)
	_knock = -d.normalized() * 1.2
	if shield_hp <= 0.0:
		_break_shield(d.normalized())
	return 0.0


## The shield splits: the boards fall (a copy tumbles away and sinks), it reels, and it comes on
## faster without it.
func _break_shield(toward: Vector3) -> void:
	shield_hp = 0.0
	var host := Vfx.host()
	if host and is_instance_valid(_shield):
		var drop := MeshInstance3D.new()
		drop.mesh = _shield.mesh
		drop.material_override = _shield.get_active_material(0)
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(drop)
		drop.global_transform = _shield_xf()
		var land := drop.global_position - toward * 0.8 + Vector3.DOWN * 1.1
		var tw := drop.create_tween().set_parallel(true)
		tw.tween_property(drop, "global_position", land, 0.45).set_ease(Tween.EASE_IN)
		tw.tween_property(drop, "rotation:x", drop.rotation.x - 1.4, 0.45).set_ease(Tween.EASE_IN)
		tw.chain().tween_interval(1.5)
		tw.chain().tween_property(drop, "scale", Vector3(1.0, 0.02, 1.0), 0.6)
		tw.chain().tween_callback(drop.queue_free)
	if is_instance_valid(_shield):
		_flesh.erase(_shield)
		_shield.queue_free()
	_shield = null
	var at := global_position + Vector3.UP * 1.0 - toward * 0.4
	Vfx.burst(at, WOODCHIPS, {"count": 34, "life": 0.9, "speed": Vector2(2.0, 6.0), "size": 0.07, "gravity": -11.0, "additive": false})
	Vfx.burst(at, Color(2.2, 1.2, 0.5), {"count": 20, "life": 0.4, "speed": Vector2(3.0, 8.0), "size": 0.03, "gravity": -9.0, "trail": 0.05})
	Sfx.play_stream(Synth.get_stream("block"), at, 2.0, 0.6)
	Sfx.play_stream(Synth.get_stream("stagger"), at, 0.0, 0.8)
	HitText.pop(global_position + Vector3.UP * (hp_bar_y + 0.6), "shield broken", Color(1.2, 0.75, 0.4), true)
	turn_rate = TURN_RATE
	walk_speed *= 1.25
	_stagger_cd = 0.0
	stagger()

const WOODCHIPS := Color(0.36, 0.26, 0.18)


func voice_family() -> String:
	return "bulwark"


func _hit_sound() -> String:
	return "stone"
