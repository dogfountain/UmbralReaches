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
## lens never ends up inside a wall: a sphere (0.2 m) cast from what it looks at to where it wants to be, asked 20 times a second
## (PhysLate: the physics thread's late answer), and the lens drawn in short of what it meets, eased (30 Nov: audit CAM-13, the
## old single ray with a 20 % floor could leave the lens past a near wall). Letterbox bars slide in, a veil fades, the subtitle
## plate sits in the lower bar (CineStage). Skip: hold `interact`.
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
const OMEGA_BACK := 5.0             ## the hand-back's: slower, so the follow camera is arrived at, not snapped to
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
const WALL_R := 0.2                 ## the wall cast's radius (the lens's own clearance)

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
var _curve: Curve3D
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
var _out := -1.0                     ## after a skip or the end: the veil lifting, seconds left (the scene is over, its screen is not)
var _skipping := -1.0
var _wall := 1.0
var _wall_goal := 1.0
var _wall_t := 0.0
var _dof := false
var _prev_mode := Node.PROCESS_MODE_INHERIT
var _was_paused := false
var _hud: CanvasLayer
var _tasks: Array[Dictionary] = []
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
	var story := arena.get_tree().get_first_node_in_group(&"story") as StoryDirector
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
			md.stinger(sc.duck.x, sc.duck.y, sc.length() + 0.5, 2.0)
	_was_paused = tree.paused
	if sc.paused:
		tree.paused = true
	for n: String in sc.lights:
		_make_light(n, sc.lights[n])
	var story := tree.get_first_node_in_group(&"story") as StoryDirector
	if sc.flag != "" and story != null:
		story.set_flag(sc.flag)
	if sc.hold_boss and ctx.get("boss") is Enemy:
		_hold_boss(ctx.boss as Enemy, sc.length() + sc.give_back + 0.3)
	_end_t = sc.length()
	_make_curves()
	for an: String in sc.life:
		CineActor.life(self, rig.node_of(an))
	add_to_group(&"cine")
	_active = self
	_enter_shot(0)
	_process(0.0)
	return true


func _fov_default() -> float:
	return Settings.fov


## Every anchor a shot or a light names is known (a scene asked for in a world without the Warden's arena, or with its NPC gone,
## would otherwise frame Vector3.ZERO: CineRig.where's answer for an unknown name).
func _anchors_ok(sc: CineScene) -> bool:
	for s: Dictionary in sc.shots:
		for k: String in ["pos", "pos_to", "look", "look_to", "focus", "focus_to"]:
			if s.has(k) and not _spec_ok(s[k]):
				return false
		for p: Variant in s.get("path", []):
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


## The boss stays where it rose, warded and still, for the whole scene (BossKit.intro only holds BossFrame.HOLD).
func _hold_boss(boss: Enemy, secs: float) -> void:
	if boss._ward_t < secs:
		var extra := secs - boss._ward_t
		boss._ward_t = secs
		if boss._state == Enemy.RECOVER:
			boss._state_t -= extra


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
	if _skipping >= 0.0:
		_skipping -= delta
		if _skipping <= 0.0:
			_finish(true)
		return
	_bars()
	# skip: hold interact after the first moments
	if scene.skippable and _t > SKIP_AFTER:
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
		var back := _t - _end_t
		if (_arrived(delta) and back > 0.4) or back > scene.give_back * 3.0 + 1.0:
			_finish(false)
		return
	while _si < scene.shots.size() - 1 and _t >= _s0 + _slen:
		_enter_shot(_si + 1)
	_frame(delta)


var _stage_k := 0.0
var _cut_pending := false


func _bars() -> void:
	var back := maxf(_t - _end_t, 0.0)
	_stage_k = smoothstep(0.0, 1.4, _t) * (1.0 - smoothstep(0.0, scene.give_back + 0.3, back))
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
	_curve = _curves[i] as Curve3D
	_cut_pending = bool(s.get("cut", false))
	shot_started.emit(i)


## Every spline, once, in begin (no allocation when a shot starts, no hitch at a join).
func _make_curves() -> void:
	_curves.clear()
	for s: Dictionary in scene.shots:
		if not s.has("path"):
			_curves.append(null)
			continue
		var cv := Curve3D.new()
		var v: Array[Vector3] = []
		for p: Dictionary in s.path:
			v.append(rig.eval(p))
		for n in v.size():
			var a := v[maxi(n - 1, 0)]
			var b := v[mini(n + 1, v.size() - 1)]
			var tg := (b - a) / 6.0
			cv.add_point(v[n], -tg, tg)
		_curves.append(cv)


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


