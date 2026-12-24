extends Interactable
const Breakables := preload("res://core/world/reactive/breakables.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")
## r36 a horse (core/world/mount): a skinned glTF (art/models/horse_*.glb, built by
## tools/blender/horse_build.py) posed by horse_rig.gd from the gait phase, a state, and the ride. Stands at its
## hitching post (or where it was left) grazing; [E] buys it there, rides it once owned; [E] while
## riding gets down; the jump key makes the HORSE leap (try_jump). Player.riding hands the drive to
## `drive()` every physics frame.
##   walk / trot / gallop by the move stick and sprint; turns toward the move direction at the
##   breed's rate; follows the ground with a ray (refuses a step taller than `climb`); stops at a
##   wall; slows to a walk in water unless it wades; a draught throws the hollowed aside (trample).
##   Leap: a gather (haunches drop), a push-off with vertical speed under gravity (a standstill hop ~0.6 m,
##   a gallop leap ~1.2 m, times the breed's `jump`), steering eased and speed kept in the air, then the
##   ground ray catches it: landing is soft (the rig squats, dust, a thud) and a short cooldown follows.

const Foley := preload("res://core/vfx/foley.gd")
const HorseRig := preload("res://core/world/mount/horse_rig.gd")
const DB := preload("res://core/world/mount/horse_db.gd")
const Kit := preload("res://core/life/secrets/kit.gd")
const Move := preload("res://core/world/mount/horse_move.gd")
const HorseBond := preload("res://core/world/mount/horse_bond.gd")
const Paddock := preload("res://core/world/mount/horse_paddock.gd")   ## a horse at its post strolls the paddock
const HorseLate := preload("res://core/world/mount/horse_late.gd")
const Care := preload("res://core/world/mount/horse_care.gd")       ## the tack's work and the shy (30 Nov)
const Call := preload("res://core/world/mount/horse_call.gd")       ## the run to a whistle
const Ground := preload("res://core/world/mount/horse_ground.gd")   ## how it stands on the ground: two supports, followed
const TickPhase := preload("res://core/util/tick_phase.gd")
const StepUp := preload("res://core/enemy/step_up.gd")        ## water over the hooves (a bridge's deck is dry)
var care := Care.new()
@onready var late := HorseLate.new(self)    ## its rays for rendered frames (physics runs on its own thread)
var _wd := {}

const GRAVITY := 24.0                ## m/s^2 on the leap (a horse's jump is snappy, not floaty)
const HOP_H := 0.6                   ## apex of a standing hop (m)
const LEAP_H := 1.2                  ## apex of a gallop leap (m)
const GATHER_T := 0.11               ## the crouch before the push-off
const JUMP_CD := 0.35                ## after a landing
const SINK := 0.075                  ## the pelvis sits this far into the saddle (the barrel and stirrups rise by as much in the rider's frame)
const SEAT_LIFT := 0.02              ## m: the seat's top over the breed's `seat` (the saddle's leather): the pelvis sits SINK - this under `seat`
const SEAT_BACK := 0.04              ## the seat behind the horse's origin, in OLD_UNIT (x _scale()): core/anim/robe_ride.gd reads these
const OLD_UNIT := 1.315              ## the old unit's seat (deer-built horses): _scale() is a breed's seat over it
const BARREL_PAD := 1.05             ## the barrel's half width and length as the rider's rig is handed them (CharacterRig.saddle), over the breed's
const JUMP_BUFFER := 0.2             ## a press just before landing still leaps
const AIR_MAX := 2.5                 ## s: a leap that never finds ground is set down where it began (the take-off point, x, y and z)

var breed := "palfrey"
var at_post := true              ## standing at its hitching post (for sale until owned)
var rider: Node3D = null
var rival := false               ## a race rival (horse_race_field.gd): driven by the race, not a horse to buy or ride
var kept := ""                   ## someone else's horse (Burl's mare at Lastlight): stands and strolls its stall, never for sale or to ride
var speed := 0.0
var _rig: Node3D
var _speed_prev := 0.0
var _accel := Vector2.ZERO            ## fore-aft and sideways acceleration, for the lantern
var _d: Dictionary
var _yaw := 0.0
var _phase := 0.0
var _phase_prev := 0.0                ## r36 smooth: the phase a tick ago (drawn blended to the frame)
var _speed_prev_tick := 0.0           ## the speed a tick ago: the gait is drawn at the frame's speed too (it stepped at 60 Hz)
var _head := 0.0                 ## head pitch (grazing lowers it)
var _graze_t := 0.0
var _snort_t := 8.0                 ## seconds to the next idle breath or snort
var _surf_age := 0.0                ## seconds the cached hoof surface is trusted
var _surf: StringName = &"grass"
var _prev_fast := false             ## was at the trot or faster: a snort when it comes back to the walk
var _stride_n := 0
var _turn_v := 0.0
var _mount_t := 9.0
var _mount_from := Vector3.ZERO
const LEAVE_T := 1.0
const MOUNT_T := 1.15                ## step up, foot in the stirrup, swing over, settle
const DISMOUNT_T := 0.8              ## the same climb run backwards: swing the leg over, down the stirrup, a step off to the near side
const DISMOUNT_WAIT := 1.4           ## s the horse is given to come to a walk before the rider swings off
const TILT_MAX := 0.32               ## rad: the most the body pitches or rolls to follow the ground
const TILT_RATE := 7.0               ## /s: the ground's slope is followed by a damped blend, not a snap
const FALL_DROP := 0.5               ## m: ground this far below the hooves is not followed, the horse falls to it
var _dis_t := -1.0                   ## seconds into the swing off (< 0: not getting down)
var _dis_wait := 0.0                 ## > 0: braking to a walk before the swing off
var _dis_to := Vector3.ZERO          ## where the rider's feet come down (the near side, on the ground)
var _tilt := Vector2.ZERO            ## the body's pitch (x, + nose up) and roll (y, + right side up) to the ground, this tick
var _tilt_prev := Vector2.ZERO
var _defl := 0.0                     ## the line of travel's turn off the heading along a face (rad), eased
var _gnd := Ground.new()             ## how it stands: the ground under the fore hooves and the hind, followed, and under each hoof (horse_ground.gd)
## the saddle's seat top, the stirrup tread and the barrel under the rider are the breed's own metres
## (horse_db.gd: seat, stirrup_y, stirrup_x, bw / bc / bl), measured off the built model
var _space: PhysicsDirectSpaceState3D
var _leave_t := 0.0                  ## walking out of a boss ring before getting down
var _leave_dir := Vector3.ZERO
var _gather := 0.0                   ## seconds left in the crouch (> 0: about to push off)
var _air := false
var _vy := 0.0
var _air_t := 0.0
var _air_y0 := 0.0
var _air_from := Vector3.ZERO        ## where a leap, hop or fall began: one that never finds ground is set back here (30 Nov: x, y and z)
var _land := 0.0                     ## 1 at touchdown, easing to 0: the squat
var _jump_cd := 0.0
var _jump_buf := 0.0
var _lean := 0.0                     ## the rider's lean into the leap (rad, + forward)
var _vis: Node3D                     ## the rider's Visual while the horse draws it (bound to the saddle each rendered frame)
var _vis_yaw := 0.0
var _vis_local := Transform3D.IDENTITY   ## the rider Visual's own place under the Player, given back on dismount
var _mv := Move.new()                ## the way round things: probe, slide, shoulder, unwedge (horse_move.gd)
var _trampled := {}                ## enemy instance id -> msec of the last trample on it


