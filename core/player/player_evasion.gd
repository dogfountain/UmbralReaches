class_name PlayerEvasion
extends Node
## Dodge roll, Rift Step, the cloak-glide, updrafts and the Tether pull hooks.
## Part of Player (core/player/player.gd): Player owns this node and keeps its public surface;
## the state lives on Player unless declared here.

var player: Player

const Hints := preload("res://ui/hints.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const StaffSfx := preload("res://core/vfx/staff_sfx.gd")
const Stamina := preload("res://core/player/stamina.gd")
const FoeIndex := preload("res://core/enemy/foe_index.gd")

var _glide_dir := Vector3.FORWARD
var _glide_speed := 0.0
var _roll_speed := 0.0
var _evade_set := false                ## the roll's i-frame window has been stamped
var _unseen := false                  ## Rift Step: the body is hidden for step_reveal at the far end
const MARK_REACH := 1.2               ## a foe this close to the step's line is marked


func _init(p: Player) -> void:
	player = p


func is_gliding() -> bool:
	return player._gliding


func _can_glide() -> bool:
	if player._grounded or player._hang or player._sliding or player._roll_t >= 0.0 or player._hollowing or player._gliding:
		return false
	if player._stam != null and not player._stam.can(Stamina.GLIDE):
		return false
	return player.locomotion._ray(player.global_position + Vector3.UP * 0.1, player.global_position + Vector3.DOWN * Player.GLIDE_MIN_H).is_empty()


func _start_glide() -> void:
	player._gliding = true
	player.glides += 1
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	_glide_dir = flat.normalized() if flat.length() > 0.5 else -player._visual.global_basis.z
	_glide_dir.y = 0.0
	_glide_dir = _glide_dir.normalized()
	_glide_speed = maxf(flat.length(), 5.5)
	player._jump_rising = false
	if player._arts != null:       # the fall eases into the sink (Player tick), it is not set in one frame
		player._arts.cancel()
	StaffSfx.play("swish", player.global_position + Vector3.UP * 1.2, -6.0, 0.6)
	Vfx.burst(player.global_position + Vector3.UP * 1.0, Color(0.05, 0.03, 0.09, 0.55), {"count": 12, "life": 0.6, "speed": Vector2(0.5, 1.5), "size": 0.3, "gravity": 0.4, "additive": false, "radius": 0.5})
	Hints.once(&"glide", "Gliding on the robe: steer with the stick; jump folds it, slide dives. It spends Breath. Lit fires lift you.")


func _end_glide() -> void:
	player._gliding = false


func _tick_glide(delta: float, wish: Vector3) -> Vector3:
	if player._stam != null:
		player._stam.holding = true
		player._stam.drain(Stamina.GLIDE * delta)
		if player._stam.winded:
			_end_glide()
			return _glide_dir * _glide_speed * 0.6
	var want := _glide_dir
	if wish.length_squared() > 0.04:
		want = Vector3(wish.x, 0.0, wish.z).normalized()
	var a := atan2(_glide_dir.x, _glide_dir.z)
	var b := atan2(want.x, want.z)
	var turn := clampf(angle_difference(a, b), -Player.GLIDE_TURN * delta, Player.GLIDE_TURN * delta)
	_glide_dir = Vector3(sin(a + turn), 0.0, cos(a + turn))
	var top := Player.GLIDE_SPEED + (1.5 if wish.length_squared() > 0.04 and want.dot(_glide_dir) > 0.7 else 0.0)
	_glide_speed = move_toward(_glide_speed, top, 4.0 * delta)
	return _glide_dir * _glide_speed + WxState.push * (1.0 if _glide_dir.dot(WxState.push) >= 0.0 else 0.85)       # the weather's wind: a tail wind carries, a head wind holds (core/weather)


## Rising air under a glide: any node in the "updraft" group (meta "radius" 3 m, "height" 16 m,
## "lift" 6 m/s), and every lit fire (a brazier's breath: 2.4 m round, 12 m high).

func _updraft(at: Vector3) -> float:
	var best := 0.0
	for n in player.get_tree().get_nodes_in_group("updraft"):
		var u := n as Node3D
		if u == null:
			continue
		var r := float(u.get_meta("radius", 3.0))
		var h := float(u.get_meta("height", 16.0))
		var d := Vector2(at.x - u.global_position.x, at.z - u.global_position.z).length()
		if d < r and at.y > u.global_position.y - 1.0 and at.y < u.global_position.y + h:
			best = maxf(best, float(u.get_meta("lift", 6.0)))
	for n in player.get_tree().get_nodes_in_group(Groups.BRAZIER):
		var fire := n as Node3D
		if fire == null or not bool(fire.get("lit")):
			continue
		var d := Vector2(at.x - fire.global_position.x, at.z - fire.global_position.z).length()
		if d < 2.4 and at.y > fire.global_position.y and at.y < fire.global_position.y + 12.0:
			best = maxf(best, 5.0)
	return best


func _grapple_begin() -> void:
	_end_glide()
	player.locomotion._end_slide()
	if player._arts != null:
		player._arts.cancel()
	if player._roll_t >= 0.0:
		player._roll_t = -1.0
		player.locomotion._set_capsule(player._col_h)
	player._hang = false
	player._climb_t = -1.0
	player._vault_t = -1.0
	player._visual.hang = 0.0
	player._grounded = false
	player.interaction.drop_target()


func _grapple_end() -> void:
	player._air_jumps_left = player.air_jumps                 # a haul refreshes the air jump: anchor, jump, glide
	player._jump_rising = false
	player._jump_cut_t = 0.0
	player._leapt = true
	player._grounded = false


## `melee_from`: where a melee strike comes from. (14 Dec: audit 5) the staff's parry window turns only those, and only
## from the front (StaffArts.covers, as its block): it was an evade for every blow, ground zones and arena fills
## included, from any side. A zone, a bolt or a fill leaves it out: the guard blocks it, a roll or a Step dodges it.
func is_evading(melee_from := Vector3.INF) -> bool:
	if player._evade_t > 0.0:
		return true
	return melee_from != Vector3.INF and player._arts != null and player._arts.parrying() and player._arts.covers(melee_from)


func can_shadowstep() -> bool:
	return not player._hollowing and player._step_t <= 0.0 and player.riding == null      # (from the saddle it paid, marked a line never travelled and snapped back to the seat)


## Rift Step: tear out here, tear in up to `step_range` metres along the move direction (camera
## forward with no input), over the ground as it rises and falls and through any foe on the way. A wall or a slope too steep to
## walk stops it; the far end settles onto whatever ground is within 3 m below, and a gap is crossed in the air. Vertical speed
## is cancelled, so a mid-air step is also a brief hang.

func shadowstep() -> bool:
	if not can_shadowstep():
		return false
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Basis(Vector3.UP, player._yaw) * Vector3(v.x, 0.0, v.y)
	if dir.length_squared() < 0.04:
		dir = Basis(Vector3.UP, player._yaw) * Vector3.FORWARD
	dir = dir.normalized()
	player.locomotion._end_slide()
	player._evade_roll = false
	var from := player.global_position
	var to := _rift_target(dir)
	if Vector2(to.x - from.x, to.z - from.z).length() < 0.8:
		if player._book != null:                  # nose to a wall: refuse (and say so) rather than burn the cooldown
			player._book._refuse(player._book.slots.find_custom(func(s: Skill) -> bool: return s != null and s.id == &"step"), "no room")
		return false
	if player._crawl:                             # (out from under something low: he stands at the far end)
		player._crawl = false
		player._roll_t = -1.0
		player.locomotion._set_capsule(player._col_h)
	StepFx.depart(from, dir)
	player.global_position = to
	player.reset_physics_interpolation()
	player._tp_offset += from - to                   # camera swoops across the gap instead of hard-cutting
	StepFx.line(from, to, MARK_REACH)
	StepFx.arrive(to, dir)
	var keep := maxf(Vector2(player.velocity.x, player.velocity.z).length(), player.sprint_speed * 0.9)   # keep the run going
	player.velocity = Vector3(dir.x, 0.0, dir.z) * keep
	player._step_t = player.step_reveal
	# (30 Nov, WAN-3) a step taken while the last one's window is still open does not open it afresh: chained steps
	# were untouchable for as long as the cooldown cuts allowed (SkillStep.min_recovery keeps the steps apart as well)
	if player._evade_t <= 0.0:
		player._evade_t = player.step_evade
	player._visual.visible = false
	_unseen = true
	player.targeting.swing_to(atan2(-dir.x, -dir.z))
	_mark_path(from, to)
	_capstones()
	player._last_pos = to                            # our own move (the camera swoops via _tp_offset), not a teleport
	Sfx.play(Player.SFX_STEP, from, -6.0)
	Sfx.play(Player.SFX_STEP, to, -2.0)
	player._fov_burst_want = maxf(player._fov_burst_want, 12.0)
	player.camera_ctl.kick(0.25)
	return true


## The Path capstones that ride the Step (30 Nov; the systems fixer puts the keys in paths_db.gd's fx):
##   "door_kept" (What the Door Kept): the first spell within DOOR_WINDOW of a step costs no Gloom and recovers in half the
##                time (SkillBook.try_cast spends it);
##   "step_stride" (The Forty-First Stone): seconds after a step that he runs STRIDE_MULT faster and the run costs no Breath.
const DOOR_WINDOW := 1.5


func _capstones() -> void:
	var live: Dictionary = Skill.SpellGrowth.live
	if bool(live.get("door_kept", false)):
		player.set_meta(&"door_kept_until", player.now() + DOOR_WINDOW)
	var stride := float(live.get("step_stride", 0.0))
	if stride > 0.0:
		player.stride_until = player.now() + stride


const STEP_PIECE := 0.5               ## m: the step's line is felt out in pieces this long
const STEP_LIFT := 0.5                ## m: each piece is swept this far over the ground under it: risers and small lips are crossed


## Where the step comes out. The line follows the ground in short pieces (swept level in one, it ran into any slope: 2.6 m up a 10
## degree hill, nothing at all up a 30), each a sweep forward and then down or up onto the ground there. Foes are no wall to it, but he
## never comes out inside one, nor where rocks close in (the body must have room to stand: _headroom): then it is a piece shorter.
func _rift_target(dir: Vector3) -> Vector3:
	var from := player.global_position
	var space := Phys.space(player)
	var q := player.locomotion._standing()
	if space == null or q == null:
		return from + dir * player.step_range
	var pass_by: Array[RID] = [player.get_rid()]
	for node in FoeIndex.around(player.get_tree(), from, player.step_range + 4.0):
		if node is CollisionObject3D:
			pass_by.append((node as CollisionObject3D).get_rid())
	q.exclude = pass_by
	var steep := cos(player.floor_max_angle)
	var spots: Array[Vector3] = []
	var at := from
	var left := player.step_range
	while left > 0.01:
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (player._col_h * 0.5 + 0.04 + STEP_LIFT))
		q.motion = dir * minf(left, STEP_PIECE)
		var frac := space.cast_motion(q)
		var go := q.motion.length() * (frac[0] if frac.size() > 0 else 1.0)
		if frac.size() > 0 and frac[0] < 1.0:
			go -= 0.05                            # (that capsule is a little thinner than his own)
		if go < 0.05:
			break                                 # a wall
		at += dir * go
		left -= go
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * (STEP_LIFT + 0.4), at + Vector3.DOWN * STEP_PIECE, player.collision_mask, pass_by))
		if not hit.is_empty():
			if (hit.normal as Vector3).y < steep and (hit.position as Vector3).y > at.y:
				break                             # a rise too steep to walk
			at = (hit.position as Vector3) + Vector3.UP * 0.02
		spots.append(at)
	q.motion = Vector3.ZERO
	for i in range(spots.size() - 1, -1, -1):
		var dest := spots[i]
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(dest + Vector3.UP * 0.4, dest + Vector3.DOWN * 3.0, player.collision_mask, pass_by))
		if not down.is_empty():
			dest = (down.position as Vector3) + Vector3.UP * 0.02
		if player.locomotion._headroom(dest):
			return dest
	return from


