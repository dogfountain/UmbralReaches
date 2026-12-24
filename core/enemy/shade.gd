class_name Shade
extends Node3D
## The Hollow One. Born when Gloom reaches its cap: it tears into the world behind you, a six-metre shroud with a crowned
## bone mask in the void of a hood, and drifts after you high above the ground. It is fled, not fought: bolts and spells
## pass through it, and only light unmakes it (a fire, a brazier, a Lantern Ward). It closes at a pace between the
## wanderer's walk and sprint, so a walk loses ground and a run to a light wins; its reach Hollows.
##
## The body is a Blender-authored model (art/models/aaa/shade.glb, tools/blender/shade_aaa.py, docs/world_aaa/shade.md): a tall
## torn mantle of rotting ceremonial cloth over an oxblood robe, a stole hung with prayer strips, a hood whose void holds a
## cracked bone mask with two cold eyes, a crown of fused bone and blackened iron, long arms with four-jointed fingers, and a
## halo of bone and dark-glass shards with violet light inside. Its clips (idle, chase, reach, take, recoil, unmake, emerge)
## play through an AnimationTree driven by its state; the mantle, robe, hood tail and strips are spring chains blown by the
## weather's wind (ClothSprings + WxState) and trailing its motion; the head turns to you.
##
## Presence: a dark fog sheds from the hem (a fog volume and smoke from a ring at the hem), a pool of shadow and the halo's
## violet light move over the ground beneath it, the camera trembles as it nears, the eyes and the cracks brighten as it reaches.
##
## Pooled (it is born and unmade many times a night): the model is built ONCE with everything that rides it (materials, the
## head's look, the cloth springs, the halo and the eye lights, the fog, smoke, motes and shadow pool) and recycled: an unmade
## Shade hands its model back to the pool hidden and still (Shade.prepare builds the first one behind the loading cover), the
## next birth takes it and resets it. Nothing is instanced at a birth but this node, its whisper, its hurtbox and the clips' tree.

