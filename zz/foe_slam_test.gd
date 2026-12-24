extends Node3D
## Thrown bodies (core/enemy/enemy_slam.gd): hard into a wall a foe bounces off and reels, softly it does not, into another foe it
## carries the blow on, and a ring that throws them all at once throws none at another. Off a height it is hurt by the drop, more the
## longer it is, and in the rift's lava it is gone, what it carried left at the edge. World-free.
##   godot --headless --path . res://zz/foe_slam_test.tscn
const Slam := preload("res://core/enemy/enemy_slam.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const Combo := preload("res://core/skills/combo.gd")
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
	hot.set_meta(&"hurled", Time.get_ticks_msec() + 60000)
	var named := int(Combo.count.get("HURL", 0))
	hot.shove(Vector3(0, 0, -11.0) * hot.mass)
	await _frames(24)
	_check("thrown across a cooking fire it takes light", Afflict.is_burning(hot), "z %.1f" % hot.global_position.z)
	_check("and the throw is named, once", int(Combo.count.get("HURL", 0)) == named + 1 and not hot.has_meta(&"hurled"))
	Slam.fires.clear()
	for t: Array in [[2.0, "a drop of 2 m leaves it whole"], [6.5, "one of 6.5 m hurts it and leaves it reeling"], [12.0, "one of 12 m kills it"]]:
		var top := float(t[0])
		var z := 14.0 + top * 2.0
		_box(Vector3(5, top, 5), Vector3(-20.0, top * 0.5, z))
		var f := await _foe("res://core/enemy/wretch.gd", Vector3(-18.2, top + 0.05, z))
		f.shove(Vector3(11.0, 0, 0) * f.mass)
		await _frames(110)
		var hp := f.hp if is_instance_valid(f) else 0.0
		var hurt := hp < 6.0
		_check(String(t[1]), [not hurt, hurt and hp > 0.0, hp <= 0.0][[2.0, 6.5, 12.0].find(top)], "%.1f of 6" % hp)
		if is_instance_valid(f):
			f.queue_free()
	var edge := RealmLayout.LAVA_Y + 4.0
	_box(Vector3(5, 1, 5), Vector3(300.0, edge - 0.5, 300.0))
	var l := await _foe("res://core/enemy/wretch.gd", Vector3(301.8, edge + 0.05, 300.0))
	l.home = Vector3(300.0, edge, 300.0)
	l.shove(Vector3(11.0, 0, 0) * l.mass)
	await _frames(50)
	_check("thrown into the lava it is gone", not is_instance_valid(l) or not l.is_alive())
	_check("and what it carried lies at the edge", is_instance_valid(l) and absf((l.get_meta(&"loot_at", Vector3.ZERO) as Vector3).y - edge) < 0.3, str(l.get_meta(&"loot_at", null)) if is_instance_valid(l) else "")
	# a marked blow of one of theirs spares nobody but its maker
	for t: Array in [["slam", false, true], ["blast", true, true], ["acid", false, false]]:
		var z := 30.0 + 7.0 * float(["slam", "blast", "acid"].find(t[0]))
		var maker := await _foe("res://core/enemy/husk.gd", Vector3(-30.0, 0.05, z))
		var near := await _foe("res://core/enemy/wretch.gd", Vector3(-28.8, 0.05, z))
		var hp0 := near.hp
		var mk0 := maker.hp
		var x0 := near.global_position.x
		Enemy.AttackKit.zone(maker, Vector3(-30.0, 0.05, z), 0.2, 5.0, {"radius": 2.4, "fx": t[0], "fire": t[1], "bound": false})
		await _frames(40)
		var hurt := near.hp < hp0
		_check("a pack's own %s %s" % [t[0], "lands on the one beside it" if t[2] else "leaves the one beside it be"], hurt == bool(t[2]), "%.1f of %.1f, moved %.1f m" % [near.hp, hp0, near.global_position.x - x0])
		if t[1]:
			_check("and sets it alight", Afflict.is_burning(near))
		_check("its maker is not hurt by it (%s)" % t[0], is_equal_approx(maker.hp, mk0))
		maker.queue_free()
		near.queue_free()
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