func _mark_path(from: Vector3, to: Vector3) -> void:
	var a := from + Vector3.UP
	var b := to + Vector3.UP
	for node in player.get_tree().get_nodes_in_group(Groups.ENEMY):
		var e := node as Enemy
		if e == null or not e.is_alive():
			continue
		var c := e.global_position + Vector3.UP * 0.9
		if c.distance_to(Geometry3D.get_closest_point_to_segment(c, a, b)) < MARK_REACH:
			e.add_mark(1)
			NovaFx.mark_pop(c)


## The body stays unseen for `step_reveal` at the far end, then re-forms out of the tear.

func _tick_step(delta: float) -> void:
	player._step_t -= delta
	player.camera_ctl._settle_tick(delta)
	if player._step_t <= 0.0:
		player._step_t = 0.0
		_tick_unseen()
	player._tick_always(delta)


## The body re-forms at the far end once step_reveal has passed. (30 Nov, WAN-3: it waited for the whole evade window,
## which a chain of steps kept open, so he could stay unseen indefinitely. A blow in what is left of the window after he
## re-forms still passes through him.)
func _tick_unseen() -> void:
	if _unseen and player._step_t <= 0.0:
		_unseen = false
		player._visual.visible = true
		_step_burst()


func _step_burst() -> void:
	StepFx.reveal(player.global_position)