func _ready() -> void:
	_d = DB.BREEDS.get(breed, DB.BREEDS["palfrey"])
	add_to_group(Groups.INTERACTABLE)
	add_to_group(&"horse")
	_rig = HorseRig.new()
	_rig.setup(breed, _d)
	_rig.top_level = true            # placed every rendered frame from the interpolated transform (_process)
	# and so off the physics interpolation: left on, Godot interpolated those per-frame placements again
	# between ticks, and the horse stepped at the tick rate under a rider drawn every frame
	_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_rig)
	_yaw = global_basis.get_euler().y
	_write(NAN, 0.0)
	set_physics_process(false)                  # only while it runs to a whistle
	Events.gloom_tide.connect(func(on: bool) -> void:
		if on and rider != null:
			care.shy(self, float(_d.get("heft", 1.0))))


func can_interact() -> bool:
	return kept == ""


func interact_text() -> String:
	var k := Interactable.prompt_key()
	if rider != null:
		return "[%s]  Get down" % k
	if not owned():
		return "[%s]  Buy the %s  (%d grave ash: trots %d, gallops %d m/s; you sprint %s)" % [k, String(_d.name), int(_d.cost), roundi(float(_d.trot)), roundi(float(_d.gallop)), sprint_words(get_tree())]
	return "[%s]  Ride %s  (%s, %s)" % [k, HorseBond.name_of(breed), String(_d.name), HorseBond.title(breed)]


## The wanderer's sprint as the buy prompt and the stable panel say it, read from the Player (30 Nov: both said "7"; it is 7.5,
## player.gd sprint_speed). "" when there is no wanderer to read.
static func sprint_words(tree: SceneTree) -> String:
	var p := tree.get_first_node_in_group(Groups.PLAYER) as Player if tree != null else null
	return String.num(p.sprint_speed, 1) if p != null else ""


func interact_reach() -> float:
	return 2.6


func interact_feel() -> StringName:
	return &"cast"


func interact(by: Node) -> void:
	var p := by as Player
	if p == null:
		return
	if rider != null:
		dismount()
		return
	if not owned():
		if Travel.count("grave_ash") < int(_d.cost):
			Events.toast.emit("%s  It wants %d grave ash; you carry %d." % [String(_d.line), int(_d.cost), Travel.count("grave_ash")])
			return
		Travel.take("grave_ash", int(_d.cost), false)       # (14 Dec: Travel.take; saved just below)
		var st := state()
		(st.owned as Array).append(breed)
		st["ride"] = breed
		Travel.save_soon()
		Events.toast.emit("%s the %s is yours. Ride, or call with [%s] wherever you are. The more you ride, the better it knows you." % [HorseBond.name_of(breed), String(_d.name), InputSetup.live_label("mount", Settings.using_pad, "H")])
		return
	mount(p)


func owned() -> bool:
	return kept == "" and (state().owned as Array).has(breed)


static func state() -> Dictionary:
	var st := Travel.system_state("stable")
	if not (st.get("owned") is Array):
		st["owned"] = []
	if not st.has("ride"):
		st["ride"] = ""
	return st


## A rider who is not the wanderer (the race's rivals: horse_race_field.gd), a child of the drawn rig, its hips `drop` above
## its origin set on the saddle's top, and bound to the saddle as the wanderer is (_write: it goes where the saddle goes).
var _seated: Node3D
var _seated_at := Transform3D.IDENTITY   ## its place on a standing horse (the rig's space)


func seat_rider(rig: Node3D, drop: float) -> void:
	if _rig == null:
		return
	_seated = rig
	_rig.add_child(rig)
	rig.position = Vector3(0.0, float(_d.seat) - drop, -SEAT_BACK * _scale())
	_seated_at = rig.transform


func seated_rider() -> Node3D:
	return _seated if is_instance_valid(_seated) else null


func stride_phase() -> float:                # (radians, unwrapped: a seated rider's bounce follows it)
	return _phase


## Turn the horse to `yaw` from outside (the stables, the paddock): the node and the heading drive() keeps, together.
func face(yaw: float) -> void:
	rotation.y = yaw
	_yaw = global_rotation.y


func mount(p: Player) -> void:
	p.traversal._end_traverse()            # a roll or a slide he mounted out of ran on for the whole ride (every spell and strike locked)
	p.targeting._release_lock()            # only the on-foot tick ever let a lock go: the view stayed tied to a foe left behind
	rider = p
	_call_who = null
	set_physics_process(false)
	_mount_t = 0.0
	_dis_t = -1.0
	_dis_wait = 0.0
	_mount_from = p.global_position
	at_post = false
	state()["ride"] = breed
	p.riding = self
	# (30 Nov, B1.1) the heading from the node, which the paddock, the stables and the whistle turn: drive() writes it from the first tick
	_yaw = global_rotation.y
	care.seated()
	# no scan runs while riding: the "[E] Ride" prompt would stand for the whole ride, and what he stood by when he whistled for the
	# horse (a villager, a chest, another horse for sale) stayed under the key, so [E] in the saddle used that from afar
	p.interaction.drop_target()
	Events.interact_hint.emit("")
	Sfx.chime("mount", global_position + Vector3.UP * 1.3 * _scale(), 0.0, pow(float(_d.get("heft", 1.0)), -0.2))   # the saddle's leather and the bit (cue_bank
	# "mount_saddle", the weather and audio seat's WX-16: it played the ward chime, a spell's sound)


## Get down. `animated` (the interact key): the horse is let come to a walk, then the climb runs backwards (the leg
## over, the foot down the stirrup, a step off to the near side). Otherwise at once, beside it (a hollowing, a lift, travel).
func dismount(animated := false) -> void:
	if rider == null:
		return
	if animated and _mount_t >= MOUNT_T:
		if _dis_t < 0.0 and _dis_wait <= 0.0:
			_dis_wait = DISMOUNT_WAIT
		return
	_get_off(Vector3.INF)


