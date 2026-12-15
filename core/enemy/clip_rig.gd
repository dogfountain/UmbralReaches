extends CharacterRig
## A rig whose motion is AUTHORED: a modelled skeleton and keyframed clips made in Blender (a glb with a
## Skeleton3D, a skinned mesh and an AnimationPlayer), played back here. It answers the same calls Enemy makes on
## the procedural rigs (animate / telegraph / strike / flinch / stagger / howl / collapse / socket / muzzle), so a
## boss changes rig without its fight changing. The procedural rigs pose ~16 rigid joints by formula; a boss that
## fills the screen needs a spine, a jaw, a tail and cloth that follow through, and anticipation and recovery that
## somebody drew.
## No class_name (project rule): const ClipRig := preload("res://core/enemy/clip_rig.gd")
##
## Clips (any may be missing; the rig falls back to the nearest it has):
##   idle, walk, run          loops; walk and run are played at the pace of the ground covered (no skating)
##   windup, windup_hold      the tell: windup is stretched to the telegraph's length, then the hold loops
##   strike                   the blow and its recovery, back to idle
##   stagger                  the reel, for as long as the punish window
##   howl                     a call that is not an attack
##   air, land                a pounce in flight and its landing
##   death                    falls and stays down
## Sockets are bone attachments: `socket_bones` maps the names the game asks for to bones in the model.

const GruntModel := preload("res://core/enemy/grunt_model.gd")
const BossLook := preload("res://core/enemy/boss_look.gd")
const DwarfLook := preload("res://core/npc/dwarf_look.gd")
const AaaClips := preload("res://core/enemy/aaa_clips.gd")
const AaaHand := preload("res://core/enemy/aaa_hand.gd")
const AaaStance := preload("res://core/enemy/aaa_stance.gd")
const AaaFloor := preload("res://core/enemy/aaa_floor.gd")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const SHADER_2S := preload("res://core/enemy/grunt_pbr_2s.gdshader")
## The glowing parts of a villager-look model (eyes, flames, the reliquary): its sRGB vertex colour, bright, unlit.
## No instance uniforms here: a surface's own would take other slots than the flesh overlay's on the same mesh, and the
## overlay then read its dissolve from a slot nobody writes (the Abbot drew as a gold ghost when it held junk).
const GLOW_CODE := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
void fragment() {
	vec3 c = COLOR.rgb;
	c = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	ALBEDO = c * 2.4;
}
"""

## The flesh overlay of a villager-look model: hit flash, glint and the dissolve as additive light on the rim (instance uniforms
## the flesh shaders share). (30 Nov: moved here from villager_boss_rig.gd, deleted: the code-posed villager boss rig had no
## caller once the code-built bodies went, EN-17; this shader was all that was still read from it.)
const FX_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
instance uniform float hit_flash = 0.0;
instance uniform float glint = 0.0;
instance uniform float dissolve = 0.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// a blow lights the edge, it does not white the body out (under a held bolt the Anchoress was a white shape half the time)
	ALBEDO = vec3(1.0, 0.95, 0.88) * hit_flash * 0.4 * rim * rim + vec3(1.0, 0.52, 0.16) * (glint * 0.4 * rim + dissolve * (0.3 + 1.4 * rim));
}
"""

var scene_path := ""
## The model is built geometry with named surfaces (tools/blender/boss_build.py), not a baked atlas body.
var built := false
## Game socket name -> bone name. Names missing here are looked up as bones of the same name.
var socket_bones := {}
## Metres of ground one loop of the clip covers at speed scale 1 (measured in Blender from the feet).
var walk_stride := 1.6
var run_stride := 3.2
var sprint_stride := 4.0
## Ground speed (m/s, unscaled by the boss's size) at which the walk gives way to the run.
var run_at := 5.0
## The model's own facing: glb exports here face -Z, as the rigs do.
var model_yaw := 0.0
## The model is authored for the villagers' shader (tools/blender/vb_kit.py: COLOR = sRGB tint and AO, UV in metres,
## UV2.x = material layer; a surface named "glow" is lit), so it wears their look, not an atlas.
var villager_look := false
## A body on the shared UmbralHumanoid skeleton (docs/characters/aaa_pipeline.md): its clips are the library's, by archetype
## ("shambler", "soldier"), retargeted by the import's BoneMap, and its strides come from the library's measured speeds.
var archetype := &""
## Ground speed (m/s of the model) at which the run gives way to the sprint (the library's own, for a shared body).
var sprint_at := 99999.0
## A shared body's model faces +Z out of Blender (the humanoid faces -Y there): turned to the rigs' -Z by `fit`.
var keep_look := false                 ## the glb's own materials stay (a shared body is baked and textured in Blender)
## An AAA boss (tools/blender/aaa_boss.py, docs/world_aaa/bosses_aaa.md): its glb carries geometry, skin and clips only; each
## surface's material is named "<boss>_<set>" and wears the baked set "<boss_tex>_<set>_{albedo,normal,orm,emit}" in the
## grunts' PBR shader (hit flash, glint, dissolve), with `look` as that shader's parameters (rim, pulse, heat...).
var boss_tex := ""
var look := {}

var _model: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _state := &"idle"
var _lock_t := 0.0            ## seconds a one-shot still owns the body
var _hold := &""              ## the loop a one-shot hands over to (windup -> windup_hold)
var _dead := false
var _flinch := 0.0
var _flinch_side := 0.0
var _flinch_front := 1.0                          ## +1 struck from the front, -1 from behind
var _airborne := false
var _size := 1.0
var _sock_bone: PackedInt32Array = PackedInt32Array()
var _sock_node: Array[Node3D] = []
var _sock_rest: Array[Basis] = []


