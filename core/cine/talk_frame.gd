class_name TalkFrame
extends Node
## A conversation staged as a scene. While the box is up the camera is no longer the follow camera standing where it stood: it
## is a side-on two-shot of two people talking, and the two of them face each other.
##   S  THE DEFAULT (W22, Luke 30 Nov: "they aren't great, maybe make a side angle"): the lens off to the side of the line
##      between the two faces, turned SIDE_FAVOUR toward the wanderer's end so the speaker is seen near three-quarter and the
##      wanderer near profile (the staff stays beside him, never across the speaker's face); far enough back for both from about
##      the waist up, both heads in the upper half (eyes ~25 % down: the box covers the lower ~45 %), the speaker nearer the
##      middle. The side is the one whose lens, sight casts to BOTH faces (a sphere, so a post, a cap or a third villager in
##      between counts) and room ray are all clear; on a tie, the side the follow camera was already on.
##   A  the over-the-shoulder shot, only when neither side has room for S (a Keg's corner, a hut);
##   B  its reverse (the same fallback, from the NPC's side).
## THE LINE (30 Nov, audit CAM-2): every lens stands on ONE side of the line between the two faces, so a cut never swaps who is
## on the left: in A and in B alike the wanderer is screen-left and the NPC screen-right (or, when only the other side has room,
## the mirror of that, kept for the whole conversation). Which side is decided once, from the first wall answers.
## THE LENS (section 3 of the audit, 30 Nov): 1.15 m behind the near shoulder, 0.62 m to the side (up to 0.82 m when they stand
## close), at the mean of the two eye heights, a fixed 30 degree lens (it no longer scales with the gameplay FOV slider), the
## subject's eyes on the outer third and 30 % of the half-frame above the middle (above the box). Every change of shot is a cut;
## inside a shot the lens pushes in, slowly (an eased 15 s: 20 % closer, a 10 % narrower field), and breathes.
## ROOM (CAM-6, CAM-7): every lens is tested 10 times a second by two rays (from the near face out to 0.3 m past the lens; from
## the lens to the subject's face, so a post or another patron in between counts), against the world and the props. Nothing is
## shot until the first answers are in: the follow camera holds for the two physics ticks that takes, and the opening shot is a
## cut. A shot that loses its room (two answers running) is cut away from. No room anywhere: the follow camera stays.
## STAGING (CAM-5): under the opening cut the wanderer turns to face the NPC; the NPC is kept awake through the box's pause
## (process ALWAYS while staged) so its own damped turn, its look, its mouth and its hands run. With the conversation camera off
## (Settings `talk_camera`) or no room, the staging still happens (the wanderer turns on an ease) and the follow camera stays.
## No letterbox (W100, Luke 2 Dec: the 6 % bars left black strips under and round the box). The HUD hides while framed and
## the box's portrait is dropped (the face is in shot). HAND-BACK (CAM-8): from A the lens blends to the live follow camera (0.9 s; 0.3 s once the wanderer moves
## or looks, so it never trails him); from B or S it cuts. The follow view is turned toward the NPC as the box closes, so the
## blend is short. A scene that wants the lens (the keep's last night) takes it at once from where the lens is (release_now).
## The story calls begin() as a conversation opens, line() as each node shows, end() as it closes (core/story/story.gd and
## core/life/village/village_talk.gd). The faces runtime's hooks: the NPC is given `look_at(player)` at begin (CineActor).

const DialogueUI := preload("res://ui/dialogue.gd")
const Access := preload("res://ui/access.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")

