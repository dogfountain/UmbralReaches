class_name TalkFrame
extends Node
## A conversation framed as a scene. While the box is up the camera is no longer the follow camera standing where it stood: it
## is the shot / reverse-shot of two people talking.
##   A  the speaker's shot: over the wanderer's shoulder (low, a hand's width right of him), the NPC's face on the right third,
##      lifted clear of the box at the bottom of the screen;
##   B  the reverse, while the wanderer answers (the choices are up): over the NPC's shoulder to the wanderer;
##   S  the side two-shot, when the space behind either of them is a wall (a Keg's corner, a hut): the pair in profile.
## If not even that fits (the walls are all round), there is no framing at all and the follow camera stays: a cramped room never
## gets a lens inside a wall. Every shot pushes in, slowly, an eased 15 s (a closer lens, a narrower field); A and B are cut
## between deliberately (the spring is reset: a cut, not a swoop); every other change of place is a glide. Entering and leaving are
## the sequencer's spring (critically damped, from and back to the follow camera's own pose, never a snap).
## The tree is paused while the box is up, so this node runs always. Little letterbox bars (6%) ease in under the box (layer 58).
## The story calls begin() as a conversation opens, line() as each node shows, end() as it closes (core/story/story.gd).
## The faces runtime's hooks: the NPC is given `cine_look_at(player)` at begin (CineActor), so its eyes find the wanderer.

const DialogueUI := preload("res://ui/dialogue.gd")

const OMEGA := 7.0
const OMEGA_BACK := 5.0
const PUSH := 15.0                   ## seconds a shot takes to push in
const PUSH_DIST := 0.8               ## the lens ends this share of its first distance from the subject
const PUSH_FOV := 0.9                ## ... and this share of its first field of view
const BARS := 0.06
const SHOULDER := 0.42               ## metres the lens sits to one side of the line between the two
const BEHIND := 0.95                 ## metres behind the near shoulder
const LOWER := 0.30                  ## the aim sits this share of the half-frame below the face: the face is above the box
const A := 0
const B := 1
const SIDE := 2

static var _active: TalkFrame = null

var _player: Node3D
var _npc: Node3D
var _ui: DialogueUI
var _pcam: Camera3D
var _cam: Camera3D
var _stage: CineStage
var _late: PhysLate
var _q := PhysicsRayQueryParameters3D.new()
var _sp := Vector3.ZERO
var _sp_v := Vector3.ZERO
var _sl := Vector3.ZERO
var _sl_v := Vector3.ZERO
var _sf := 60.0
var _sf_v := 0.0
var _t := 0.0                        ## seconds since the frame began
var _shot_t := 0.0                   ## seconds in this shot (the push)
var _mode := A
var _want := A
var _wait := 0.0
var _ok := [true, true, true]        ## A, B, S: whether the lens has room (answers of the wall rays)
var _ray_t := 0.0
var _ending := false
var _end_t := 0.0
var _bars_k := 0.0
var _cut := false
var _off := false                    ## no room anywhere: the follow camera is left alone
var _ph := Vector3.ZERO              ## the two faces and the line between them (set by _geo; members, so a frame allocates nothing)
var _nf := Vector3.ZERO
var _d := Vector3.FORWARD
var _r := Vector3.RIGHT
var _len := 1.0
var _lp := Vector3.ZERO              ## the lens _lens() worked out: position, aim point, field of view
var _ll := Vector3.ZERO
var _lf := 60.0


## True while a conversation is framed (or the camera is still coming home from one).
static func busy() -> bool:
	return _active != null and is_instance_valid(_active)


static func begin(host: Node, player: Node3D, npc: Node3D, ui: DialogueUI) -> TalkFrame:
	if host.get_tree() == null or busy() or Cine.playing() or not Cine.enabled() or player == null or npc == null:
		return null
	var pcam := player.get_node_or_null("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	if pcam == null or player.global_position.distance_to(npc.global_position) > 7.0:
		return null
	var f := TalkFrame.new()
	f.name = "TalkFrame"
	f.process_mode = Node.PROCESS_MODE_ALWAYS
	f.process_priority = 1000
	f._player = player
	f._npc = npc
	f._ui = ui
	f._pcam = pcam
	(host.get_tree().current_scene if host.get_tree().current_scene != null else host.get_tree().root).add_child(f)
	f._start()
	_active = f
	return f


func _start() -> void:
	_cam = Camera3D.new()
	_cam.name = "TalkCam"
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.far = _pcam.far
	_cam.near = _pcam.near
	_cam.environment = _pcam.environment
	_cam.attributes = _pcam.attributes
	add_child(_cam)
	_sp = _pcam.global_position
	_sl = _sp - _pcam.global_basis.z * 8.0
	_sf = _pcam.fov
	_cam.global_transform = _pcam.global_transform
	_cam.fov = _sf
	_cam.current = true
	_late = PhysLate.new(_player)
	_q.collision_mask = Layers.WORLD
	_stage = CineStage.make(self, BARS, 58, false)
	_stage.set_bars(0.0)
	var look := CineActor._hook(_npc, &"look_at")
	if look.is_valid():
		look.call(_player, _player.global_position, 6.0)
	get_tree().call_group(Groups.CINE_LISTENERS, &"cine_cue", _npc, &"look_at", {"target": _player})


## A node of the conversation is showing. A new line is the NPC's: back to the speaker's shot (a cut, if the reverse was up).
func line(_choices: int) -> void:
	if _ending:
		return
	_want = A
	_wait = 0.0


## The conversation is over: the lens goes home (the spring toward the follow camera), the bars close, then it is gone.
func end() -> void:
	if _ending:
		return
	_ending = true
	_end_t = 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_npc):
		_finish()
		return
	_t += delta
	_shot_t += delta
	if _ending:
		_home(delta)
		return
	# the reverse: once the NPC's words are all out and the choices are up, a beat later, the wanderer's shot
	if _ui != null and _want == A and not _ui.typing() and _ui.choice_count() > 0:
		_wait += delta
		if _wait > 0.7:
			_want = B
	if _want != _mode:
		_switch()
	_rays(delta)
	if _off or not (_ok[0] or _ok[1] or _ok[2]):
		_off = true
		_follow_home(delta)
		return
	_aim(delta)
	_bars_k = move_toward(_bars_k, 1.0, delta / 0.9)
	_stage.set_bars(smoothstep(0.0, 1.0, _bars_k))


