extends RefCounted
## The pack (moved out of enemy.gd, 14 Dec: the audit's fixes took it past its line budget): a bell that wakes the
## camp, a fall that makes the survivors regroup, a pull that brings the whole camp, a leash that resets it.
## Statics on Enemy, which keeps thin forwarders. Load by path (no class_name).


## A Tollman's bell (or anything else that raises the dark): every one of ours within `r` of `at`
## wakes, comes for the wanderer and hunts past its leash for a while. Returns how many answered.
static func toll(tree: SceneTree, at: Vector3, r: float, by: Node = null) -> int:
	var n := 0
	for node in tree.get_nodes_in_group(Groups.ENEMY):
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
	for node in e.get_tree().get_nodes_in_group(Groups.ENEMY):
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
	for node in e.get_tree().get_nodes_in_group(Groups.ENEMY):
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
static func pull(e: Enemy) -> void:
	if e.has_meta(&"rare_id"):
		return
	for node in e.get_tree().get_nodes_in_group(Groups.ENEMY):
		var en := node as Enemy
		if en == null or en == e or en.boss or en._evading or en._state != Enemy.IDLE or en.home == Vector3.ZERO or en.has_meta(&"rare_id"):
			continue
		if en.home.distance_squared_to(e.home) < Enemy.PACK_LINK * Enemy.PACK_LINK and en.process_mode != Node.PROCESS_MODE_DISABLED:
			en._hunt_t = maxf(en._hunt_t, e._hunt_t)     # shot from afar: the whole camp hunts the shooter
			en.alerted(e)


## `e` evades (walks home): its packmates out of the fight with it reset too (one still at your throat fights on).
static func reset_with(e: Enemy) -> void:
	for node in e.get_tree().get_nodes_in_group(Groups.ENEMY):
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