## Put an enemy on a clip rig: what its _build did with attach_rig() and EnemyBody.dress(), for a modelled skeleton.
## opts: walk_stride, run_stride, run_at, scale (Vector3, the kind's own proportions), cap (collision height factor).
static func fit(e: Node, scene: String, kind: StringName, bones: Dictionary, opts := {}) -> CharacterRig:
	var rig: CharacterRig = (load("res://core/enemy/clip_rig.gd") as GDScript).new()
	rig.set("scene_path", scene)
	rig.set("socket_bones", bones)
	rig.set("walk_stride", float(opts.get("walk_stride", 1.0)))
	rig.set("run_stride", float(opts.get("run_stride", 2.0)))
	rig.set("run_at", float(opts.get("run_at", 99.0)))
	rig.set("built", bool(opts.get("built", false)))
	rig.set("villager_look", bool(opts.get("villager_look", false)))
	rig.set("archetype", StringName(opts.get("archetype", &"")))
	rig.set("keep_look", bool(opts.get("keep_look", false)))
	rig.set("boss_tex", String(opts.get("boss_tex", "")))
	rig.set("look", opts.get("look", {}))
	rig.set("model_yaw", float(opts.get("model_yaw", PI if StringName(opts.get("archetype", &"")) != &"" else 0.0)))
	var en: Variant = e
	en.attach_rig(rig)
	rig.scale = opts.get("scale", Vector3.ONE)
	var col := e.get_node_or_null("Collision") as CollisionShape3D
	if col and col.shape is CapsuleShape3D and opts.has("cap"):
		var cap := col.shape as CapsuleShape3D
		cap.height = 1.7 * float(opts.cap)
		col.position.y = cap.height * 0.5
	var r: Variant = rig
	en.set_flesh(r.dress(kind))
	return rig


func _build() -> void:
	_sockets.clear()
	_equipped.clear()
	var ps := load(scene_path) as PackedScene if scene_path != "" else null
	if ps == null:
		push_error("ClipRig: no model at '%s'" % scene_path)
		_pelvis = ProcMesh.node(self, "Pelvis", Vector3(0, 0.9, 0))
		_chest = _pelvis
		_head = _pelvis
		for n: String in ["pelvis", "chest", "head", "body", "front"]:
			_sockets[n] = _pelvis
		return
	_model = ps.instantiate() as Node3D
	_model.name = "Model"
	_model.rotation.y = model_yaw
	add_child(_model)
	for n in _model.find_children("*", "Skeleton3D", true, false):
		_skeleton = n as Skeleton3D
	for n in _model.find_children("*", "AnimationPlayer", true, false):
		_anim = n as AnimationPlayer
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(n as MeshInstance3D)
	if _skeleton != null:
		var want := {"pelvis": "", "chest": "", "head": "", "body": "", "front": "", "tail": "", "hand_r": "", "hand_l": ""}
		for k: String in socket_bones:
			want[k] = socket_bones[k]
		for k: String in want:
			var bone: String = want[k] if want[k] != "" else k
			var idx := _skeleton.find_bone(bone)
			if idx < 0:
				continue
			# a socket is a joint in RIG axes (what the procedural rigs gave): it sits on the bone and turns with
			# it, but at rest it is unrotated, so an offset written for the old rigs still points the same way
			var at := Node3D.new()
			at.name = "Socket_" + k
			add_child(at)
			_sockets[k] = at
			_sock_bone.append(idx)
			_sock_node.append(at)
			_sock_rest.append(_skeleton.get_bone_global_rest(idx).basis.orthonormalized().inverse())
		_place_sockets()
	# the three joints the base class and Enemy read; fall back along the chain so none is null
	_pelvis = (_sockets.get("pelvis", _sockets.get("body", _model)) as Node3D)
	_chest = (_sockets.get("chest", _sockets.get("front", _pelvis)) as Node3D)
	_head = (_sockets.get("head", _chest) as Node3D)
	for k: String in ["pelvis", "chest", "head", "body", "front"]:
		if not _sockets.has(k):
			_sockets[k] = _chest if k in ["chest", "front"] else (_head if k == "head" else _pelvis)
	if archetype != &"" and _skeleton != null and AaaClips.has(archetype):
		_anim = AaaClips.install(_model, archetype)
		_set_library_strides()
		_find_grip()
		_leg_fit = AaaStance.fit(_skeleton, archetype)
		_floor = AaaFloor.attach(_skeleton, self)
	if _skeleton != null and (archetype != &"" or boss_tex != ""):
		_fold_thumbs()
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		# an UmbralHumanoid model (a "Hips" bone) or an AAA boss is keyed and exported at 30 frames a second: no stretch
		var aaa := archetype != &"" or boss_tex != "" or (_skeleton != null and _skeleton.find_bone("Hips") >= 0)
		clip_rate = 1.0 if aaa else _authored_rate()
		for nm: String in _anim.get_animation_list():
			var a := _anim.get_animation(nm)
			# an AAA boss's clip closes a loop on its first pose at its last frame. Exported slid to zero (boss_lib.export),
			# it is played as it comes; an older export began 1/30 s late (keyed from Blender's frame 1), so a loop held its
			# first pose a frame at each seam and a blow landed a frame late: its keys are slid back once (the Animation is
			# shared by every copy of the model)
			if boss_tex != "" and not a.has_meta(&"aaa_zero"):
				a.set_meta(&"aaa_zero", true)
				_slide_to_zero(a)
			if nm in ["idle", "walk", "run", "air"] or nm.ends_with("_hold"):
				a.loop_mode = Animation.LOOP_LINEAR
		_play(&"idle", 0.0)
	_spring_cloth()


static func _slide_to_zero(a: Animation) -> void:
	var t0 := INF
	for tr in a.get_track_count():
		if a.track_get_key_count(tr) > 0:
			t0 = minf(t0, a.track_get_key_time(tr, 0))
	if t0 == INF or t0 < 0.001:
		return
	for tr in a.get_track_count():
		for k in a.track_get_key_count(tr):            # every key moves by the same amount: their order holds
			a.track_set_key_time(tr, k, a.track_get_key_time(tr, k) - t0)
	a.length = maxf(a.length - t0, 1.0 / 30.0)

