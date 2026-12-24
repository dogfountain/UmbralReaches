extends Node3D
## Breakable props (core/world/reactive/breakables.gd): a blow takes the crate that stands in it, its body and its picture with it, throws
## its boards, and leaves the one beside it. World-free.
##   godot --headless --path . res://zz/breakables_test.tscn
const Breakables := preload("res://core/world/reactive/breakables.gd")
const PropSolids := preload("res://core/world/realm/prop_solids.gd")
const WreckFire := preload("res://core/world/reactive/wreck_fire.gd")
const Slam := preload("res://core/enemy/enemy_slam.gd")
const Afflict := preload("res://core/skills/afflict.gd")
const Phys := preload("res://core/util/phys.gd")
const SiteProps := preload("res://core/world/realm/site_props.gd")
var fails := 0


func _ready() -> void:
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	cs.position.y = -0.5
	floor_b.add_child(cs)
	add_child(floor_b)
	_run.call_deferred()


func _run() -> void:
	var xfs := [Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), Transform3D(Basis(Vector3.UP, 0.6), Vector3(5, 0, 0)), Transform3D(Basis.IDENTITY, Vector3(5.2, 0, 1.4))]
	var parts := SiteProps.parts("crate")
	var body := PropSolids.add_file(self, "crate", parts, xfs, "Solid_crate")
	var drawn: Array[MultiMeshInstance3D] = []
	for pd: Dictionary in parts:
		var mmi := OssKit.multimesh(pd.mesh, xfs, pd.mat, true)
		add_child(mmi)
		Breakables.draws(body, "crate", mmi)
		drawn.append(mmi)
	_check("the crate is one that breaks", body != null and body.has_meta(&"drawn") and not drawn.is_empty())
	for i in 3:
		await get_tree().physics_frame
	Breakables.strike(self, Vector3(4.2, 0.5, 0.0), 1.2, 7.0)
	for i in 6:
		await get_tree().physics_frame
	# (headless keeps no instance transforms: the picture's index is the shape's, which is what is asked here)
	var broken := range(body.get_child_count()).filter(func(k: int) -> bool: return body.get_child(k).has_meta("broken"))
	var per := int(body.get_meta("per", 1))
	_check("the second of the three breaks", broken.size() == per and broken.all(func(k: int) -> bool: return floori(float(k) / per) == 1), str(broken))
	await Phys.window(get_tree())
	_check("and out of the way", _standing(Vector3(5, 0.4, 0)) == 0)
	_check("the one out of it stands", _standing(Vector3(0, 0.4, 0)) == 1)
	var up := (Breakables._pool as Array).filter(func(r: Array) -> bool: return (r[0] as RigidBody3D).visible)
	_check("its boards fly", up.size() == 6, str(up.size()))
	for i in 150:
		await get_tree().physics_frame
	_check("and come to lie on the ground", up.all(func(r: Array) -> bool: return absf((r[0] as Node3D).global_position.y) < 0.4), str(up.map(func(r: Array) -> float: return snappedf((r[0] as Node3D).global_position.y, 0.01))))
	Breakables.strike(self, Vector3(4.2, 0.5, 0.0), 1.2, 7.0)
	await get_tree().physics_frame
	# beside a prop whose mesh is all faces (a market stall's), each a hit of its own
	var stall := StaticBody3D.new()
	stall.collision_layer = Layers.SOLID
	var ball := SphereMesh.new()
	ball.radius = 0.7
	ball.height = 1.4
	var cs := CollisionShape3D.new()
	cs.shape = ball.create_trimesh_shape()
	stall.add_child(cs)
	add_child(stall)
	stall.global_position = Vector3(5.2 + 0.9, 0.7, 1.4)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Breakables.strike(self, Vector3(5.2 + 0.9, 0.6, 1.4), 1.3, 7.0)
	for i in 6:
		await get_tree().physics_frame
	_check("one beside a stall breaks too", body.get_child(2 * per).has_meta("broken"))
	await _fire(body)
	print("breakables_test: ", "FAIL %d" % fails if fails > 0 else "PASS")
	get_tree().quit(fails)


## The first crate, broken by fire: it burns where it lay, a foe in it takes light, and it goes out.
func _fire(body: StaticBody3D) -> void:
	_check("wood broken without fire does not burn", WreckFire._pool.all(func(f: Node3D) -> bool: return not f.visible))
	var foe := (load("res://core/enemy/wretch.gd") as GDScript).new() as Enemy
	add_child(foe)
	foe.global_position = Vector3(0.7, 0.05, 0.4)
	foe.home = foe.global_position
	Breakables.strike(self, Vector3(-0.3, 0.5, 0.0), 0.9, 6.0, Vector3.ZERO, true)
	for i in 40:
		await get_tree().physics_frame
	var lit := WreckFire._pool.filter(func(f: Node3D) -> bool: return f.visible)
	_check("a crate broken by fire burns", body.get_child(0).has_meta("broken") and lit.size() == 1 and (lit[0] as Node3D).global_position.length() < 0.6, str(lit.size()))
	_check("a foe in it takes light", Afflict.is_burning(foe))
	_check("and one thrown across it would", Slam.fires.size() == 1)
	foe.queue_free()
	var peak := (lit[0]._light as OmniLight3D).light_energy if not lit.is_empty() else 0.0
	_check("it gives a small light", peak > 0.8 and peak < 3.0, "%.2f" % peak)
	for i in int((WreckFire.LIFE + 0.5) * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
	_check("and it goes out", WreckFire._pool.all(func(f: Node3D) -> bool: return not f.visible) and Slam.fires.is_empty())
	# five in a row, a metre apart: it is passed on twice
	var row := range(5).map(func(i: int) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(float(i), 0.0, -10.0)))
	var line := PropSolids.add_file(self, "crate", SiteProps.parts("crate"), row, "Solid_row")
	for pd: Dictionary in SiteProps.parts("crate"):
		var mmi := OssKit.multimesh(pd.mesh, row, pd.mat, true)
		add_child(mmi)
		Breakables.draws(line, "crate", mmi)
	var per := int(line.get_meta("per", 1))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Breakables.strike(self, Vector3(-0.5, 0.5, -10.0), 0.4, 6.0, Vector3.ZERO, true)
	var gone := func() -> int: return range(5).filter(func(i: int) -> bool: return line.get_child(i * per).has_meta("broken")).size()
	for i in 60:
		await get_tree().physics_frame
	_check("at first only the one that was struck burns", gone.call() == 1, str(gone.call()))
	for i in int((WreckFire.LIFE * 2.0) * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
	_check("then what stands against it, twice and no more", gone.call() == 1 + WreckFire.STEPS, str(gone.call()))


func _standing(at: Vector3) -> int:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, Vector3(at.x, 0.05, at.z), Layers.SOLID)      # (its shape is its boards: only a ray from outside meets them)
	return 0 if get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 1


func _check(what: String, ok: bool, extra := "") -> void:
	print("BREAK ", "ok   " if ok else "FAIL ", what, "" if extra == "" else " (%s)" % extra)
	if not ok:
		fails += 1