const WHISPER := preload("res://art/audio/shade_whisper.wav")
const MODEL := preload("res://art/models/aaa/shade.glb")
const CLOTH_SH := preload("res://world/vfx/shade_cloth.gdshader")
const BONE_SH := preload("res://world/vfx/shade_bone.gdshader")
const GLOW_SH := preload("res://world/vfx/shade_glow.gdshader")
const ClothSprings := preload("res://core/anim/cloth_springs.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const TEX := "res://art/models/aaa/shade/shade_%s_%s.png"
const HOVER := 3.4              ## core height above the player's feet
const REACH := 1.8              ## horizontal distance at which it takes you
const PRESENCE_R := 14.0        ## camera tremor radius
const SPEED := 5.4              ## midway between the wanderer's walk (4.05) and sprint (6.75): run to a light. It was 6.0 against 4.5 and 7.5,
                                ## and stayed 6.0 when the wanderer was slowed to 90 % (W27), which halved the sprint's lead
const SIZE := 3.3               ## the body against the 1.8 m humanoid the cloth rows were tuned on
const LOD_END := [26.0, 60.0]   ## the model's LOD0 -> LOD1 -> LOD2 visibility ranges (m), dithered over LOD_FADE
const LOD_FADE := 4.0
const HALO_SPIN := 0.3          ## rad/s
const EYE_COL := Color(0.62, 0.9, 1.0)
const VIOLET := Color(0.62, 0.3, 1.0)
const WHISPER_STOP := 30.0      ## m from the camera beyond which the whisper loop is stopped

var target: Player
var speed := SPEED
var _t := 0.0
var _dying := false
var _blocked_t := 0.0
var _wall := false              ## a wall across the line to her (10 Hz)
var _look_cd := 0.0
var _corner := Vector3.INF      ## the next path corner round it (NavAssist), INF: none
var _nav: NavAssist = null
var _body: Node3D
var _model: Node3D
var _rig: Dictionary = {}       ## the pooled model's parts (Shade._make_model)
var _skel: Skeleton3D
var _tree: AnimationTree
var _shot: AnimationNodeAnimation
var _oneshot: AnimationNodeOneShot      ## the final one-shots (take, unmake): terminal, they never cut each other
var _low_shot: AnimationNodeAnimation   ## the lower layer's clip (emerge at birth, recoil): the finals fade in over it
var _cloth: SpringBoneSimulator3D
var _look: Look
var _halo: Node3D
var _shards: Array[Node3D] = []
var _halo_light: OmniLight3D
var _eye_light: OmniLight3D
var _pool: Decal
var _smoke: GPUParticles3D
var _smoke_pm: ParticleProcessMaterial
var _warned := false          ## its swell has sounded for this approach
var _idle_voice_t := randf_range(2.0, 7.0)
var _whisper: AudioStreamPlayer3D
var _whisper_t := 0.0
var _skins: Array[GeometryInstance3D] = []
var _cloths: Array[GeometryInstance3D] = []
var _bones: Array[GeometryInstance3D] = []
var _reach := 0.0
var _sent_move := NAN
var _sent_near := NAN
var _sent_glow := NAN
var _move := 0.0
var _recoil_cd := 0.0
var _tremor_t := 0.0
var _wind_t := 0.0
var _vel := Vector3.ZERO
var _vel_drawn := Vector3.ZERO  ## _vel eased every rendered frame (it changes on the physics tick): the cloth and the blends read this

static var _mats: Dictionary = {}
static var _whisper_loop: AudioStreamWAV     ## per-spawn resources built once, not per spawn
static var _pool_tex: GradientTexture2D
static var _fog_mat: FogMaterial
static var _spare: Node3D                    ## the pooled model, parked hidden and still


func _ready() -> void:
	add_to_group(Groups.SHADE)
	_build_shared()
	_body = Node3D.new()
	_body.name = "Body"
	_body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # lean and the arrival's scale are set every rendered frame; the Shade itself stays interpolated
	add_child(_body)
	_take_model()
	_build_hurtbox()
	_whisper = AudioStreamPlayer3D.new()
	_whisper.bus = &"Voices" if AudioServer.get_bus_index("Voices") >= 0 else &"SFX"     # a creature voice: SFX's compressor levels it
	_whisper.name = "Whisper"
	_whisper.stream = _whisper_loop
	_whisper.unit_size = 3.0            # a murmur, not a presence: it falls off inside a few metres
	_whisper.max_distance = 25.0
	_whisper.volume_db = -14.0
	_whisper.pitch_scale = 0.6          # bigger thing, lower voice
	add_child(_whisper)
	_whisper.play()
	_set_dissolve(1.0)
	_body.scale = Vector3.ONE * 0.82
	if process_mode == PROCESS_MODE_DISABLED:
		prepare(get_parent())           # the loading screen's warm-up Shade: the pool's model is built under the cover too
	call_deferred("_arrive")            # the spawner places it and sets target after add_child


## Build the pool's model now if there is none: the loading screen's warm-up calls it, so no birth mid-play ever instances
## the model. `host` only says the tree is up: the pool lives under the SceneTree's root (it outlives every zone and scene
## change; the tree frees it at exit).
static func prepare(host: Node) -> void:
	if is_instance_valid(_spare) or not is_instance_valid(host) or not host.is_inside_tree():
		return
	_build_shared()
	_park(_make_model(), host)


static func _park(m: Node3D, _host: Node) -> void:
	var host: Node = (Engine.get_main_loop() as SceneTree).root
	m.visible = false
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var rig: Dictionary = m.get_meta(&"rig")
	(rig.smoke as GPUParticles3D).emitting = false
	(rig.motes as GPUParticles3D).emitting = false
	if m.get_parent():
		m.get_parent().remove_child(m)
	host.add_child(m)
	_spare = m


# --- shared resources (built once) ------------------------------------------------------------

static func _build_shared() -> void:
	if _whisper_loop != null:
		return
	_whisper_loop = (WHISPER as AudioStreamWAV).duplicate()
	_whisper_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.width = 64
	g.height = 64
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0.01, 0.92), Color(0.01, 0, 0.03, 0.6), Color(0, 0, 0, 0)])
	g.gradient = grad
	_pool_tex = g
	_fog_mat = FogMaterial.new()
	_fog_mat.density = 0.6
	_fog_mat.albedo = Color(0.012, 0.004, 0.03)
	_fog_mat.emission = Color(0.012, 0.004, 0.03)
	_fog_mat.edge_fade = 0.85
	for set_name: String in ["head", "limb", "cloth"]:
		var m := ShaderMaterial.new()
		m.shader = CLOTH_SH if set_name == "cloth" else BONE_SH
		m.set_shader_parameter(&"albedo_tex", load(TEX % [set_name, "albedo"]))
		m.set_shader_parameter(&"normal_tex", load(TEX % [set_name, "normal"]))
		m.set_shader_parameter(&"orm_tex", load(TEX % [set_name, "orm"]))
		if set_name != "cloth":
			m.set_shader_parameter(&"emit_tex", load(TEX % [set_name, "emit"]))
		_mats[set_name] = m
	var eye := ShaderMaterial.new()
	eye.shader = GLOW_SH
	eye.set_shader_parameter(&"col", Vector3(EYE_COL.r, EYE_COL.g, EYE_COL.b))
	eye.set_shader_parameter(&"energy", 7.0)
	eye.set_shader_parameter(&"flicker", 0.15)
	_mats["eye"] = eye
	var void_m := ShaderMaterial.new()
	void_m.shader = GLOW_SH
	_mats["void"] = void_m


## The GLB's material name -> the Shade's material (the GLB carries named placeholders; the baked sets live beside it).
static func _mat_for(nm: String) -> Material:
	if nm.contains("Cloth"):
		return _mats["cloth"]
	if nm.contains("Head"):
		return _mats["head"]
	if nm.contains("Limb"):
		return _mats["limb"]
	if nm.contains("Eye"):
		return _mats["eye"]
	if nm.contains("Void"):
		return _mats["void"]
	return null