## The rider is down: `to` is where the feet land (INF: a metre to the horse's right, as it always was).
func _get_off(to: Vector3) -> void:
	var p := rider as Player
	rider = null
	speed = 0.0
	_gather = 0.0
	_lean = 0.0
	_dis_t = -1.0
	_dis_wait = 0.0
	var rig := (p.get_node_or_null("Visual") as Node3D) if p != null and is_instance_valid(p) else null
	_release_visual()
	if rig != null:
		# upright, facing as he sat (no turn on the ground): thrown off part way through the climb he is still laid to the
		# saddle's tilt, and on foot only his heading is ever set
		rig.rotation = Vector3(0.0, rig.rotation.y, 0.0)
	if rig != null and "ride_lean" in rig:
		rig.set("ride_lean", 0.0)
	if rig != null and "mount" in rig:
		rig.set("mount", -1.0)
	if p != null and is_instance_valid(p):
		p.riding = null
		if to == Vector3.INF:
			to = _foot_spot(p, global_basis.x.normalized() * 1.1) + Vector3.UP * 0.1
		p.teleport(to)
		var left: Dictionary = state().get("left", {}) if state().get("left") is Dictionary else {}
		# it waits where it was left: [x, z, heading, height] (the height last: a save without it still loads, stables.gd)
		left[breed] = [roundi(global_position.x), roundi(global_position.z), snappedf(rotation.y, 0.01), snappedf(global_position.y, 0.1)]
		state()["left"] = left


## Where the rider's feet come down, `off` to one side of the horse: ground at the horse's own level (from 3 m up, _ground found
## the top of a roof it stood under; 8 m down, the foot of a drop) with room for him to stand (PlayerLocomotion._headroom, as
## the Rift Step lands), the other side when that one has none. Neither, and it is the point it always was.
func _foot_spot(p: Player, off: Vector3) -> Vector3:
	var sp := Phys.space(self)
	if sp != null and p != null:
		for side: Vector3 in [off, -off]:
			var at := global_position + side
			var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * (float(_d.seat) + 0.4), at + Vector3.DOWN * 1.5, Layers.WORLD))
			if not hit.is_empty() and p.locomotion._headroom(hit.position as Vector3):
				return hit.position as Vector3
	var g := _ground(global_position + off)
	return g if g.y > global_position.y - 8.0 else global_position


## The brake is on and the horse has slowed: the rider swings off from here.
func _begin_dismount() -> void:
	_dis_wait = 0.0
	_dis_t = 0.0
	_dis_to = _foot_spot(rider as Player, -global_basis.x.normalized() * 1.1 * _scale()) + Vector3.UP * 0.03       # (it was 0.1: the climb ended a hand above the ground and he, and the view, dropped it in one tick)
	_release_visual(true)                          # the Visual is the Player's again: the tick places the Player along the climb


## The jump key on horseback (PlayerMount): a gather, then the push-off. Only from the ground, once the
## rider is seated, and not in the cooldown; a press a moment early is remembered.
func try_jump() -> void:
	if rider == null or _air or _gather > 0.0 or _mount_t < MOUNT_T or _leave_t > 0.0 or _dis_t >= 0.0 or _dis_wait > 0.0:
		return
	if _jump_cd > 0.0:
		_jump_buf = JUMP_BUFFER
		return
	_gather = GATHER_T * (1.0 - 0.5 * clampf(speed / float(_d.gallop), 0.0, 1.0))


## The push-off: vertical speed for an apex of HOP_H..LEAP_H by speed, times the breed's `jump`.
func _launch() -> void:
	var k := clampf(speed / float(_d.gallop), 0.0, 1.0)
	var h := lerpf(HOP_H, LEAP_H, k) * float(_d.get("jump", 1.0))
	_vy = sqrt(2.0 * GRAVITY * h)
	_air = true
	_air_t = 0.0
	_air_y0 = global_position.y
	_air_from = global_position
	_gather = 0.0
	if speed > float(_d.trot):
		speed = minf(speed + 0.8, float(_d.gallop) * 1.05)       # the leap carries forward
	_takeoff_sfx(k)


## Hold the vertical state through the tick: the crouch, the climb and fall under gravity, the landing.
func _vertical(dt: float, ground_y: float) -> void:
	_jump_cd = maxf(0.0, _jump_cd - dt)
	_jump_buf = maxf(0.0, _jump_buf - dt)
	_land = move_toward(_land, 0.0, dt * 4.0)
	if _gather > 0.0:
		_gather -= dt
		if _gather <= 0.0:
			_launch()
	elif not _air and _jump_buf > 0.0 and _jump_cd <= 0.0 and _land < 0.6:
		_jump_buf = 0.0
		try_jump()
	if not _air:
		return
	_air_t += dt
	_vy -= GRAVITY * dt
	var ny := global_position.y + _vy * dt
	if (_vy <= 0.0 and ny <= ground_y) or _air_t > AIR_MAX:
		var impact := clampf(-_vy / 7.0, 0.0, 1.0)
		if _air_t <= AIR_MAX:
			# down onto the ground; a ground that came up over it in the air (a ledge flown into below its top) is not
			# stepped onto in a tick: it lands where it is and the supports close the rest (Ground.stand)
			global_position.y = clampf(ground_y, ny, maxf(ny, global_position.y))
		else:
			global_position = _air_from                    # never found ground: back where it left it
			reset_physics_interpolation()
		_air = false
		_vy = 0.0
		_jump_cd = JUMP_CD
		_land = 0.35 + 0.65 * impact
		_landing_sfx(impact)
		Kit.fx_dust(global_position + Vector3.UP * 0.1, Color(0.5, 0.46, 0.4, 0.55), 8 + int(10.0 * impact))
	else:
		global_position.y = ny