const OMEGA := 7.0                   ## the lens's spring inside a shot (it follows a figure that sways; every change of shot is a cut)
const PUSH := 15.0                   ## seconds a shot takes to push in
const PUSH_DIST := 0.8               ## the lens ends this share of its first distance from the subject
const PUSH_FOV := 0.9                ## ... and this share of its first field of view
const FOV := 30.0                    ## the two shots' lens, vertical degrees, absolute (CAM-17)
const FOV_SIDE := 32.0               ## the side two-shot's (two people in it)
const SIDE_FAVOUR := 0.21            ## radians (12 deg) the two-shot's lens is turned from square-on toward the wanderer's end
const SIDE_EYES := 0.5               ## the two-shot's eyes this share of the half-frame above the middle (25 % down the frame)
const SIDE_TALL := 0.92              ## metres of the half-frame at the subjects: eyes to below the waist (waist-up, W22)
const SIDE_SPAN := 0.9               ## metres of shoulder room added to the gap between the faces ...
const SIDE_FILL := 0.68              ## ... and the share of the frame's width that takes
const SIDE_LEAN := 0.1               ## the aim slides this share of the gap toward the speaker (he sits nearer the middle)
const SIDE_PUSH := 0.93              ## the two-shot's push ends at this share of its distance (the field holds)
const SIGHT_R := 0.14                ## the two-shot's sight casts: a sphere this wide, lens to each face
const BODY_R := 0.42                 ## a third figure (a villager, a patron) this near a sight line blocks the two-shot ...
const CROWD_R := 12.0                ## ... looked for this far from the speaker at the start
const STAND := 1.05                  ## (W102) metres between the two at least: a body's width apart (his capsule 0.3, hers 0.18-0.24,
                                     ## his staff and hood); closer, he steps back along the line as the shot opens
const HOLD := 1.2                    ## seconds a working shot is held before a cut back to the wanted one (no flicker)
const BEHIND := 1.15                 ## metres behind the near shoulder
const SH_FAR := 0.62                 ## metres to the side of the line ...
const SH_NEAR := 0.2                 ## ... plus up to this when they stand closer than 1.8 m (a wider angle on a close pair)
const A_LIFT := 0.05                 ## shot A's lens this much over the mean eye height
const THIRD := 0.32                  ## the subject sits this share of the half-frame off the middle (the outer third)
const LOWER := 0.30                  ## the aim sits this share of the half-frame below the eyes: the eyes are above the box
const WANDERER_EYE := 1.64 * Player.BODY_SCALE  ## the head socket over his feet (character_rig.gd: 0.94 + 0.04 + 0.3 + 0.36), at his 92 % (W27)
const NPC_EYE := 1.35                ## an NPC with no `cine_eye` / `cine_h` meta
const CLEAR := 0.3                   ## metres of open air the room ray wants beyond the lens
const FACE_GAP := 0.3                ## the sight ray stops this short of the face (the head's own colliders)
const RAY_EVERY := 0.1
const WAIT_TICKS := 2                ## physics ticks after the first rays before a shot is chosen (their answers are in by then)
const WAIT_MAX := 0.35               ## seconds: a shot is chosen anyway (a world whose physics never ticks: a bare test)
const HAND_BACK := 0.9               ## seconds the lens blends to the follow camera from shot A
const HAND_FAST := 0.3               ## ... once the wanderer moves or looks
const MASK := Layers.WORLD | Layers.PROPS
const A := 0
const B := 1
const SIDE := 2

static var _active: TalkFrame = null

var _player: Node3D
var _npc: Node3D
var _ui: DialogueUI
var _pcam: Camera3D
var _cam: Camera3D
var _late: PhysLate
var _q := PhysicsRayQueryParameters3D.new()
var _visual: Node3D                  ## the wanderer's rig (Player's $Visual)
var _hud: CanvasLayer                ## hidden while framed (only if it was showing)
var _npc_mode := Node.PROCESS_MODE_INHERIT
var _woke := false
var _lens_on := true                 ## the player's choice (Settings talk_camera) and a lens with room
var _decided := false
var _lensed := false                 ## the conversation camera holds the view now
var _phys_n := 0
var _sp := Vector3.ZERO
var _sp_v := Vector3.ZERO
var _sl := Vector3.ZERO
var _sl_v := Vector3.ZERO
var _sf := FOV
var _sf_v := 0.0
var _t := 0.0                        ## seconds since the frame began
var _shot_t := 0.0                   ## seconds in this shot (the push)
var _side := 1.0                     ## which side of the line every lens stands on: +1 the wanderer's right, -1 his left
var _mode := SIDE
var _want := SIDE
var _sphere := PhysicsShapeQueryParameters3D.new()
var _others: Array[Node3D] = []      ## the other figures near the pair: villagers and patrons (found at the start) ...
var _bodies: Array[Node3D] = []      ## ... and every capsule on PROPS round the pair (the folk), found again each round
var _crowd: Array[bool] = [false, false, false, false, false, false]   ## a third figure in that lens's shot (soft: see _pick)
var _round := PhysicsShapeQueryParameters3D.new()
var _wait := 0.0                     ## seconds the choices have been up (the reverse comes a beat after)
var _first_t := 0.0                  ## seconds waited for the first wall answers
var _ok: Array[bool] = [true, true, true, true, true, true]       ## side (+, -) x shot (A, B, S): room for that lens
var _miss: Array[int] = [0, 0, 0, 0, 0, 0]                        ## blocked answers running, per lens
var _ray_t := 0.0
var _ending := false
var _cut := false
var _turn_left := 0.0                ## seconds of the eased turn left for the wanderer (no lens: he turns in view)
var _ph := Vector3.ZERO              ## the two faces and the line between them (set by _geo; members, so a frame allocates nothing)
var _nf := Vector3.ZERO
var _npc_eye := NPC_EYE
var _d := Vector3.FORWARD
var _r := Vector3.RIGHT
var _len := 1.0                      ## the flat distance between them
var _eye_y := 1.5
var _aspect := 16.0 / 9.0
var _lp := Vector3.ZERO              ## the lens _lens() worked out: position, aim point, field of view, the face it films
var _ll := Vector3.ZERO
var _lf := FOV
var _subj := Vector3.ZERO
var _from_p := Vector3.ZERO          ## the hand-back: where the lens was when the box closed
var _from_l := Vector3.ZERO
var _from_f := FOV
var _bk := 0.0
var _hurry := false
var _prev_tp := Vector3.INF
var _prev_tl := Vector3.INF
var _cut_home := false
var _shut_t := 0.0
var _backed := false                 ## the stance was checked (W102: once, on the first physics tick)