# --- the pooled model -------------------------------------------------------------------------

## The model with everything that rides it, built once; its parts go in its "rig" meta.
static func _make_model() -> Node3D:
	var m := MODEL.instantiate() as Node3D
	m.name = "ShadeModel"
	m.rotation.y = PI                       # authored facing Blender -Y (+Z here): the Shade faces -Z
	m.position.y = -HOVER                   # the model's ground (where its smoke ends) under the core
	var rig := {"skins": [], "cloths": [], "bones": [], "shards": [], "rest": []}
	for n: Node in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0                # springs and the wind push the cloth past the rest bounds
		var lod := 2 if mi.name.ends_with("_LOD2") else (1 if mi.name.ends_with("_LOD1") else 0)
		mi.visibility_range_begin = 0.0 if lod == 0 else float(LOD_END[lod - 1])
		mi.visibility_range_end = float(LOD_END[lod]) if lod < 2 else 0.0
		mi.visibility_range_begin_margin = LOD_FADE if lod > 0 else 0.0
		mi.visibility_range_end_margin = LOD_FADE if lod < 2 else 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		var cloth := false
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var mat := _mat_for(src.resource_name if src else "")
			if mat:
				mi.set_surface_override_material(s, mat)
				cloth = cloth or mat == _mats["cloth"]
		(rig.skins as Array).append(mi)
		if mi.name.begins_with("SH_Jaw") or mi.name.begins_with("SH_Teeth"):
			mi.set_instance_shader_parameter(&"cold_rim", 1.0)     # the eye light's cold edge: the jaw reads inside the hood
		(rig.cloths if cloth else rig.bones as Array).append(mi)
	var sks := m.find_children("*", "Skeleton3D", true, false)
	var sk := sks[0] as Skeleton3D if not sks.is_empty() else null
	rig.skel = sk
	rig.player = m.find_child("AnimationPlayer", true, false)
	if sk:
		var look := Look.new()
		look.name = "Look"
		sk.add_child(look)
		look.setup(sk)
		rig.look = look
		rig.cloth = ClothSprings.attach(sk, SIZE)
		_make_halo(m, sk, rig)
		_make_eyes(sk, rig)
	var ap := rig.player as AnimationPlayer
	if ap:
		for nm: StringName in [&"idle", &"chase", &"reach"]:
			if ap.has_animation(nm):
				ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
		# cubic between the 30 fps keys: linear left a step in speed at every key (a 29 Hz shiver at 144 Hz in the readout)
		for nm: StringName in ap.get_animation_list():
			var an := ap.get_animation(nm)
			for t in an.get_track_count():
				an.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
	_make_presence(m, rig)
	m.set_meta(&"rig", rig)
	return m