## Player.riding: move the horse from the rider's wish (world xz) and sprint; seat the rider.
func drive(p: Player, wish: Vector3, sprint: bool, dt: float) -> void:
	_space = get_world_3d().direct_space_state
	if _dis_t >= 0.0 or _dis_wait > 0.0:
		_leave_t = 0.0
	elif Player.boss_fight_active(get_tree()):
		if _leave_t <= 0.0:
			_leave_t = LEAVE_T
			_leave_dir = _away_from_ring()
			Events.toast.emit("The horse will go no nearer. It turns.")
		_leave_t -= dt
		if _leave_t <= 0.0:
			_leave_t = 0.0
			dismount(true)
		wish = _leave_dir                       # a second of walking out, then down at the edge facing the fight
		sprint = false
	else:
		_leave_t = 0.0
	_phase_prev = _phase
	_speed_prev_tick = speed
	_tilt_prev = _tilt
	if _dis_wait > 0.0:
		_gather = 0.0                          # (a leap asked for in the same breath is let go)
		if not _air:                           # he swings off a horse that stands, not one in the middle of a leap
			_dis_wait = maxf(_dis_wait - dt, 0.0)
			if speed < 1.2 or _dis_wait <= 0.0:
				_begin_dismount()
	var want := 0.0
	var w := Vector3(wish.x, 0.0, wish.z)
	if _mount_t < MOUNT_T or _dis_t >= 0.0 or _dis_wait > 0.0:
		w = Vector3.ZERO                       # it stands while the rider climbs on or off, and slows for the rider to get down
	var driven := w.length() > 0.3 and _mv.free_t <= 0.0
	if _mv.free_t > 0.0:
		# freeing itself: turn toward the way out (to the side, when it is backing out)
		var rt := Vector3(cos(_yaw), 0.0, -sin(_yaw))
		w = _mv.free_dir if _mv.free_dir.dot(Vector3(-sin(_yaw), 0.0, -cos(_yaw))) > -0.2 else rt * (signf(_mv.free_dir.dot(rt)) if _mv.free_dir.dot(rt) != 0.0 else 1.0)
	if w.length() > 0.1:
		want = float(_d.gallop) if sprint else (float(_d.trot) if w.length() > 0.7 else float(_d.walk))
		var target_yaw := atan2(-w.x, -w.z)
		var turn_by := angle_difference(_yaw, target_yaw)
		var want_turn := clampf(turn_by * 4.0, -1.0, 1.0) * float(_d.turn) * lerpf(1.0, 0.6, smoothstep(6.0, 10.0, speed))
		if want > float(_d.trot):
			want *= lerpf(1.0, 0.6, smoothstep(0.5, 2.4, absf(turn_by)))      # weight: a sharp turn at the gallop gives up pace
		_turn_v = lerpf(_turn_v, want_turn, 1.0 - exp(-8.0 * dt))       # eases into and out of a turn
	else:
		_turn_v = lerpf(_turn_v, 0.0, 1.0 - exp(-8.0 * dt))
	_yaw += _turn_v * dt * (0.35 if _air else 1.0)
	want *= HorseBond.mult(breed)
	if rider != null and speed > 1.0:
		var up := HorseBond.add(breed, speed * dt)
		if up > 0:
			Events.toast.emit(HorseBond.saying(breed))
			CueBank.play_at("horse_bond", global_position + Vector3.UP * 1.4, 0.0)        # a warm nicker and one soft bell: it knows you better
	if rider != null:
		# the tack's work, and a shy at a foe close or the tide: no faster than a walk for a moment (horse_care.gd)
		want = minf(want, care.tick(self, p, breed, float(_d.walk), float(_d.trot), float(_d.get("heft", 1.0)), dt))
	var wading := StepUp.water_depth(global_position) > 0.05      # (over the hooves: a bridge's deck over the river is dry)
	if wading and not bool(_d.get("wade", false)):
		want = minf(want, float(_d.walk))
	if _air or _gather > 0.0:
		want = maxf(want, speed)                 # nothing to push against: the stride is carried through the leap
	speed = move_toward(speed, want, (6.0 if want > speed else 9.0) * dt * lerpf(0.5, 1.0, smoothstep(0.0, 1.5, speed)) * (1.0 / float(_d.get("heft", 1.0))))
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	_advance(p, fwd, w, want, driven, dt)
	# the vertical: the supports under the hooves, then the crouch, the climb and fall, the landing
	_vertical(dt, _gnd.stand(self, fwd, dt))
	_tilt_step(dt)
	_gnd.hooves(self)
	var s_air := clampf(_vy / 7.0, -1.0, 1.0)
	var lean_want := 0.0
	if _air:
		lean_want = 0.55 * maxf(s_air, 0.0) + 0.35 * (1.0 - absf(s_air)) - 0.05 * maxf(-s_air, 0.0)
	elif _gather > 0.0:
		lean_want = 0.12
	elif _land > 0.0:
		lean_want = -0.12 * _land
	_lean = lerpf(_lean, lean_want, 1.0 - exp(-14.0 * dt))
	if speed > 7.0 and Engine.get_physics_frames() % 4 == 0:            # at a gallop it goes through what a crate is made of
		Breakables.strike(self, global_position + fwd * 1.3 * _scale() + Vector3.UP * 0.6, 0.8 * _scale(), 6.5, fwd)
	if bool(_d.get("trample", false)) and speed > 6.0:
		_trample(fwd)
	global_basis = Basis(Vector3.UP, _yaw)
	# the head: up and tossed while it shies (the rig reads a negative graze as the neck raised), else easing level
	_head = lerpf(_head, care.toss(), 1.0 - exp(-(9.0 if care.spook > 0.0 else 4.0) * dt))
	_accel = Vector2((speed - _speed_prev) / maxf(dt, 0.001), speed * _turn_v)
	_speed_prev = speed
	_hooves(dt)
	# the rider sits the saddle where it is: this tick's place and tilt, the back as the gait last posed it. The pelvis on
	# the seat's top (`seat` above the horse's origin; the rig's pelvis stands 0.955 above its feet), a hand's width behind the pommel
	var sad := _seat_on(global_transform * Transform3D(_tilt_basis(_tilt), Vector3.ZERO))
	var seat := sad.origin
	var vis := p.get_node_or_null("Visual") as Node3D
	var climbing := _mount_t < MOUNT_T or _dis_t >= 0.0
	var settle := 0.0                            # 0..1: how far into the saddle's own tilt he is laid (the last of the climb)
	if climbing:
		# getting on, from the near (left) side: a step to the stirrup, the left foot in it and a spring up, the right
		# leg over the rump, down into the saddle; getting down is the same path run backwards. The rig poses the legs
		# from `mount` and its offset from the seat (character_rig _ride_legs). One spline through the points, so the
		# rider does not stop at each of them.
		var m: float
		if _dis_t >= 0.0:
			_dis_t += dt
			m = clampf(1.0 - _dis_t / DISMOUNT_T, 0.0, 1.0)
		else:
			_mount_t += dt
			m = clampf(_mount_t / MOUNT_T, 0.0, 1.0)
		var sc := _scale()
		var left := -global_basis.x.normalized()
		var near := left
		if _dis_t < 0.0 and (_mount_from - global_position).dot(left) < 0.0:
			near = -left                          # from the off side the climb goes up that side, not through the barrel
		var side := global_position + near * 0.7 * sc + fwd * 0.03 * sc
		side.y = global_position.y
		var stand := global_position + near * float(_d.stirrup_x) + fwd * 0.03 * sc + Vector3.UP * float(_d.stirrup_y)
		var over := seat + Vector3.UP * 0.16 + near * 0.06 * sc
		var at := _climb_at(lerpf(m, smoothstep(0.0, 1.0, m), 0.7), _mount_from if _dis_t < 0.0 else _dis_to, [side, stand, over, seat])      # eased at both ends only
		settle = smoothstep(0.7, 1.0, m)
		if vis and "mount" in vis:
			var d := at - seat
			vis.set("mount", m if m < 1.0 else -1.0)
			vis.set("mount_mirror", near != left)
			vis.set("mount_off", Vector3(d.dot(-left), d.y, -d.dot(fwd)))
		seat = at
	elif vis and "mount" in vis and float(vis.get("mount")) >= 0.0:
		vis.set("mount", -1.0)
	if _mount_t >= MOUNT_T and _dis_t < 0.0 and _dis_wait <= 0.0 and vis != null and _vis == null:
		_claim_visual(vis)
	p.global_position = seat
	if vis and "saddle" in vis:
		# the barrel under the rider, in the coat's space (origin at the pelvis): its half width, its
		# centre below the seat, its half length
		vis.set("saddle", Vector3(float(_d.bw) * BARREL_PAD, float(_d.bc) - float(_d.seat) - SEAT_LIFT + SINK, float(_d.bl) * BARREL_PAD) / (vis as Node3D).scale.y)     # (the rig's metres: Player.BODY_SCALE)
	if vis and "ride_gait" in vis:
		_seat_clock(vis, _phase)
	if vis and "ride_lean" in vis:
		var k := clampf(speed / float(_d.gallop), 0.0, 1.0)             # (the procedural body's torso: into the leap, down into the gallop)
		vis.set("ride_lean", _lean + 0.1 * smoothstep(0.35, 0.65, k) + 0.28 * smoothstep(0.6, 1.0, k))
	if vis and _vis == null:
		# climbing on or off: turned to where the horse faces, in WORLD space (the Player root never turns, its basis is the
		# identity, world/main.tscn; the camera rig is top-level), and laid to the saddle's own tilt over the last of the
		# climb, wholly by its end: sitting down into the saddle (and rising out of it) is no turn
		var b := vis.global_basis
		_vis_yaw = lerp_angle(atan2(b.z.x, b.z.z), _yaw, 1.0 - exp(-12.0 * dt))
		vis.global_basis = Basis(Vector3.UP, _vis_yaw).slerp(sad.basis.orthonormalized(), settle) * Basis.from_scale(b.get_scale())
	p.velocity = fwd * speed
	if _dis_t >= DISMOUNT_T:
		_get_off(_dis_to)


