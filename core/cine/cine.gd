class_name Cine
extends Node
## The cutscene sequencer. It plays a CineScene (data: shots, cues, subtitles) with its own Camera3D, the way the opening shot and
## the loading screen's tour do, and gives the follow camera back without a cut.
##
##   Cine.play(host, "boss_thornwarden", {"boss": boss, "arena": arena})  -> the playing Cine, or null (nothing was shot)
##   Cine.playing()                                                       -> a scene is up
##   Cine.boss_intro(arena, boss)                                         -> BossArena's hook: true when a scene took the rise
##   cine.skip()                                                          -> end it now (holding `interact` does this)
##   signals: finished(skipped), shot_started(index), actor_cue(actor, kind, args)
##
## A SHOT is a pure function of the scene's clock: a pose from two point specs (or a spline), eased; a field of view; a roll;
## a handheld drift of sines; and a depth of field focused on a point and pulled across the shot. SMOOTHNESS (Luke: as smooth as
## butter): the authored pose is never put on the lens directly. The lens FOLLOWS it through a critically damped spring (position,
## look point and field of view each, omega 8), so a join between two shots, the start from the wanderer's camera and the hand-back
## to it have no corner in velocity; only a shot marked `cut: true` snaps (a deliberate cut), and a skip dips through black. The
## lens never ends up inside a wall: a sphere (0.2 m) cast from its subject (the nearer of what it looks at and the figure it is
## placed by) to where it wants to be, asked 20 times a second (PhysLate: the physics thread's late answer), and the lens drawn
## in short of what it meets, eased (30 Nov: audit CAM-13, the old single ray with a 20 % floor could leave the lens past a near
## wall). A shot's first answer is asked just before it begins, so a cut lands clear of the wall and not in it; the glide home casts from the
## wanderer's head, and cuts home where there is no room to pass him. Letterbox bars slide in, a veil fades, the subtitle plate sits in the lower bar (CineStage). Skip: hold `interact`.
##
## The world runs under a scene unless `paused` (a boss rises, a fire catches, the sky turns). A world-running scene pauses with
## the world (the settings menu, CAM-9); a paused one runs always. The wanderer stands deaf to input (Player.input_locked when the
## player has it, so he still breathes and lands; else his process off, held until he is on the ground: CAM-10), the HUD hides,
## the music and the beds step back for the scene's length (`duck`). Depth of field is NEAR only (Luke's binding rule: far DoF
## stays off; a focus pull on a subject never blurs the far scene: CAM-11). Nothing is built mid-scene except the lights the
## scene declared (made at energy 0 when it begins), and the depth of field's pipeline is warmed under the loading screen
## (CineWarm). Per frame: no allocation but the small values of the maths; cues are executed once each, in order.
##
## HOOKS for the faces runtime: see CineActor (cine_look_at / cine_speak / cine_play / cine_move, and the actor_cue signal).

signal finished(skipped: bool)
signal shot_started(index: int)
signal actor_cue(actor: Node, kind: StringName, args: Dictionary)

const SKIP_AFTER := 1.2
const SKIP_HOLD := 0.7
const WALL_HZ := 0.05
const DRIFT := 0.03                 ## the handheld float every shot has unless it says otherwise (metres)
const OMEGA := 8.0                  ## the lens's spring (1/s): 10 % off a moved target at 0.49 s, 2 % at 0.73 s (critically damped)
const OMEGA_BACK := 5.0             ## the hand-back's settle once its arc is done: the follow camera is arrived at, not snapped to
const OMEGA_LOOK := 5.5             ## the look point's spring: a touch behind the lens, so a pan settles like an operator's (1 Dec)
const MAX_SPEED := 16.0             ## the lens never travels faster (m/s): a long join glides instead of whipping across the world
const FLOOR := 0.5                  ## the lens stays this far over the designed ground (RealmLand)
const BLEND_IN := 1.2               ## seconds from the follow camera into the first shot, on an arc round the wanderer
const ORBIT_R := 12.0               ## an end of a blend farther than this from the wanderer is not orbited (a boss's rise cuts in)
const E_SMOOTH := 0
const E_LINEAR := 1
const E_IN := 2
const E_OUT := 3
const E_INOUT := 4

