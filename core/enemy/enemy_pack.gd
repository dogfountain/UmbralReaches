extends RefCounted
## The pack (moved out of enemy.gd, 14 Dec: the audit's fixes took it past its line budget): a bell that wakes the
## camp, a fall that makes the survivors regroup, a pull that brings the whole camp, a leash that resets it; and whose turn
## it is to strike, when a blow may land beside the others', how a camp fights and what it has learnt of him.
## Statics on Enemy, which keeps thin forwarders. Load by path (no class_name). All of it at think rate or at an event.

const FoeIndex := preload("res://core/enemy/foe_index.gd")

## How a camp fights, the same camp always the same way, its neighbour likely another: [m added to its waiting ring, times its
## breath between blows, times its feints, times how wide it comes in]. Tells and damage are never touched.
const MANNERS := [
	[0.0, 1.0, 1.0, 1.0],         ## steady (also every great one, named foe and hunter)
	[0.0, 0.8, 1.0, 0.4],         ## headlong: straight in, close, little breath
	[1.1, 1.25, 1.5, 1.0],        ## wary: a wide ring, long looks, false starts
	[0.4, 1.0, 1.0, 1.4],         ## wolves: wide round both your sides
]
const WIDEST := 1.05              ## rad off the straight line, at most: past it a foe goes round and round and comes no nearer
static var _how := 0              ## during a pull: the camp's manner, and the side the next one comes in on (0: no pull running)
static var _side := 0.0


## A Tollman's bell (or anything else that raises the dark): every one of ours within `r` of `at`
## wakes, comes for the wanderer and hunts past its leash for a while. Returns how many answered.
static func toll(tree: SceneTree, at: Vector3, r: float, by: Node = null) -> int:
	var n := 0
	for node in FoeIndex.around(tree, at, r):
		var en := node as Enemy
		if en == null or en == by or not en.is_alive() or en.boss or en._evading or en.global_position.distance_to(at) > r:
			continue
		en.wake()
		en._calm_t = 0.0
		en._hunt_t = maxf(en._hunt_t, 14.0)
		en._rally_t = maxf(en._rally_t, 6.0)
		if en._state == Enemy.IDLE:
			en._set_state(Enemy.CHASE)
		n += 1
	return n


## A packmate (`e`) fell within 14 m: the survivors take note.
static func tell_fallen(e: Enemy) -> void:
	for node in FoeIndex.around(e.get_tree(), e.global_position, 14.0):
		var en := node as Enemy
		if en != null and en != e and en.is_alive() and not en.boss and en.global_position.distance_squared_to(e.global_position) < 196.0:
			en._ally_fell()


## Two falls in a few seconds (each counts 1, draining at 0.12/s) and `e` pulls back to the pack's middle, on the far
## side from you, faces you there for Enemy.REGROUP seconds, then comes again rallied. Not the hunters of a tide, the
## named, the guardians, a swarm or one already hurt into fleeing. True when it regrouped and is the one to howl it.
static func ally_fell(e: Enemy) -> bool:
	e._fallen += 1.0
	if e._fallen < 1.9 or e._regrouped or e._state != Enemy.CHASE or e._flee_t > 0.0 or e.role == &"swarm" or e._p == null \
			or e._dist > 14.0 or e.has_meta(&"enc_hunter") or e.has_meta(&"elite_id") or e.has_meta(&"guardian_id"):
		return false
	var c := Vector3.ZERO
	var n := 0
	for node in FoeIndex.around(e.get_tree(), e.global_position, 14.0):
		var en := node as Enemy
		if en != null and en.is_alive() and not en.boss and en.global_position.distance_squared_to(e.global_position) < 196.0:
			c += en.global_position
			n += 1
	if n < 2:
		return false                              # nobody to regroup with: it fights on
	c /= float(n)
	var away := c - e._p.global_position
	away.y = 0.0
	e._regroup_at = c + (away.normalized() * 3.5 if away.length() > 0.1 else Vector3.ZERO)
	e._regrouped = true
	e._regroup_t = Enemy.REGROUP
	e._combo_left = 0
	e._release_token()
	var now := Time.get_ticks_msec()
	for a: Array in Enemy._alarms:
		if now - int(a[1]) < 3000 and (a[0] as Vector3).distance_to(e.global_position) < Enemy.ALARM_R:
			return false
	Enemy._push_alarm(e.global_position, now)     # one of them howls the regroup
	return true