## The climb's path through its points (`from`, then the side, the stirrup, over the rump, the seat) at `m` 0..1: a
## Catmull-Rom spline in time, so it has no stops at the points. Knots at m = 0, .22, .5, .84, 1.
func _climb_at(m: float, from: Vector3, mid: Array) -> Vector3:
	var ts := [0.0, 0.22, 0.5, 0.84, 1.0]
	var pts: Array[Vector3] = [from, mid[0] as Vector3, mid[1] as Vector3, mid[2] as Vector3, mid[3] as Vector3]
	var i := 3 if m >= 0.84 else (2 if m >= 0.5 else (1 if m >= 0.22 else 0))
	var a := pts[i]
	var b := pts[i + 1]
	var t0: float = ts[i]
	var dt := float(ts[i + 1]) - t0
	var pre := pts[i - 1] if i > 0 else a - (b - a)
	var post := pts[i + 2] if i < 3 else b + (b - a)
	var tpre := float(ts[i - 1]) - t0 if i > 0 else -dt
	var tpost := float(ts[i + 2]) - t0 if i < 3 else dt * 2.0
	return a.cubic_interpolate_in_time(b, pre, post, (m - t0) / dt, dt, tpre, tpost)


## The ground's slope under the horse: its pitch is the two supports' (the forehand's ground over the quarters', followed:
## horse_ground.gd), its roll two short rays across the barrel; both through a damped blend (drawn interpolated between ticks), as
## the hooves would find it. A rise too tall to be climbed (a wall, a stair's riser) is no slope.
func _tilt_step(dt: float) -> void:
	var want := Vector2.ZERO
	if not _air:
		var sc := _scale()
		var r := global_basis.x
		var at := global_position
		var climb := float(_d.climb)
		want = Vector2(_gnd.pitch(1.65 * sc), atan2(_slope_rise(at + r * 0.3 * sc, _gnd.under, climb) - _slope_rise(at - r * 0.3 * sc, _gnd.under, climb), 0.6 * sc))
		want = want.clamp(Vector2(-TILT_MAX, -TILT_MAX), Vector2(TILT_MAX, TILT_MAX))
	# (the pitch at twice the roll's rate: its supports are followed already)
	_tilt = Vector2(lerpf(_tilt.x, want.x, 1.0 - exp(-2.0 * TILT_RATE * dt)), lerpf(_tilt.y, want.y, 1.0 - exp(-TILT_RATE * dt)))


func _slope_rise(at: Vector3, y0: float, climb: float) -> float:
	var d := _ground(at).y - y0
	return d if absf(d) <= climb else 0.0


## One tick of travel (docs: horse_move.gd). Low things (below `climb`) are stepped onto by the ground ray, or
## hopped when the rise is a knee's; taller things are slid along (the heading eases along the face, most of
## the speed kept unless head-on); grunts are shouldered aside; bosses and real walls still stop it; driven
## and getting nowhere for ~0.6 s, it backs and turns out of it.
func _advance(p: Player, fwd: Vector3, w: Vector3, want: float, driven: bool, dt: float) -> void:
	var sc := _scale()
	var skip: Array[RID] = [p.get_rid()]
	var foes := _mv.gather(get_tree(), global_position, 2.6 * sc + speed * 0.15)
	_mv.shoulder(foes, global_position, fwd, speed, sc)
	if _mv.free_t > 0.0:
		_free_step(skip, sc, dt)
	elif speed > 0.05:
		_go(skip, fwd, w, want, sc, dt)
	if _mv.wedged(driven, global_position, dt, _air):
		_mv.way_out(_space, skip, global_position, fwd, w, sc)