func _switch() -> void:
	var to := _want
	if not _ok[to]:
		to = SIDE if _ok[SIDE] else (A if _ok[A] else B)
	if to == _mode:
		return
	var cut := (to == A and _mode == B) or (to == B and _mode == A)         # shot / reverse-shot: a cut. Any other change glides.
	_mode = to
	_shot_t = 0.0
	_cut = cut


## The wall rays (10 a second, the physics thread's late answer): is there room for each of the three lenses.
func _rays(delta: float) -> void:
	_ray_t -= delta
	if _ray_t > 0.0:
		return
	_ray_t = 0.1
	_geo()
	for m in 3:
		var from := _nf if m == B else _ph
		_lens(m, 1.0, 1.0)
		_q.from = from
		_q.to = _lp
		var hit := _late.ray(5 + m, _q)
		_ok[m] = hit.is_empty() or from.distance_to(hit.position as Vector3) > from.distance_to(_lp) - 0.25


## The two faces and the line between them.
func _geo() -> void:
	_ph = _player.global_position + Vector3.UP * 1.55
	var nh := 1.35
	if _npc.has_meta(&"cine_h"):
		nh = float(_npc.get_meta(&"cine_h")) * 0.9
	_nf = _npc.global_position + Vector3.UP * nh
	var d := _nf - _ph
	d.y = 0.0
	_len = maxf(d.length(), 0.4)
	_d = d / _len if d.length_squared() > 0.0001 else -_player.global_basis.z
	_r = _d.cross(Vector3.UP)


## The three lenses, into _lp / _ll / _lf: `push_d` 1 = the start of the push, PUSH_DIST = fully in.
func _lens(m: int, push_d: float, push_f: float) -> void:
	var fov := Settings.fov * 0.62 * push_f
	match m:
		A:
			_lp = _ph - _d * BEHIND * push_d + _r * SHOULDER + Vector3.UP * 0.18
			_ll = _nf - _r * 0.2
		B:
			_lp = _nf + _d * BEHIND * push_d - _r * SHOULDER + Vector3.UP * 0.1
			_ll = _ph + _r * 0.2
		_:
			var mid := (_ph + _nf) * 0.5
			_lp = mid + _r * (_len * 0.9 + 1.1) * push_d + Vector3.UP * 0.2
			_ll = mid
			fov = Settings.fov * 0.7 * push_f
	_ll.y -= tan(deg_to_rad(fov) * 0.5) * _lp.distance_to(_ll) * LOWER
	_lf = fov


func _aim(delta: float) -> void:
	_geo()
	var k := smoothstep(0.0, 1.0, clampf(_shot_t / PUSH, 0.0, 1.0))
	_lens(_mode, lerpf(1.0, PUSH_DIST, k), lerpf(1.0, PUSH_FOV, k))
	if _cut:
		_cut = false
		_sp = _lp
		_sl = _ll
		_sf = _lf
		_sp_v = Vector3.ZERO
		_sl_v = Vector3.ZERO
		_sf_v = 0.0
	_step(_lp, _ll, _lf, OMEGA, delta)
	_apply()


func _follow_home(delta: float) -> void:
	_step(_pcam.global_position, _pcam.global_position - _pcam.global_basis.z * 8.0, _pcam.fov, OMEGA_BACK, delta)
	_apply()


func _home(delta: float) -> void:
	_end_t += delta
	var tp := _pcam.global_position
	var tl := tp - _pcam.global_basis.z * 8.0
	_step(tp, tl, _pcam.fov, OMEGA_BACK + 3.0 * _end_t, delta)      # the wanderer may already be walking: the lens speeds up, never snaps
	_apply()
	_bars_k = move_toward(_bars_k, 0.0, delta / 0.6)
	_stage.set_bars(smoothstep(0.0, 1.0, _bars_k))
	var near := _sp.distance_to(tp) < 0.03 and _sl.distance_to(tl) < 0.15 and absf(_sf - _pcam.fov) < 0.1 and _sp_v.length() < 0.03
	if (near and _bars_k <= 0.0) or _end_t > 3.5:
		_finish()


func _step(pos: Vector3, look: Vector3, fov: float, omega: float, dt: float) -> void:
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


func _apply() -> void:
	var dir := _sl - _sp
	if dir.length_squared() < 0.0025:
		return
	dir = dir.normalized()
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.995 else Vector3.FORWARD)
	var a := 0.012 * smoothstep(0.0, 1.5, _t)                    # the lens breathes, a hand's width over a few seconds
	var p := _sp + (b.x * (sin(_t * 0.8) + 0.5 * sin(_t * 1.5 + 1.1)) + b.y * sin(_t * 0.6 + 0.4)) * a
	_cam.global_transform = Transform3D(b, p)
	_cam.fov = _sf


func _finish() -> void:
	if _active == self:
		_active = null
	if is_instance_valid(_pcam):
		_pcam.current = true
	queue_free()


func _exit_tree() -> void:
	if _active == self:
		_active = null
	if is_instance_valid(_pcam):
		_pcam.current = true