## True while a conversation is staged (or the camera is still coming home from one).
static func busy() -> bool:
	return _active != null and is_instance_valid(_active)


## True while a conversation holds the lens and is not already handing it back (a scene must wait for it; one handing back
## is released at once instead).
static func framing() -> bool:
	return busy() and not _active._ending


## The player's switch for the conversation camera (Settings.talk_camera, absent = on). Off: the follow camera stays.
static func camera_on() -> bool:
	var v: Variant = Settings.get("talk_camera")
	return v == null or bool(v)


## End any frame now and give its lens away: {pos, look, fov} where the lens was (empty when it did not hold the view). A scene
## that starts in the hand-back (the keep's last night, CAM-3) begins from here, so the join is a glide and not a cut.
static func release_now() -> Dictionary:
	if not busy():
		return {}
	var f := _active
	var out := {}
	if f._lensed and is_instance_valid(f._cam):
		out = {"pos": f._cam.global_position, "look": f._cam.global_position - f._cam.global_basis.z * 8.0, "fov": f._cam.fov}
	f._release_actors()
	f._finish()
	return out


static func begin(host: Node, player: Node3D, npc: Node3D, ui: DialogueUI) -> TalkFrame:
	if host.get_tree() == null or player == null or npc == null or Cine.scene_up():
		return null
	if busy():
		release_now()                    # the last conversation was still handing back: this one starts from the follow camera
	var pcam := player.get_node_or_null("CameraRig/Pitch/SpringArm/Camera") as Camera3D
	if pcam == null or player.global_position.distance_to(npc.global_position) > 7.0:
		return null
	var f := TalkFrame.new()
	f.name = "TalkFrame"
	f.process_mode = Node.PROCESS_MODE_ALWAYS
	f.process_priority = 1000            # after the player has placed the follow camera this frame
	f._player = player
	f._npc = npc
	f._ui = ui
	f._pcam = pcam
	f._lens_on = camera_on()
	(host.get_tree().current_scene if host.get_tree().current_scene != null else host.get_tree().root).add_child(f)
	f._start()
	_active = f
	return f