## A shared body carrying a prop in a hand (a Prop_ bone on that hand: tools/blender/aaa/live_kit.fist modelled the
## fingers closed round it as their rest) keeps that hand's fingers at rest whatever the clips' hand curl says, so the
## staff, the bell or the ladle never floats in an open hand.
func _find_grip() -> void:
	for side: String in ["Left", "Right"]:
		var hand := _skeleton.find_bone(side + "Hand")
		var holds := false
		for i in _skeleton.get_bone_count():
			if _skeleton.get_bone_parent(i) == hand and _skeleton.get_bone_name(i).begins_with("Prop_"):
				holds = true
		if not holds:
			continue
		for i in _skeleton.get_bone_count():
			var nm := _skeleton.get_bone_name(i)
			if nm.begins_with(side) and (nm.contains("Thumb") or nm.contains("Index") or nm.contains("Middle") or nm.contains("Ring") or nm.contains("Little")):
				_grip.append(i)


## A hand that carries nothing lets its thumb lie folded against the fingers: the clips' own thumb key reads as a thumbs-up on a
## shared skeleton (aaa_hand.gd solves the fold once; animate lays it over the clip). A hand with a Prop_ bone keeps its grip.
func _fold_thumbs() -> void:
	for side: String in ["Left", "Right"]:
		var hand := _skeleton.find_bone(side + "Hand")
		var holds := false
		for i in _skeleton.get_bone_count():
			holds = holds or (_skeleton.get_bone_parent(i) == hand and _skeleton.get_bone_name(i).begins_with("Prop_"))
		if not holds or boss_tex != "":      # (a boss's hand that carries something closes its fingers in AaaGrip; the thumb lies over them)
			_thumbs.merge(AaaHand.relaxed(_skeleton, side), true)


## A shared body walks the library's strides: metres a loop covers on the 1.8 m rig, scaled by this model's pelvis height.
func _set_library_strides() -> void:
	var hips := _skeleton.find_bone("Hips")
	var k := AaaClips.REFERENCE_HIPS
	if hips >= 0:
		k = maxf(_skeleton.get_bone_global_rest(hips).origin.y, 0.3)
	k /= AaaClips.REFERENCE_HIPS
	var w := AaaClips.clip_info(archetype, &"walk")
	var r := AaaClips.clip_info(archetype, &"run")
	var sp := AaaClips.clip_info(archetype, &"sprint")
	walk_stride = float(w.get(&"stride", walk_stride)) * k
	run_stride = float(r.get(&"stride", run_stride)) * k
	run_at = lerpf(float(w.get(&"speed", 1.0)), float(r.get(&"speed", 3.0)), 0.5) * k
	if not sp.is_empty():
		sprint_at = lerpf(float(r.get(&"speed", 3.0)), float(sp.get(&"speed", 6.0)), 0.5) * k
		sprint_stride = float(sp.get(&"stride", 3.0)) * k


## Cloth that moves: a model with spring chains (bones "<family><i>_<seg>", the old boss_humanoid_anim.py pipeline: the clips
## leave them at rest) gets a SpringBoneSimulator3D over them, so a cloak lags a turn, swings with the stride and the
## blow and settles after, and bell sleeves fall back down raised arms. Capsules on the trunk, legs and arms keep the
## cloth outside the body; a plane at the feet catches it when he falls. Rig units (the model's own scale).
## Held near the root and loose at the end: stiffer through the length, a cloak swung back to the chest's angle and
## flipped over the hood when he bent into a blow, and stood up when he lay dead.
const CLOTH_FAMILIES := [
	# [family, stiffness, at the root, at the end, drag, gravity, at the root, at the end, joint radius, colliders]
	# Each family meets only what it can touch: the cloak's top joints sit on the shoulders, and with the arm capsules
	# every swing of an arm shoved them out into a slab; a sleeve's chains start on the forearm they hang round.
	["cape", 0.9, 1.0, 0.25, 0.78, 2.4, 0.35, 1.0, 0.035, ["hips", "spine", "chest", "ground"]],
	["slv_l", 0.7, 1.0, 0.3, 0.65, 1.8, 0.6, 1.0, 0.025, ["chest", "spine", "upper_l", "ground"]],
	["slv_r", 0.7, 1.0, 0.3, 0.65, 1.8, 0.6, 1.0, 0.025, ["chest", "spine", "upper_r", "ground"]],
]
const CLOTH_COLLIDERS := [
	# the trunk's capsules sit inside the cloth's chains (they stand at 0.9 of the cloth's reach, about 0.18 out): at
	# 0.17-0.19 the chains started inside them and were shoved out, a slab of cloak held up through a lunge
	["hips", 0.12, 0.0, 0.1], ["spine", 0.11, 0.18, 0.09], ["chest", 0.13, 0.24, 0.12],
	["thigh_l", 0.13, 0.42, 0.21], ["thigh_r", 0.13, 0.42, 0.21], ["shin_l", 0.11, 0.42, 0.21], ["shin_r", 0.11, 0.42, 0.21],
	["upper_l", 0.09, 0.32, 0.16], ["upper_r", 0.09, 0.32, 0.16], ["fore_l", 0.07, 0.3, 0.15], ["fore_r", 0.07, 0.3, 0.15],
]   # [bone, radius, length (0: a sphere), offset along the bone]
var _springs: SpringBoneSimulator3D
const Smooth := preload("res://core/enemy/pose_smooth.gd")
var _flinch_v := 0.0                              ## the flinch is a critically damped spring (a blow kicks its speed)
var _dt := 0.0
var _pace_s := 1.0                                ## the clip's speed, smoothed: the ground speed is noisy tick to tick
# the skeleton as of the last two ticks (bone poses are not physics-interpolated; a model posed at 60 Hz steps on a faster screen)
var _bc_rot: Array[Quaternion] = []
var _bp_rot: Array[Quaternion] = []
var _bc_pos := PackedVector3Array()
var _bp_pos := PackedVector3Array()
var _bone_frame := -10
var _bone_primed := false
var _bone_gen := 0                 ## counts the captured ticks; _drawn_gen / _drawn_f: what the skeleton was last drawn at
var _drawn_gen := -1
var _drawn_f := -1.0
var _hold_forever := false                        ## the held clip after a boss move stays until the next call
## Authored seconds per glb second. tools/blender/vb_kit.py keys every clip at FPS = 30 (frame 1 + t * 30) in a Blender scene
## that exports at 24 frames a second, so each glb clip is 30/24 of the length it was keyed at (the abbot's 6 s idle is
## 7.54 s). The fights are timed to the authored seconds (the Crown's verdict jolts at 1.4/2.3/3.2 s, its rings land
## then), so the rig plays at this rate (_authored_rate: 1.0 again for a model exported at the rate it was keyed).
var clip_rate := 1.0
var _last_strike := -10.0
var _chained := false
var _tell_left := 0.0                             ## a shared body's held tell lets go this long after the telegraph (a feint is never struck)
var _grip := PackedInt32Array()                   ## finger bones closed round a carried prop: held at their rest (the modelled grip)
var _floor: SkeletonModifier3D                     ## keeps a corpse's legs above the ground (aaa_floor.gd), on from collapse()
var _leg_fit := {}                                 ## the pelvis shifted by its Root bone's offset, so a body stands on the floor (aaa_stance.gd)
var _thumbs := {}                                 ## thumb bone -> rotation: the thumb of a hand that carries nothing, folded in (aaa_hand.gd)
## The upper arms turned this far (rad) out from the sides, over every clip: the mocap was made on a bare figure, and its
## idle hung the Pilgrim's hand inside the skirt of its habit (15 Dec: the hand showed through the robe as through a slit).
var arm_out := 0.0
var _arms := PackedInt32Array()                   ## the bones arm_out turns