func _go(skip: Array[RID], fwd: Vector3, w: Vector3, want: float, sc: float, dt: float) -> void:
	var climb := float(_d.climb)
	var reach := 1.25 * sc + speed * dt
	var hit: Dictionary = _mv.probe(_space, skip, global_position, fwd, fwd.cross(Vector3.UP), reach, climb * 0.85, 1.2 * sc, sc)
	var dir := fwd
	if not hit.is_empty():
		var sl: Dictionary = _mv.slide(hit, fwd, w, dt)
		var e := clampf((reach - float(hit.dist)) / (reach - 0.9 * sc), 0.0, 1.0)      # 0 at the edge of reach, 1 with the nose to it
		var sdir: Vector3 = sl.dir
		dir = fwd.lerp(sdir, e).normalized()
		var close := float(hit.dist)
		if close < 0.85 * sc:
			dir = (dir + (hit.n as Vector3) * clampf((0.85 * sc - close) * 3.0, 0.0, 1.0)).normalized()     # eased back out of it
		var cap := maxf(want * lerpf(1.0, float(sl.keep), e), 1.2 if float(sl.keep) > 0.0 else 0.0)
		if speed > cap:
			speed = move_toward(speed, cap, 30.0 * dt)
		if float(sl.keep) > 0.0:
			_yaw = lerp_angle(_yaw, atan2(-sdir.x, -sdir.z), (1.0 - exp(-6.0 * dt)) * e)
	# the way along a face is taken up over ~0.1 s, not in one tick: at a gallop a tree met by the probe turned the line of
	# travel by thirty degrees at once (a 7 cm jump of the whole horse in a frame)
	var safe := dir
	_defl = lerpf(_defl, fwd.signed_angle_to(dir, Vector3.UP) if not hit.is_empty() else 0.0, 1.0 - exp(-10.0 * dt))
	if absf(_defl) > 0.001:
		dir = fwd.rotated(Vector3.UP, _defl)
	if not hit.is_empty():
		# the easing never carries it further into the face than the slide would (a thin wall or a boss, met head on,
		# was walked through while the eased line still pointed at it)
		var n := hit.n as Vector3
		if dir.dot(-n) > safe.dot(-n) + 0.001:
			dir = safe
			_defl = fwd.signed_angle_to(safe, Vector3.UP)
	if not _air and _gather <= 0.0 and speed > 3.5 and _mv.hop_cd <= 0.0:
		# a knee-high rise right ahead (a stone, a kerb, a log): a hop over it, not a stumble. Looked for in the half metre it
		# always was, and in the half metre before that: a rise met too near to have been seen coming (the stride after a
		# landing, which used to wait out the squat first) is hopped too, a bounce
		var da := 0.55 * sc + 0.05 * speed
		var gn := _ground(global_position + dir * maxf(da - 0.5, 0.2)).y
		var ga := _ground(global_position + dir * da).y
		var gb := _ground(global_position + dir * (da + 0.5)).y
		var top := gb if gb - ga >= 0.18 else (ga if ga - gn >= 0.18 else -INF)
		var rise := top - global_position.y
		if rise >= 0.18 and rise <= float(_d.climb) + 0.1:
			_vy = sqrt(2.0 * GRAVITY * (rise * 1.3 + 0.22))          # the arc grows with the obstacle: the hooves clear its top by 0.3 m or more
			_air = true
			_air_t = 0.0
			_air_y0 = global_position.y
			_air_from = global_position
			_mv.hop_cd = 0.3
	var next := global_position + dir * speed * dt
	var g := _ground(next)
	if g.y - (global_position.y if _air else maxf(global_position.y, _gnd.under)) > climb:       # (a riser over the ground it stands on; the body may be a little under it, climbing)
		speed = move_toward(speed, 0.0, maxf(speed, 3.0) / 0.4 * dt)       # eased to a stop in ~0.4 s (it was 0.2: a hard knock)
		return
	if not _air and global_position.y - g.y > FALL_DROP:
		_air = true                                  # the ground has gone: it falls to it under gravity (it did not glide down)
		_vy = 0.0
		_air_t = 0.0
		_air_y0 = g.y
		_air_from = global_position
	global_position = Vector3(next.x, global_position.y, next.z)          # (its height: Ground.stand, this tick)
	_phase += TAU * _rig.freq(speed) * dt            # unwrapped: a wrap would swing the legs back a frame


## The way out of a wedge: a slow step to the side or back along `_mv.free_dir`, the way checked first.
func _free_step(skip: Array[RID], sc: float, dt: float) -> void:
	var dir: Vector3 = _mv.free_dir
	speed = move_toward(speed, 1.6, 20.0 * dt)
	var hit: Dictionary = _mv.probe(_space, skip, global_position, dir, dir.cross(Vector3.UP), 1.0 * sc, float(_d.climb) * 0.85, 1.2 * sc, sc)
	if not hit.is_empty():
		return
	var next := global_position + dir * 1.8 * dt
	var g := _ground(next)
	if g.y - maxf(global_position.y, _gnd.under) <= float(_d.climb):
		global_position = Vector3(next.x, global_position.y, next.z)
		_phase += TAU * _rig.freq(speed) * dt


## The seated rider is drawn by the horse, once per rendered frame, at the same interpolated moment as the
## horse itself: the Visual is taken off the physics interpolation (the tick-placed body would step) and
## the rig blends its bones with the tick fraction anyway (CharacterRig.render_placed).
func _claim_visual(vis: Node3D) -> void:
	_vis = vis
	_vis_local = vis.transform
	_vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# off the Player's transform too: the body moves on ticks and is interpolated, and a child placed per
	# frame under it carried a fraction-of-a-tick wobble that changed with the frame's timing
	_vis.top_level = true
	if "render_placed" in _vis:
		_vis.set("render_placed", true)
	_vis_yaw = _vis.global_rotation.y


## The Visual is the Player's again: upright on the heading he sat at, or `as_sat`, turned as he sat (the saddle's heading and
## tilt: the swing off eases him upright). Set before the interpolation is reset: set after it, the turn from the heading he
## mounted at was drawn over a tick.
func _release_visual(as_sat := false) -> void:
	if _vis != null and is_instance_valid(_vis):
		var b := _vis.global_basis
		_vis.top_level = false
		_vis.transform = _vis_local
		_vis.global_basis = b if as_sat else Basis(Vector3.UP, _vis_yaw) * Basis.from_scale(b.get_scale())
		_vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		if "render_placed" in _vis:
			_vis.set("render_placed", false)
		_vis.reset_physics_interpolation()
	_vis = null


func _exit_tree() -> void:
	_release_visual()


## The rider's seat in the world for a horse rig standing at `rig_xf` (the drawn rig's transform, or a tick's): on the
## saddle as the gait last posed it (horse_rig.saddle(): the bone that carries it), turned as it is turned.
func _seat_on(rig_xf: Transform3D) -> Transform3D:
	return rig_xf * _rig.saddle() * Transform3D(Basis.IDENTITY, Vector3(0.0, _seat_base(), -SEAT_BACK * _scale()))


func _tilt_basis(tl: Vector2) -> Basis:
	return Basis(Vector3.RIGHT, tl.x) * Basis(Vector3.BACK, tl.y)


func _seat_base() -> float:
	return float(_d.seat) - CharacterRig.H_PELVIS * Player.BODY_SCALE + SEAT_LIFT - SINK     # (the wanderer's pelvis, at his scale)


## What the follow camera aims at while this horse is ridden (the Player's body origin, were the rider bolted to the horse):
## the interpolated root a seat's height up, without the rider's spring or the gait's bounce, which are not the camera's.
func camera_anchor() -> Vector3:
	var xf := get_global_transform_interpolated()
	return xf.origin + Vector3.UP * _seat_base() + xf.basis * Vector3(0.0, 0.0, -SEAT_BACK * _scale())


## The rider is seated, bound to the saddle (from the end of the climb on to the start of the swing off, the brake before
## it included): the camera follows the horse's own motion, which is then the pair's.
func camera_ready() -> bool:
	return rider != null and _vis != null