func _start() -> void:
	_visual = _player.get_node_or_null("Visual") as Node3D
	_npc_eye = NPC_EYE
	if _npc.has_meta(&"cine_eye"):
		_npc_eye = float(_npc.get_meta(&"cine_eye"))
	elif _npc.has_meta(&"cine_h"):
		_npc_eye = float(_npc.get_meta(&"cine_h")) * 0.92
	_wake(true)
	_others.clear()
	for g: String in ["villager", Groups.INTERACTABLE]:
		for n: Node in get_tree().get_nodes_in_group(g):
			var o := n as Node3D
			if o != null and o != _npc and o != _player and not _others.has(o) \
					and o.global_position.distance_to(_npc.global_position) < CROWD_R and (g == "villager" or o.has_meta(&"cine_h")):
				_others.append(o)
	var look := CineActor.hook_of(_npc, &"look_at")
	if look.is_valid():
		look.call(_player, _player.global_position, 6.0)
	get_tree().call_group(Groups.CINE_LISTENERS, &"cine_cue", _npc, &"look_at", {"target": _player})
	_geo()
	_turn_left = 0.6
	get_tree().physics_frame.connect(_on_phys)
	if not _lens_on:
		_decided = true                  # the player's choice: no lens, only the staging
		return
	_cam = Camera3D.new()
	_cam.name = "TalkCam"
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.far = _pcam.far
	_cam.near = _pcam.near
	_cam.environment = _pcam.environment
	_cam.attributes = _pcam.attributes
	add_child(_cam)
	_cam.global_transform = _pcam.global_transform
	_cam.fov = _pcam.fov
	_late = PhysLate.new(_player)
	var ex: Array[RID] = []
	if _player is CollisionObject3D:
		ex.append((_player as CollisionObject3D).get_rid())
	for c: Node in _npc.find_children("*", "CollisionObject3D", true, false):
		ex.append((c as CollisionObject3D).get_rid())
	if _npc is CollisionObject3D:
		ex.append((_npc as CollisionObject3D).get_rid())
	_q.exclude = ex
	_q.collision_mask = MASK
	var ball := SphereShape3D.new()
	ball.radius = SIGHT_R
	_sphere.shape = ball
	_sphere.exclude = ex
	_sphere.collision_mask = MASK
	var near := SphereShape3D.new()
	near.radius = 5.0
	_round.shape = near
	_round.exclude = ex
	_round.collision_mask = Layers.PROPS
	_rays(0.0)                           # the first round is asked now; a shot is chosen once its answers are in


func _on_phys() -> void:
	if not _backed:
		_backed = true
		if _step_back():
			_phys_n = 0                      # the shot is chosen on answers asked from where he stands now: here, where they answer at once
			_miss.fill(0)
			_ray_t = 0.0
			if _lens_on:
				_late.clear()
				_rays(0.0)
			return
	_phys_n += 1


## W102 (Luke, 2 Dec: the wanderer stood inside Old Fennick, his staff through him): closer than STAND, the wanderer steps back
## along the line between them (inside the physics step: the move is swept, so a wall behind him stops it). True if he moved.
func _step_back() -> bool:
	var cb := _player as CharacterBody3D
	if cb == null or not is_instance_valid(_npc):
		return false
	var away := cb.global_position - _npc.global_position
	away.y = 0.0
	var gap := away.length()
	if gap >= STAND:
		return false
	away = away / gap if gap > 0.01 else _d * -1.0
	# (her own body is let through: standing inside it, a swept move away from it was stopped at once by the overlap)
	var hers: Array[PhysicsBody3D] = []
	for c: Node in _npc.find_children("*", "PhysicsBody3D", true, false):
		hers.append(c as PhysicsBody3D)
	if _npc is PhysicsBody3D:
		hers.append(_npc as PhysicsBody3D)
	for b: PhysicsBody3D in hers:
		cb.add_collision_exception_with(b)
	var lift := cb.move_and_collide(Vector3.UP * 0.3)          # (up, across, down: a slope or a step under him does not stop it)
	var up := 0.3 if lift == null else lift.get_travel().y
	# straight back first; a wall or a bench there (Hild's forge), the first of a few headings round her that is clear: he
	# ends a body's width from her whichever way he steps
	var npos := _npc.global_position
	var motion := Vector3.ZERO
	for deg: float in [0.0, 40.0, -40.0, 80.0, -80.0, 120.0, -120.0]:
		var dir := away.rotated(Vector3.UP, deg_to_rad(deg))
		var to := Vector3(npos.x, cb.global_position.y, npos.z) + dir * STAND
		var m := to - cb.global_position
		if not cb.test_move(cb.global_transform, m):
			motion = m
			break
	if motion == Vector3.ZERO:
		motion = away * (STAND - gap)                         # boxed in: as far straight back as he can go
	cb.move_and_collide(motion)
	cb.move_and_collide(Vector3.DOWN * (up + 0.3))
	for b: PhysicsBody3D in hers:
		cb.remove_collision_exception_with(b)
	cb.reset_physics_interpolation()
	if _visual != null:
		_visual.reset_physics_interpolation()
	_geo()
	return true


