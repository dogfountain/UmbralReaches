extends Node3D
## Thrown bodies (core/enemy/enemy_slam.gd): hard into a wall a foe bounces off and reels, softly it does not, into another foe it
## carries the blow on, and a ring that throws them all at once throws none at another. World-free.
##   godot --headless --path . res://zz/foe_slam_test.tscn
const Slam := preload("res://core/enemy/enemy_slam.gd")
const Afflict := preload("res://core/skills/afflict.gd")
var fails := 0


func _ready() -> void:
	_box(Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	_box(Vector3(0.6, 4, 20), Vector3(3.0, 2, 0))
	_run.call_deferred()


func _run() -> void:
	await _frames(4)
	var a := await _foe("res://core/enemy/wretch.gd", Vector3(1.9, 0.05, 0))
	a.shove(Vector3(9.0, 0, 0) * a.mass)
	var back := false
	for i in 14:
		await _frames(1)
		back = back or a._knock.x < -0.05
	_check("thrown at a wall it comes back off it", back)
	_check("and reels", a._stagger_cd > 0.0)
	a.queue_free()
	var b := await _foe("res://core/enemy/wretch.gd", Vector3(1.9, 0.05, 4))
	b.shove(Vector3(3.2, 0, 0) * b.mass)
	await _frames(20)
	_check("a light push into the wall leaves it standing", b._stagger_cd <= 0.0)
	b.queue_free()
	var c := await _foe("res://core/enemy/wretch.gd", Vector3(-8, 0.05, 0))
	var d := await _foe("res://core/enemy/wretch.gd", Vector3(-6.6, 0.05, 0))
	var from := d.global_position.x
	c.shove(Vector3(9.0, 0, 0) * c.mass)
	await _frames(25)
	_check("into another foe it takes it along", d.global_position.x - from > 0.5, "%.2f m" % (d.global_position.x - from))
	c.queue_free()
	d.queue_free()
	var ring: Array[Enemy] = []
	for x: float in [-6.8, -6.0, -5.2]:
		ring.append(await _foe("res://core/enemy/wretch.gd", Vector3(x, 0.05, -8)))
	for e in ring:
		e.shove((Vector3(-6.0, 0, -8) - e.global_position + Vector3(0.01, 0, 0)).normalized() * 9.0 * e.mass)
	await _frames(12)
	_check("pulled in together none is thrown at another", ring.all(func(e: Enemy) -> bool: return e._stagger_cd <= 0.0))
	var hot := await _foe("res://core/enemy/wretch.gd", Vector3(20.0, 0.05, 6.0))
	Slam.fires.append(Vector3(20.0, 0.0, 4.0))
	hot.shove(Vector3(0, 0, -11.0) * hot.mass)
	await _frames(24)
	_check("thrown across a cooking fire it takes light", Afflict.is_burning(hot), "z %.1f" % hot.global_position.z)
	Slam.fires.clear()
	print("foe_slam_test: ", "FAIL %d" % fails if fails > 0 else "PASS")
	get_tree().quit(fails)


func _foe(path: String, at: Vector3) -> Enemy:
	var e := (load(path) as GDScript).new() as Enemy
	add_child(e)
	e.global_position = at
	await _frames(3)
	return e


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	add_child(body)
	body.global_position = at


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(what: String, ok: bool, extra := "") -> void:
	print("SLAM ", "ok   " if ok else "FAIL ", what, "" if extra == "" else " (%s)" % extra)
	if not ok:
		fails += 1
