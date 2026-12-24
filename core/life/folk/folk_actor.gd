extends Node3D
## One ambient person of the Realm (the folk: core/life/folk). A villager's body (the same VillagerRig, the same
## skeleton, shader and two-bone arm IK) driven by a role's script instead of a village routine: it sweeps a doorstep,
## carries water, plays tag, fiddles, keeps a watchman's round, mourns at the graves. The role (folk_roles.gd) sets
## where to go (`goal`, `speed`), which act to pose (`act`) and where to look; this node moves, turns, walks the gait,
## poses (folk_poses.gd) and smooths:
##   movement   speed eases with `1 - exp(-k dt)`, the yaw turns the same way (frame-rate independent), the legs walk the
##              villagers' heel-toe gait paced by the ground covered (no skating) and turn on the spot in steps; `go` takes them
##              somewhere by a way that is clear (folk_stage.gd way_for), and a walker stops for whoever is in front of them and,
##              if they stay there, steps round;
##   LOD        the pose is made at the villagers' distance rates (npc_life.gd interval) and eased between updates
##              (blend_from / blend_to / blend_step), so nothing steps at 12 Hz; an act change is a 0.28 s crossfade
##              (xfade_check / xfade_apply); a person who is far, off screen or beyond range sleeps (no process);
##   overlays   a wave at the wanderer, a nod to a passer-by, applied on top of any act and eased in and out.
## Built once, at start-up (the mesh is a GenCache hit or built behind the loading cover), never mid-play.
## (30 Nov, NPC-2) A body as a villager has (villager.gd): a capsule on Layers.PROPS that moves with the person, so the wanderer
## and the horse (whose rays read WORLD | PROPS) no longer walk through the folk; it is off while the person is indoors or
## hidden, so a closed door is not blocked by someone who is not there. `voice` is the person's (a shop speaks in it).