func is_rolling() -> bool:
	return player._roll_t >= 0.0


# --- dodge roll ----------------------------------------------------------------------------------------

## A tucked roll along the stick (or a backstep with no stick): brief i-frames, keeps the run, no
## cooldown beyond its own length. Distinct from the Rift Step: no riposte, no marks, stays visible.

## The dodge press, read at the top of the physics frame, before the states that take the frame over and return early (a
## mantle, a climb, a hang, a vault, a pull): pressed during one of them it was never read at all. Held for
## Player.DODGE_BUFFER, it rolls the first frame it can.
func read_dodge(delta: float) -> void:
	player._dodge_buf = maxf(0.0, player._dodge_buf - delta)
	if player._hollowing or player.input_locked or player._hang:
		return                                      # (on a ledge the press is the let-go, never a roll on landing)
	# (30 Nov: a pad's B is the dodge and the slide: at a run, or in the air, the press is the slide's. Squared up to a foe the slide's
	# own key is a dodge too: read here with its buffer, pressed near a roll's end it was held into a slide past the foe)
	var slide := InputSetup.just(&"slide")
	var squared := slide and player._grounded and is_instance_valid(player._lock) and not Input.is_action_pressed("sprint")
	if not squared and not InputSetup.just(&"dodge"):
		return
	if slide:
		if player.locomotion.slide_takes_press(Vector2(player.velocity.x, player.velocity.z).length()):
			return
		player._slide_latch = true                  # the roll had this press: held on, it does not slide after it
	player._dodge_buf = Player.DODGE_BUFFER