## A pull is the whole camp: packmates whose home is within PACK_LINK of `e`'s come too. A named rare is met alone: its round may
## take it (and its home) past a camp or another of them, and one blow brought both.
## The first to see him comes straight in; the rest come in to its left and right by turns, flankers widest. (alerted() pulls the
## mates' own mates in turn, inside this call: they take the camp's manner and the next side.)
static func pull(e: Enemy) -> void:
	if e.has_meta(&"rare_id"):
		return
	var first := _side == 0.0
	if first:
		_side = 1.0 if randf() < 0.5 else -1.0
		_how = 0
		if not e.has_meta(&"elite_id") and not e.has_meta(&"guardian_id"):
			_how = posmod(hash(Vector2i(floori(e.home.x / Enemy.PACK_LINK), floori(e.home.z / Enemy.PACK_LINK))), MANNERS.size())
		e._manner = _how
	for node in FoeIndex.around(e.get_tree(), e.home, Enemy.PACK_LINK):
		var en := node as Enemy
		if en == null or en == e or en.boss or en._evading or en._state != Enemy.IDLE or en.home == Vector3.ZERO or en.has_meta(&"rare_id"):
			continue
		if en.home.distance_squared_to(e.home) < Enemy.PACK_LINK * Enemy.PACK_LINK and en.process_mode != Node.PROCESS_MODE_DISABLED:
			en._hunt_t = maxf(en._hunt_t, e._hunt_t)     # shot from afar: the whole camp hunts the shooter
			if first:
				e._flank = 0.15
			en._manner = _how
			en._flank = _side * minf((0.75 if en.role == &"flanker" else 0.35) * float(MANNERS[_how][3]), WIDEST)
			_side = -_side
			en.alerted(e)
	if first:
		_side = 0.0


## `e` evades (walks home): its packmates out of the fight with it reset too (one still at your throat fights on).
static func reset_with(e: Enemy) -> void:
	for node in FoeIndex.around(e.get_tree(), e.global_position, Enemy.ALARM_R):      # (every foe awake, wherever it is)
		var en := node as Enemy
		if en == null or en == e or en.boss or en._evading or not en.is_alive() or en.home == Vector3.ZERO:
			continue
		if en._state == Enemy.IDLE or en.home.distance_squared_to(e.home) >= Enemy.PACK_LINK * Enemy.PACK_LINK \
				or not en._leashed() or en._hunt_t > 0.0:
			continue
		# its own _dist is refreshed at think rate (10 Hz), so a leader evading between two of a mate's thinks saw
		# the mate still "near" a wanderer who had long gone, and the mate hunted on alone (the packmate test). Measure now.
		en._cache_player()
		if en._dist > en.chase_range:
			en._set_state(Enemy.IDLE)            # its _set_state starts its own evade


# --- whose turn it is -----------------------------------------------------------------------------

const TURN_LOST := 4.0            ## s in the queue with no blow struck (held off by a crate, say): it goes to the back

## Stands `e` in the queue for its pool's turns and says whether the next free one is its. The longest waiting goes first, and
## one he cannot see waits three times as long, so a pack comes at him from the front while it can. Before, every turn that
## came free drew the whole ring in at once and all but one fell back again.
static func claim(e: Enemy) -> bool:
	if e.boss or e._dist > e._wait_ring() + 1.2:
		e._claim = 0.0
		return true                               # (nobody's turn is asked for out here: see Enemy._think)
	var free := e.pool_max - e._held(e.token_pool)
	if e._on_threat or e._atk_cd > 0.0 or e._walled or e._at_lip or e.slow_mult < 0.5:
		e._claim = 0.0                            # cannot take one now: it holds nobody up
		return free > 0
	if e._claim <= 0.0 or e._claim > TURN_LOST:
		e._claim = randf_range(0.01, 0.2)
	else:
		e._claim += (1.0 if in_view(e) else 0.35) / e.think_hz
	return e._queued < free


static func in_view(e: Enemy) -> bool:
	var cam := e.get_viewport().get_camera_3d()
	return cam == null or cam.is_position_in_frustum(e.global_position + Vector3.UP * (e.hp_bar_y * 0.5))


## A rake he cannot see coming rears up this much longer (its red fills as slowly): the coin at the screen's edge can be answered.
const UNSEEN := 1.35
static func slack(e: Enemy) -> float:
	return 1.0 if e.boss or e._on_threat or in_view(e) else UNSEEN


# --- when a blow may land -------------------------------------------------------------------------

