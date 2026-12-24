extends Node3D
## Hard blows on the ground (core/world/reactive/blows.gd): a wide strike is felt round it, a shoulder is not; what hangs near swings
## out away from the blow, never snaps, and comes to rest; the trample field gets the blow's widening stamp and gives it back. World-free.
##   godot --headless --path . res://zz/blows_test.tscn
const Blows := preload("res://core/world/reactive/blows.gd")
const Breakables := preload("res://core/world/reactive/breakables.gd")
const Reactive := preload("res://core/world/reactive/reactive_world.gd")
const RL := preload("res://core/world/realm/realm_land.gd")
var fails := 0


func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 3, 6)
	_run.call_deferred()


func _run() -> void:
	var n := Blows.count
	Breakables.strike(self, Vector3(0, 0.5, 0), 0.75, 8.0, Vector3.FORWARD)
	_check("a shoulder through a crate is no blow on the ground", Blows.count == n)
	# a lantern to the east of the blow, one far off, one to the north
	var east := Sway.hang(self, Vector3(2.5, 2.5, 0), 0.7, 0.02, 2.4)
	var north := Sway.hang(self, Vector3(0, 2.5, -2.5), 0.0, 0.02, 2.4)
	var far := Sway.hang(self, Vector3(30, 2.5, 0), 0.0, 0.02, 2.4)
	var flag := Sway.flag(self, Vector3(-3, 3, 0), 0.0, "cloth_red", Vector2(1.4, 0.7))
	for i in 3:
		await get_tree().process_frame
	Breakables.strike(self, Vector3(0, 0.5, 0), 3.0, 7.0)
	_check("a wide strike is", Blows.count == n + 1 and absf(Blows.reach[n % Blows.N] - 4.35) < 0.01)
	var out_e := 0.0
	var out_n := 0.0
	var out_far := 0.0
	var step := 0.0
	var last := _low(east)
	var last_f := flag.basis.get_euler().y
	var step_f := 0.0
	var t := 0.0
	while t < 1.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var e := _low(east)
		step = maxf(step, e.distance_to(last) / maxf(dt, 0.004))
		last = e
		var f := flag.basis.get_euler().y
		step_f = maxf(step_f, absf(f - last_f) / maxf(dt, 0.004))
		last_f = f
		if absf(e.x) > absf(out_e):
			out_e = e.x
		var no := _low(north)
		if absf(no.z) > absf(out_n):
			out_n = no.z
		out_far = maxf(out_far, Vector2(_low(far).x, _low(far).z).length())
	_check("the lantern east of it swings east (%.2f) and not wildly" % out_e, out_e > 0.08 and out_e < 0.45)
	_check("the one north of it swings north (%.2f)" % out_n, out_n < -0.08 and out_n > -0.45)
	_check("the one thirty metres off does not stir (%.3f)" % out_far, out_far < 0.06)
	_check("nothing snaps: %.1f m/s at the lantern's foot, the flag turns %.1f rad/s" % [step, step_f], step < 3.0 and step_f < 4.0)
	t = 0.0
	while t < 12.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check("it comes to rest", not east._kicked and not north._kicked)
	await _trees()
	await _field()
	print("BLOWS TEST ", "OK" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)


## A trunk by the blow lets leaves fall; a blow at a shoulder's width, or one just after, does not ask again.
func _trees() -> void:
	var b := StaticBody3D.new()
	b.name = "FloraBody"
	b.collision_layer = Layers.WORLD
	for x: float in [40.0, 44.0]:
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.25
		cap.height = 6.0
		cs.shape = cap
		cs.position = Vector3(x, 3.0, 0.0)
		b.add_child(cs)
	add_child(b)
	for i in 3:
		await get_tree().physics_frame
	var before := _bursts()
	Breakables.strike(self, Vector3(42.0, 0.4, 0.5), 2.4, 7.0)
	Breakables.strike(self, Vector3(42.0, 0.4, 0.5), 2.4, 7.0)
	for i in 3:
		await get_tree().physics_frame
	_check("the two trees by a great blow let leaves fall, once (%d)" % (_bursts() - before), _bursts() - before == 2)
	b.queue_free()


func _bursts() -> int:
	return get_tree().root.find_children("*", "GPUParticles3D", true, false).filter(func(p: Node) -> bool: return (p as GPUParticles3D).emitting).size()


## The trample field's stamps: the front widens to the blow's reach and the stamp is given back.
func _field() -> void:
	var r: Node = Reactive.new()
	add_child(r)
	r.set_process(false)
	var p := Vector3(0, RL.height_at(0.0, 0.0), 0)
	Blows.reset()
	Blows.add(p, 4.0, 1.0)
	var slot := -1
	var wide: Array[float] = []
	for i in 40:
		r.call("_blows", 0.0167, p + Vector3(0, 2, 5))
		for s in 16:
			if (r.sim.prm[s] as Vector4).y > 0.0:
				slot = s
				wide.append((r.sim.prm[s] as Vector4).x)
	var grows := true
	for i in range(1, wide.size()):
		grows = grows and wide[i] >= wide[i - 1]
	_check("the grass goes down in a widening ring (%.2f to %.2f m in %d frames, stamp %d)" % [wide.front(), wide.back(), wide.size(), slot],
		slot >= 13 and grows and wide.size() > 15 and wide.size() < 30 and absf(wide[-1] - 4.0) < 0.01)
	_check("and the stamp is given back", (r.sim.prm[slot] as Vector4).y == 0.0)
	Blows.add(p + Vector3.UP * 30.0, 4.0, 1.0)
	r.call("_blows", 0.0167, p + Vector3(0, 32, 5))
	var any := false
	for s in 16:
		any = any or (r.sim.prm[s] as Vector4).y > 0.0
	_check("a blow on a tower's top leaves the meadow alone", not any)
	# what falls into water leaves a ring there, what flies over it does not
	RL._water.resize(RL.GNX * RL.GNZ)             # (the sheet's cells are laid with the land: here, everywhere the ground is low enough)
	RL._water.fill(1)
	var wet := Vector3.INF
	for x in range(-560, 560, 7):
		for z in range(-240, 580, 7):
			if wet == Vector3.INF and RL.in_water(x, z) and RL.in_water(x + 0.4, z):
				wet = Vector3(x, RL.water_y_at(x, z), z)
	Blows.drops.clear()
	Blows.crossing(wet + Vector3(0, 0.6, 0), wet + Vector3(0.2, 0.2, 0), 1.0)
	_check("a bolt over the water leaves it alone", Blows.drops.is_empty())
	Blows.crossing(wet + Vector3(0, 0.3, 0), wet + Vector3(0.2, -0.2, 0), 1.0)
	_check("one that falls into it is seen where it crossed (%s %s)" % [wet, Blows.drops], Blows.drops.size() == 1 and absf(Blows.drops[0].x - wet.x - 0.12) < 0.02)
	var rung: int = r.rings.added
	r.call("_blows", 0.0167, wet + Vector3(0, 2, 5))
	_check("and the water rings there, once", r.rings.added == rung + 1 and Blows.drops.is_empty())
	RL._water.clear()
	r.queue_free()
	await get_tree().process_frame


func _low(s: Node3D) -> Vector3:
	return s.global_basis * Vector3(0, -1, 0)


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
