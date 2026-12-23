extends RefCounted
## How a foe finds its way (out of enemy.gd, as enemy_pack.gd): round the wall between it and what it hunts, home when it is
## leashed, along the stops of its patrol, and off whatever it is pressed against. All but `unstick` and `hop` run at think rate.
## Statics on Enemy, which keeps thin forwarders. Load by path (no class_name).

const StepUp := preload("res://core/enemy/step_up.gd")
const NEAR := 3.0                 ## this close with nothing between them it walks straight in: no path, no wall-following
const HIP := 0.9                  ## m: a wall is felt for at this height, then at KNEE (over what StepUp climbs)
const KNEE := 0.5
const ROUND := [0.45, 0.9, 1.35, 1.8, 2.3]     ## rad off the straight line looked along for a way round
const STUCK_AFTER := 0.22         ## s without covering ground before it steps aside
const STUCK_CLEAR := 0.6          ## m from where it stuck: it is off it
const HOP_AGAIN := 3.0
const HOP_SLOW := 0.5             ## slowed past this (rooted, frozen, pinned) nothing leaves the ground
const DROP := 2.6                 ## a fall deeper than this ahead is a lip a chasing foe will not walk off
const DEEP := 0.8                 ## water deeper than this over the floor ahead is not waded into (a foe's waist)
const LOOK := 0.9                 ## how far ahead the ground is felt for at a walk (a charge looks further: it takes longer to stop)
const FELT := [false, Vector3.ZERO, -1000]


## Chasing with a wall, fence or rock across the straight line: follow its face round, one way (the
## way the player leans, kept until the line is clear: no dithering at a post).
## Think rate only (10 Hz): a handful of rays per chasing enemy. The stuck nudge is the last resort when boxed in.
## Sets `_detour` (the way round, zero: straight on) and `_walled` (it stands at a wall with you just behind it: no blow
## through the stone, it goes round).
static func detour(e: Enemy) -> void:
	if e.crawler and e._ballistic:
		return                                   # mid-hop: the way it took off on stands until it lands
	e._detour = Vector3.ZERO
	var goal := e._goal_node()
	var near := e._dist < maxf(NEAR, e.strike_range + 1.2)
	e._walled = near and goal != null and not e.boss and not e._on_threat and not e._strike_clear(goal)
	if e._state != Enemy.CHASE or goal == null or e._dist == INF or (e._dist < NEAR and not e._walled) or not e.is_on_floor():
		e._detour_side = 0.0
		if e._nav != null:
			e._nav.reset()
		return
	var space := e.get_world_3d().direct_space_state
	# the baked mesh when the straight line is walled or progress has stopped (NavAssist); else the
	# local wall-following below. (14 Dec: code audit) the goal is what _to points at: a ward-foe pathed to
	# the wanderer while it walked at the ward, so its corners and its balked leash read the wrong line.
	var corner := nav_point(e, false, goal.global_position, not e._waiting)
	if corner != Vector3.INF:
		var cd := corner - e.global_position
		cd.y = 0.0
		if cd.length_squared() > 0.01:
			e._detour = cd.normalized()
			e._detour_side = 0.0
			return
	var to := e._to / maxf(e._dist, 0.01)
	var from := e.global_position + Vector3.UP * HIP
	# while going round, the whole line to the player must be clear before it turns back in (a short
	# look clears as soon as it steps off the face, and it turned back into the wall and dithered)
	var look := e._dist if e._walled else minf(e._dist - 1.0, 8.0 if e._detour_side != 0.0 else 2.8)
	var hit := probe(e, space, from, to, look)
	if hit.is_empty():                            # a crate, a headstone, a low wall under the first ray: it pressed at it, hopping
		from.y -= HIP - KNEE
		hit = probe(e, space, from, to, look)
	e._detour_mem = maxf(0.0, e._detour_mem - 1.0 / e.think_hz)
	if hit.is_empty():
		if e._detour_mem <= 0.0:
			e._detour_side = 0.0
		return
	e._detour_mem = 2.0
	# round it one way, kept until the line is clear: the clear bearing nearest the straight one (along the face while the wall
	# is there, back in as soon as its end is passed: along the face alone it walked on past the end of a wall for good)
	if e._detour_side == 0.0:
		var n: Vector3 = hit.normal
		var along := Vector3(n.z, 0.0, -n.x)
		var lean := along.dot(to)
		var way := along * (signf(lean) if absf(lean) > 0.35 else (1.0 if (e.get_instance_id() & 1) == 0 else -1.0))
		e._detour_side = 1.0 if to.cross(way).y >= 0.0 else -1.0
	for sd: float in [e._detour_side, -e._detour_side]:
		for turn: float in ROUND:
			var d := to.rotated(Vector3.UP, turn * sd)
			if probe(e, space, from, d, 1.6).is_empty():
				e._detour = d
				e._detour_side = sd
				return
	# boxed in (a corner): the stuck nudge and its hop take over