static func _in_model(m: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != m:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


## The halo rides the upper chest; its shards turn about its centre and burst outward when it is unmade.
static func _make_halo(m: Node3D, sk: Skeleton3D, rig: Dictionary) -> void:
	var halo := m.find_child("SH_Halo", true, false) as Node3D
	if halo == null:
		return
	var at := BoneAttachment3D.new()
	at.name = "HaloMount"
	at.bone_name = "UpperChest"
	sk.add_child(at)
	var rest := sk.get_bone_global_rest(sk.find_bone("UpperChest"))
	var in_skel := _in_model(m, sk).affine_inverse() * _in_model(m, halo)      # where the halo sits in the skeleton's space
	halo.owner = null
	halo.get_parent().remove_child(halo)
	at.add_child(halo)
	halo.transform = rest.affine_inverse() * in_skel
	for c: Node in halo.get_children():
		if c is Node3D:
			(rig.shards as Array).append(c)
			(rig.rest as Array).append((c as Node3D).transform)
	var l := OmniLight3D.new()
	l.name = "HaloLight"
	l.light_color = VIOLET
	l.omni_range = 4.5
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.6          # the violet glows inside its own fog
	l.set_meta(&"light_class", "fill")
	halo.add_child(l)
	rig.halo = halo
	rig.halo_light = l


## A cold light and two wisps at the eyes, riding the head.
static func _make_eyes(sk: Skeleton3D, rig: Dictionary) -> void:
	var bi := sk.find_bone("Head")
	if bi < 0:
		return
	var at := BoneAttachment3D.new()
	at.name = "HeadMount"
	at.bone_name = "Head"
	sk.add_child(at)
	var inv := sk.get_bone_global_rest(bi).affine_inverse()
	var l := OmniLight3D.new()
	l.light_color = EYE_COL
	l.omni_range = 3.2
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.0
	l.position = inv * Vector3(0.0, 5.1, 1.4)       # in front of the mask, at the mouth: it lights the bone and the teeth from within the hood
	l.set_meta(&"light_class", "fill")
	at.add_child(l)
	rig.eye_light = l
	for s: float in [-1.0, 1.0]:
		var wisp := Vfx.emitter(Color(0.55, 0.85, 1.4), {"count": 8, "life": 0.9, "speed": Vector2(0.04, 0.22), "size": 0.018, "gravity": 0.35, "trail": 0.14, "radius": 0.02})
		wisp.position = inv * Vector3(s * 0.127, 5.31, 0.83)
		at.add_child(wisp)
		wisp.emitting = true


## The fog it sheds from the hem, the smoke and violet motes rising off a ring at the hem, the pool of shadow under it. In
## the Shade's body space (the model is turned and lowered: this node undoes that).
static func _make_presence(m: Node3D, rig: Dictionary) -> void:
	var p := Node3D.new()
	p.name = "Presence"
	p.position = Vector3(0.0, HOVER, 0.0)
	p.rotation.y = PI
	m.add_child(p)
	var fog := FogVolume.new()
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fog.size = Vector3(4.6, 3.2, 4.6)
	fog.position = Vector3(0, -2.3, 0.3)
	fog.material = _fog_mat
	p.add_child(fog)
	var smoke := Vfx.emitter(Color(0.02, 0.008, 0.05, 0.6), {"count": 26, "life": 2.6, "speed": Vector2(0.05, 0.35), "size": 0.85, "gravity": 0.3, "ring": 1.2, "additive": false, "turbulence": true, "plain": true})
	smoke.position = Vector3(0, -2.25, 0.25)
	smoke.process_material = (smoke.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial   # its own: the wind steers it
	p.add_child(smoke)
	var motes := Vfx.emitter(Color(1.0, 0.5, 2.4), {"count": 14, "life": 1.8, "speed": Vector2(0.05, 0.4), "size": 0.022, "gravity": 0.5, "ring": 1.1, "trail": 0.1})
	motes.position = Vector3(0, -2.0, 0.2)
	p.add_child(motes)
	var pool := Decal.new()
	pool.size = Vector3(7.0, 14.0, 7.0)
	pool.texture_albedo = _pool_tex
	pool.albedo_mix = 1.0
	pool.upper_fade = 0.15
	pool.lower_fade = 0.3
	pool.top_level = true
	pool.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # placed every rendered frame under the drawn body
	p.add_child(pool)
	rig.smoke = smoke
	rig.motes = motes
	rig.pool = pool


## Take the pooled model (or build one, if the pool is empty) and reset it for this birth.
func _take_model() -> void:
	if is_instance_valid(_spare):
		_model = _spare
		_spare = null
		_model.get_parent().remove_child(_model)
	else:
		_model = _make_model()
	_body.add_child(_model)
	_model.visible = true
	_model.process_mode = Node.PROCESS_MODE_INHERIT
	_rig = _model.get_meta(&"rig")
	_skins.assign(_rig.skins)
	_cloths.assign(_rig.cloths)
	_bones.assign(_rig.bones)
	_shards.assign(_rig.shards)
	_skel = _rig.get("skel")
	_cloth = _rig.get("cloth")
	_look = _rig.get("look")
	_halo = _rig.get("halo")
	_halo_light = _rig.get("halo_light")
	_eye_light = _rig.get("eye_light")
	_smoke = _rig.smoke
	_smoke_pm = _smoke.process_material as ParticleProcessMaterial
	_pool = _rig.pool
	var rest: Array = _rig.rest
	for i in _shards.size():
		_shards[i].transform = rest[i]
	if _halo_light:
		_halo_light.light_energy = 1.3
	if _eye_light:
		_eye_light.light_energy = 0.45
	if _look:
		_look.reset()
	_smoke.restart()
	_smoke.emitting = true
	(_rig.motes as GPUParticles3D).restart()
	(_rig.motes as GPUParticles3D).emitting = true
	var ap := _rig.get("player") as AnimationPlayer
	if ap:
		_build_tree(ap)


## Hand the model back to the pool (or free it, if the pool is full) and go.
func _finish() -> void:
	if is_instance_valid(_model) and _model.get_parent() == _body:
		if is_instance_valid(_tree):
			_tree.queue_free()              # the clips' tree is per birth
		_tree = null
		var host := get_parent()
		if is_instance_valid(_spare) or host == null:
			_model.queue_free()
		else:
			_park(_model, host)
		_model = null
	queue_free()


## Freed some other way (a hollowing's reset, a scene change) with its model still on it: the model goes with it, so the
## pool builds the next one a frame later, not at the next birth.
func _exit_tree() -> void:
	if is_instance_valid(_model) and not is_instance_valid(_spare) and is_queued_for_deletion():
		var host := get_parent()
		if is_instance_valid(host) and not host.is_queued_for_deletion():
			Shade._prepare_id.call_deferred(host.get_instance_id())


static func _prepare_id(id: int) -> void:
	var host := instance_from_id(id) as Node
	if host != null:
		prepare(host)


func _build_tree(ap: AnimationPlayer) -> void:
	var bt := AnimationNodeBlendTree.new()
	for nm: StringName in [&"idle", &"chase", &"reach"]:
		var a := AnimationNodeAnimation.new()
		a.animation = nm
		bt.add_node(nm, a)
	_shot = AnimationNodeAnimation.new()
	_shot.animation = &"emerge"
	bt.add_node(&"shot", _shot)
	_oneshot = AnimationNodeOneShot.new()
	_oneshot.fadein_curve = _ease_curve()
	_oneshot.fadeout_curve = _oneshot.fadein_curve
	# the birth and the flinch play on a layer of their own under the final one-shots: an unmake or a take that comes while
	# one plays fades in over it (one shared one-shot cut the flinch off in a frame: a pop in the 60 Hz readout)
	var flinch := AnimationNodeOneShot.new()
	flinch.fadein_time = 0.25
	flinch.fadeout_time = 0.4
	flinch.fadein_curve = _oneshot.fadein_curve
	flinch.fadeout_curve = _oneshot.fadein_curve
	_low_shot = AnimationNodeAnimation.new()
	_low_shot.animation = &"emerge"
	bt.add_node(&"recoil", _low_shot)
	bt.add_node(&"move", AnimationNodeBlend2.new())
	bt.add_node(&"near", AnimationNodeBlend2.new())
	bt.add_node(&"flinch", flinch)
	bt.add_node(&"act", _oneshot)
	bt.connect_node(&"move", 0, &"idle")
	bt.connect_node(&"move", 1, &"chase")
	bt.connect_node(&"near", 0, &"move")
	bt.connect_node(&"near", 1, &"reach")
	bt.connect_node(&"flinch", 0, &"near")
	bt.connect_node(&"flinch", 1, &"recoil")
	bt.connect_node(&"act", 0, &"flinch")
	bt.connect_node(&"act", 1, &"shot")
	bt.connect_node(&"output", 0, &"act")
	_tree = AnimationTree.new()
	_tree.name = "Clips"
	_tree.tree_root = bt
	ap.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.active = true


static func _ease_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.0), 0.0, 0.0)
	c.add_point(Vector2(1.0, 1.0), 0.0, 0.0)
	return c