const TickPhase := preload("res://core/util/tick_phase.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
const Rig := preload("res://core/life/village/villager_rig.gd")
const Life := preload("res://core/npc/npc_life.gd")
const Poses := preload("res://core/life/folk/folk_poses.gd")
const Roles := preload("res://core/life/folk/folk_roles.gd")
const Talk := preload("res://core/life/folk/folk_talk.gd")

const GAITS := {"old": [0.26, 0.6, 0.011, 0.16], "child": [0.44, 1.05, 0.024, 0.42], "teen": [0.4, 0.95, 0.02, 0.34], "adult": [0.36, 0.88, 0.02, 0.3]}
const Voice := preload("res://core/npc/npc_voice.gd")
const Near := preload("res://core/life/village/villager_near.gd")      ## who is near a point: the named villagers, and the folk

var id := ""
var role := ""
var look := {}
var rig: Rig
var life: Life
var ctx: Dictionary = {}                  ## shared with the FolkStage: player (Vector3), eclipse (0..1), regard (0..1), alarm (bool), folk (Array of actors)
var data := {}                            ## the role's own state

# what the role asks for
var goal := Vector2.ZERO                  ## where to walk (world x, z)
var has_goal := false
var speed := 1.0                          ## top speed toward it (m/s)
var act := "stand"
var face := INF                           ## yaw to hold when standing (INF: keep it)
var look_pt := Vector3.INF                ## a world point the head follows (INF: the wanderer if near, else idle looks)
var phase := 0.0                          ## the act's own parameter (a counted second, a stroke)
var way_to := Vector2.INF                 ## the end of the trip they are on (`go`) ...
var way := PackedVector2Array()           ## ... and the points to it (empty: not told yet; the stage answers)
var _way_i := 0
var lap: Node3D                           ## something held only while mending (the net-mender's net)

# state
var _t := 0.0                             ## the person's own clock (the villagers' idle code reads it)
var speaking := false                     ## (villager_idle.gd reads these three)
var attend: Node3D = null
var _shift_x := 0.0
var act_t := 0.0                          ## seconds in the current act
var spd := 0.0                            ## smoothed ground speed
var walk_amt := 0.0
var gait := 0.0
var gait_g: Array = GAITS["adult"]
var off := 0.0                            ## the pose's root height offset
var wave_t := -1.0                        ## > 0: waving (counts down), eased by the pose
var wave_len := 2.6                       ## the wave's own length (folk_poses.gd eases in and out of it)
var nod_t := -1.0
var voice := {}                           ## the person's voice (npc_voice.gd profile; ui/shop.gd reads it through Voice.for_node)
var body: AnimatableBody3D
var wave_cd := 0.0
var shift := Vector2.ZERO                 ## the pose's sideways / forward body shift (rig space)
var gy := 0.0
var awake := false
var held := false                         ## hidden by the stage (a flee, a far stage)

var _acc := 0.0
var _last_act := ""
var _gy_t := 0.0
var _look_to := Vector2.ZERO
var _look := Vector2.ZERO
var _look_t := 0.0
var _rng := RandomNumberGenerator.new()
var _glow_side := 0


func setup(p_id: String, p_role: String, p_look: Dictionary, p_ctx: Dictionary) -> void:
	id = p_id
	role = p_role
	look = p_look
	ctx = p_ctx
	name = "Folk_" + id
	_rng.seed = hash(id)
	_t_init()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # moved every rendered frame, like the villagers
	rig = Rig.create(look) as Rig
	add_child(rig)
	voice = Voice.profile(Voice.family_of(String(look.get("sex", "m")), String(look.get("age", "adult"))), hash(id))
	body = AnimatableBody3D.new()
	body.name = "Body"
	body.sync_to_physics = false
	body.collision_layer = Layers.PROPS
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var tall: float = rig.head_top()
	cap.radius = 0.24 if tall > 1.3 else 0.18
	cap.height = tall
	cs.shape = cap
	cs.position = Vector3(0, tall * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	if role != "trader":                      # (a trader has his counter: trade_spot.gd) everyone else answers a greeting
		var talk: Variant = Talk.new()
		talk.npc = self
		add_child(talk)
	life = Life.new(hash(id))
	gait_g = GAITS.get(String(look.get("age", "adult")), GAITS["adult"])
	gait = float(absi(hash(id) >> 3) % 100) / 100.0
	Roles.init(self)
	set_awake(false)


## Godot turns processing on at READY for a script with _process, whatever set_awake(false) set before add_child: every
## person the stage built kept stepping (every fourth frame, unseen) until the stage first woke and slept it (34 at the
## spawn; Living Night costs, 21 Nov). Asleep until woken.
func _ready() -> void:
	_gy_t = TickPhase.first(self, 0.25)
	set_process(awake and not held)


func _t_init() -> void:
	_t = _rng.randf() * 10.0


## Awake: processing and visible. Asleep: nothing runs (the stage wakes people within range).
## The wanderer's position as the stage last shared it (villager_fidgets.wave reads this, as it does a villager's).
func _player_pos() -> Vector3:
	var p: Variant = ctx.get("player", Vector3.INF)
	return p if p is Vector3 else Vector3.INF


func set_awake(on: bool) -> void:
	awake = on
	var here := on and not held
	visible = here
	set_process(here)
	if here:
		add_to_group(&"street_folk")            # (the villagers step round them, and they round each other: villager_near.gd)
	elif is_in_group(&"street_folk"):
		remove_from_group(&"street_folk")
	if body != null:
		body.process_mode = Node.PROCESS_MODE_INHERIT if here else Node.PROCESS_MODE_DISABLED     # unseen (indoors, asleep, the thinned crowd): no body in the way


func hold(on: bool) -> void:
	held = on
	set_awake(awake)


## Walk to `to` (at `sp` m/s, in the act `ac`) by a way that is clear: the stage is asked for one as the trip begins and they stand
## until it answers (a few ticks). For a place, not for something that moves.
func go(to: Vector2, sp: float, ac: String) -> void:
	speed = sp
	act = ac
	if way_to == Vector2.INF or way_to.distance_squared_to(to) > 0.01:
		way_to = to
		way.clear()
		_way_i = 0
		var stage: Variant = ctx.get("stage")
		if stage != null:
			stage.ask_way(self)
		else:
			way.append(to)
	has_goal = not way.is_empty()
	if not has_goal:
		return
	var here := Vector2(global_position.x, global_position.z)
	while _way_i < way.size() - 1 and here.distance_to(way[_way_i]) < 0.3:
		_way_i += 1
	goal = way[_way_i]


var _far_acc := 0.0                ## frame time saved up while stepping every fourth frame (past 55 m)


func _process(dt: float) -> void:
	# past 55 m a person is a few pixels: the routine steps every fourth frame with the time saved up, as a villager's
	# does (30 a second at 120 fps; a walker moves 4 cm a step)
	var cam := get_viewport().get_camera_3d()
	var far := cam != null and cam.global_position.distance_squared_to(global_position) > 3025.0
	if far:
		_far_acc += dt
		if (Engine.get_process_frames() + get_instance_id()) % 4 != 0:
			return
		dt = _far_acc
	_far_acc = 0.0
	dt = minf(dt, 0.15 if far else 0.1)
	_t += dt
	act_t += dt
	Roles.tick(self, dt)
	if act != _last_act:
		_last_act = act
		act_t = 0.0
		_still_t = 0.0
		_things()
	_move(dt)
	_ground(dt)
	_overlays(dt)
	_still_t = 0.0 if spd > 0.15 else _still_t + dt
	var iv := Life.interval(cam, global_position, spd > 0.15)
	if iv < 0.0:
		if _still_t > SETTLE_T:
			return
		iv = 0.2                                # (past the freeze a pose is held: first the legs come home and the new act is taken up)
	_acc += dt
	if _acc >= iv:
		life.blend_from(rig)
		# the pose's maths reads the body's transform from here (folk_poses.gd pose_calc), so it can run on the worker
		# pool with the frame's other jobs (core/util/frame_jobs.gd); its writes, the crossfade and the easing follow it
		_gx = global_transform
		_gry = global_rotation.y
		_pose_dt = _acc
		_pose_iv = iv
		_pose_key = act + ("+w" if wave_t > 0.0 else "")
		_acc = 0.0
		if _pfj == null or not is_instance_valid(_pfj):
			_pfj = FrameJobs.of(self) as FrameJobs
		if _pfj != null and _pcalc.is_null():
			_pcalc = _pose_calc
			_pput = _pose_put
		if _pfj == null or not _pfj.add(_pcalc, _pput, 10):      # (a whole pose: ten rigs' easing)
			_pose_calc()
			_pose_put()
	else:
		life.blend_step(rig, _acc)


## What they hold, by the act: nothing in the hands of one who sits or kneels (a porter's sack hung through his shin at the fire),
## the net only while it is mended, the iron in the tongs only at the anvil.
func _things() -> void:
	if lap != null:
		lap.visible = act == "mend"
	var down := act in ["sit_talk", "mourn", "mend"]
	if rig.model != null:
		for grip: Node3D in rig.model._grip:
			if grip != null:
				grip.visible = not down
	if rig.glow != null:
		rig.glow.visible = act == "hammer" if String(look.get("l", "")) == "tongs" else not down


const SETTLE_T := 1.5                      ## how long after the last step or change of act a far person is still posed
var _still_t := 0.0
const FrameJobs := preload("res://core/util/frame_jobs.gd")
var _gx := Transform3D.IDENTITY            ## the body's global transform for this pose (gaze, the sparks)
var _gry := 0.0                            ## and its global yaw (the feet's turn on the spot)
var _rig_pos := Vector3.ZERO               ## the pose's root offset (folk_poses.gd writes it in pose_put)
var _fx: Array = []                        ## chips and sparks the pose struck: [world point, id] (folk_more.gd strike_fx)
var _pose_dt := 0.0
var _pose_iv := 0.0
var _pose_key := ""
var _pfj: FrameJobs
var _pcalc := Callable()
var _pput := Callable()


func _pose_calc() -> void:
	Poses.pose_calc(self, _pose_dt)


func _pose_put() -> void:
	Poses.pose_put(self)
	life.xfade_check(rig, _pose_key, 0.28)
	life.xfade_apply(rig, _pose_dt)
	life.blend_to(rig, _pose_iv * 1.08)


## Walk toward the goal: speed, yaw and the gait all ease with dt.
func _move(dt: float) -> void:
	var here := Vector2(global_position.x, global_position.z)
	var want := 0.0
	var dir := Vector2.ZERO
	if has_goal and not _on_way():
		way_to = Vector2.INF                   # (led off somewhere else: the next trip asks for its way from where they are by then)
	if has_goal:
		var to := (goal if _side == Vector2.INF else _side) - here
		var d := to.length()
		if d > 0.04:
			dir = to / d
			want = speed * (1.0 if _side == Vector2.INF and _on_way() and _way_i < way.size() - 1 else smoothstep(0.0, 0.7, d))      # (he slows for the end of his way, not at its turns)
		if _side != Vector2.INF:
			_side_t -= dt
			if d < 0.15 or _side_t <= 0.0:
				_side = Vector2.INF
		if want > 0.0 and _stopped(here, dir, dt):
			want = 0.0
	spd = lerpf(spd, want, 1.0 - exp(-6.0 * dt))
	if spd < 0.02 and want == 0.0:
		spd = 0.0
	_step_xz = Vector2.INF
	if spd > 0.0 and dir != Vector2.ZERO:
		here += dir * minf(spd * dt, ((goal if _side == Vector2.INF else _side) - here).length())
		_step_xz = here                        # written with the ground's height in _ground: one transform write a frame
	var yaw_goal := rotation.y
	if spd > 0.25 and dir != Vector2.ZERO:
		yaw_goal = atan2(-dir.x, -dir.y)
	elif face != INF:
		yaw_goal = face
	var rot := rotation
	var nr := Vector3(rot.x, lerp_angle(rot.y, yaw_goal, 1.0 - exp(-(7.0 if spd > 0.25 else 4.0) * dt)), rot.z)
	if nr != rot:                              # (as stored, float32) a body standing still is not re-sent down its tree
		rotation = nr
	walk_amt = move_toward(walk_amt, 1.0 if spd > 0.2 else 0.0, dt * 2.5)
	if walk_amt > 0.05:
		if rig.scale.x != _stride_sx:          # the stride is the rig's own constant (its bones and scale)
			_stride_sx = rig.scale.x
			_stride = Life.calib_stride(rig, float(gait_g[0]), float(gait_g[1]), float(gait_g[2]) * rig.k)
		gait = fposmod(gait + spd * dt / (_stride * maxf(walk_amt, 0.35)), 1.0)


const ROOM := 0.9                          ## someone this near ahead stops a walker ...
const PATIENCE := 1.0                      ## ... who after this long (s) steps round them
var _look_ahead_t := 0.0
var _in_way := Vector2.INF                 ## who stands in front (their place), looked for five times a second
var _wait_t := 0.0
var _side := Vector2.INF                   ## a step aside under way
var _side_t := 0.0


func _on_way() -> bool:
	return not way.is_empty() and goal == way[_way_i]


## Is someone in the way? A walker stops for them, and steps round if they stay. Not on the last metre of a trip (a seat beside a
## neighbour, a door others go in at), and one who runs (the children's games, a street in flight) minds only the wanderer.
func _stopped(here: Vector2, dir: Vector2, dt: float) -> bool:
	_look_ahead_t -= dt
	if _look_ahead_t <= 0.0:
		_look_ahead_t = TickPhase.next(_look_ahead_t, 0.2)
		_in_way = _ahead(here, dir)
	if _in_way == Vector2.INF:
		_wait_t = 0.0
		return false
	_wait_t += dt
	if _wait_t > PATIENCE:
		_wait_t = 0.0
		Phys.at_tick(_step_round)
	return true


func _ahead(here: Vector2, dir: Vector2) -> Vector2:
	if here.distance_to(way_to if _on_way() else goal) < 1.1:
		return Vector2.INF
	var pp: Vector3 = ctx.get("player", Vector3.INF)
	if pp != Vector3.INF and _faces(Vector2(pp.x, pp.z) - here, dir):
		return Vector2(pp.x, pp.z)
	if act == "run":
		return Vector2.INF
	for v: Node3D in (Near.of(get_tree()) as Near).near(get_tree(), global_position, ROOM):
		if v != self and v.get("hidden") != true and _faces(Vector2(v.global_position.x, v.global_position.z) - here, dir):
			return Vector2(v.global_position.x, v.global_position.z)
	return Vector2.INF


static func _faces(to: Vector2, dir: Vector2) -> bool:
	return to.length_squared() < ROOM * ROOM and to.normalized().dot(dir) > 0.5


## A step to the side the other is not on (dead ahead, each to their own right), if there is room for it: not into a wall.
func _step_round() -> void:
	var sp := Phys.space(self)
	if sp == null or _in_way == Vector2.INF:
		return
	var here := Vector2(global_position.x, global_position.z)
	var dir := (goal - here).normalized()
	var right := Vector2(-dir.y, dir.x)
	if right.dot(_in_way - here) > 0.15:
		right = -right
	var chest := global_position + Vector3.UP * 0.6
	for s: Vector2 in [right, -right]:
		var to := s * 0.7 + dir * 0.3
		var q := PhysicsRayQueryParameters3D.create(chest, chest + Vector3(to.x, 0.0, to.y) * 1.4, Layers.WORLD | Layers.PROPS)
		q.exclude = [body.get_rid()]
		if sp.intersect_ray(q).is_empty():
			_side = here + to
			_side_t = 1.5
			_in_way = Vector2.INF
			return


var _step_xz := Vector2.INF                ## this frame's walked position (INF: it did not move)
var _stride := 1.0
var _stride_sx := NAN


## The ground under the person, four times a second, eased (no step at a slope's break).
func _ground(dt: float) -> void:
	_gy_t -= dt
	var gp := global_position
	if _gy_t <= 0.0:
		_gy_t = TickPhase.next(_gy_t, 0.25)
		if _step_xz != Vector2.INF:            # the ray reads where the walk took him
			gp = Vector3(_step_xz.x, gp.y, _step_xz.y)
			global_position = gp
			_step_xz = Vector2.INF
		Phys.at_tick(_ground_ray)              # on the physics tick (physics on its own thread); single-threaded, at once
	var ny := lerpf(gp.y, gy, 1.0 - exp(-10.0 * dt))
	if _step_xz != Vector2.INF:
		global_position = Vector3(_step_xz.x, ny, _step_xz.y)
	elif Vector3(gp.x, ny, gp.z) != gp:        # (as stored, float32) settled on the ground: nothing sent
		global_position.y = ny


func _ground_ray() -> void:
	var sp := Phys.space(self)
	if sp == null:
		return
	var p := global_position
	# from 1.2 m over the feet (a run up a steep bank between reads), not 3 m: a ceiling, an upper floor or an eave under 3 m
	# was read as the ground, each read started higher, and people climbed onto the Keg's roof (1 Dec, gale_hwA; PROBLEMS.md)
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 1.2, p.z), Vector3(p.x, p.y - 6.0, p.z), Layers.WORLD))
	if not hit.is_empty():
		gy = (hit.position as Vector3).y
	else:
		gy = maxf(gy, RL.height_at(p.x, p.z))    # a miss (1 Dec audit 17): sunk under the land he comes back up to it, else the last good ground