func _spring_cloth() -> void:
	if _skeleton == null:
		return
	if boss_tex != "":
		_springs = ClothSprings.attach(_skeleton)       # "Cloth_<family>_<k>_<seg>" chains (core/anim/cloth_springs.gd)
		_boss_skirts()
		return
	var chains: Array = []                 # [root name, end name, family row]
	for fam: Array in CLOTH_FAMILIES:
		var k := 0
		while _skeleton.find_bone("%s%d_0" % [fam[0], k]) >= 0:
			var last := 0
			while _skeleton.find_bone("%s%d_%d" % [fam[0], k, last + 1]) >= 0:
				last += 1
			chains.append(["%s%d_0" % [fam[0], k], "%s%d_%d" % [fam[0], k, last], fam])
			k += 1
	if chains.is_empty():
		return
	var sb := SpringBoneSimulator3D.new()
	sb.name = "Cloth"
	_skeleton.add_child(sb)
	sb.setting_count = chains.size()
	for k in chains.size():
		var ch: Array = chains[k]
		var fam: Array = ch[2]
		sb.set_root_bone_name(k, ch[0])
		sb.set_end_bone_name(k, ch[1])
		sb.set_extend_end_bone(k, true)
		sb.set_end_bone_direction(k, SpringBoneSimulator3D.BONE_DIRECTION_FROM_PARENT)
		sb.set_end_bone_length(k, _skeleton.get_bone_rest(_skeleton.find_bone(ch[1])).origin.length())
		sb.set_radius(k, fam[8])
		sb.set_stiffness(k, fam[1])
		sb.set_stiffness_damping_curve(k, _ramp(fam[2], fam[3]))
		sb.set_drag(k, fam[4])
		sb.set_gravity(k, fam[5])
		sb.set_gravity_damping_curve(k, _ramp(fam[6], fam[7]))
		if _skeleton.find_bone("hips") >= 0:
			# simulated about the hips, not the world: in world space a lunge left the hem behind and the chain flung
			# it up to hip height (the hem rose 0.6 in a strike); the body's turns, bends and gravity still swing it
			sb.set_center_from(k, SpringBoneSimulator3D.CENTER_FROM_BONE)
			sb.set_center_bone_name(k, "hips")
	for c: Array in CLOTH_COLLIDERS:
		if _skeleton.find_bone(c[0]) < 0:
			continue
		var col: SpringBoneCollision3D
		if float(c[2]) > 0.0:
			var cap := SpringBoneCollisionCapsule3D.new()
			cap.set_radius(c[1])
			cap.set_height(float(c[2]) + 2.0 * float(c[1]))
			col = cap
		else:
			var sp := SpringBoneCollisionSphere3D.new()
			sp.set_radius(c[1])
			col = sp
		col.name = c[0]
		sb.add_child(col)
		col.set_bone_name(c[0])
		col.set_position_offset(Vector3(0.0, c[3], 0.0))
	var ground := SpringBoneCollisionPlane3D.new()
	ground.name = "ground"
	sb.add_child(ground)
	ground.position.y = -0.04          # under the hem's joints (on the floor, with their radius they sat inside it, and
	                                   # a dropped stance shoved the cloak's whole lower panel up and out like a slab)
	for k in chains.size():
		var want: Array = (chains[k][2] as Array)[9]
		var paths: Array[NodePath] = []
		for nm: String in want:
			if sb.has_node(nm):
				paths.append(sb.get_path_to(sb.get_node(nm)))
		sb.set_enable_all_child_collisions(k, false)
		sb.set_collision_count(k, paths.size())
		for i in paths.size():
			sb.set_collision_path(k, i, paths[i])
	_springs = sb


## A boss's long skirt starts round the thighs: the shared rows' thigh capsules (sized for a man's kilt) held its chains'
## first joints inside them and shoved half the robe up into the body. Its chains meet only the shins and the ground.
## (25 Nov) A boss's robe and bell sleeves were draped in Blender's cloth sim, flare and fall already in their rest: the
## shared rows' gravity (2.2, 1.8) pulled each chain plumb, so a flared hem closed in round the feet (a stepping foot
## stood outside it) and a bell sleeve slid off the forearm. Stiffer, lighter: the drape holds and still swings.
const BOSS_DRAPE := {"Cloth_robe": [1.6, 0.8], "Cloth_sleeve": [1.4, 0.7]}     # stiffness, gravity


func _boss_skirts() -> void:
	if _springs == null:
		return
	for k in _springs.setting_count:
		var root := String(_springs.get_root_bone_name(k))
		for fam: String in BOSS_DRAPE:
			if root.begins_with(fam):
				_springs.set_stiffness(k, BOSS_DRAPE[fam][0])
				_springs.set_gravity(k, BOSS_DRAPE[fam][1])
		if not root.begins_with("Cloth_robe"):
			continue
		var keep: Array[NodePath] = []
		for i in _springs.get_collision_count(k):
			var path := _springs.get_collision_path(k, i)
			if not String(path).contains("UpperLeg"):
				keep.append(path)
		_springs.set_collision_count(k, keep.size())
		for i in keep.size():
			_springs.set_collision_path(k, i, keep[i])