## The NPC stays awake through the box's pause while staged (its own turn, look, mouth and hands: CAM-5), and lets go after.
func _wake(on: bool) -> void:
	if not is_instance_valid(_npc):
		return
	if on and not _woke and _npc.process_mode != Node.PROCESS_MODE_ALWAYS:
		_npc_mode = _npc.process_mode
		_npc.process_mode = Node.PROCESS_MODE_ALWAYS
		_woke = true
	elif not on and _woke:
		_npc.process_mode = _npc_mode
		_woke = false


## A node of the conversation is showing. The two-shot holds through it (the reverse is only the over-the-shoulder fallback's).
func line(_choices: int) -> void:
	if _ending:
		return
	_want = SIDE
	_wait = 0.0


## The conversation is over. The NPC sleeps with the world again, the HUD comes back, the follow view is turned toward the
## NPC (the wanderer faces him now), and the lens goes home: a blend from A, a cut from B or S.
func end() -> void:
	if _ending:
		return
	_ending = true
	_release_actors()
	if not _lensed:
		_finish()
		return
	var p := _player as Player
	if p != null:
		p.set_view(atan2(-_d.x, -_d.z), -0.18)
	if _mode != A:
		_cut_home = true                 # (on the next frame, once the player has put the follow camera where the view now is)
		return
	_from_p = _cam.global_position
	_from_l = _from_p - _cam.global_basis.z * 8.0
	_from_f = _cam.fov
	_bk = 0.0


func _release_actors() -> void:
	_wake(false)
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	_hud = null


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_npc):
		_release_actors()
		_finish()
		return
	_t += delta
	_shot_t += delta
	if _ending:
		if _cut_home:
			_finish()
		else:
			_home(delta)
		return
	if _ui != null and not _ui.is_open():
		_shut_t += delta
		if _shut_t > 0.2:                # the box was closed without the story's end() (another system, a scene change)
			end()
			return
	if _turn_left > 0.0 and not _lensed:
		_turn_wanderer(delta)
	if not _lens_on:
		return
	if not _decided:
		_rays(delta)
		_first_t += delta
		if _phys_n >= WAIT_TICKS or _first_t >= WAIT_MAX:
			_decide()
		return
	# the fallback's reverse (A only: the two-shot holds): once the NPC's words are out and the choices are up, a beat later
	if _ui != null and _mode == A and _want != B and not _ui.typing() and _ui.choice_count() > 0:
		_wait += delta
		if _wait > 0.7:
			_want = B
	_rays(delta)
	if not _lensed:
		return
	if _want != _mode or not _good(_i(_mode)):
		_switch()
		if not _lensed:
			return
	_aim(delta)


func _i(m: int, s := 0.0) -> int:
	return m + (0 if (_side if s == 0.0 else s) > 0.0 else 3)


## The first answers are in: the side of the line whose two-shot is clear (both faces seen, the lens in open air), else the one
## with more room for the fallbacks; on a tie the side the follow camera already stands on (the cut is the smaller jump). The
## wanted shot on it, and the cut in. No room on either side: the follow camera stays for the whole conversation.
func _decide() -> void:
	_decided = true
	var best := 0
	var cam_s := 1.0
	if is_instance_valid(_pcam) and (_pcam.global_position - (_ph + _nf) * 0.5).dot(_r) < 0.0:
		cam_s = -1.0
	var best_s := cam_s
	for s: float in [cam_s, -cam_s]:
		# a clear two-shot, then one with a third figure in it (the stills: any over-the-shoulder in a crowd is worse, it is
		# Luke's 30 Nov still), then room for the fallbacks
		var sc := 0
		var si := _i(SIDE, s)
		if _ok[si]:
			sc += 8 if not _crowd[si] else 4
		sc += (2 if _ok[_i(A, s)] else 0) + (1 if _ok[_i(B, s)] else 0)
		if sc > best:
			best = sc
			best_s = s
	if best <= 0:
		_lens_on = false
		_turn_left = 0.6
		return
	_side = best_s
	_mode = _pick(_want)
	_take()


## The shot to use for `want` on this side: itself, else the side two-shot, else A, else B; -1 when none has room.
## The two-shot whenever it has room (a third figure at its edge still reads better than one over a shoulder: the stills),
## else `want`, else A, else B.
func _pick(want: int) -> int:
	for m: int in [SIDE, want, A, B]:
		if _ok[_i(m)]:
			return m
	return -1


func _good(i: int) -> bool:
	return _ok[i] and not _crowd[i]


