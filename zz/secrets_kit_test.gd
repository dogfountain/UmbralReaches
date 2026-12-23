extends Node
## The secrets' shared kit (core/life/secrets/kit.gd, touch.gd). No world is built (fast):
##   godot --headless --path . res://zz/secrets_kit_test.tscn
## - a tree cleared for a site goes whole: its picture, every capsule of its own roots and limbs, its entry in the tree list; the
##   tree beside it keeps all of its own (they were switched off by where each capsule stood);
## - a touch with nothing to say lets go of the key, so the writing beside a looted chest can be read.

const Kit := preload("res://core/life/secrets/kit.gd")
const Touch := preload("res://core/life/secrets/touch.gd")
const Flora := preload("res://core/world/realm/realm_flora.gd")
const TreeBody := preload("res://core/world/realm/tree_body.gd")
const TreeGen := preload("res://core/world/realm/tree_gen.gd")
const ID := "oak_0"

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	_trees()
	_touch()
	print("SECRETS KIT %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(1 if fails > 0 else 0)


func _trees() -> void:
	var root := Node3D.new()
	add_child(root)
	var host := Node3D.new()
	host.name = "RealmFlora"
	root.add_child(host)
	var chunk := Node3D.new()
	chunk.name = "Trees_0_0"
	host.add_child(chunk)
	chunk.position = Vector3(16.0, 0.0, 16.0)
	# two oaks, 4.5 m apart: their roots and limbs cross
	var buf := PackedFloat32Array()
	for xf: Transform3D in [Transform3D(Basis(Vector3.UP, 0.7), Vector3(-2.0, 0.3, 0.0)), Transform3D(Basis(Vector3.UP, 2.1).scaled(Vector3.ONE * 1.1), Vector3(2.5, 0.2, 0.4))]:
		buf.append_array(PackedFloat32Array([xf.basis.x.x, xf.basis.y.x, xf.basis.z.x, xf.origin.x, xf.basis.x.y, xf.basis.y.y, xf.basis.z.y, xf.origin.y,
			xf.basis.x.z, xf.basis.y.z, xf.basis.z.z, xf.origin.z, 1.0, 1.0, 1.0, 1.0]))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = 2
	mm.buffer = buf
	mm.set_meta("cpu_buffer", buf)
	var mmi := MultiMeshInstance3D.new()
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.name = "Flora_%s_s" % ID
	mmi.multimesh = mm
	chunk.add_child(mmi)
	var body := TreeBody.body(chunk, "FloraBody")
	var own: Array[int] = []
	for i in 2:
		var o := i * 16
		own.append(TreeBody.add(body, TreeGen.kind(ID), Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))))
	ok(own[0] > 3 and own[1] > 3, "an oak has a trunk, roots and limbs to walk into (%s capsules)" % [own])
	var was: Array = Flora.trees
	Flora.trees = [[Vector3(14.0, 0.3, 16.0), ID, 0.6, 10.0, 1.5], [Vector3(18.5, 0.2, 16.4), ID, 0.6, 10.0, 1.5]]
	Kit._pending.clear()
	Kit.clear_flora(null, [Vector3(14.0, 16.0, 1.0)])
	ok(Kit.flush_flora(root) == 1, "one of the two trees goes")
	var shut: Array[int] = [0, 0]
	for i in body.get_child_count():
		if (body.get_child(i) as CollisionShape3D).disabled:
			shut[0 if i < own[0] else 1] += 1
	ok(shut[0] == own[0], "every root and limb of the felled tree goes with it (%d of %d)" % [shut[0], own[0]])
	ok(shut[1] == 0, "the tree beside it keeps its own (%d of %d gone)" % [shut[1], own[1]])
	var left: PackedFloat32Array = mm.get_meta("cpu_buffer")
	ok(left[5] == 0.0 and left[16 + 5] > 0.5, "only the felled tree's picture goes")
	ok(Flora.trees.size() == 2 and (Flora.trees[0][0] as Vector3).x > 9000.0 and (Flora.trees[1][0] as Vector3).x == 18.5, "the tree list drops the felled one and keeps its places (%s)" % [Flora.trees])
	Flora.trees = was
	root.free()


func _touch() -> void:
	var t: Node3D = Touch.new()
	ok(bool(t.call("can_interact")), "a plain touch answers")
	t.set("prompt_fn", func() -> String: return "")
	ok(not bool(t.call("can_interact")), "a touch with nothing to say lets go of the key")
	t.set("prompt_fn", func() -> String: return "Open it")
	ok(bool(t.call("can_interact")), "it answers again when it has something to say")
	t.free()