const CueBank := preload("res://core/audio/cue_bank.gd")
const StoryDirector := preload("res://core/story/story.gd")
const MixDirector := preload("res://core/audio/mix_director.gd")
const ScoreDirector := preload("res://core/audio/score_director.gd")
const AurelVoice := preload("res://core/story/aurel_voice.gd")
const Access := preload("res://ui/access.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
const Land := preload("res://core/world/realm/realm_land.gd")
const WALL_R := 0.2                 ## the wall cast's radius (the lens's own clearance)
const WALL_AHEAD := 0.12            ## seconds before a shot begins that its first pose is cast (the physics thread answers a tick or two late)
const WALL_LEAD := 0.25             ## ... and how far ahead of a moving lens the walls are asked: the spring trails the pose by this, so it is drawn in before the wall's edge
const HOME := 0.15                  ## the wanderer has his hands and the HUD back once the lens is this near the follow camera (m) ...
const HOME_HURRY := 1.6             ## ... or this near, when the player is already moving or looking; what is left fades out (TAIL)
const TAIL := 0.3
const LET_GO := 0.5                 ## seconds a great one stays warded and still after the wanderer has his hands back

static var _active: Cine = null

var scene: CineScene
var rig := CineRig.new()
var ctx := {}

var _player: Node3D
var _pcam: Camera3D
var _cam: Camera3D
var _attrs: CameraAttributesPractical
var _stage: CineStage
var _late: PhysLate
var _t := 0.0
var _end_t := 0.0
var _si := -1
var _s0 := 0.0
var _slen := 1.0
var _ease_id := 0
var _cue_i := 0
var _sub_i := 0
var _sub_until := 0.0
var _hold := 0.0
var _done := false
var _fo_sent := false
var _sp := Vector3.ZERO              ## the lens's spring: position, look point, field of view, and their velocities
var _sp_v := Vector3.ZERO
var _sl := Vector3.ZERO
var _sl_v := Vector3.ZERO
var _sf := 60.0
var _sf_v := 0.0
var _curves: Array = []              ## per shot: its Curve3D (made once in begin) or null
var _lcurves: Array = []             ## per shot: its look Curve3D or null
var _in_pos := Vector3.ZERO          ## the blend in: where the follow camera was and what it looked at (_in_t < 0: no blend)
var _in_look := Vector3.ZERO
var _in_t := -1.0
var _back_pos := Vector3.ZERO        ## the hand-back's arc: where the last pose was when the shots ended (_back_set false: not yet)
var _back_look := Vector3.ZERO
var _back_len := 1.0
var _back_fov := 60.0
var _back_set := false
var _back_cut := false               ## the walls left the glide home no room: it cut
var _out := -1.0                     ## after a skip or the end: the veil lifting, seconds left (the scene is over, its screen is not)
var _skipping := -1.0
var _wall := 1.0
var _wall_goal := 1.0
var _wall_t := 0.0
var _from_body := -1                    ## the shot's lens is drawn in toward its figure (1) or its look point (0); -1 not chosen yet
var _pp := Vector3.ZERO                 ## the pose _pose() worked out: the lens and what it looks at
var _pl := Vector3.ZERO
var _tail := -1.0                       ## the hand-back's last centimetres: seconds since he was let go (-1: not yet), and what was left then
var _tail_len := TAIL
var _tail_p := Vector3.ZERO
var _tail_l := Vector3.ZERO
var _tail_f := 0.0
var _face := ""                         ## the anchor the scene shows him looking at: his body is turned to it as the scene opens
var _ducks: Array = []                  ## the mix's requests this scene made (a skip lets them go) ...
var _quiet_until := 0                   ## ... and the end of the silence it asked of the score
var _dof := false
var _prev_mode := Node.PROCESS_MODE_INHERIT
var _was_paused := false
var _hud: CanvasLayer
var _tasks: Array[Dictionary] = []
var _voice: AudioStreamPlayer
var _lights := {}                    ## name -> OmniLight3D
var _fades: Array[Dictionary] = []   ## light easings in flight: {node, to, rate}
var _wq := PhysicsShapeQueryParameters3D.new()   ## the wall cast (one query, reused)
var _soft_lock := false              ## the wanderer is held by Player.input_locked (his process runs), not by process off
var _lock_wait := -1.0               ## seconds left to wait for him to land before his process is switched off (no soft lock)
var _viewed := false                 ## a boss intro has turned the follow view to the boss for the hand-back (CAM-12)


## True while a scene, or a conversation that holds the lens, holds the camera (not the opening shot: that is its own group,
## `opening_shot`; not a conversation's hand-back: a scene takes the lens from that at once, TalkFrame.release_now).
static func playing() -> bool:
	return scene_up() or TalkFrame.framing()


## True while a scene (a CineScene, not a conversation) is up.
static func scene_up() -> bool:
	return _active != null and is_instance_valid(_active)


## The player's switch (Settings.cinematics: the settings menu's "Cinematics", absent = on): off and no scene plays; the old
## framings stay (BossFrame for a boss's rise, Aurel's lines through the quiet-moment queue, the cards).
static func enabled() -> bool:
	var v: Variant = Settings.get("cinematics")
	return v == null or bool(v)


## Play scene `id` (CineLib) over the night. ctx: anchors the caller knows ("boss", "arena", "fire", "npc" ...: any Node3D).
static func play(host: Node, id: String, context := {}) -> Cine:
	var tree := host.get_tree()
	if tree == null or playing() or not enabled() or not CineLib.has(id):
		return null
	if tree.get_first_node_in_group(&"opening_shot") != null or tree.get_first_node_in_group(&"dialogue_open") != null:
		return null
	var sc := CineLib.scene(id, context)
	return play_scene(host, sc, context)


## Play a scene resource directly (a .tres, or a table through CineScene.from_table).
static func play_scene(host: Node, sc: CineScene, context := {}) -> Cine:
	var tree := host.get_tree()
	if sc == null or tree == null or playing() or not enabled() or (tree.paused and not sc.paused):
		return null
	var from := TalkFrame.release_now()             # a conversation still handing back: the scene starts from its lens (CAM-3)
	var c := Cine.new()
	c.name = "Cine_" + sc.id
	# a paused scene runs on its own pause; a world-running one pauses with the world, so the settings menu over it holds the
	# scene, its lines and its bell where they are instead of playing them on unseen behind the menu (30 Nov: audit CAM-9)
	c.process_mode = Node.PROCESS_MODE_ALWAYS if sc.paused else Node.PROCESS_MODE_PAUSABLE
	c.process_priority = 1000                       # after everything that moves: the lens is the last word
	var root: Node = tree.current_scene if tree.current_scene != null else tree.root
	root.add_child(c)
	if not c.begin(sc, context, from):
		# a scene that could not begin (no player, no follow camera: a test's bare world) has no stage and no lens: it must not run one more frame
		# before the deferred free, or _process reaches `_stage.set_bars` and `_pcam.global_position` on Nil
		c._done = true
		c.set_process(false)
		c.queue_free()
		return null
	return c


## The boss rising (BossArena._begin): the first time per save, a scene frames it instead of BossFrame. True when one did.
static func boss_intro(arena: Node3D, boss: Enemy) -> bool:
	var id := "boss_" + (arena as BossArena).boss_id
	if not CineLib.has(id) or not enabled():
		return false
	var story := arena.get_tree().get_first_node_in_group(Groups.STORY) as StoryDirector
	if story != null and story.flag("cine_" + id):
		return false
	return play(arena, id, {"boss": boss, "arena": arena}) != null


func begin(sc: CineScene, context: Dictionary, from := {}) -> bool:
	scene = sc
	ctx = context
	var tree := get_tree()
	_player = tree.get_first_node_in_group(Groups.PLAYER) as Node3D
	if _player == null or sc.shots.is_empty():
		return false
	_pcam = _player.get_node_or_null("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	if _pcam == null:
		return false
	rig.setup(tree, _player, ctx, sc.anchors)
	if not _anchors_ok(sc):
		return false                                  # an anchor the shots need is not in this world: no scene (never a lens at the origin)
	_cam = Camera3D.new()
	_cam.name = "CineCam"
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = _fov_default()
	_cam.far = _pcam.far
	_cam.near = _pcam.near
	_cam.environment = _pcam.environment
	_attrs = (_pcam.attributes.duplicate() as CameraAttributesPractical) if _pcam.attributes is CameraAttributesPractical else CameraAttributesPractical.new()
	for s: Dictionary in sc.shots:
		if float(s.get("dof", 0.0)) > 0.0:
			_dof = true
	_attrs.dof_blur_far_enabled = false               # never (umbral-donts: far DoF off; 30 Nov, Luke's ruling on audit CAM-11)
	_attrs.dof_blur_near_enabled = _dof
	_cam.attributes = _attrs
	add_child(_cam)
	_cam.global_transform = _pcam.global_transform
	_sp = _pcam.global_position                       # the spring starts at the follow camera, at rest: the scene glides out of it
	_sl = _sp - _pcam.global_basis.z * 8.0
	_sf = _pcam.fov
	if not from.is_empty():                           # ... or where a conversation's lens was (the keep's last night)
		_sp = from.pos
		_sl = from.look
		_sf = float(from.fov)
		_cam.global_transform = Transform3D(Basis.looking_at((_sl - _sp).normalized()), _sp)
	_cam.fov = _sf
	_cam.current = true
	_late = PhysLate.new(_player)
	var sph := SphereShape3D.new()
	sph.radius = WALL_R
	_wq.shape = sph
	_wq.collision_mask = Layers.WORLD
	if _player is CollisionObject3D:
		var ex: Array[RID] = [(_player as CollisionObject3D).get_rid()]
		_wq.exclude = ex
	_stage = CineStage.make(self, sc.bars, 70)
	_stage.set_bars(0.0)
	if sc.fade_in > 0.0:
		_stage.veil_now(1.0)                          # black at once, then up out of it (CAM-26: two fade_to calls in one frame were no fade)
		_stage.fade_to(0.0, sc.fade_in)
	if sc.hide_hud:
		_hud = tree.get_first_node_in_group(&"hud") as CanvasLayer
		if _hud != null:
			_hud.visible = false
	_prev_mode = _player.process_mode
	if sc.lock_player:
		_lock(true)
	if sc.duck != Vector2.ZERO:                       # the music and the beds step back for the scene (a cue may go further)
		var md := tree.get_first_node_in_group(&"mix_director") as MixDirector
		if md != null:
			_ducks += md.stinger(sc.duck.x, sc.duck.y, sc.length() + 0.5, 2.0)
	_was_paused = tree.paused
	if sc.paused:
		tree.paused = true
	for n: String in sc.lights:
		_make_light(n, sc.lights[n])
	var story := tree.get_first_node_in_group(Groups.STORY) as StoryDirector
	if sc.flag != "" and story != null:
		story.set_flag(sc.flag)
	_end_t = sc.length()
	_face = _facing(sc)
	_make_curves()
	# the first shot is glided into on an arc round the wanderer (never a straight line through him); a first pose far from him
	# (a boss's rise at the far side of its arena) is cut to, the way a film cuts into a scene (1 Dec, Luke: "all the panning shots are bad")
	var s0: Dictionary = sc.shots[0]
	var p0 := rig.eval((s0.path[0] if s0.has("path") else s0.pos) as Dictionary)
	var cut_in := false
	if from.is_empty() and not bool(s0.get("cut", false)):
		cut_in = p0.distance_to(_pivot()) >= ORBIT_R or _sp.distance_to(_pivot()) >= ORBIT_R   # (a follow camera not yet by him: a cut, never a flight)
		if not cut_in:
			_in_pos = _sp
			_in_look = _sl
			_in_t = 0.0
	for an: String in sc.life:
		CineActor.life(self, rig.node_of(an))
	add_to_group(&"cine")
	_active = self
	_enter_shot(0)
	_cut_pending = _cut_pending or cut_in
	if _cut_pending:
		_turn_him(1.0)                                # (under the cut)
	_process(0.0)
	return true


## Whom or what the scene has the wanderer look at: the boss that rises, else the anchor the first shot placed by him faces.
func _facing(sc: CineScene) -> String:
	if sc.hold_boss and rig.has("boss"):
		return "boss"
	for s: Dictionary in sc.shots:
		for p: Variant in [s.get("pos")] + s.get("path", []):
			if p is Dictionary and String((p as Dictionary).get("a", "")) == "player" and rig.has(String((p as Dictionary).get("f", ""))):
				return String((p as Dictionary).f)
	return ""


## His body turned to it, `k` of the way (every reveal is framed as if he faced the place, and he kept the heading he walked in with).
func _turn_him(k: float) -> void:
	var v := _player.get_node_or_null("Visual") as Node3D
	var to := rig.where(_face) - _player.global_position if _face != "" else Vector3.ZERO
	if v == null or Vector2(to.x, to.z).length() < 0.3:
		return
	v.rotation.y = lerp_angle(v.rotation.y, atan2(-to.x, -to.z), k)
	if k >= 1.0:
		v.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if _done or _t > BLEND_IN:
		set_physics_process(false)
		return
	_turn_him(1.0 - exp(-6.0 * delta))


func _fov_default() -> float:
	return Settings.fov


## Every anchor a shot or a light names is known (a scene asked for in a world without the Warden's arena, or with its NPC gone,
## would otherwise frame Vector3.ZERO: CineRig.where's answer for an unknown name).
func _anchors_ok(sc: CineScene) -> bool:
	for s: Dictionary in sc.shots:
		for k: String in ["pos", "pos_to", "look", "look_to", "focus", "focus_to"]:
			if s.has(k) and not _spec_ok(s[k]):
				return false
		for p: Variant in s.get("path", []) + s.get("look_path", []):
			if not _spec_ok(p):
				return false
	for n: String in sc.lights:
		if not _spec_ok((sc.lights[n] as Dictionary).get("at", {})):
			return false
	return true


func _spec_ok(spec: Variant) -> bool:
	if not spec is Dictionary:
		return true
	var a := String((spec as Dictionary).get("a", ""))
	var f := String((spec as Dictionary).get("f", ""))
	return (a == "" or rig.has(a)) and (f == "" or rig.has(f))


## The wanderer deaf to input for the scene (30 Nov: audit CAM-10). With Player.input_locked (the player keeps its process: he
## breathes, his cloth moves, he lands) that is all; without it his process is switched off, but not in mid-air: he is held
## live, the look deaf, until he lands (at most 1.2 s), so a jump across a boss's pull line no longer hangs for the whole intro.
func _lock(on: bool) -> void:
	if on:
		if "input_locked" in _player:
			_player.set("input_locked", true)
			_soft_lock = true
			return
		var body := _player as CharacterBody3D
		if body != null and not body.is_on_floor():
			_player.set_process_unhandled_input(false)
			_lock_wait = 1.2
			return
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		return
	_lock_wait = -1.0
	if _soft_lock:
		_player.set("input_locked", false)
		_soft_lock = false
	else:
		_player.process_mode = _prev_mode
		_player.set_process_unhandled_input(true)


func _lock_tick(delta: float) -> void:
	if _lock_wait < 0.0:
		return
	_lock_wait -= delta
	var body := _player as CharacterBody3D
	if _lock_wait <= 0.0 or body == null or body.is_on_floor():
		_lock_wait = -1.0
		_player.process_mode = Node.PROCESS_MODE_DISABLED


func _make_light(n: String, d: Dictionary) -> void:
	var l := OmniLight3D.new()
	l.name = "CineLight_" + n
	l.light_color = d.get("color", Color(1.0, 0.8, 0.58))
	l.omni_range = float(d.get("range", 14.0))
	l.omni_attenuation = 1.2
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.light_specular = 0.4
	add_child(l)
	l.global_position = rig.eval(d.at)
	l.set_meta(&"at", d.at)
	_lights[n] = l


## The boss stays where it rose, warded and still, until the wanderer has his hands back: held a frame at a time, however long the
## scene and its glide home turn out to be (a length worked out at the start let him go 1.4 s early, or left him standing for six
## seconds after a skip). Let go, he keeps both for LET_GO more.
func _hold_boss(on: bool) -> void:
	var bv: Variant = ctx.get("boss")
	if not scene.hold_boss or not is_instance_valid(bv) or not bv is Enemy:
		return
	var b := bv as Enemy
	b._ward_t = maxf(b._ward_t, LET_GO) if on else LET_GO
	if b._state == Enemy.RECOVER:
		b._state_t = minf(b._state_t, -LET_GO) if on else b.recover_time - LET_GO


## End it now: dips through black (0.3 s), then puts everything back under it. Cues marked `must` that have not run yet are run (a
## flag, a bell); the caller's `finished(true)` finishes the story.
func skip() -> void:
	if _done or _skipping >= 0.0:
		return
	while _cue_i < scene.cues.size():
		var c: Dictionary = scene.cues[_cue_i]
		_cue_i += 1
		if c.get("must", false):
			_do(c)
	_skipping = 0.3
	_stage.fade_to(1.0, 0.3)
	_stage.hush()


func _process(delta: float) -> void:
	if _out >= 0.0:                                  # over: the veil is still lifting and the bars closing; then nothing is left
		_out -= delta
		_stage.set_bars(clampf(_out / 0.35, 0.0, 1.0) * _stage_k)
		if _out <= 0.0:
			queue_free()
		return
	if _done:
		return
	_t += delta
	_lock_tick(delta)
	if _tail < 0.0:
		_hold_boss(true)
	if _skipping >= 0.0:
		_skipping -= delta
		if _skipping <= 0.0:
			if scene.hold_boss and not _viewed:
				_view_boss()                         # under the black: he comes up out of it facing the fight
			_finish(true)
		return
	_bars()
	# skip: hold interact after the first moments
	if scene.skippable and _t > SKIP_AFTER and _tail < 0.0:
		_stage.show_hint(_t < _end_t)
		if Input.is_action_pressed("interact"):
			_hold += delta
			if _hold >= SKIP_HOLD:
				skip()
				return
		else:
			_hold = maxf(0.0, _hold - delta * 2.0)
	_cues()
	_subs()
	_run_tasks(delta)
	_run_lights(delta)
	if scene.hold_boss:
		_face_boss()
	if _t >= _end_t:
		# the hand-back: the spring is driven to the follow camera's pose; the scene ends when it has arrived (never a snap)
		if scene.hold_boss and not _viewed:
			_view_boss()
		if _tail >= 0.0:
			if _tail_home(delta):
				_finish(false)
			return
		var back := _t - _end_t
		_go_home(delta)
		if (back > 0.4 and _near_home()) or back > scene.give_back * 3.0 + 1.0:
			_let_go()
		return
	while _si < scene.shots.size() - 1 and _t >= _s0 + _slen:
		_enter_shot(_si + 1)
	_frame(delta)


var _stage_k := 0.0
var _cut_pending := false


func _bars() -> void:
	var back := maxf(_t - _end_t, 0.0)
	_stage_k = smoothstep(0.0, 1.4, _t) * (1.0 - smoothstep(0.0, _back_len + 0.2 if _back_set else scene.give_back + 0.3, back))      # (shut as he is let go, not before)
	_stage.set_bars(_stage_k)
	if scene.fade_out > 0.0 and not _fo_sent and _t >= _end_t - scene.fade_out:
		_fo_sent = true
		_stage.fade_to(1.0, scene.fade_out)


## A boss rises facing the wanderer (and, for the Abbot, turns to him inside the title's time): BossFrame's old job, kept.
func _face_boss() -> void:
	var bv: Variant = ctx.get("boss")
	if not is_instance_valid(bv):                    # (a boss freed under its own scene: `as` on a freed object is a SCRIPT ERROR a frame)
		return
	var b := bv as Enemy
	if b == null or b._face == null:
		return
	var to := _player.global_position - b.global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return
	var yw := atan2(-to.x, -to.z)
	if scene.boss_turn:
		yw += PI * (1.0 - smoothstep(0.4, 1.6, _t))
	b._face.global_rotation.y = yw


func _enter_shot(i: int) -> void:
	_si = i
	_from_body = -1
	var s: Dictionary = scene.shots[i]
	_s0 = 0.0
	for j in i:
		_s0 += float(scene.shots[j].get("len", 1.0))
	_slen = maxf(float(s.get("len", 1.0)), 0.05)
	match String(s.get("ease", "smooth")):
		"linear":
			_ease_id = E_LINEAR
		"in":
			_ease_id = E_IN
		"out":
			_ease_id = E_OUT
		"inout":
			_ease_id = E_INOUT
		_:
			_ease_id = E_SMOOTH
	_cut_pending = bool(s.get("cut", false))
	shot_started.emit(i)


## Every spline, once, in begin (no allocation when a shot starts, no hitch at a join).
func _make_curves() -> void:
	_curves.clear()
	_lcurves.clear()
	for s: Dictionary in scene.shots:
		_curves.append(_spline(s.path) if s.has("path") else null)
		_lcurves.append(_spline(s.look_path) if s.has("look_path") else null)


## A Catmull-Rom spline through the specs (Bezier handles of a sixth of the neighbours' chord), sampled by arc length (_at), so a
## move's speed is its ease alone, not how unevenly its points are spaced (1 Dec: samplef ran fast on the long legs, slow on short).
func _spline(specs: Array) -> Curve3D:
	var cv := Curve3D.new()
	cv.bake_interval = 0.1
	var v: Array[Vector3] = []
	for p: Dictionary in specs:
		v.append(rig.eval(p))
	for n in v.size():
		var tg := (v[mini(n + 1, v.size() - 1)] - v[maxi(n - 1, 0)]) / 6.0
		cv.add_point(v[n], -tg, tg)
	return cv


static func _at(cv: Curve3D, e: float) -> Vector3:
	return cv.sample_baked(e * cv.get_baked_length(), true)


## Where the wanderer's head is: the pivot every blend orbits.
func _pivot() -> Vector3:
	return _player.global_position + Vector3.UP * 1.5


## From `a` to `b` on an arc round `c` (angle and distance eased together), so a lens going from behind the wanderer to before
## him swings round him instead of through his hood; ends far from him are a straight glide.
static func _orbit(c: Vector3, a: Vector3, b: Vector3, e: float) -> Vector3:
	var da := a - c
	var db := b - c
	if da.length() > ORBIT_R or db.length() > ORBIT_R or da.length() < 0.2 or db.length() < 0.2:
		return a.lerp(b, e)
	if da.normalized().dot(db.normalized()) < -0.995:      # straight through him: swing over the top
		da += Vector3.UP * 0.3
	return c + da.slerp(db, e)


## Ground clearance: the lens over the designed ground. shortcut: only within 3 m under it (a stamped hollow, the Rift's chasm,
## is below RealmLand's ground and must not be lifted out); upgrade to the site floors if a scene films one from a hole.
static func _floor(p: Vector3) -> Vector3:
	var g := Land.height_at(p.x, p.z) + FLOOR
	return Vector3(p.x, g, p.z) if p.y < g and p.y > g - 3.0 else p


func _ease(k: float) -> float:
	match _ease_id:
		E_LINEAR:
			return k
		E_IN:
			return k * k
		E_OUT:
			return 1.0 - (1.0 - k) * (1.0 - k)
		E_INOUT:
			return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)
	return k * k * (3.0 - 2.0 * k)


## Shot `i`'s authored pose at `e` (0..1) of its move, into _pp and _pl (members: nothing is made per frame).
func _pose(i: int, e: float) -> void:
	var s: Dictionary = scene.shots[i]
	var cv := _curves[i] as Curve3D
	var lcv := _lcurves[i] as Curve3D
	_pl = rig.eval(s.look) if lcv == null else _at(lcv, e)
	if s.has("look_to") and lcv == null:
		_pl = _pl.lerp(rig.eval(s.look_to), e)
	if cv != null:
		_pp = _at(cv, e)
	else:
		_pp = rig.eval(s.pos)
		if s.has("pos_to"):
			_pp = _pp.lerp(rig.eval(s.pos_to), e)


## The body of the figure shot `i` is placed by (null: it is placed by nothing known).
func _shot_body(i: int) -> Variant:
	var s: Dictionary = scene.shots[i]
	var an := String((s.path[0] if _curves[i] != null else s.pos).get("a", ""))
	return rig.where(an) + Vector3.UP * rig.height_of(an) * 0.6 if an != "" and rig.has(an) else null


## The next shot's first pose cast against the walls before it begins (each shot has a key of its own), so its first frame has its answer.
func _ask_ahead(i: int) -> void:
	if not (scene.shots[i] as Dictionary).get("clear", true):
		return
	_pose(i, 0.0)
	var body: Variant = _shot_body(i)
	_wall_share(10 + i, body if body is Vector3 and (body as Vector3).distance_squared_to(_pp) < _pl.distance_squared_to(_pp) else _pl, _pp)


## How much of the way from `from` to `pos` is open to the lens (1: all of it): it stops short of what the sphere meets, however near
## that is to the subject (no floor that could put it past the wall).
func _wall_share(key: int, from: Vector3, pos: Vector3) -> float:
	var full := from.distance_to(pos)
	_wq.transform = Transform3D(Basis.IDENTITY, from)
	_wq.motion = pos - from
	var frac := _late.cast(key, _wq)
	var safe := full * (frac[0] if frac.size() > 0 else 1.0)
	return 1.0 if full < 0.1 or safe >= full - 0.01 else clampf(maxf(safe - 0.15, minf(0.3, safe * 0.5)) / full, 0.0, 1.0)


## `pos` drawn in toward `from` out of a wall, there and at `lead` (where the lens will be WALL_LEAD from now: drawn in only once it was behind
## a wall's edge, it went home through the wall): cast 20 times a second, eased; `now` (a cut) takes the answer as it is.
func _off_walls(key: int, from: Vector3, pos: Vector3, lead: Vector3, delta: float, now := false) -> Vector3:
	_wall_t -= delta
	if now or _wall_t <= 0.0:
		_wall_t = TickPhase.next(_wall_t, WALL_HZ) if not now else WALL_HZ
		_wall_goal = minf(_wall_share(key, from, pos), _wall_share(key + 100, from, lead))
	_wall = _wall_goal if now else lerpf(_wall, _wall_goal, 1.0 - exp(-(10.0 if _wall_goal < _wall else 2.5) * delta))
	return from + (pos - from) * _wall


func _frame(delta: float) -> void:
	var s: Dictionary = scene.shots[_si]
	var st := _t - _s0
	if _si < scene.shots.size() - 1 and _slen - st < WALL_AHEAD:
		_ask_ahead(_si + 1)
	if _cut_pending and _si == 0 and _t < WALL_AHEAD and s.get("clear", true) and not _late.answered(10):
		_ask_ahead(0)                                 # the scene opens on a cut: the picture stands for the tick or two its wall takes to answer
		return
	var e := _ease(clampf(st / _slen, 0.0, 1.0))
	_pose(_si, _ease(clampf((st + WALL_LEAD) / _slen, 0.0, 1.0)))
	var lead := _pp
	_pose(_si, e)
	var look := _pl
	var pos := _pp
	if _in_t >= 0.0:                                  # the blend in: from the follow camera, round the wanderer, into the shot (before the wall cast: the arc is kept out of walls too)
		_in_t += delta
		var k := smoothstep(0.0, 1.0, minf(_in_t / BLEND_IN, 1.0))
		pos = _orbit(_pivot(), _in_pos, pos, k)
		lead = _orbit(_pivot(), _in_pos, lead, smoothstep(0.0, 1.0, minf((_in_t + WALL_LEAD) / BLEND_IN, 1.0)))
		look = _in_look.lerp(look, k)
		if _in_t >= BLEND_IN:
			_in_t = -1.0
	# the lens is drawn in from a wall (a sphere cast from its subject). The subject is the nearer of
	# what it looks at and the figure it is placed against (1 Dec, Luke: the Rift's crane looked at the sky over the summit 90 m
	# off, so the cast from there met the mountain and drew the lens through it to the far side, framing nothing)
	if s.get("clear", true):
		var from := look
		var body: Variant = _shot_body(_si)
		if body is Vector3:
			if _from_body < 0:                        # chosen once a shot: a flip mid-shot jumped the drawn-in lens (1 Dec audit 8)
				_from_body = 1 if (body as Vector3).distance_squared_to(pos) < look.distance_squared_to(pos) else 0
			if _from_body == 1:
				from = body
		pos = _off_walls(10 + _si, from, pos, lead, delta, _cut_pending)
	var fov := float(s.get("fov", 0.0))
	if fov <= 0.0:
		fov = Settings.fov
	if s.has("fov_to"):
		fov = lerpf(fov, float(s.fov_to), e)
	if s.has("third"):
		look = _third(pos, look, (s.third as Vector2).lerp(s.get("third_to", s.third), e), fov)
	if _cut_pending:                                  # a deliberate cut: the spring is where the shot starts, at rest
		_cut_pending = false
		_sp = pos
		_sl = look
		_sf = fov
		_sp_v = Vector3.ZERO
		_sl_v = Vector3.ZERO
		_sf_v = 0.0
	_spring(pos, look, fov, OMEGA, delta)
	var roll := float(s.get("roll", 0.0))
	if s.has("roll_to"):
		roll = lerpf(roll, float(s.roll_to), e)
	_lens(roll, float(s.get("shake", DRIFT)))
	if _dof:
		_focus(s, e, _sp, delta)


## Rule of thirds: the aim moved off `look` so the subject sits on a third line of the frame (`third` x: -1 the left line, 1 the
## right; y: 1 the upper line, -1 the lower), the way an operator frames a figure against the place it looks into.
func _third(pos: Vector3, look: Vector3, th: Vector2, fov: float) -> Vector3:
	var d := look - pos
	var dist := d.length()
	if dist < 0.1:
		return look
	var fwd := d / dist
	var right := fwd.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.5:
		return look
	var up := right.cross(fwd)
	var ty := tan(deg_to_rad(fov) * 0.5) / 3.0
	var vp := _cam.get_viewport().get_visible_rect().size if _cam.is_inside_tree() else Vector2(16.0, 9.0)
	return look - right * (dist * ty * (vp.x / maxf(vp.y, 1.0)) * th.x) - up * (dist * ty * th.y)


## The lens follows the authored pose through a critically damped spring: position, look point (a little slower: OMEGA_LOOK) and
## field of view. The lens never moves faster than MAX_SPEED and never sits under the ground.
func _spring(pos: Vector3, look: Vector3, fov: float, omega: float, dt: float) -> void:
	var x := omega * dt
	var ex := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var was := _sp
	var ch := _sp - pos
	var tp := (_sp_v + ch * omega) * dt
	_sp_v = ((_sp_v - tp * omega) * ex).limit_length(MAX_SPEED)
	_sp = _floor(was + (pos + (ch + tp) * ex - was).limit_length(MAX_SPEED * dt))
	var ol := minf(omega, OMEGA_LOOK)
	x = ol * dt
	var el := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	ch = _sl - look
	tp = (_sl_v + ch * ol) * dt
	_sl_v = (_sl_v - tp * ol) * el
	_sl = look + (ch + tp) * el
	var cf := _sf - fov
	var tf := (_sf_v + cf * omega) * dt
	_sf_v = (_sf_v - tf * omega) * ex
	_sf = fov + (cf + tf) * ex


## Put the spring's pose on the camera, with the roll and the handheld float (slow sines: an operator's breath, not a shake).
func _lens(roll: float, drift: float) -> void:
	var dir := _sl - _sp
	if dir.length_squared() < 0.0025:
		return
	dir = dir.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.995 else Vector3.FORWARD
	var b := Basis.looking_at(dir, up)
	var p := _sp
	if roll != 0.0:
		b = b * Basis(Vector3.BACK, deg_to_rad(roll))
	if drift > 0.0:
		var a := drift * smoothstep(0.0, 1.2, _t) * Access.shake()      # none with Reduce Camera Shake (CAM-14)
		p += (b.x * (sin(_t * 0.9) + 0.5 * sin(_t * 1.7 + 1.3)) + b.y * (sin(_t * 0.7 + 0.7) + 0.5 * sin(_t * 1.3))) * a * 0.5
		b = b * Basis(Vector3.RIGHT, sin(_t * 0.8) * a * 0.012) * Basis(Vector3.UP, sin(_t * 0.6 + 2.0) * a * 0.012)
	_cam.global_transform = Transform3D(b, p)
	_cam.fov = _sf


## Depth of field focused on a point (pulled to `focus_to`): the near side blurs before it; the far side never (far DoF stays
## off: umbral-donts). The eases are per second (they were per frame: 0.2 of the way and 0.004 a frame, so a focus pulled half
## as fast at 60 fps as at 120; the rates below are those at 120).
func _focus(s: Dictionary, e: float, cam_pos: Vector3, dt: float) -> void:
	var amt := float(s.get("dof", 0.0))
	var pull := 1.0 - exp(-26.8 * dt)
	if amt <= 0.0 or not s.has("focus"):
		_attrs.dof_blur_amount = move_toward(_attrs.dof_blur_amount, 0.0, 0.48 * dt)
		return
	var fp := rig.eval(s.focus)
	if s.has("focus_to"):
		fp = fp.lerp(rig.eval(s.focus_to), e)
	var d := maxf(cam_pos.distance_to(fp), 0.5)
	_attrs.dof_blur_near_distance = lerpf(_attrs.dof_blur_near_distance, d * 0.88, pull)      # the pull itself is smoothed: a focus never jumps
	_attrs.dof_blur_near_transition = d * 0.55
	_attrs.dof_blur_amount = move_toward(_attrs.dof_blur_amount, 0.03 + 0.1 * amt, 0.48 * dt)


## The hand-back: an eased arc round the wanderer from the last pose to the follow camera (never a straight line through him or the
## ground), drawn in out of walls toward his head, then the same spring settles on it. Where the walls leave no room to pass him (the
## lens would go through his hood) it cuts home.
func _go_home(delta: float) -> void:
	var tp := _pcam.global_position
	var tl := tp - _pcam.global_basis.z * 8.0
	var c := _pivot()
	if not _back_set:
		_back_set = true
		_back_pos = _sp
		_back_look = _sl
		_back_fov = _sf
		var ang := (_sp - c).angle_to(tp - c)
		_back_len = maxf(scene.give_back, 0.7 + ang / PI * 1.1)
		_wall = 1.0
		_wall_goal = 1.0
	var k := smoothstep(0.0, 1.0, minf((_t - _end_t) / _back_len, 1.0))
	if k < 1.0 and not _back_cut:
		var pos := _orbit(c, _back_pos, tp, k)
		var clear := _off_walls(9, c, pos, _orbit(c, _back_pos, tp, smoothstep(0.0, 1.0, minf((_t - _end_t + WALL_LEAD) / _back_len, 1.0))), delta)
		if _wall_goal < 1.0 and clear.distance_to(c) < 0.8 and pos.distance_to(c) > 1.2:
			_sp = tp
			_sl = tl
			_sf = _pcam.fov
			_sp_v = Vector3.ZERO
			_sl_v = Vector3.ZERO
			_sf_v = 0.0
			_back_cut = true
		else:
			_spring(clear.lerp(pos, smoothstep(0.7, 1.0, k)), _back_look.lerp(tl, k), lerpf(_back_fov, _pcam.fov, k), OMEGA, delta)      # (the follow camera's own boom keeps it off the walls: the cast lets go toward it)
	else:
		_spring(tp, tl, _pcam.fov, OMEGA_BACK, delta)
	_lens(0.0, 0.0)
	if _dof:
		_attrs.dof_blur_amount = move_toward(_attrs.dof_blur_amount, 0.0, 0.48 * delta)   # (per second: it was 0.004 a frame, CAM-25)


## The lens is home but for what the tail fades out: a hand's width, or a stride when the player is already on the move.
func _near_home() -> bool:
	var tp := _pcam.global_position
	var d := _sp.distance_to(tp)
	if d < HOME_HURRY and (Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.3 \
			or Input.get_vector("look_left", "look_right", "look_up", "look_down").length() > 0.3 or Input.get_last_mouse_velocity().length() > 60.0):
		return true
	return d < HOME and _sl.distance_to(tp - _pcam.global_basis.z * 8.0) < 0.6 and absf(_sf - _pcam.fov) < 1.5


## The wanderer has his hands, the HUD and the fight back now; the lens rides the live follow camera from here, its last offset fading out
## (a spring still settling held the keys dead for a second after the bars had gone, and would trail a wanderer who runs).
func _let_go() -> void:
	_tail = 0.0
	_tail_p = _sp - _pcam.global_position
	_tail_l = _sl - (_pcam.global_position - _pcam.global_basis.z * 8.0)
	_tail_f = _sf - _pcam.fov
	_tail_len = TAIL + 0.25 * minf(_tail_p.length(), 2.0)
	_release()


func _tail_home(delta: float) -> bool:
	_tail += delta
	var k := 1.0 - smoothstep(0.0, 1.0, minf(_tail / _tail_len, 1.0))
	_sp = _pcam.global_position + _tail_p * k
	_sl = _pcam.global_position - _pcam.global_basis.z * 8.0 + _tail_l * k
	_sf = _pcam.fov + _tail_f * k
	_lens(0.0, 0.0)
	if _dof:
		_attrs.dof_blur_amount = move_toward(_attrs.dof_blur_amount, 0.0, 0.48 * delta)
	return k <= 0.0


## The end of a boss's rise: the follow view is turned to the boss (a little left of him, so he stands right of the wanderer, as
## BossFrame framed him), so the hand-back glides to a view of the fight instead of to wherever the wanderer looked at the pull
## (30 Nov: audit CAM-12). With his process off the camera rig is turned here too, so the spring's target is that view now.
func _view_boss() -> void:
	_viewed = true
	var bv: Variant = ctx.get("boss")
	var p := _player as Player
	if p == null or not is_instance_valid(bv):
		return
	var boss := bv as Node3D
	var to := boss.global_position - p.global_position
	to.y = 0.0
	if to.length_squared() < 1.0:
		return
	var h := rig.height_of("boss")
	var yaw := atan2(-to.x, -to.z) + BossFrame.SIDE
	var pitch := clampf(atan2(boss.global_position.y + h * BossFrame.LOOK_HEIGHT - (p.global_position.y + 1.7), to.length() + Player.ARM_LEN * 0.8), BossFrame.PITCH, BossFrame.PITCH_MAX)
	p.set_view(yaw, pitch)
	if not _soft_lock:
		var cr := p.get_node_or_null("CameraRig") as Node3D
		var pn := p.get_node_or_null("CameraRig/Pitch") as Node3D
		if cr != null and pn != null:
			cr.global_rotation = Vector3(0.0, yaw, 0.0)
			pn.rotation.x = pitch


# --- cues, subtitles, tasks ---------------------------------------------------------------------------------------------

func _cues() -> void:
	while _cue_i < scene.cues.size() and _t >= float(scene.cues[_cue_i].t):
		var c: Dictionary = scene.cues[_cue_i]
		_cue_i += 1
		_do(c)


func _subs() -> void:
	if _sub_until > 0.0 and _t >= _sub_until:
		_sub_until = 0.0
		_stage.subtitle("")
	while _sub_i < scene.subs.size() and _t >= float(scene.subs[_sub_i].t):
		var s: Dictionary = scene.subs[_sub_i]
		_sub_i += 1
		_stage.subtitle(String(s.text), String(s.get("who", "")))
		_sub_until = float(s.t) + float(s.get("len", 4.0))


func _actor(name: String) -> Node3D:
	return rig.node_of(name)


func _do(c: Dictionary) -> void:
	match String(c.do):
		"look_at":
			var tn := rig.node_of(String(c.at))
			CineActor.look_at(self, _actor(String(c.actor)), tn, rig.where(String(c.at)), float(c.get("secs", 1.5)))
		"speak":
			CineActor.speak(self, _actor(String(c.actor)), String(c.get("text", "")), float(c.get("secs", 2.0)))
		"clip":
			CineActor.play(self, _actor(String(c.actor)), StringName(c.clip))
		"move":
			CineActor.move(self, _actor(String(c.actor)), rig.eval(c.to), float(c.get("speed", 1.4)))
		"sfx":
			Sfx.play(String(c.path), rig.eval(c.at), float(c.get("db", 0.0)), float(c.get("pitch", 1.0)))
		"cue":
			CueBank.play(self, String(c.id), float(c.get("db", 0.0)), float(c.get("pitch", 1.0)))
		"stinger":
			var md := get_tree().get_first_node_in_group(&"mix_director") as MixDirector
			if md != null:
				_ducks += md.stinger(float(c.get("music", -10.0)), float(c.get("amb", -6.0)), float(c.get("hold", 3.0)), float(c.get("release", 2.5)))
		"silence":
			var sd := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
			if sd != null:
				var was := sd.silence_until
				_ducks += sd.silence(float(c.get("secs", 4.0)))
				if sd.silence_until != was:
					_quiet_until = sd.silence_until
		"music":                       # a music cue: {"do": "music", "kind": "bed" | "dread" | "grief", "secs": 12.0} (ScoreDirector.cue)
			var sc := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
			if sc != null:
				sc.cue(String(c.get("kind", "bed")), float(c.get("secs", 10.0)))
		"bell":
			var st := get_tree().get_first_node_in_group(Groups.STORY) as StoryDirector
			if st != null:
				st.ring_bell()
		"aurel":
			var av := get_tree().get_first_node_in_group(&"aurel_voice") as AurelVoice
			if av != null:
				av.voice_line(String(c.id))
		"light":
			var l := _lights.get(String(c.name)) as OmniLight3D
			if l != null:
				_fades.append({"node": l, "to": float(c.to), "rate": absf(float(c.to) - l.light_energy) / maxf(float(c.get("secs", 1.0)), 0.05)})
		"fade":
			_stage.fade_to(float(c.get("to", 1.0)), float(c.get("secs", 1.0)), c.get("color", Color.BLACK))
		"title":
			_stage.card(String(c.text), String(c.get("sub", "")))
			var life := float(c.get("secs", 3.0))
			get_tree().create_timer(life, true, false, true).timeout.connect(func() -> void:
				if is_instance_valid(_stage):
					_stage.card(""))
		"flag":
			var sv := get_tree().get_first_node_in_group(Groups.STORY) as StoryDirector
			if sv != null:
				sv.set_flag(String(c.name))
		"emit":
			announce(null, StringName(c.get("name", "")), c.get("args", {}))


func announce(actor: Node, kind: StringName, args: Dictionary) -> void:
	actor_cue.emit(actor, kind, args)
	get_tree().call_group(Groups.CINE_LISTENERS, &"cine_cue", actor, kind, args)


func add_task(t: Dictionary) -> void:
	_tasks.append(t)


func end_tasks(kind: StringName, node: Node3D) -> void:
	for i in range(_tasks.size() - 1, -1, -1):
		if _tasks[i].kind == kind and _tasks[i].node == node:
			_tasks.remove_at(i)


## The player a speaking figure's babble goes through (made at the first line said aloud).
func voice() -> AudioStreamPlayer:
	if _voice == null:
		_voice = CineActor.NpcVoice.speaker2d(self)
	return _voice


func _run_tasks(delta: float) -> void:
	var i := _tasks.size() - 1
	while i >= 0:
		if not CineActor.step(_tasks[i], delta):
			_tasks.remove_at(i)
		i -= 1


func _run_lights(delta: float) -> void:
	var i := _fades.size() - 1
	while i >= 0:
		var f: Dictionary = _fades[i]
		var l := f.node as OmniLight3D
		l.light_energy = move_toward(l.light_energy, float(f.to), float(f.rate) * delta)
		if is_equal_approx(l.light_energy, float(f.to)):
			_fades.remove_at(i)
		i -= 1
	for n: String in _lights:
		var l2 := _lights[n] as OmniLight3D
		if l2.light_energy > 0.0:
			l2.global_position = rig.eval(l2.get_meta(&"at"))


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	if _active == self:
		_active = null
	var tree := get_tree()
	if is_instance_valid(_pcam):
		_pcam.current = true                          # (a normal end: the lens is already on the follow camera's pose; a skip is under black)
	if _tail < 0.0:
		_release()                                    # (a skip; a normal end let him go as the lens came near)
	if skipped and tree != null:                      # the music and the beds come back with him, not when the scene would have ended
		var md := tree.get_first_node_in_group(&"mix_director") as MixDirector
		if md != null:
			md.let_go(_ducks)
		var sd := tree.get_first_node_in_group(&"score_director") as ScoreDirector
		if sd != null:
			sd.cue_over(_quiet_until)
	for t: Dictionary in _tasks:                      # (a line cut short: the mouth shuts with it)
		if t.kind == &"unspeak" and is_instance_valid(t.node):
			(t.node as Node).set("speaking", false)
	_tasks.clear()
	remove_from_group(&"cine")
	_stage.fade_to(0.0, 0.35)                         # a skip comes up out of black
	_stage.hush()
	_out = 0.4
	finished.emit(skipped)


## Everything the scene held of the game, given back: the keys, the HUD, the boss, the world's clock.
func _release() -> void:
	if is_instance_valid(_player):
		if scene.lock_player:
			_lock(false)
		_player.reset_physics_interpolation()
	_hold_boss(false)
	if scene.paused and is_inside_tree():
		get_tree().paused = _was_paused
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true


func _exit_tree() -> void:
	if not _done:                                    # freed from outside (a scene change): put everything back
		_done = true
		if _active == self:
			_active = null
		if is_instance_valid(_pcam):
			_pcam.current = true
		if is_instance_valid(_player) and scene.lock_player:
			_lock(false)
		if scene.paused and get_tree() != null:
			get_tree().paused = _was_paused
		if _hud != null and is_instance_valid(_hud):
			_hud.visible = true
