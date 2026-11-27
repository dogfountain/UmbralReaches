extends Node
## core/world/session_state.gd: a night teardown leaves no Node / Callable static behind, and the
## Realm registries are empty. No world is built (fast):
##   godot --headless --path . res://zz/session_state_test.tscn
## Ends: SESSION STATE PASS  /  SESSION STATE FAIL n

const SessionState := preload("res://core/world/session_state.gd")
const SecretsState := preload("res://core/life/secrets/state.gd")
const Reactivity := preload("res://core/life/secrets/reactivity.gd")

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var fake := Node3D.new()
	add_child(fake)
	SecretsState.host = fake
	SecretsState.sites.append({"id": "x"})
	Reactivity._host = fake
	EnemySpawner.kind_hook = _hook
	EnemySpawner.dress_hook = _hook
	EnemySpawner.hold_for_rest = true
	WorldLanes.sites.append({"id": "x"})
	ok(SessionState.dangling().size() == 4, "dangling() sees the planted refs (%s)" % [SessionState.dangling()])
	SessionState.reset_night()
	ok(SessionState.dangling().is_empty(), "nothing dangles after reset_night (%s)" % [SessionState.dangling()])
	ok(SecretsState.sites.is_empty(), "secrets site registry empty")
	ok(not EnemySpawner.hold_for_rest, "spawner rest hold off")
	ok(WorldLanes.sites.is_empty(), "WorldLanes.sites empty")
	SessionState.reset_night()   # idempotent
	ok(SessionState.dangling().is_empty(), "second reset is a no-op")
	# a seeding starts its own seals again: the last build's kills (or another save's) must not count against guards planted anew
	EnemySpawner._seal_kills["t_seal"] = {"a": true, "b": true}
	EnemySpawner._seal_kills["t_other"] = {"a": true}
	EnemySpawner._seal_camps["t_seal"] = {"old camp": 5}
	var night := Node3D.new()
	add_child(night)
	EnemySpawner._seed(night, [{"at": Vector3(0, 0, 0), "kinds": ["wretch", "wretch"], "seal": "t_seal"}, {"at": Vector3(9, 0, 0), "kinds": ["wretch"], "seal": "t_seal"}])
	ok(not EnemySpawner._seal_kills.has("t_seal"), "a seeded seal's kills start again")
	ok(EnemySpawner._seal_kills.has("t_other"), "a seal this seeding does not guard keeps its count")
	ok(EnemySpawner.seal_total("t_seal") == 3, "a seeded seal counts this seeding's guards only (%d)" % EnemySpawner.seal_total("t_seal"))
	night.free()
	EnemySpawner._seal_kills.erase("t_other")
	EnemySpawner._seal_camps.erase("t_seal")
	# a foe put to sleep gives its attack token back (two are held at most: one asleep mid-tell kept its own for good)
	var foe := Wretch.new()
	Enemy._tokens[foe.get_instance_id()] = foe.token_pool
	foe.sleep()
	ok(not Enemy._tokens.has(foe.get_instance_id()), "a sleeping foe holds no attack token")
	foe.process_mode = Node.PROCESS_MODE_INHERIT
	foe._state = Enemy.DEAD
	foe.sleep()
	ok(foe.process_mode != Node.PROCESS_MODE_DISABLED, "a falling foe is not put to sleep (its burning away would stop)")
	foe.free()
	print("SESSION STATE %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _hook(_a: Variant = null, _b: Variant = null) -> Variant:
	return null
