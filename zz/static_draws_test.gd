extends Node
## core/world/static_draws.gd: still geometry is drawn by bare instances under a holder on its parent and its nodes go,
## and what must stay a node stays (a mesh a script holds, a grouped one, one under a scripted part, one looked up by name); the
## flora's batches answer the detail changes as Draw proxies; a holder follows its parent's visibility and transform; a
## still looping particle system loses its per-frame notifications (core/world/particle_still.gd). No world is built (fast):
##   godot --headless --path . res://zz/static_draws_test.tscn
## Ends: STATIC DRAWS PASS  /  STATIC DRAWS FAIL n

const Emit := preload("res://core/world/realm/flora_emit.gd")
const ParticleStill := preload("res://core/world/particle_still.gd")

var fails := 0
var keep: Array = []                    ## what this test holds on purpose (a script's variable: it must stay a node)


func ok(cond: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		fails += 1


func _mesh_node(nm: String, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = BoxMesh.new()
	mi.material_override = StandardMaterial3D.new()
	parent.add_child(mi)
	return mi


func _ready() -> void:
	var world := Node3D.new()
	world.name = "World"
	add_child(world)
	var part := Node3D.new()
	part.name = "PartA"
	world.add_child(part)
	var row := Node3D.new()
	row.name = "Row"
	part.add_child(row)
	var box := Node3D.new()
	box.name = "Box"
	row.add_child(box)
	box.position = Vector3(3, 0, 4)
	var crate := _mesh_node("Crate", box)
	crate.position = Vector3(1, 2, 0)
	crate.visibility_range_end = 50.0
	crate.visibility_range_end_margin = 8.0
	crate.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate.layers = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = 3
	var pebbles := MultiMeshInstance3D.new()
	pebbles.name = "Pebbles"
	pebbles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pebbles.multimesh = mm
	box.add_child(pebbles)
	var held := _mesh_node("Held", row)
	keep.append(held)
	var grouped := _mesh_node("Grouped", row)
	grouped.add_to_group(&"quest_prop")
	var named := _mesh_node("FenWater", row)
	var scripted := Node3D.new()
	scripted.name = "Scripted"
	scripted.set_script(load("res://zz/static_draws_host.gd"))
	world.add_child(scripted)
	var under := _mesh_node("UnderScript", scripted)
	# the flora: one chunk, one batch with its detail meta; the chunk is left empty and goes
	var flora := Node3D.new()
	flora.name = "RealmFlora"
	world.add_child(flora)
	var chunk := Node3D.new()
	chunk.name = "Chunk_0_0"
	flora.add_child(chunk)
	chunk.position = Vector3(12, 0, 12)
	var fmm := MultiMesh.new()
	fmm.transform_format = MultiMesh.TRANSFORM_3D
	fmm.use_colors = true
	fmm.mesh = BoxMesh.new()
	fmm.instance_count = 10
	var grass := MultiMeshInstance3D.new()
	grass.name = "Flora_grass_s"
	grass.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	grass.multimesh = fmm
	grass.set_meta(&"flora", ["grass", "s", false, 30.0, 10, 0])
	grass.visibility_range_end = 30.0
	chunk.add_child(grass)
	# ids, not objects: what this test's own variables hold would be "held"
	var w_crate: WeakRef = weakref(crate)
	var w_pebbles: WeakRef = weakref(pebbles)
	var w_box: WeakRef = weakref(box)
	var w_chunk: WeakRef = weakref(chunk)
	var w_held: WeakRef = weakref(held)
	var w_grouped: WeakRef = weakref(grouped)
	var w_named: WeakRef = weakref(named)
	var w_under: WeakRef = weakref(under)
	crate = null
	pebbles = null
	box = null
	chunk = null
	grass = null
	held = null
	grouped = null
	named = null
	under = null
	await get_tree().process_frame
	var res: Vector3i = await StaticDraws.convert_world(world)
	print("STATIC DRAWS converted %s" % res)
	ok(w_crate.get_ref() == null and w_pebbles.get_ref() == null, "the still mesh and MultiMesh are freed")
	ok(w_box.get_ref() != null, "their container stays (the holder hangs on it: it moves and hides them as before)")
	ok(w_held.get_ref() != null, "a mesh a script holds stays a node")
	ok(w_grouped.get_ref() != null, "a grouped mesh stays a node")
	ok(w_named.get_ref() != null, "a mesh looked up by name in play stays a node")
	ok(w_under.get_ref() != null, "a mesh under a scripted part stays a node")
	var h := part.get_node_or_null("Row/Box/Draws") as StaticDraws
	ok(h != null, "the holder hangs on the parent they had (Box)")
	if h != null:
		ok(h.draws.size() == 2, "the holder draws both (%d)" % h.draws.size())
		var c: StaticDraws.Draw = null
		for d in h.draws:
			if d.name == &"Crate":
				c = d
		ok(c != null and c.rid.is_valid(), "the crate is a live instance")
		if c != null:
			ok(c.global_transform.origin.is_equal_approx(Vector3(4, 2, 4)), "its place is kept (%s)" % c.global_transform.origin)
			ok(c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and c.layers == 5, "its shadow and layers are kept")
			ok(c.visibility_range_end >= 50.0 and c.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,
				"its range and fade are kept (%.1f)" % c.visibility_range_end)
			part.visible = false
			ok(not c.is_visible_in_tree(), "hiding the part hides the instance")
			part.visible = true
			ok(c.is_visible_in_tree(), "showing the part shows it again")
			(h.get_parent() as Node3D).position += Vector3(0, 1, 0)
			ok(c.global_transform.origin.is_equal_approx(Vector3(4, 3, 4)), "moving its container moves it (%s)" % c.global_transform.origin)
		var recs := h.sweep_records()
		ok(recs.size() == 2 and recs[0].has("mesh"), "the pipeline sweep gets a record each")
	ok(w_chunk.get_ref() == null, "the emptied flora chunk is freed")
	var fd := StaticDraws.draws_in(flora, "Flora_*")
	ok(fd.size() == 1, "the flora batch is a Draw under the woods (%d)" % fd.size())
	if fd.size() == 1:
		var g: StaticDraws.Draw = fd[0]
		ok(g.global_transform.origin.is_equal_approx(Vector3(12, 0, 12)), "at its chunk's origin")
		Emit.detail_one(g, 2, 0.5, 0.5)
		ok(g.multimesh.visible_instance_count == 5, "the detail level thins it through the proxy (%d)" % g.multimesh.visible_instance_count)
		ok(is_equal_approx(g.visibility_range_end, 15.0), "and draws it nearer (%.1f)" % g.visibility_range_end)
	# the still particles: a looping system in the scenery stops its per-frame notifications; one under a moving body and
	# a one-shot keep theirs
	var spot := Node3D.new()
	spot.name = "Spot"
	world.add_child(spot)
	var gp := GPUParticles3D.new()
	spot.add_child(gp)
	gp.emitting = true
	var body := CharacterBody3D.new()
	world.add_child(body)
	var carried := GPUParticles3D.new()
	body.add_child(carried)
	var once := GPUParticles3D.new()
	once.one_shot = true
	spot.add_child(once)
	await get_tree().process_frame
	ok(gp.is_processing_internal(), "a looping system processes before (%s)" % gp.is_processing_internal())
	var n := ParticleStill.apply(world)
	ok(n == 1, "one system stilled (%d)" % n)
	ok(not gp.is_processing_internal() and not gp.is_physics_processing_internal(), "the scenery's system has no per-frame notifications")
	ok(gp.emitting, "it still emits")
	ok(carried.is_processing_internal() or carried.is_physics_processing_internal(), "one a body carries keeps them")
	part.queue_free()
	await get_tree().process_frame
	print("STATIC DRAWS %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)
