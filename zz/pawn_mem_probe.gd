extends Node3D
## What one foe costs in heap, by kind (27 Nov: the camps' 190 pawns were +300 MB of the build's heap, 1.6 MB each, and nothing
## said which part of a pawn that is). Builds ten of each kind under this node, no world: the first carries the kind's
## shared assets (model, clips, materials), the mean of the next nine is one pawn. Then the same nine freed, to see what
## comes back.   godot --headless --path . res://zz/pawn_mem_probe.tscn
## Prints PAWNMEM lines; never fails (a measurement).

const KINDS := ["wretch", "husk", "crawler", "leaper", "spitter", "ossuant", "bulwark", "chanter", "burrower", "mite", "gaunt",
	"quiller", "tollman", "pilgrim", "cinder_caster", "wretch"]     # (the wretch again, last: the first kind built gave back half)


func _ready() -> void:
	await get_tree().process_frame
	for k: String in KINDS:
		var sc := load("res://core/enemy/%s.gd" % k) as GDScript
		if sc == null:
			print("PAWNMEM %s: no script" % k)
			continue
		var h0 := OS.get_static_memory_usage()
		var n0 := get_tree().get_node_count()
		var first := sc.new() as Node3D
		add_child(first)
		await get_tree().process_frame
		var h1 := OS.get_static_memory_usage()
		var n1 := get_tree().get_node_count()
		var more: Array[Node] = []
		for i in 9:
			var e := sc.new() as Node3D
			add_child(e)
			e.position = Vector3(float(i) * 2.0, 0.0, 0.0)
			more.append(e)
		await get_tree().process_frame
		var h2 := OS.get_static_memory_usage()
		for e in more:
			e.free()
		await get_tree().process_frame
		var h3 := OS.get_static_memory_usage()
		print("PAWNMEM %-14s first %6d KB (%d nodes); each of the next nine %5d KB; nine freed give back %5d KB each" % [
			k, (h1 - h0) >> 10, n1 - n0, ((h2 - h1) / 9) >> 10, ((h2 - h3) / 9) >> 10])
		first.free()
		await get_tree().process_frame
	print("PAWNMEM done")
	get_tree().quit(0)