## Play a one-shot clip over the blended state: fade in over `fade_in`, out over `fade_out` (0: hold to the end).
func _play(clip: StringName, fade_in: float, fade_out: float) -> void:
	if _tree == null:
		return
	_shot.animation = clip
	_oneshot.fadein_time = fade_in
	_oneshot.fadeout_time = fade_out
	_tree.set(&"parameters/act/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _build_hurtbox() -> void:
	var hb := StaticBody3D.new()
	hb.name = "Hurt"
	hb.collision_layer = Layers.HURTBOX
	hb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.2
	cap.height = 4.2
	cs.shape = cap
	cs.position = Vector3(0.0, 0.2, 0.0)
	hb.add_child(cs)
	add_child(hb)


## Is it, or the ground under it, in a light's reach?
func _in_light(at: Vector3) -> bool:
	return LightGrid.is_lit(at) or LightGrid.is_lit(at + Vector3.DOWN * HOVER)


## It is born out of the dark: when the spot it was given is lit, the nearest unlit one as far off round her, behind her first.
func _out_of_light() -> void:
	if not is_instance_valid(target) or not _in_light(global_position):
		return
	var off := global_position - target.global_position
	for turn: float in [0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.5, -2.5]:
		var at := target.global_position + off.rotated(Vector3.UP, turn)
		if not _in_light(at):
			global_position = at
			reset_physics_interpolation()
			return


## Tearing in: a tall rift, a shock dome, a roar, and the body unfolding out of the dark (the emerge clip) as it burns in.
func _arrive() -> void:
	_out_of_light()
	SpellFx.tear(global_position + Vector3.DOWN * 3.0, 7.5, 1.6)
	SpellFx.shell(global_position, 0.5, 6.0, Color(0.8, 0.3, 2.2), 0.6)
	Vfx.burst(global_position, Color(0.01, 0.0, 0.03, 0.9), {"count": 60, "life": 1.6, "speed": Vector2(2.0, 6.0), "size": 1.1, "gravity": 0.0, "damping": 3.0, "additive": false, "turbulence": true})
	EnemyAudio.say("shade", "alert", global_position, get_instance_id(), 2.0)       # reversed swell: it tears in
	if _tree:                       # the birth on the lower layer (it fades in under the dissolve, out into the hover)
		_low_shot.animation = &"emerge"
		_tree.set(&"parameters/flinch/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_body, "scale", Vector3.ONE, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_dissolve, 1.0, 0.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if is_instance_valid(target):
		target.kick(0.9)


func _set_dissolve(v: float) -> void:
	for gi in _skins:
		if is_instance_valid(gi):
			gi.set_instance_shader_parameter(&"dissolve", v)


# --- behaviour --------------------------------------------------------------------------------

## Bolts, darts and spells pass through it with no effect: only light unmakes it. It flinches, then comes on.
## (30 Nov: audit WAN-5) but the Umbral Nova, which the Kindling book says unmakes shades: the wanderer's own Gloom flung
## out in a ring tears the shape it was gathered into. It comes apart as in light, but the Gloom is still full, so it
## gathers again once note_shade_unmade's hold (2 s) runs out, unless the wanderer has reached a light by then: the Nova
## buys the run to a fire; only light ends it. Only the Nova strikes it with the Player as `from` (skill_nova.gd and
## progression/skills/nova.gd; a bolt passes itself, the staff, knives and peal reach foes only).
func take_hit(_dmg: float, from: Node = null) -> void:
	if _dying or not is_instance_valid(target):
		return
	if from is Player:
		target.note_shade_unmade()
		dissipate(true)
		return
	target.note_shade_passed()
	_recoil(1.4)


## Light (a fire, a brazier, a ward, Player.tick on a lit spot): unmade, and the next shade is held back 2 s.
func unmake_by_light() -> void:
	if is_instance_valid(target):
		target.note_shade_unmade()
	dissipate()


func _recoil(cooldown: float) -> void:
	if _recoil_cd > 0.0 or _dying:
		return
	_recoil_cd = cooldown
	if _tree and not bool(_tree.get(&"parameters/flinch/active")):     # eased in and out on its own layer
		_low_shot.animation = &"recoil"
		_tree.set(&"parameters/flinch/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _process(delta: float) -> void:
	_t += delta
	_recoil_cd = maxf(0.0, _recoil_cd - delta)
	_idle_voice_t -= delta
	if _idle_voice_t <= 0.0:
		_idle_voice_t = randf_range(5.0, 11.0)
		if not _dying:
			EnemyAudio.say("shade", "idle", global_position + Vector3.UP, get_instance_id(), -2.0)
	# lean into the drift (the chase clip leans the body; this adds the speed), the halo turns, the clips blend
	var k := 1.0 - exp(-3.0 * delta)
	var lean := clampf(_vel.length() / maxf(speed, 0.1), 0.0, 1.0) * 0.1
	_body.rotation.x = lerpf(_body.rotation.x, -lean, k)
	if _halo:
		_halo.rotate_object_local(Vector3.BACK, delta * HALO_SPIN)
	if not _dying:
		_reach = lerpf(_reach, _reach_goal(), 1.0 - exp(-2.5 * delta))
		_move = lerpf(_move, clampf(_vel.length() / maxf(speed, 0.1), 0.0, 1.0), k)
	if _tree:
		var near_amt := smoothstep(0.0, 1.0, _reach)
		if _move != _sent_move:                  # (the blends and the glow are sent when they change: a shade at rest sends none)
			_sent_move = _move
			_tree.set(&"parameters/move/blend_amount", _move)
		if near_amt != _sent_near:
			_sent_near = near_amt
			_tree.set(&"parameters/near/blend_amount", near_amt)
	var glow := 1.0 + 0.9 * _reach
	if glow != _sent_glow:
		_sent_glow = glow
		for gi in _bones:
			gi.set_instance_shader_parameter(&"glow", glow)
	if _eye_light and not _dying:
		_eye_light.light_energy = (0.4 + 0.12 * sin(_t * 9.0)) * glow
	_vel_drawn = _vel_drawn.lerp(_vel, 1.0 - exp(-10.0 * delta))
	var drift := Vector2(_vel_drawn.x, _vel_drawn.z)
	for gi in _cloths:
		gi.set_instance_shader_parameter(&"drift", drift)
	_wind_t += delta
	ClothSprings.blow(_cloth, WxState.dir, WxState.strength, WxState.turbulence, _vel_drawn, _wind_t, SIZE * 0.5)
	if _smoke_pm and fmod(_t, 0.5) < delta:              # the shed smoke drifts with the wind (twice a second)
		_smoke_pm.gravity = Vector3(WxState.dir.x * WxState.strength * 1.2, 0.3, WxState.dir.y * WxState.strength * 1.2)
	if _look:
		_look.target_pos = target.get_global_transform_interpolated().origin + Vector3.UP * 1.3 if is_instance_valid(target) and not _dying else Vector3.INF   # where she is drawn, not her tick
	# the pool of shadow follows the ground under it
	_pool.global_position = get_global_transform_interpolated().origin + Vector3.DOWN * 3.0
	if _whisper and is_instance_valid(target):
		_whisper.volume_db = linear_to_db(clampf(target.gloom / maxf(target.gloom_max, 1.0), 0.08, 1.0)) - 4.0
	_whisper_t -= delta                 # a shade out of earshot stops its loop (looked at twice a second, on this tick)
	if _whisper_t <= 0.0 and _whisper:
		_whisper_t = TickPhase.next(_whisper_t, 0.5)
		var cam := get_viewport().get_camera_3d()
		var far := cam != null and cam.global_position.distance_squared_to(global_position) > WHISPER_STOP * WHISPER_STOP
		if far and _whisper.playing:
			_whisper.stop()
		elif not far and not _whisper.playing:
			_whisper.play()


func _reach_goal() -> float:
	if not is_instance_valid(target):
		return 0.0
	var d := Vector2(global_position.x - target.global_position.x, global_position.z - target.global_position.z).length()
	return clampf(1.0 - (d - REACH) / 7.0, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if _dying:
		# coming apart it drifts on, slowing and rising (a dead stop from 6 m/s was a pop)
		_vel = _vel.lerp(Vector3.UP * 0.9, 1.0 - exp(-2.2 * delta))
		global_position += _vel * delta
		return
	if not is_instance_valid(target):
		return
	if target.input_locked:
		# (14 Dec: audit 13) a scene holds him (a talk, a cutscene): the Shade holds off, drifting to a stop where it is,
		# and cannot take a wanderer who cannot step aside (the Gloom gather pauses with it: player_vitals.gd)
		_vel = _vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * delta))
		global_position += _vel * delta
		return
	var goal := target.global_position + Vector3.UP * HOVER
	_look_for_wall(delta)
	if _wall:
		# a wall across the line to her: round it by the navigation mesh's corners (NavAssist), the
		# same fallback the walkers use; with no mesh yet it only rises over the top after 2.5 s
		if _corner != Vector3.INF:
			goal = _corner + Vector3.UP * HOVER
		elif _blocked_t >= 2.5:
			goal += Vector3.UP * 3.0
	var to := goal - global_position
	var near := Vector2(global_position.x - target.global_position.x, global_position.z - target.global_position.z).length()
	_tremble(near, delta)
	if near < REACH and absf(global_position.y - target.global_position.y - HOVER) < 2.5:
		if target.is_evading():
			return
		if not _wall:
			_take(target)
			return
	var d := to.length()
	var v := to / maxf(d, 0.001) * minf(speed, d / maxf(delta, 0.001))
	_vel = _vel.lerp(v, 1.0 - exp(-4.0 * delta))
	global_position += _vel * delta
	if Vector2(to.x, to.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-3.0 * delta))
	if _in_light(global_position):
		unmake_by_light()                        # (with its hold: without it a Shade born in a fire's reach came apart and was born again every second)
		return
	# light ahead on its line: it flinches at the edge of it (and comes on: only standing in it unmakes it)
	if _vel.length_squared() > 1.0 and LightGrid.is_lit(global_position + Vector3.DOWN * HOVER + _vel.normalized() * 3.0):
		_recoil(2.5)


## Camera tremor grows as it closes; the player feels it before they see it.
func _tremble(near: float, delta: float) -> void:
	_tremor_t -= delta
	if near > PRESENCE_R * 1.4:
		_warned = false
	elif near <= PRESENCE_R and not _warned and not _dying:
		_warned = true
		EnemyAudio.say("shade", "windup", global_position, get_instance_id(), 0.0)  # the swell that builds as it closes: nearer than it looks
	if _tremor_t > 0.0 or near > PRESENCE_R:
		return
	_tremor_t = 0.22
	target.kick(0.12 * clampf(1.0 - near / PRESENCE_R, 0.0, 1.0))


## The seize: its hands close on you (the take clip), you are Hollowed, and it comes apart a moment later.
func _take(player: Player) -> void:
	_dying = true
	_reach = 1.0
	_play(&"take", 0.22, 0.0)
	Vfx.burst(player.global_position + Vector3.UP * 1.0, Color(0.01, 0.0, 0.03, 0.95), {"count": 50, "life": 1.0, "speed": Vector2(1.0, 4.0), "size": 0.8, "gravity": 0.0, "radial": -4.0, "additive": false, "radius": 1.6})
	EnemyAudio.say("shade", "attack", global_position, get_instance_id(), 3.0)      # the reach that takes you
	player.hollow()
	create_tween().tween_callback(_unmake.bind(0.9)).set_delay(0.45)     # the seize lands, then it comes apart
	create_tween().tween_callback(_finish).set_delay(0.85)     # just before the waking at the fire frees it (Player.hollow, 0.9 s), the model goes back to the pool: freed with it, the next was built whole in one frame


func _blocked(player: Player) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position, player.global_position + Vector3.UP * 0.9)
	q.collision_mask = Layers.WORLD
	return not space.intersect_ray(q).is_empty()