## Take the view: a cut to the chosen shot, the wanderer turned to the NPC under it, the HUD and the box's portrait gone.
func _take() -> void:
	_lensed = true
	_shot_t = 0.0
	_cut = true
	if _visual != null:
		_visual.rotation.y = atan2(-_d.x, -_d.z)
		_visual.reset_physics_interpolation()
	_turn_left = 0.0
	var hud := get_tree().get_first_node_in_group(&"hud") as CanvasLayer
	if hud != null and hud.visible:
		hud.visible = false
		_hud = hud
	if _ui != null and _ui.portrait_visible():
		_ui.hide_portrait()
	_aspect = _aspect_now()
	_aim(0.0)
	_cam.current = true


## No lens: the wanderer turns to the NPC on an ease (about half a second), as a man does when spoken to.
func _turn_wanderer(delta: float) -> void:
	_turn_left -= delta
	if _visual == null:
		return
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-_d.x, -_d.z), 1.0 - exp(-9.0 * delta))


## Every change of shot is a cut (CAM-25: the old S <-> A glides swooped round the Keg once a line). A shot that lost its room
## is left for the next best on the same side; none there, the other side (a crossing of the line, but only when nothing else
## has room, and it is a cut); none at all, the follow camera comes back at once.
func _switch() -> void:
	var cur_ok := _good(_i(_mode))
	if cur_ok and _shot_t < HOLD:
		return                           # (a working shot is held a beat before it gives way to the wanted one)
	var to := _pick(_want)
	if (to != SIDE and _ok[_i(SIDE, -_side)]) or (to == SIDE and _crowd[_i(SIDE)] and _good(_i(SIDE, -_side))):
		_side = -_side                   # a two-shot (or a clear one) only across the line: there (a cut, as every change is)
		to = SIDE
	if to < 0:
		_side = -_side
		to = _pick(_want)
		if to < 0:
			_side = -_side
			_drop()
			return
	if to == _mode and cur_ok:
		return
	_mode = to
	_shot_t = 0.0
	_cut = true


## No room anywhere any more (the NPC walked into a corner): the follow camera, at once, for the rest of the conversation.
func _drop() -> void:
	_lensed = false
	_lens_on = false
	if is_instance_valid(_pcam):
		_pcam.current = true
	if _hud != null and is_instance_valid(_hud):
		_hud.visible = true
	_hud = null


## The room rays (10 a second, the physics thread's late answer) for all six lenses (two sides x three shots). Two rays each:
## from the near face out to CLEAR past the lens (the lens and the air round it are open), and from the lens to the face it
## films, stopping short of it (nothing stands between). The two-shot's room ray starts between the two faces and it films
## both: a sphere cast from the lens to each face (W22: a third villager's cap at the lens, a post across a face). Before the
## first shot one blocked answer counts; after it, two running.
func _rays(delta: float) -> void:
	_ray_t -= delta
	if _ray_t > 0.0:
		return
	_ray_t = TickPhase.next(_ray_t, RAY_EVERY)
	_geo()
	for si in 2:
		var s := 1.0 if si == 0 else -1.0
		if si == 0:
			_find_bodies()
		for m in 3:
			var i := m + si * 3
			_lens(m, s, 1.0, 1.0)
			var from := _nf if m == B else (_ph if m == A else (_ph + _nf) * 0.5)
			var out := _lp - from
			_q.from = from
			_q.to = _lp + out / maxf(out.length(), 0.01) * CLEAR
			var blocked := not _late.ray(20 + i * 2, _q).is_empty()
			if not blocked:
				var dv := _subj - _lp
				var dl := dv.length()
				_q.from = _lp
				_q.to = _lp + dv * (maxf(dl - FACE_GAP, 0.0) / maxf(dl, 0.01))
				if m == SIDE:
					blocked = _sight(40 + i * 2, _nf) or _sight(41 + i * 2, _ph)
				else:
					blocked = not _late.ray(21 + i * 2, _q).is_empty()
			_miss[i] = _miss[i] + 1 if blocked else 0
			_crowd[i] = _crowded(m)
			_ok[i] = _miss[i] < (2 if _lensed else 1)


## A sphere from the lens to `face`, stopping FACE_GAP short of it: true when anything is in the way.
func _sight(key: int, face: Vector3) -> bool:
	var dv := face - _lp
	var dl := dv.length()
	_sphere.transform = Transform3D(Basis.IDENTITY, _lp)
	_sphere.motion = dv * (maxf(dl - FACE_GAP, 0.0) / maxf(dl, 0.01))
	var r := _late.cast(key, _sphere)
	return r.size() > 0 and r[0] < 1.0