## The blows of different foes land together (one roll passes both) or far enough apart to roll twice, never in between: a second
## rake 0.5 s after the first met him at the end of the only roll he had, whichever he chose to dodge. For what must be dodged
## (rakes, pounces, slams, charges, darts, a thrown rib); a swarm's nibbles, spit and pools are for walking out of.
const TOGETHER := 0.2
const APART := 0.85               ## Player.ROLL_TIME + ROLL_CD
static var _blows := {}           ## foe's id -> the times its told blows land (Player.now()); its own count for nothing against it


## May a blow of `e`'s land `secs` from now, beside those already told?
static func room(e: Enemy, secs: float) -> bool:
	if e.role == &"swarm" or e._on_threat or e._p == null:
		return true
	var now := e._p.now()
	for id: int in _blows.keys():
		var lands: PackedFloat32Array = _blows[id]
		var last := lands[lands.size() - 1]
		if last < now - APART or last > now + 8.0:      # done with, or of another night (his clock starts anew with him)
			_blows.erase(id)
		elif id != e.get_instance_id():
			for t in lands:
				var gap := absf(t - now - secs)
				if gap > TOGETHER and gap < APART:
					return false
	return true


static func book(e: Enemy, secs: PackedFloat32Array) -> void:
	if e.role == &"swarm" or e._on_threat or e._p == null:
		return
	for i in secs.size():
		secs[i] += e._p.now()
	_blows[e.get_instance_id()] = secs


## A rake begins: it and the chain it opens are told, as many of the chain as the others' blows leave room for.
static func book_rake(e: Enemy) -> void:
	var lands := PackedFloat32Array([e._cur_windup + Enemy.STRIKE_AT])
	for k in e._combo_left:
		var next := lands[k] + 0.21 + e.combo_windup + Enemy.STRIKE_AT      # (0.21: the rest of the strike and half a think, Enemy._think)
		if not e.boss and not room(e, next):
			e._combo_left = k
			break
		lands.append(next)
	book(e, lands)


# --- what they learn of him -----------------------------------------------------------------------

## How often of late a rake was rolled, stepped or parried, and how often it fell short of him (0..1 each, the last five or so
## count). One who dodges every tell on sight sees more false starts; one who always steps back sees more chains, which follow
## him. A blow that lands unlearns both: whoever is struggling is let alone.
static var _dodges := 0.0
static var _gives := 0.0


static func saw(dodged: bool, short: bool) -> void:
	_dodges = lerpf(_dodges, 1.0 if dodged else 0.0, 0.2)
	_gives = lerpf(_gives, 1.0 if short else 0.0, 0.2)


## Does this rake open with a false start? Only where the blow that follows it has room too (0.35: Enemy's FEINT, half a think over).
static func feints(e: Enemy) -> bool:
	var c := e.feint_chance
	if not e.boss:
		c = maxf(c, minf(c * (1.0 + _dodges) * float(MANNERS[e._manner][2]), 0.45))
	var lands := 0.35 + e.windup_time * slack(e) + Enemy.STRIKE_AT
	if c <= 0.0 or e._feinted or randf() >= c or not (e.boss or room(e, lands)):
		return false
	book(e, PackedFloat32Array([lands]))
	return true


static func chains(e: Enemy) -> bool:
	var c := e.combo_chance
	if not e.boss:
		c = maxf(c, minf(c * (1.0 + _gives), 0.75))
	return e.combo_max > 0 and randf() < c


# --- the ring -------------------------------------------------------------------------------------

## His front as the pack reads it. It follows the view only once he has turned FRONT_HOLD from it, at a pace they can walk: the
## ring read the camera itself, and a flick of it sent everyone waiting scuttling round him.
const FRONT_HOLD := 0.7
const FRONT_TURN := 1.2           ## rad/s
static var _front := 0.0
static var _front_at := -10.0


static func front(e: Enemy, goal: Node3D) -> Vector3:
	if goal != e._p:
		return e._goal_fwd(goal)
	var yaw := e._p.view_yaw()
	var dt := e._p.now() - _front_at
	if dt < 0.0 or dt > 2.0:
		_front = yaw                              # a new fight
	elif dt > 0.0:
		var off := angle_difference(_front, yaw)
		_front += signf(off) * minf(maxf(absf(off) - FRONT_HOLD, 0.0), FRONT_TURN * dt)
	_front_at = e._p.now()
	return Basis(Vector3.UP, _front) * Vector3.FORWARD