func _frame(delta: float) -> void:
	var s: Dictionary = scene.shots[_si]
	var st := _t - _s0
	var e := _ease(clampf(st / _slen, 0.0, 1.0))
	var look := rig.eval(s.look)
	if s.has("look_to"):
		look = look.lerp(rig.eval(s.look_to), e)
	var pos: Vector3
	if _curve != null:
		pos = _curve.samplef(e * float(_curve.point_count - 1))
	else:
		pos = rig.eval(s.pos)
		if s.has("pos_to"):
			pos = pos.lerp(rig.eval(s.pos_to), e)
	# the lens is drawn in from a wall (a sphere cast from what it looks at, 20 times a second, eased): it stops short of what the
	# sphere meets, however near that is to the subject (no floor that could put it past the wall)
	if s.get("clear", true):
		_wall_t -= delta
		if _wall_t <= 0.0:
			_wall_t = TickPhase.next(_wall_t, WALL_HZ)
			var full := look.distance_to(pos)
			_wq.transform = Transform3D(Basis.IDENTITY, look)
			_wq.motion = pos - look
			var frac := _late.cast(1, _wq)
			var safe := full * (frac[0] if frac.size() > 0 else 1.0)
			_wall_goal = 1.0 if full < 0.1 or safe >= full - 0.01 else clampf(maxf(safe - 0.15, minf(0.3, safe * 0.5)) / full, 0.0, 1.0)
		_wall = lerpf(_wall, _wall_goal, 1.0 - exp(-(10.0 if _wall_goal < _wall else 2.5) * delta))
		pos = look + (pos - look) * _wall
	var fov := float(s.get("fov", 0.0))
	if fov <= 0.0:
		fov = Settings.fov
	if s.has("fov_to"):
		fov = lerpf(fov, float(s.fov_to), e)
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


## The lens follows the authored pose through a critically damped spring: position, look point and field of view.
func _spring(pos: Vector3, look: Vector3, fov: float, omega: float, dt: float) -> void:
	var x := omega * dt
	var ex := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var ch := _sp - pos
	var tp := (_sp_v + ch * omega) * dt
	_sp_v = (_sp_v - tp * omega) * ex
	_sp = pos + (ch + tp) * ex
	ch = _sl - look
	tp = (_sl_v + ch * omega) * dt
	_sl_v = (_sl_v - tp * omega) * ex
	_sl = look + (ch + tp) * ex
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


## The hand-back: the same spring, its target the follow camera. True once the lens has arrived (position, direction, field of view).
func _arrived(delta: float) -> bool:
	var tp := _pcam.global_position
	var tl := tp - _pcam.global_basis.z * 8.0
	_spring(tp, tl, _pcam.fov, OMEGA_BACK, delta)
	_lens(0.0, 0.0)
	if _dof:
		_attrs.dof_blur_amount = move_toward(_attrs.dof_blur_amount, 0.0, 0.48 * delta)   # (per second: it was 0.004 a frame, CAM-25)
	var still := _sp_v.length() < 0.02 and _sl_v.length() < 0.1 and absf(_sf_v) < 0.2
	# the blur only counts when this scene turned it on: a scene with no DoF shot never touched the follow camera's amount (CAM-24)
	return still and _sp.distance_to(tp) < 0.03 and _sl.distance_to(tl) < 0.15 and absf(_sf - _pcam.fov) < 0.1 and (not _dof or _attrs.dof_blur_amount < 0.0305)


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
				md.stinger(float(c.get("music", -10.0)), float(c.get("amb", -6.0)), float(c.get("hold", 3.0)), float(c.get("release", 2.5)))
		"silence":
			var sd := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
			if sd != null:
				sd.silence(float(c.get("secs", 4.0)))
		"music":                       # a music cue: {"do": "music", "kind": "bed" | "dread" | "grief", "secs": 12.0} (ScoreDirector.cue)
			var sc := get_tree().get_first_node_in_group(&"score_director") as ScoreDirector
			if sc != null:
				sc.cue(String(c.get("kind", "bed")), float(c.get("secs", 10.0)))
		"bell":
			var st := get_tree().get_first_node_in_group(&"story") as StoryDirector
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
			var sv := get_tree().get_first_node_in_group(&"story") as StoryDirector
			if sv != null:
				sv.set_flag(String(c.name))
		"emit":
			announce(null, StringName(c.get("name", "")), c.get("args", {}))


func announce(actor: Node, kind: StringName, args: Dictionary) -> void:
	actor_cue.emit(actor, kind, args)
	get_tree().call_group(Groups.CINE_LISTENERS, &"cine_cue", actor, kind, args)


func add_task(t: Dictionary) -> void:
	_tasks.append(t)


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
	if is_instance_valid(_player):
		if scene.lock_player:
			_lock(false)
		_player.reset_physics_interpolation()
	if scene.paused and tree != null:
		tree.paused = _was_paused
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	remove_from_group(&"cine")
	_stage.fade_to(0.0, 0.35)                         # a skip comes up out of black
	_out = 0.4
	finished.emit(skipped)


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