## The capsules on PROPS within 5 m of the pair (the villagers' and the folk's bodies: a cap at the lens, W22), this round.
func _find_bodies() -> void:
	_bodies.clear()
	_round.transform = Transform3D(Basis.IDENTITY, (_ph + _nf) * 0.5)
	for h: Dictionary in _late.shape(60, _round, 48):
		var co: Variant = h.get("collider")             # (a tick old: the body may be freed since)
		if not is_instance_valid(co):
			continue
		var c := co as CollisionObject3D
		if c == null or c.get_child_count() == 0:
			continue
		var cs := c.get_child(0) as CollisionShape3D
		if cs != null and cs.shape is CapsuleShape3D and not _bodies.has(c):
			_bodies.append(c)


## A third figure in the shot of lens _lp (W22: a listener's round cap filling a third of the frame, the speaker half hidden):
## its chest or head within BODY_R of a sight line (the two-shot: to both faces; A: to the NPC's; B: to the wanderer's), or,
## in the two-shot, standing in the lens's view nearer than the nearer of the pair.
func _crowded(m: int) -> bool:
	var mid := (_ph + _nf) * 0.5
	var axis := (mid - _lp).normalized()
	var near := minf(_lp.distance_to(_ph), _lp.distance_to(_nf))
	var cone := tan(deg_to_rad(FOV_SIDE) * 0.5) * _aspect * 0.95
	for list: Array[Node3D] in [_others, _bodies]:
		for e: Variant in list:                       # (untyped: a villager freed mid-talk would raise on a typed loop)
			if not is_instance_valid(e):
				continue
			var o := e as Node3D
			if not o.is_inside_tree() or not o.is_visible_in_tree() or o == _npc or _npc.is_ancestor_of(o):
				continue
			for hy: float in [1.15, 1.5]:
				var p := o.global_position + Vector3.UP * hy
				if m != B and p.distance_to(Geometry3D.get_closest_point_to_segment(p, _lp, _nf)) < BODY_R:
					return true
				if m != A and p.distance_to(Geometry3D.get_closest_point_to_segment(p, _lp, _ph)) < BODY_R:
					return true
				if m == SIDE:
					var v := p - _lp
					var along := v.dot(axis)
					if along > 0.1 and along < near - 0.3 and (v - axis * along).length() < along * cone + BODY_R:
						return true
	return false


## The two faces and the line between them.
func _geo() -> void:
	_ph = _player.global_position + Vector3.UP * WANDERER_EYE
	_nf = _npc.global_position + Vector3.UP * _npc_eye
	var d := _nf - _ph
	d.y = 0.0
	var l := d.length()
	if l > 0.01:
		_d = d / l                       # (CAM-30: a unit vector whatever the distance; the old max(len, 0.4) shortened it)
	elif _visual != null:
		_d = -_visual.global_basis.z
		_d.y = 0.0
		_d = _d.normalized() if _d.length_squared() > 0.0001 else Vector3.FORWARD
	_len = maxf(l, 0.3)
	_r = _d.cross(Vector3.UP)
	_eye_y = (_ph.y + _nf.y) * 0.5


## One lens, into _lp / _ll / _lf / _subj: shot `m` on side `s` of the line; `push_d` 1 = the start of the push, PUSH_DIST = in.
func _lens(m: int, s: float, push_d: float, push_f: float) -> void:
	var side := _r * s
	var sh := SH_FAR + SH_NEAR * clampf((1.8 - _len) / 0.8, 0.0, 1.0)
	var fov := FOV * push_f
	match m:
		A:
			_subj = _nf
			_lp = _ph - _d * BEHIND * push_d + side * sh * 1.2
			_lp.y = maxf(_eye_y + A_LIFT, _ph.y + 0.22)     # (W22: over his hood, not through it, to a shorter speaker: the keep)
		B:
			_subj = _ph
			_lp = _nf + _d * BEHIND * push_d + side * sh
			_lp.y = _eye_y
		_:
			# W22: off the line, square-on turned SIDE_FAVOUR toward the wanderer's end; back far enough for the taller need of
			# the two: both from about the waist up (SIDE_TALL of half-frame) and both, with their shoulders, across SIDE_FILL
			fov = FOV_SIDE
			var hs := tan(deg_to_rad(fov) * 0.5)
			var dist_s := maxf(SIDE_TALL / hs, (_len + SIDE_SPAN) / (2.0 * hs * _aspect * SIDE_FILL))
			var mid := (_ph + _nf) * 0.5
			var out := side * cos(SIDE_FAVOUR) - _d * sin(SIDE_FAVOUR)
			_subj = mid
			_lp = mid + out * dist_s * lerpf(1.0, SIDE_PUSH, (1.0 - push_d) / (1.0 - PUSH_DIST))
			_lp.y = _eye_y - 0.05
			_ll = mid + _d * (_len * SIDE_LEAN)
			_ll.y = _eye_y - hs * Vector2(mid.x - _lp.x, mid.z - _lp.z).length() * SIDE_EYES
			_lf = fov
			return
	var half := tan(deg_to_rad(fov) * 0.5)
	var dist := Vector2(_subj.x - _lp.x, _subj.z - _lp.z).length()
	_ll = _subj
	_ll -= side * (THIRD * half * _aspect * dist)          # the subject's eyes on the outer third, the near shoulder on the other
	_ll.y -= half * dist * LOWER
	_lf = fov