## A curve from `a` at the root of a chain to `b` at its end (a damping curve multiplies a setting along the chain).
static func _ramp(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(1.0, maxf(a, b))
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(1.0, b))
	return c


## The skinned meshes wearing the kind's material (flash, glint, dissolve): what Enemy.set_flesh wants.
func dress(kind: StringName) -> Array[MeshInstance3D]:
	if boss_tex != "":
		return _dress_boss()
	if villager_look:
		return _dress_villager()
	if keep_look:
		return _dress_shared(kind)
	# a BUILT model names its surfaces (wool, trim, bone...) and wears tiling materials; a baked one wears its atlas
	if built and BossLook.has(kind) and not (GruntModel.KINDS.has(kind) and ResourceLoader.exists(GruntModel._tex(kind, "albedo"))):
		return BossLook.dress(kind, _meshes)
	var mat := GruntModel.material(kind) if GruntModel.has(kind) else null
	var phase := randf() * TAU
	for mi in _meshes:
		if mat != null:
			mi.material_override = mat
			mi.set_instance_shader_parameter(&"pulse_phase", phase)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return _meshes


## A shared body keeps the materials baked into its glb. Where they carry maps, the kind's grunt shader wears them (hit flash,
## glint, the rim and the dissolve read from it), so the body takes damage like every other foe.
func _dress_shared(kind: StringName) -> Array[MeshInstance3D]:
	var phase := randf() * TAU
	var shaded: Array[MeshInstance3D] = []
	for mi in _meshes:
		var mesh := mi.mesh
		var worn := false
		if mesh != null:
			for i in mesh.get_surface_count():
				var sm := mesh.surface_get_material(i)
				if GruntModel.KINDS.has(kind) and not _maps(sm).is_empty():
					mi.set_surface_override_material(i, _shared_shader(sm, kind))
					worn = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# only the meshes in the grunt shader take its instance uniforms (flash, glint, dissolve): an untextured part
		# (the ember eyes, lit by their own emission) has none, and every set on it was an error (161 in combat_r31)
		if worn:
			mi.set_instance_shader_parameter(&"pulse_phase", phase)
			shaded.append(mi)
	return shaded


## One grunt-shader material per (glb material, kind), shared by every foe of the kind: a camp spawning and losing foes all
## night makes no new materials (each foe's variation is its instance uniforms: pulse_phase, hit_flash, glint, dissolve).
static var _shared_mats := {}


## The maps and the cull of a glb material, empty when it has no albedo texture: a StandardMaterial3D as imported, or the cover
## master's ShaderMaterial it became (cover_materials.gd converts a mesh's surfaces in place once one is in the tree, so every
## foe after the first of a kind sees the converted one).
static func _maps(sm: Material) -> Dictionary:
	if sm is BaseMaterial3D:
		var b := sm as BaseMaterial3D
		if b.albedo_texture == null:
			return {}
		return {"albedo": b.albedo_texture, "normal": b.normal_texture, "orm": b.get_texture(BaseMaterial3D.TEXTURE_ROUGHNESS),
			"emit": b.emission_texture, "two": b.cull_mode == BaseMaterial3D.CULL_DISABLED}
	if sm is ShaderMaterial:
		var w := sm as ShaderMaterial
		var a: Variant = w.get_shader_parameter("texture_albedo")
		if not (a is Texture2D) or w.shader == null:
			return {}
		return {"albedo": a, "normal": w.get_shader_parameter("texture_normal"), "orm": w.get_shader_parameter("texture_roughness"),
			"emit": w.get_shader_parameter("texture_emission"), "two": w.shader.code.contains("cull_disabled")}
	return {}


func _shared_shader(sm: Material, kind: StringName) -> ShaderMaterial:
	var key := "%d:%s" % [sm.get_instance_id(), kind]
	if _shared_mats.has(key) and is_instance_valid(_shared_mats[key]):
		return _shared_mats[key]
	var mp := _maps(sm)
	var m := ShaderMaterial.new()
	_shared_mats[key] = m
	# two-sided cloth (the glb's double-sided gear) keeps both faces: culled, a robe's far side showed through it
	m.shader = SHADER_2S if bool(mp.two) else GruntModel.SHADER
	m.set_shader_parameter("albedo_tex", mp.albedo)
	m.set_shader_parameter("normal_tex", mp.normal)
	m.set_shader_parameter("orm_tex", mp.orm)
	m.set_shader_parameter("emit_tex", mp.emit)
	var params: Dictionary = GruntModel.KINDS[kind][1]
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


## The boss's baked sets in the grunts' PBR shader, one material per set shared by every copy (the loading screen's warm
## copy compiles the very pipeline the fight draws with).
static var _boss_mats := {}


func _dress_boss() -> Array[MeshInstance3D]:
	var phase := randf() * TAU
	for mi in _meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var sm := mesh.surface_get_material(i)
			var nm: String = sm.resource_name if sm != null else ""
			var set_ := nm.get_slice("_", nm.get_slice_count("_") - 1) if nm != "" else "body"
			mi.set_surface_override_material(i, _boss_mat(set_))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.set_instance_shader_parameter(&"pulse_phase", phase)
		# the importer's automatic LODs simplify a garment's two thin shells and its tattered hem badly (holes in a robe at
		# fight distance); a boss holds its full mesh much longer and only drops detail far off
		mi.lod_bias = 4.0
	return _meshes


func _boss_mat(set_: String) -> ShaderMaterial:
	var key := boss_tex + "_" + set_
	if _boss_mats.has(key):
		return _boss_mats[key]
	var m := ShaderMaterial.new()
	m.shader = GruntModel.SHADER
	for map: String in ["albedo", "normal", "orm", "emit"]:
		for ext: String in [".jpg", ".png"]:
			var path := "%s_%s%s" % [key, map, ext]
			if ResourceLoader.exists(path):
				m.set_shader_parameter(map + "_tex", load(path))
				break
	for k: String in look:
		m.set_shader_parameter(k, look[k])
	_boss_mats[key] = m
	return m