## Draw the rider at the rendered moment, BOUND to the saddle: where the horse's interpolated transform, its tilt and this
## frame's gait pose put the saddle, there he sits, turned as it is turned. Horse and rider are one body (Luke, 2 Dec: "why
## does the horse and player not move at once, as a uniform object, why do they try catch up with each other"). Until then his
## height chased the back through a damped spring, his heading through a lag, and he rode the horse's root, not the saddle
## the hips and barrel carry: 10 cm apart from it at the walk, 23 at the gallop, 48 over a leap, every stride (ride_sync_test).
func _place_rider() -> void:
	if _vis == null or not is_instance_valid(_vis):
		return
	var xf := _seat_on(_rig.global_transform)
	_vis.global_transform = Transform3D(xf.basis.orthonormalized() * Basis.from_scale(_vis_local.basis.get_scale()), xf.origin)
	_vis_yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	if "croup" in _vis:              # the croup's own place against the saddle (the rider's cloth lies on it: robe_sim.gd croup)
		_vis.set("croup", (_rig.global_basis * _rig.saddle().basis) * _rig.croup())


func _process(dt: float) -> void:
	Paddock.step(self, _wd, dt)
	if _rig:
		var tl := _tilt
		if rider != null:
			tl = _tilt_prev.lerp(_tilt, Engine.get_physics_interpolation_fraction())
		else:
			# nobody on it: it lies to the ground it stands, strolls or runs on (level, its feet hung over a slope)
			var lie := _gnd.lie(self) if not _air and _near_camera() else Vector2.ZERO
			_tilt = _tilt.lerp(lie.clamp(Vector2(-TILT_MAX, -TILT_MAX), Vector2(TILT_MAX, TILT_MAX)), 1.0 - exp(-3.0 * dt))
			_tilt_prev = _tilt
			tl = _tilt
			# its hooves stand on their own ground too, standing or running to a whistle (not strolling stock or rivals: rays)
			_ik_free = not rival and not _air and not bool(_wd.get("moving", false)) and _near_camera()
			if _ik_free and _call_who == null and speed <= 0.0:
				_gnd.rest(self)
		_rig.global_transform = get_global_transform_interpolated() * Transform3D(_tilt_basis(tl), Vector3.ZERO)
	# a rider that died, was hollowed or was moved off (a respawn, travel) is no longer riding
	if rider != null and (not is_instance_valid(rider) or rider.get("riding") != self):
		_release_visual()
		rider = null
		speed = 0.0
	if rider != null:
		# ridden: drive() steps the gait on the tick; draw it at the frame's moment, as the body is
		var ph := lerpf(_phase_prev, _phase, Engine.get_physics_interpolation_fraction())
		_write(ph, dt, lerpf(_speed_prev_tick, speed, Engine.get_physics_interpolation_fraction()))
		_place_rider()
		return
	if _air or _land > 0.0:
		_vertical(dt, late.ground(global_position).y)   # left in the air (got down mid-leap): it comes down
	# standing: graze now and then, flick the head up
	_graze_t -= dt
	if _graze_t <= 0.0:
		_graze_t = randf_range(4.0, 9.0)
	var down := _graze_t > 2.0
	_head = lerpf(_head, 0.7 if down else 0.0, 1.0 - exp(-1.5 * dt))
	if speed > 0.0 and not rival and not bool(_wd.get("moving", false)) and _call_who == null:      # not wandering its paddock, not running to a whistle
		speed = move_toward(speed, 0.0, 9.0 * dt)
	# off screen it is posed twice a second (as the villagers are: NpcLife.interval), with the time since
	_pose_acc += dt
	if _near_camera() and _pose_acc >= _pose_gap():
		_write(NAN, _pose_acc)
		_pose_acc = 0.0


var _pose_acc := 0.0
var _ik_free := false                   ## a riderless horse's legs are on the ground under each hoof


func _pose_gap() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null or speed > 0.0 or _air or _land > 0.0:
		return 0.0
	var at := global_position + Vector3.UP * 1.2
	return 0.5 if cam.global_position.distance_squared_to(at) > 36.0 and not cam.is_position_in_frustum(at) else 0.0


## Posed only when the camera could see it (the rig is a skeleton, 30 bones a frame).
func _near_camera() -> bool:
	var cam := get_viewport().get_camera_3d()
	var far := float(_rig.drawn_to()) if _rig != null else 110.0      # (the fade guard pushes its drawn range out)
	return cam == null or cam.global_position.distance_squared_to(global_position) < far * far


## The rider's seat clips (the wanderer on clips) follow the horse's gait and stride phase.
func _seat_clock(v: Node3D, ph: float) -> void:
	v.set("ride_gait", _rig.gait_index(speed))
	v.set("ride_phase", fposmod(ph / TAU, 1.0))


func _write(ph := NAN, dt := 0.0, spd := -1.0) -> void:
	if _rig == null:
		return
	_rig.ik_on = rider != null or _ik_free
	if is_nan(ph):
		ph = _phase
	_rig.air = 1.0 if _air else 0.0
	_rig.vy = _vy
	_rig.gather = clampf(_gather / GATHER_T, 0.0, 1.0) if _gather > 0.0 else 0.0
	_rig.land = _land
	_rig.turn = _turn_v
	_rig.pose(ph, speed if spd < 0.0 else spd, _head, dt, _accel)
	if _seated != null and is_instance_valid(_seated):
		_seated.transform = _rig.saddle() * _seated_at


## Flat direction from the nearest boss ring's centre out through the horse.
func _away_from_ring() -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for a in get_tree().get_nodes_in_group(&"boss_arena"):
		var n := a as Node3D
		if n == null:
			continue
		var d := global_position - n.global_position
		d.y = 0.0
		if d.length() < bd:
			bd = d.length()
			best = d
	return best.normalized() if best.length() > 0.1 else -global_basis.z


func _scale() -> float:
	return float(_d.seat) / OLD_UNIT                  # the old unit (deer-built horses), for the reach and trample distances


## Hoofbeats off the gait's own footfalls (horse_rig.footfalls): which hoof, where under the body, how hard.
## Nothing sounds in the gallop's suspension because no hoof plants then. Breed heft makes the draught
## heavier and lower, the fen pony lighter. Tack and breath ride the stride; a snort marks a start and a halt.
func _hooves(dt: float) -> void:
	_snort_t -= dt
	var heft := float(_d.get("heft", 1.0))
	var gait := clampf((speed - float(_d.walk)) / maxf(float(_d.gallop) - float(_d.walk), 0.1), 0.0, 1.0)
	if _air:
		return
	if _surf_age > 0.0:
		_surf_age -= dt
	var steps: Array[int] = []
	if _rig != null:
		steps = _rig.footfalls(_phase_prev, _phase, speed)
	if not steps.is_empty():
		if _surf_age <= 0.0:
			_surf_age = TickPhase.next(_surf_age, 0.25)
			Phys.at_tick(late.read_surface)           # (its ray on the physics tick; single-threaded, at once)
	var fwd := -global_basis.z
	var side := global_basis.x
	var sc := _scale()
	for i: int in steps:
		var hind := i >= 2
		var at := global_position + fwd * (-0.8 if hind else 0.85) * sc + side * (0.16 if i % 2 == 1 else -0.16) * sc
		Foley.hoof(at, _surf, heft, gait, hind)
		if i == 0:
			_tack(at, gait, heft)
	if _prev_fast and speed < float(_d.walk) + 0.6:
		_prev_fast = false
		Foley.horse_sfx("snort", global_position + fwd * 1.2 * sc + Vector3.UP * 1.3 * sc, -10.0, pow(heft, -0.3))
	elif speed > float(_d.trot) + 0.8:
		_prev_fast = true
	if _snort_t <= 0.0:
		_snort_t = randf_range(11.0, 26.0)
		if speed < 3.0 and rider != null:
			Foley.horse_sfx("breath" if randf() < 0.5 else "snort", global_position + fwd * 1.2 * sc + Vector3.UP * 1.3 * sc, -17.0, pow(heft, -0.3))


