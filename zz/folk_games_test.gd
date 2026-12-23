extends Node
## The children's games (folk_roles.gd game, folk_trades.gd _romp) played out on bare numbers: a tag must let go again (the three
## stood within reach of each other as the cheer ended, tagged again on the same frame and cheered for ever; so did each town's
## pair), the runners keep off the seat logs and the market cross, and the seeker goes round the fire and not through it.
##   godot --headless --path . res://zz/folk_games_test.tscn

const Roles := preload("res://core/life/folk/folk_roles.gd")
const Trades := preload("res://core/life/folk/folk_trades.gd")
const CROSS := Rect2(-5.1, 35.3, 3.8, 3.8)      ## the steps of Hearthward's market cross

var bad := 0


## A child as the games see one: it walks straight at its goal with the actor's own easing (folk_actor.gd _move).
class Kid extends Node3D:
	var id := ""
	var goal := Vector2.ZERO
	var has_goal := false
	var speed := 1.0
	var act := "stand"
	var face := INF
	var data := {}
	var ctx := {}
	var spd := 0.0
	var _t := 0.0
	var secs := {}

	func go(to: Vector2, sp: float, ac: String) -> void:
		goal = to
		speed = sp
		act = ac
		has_goal = true

	func step(dt: float) -> void:
		_t += dt
		secs[act] = float(secs.get(act, 0.0)) + dt
		var here := Vector2(position.x, position.z)
		var d := here.distance_to(goal) if has_goal else 0.0
		spd = lerpf(spd, speed * smoothstep(0.0, 0.7, d) if d > 0.04 else 0.0, 1.0 - exp(-6.0 * dt))
		if d > 0.04:
			here = here.move_toward(goal, spd * dt)
			position = Vector3(here.x, 0.0, here.y)


func _ready() -> void:
	for hz: float in [30.0, 60.0, 144.0]:
		_green(1.0 / hz)
		_pair(1.0 / hz)
	print("folk_games_test: %s" % ("FAIL %d" % bad if bad > 0 else "PASS"))
	get_tree().quit(1 if bad > 0 else 0)


func _kid(id: String, at: Vector2) -> Kid:
	var k := Kid.new()
	k.id = id
	add_child(k)
	k.position = Vector3(at.x, 0.0, at.y)
	return k


func _green(dt: float) -> void:
	var kids: Array = []
	for i in 3:
		kids.append(_kid("kid%d" % i, Roles.ring_point(Roles.RING + Roles.TRACK * float(i), [0.0, 3.2, 4.7][i])))
	var g := {}
	var tags := 0
	var was := 0
	var near_log := INF
	var near_fire := INF
	var on_cross := 0.0
	var t := 0.0
	while t < 145.0:                                 # tag for 70 s, then hide and seek
		t += dt
		Roles.game(kids, g, dt)
		var tagging := String(g.get("mode", "tag")) == "tag" and t < 70.0
		if tagging and int(g.get("it", 0)) != was:
			was = int(g.it)
			tags += 1
		for k: Kid in kids:
			k.step(dt)
			var at := Vector2(k.position.x, k.position.z)
			if tagging:
				near_log = minf(near_log, at.distance_to(Roles.GREEN))
				on_cross += dt if CROSS.has_point(at) else 0.0
			elif k == kids[int(g.get("it", 0))] and String(g.get("stage", "")) == "search":
				near_fire = minf(near_fire, at.distance_to(Roles.GREEN))
		if t < 70.0 and t + dt >= 70.0:
			for k: Kid in kids:
				_ok(float(k.secs.get("run", 0.0)) > 35.0, "%s ran only %.0f s of 70" % [k.id, k.secs.get("run", 0.0)])
	_ok(tags >= 4 and tags <= 14, "%d tags in 70 s" % tags)
	_ok(near_log > 4.2, "a runner came %.2f m from the fire: among the seat logs" % near_log)
	_ok(on_cross == 0.0, "%.1f s on the market cross" % on_cross)
	_ok(near_fire > 1.2 and near_fire < 4.0, "the seeker came %.2f m from the middle of the fire" % near_fire)
	for k: Kid in kids:
		k.free()


func _pair(dt: float) -> void:
	var a := _kid("a", Vector2(2.4, 0.8))
	var b := _kid("b", Vector2(-2.4, 0.8))
	a.data = {"home": Vector2.ZERO, "mate": b}
	b.data = {"home": Vector2.ZERO, "mate": a}
	var t := 0.0
	while t < 90.0:
		t += dt
		for k: Kid in [a, b]:
			Trades._romp(k, k.data, dt)
			k.step(dt)
	for k: Kid in [a, b]:
		_ok(float(k.secs.get("run", 0.0)) > 40.0, "%s of a town's pair ran only %.0f s of 90" % [k.id, k.secs.get("run", 0.0)])
		_ok(float(k.secs.get("caught", 0.0)) > 1.0, "%s of a town's pair was in no tag" % k.id)
		k.free()


func _ok(cond: bool, what: String) -> void:
	if not cond:
		bad += 1
		print("FAIL ", what)