## Ten times a second: is a wall across the line to her, and (if so) the next corner round it.
func _look_for_wall(delta: float) -> void:
	_look_cd -= delta
	if _look_cd > 0.0:
		return
	_look_cd = TickPhase.next(_look_cd, 0.1)
	_wall = _blocked(target)
	if _wall:
		_blocked_t += 0.1
	else:
		_blocked_t = maxf(0.0, _blocked_t - 0.2)
	_corner = Vector3.INF
	if not NavAssist.ready():
		return
	if _nav == null:
		if not _wall:
			return
		_nav = NavAssist.new()
	# it flies; the mesh is on the ground under it
	var c := _nav.next_point(global_position + Vector3.DOWN * HOVER, target.global_position, _wall, 0.1)
	if c != Vector3.INF:
		_corner = c


## Light unmakes it: it tears apart (the unmake clip), the cloth burns from the hem up, the shards burst outward.
func dissipate(scattered := false) -> void:
	if _dying:
		return
	_dying = true
	_play(&"unmake", 0.3, 0.0)
	if scattered:
		# torn apart by a Nova, not drawn in by light: the shreds fly outward on the ring's own violet, and it says so
		Vfx.ring(global_position + Vector3.UP * 1.6, 3.4, Color(1.3, 0.6, 2.6), 0.5, 0.1, Vector3.UP, 1.4)
		Vfx.burst(global_position + Vector3.UP * 1.8, Color(0.9, 0.4, 2.0), {"count": 60, "life": 0.7, "speed": Vector2(6.0, 12.0), "size": 0.07, "gravity": 0.0, "trail": 0.14})
		HitText.pop(global_position + Vector3.UP * 3.4, "scattered", Color(1.1, 0.65, 2.4), true)
	else:
		SpellFx.implosion(global_position + Vector3.DOWN * 0.9, 4.0)
	Vfx.burst(global_position + Vector3.UP * 1.8, Color(0.6, 0.25, 1.4), {"count": 40, "life": 0.9, "speed": Vector2(4.0, 9.0), "size": 0.06, "gravity": -3.0, "trail": 0.12})
	Vfx.burst(global_position + Vector3.DOWN * 1.2, Color(0.02, 0.0, 0.05, 0.8), {"count": 40, "life": 1.8, "speed": Vector2(0.5, 2.5), "size": 1.0, "gravity": 0.6, "damping": 2.0, "additive": false, "turbulence": true, "radius": 1.4})
	EnemyAudio.say("shade", "die", global_position, get_instance_id(), 0.0)         # unmade by light
	_unmake(1.1)