## Once a stride (the near fore plants): bit, buckles and stirrup iron, leather at the walk, a blown breath at the gallop.
func _tack(at: Vector3, gait: float, heft: float) -> void:
	var up := at + Vector3.UP * 1.3 * _scale()
	_stride_n += 1
	var gp := pow(heft, -0.2)
	Foley.horse_sfx("jingle", up, lerpf(-27.0, -17.0, gait), gp * lerpf(0.95, 1.1, gait))
	if gait < 0.3 and _stride_n % 2 == 0:
		Foley.horse_sfx("creak", up, -26.0, gp)
	if gait > 0.7:
		Foley.horse_sfx("breath", up, -16.0, gp)


## The push-off: a grunt of effort, the hind hooves driving into the ground.
func _takeoff_sfx(k: float) -> void:
	var heft := float(_d.get("heft", 1.0))
	var up := global_position + Vector3.UP * 1.3 * _scale()
	Foley.horse_sfx("grunt", up + (-global_basis.z) * 1.0, lerpf(-16.0, -10.0, k), pow(heft, -0.3))
	var sc := _scale()
	for n in 2:
		Foley.hoof(global_position + global_basis.x * (0.16 if n == 1 else -0.16) * sc - global_basis.z * -0.8 * sc, _surf, heft, 0.5 + 0.5 * k, true)
	Foley.horse_sfx("jingle", up, -18.0, 1.0)


## Touchdown: the forehand takes it, the hindquarters a beat behind, the weight in a thump, tack jangling.
func _landing_sfx(impact: float) -> void:
	var heft := float(_d.get("heft", 1.0))
	var sc := _scale()
	var sp := Phys.try_space(self)
	if sp != null:
		_surf = Foley.surface_at(sp, global_position)  # (from a rendered frame: the surface last read on a tick)
	var g := 0.45 + 0.55 * impact
	var base := global_position
	var fwd := -global_basis.z
	var side := global_basis.x
	for n in 2:
		Foley.hoof(base + fwd * 0.85 * sc + side * (0.16 if n == 1 else -0.16) * sc, _surf, heft, g, false)
	Foley.horse_sfx("thump", base, -12.0 + 7.0 * impact + 4.0 * log(maxf(heft, 0.3)), pow(heft, -0.4))
	Foley.horse_sfx("jingle", base + Vector3.UP * 1.3 * sc, -14.0 + 3.0 * impact, 1.0)
	var hind := get_tree().create_timer(0.07, true, true)
	hind.timeout.connect(func() -> void:
		if is_inside_tree():
			for n in 2:
				Foley.hoof(global_position - global_basis.z * -0.8 * sc + global_basis.x * (0.16 if n == 1 else -0.16) * sc, _surf, heft, g, true))


func _trample(fwd: Vector3) -> void:
	for node in Move.FoeIndex.around(get_tree(), global_position, 1.6 * _scale()):     # (a tick of a gallop: not all ~400)
		var e := node as Enemy
		if e == null or not e.is_alive() or e.boss:
			continue
		var d := e.global_position - global_position
		if d.length() < 1.6 * _scale() and d.dot(fwd) > 0.0:
			var id := e.get_instance_id()
			var now := Time.get_ticks_msec()
			if now - int(_trampled.get(id, -9999)) < 1000:
				continue                                   # once a second per body: bodies fly and live
			for k: Variant in (_trampled.keys() if _trampled.size() > 16 else []):     # (30 Nov: the table only grew)
				if now - int(_trampled[k]) >= 1000:
					_trampled.erase(k)
			_trampled[id] = now
			e.take_hit(1.0, rider)
			e.shove((fwd + d.normalized()).normalized() * 9.0)


func _ground(at: Vector3) -> Vector3:
	var sp := Phys.space(self)
	if sp == null:
		return at
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 8.0, Layers.WORLD))
	return (hit.position as Vector3) if not hit.is_empty() else at + Vector3.DOWN * 60.0      # (nothing within 8 m: a drop, not ground at this height)


# --- the whistle: the horse runs to its rider -------------------------------------------------------

var _call_who: Node3D = null            ## the wanderer it is running to (null: standing)
var _call_t := 0.0                      ## seconds it has been running
var _stuck_t := 0.0                     ## seconds into the window the ground covered is measured over
var _stuck_from := Vector3.ZERO          ## where that window began
const CALL_STOP := 3.2                  ## it halts this far from the wanderer
const CALL_GIVE_UP := 45.0              ## a run longer than this ends where the old whistle did: beside the wanderer
const CALL_FAR := 320.0                 ## farther than this it is too far to hear: the whistle brings it beside her at once


## Start running to `who`. False when it cannot (ridden, or already there).
func call_to(who: Node3D) -> bool:
	if rider != null or who == null or global_position.distance_to(who.global_position) < CALL_STOP + 1.0:
		return false
	_call_who = who
	set_physics_process(true)
	_call_t = 0.0
	_stuck_t = 0.0
	_stuck_from = global_position
	at_post = false
	_gather = 0.0
	Foley.horse_sfx("snort", global_position + Vector3.UP * 1.3, -8.0, pow(float(_d.get("heft", 1.0)), -0.3))
	CueBank.play_at("whistle", who.global_position + Vector3.UP * 1.6, 0.0)           # the wanderer's two-note whistle
	CueBank.play_at("horse_nicker", global_position + Vector3.UP * 1.3, 0.0, pow(float(_d.get("heft", 1.0)), -0.3))     # and the horse answers
	return true


func calling() -> bool:
	return _call_who != null


func _stop_call() -> void:
	_call_who = null
	set_physics_process(false)
	_stuck_t = 0.0


## The run to a whistle, on the physics tick (horse_call.gd: kept out of this file, which the lint holds under 1000 lines).
func _physics_process(dt: float) -> void:
	Call.run(self, dt)
	if _call_who != null and _ik_free:
		_gnd.hooves(self)


func _arrive_beside() -> void:              # (gave up on the way: horse_call.gd)
	Call.give_up(self)


## Set down beside `who`, facing her, on ground it fits, out of view where it can be (horse_call.gd). False when none will do.
func land_beside(who: Node3D) -> bool:
	return Call.land(self, who)