## The next path corner to `goal` when flat steering is blocked or stalled, else Vector3.INF. `home_leg`
## picks the walk-home state (and a patrol's) over the chase one; `pace` the share of its walk it goes at. Think rate only.
static func nav_point(e: Enemy, home_leg: bool, goal: Vector3, moving: bool, pace := 1.0) -> Vector3:
	if not NavAssist.ready():
		return Vector3.INF
	var nav := e._nav_home if home_leg else e._nav
	if nav == null:
		nav = NavAssist.new()
		if home_leg:
			e._nav_home = nav
		else:
			e._nav = nav
			nav.gives_up = not e.boss
	var at := e.global_position
	var space := e.get_world_3d().direct_space_state
	var dt := 1.0 / e.think_hz
	nav.watch(at, dt, e.walk_speed * e.slow_mult * pace, moving)
	var up := Vector3.UP * 1.2
	var blocked := NavAssist.line_blocked(space, at + up, goal + up, e.get_rid())
	var corner := nav.next_point(at, goal, blocked, dt)
	if corner != Vector3.INF:
		# a corner that lies the way the goal does (the mesh's path is cut into short collinear steps) adds
		# nothing to flat steering, and flat steering keeps the local wall-following's side memory. Only a
		# real bend steers: that is where the straight line fails.
		var to_goal := Vector2(goal.x - at.x, goal.z - at.z)
		var to_corner := Vector2(corner.x - at.x, corner.z - at.z)
		if to_goal.length_squared() < 0.01 or to_corner.length_squared() < 0.01 or to_goal.normalized().dot(to_corner.normalized()) > 0.94:
			return Vector3.INF
		# an inner corner: the first 2 m towards it must be open too (a wall that grew since the bake lies
		# across the mesh's path; stopping short of the corner, which hugs a static wall by the agent radius)
		var d := corner - at
		d.y = 0.0
		var reach := minf(d.length() - 0.8, 2.0)
		if reach > 0.3 and NavAssist.line_blocked(space, at + up, at + up + d.normalized() * reach, e.get_rid()):
			return Vector3.INF
	return corner