## A wave at the wanderer and a nod to a passer-by count down here; the stage decides when they begin.
func _overlays(dt: float) -> void:
	wave_cd = maxf(0.0, wave_cd - dt)
	if wave_t > 0.0:
		wave_t = maxf(0.0, wave_t - dt)
	if nod_t > 0.0:
		nod_t = maxf(0.0, nod_t - dt)


func start_wave(secs := 2.6) -> void:
	wave_t = secs
	wave_len = secs
	wave_cd = 50.0 + _rng.randf() * 40.0


func start_nod() -> void:
	nod_t = 1.1


## The head's target (yaw, pitch in head space), eased, with the wanderer drawing the eye when near and in front.
## Part of the pose (folk_poses.gd): it reads the body's transform as taken for the pose (_gx), not the node.
func gaze(dt: float) -> Vector2:
	var tgt := look_pt
	var me := _gx.origin
	if tgt == Vector3.INF:
		var pp: Vector3 = ctx.get("player", Vector3.INF)
		if pp != Vector3.INF and pp.distance_to(me) < 6.0 and (pp - me).normalized().dot(-_gx.basis.z) > -0.2:
			tgt = pp + Vector3.UP * 1.5
	if tgt != Vector3.INF:
		var m := _gx.affine_inverse() * tgt
		var hc: Vector3 = rig.hc
		var d := m / Rig.SCALE - hc
		var yw := clampf(atan2(-d.x, -d.z), -1.1, 1.1)
		var pt := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.5, 0.45)
		_look_to = Vector2(yw, -pt)
	else:
		_look_t -= dt
		if _look_t <= 0.0:
			_look_t = _rng.randf_range(2.0, 5.0)
			_look_to = Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.1, 0.15)) if _rng.randf() < 0.6 else Vector2.ZERO
	_look = life.gaze(_look_to, dt, 3.0)
	return _look