func _aspect_now() -> float:
	var sz := get_viewport().get_visible_rect().size
	return sz.x / maxf(sz.y, 1.0) if sz.y > 0.0 else 16.0 / 9.0


func _aim(delta: float) -> void:
	_geo()
	if _cut:
		_aspect = _aspect_now()          # (read at each cut: a window resized mid-conversation is framed right from the next shot)
	var k := smoothstep(0.0, 1.0, clampf(_shot_t / PUSH, 0.0, 1.0))
	_lens(_mode, _side, lerpf(1.0, PUSH_DIST, k), lerpf(1.0, PUSH_FOV, k))
	if _cut:                             # a cut: the spring is put on the shot's first pose, at rest
		_cut = false
		_sp = _lp
		_sl = _ll
		_sf = _lf
		_sp_v = Vector3.ZERO
		_sl_v = Vector3.ZERO
		_sf_v = 0.0
	_step(_lp, _ll, _lf, OMEGA, delta)
	_apply()


## The hand-back from A: a blend from where the lens was to the LIVE follow camera (so it can never trail a wanderer who walks
## off, and never snaps), smootherstep-eased; quicker once the follow camera moves (he walks or looks).
func _home(delta: float) -> void:
	var tp := _pcam.global_position
	var tl := tp - _pcam.global_basis.z * 8.0
	if _prev_tp != Vector3.INF and (tp.distance_to(_prev_tp) > 0.004 or tl.distance_to(_prev_tl) > 0.03):
		_hurry = true
	_prev_tp = tp
	_prev_tl = tl
	_bk = move_toward(_bk, 1.0, delta / (HAND_FAST if _hurry else HAND_BACK))
	var e := _bk * _bk * _bk * (_bk * (_bk * 6.0 - 15.0) + 10.0)
	_sp = Cine._orbit(_player.global_position + Vector3.UP * 1.5, _from_p, tp, e)   # round his head, not a straight line past it (1 Dec)
	_sl = _from_l.lerp(tl, e)
	_sf = lerpf(_from_f, _pcam.fov, e)
	_apply(1.0 - e)
	if _bk >= 1.0:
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


## The pose onto the lens, with its breath: a hand's width over a few seconds (none with Reduce Camera Shake, CAM-14).
func _apply(breath := 1.0) -> void:
	var dir := _sl - _sp
	if dir.length_squared() < 0.0025:
		return
	dir = dir.normalized()
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.995 else Vector3.FORWARD)
	var a := 0.012 * smoothstep(0.0, 1.5, _t) * breath * Access.shake()
	var p := _sp + (b.x * (sin(_t * 0.8) + 0.5 * sin(_t * 1.5 + 1.1)) + b.y * sin(_t * 0.6 + 0.4)) * a
	_cam.global_transform = Transform3D(b, p)
	_cam.fov = _sf


func _finish() -> void:
	if _active == self:
		_active = null
	_release_actors()
	if is_instance_valid(_pcam) and is_instance_valid(_cam) and _cam.current:
		_pcam.current = true
	_lensed = false
	queue_free()


func _exit_tree() -> void:
	if _active == self:
		_active = null
	_release_actors()
	if is_instance_valid(_pcam) and is_instance_valid(_cam) and _cam.current:
		_pcam.current = true