func _try_dodge(wish: Vector3) -> bool:
	if player._roll_cd > 0.0 or player._roll_t >= 0.0 or not player._grounded or player._hollowing or player.traversal._trav_busy() or player._mantle_t >= 0.0 or player._step_t > 0.0:
		return false
	if player._wade > Player.WADE_DEEP:
		HitText.pop(player.global_position + Vector3.UP * 2.2, "too deep", Color(0.75, 0.8, 0.95))
		player._dodge_buf = 0.0
		return false
	if player._stam != null and not player._stam.spend(Stamina.HOP if wish.length_squared() < 0.04 else Stamina.ROLL):
		return false                            # r31: no Breath, no roll
	if player._arts != null:
		player._arts.cancel()                          # a roll cancels a strike or a guard
	if player._book != null:
		player._book.cancel_lock()                     # ... and the cast lock, so a spell can follow the roll at once
	player._dodge_roll = true
	_evade_set = false
	player.locomotion._end_slide()
	player._crawl = false
	player._roll_t = 0.0
	player._roll_evade = true
	if wish.length_squared() < 0.04:
		var back := player._visual.global_basis.z
		player._roll_dir = Vector3(back.x, 0.0, back.z).normalized()
		player._roll_len = Player.HOP_TIME
		_roll_speed = 5.6
		player.velocity.y = 2.4
		player._leapt = true
		player._grounded = false
		player._visual.play_move(&"hop", Player.HOP_TIME)
	else:
		player._roll_dir = Vector3(wish.x, 0.0, wish.z).normalized()
		player._roll_len = Player.ROLL_TIME
		_roll_speed = maxf(Player.ROLL_DIST / Player.ROLL_TIME * 1.25, Vector2(player.velocity.x, player.velocity.z).length())
		player.targeting.swing_to(atan2(-player._roll_dir.x, -player._roll_dir.z))
		player._visual.play_move(&"roll", Player.ROLL_TIME)
		player.locomotion._set_capsule(1.1)
	StaffSfx.play("swish", player.global_position + Vector3.UP, -10.0, 0.85)
	EnemyAudio.player("dodge", player.global_position + Vector3.UP, -6.0)
	Sfx.play("res://art/audio/step_%d.wav" % randi_range(0, 7), player.global_position, -8.0, 0.8, 0.03)
	return true