static var _glow_mat: ShaderMaterial
static var _fx_mat: ShaderMaterial


## The villagers' boss material on the body, the glow surface lit, and the flesh overlay (hit flash, glint, dissolve).
func _dress_villager() -> Array[MeshInstance3D]:
	if _glow_mat == null:
		var gs := Shader.new()
		gs.code = GLOW_CODE
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = gs
		var fs := Shader.new()
		fs.code = FX_CODE
		_fx_mat = ShaderMaterial.new()
		_fx_mat.shader = fs
	for mi in _meshes:
		var mesh := mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var sm := mesh.surface_get_material(i)
			var nm: String = (sm.resource_name if sm != null else "") + " " + mesh.surface_get_name(i)
			mi.set_surface_override_material(i, _glow_mat if nm.contains("glow") else DwarfLook.material_boss())
		mi.material_overlay = _fx_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return _meshes


## A move of the boss's own (a clip named for it: "toll", "sweep"...), played once over `dur` seconds (its own length
## when 0), then back to the idle. False when the model has no such clip, so the fight falls back to the shared calls.
## `then`: a looping clip held after it until the next move, stagger or strike (a boss rooted for its intermission).
func boss_move(nm: StringName, dur := 0.0, then := &"") -> bool:
	if _dead or not has_clip(nm):
		return false
	_hold = then if then != &"" and has_clip(then) else &""
	_hold_forever = _hold != &""
	var l := _len(nm)
	var d := l if dur <= 0.0 else maxf(dur, 0.2)
	_play(nm, 0.2, l / d)
	_lock_t = d
	return true


## The model's skeleton (a carried prop on a Prop_ bone is found through it), null until built.
func model_skeleton() -> Skeleton3D:
	return _skeleton


func has_clip(nm: StringName) -> bool:
	return _anim != null and _anim.has_animation(nm)


## A clip's length in authored seconds (what the fight times its moves by).
func _len(nm: StringName) -> float:
	return _anim.get_animation(nm).length / clip_rate if has_clip(nm) else 0.0