func _unmake(time: float) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_method(_set_dissolve, 0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	for i in _shards.size():
		var sh := _shards[i]
		var out := sh.position.normalized() * (1.6 + 0.25 * float(i % 3)) + Vector3(0.0, 0.0, 0.4 * float(i % 2))
		tw.tween_property(sh, "position", sh.position + out, time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tw.tween_property(sh, "rotation", sh.rotation + Vector3(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)), time)
	if _halo_light:
		tw.tween_property(_halo_light, "light_energy", 0.0, time * 0.8)
	if _eye_light:
		tw.tween_property(_eye_light, "light_energy", 0.0, time * 0.5)
	if _smoke:
		_smoke.emitting = false
	tw.chain().tween_callback(_finish)


## The head (and neck) turn the mask to the wanderer over whatever the clips do: a damped turn in the skeleton's space,
## limited to 55 degrees, split 40/60 between the neck and the head.
class Look extends SkeletonModifier3D:
	var target_pos := Vector3.INF
	var _neck := -1
	var _head := -1
	var _face := Vector3.BACK                  # the face's forward in the head bone's rest frame
	var _cur := Quaternion.IDENTITY

	func setup(sk: Skeleton3D) -> void:
		_neck = sk.find_bone("Neck")
		_head = sk.find_bone("Head")
		if _head >= 0:
			_face = (sk.get_bone_global_rest(_head).basis.inverse() * Vector3.BACK).normalized()   # the model faces +Z in its skeleton

	func reset() -> void:
		_cur = Quaternion.IDENTITY
		target_pos = Vector3.INF

	func _process_modification_with_delta(dt: float) -> void:
		var sk := get_skeleton()
		if sk == null or _head < 0 or _neck < 0:
			return
		var hg := sk.get_bone_global_pose(_head)
		var want := Quaternion.IDENTITY
		if target_pos != Vector3.INF:
			var fwd := (hg.basis * _face).normalized()
			var to := (sk.global_transform.affine_inverse() * target_pos - hg.origin).normalized()
			if fwd.dot(to) > -0.95:
				var q := Quaternion(fwd, to)
				want = Quaternion.IDENTITY.slerp(q, minf(1.0, deg_to_rad(55.0) / maxf(q.get_angle(), 0.001)))
		_cur = _cur.slerp(want, 1.0 - exp(-4.0 * dt))
		var qn := Quaternion.IDENTITY.slerp(_cur, 0.4)
		var qh := qn.inverse() * _cur
		var ng := sk.get_bone_global_pose(_neck)
		sk.set_bone_global_pose(_neck, Transform3D(Basis(qn) * ng.basis, ng.origin))
		hg = sk.get_bone_global_pose(_head)
		sk.set_bone_global_pose(_head, Transform3D(Basis(qh) * hg.basis, hg.origin))