## The ground goes on under a landing roll along `flat` (its line and speed): no edge within its length, an edge being a
## drop deeper than a step down and a slope he could walk. A wall or a rise ends the roll first and is no edge.
func _roll_has_ground(flat: Vector3) -> bool:
	var run := maxf(flat.length(), player.walk_speed * 1.2) * Player.ROLL_TIME * 0.85      # (the roll's speed eases to 0.55 of itself: _tick_roll)
	var from := player.global_position + Vector3.UP * 0.4
	for k: float in [0.34, 0.67, 1.0]:
		var at := from + flat.normalized() * run * k
		if not player.locomotion._ray(from, at).is_empty():
			break
		if player.locomotion._ray(at, at + Vector3.DOWN * (0.4 + Player.STEP_DOWN + run * k)).is_empty():
			return false
	return true


## A hard landing while moving: roll it out (no i-frames, no lost speed).

func _land_roll(dir: Vector3, speed: float) -> void:
	player._dodge_roll = false
	player._rolled_landing = true
	_evade_set = false
	player.locomotion._end_slide()
	player._roll_t = 0.0
	player._roll_evade = false
	player._roll_dir = dir
	player._roll_len = Player.ROLL_TIME
	_roll_speed = maxf(speed, player.walk_speed * 1.2)
	player.targeting.swing_to(atan2(-dir.x, -dir.z))
	player._visual.play_move(&"roll", Player.ROLL_TIME)
	player.locomotion._set_capsule(1.1)


func _tick_roll(delta: float, wish := Vector3.ZERO) -> Vector3:
	player._roll_t += delta
	var u := clampf(player._roll_t / player._roll_len, 0.0, 1.0)
	var evade_end := Player.ROLL_EVADE.y * (player._roll_len / Player.ROLL_TIME)
	if player._roll_evade and not player._crawl and player._roll_t >= Player.ROLL_EVADE.x and player._roll_t <= evade_end:
		if not _evade_set:
			_evade_set = true                           # one window, set once, counting down
			player._evade_t = maxf(player._evade_t, evade_end - player._roll_t)
			# the i-frames announce themselves: a cool ring at the hip and a breath of air, so the window is felt, not guessed
			Vfx.ring(player.global_position + Vector3.UP * 0.9, 0.8, Color(0.55, 0.8, 1.4), 0.16, 0.05, Vector3.UP, 0.7)
			StaffSfx.play("swish", player.global_position + Vector3.UP, -14.0, 1.25)
		player._evade_roll = true
	var spd := _roll_speed * lerpf(1.0, 0.55, u * u)
	if u >= 1.0:
		player._roll_t = -1.0
		player._roll_cd = Player.ROLL_CD
		if player._col and (player._col.shape as CapsuleShape3D).height < player._col_h:
			if player.locomotion._headroom():
				player.locomotion._set_capsule(player._col_h)
				player._crawl = false
			else:
				# under something: stay low and crawl along the stick until there is room to stand.
				# (r29: the old test_move counted a wall the roll ended against as a ceiling, so a roll
				# into any wall froze the wanderer crouched, deaf to the stick, for good.)
				player._roll_t = player._roll_len * 0.98
				player._crawl = true
				var w := Vector3(wish.x, 0.0, wish.z)
				if w.length_squared() < 0.04:
					return Vector3.ZERO
				player._roll_dir = w.normalized()
				return player._roll_dir * Player.CRAWL_SPEED
		return player._roll_dir * minf(spd, player.sprint_speed)
	return player._roll_dir * spd