func _play(nm: StringName, blend := 0.2, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(nm):
		return
	_state = nm
	_anim.play(nm, blend * clip_rate, speed)


## 30/24 when the model's clips were keyed at 30 frames a second and exported at 24. The importer moves every first key to 0
## and resamples, so the tell is the lengths: a 24 fps export ends each clip on a whole 24th of a second (1 + the clip's
## frames, over 24); a clip keyed and exported at 30 does that only one time in five. All of them on a 24th: stretched.
func _authored_rate() -> float:
	var n := 0
	for nm: String in _anim.get_animation_list():
		var f := _anim.get_animation(nm).length * 24.0
		if absf(f - roundf(f)) > 0.01:
			return 1.0
		n += 1
	return 1.25 if n >= 4 else 1.0


func animate(vel: Vector3, on_floor: bool, delta: float) -> void:
	if delta <= 0.0:
		return
	_t += delta
	_size = maxf(global_basis.get_scale().y, 0.01)
	_dt = delta
	var sp := Smooth.spring(_flinch, _flinch_v, 0.0, 14.0, delta)
	_flinch = sp.x
	_flinch_v = sp.y
	_tick_lean(delta)
	if _model != null:
		# a hit rocks the whole body off the blow for a moment, on top of whatever clip is playing
		# by the blow's direction: from the front the chest rocks back, from behind it pitches forward,
		# from a side it rolls and twists off it. A special's tell leans it (tell_as; the model's own forward is +Z
		# before model_yaw, so + pitch tips it that way whichever way the glb faced)
		_model.rotation.x = -_flinch * 0.12 * _flinch_front - _tell_lean.x * cos(model_yaw)
		_model.rotation.z = _flinch * _flinch_side * 0.14 + _tell_lean.y
		_model.rotation.y = model_yaw + _flinch * _flinch_side * 0.07
	if _anim == null:
		return
	if not _dead:
		if archetype != &"" and (_state == &"windup" or _state == &"windup_hold"):
			_tell_left -= delta
			if _tell_left <= 0.0:
				_state = &"idle"
				_hold = &""
				_lock_t = 0.0
		_lock_t = maxf(_lock_t - delta, 0.0)
		if _lock_t <= 0.0:
			if _hold != &"":
				_play(_hold, 0.12)
				_hold = &""
				_lock_t = INF if (_state == &"windup_hold" or _hold_forever) else 0.0     # a tell is held until the strike or a stagger ends it
				_hold_forever = false
			elif _state != &"windup_hold":
				_locomote(vel, on_floor)
	if arm_out != 0.0 and _arms.is_empty():
		for b: String in ["LeftUpperArm", "RightUpperArm"]:
			if _skeleton.find_bone(b) >= 0:
				_arms.append(_skeleton.find_bone(b))
	for i in _arms:                                   # (from their rest where a clip has no track for them: the turn below never adds up)
		_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
	_anim.advance(delta * clip_rate)
	for i in _arms:                                   # about the body's fore-aft axis at the shoulder, each arm away from the other
		var up := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(i)).basis.get_rotation_quaternion()
		var turn := Quaternion(Vector3.BACK, arm_out * signf(_skeleton.get_bone_global_rest(i).origin.x))
		_skeleton.set_bone_pose_rotation(i, up.inverse() * turn * up * _skeleton.get_bone_pose_rotation(i))
	for i in _grip:
		_skeleton.set_bone_pose_rotation(i, _skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
	for i: int in _thumbs:
		_skeleton.set_bone_pose_rotation(i, _thumbs[i])
	if not _leg_fit.is_empty():
		AaaStance.plant(_skeleton, _leg_fit)
	_capture_bones()
	_place_sockets()


## Keep the skeleton's last two ticks (after the clip advanced), and draw between them every rendered frame.
func _capture_bones() -> void:
	if _skeleton == null:
		return
	var n := _skeleton.get_bone_count()
	if _bc_rot.size() != n:
		_bc_rot.resize(n)
		_bp_rot.resize(n)
		_bc_pos.resize(n)
		_bp_pos.resize(n)
		_bone_primed = false
	for i in n:
		_bp_rot[i] = _bc_rot[i]
		_bp_pos[i] = _bc_pos[i]
		_bc_rot[i] = _skeleton.get_bone_pose_rotation(i)
		_bc_pos[i] = _skeleton.get_bone_pose_position(i)
		if not _bone_primed:
			_bp_rot[i] = _bc_rot[i]
			_bp_pos[i] = _bc_pos[i]
	_bone_primed = true
	_bone_frame = Engine.get_physics_frames()
	_bone_gen += 1


var _sk_cc := -1
var _sk_mod := false


func _has_modifier() -> bool:
	var cc := _skeleton.get_child_count()
	if cc != _sk_cc:
		_sk_cc = cc
		_sk_mod = false
		for c in _skeleton.get_children():
			if c is SkeletonModifier3D:
				_sk_mod = true
				break
	return _sk_mod


func _process(_delta: float) -> void:
	if _dead and villager_look and not _meshes.is_empty():
		var d := float(_meshes[0].get_instance_shader_parameter(&"dissolve"))
		for mi in _meshes:
			mi.transparency = clampf(d * 1.15, 0.0, 1.0)
	if _skeleton == null or not _bone_primed:
		return
	var live := is_physics_interpolated_and_enabled() and Engine.get_physics_frames() - _bone_frame < 2
	var f := Engine.get_physics_interpolation_fraction() if live and _blend_seen() else 1.0
	if f == _drawn_f and _bone_gen == _drawn_gen and not _has_modifier():
		return                                   # (the same blend of the same two ticks is already on the skeleton; a grip's modifier works from the redrawn pose)
	_drawn_f = f
	_drawn_gen = _bone_gen
	for i in _bc_rot.size():
		_skeleton.set_bone_pose_rotation(i, _bp_rot[i].slerp(_bc_rot[i], f))
		_skeleton.set_bone_pose_position(i, _bp_pos[i].lerp(_bc_pos[i], f))


# A foe out of view or past BLEND_FAR shows each tick's pose as it lands: the in-between blend is 58 bones of GDScript a
# frame per foe (the 14 Dec perf audit: 0.5-1 ms in a ten-foe fight). Asked of the camera every 6th frame, not each one.
const BLEND_FAR := 22.0
var _seen_frame := -100
var _seen := true


func _blend_seen() -> bool:
	var now := Engine.get_process_frames()
	if now - _seen_frame < 6:
		return _seen
	_seen_frame = now
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var at := global_position
	_seen = cam == null or (cam.global_position.distance_squared_to(at) < BLEND_FAR * BLEND_FAR
			and cam.is_position_in_frustum(at + Vector3.UP))
	return _seen


func _place_sockets() -> void:
	if _skeleton == null:
		return
	var rel := global_transform.affine_inverse() * _skeleton.global_transform
	for i in _sock_node.size():
		var xf := rel * _skeleton.get_bone_global_pose(_sock_bone[i])
		_sock_node[i].transform = Transform3D(xf.basis.orthonormalized() * _sock_rest[i], xf.origin)


func _locomote(vel: Vector3, on_floor: bool) -> void:
	if not on_floor and has_clip(&"air"):
		if not _airborne:
			_airborne = true
			_play(&"air", 0.12)
		return
	if _airborne:
		_airborne = false
		if has_clip(&"land"):
			_play(&"land", 0.05)
			_lock_t = _len(&"land")
			return
	# ground speed as the model walks it: a boss three times the size covers three times the ground a stride
	var speed := Vector2(vel.x, vel.z).length() / _size
	var thr := 0.1 if (_state == &"walk" or _state == &"run") else 0.2        # a hysteresis: ground speed hovering at the edge flickered idle and walk
	if speed < thr:
		if _state != &"idle":
			_play(&"idle", 0.3)
		return
	var run := speed >= run_at and has_clip(&"run")
	var nm: StringName = &"run" if run else &"walk"
	var stride := run_stride if run else walk_stride
	if speed >= sprint_at and has_clip(&"sprint"):
		nm = &"sprint"
		stride = sprint_stride
	var pace := speed * _len(nm) / maxf(stride, 0.01)          # clip loops a second the ground asks for, over the clip's own
	if _state != nm:
		_pace_s = pace
		_play(nm, 0.25, pace)
	else:
		_pace_s = lerpf(_pace_s, pace, 1.0 - exp(-6.0 * _dt))
	_anim.speed_scale = 1.0
	_anim.play(nm, -1.0, clampf(_pace_s, 0.35, 2.2))


func cast(_sound := "") -> void:
	telegraph(maxf(_len(&"windup"), 0.4))


## The tell before a strike, `dur` seconds long: the windup clip stretched or squeezed to fit, then its hold.
func telegraph(dur: float) -> void:
	if _dead:
		return
	var l := _len(&"windup")
	if l <= 0.0:
		return
	dur = maxf(dur, 0.12)
	_tell_left = dur + 0.3
	var rise := minf(l, dur) if has_clip(&"windup_hold") else dur     # with a hold, the rise keeps its own pace when there is time
	_play(&"windup", 0.12, l / rise)
	_lock_t = rise
	_hold = &"windup_hold" if has_clip(&"windup_hold") else &""
	if _hold == &"":
		_lock_t = dur + 0.3


## (30 Nov: audit EN-9) A special's own tell on a shared body. The library has one windup for every move (no spit, throw,
## slam, charge, toll or dart clip: keying those is Blender work, listed in the fix log), so every special read as the
## same rear-up and the floor's paint was the only tell. Until then each reads in the BODY from what the library has: its
## own clip (windup, howl, sprint, a turn, land) at its own pace, and a lean of the whole model held through the tell and
## eased home after (pitched forward over a charge, rocked back for a throw or a hurl, coiled to one side for a dart).
## kind -> [clip, the share of it played over the tell, pitch (rad, + forward), roll (rad), and true when the kind's own
## release plays no blow (a spit, a hurl): the strike clip then throws it forward as the tell ends]
const TELLS := {
	&"spit": [&"howl", 0.45, -0.2, 0.0, true],    # the head thrown back, gathering in the throat, then snapped forward
	&"lob": [&"howl", 0.6, -0.32, 0.0, true],     # rocked far back, the sac heaved up and over
	&"throw": [&"windup", 1.0, -0.24, 0.2],       # drawn back and turned side-on, the arm held
	&"sigil": [&"howl", 0.75, -0.1, 0.0],         # both arms raised to the sky over the mark
	&"shroud": [&"howl", 0.5, 0.16, 0.0],         # bowed over the packmate it works on
	&"slip": [&"turn_l", 1.0, 0.2, -0.24],        # a low twist away
	&"slam": [&"windup", 1.0, 0.18, 0.0],         # hunched over the fists, both raised for the ground
	&"charge": [&"sprint", 0.35, 0.4, 0.0],       # pitched hard forward, pawing in place
	&"dart": [&"turn_r", 1.0, 0.3, 0.3],          # coiled low and to one side
	&"toll": [&"howl", 1.0, -0.08, 0.12],         # the bell swung high, the body swaying under it
	&"clang": [&"windup", 1.0, -0.18, -0.14],     # the bell drawn back across the body
	&"hurl": [&"windup", 1.0, -0.3, 0.1, true],   # leaned back with the slag held in both hands, then flung
	&"dive": [&"land", 1.0, 0.34, 0.0],           # nose down for the earth
	&"brood": [&"howl", 1.0, -0.18, 0.0],         # reared, the sac swelling
}
var _tell_lean := Vector2.ZERO          ## pitch, roll now (sprung toward _tell_lean_to while a tell lasts, then home)
var _tell_lean_v := Vector2.ZERO
var _tell_lean_to := Vector2.ZERO
var _tell_lean_t := 0.0
var _release := false             ## the tell's end plays the strike (TELLS' fifth field)


func tell_as(kind: StringName, dur: float) -> void:
	var t: Array = TELLS.get(kind, [])
	if _dead or t.is_empty():
		telegraph(dur)
		return
	var nm: StringName = t[0]
	if nm == &"windup" or not has_clip(nm):
		telegraph(dur)                          # the windup and its hold, as ever, under the lean
	else:
		dur = maxf(dur, 0.12)
		_hold = &""
		_play(nm, 0.12, _len(nm) * float(t[1]) / dur)
		_lock_t = dur                           # the special's own release (strike, a spit) takes the body back
	_tell_lean_to = Vector2(float(t[2]), float(t[3]))
	_tell_lean_t = maxf(dur, 0.12)
	_release = t.size() > 4 and bool(t[4])


## The tell's lean, sprung in and out (on the model, over the clip and the flinch's rock): + pitch leans the body forward.
func _tick_lean(delta: float) -> void:
	if _tell_lean_t > 0.0 and _tell_lean_t <= delta and _release:
		strike()                                # the shot leaves: the body throws it
	_tell_lean_t = maxf(0.0, _tell_lean_t - delta)
	var to := _tell_lean_to if _tell_lean_t > 0.0 and not _dead else Vector2.ZERO
	if to == Vector2.ZERO and _tell_lean.length_squared() < 0.00001 and _tell_lean_v.length_squared() < 0.00001:
		_tell_lean = Vector2.ZERO
		return
	var px := Smooth.spring(_tell_lean.x, _tell_lean_v.x, to.x, 9.0, delta)
	var py := Smooth.spring(_tell_lean.y, _tell_lean_v.y, to.y, 9.0, delta)
	_tell_lean = Vector2(px.x, py.x)
	_tell_lean_v = Vector2(px.y, py.y)


func strike() -> void:
	if _dead:
		return
	_hold = &""
	_release = false
	_tell_lean_t = minf(_tell_lean_t, 0.08)           # the blow goes: the lean eases home through it
	var nm := &"strike"
	if archetype != &"" and has_clip(&"strike_b") and _t - _last_strike < 1.6 and not _chained:
		nm = &"strike_b"                  # a chained rake is the other arm's: the library's second blow
	_chained = nm == &"strike_b"
	_last_strike = _t
	if has_clip(nm):
		_play(nm, 0.04)
		_lock_t = _len(nm)
	else:
		_lock_t = 0.0


func howl(dur: float) -> void:
	if _dead or not has_clip(&"howl"):
		return
	_hold = &""
	var l := _len(&"howl")
	_play(&"howl", 0.2, l / maxf(dur, 0.2))
	_lock_t = maxf(dur, 0.2)


func flinch(amount: float, side := 0.0) -> void:
	react(amount, side, 1.0)


## A blow's reaction by its direction and weight. `front`: +1 struck from the front .. -1 from behind;
## `side`: -1..1 across the body. The additive kick always plays (it rocks the model off the blow, harder with
## `amount`); a shared body adds its directional clip when it is not mid-tell or mid-blow, so a hit from behind
## plays hit_back and the tell stays readable.
func react(amount: float, side := 0.0, front := 1.0) -> void:
	_flinch_v += clampf(amount, 0.0, 1.0) * 38.0
	_flinch_side = side
	_flinch_front = front
	var nm := &"hit_back" if front < -0.35 and has_clip(&"hit_back") else &"hit_front"
	if archetype != &"" and amount >= 0.4 and not _dead and _lock_t <= 0.0 and has_clip(nm) \
			and _state != &"windup" and _state != &"windup_hold" and _state != &"strike":
		_play(nm, 0.05)
		_lock_t = _len(nm)


func stagger() -> void:
	if _dead:
		return
	_hold = &""
	_release = false                             # a broken tell throws nothing
	_tell_lean_t = 0.0
	_flinch_v += 38.0
	if has_clip(&"stagger"):
		_play(&"stagger", 0.08)
		_lock_t = _len(&"stagger")
	else:
		_lock_t = 0.0


## The death clip's length in seconds as it plays (0 when the model has none): Enemy animates the fall this long, then
## lets the body lie before it burns (30 Nov: audit EN-3; the fall was cut at 1.4 s).
func death_len() -> float:
	return _len(&"death")


func collapse(_back := false) -> void:
	if _dead:
		return
	_dead = true
	_hold = &""
	if _floor != null:
		_floor.active = true
	if has_clip(&"death"):
		_play(&"death", 0.1)


func muzzle() -> Vector3:
	var m := _sockets.get("muzzle", _sockets.get("head")) as Node3D
	return m.global_position if m != null else global_position + Vector3.UP