## The first wall within `reach` along `dir` at `from`'s height, or {} (a slope underfoot is not a wall).
static func probe(e: Enemy, space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	if reach <= 0.2:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, Layers.WORLD | Layers.PROPS)
	q.exclude = [e.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.6:
		return {}
	return hit


## Toward `at`, flat, round walls when the straight line is walled (the walk home, a patrol's leg).
static func toward(e: Enemy, at: Vector3, pace := 1.0) -> Vector3:
	var go := at - e.global_position
	go.y = 0.0
	if go.length() > 3.0:
		var corner := nav_point(e, true, at, true, pace)
		if corner != Vector3.INF:
			go = corner - e.global_position
			go.y = 0.0
	elif e._nav_home != null:
		e._nav_home.reset()
	return go.normalized() if go.length_squared() > 0.0001 else Vector3.ZERO


## `d` metres to go: has it gone EVADE_MAX seconds without getting a metre nearer? A slow walk home is not a stuck one
## (a Husk kited 39 m from its camp walks 20 s).
static func _no_headway(e: Enemy, d: float) -> bool:
	if d < e._evade_near - 1.0:
		e._evade_near = d
		e._evade_t = 0.0
	return e._evade_t > Enemy.EVADE_MAX


const LOOK_AFTER := 0.9           ## s it stands and looks after him before it turns for home: the giving up is seen


## Walking home, nothing else, until it stands there; boxed in, or kept out by a light, it slips home through the dark. Met on
## the way by him, near, in plain sight and well inside its own ground, it turns on him again (it walked past as if he were air).
static func evade(e: Enemy) -> void:
	var back := e.home - e.global_position
	back.y = 0.0
	var d := back.length()
	var stuck := _no_headway(e, d)
	if e._p != null and not e._on_threat:
		if e._state_t < LOOK_AFTER and e._dist < e.chase_range * 2.5:
			e._wish = Vector3.ZERO
			e._face_dir = e._to
			return
		if e._state_t > 2.0 and d > 1.5 and d < e.hunt_leash * 0.6 and e._dist < e.chase_range * 0.5 \
				and absf(e._p.global_position.y - e.global_position.y) < Enemy.STRIKE_DY \
				and not LightGrid.is_lit(e._p.global_position, e._wardproof()) and e._strike_clear(e._p):
			e._end_evade()
			e._set_state(Enemy.CHASE)
			return
	if d >= 0.9 and not stuck:
		e._wish = toward(e, e.home)
		e._face_dir = e._wish
		return
	if d >= 0.9:
		SpellFx.rift_out(e.global_position)
		e.global_position = e.home + Vector3.UP * 0.05
		e.velocity = Vector3.ZERO
		e.reset_physics_interpolation()
		SpellFx.rift_in(e.home)
	e._end_evade()


## A slow beat between its patrol points (rares, roaming packs), with a pause at each. A stop it gets no nearer to (a ruin
## or a pond the leg crosses, with no way round) is passed over for the next.
static func patrol(e: Enemy) -> void:
	var tgt := e.patrol[e._patrol_i % e.patrol.size()]
	var d := Vector2(tgt.x - e.global_position.x, tgt.z - e.global_position.z).length()
	e._evade_t += 1.0 / e.think_hz
	if d < 0.8:
		e._wish = Vector3.ZERO
		e._patrol_wait += 1.0 / e.think_hz
		if e._patrol_wait >= 2.5:
			_next_stop(e)
		return
	if _no_headway(e, d):
		_next_stop(e)
		return
	var pace := 0.45 if e.patrol_speed <= 0.0 else clampf(e.patrol_speed / maxf(e.walk_speed, 0.1), 0.1, 1.0)
	e._face_dir = toward(e, tgt, pace)
	e._wish = e._face_dir * pace
	if e.roam:
		e.home = e.global_position


static func _next_stop(e: Enemy) -> void:
	e._patrol_wait = 0.0
	e._patrol_i = (e._patrol_i + 1) % e.patrol.size()
	e._evade_near = INF
	e._evade_t = 0.0


## `steer`, or a step aside when it covers no ground: pressed to a wall, a fence, a crate for STUCK_AFTER s it goes one way
## then the other, with one hop every HOP_AGAIN s if it is chasing (EN-14: it hopped 3 a second), until it stands STUCK_CLEAR m
## from where it stuck. A lip it was stopped at is no wall: it waits there (a nudge hopped it over the edge). Every tick.
static func unstick(e: Enemy, steer: Vector3, delta: float) -> Vector3:
	var held := e.is_on_floor() or e.get_real_velocity().length_squared() < 0.04      # (or wedged between two steep faces)
	if e._stuck_t <= STUCK_AFTER and (e._at_lip or not held or e.slow_mult < 0.2 or Vector2(e.velocity.x, e.velocity.z).length_squared() >= 0.08):
		e._stuck_t = 0.0
		return steer
	if e._stuck_t <= 0.0:
		e._stuck_at = e.global_position
	e._stuck_t += delta
	if e._stuck_t <= STUCK_AFTER:
		return steer
	if Vector2(e.global_position.x - e._stuck_at.x, e.global_position.z - e._stuck_at.z).length() > STUCK_CLEAR:
		e._stuck_t = 0.0
		return steer
	var side := Vector3(-e._wish.z, 0.0, e._wish.x)
	if int(e._stuck_t * 3.0) % 2 == 1:
		side = -side
	if e._state == Enemy.CHASE and held and not e.crawler and not e._at_lip and e._hop_cd <= 0.0:
		e.velocity.y = 2.2
		e._hop_cd = HOP_AGAIN
	return (e._wish * 0.4 + side).normalized() * steer.length()


## A crawler's skittering hop along its way: ballistic, momentum kept in the air, shorter the more it is slowed and none past
## HOP_SLOW. Never off a lip or into deep water (it walks up to it, as the rest do). True when it left the ground.
static func hop(e: Enemy) -> bool:
	if e._hop_cd > 0.0 or e._dist <= 1.6 or e.slow_mult < HOP_SLOW or not e.is_on_floor():
		return false
	var far := e._dist - 0.9 if e._detour == Vector3.ZERO else 2.2       # going round a wall: short hops, corner to corner
	var reach := minf(far, e.hop_len) * e.slow_mult
	var land := LightGrid.outside(e.global_position + e._wish * reach, Enemy.LIGHT_MARGIN, e._wardproof())
	if not e.boss and falls_away(e, land, e.global_position.distance_to(land)):
		e._hop_cd = 0.3
		return false
	e.launch_at(land, 0.28 if e.mass < 0.6 else 0.55)
	e._hop_cd = 0.75
	return true


## (30 Nov: audit EN-14) A chase had no ground sense: a foe walked off any lip after the wanderer. True when the ground `want`
## (m/s) runs onto falls away: the caller stops there. One ray every fourth physics frame while it holds its course, one at once
## when it turns. In the air the last answer stands (a foe stopped at a lip and knocked or nudged off its feet drifted over it).
static func lip(e: Enemy, want: Vector3) -> bool:
	var flat := Vector3(want.x, 0.0, want.z)
	var speed := flat.length()
	if speed < 0.5:
		return false
	var dir := flat / speed
	var felt: Array = e.get_meta(&"lip", FELT)       # [falls away, the way it was felt, the physics frame]
	var frame := Engine.get_physics_frames()
	if not e.is_on_floor():
		return bool(felt[0]) and frame - int(felt[2]) < 40 and dir.dot(felt[1] as Vector3) > 0.0
	if frame - int(felt[2]) < 4 and dir.dot(felt[1] as Vector3) > 0.9:
		return bool(felt[0])
	var ahead := LOOK + maxf(0.0, speed - 5.0) * 0.12
	var bad := falls_away(e, e.global_position + dir * ahead, ahead)
	e.set_meta(&"lip", [bad, dir, frame])
	return bad


## No footing at `at` for the body: a fall of more than DROP, no floor at all, the rift's lava (RealmLayout.LAVA_Y), or water
## deeper than DEEP and deeper than where it stands (one already in the water may still walk out of it). `climb`: how far
## off `at` is: the ground may rise on the way as steeply as it can walk (felt for from too low, a bank uphill read as a drop).
static func falls_away(e: Enemy, at: Vector3, climb := LOOK) -> bool:
	var here := e.global_position
	var from := Vector3(at.x, here.y + 0.5 + climb * 1.05, at.z)
	var q := PhysicsRayQueryParameters3D.create(from, Vector3(at.x, here.y - DROP, at.z), Layers.WORLD)
	q.exclude = [e.get_rid()]
	var hit := e.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var ground := hit.position as Vector3
	if in_lava(ground) and not in_lava(here):
		return true
	var deep := StepUp.water_depth(ground)
	return deep > DEEP and deep > StepUp.water_depth(here) + 0.05


## At the rift's lava (the Ossuary's pit and the Well lie lower: not lava).
static func in_lava(at: Vector3) -> bool:
	return at.y < RealmLayout.LAVA_Y + 0.6 and not RealmLayout.in_ossuary(at)
