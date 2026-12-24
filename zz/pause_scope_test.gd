extends Node
## What a pause does to a big tree (core/world/pause_scope.gd): the holders over the night no longer reset every node under them, what
## hangs from them is still interpolated (now and when it comes later), and what pauses still resets itself.
## godot --headless --path . res://zz/pause_scope_test.tscn
const PauseScope := preload("res://core/world/pause_scope.gd")
var bad := 0


class Leaf extends Node3D:
	var resets := 0
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESET_PHYSICS_INTERPOLATION:
			resets += 1


func check(what: String, ok: bool) -> void:
	print("PAUSE_SCOPE %s %s" % ["PASS" if ok else "FAIL", what])
	bad += 0 if ok else 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	var main := Node3D.new()                         # main > holder > 500 leaves, and a mover beside them
	get_tree().root.add_child(main)
	var holder := Node3D.new()
	main.add_child(holder)
	var leaves: Array[Leaf] = []
	for i in 500:
		var l := Leaf.new()
		holder.add_child(l)
		leaves.append(l)
	var mover := Leaf.new()
	main.add_child(mover)
	await get_tree().physics_frame
	var one := leaves[0]
	one.resets = 0
	get_tree().paused = true
	var before := one.resets
	get_tree().paused = false
	check("a pause reset a leaf once for every holder over it (%d times)" % before, before >= 4)
	var n := PauseScope.still(main)
	check("the window, main and the holder are stilled (%d)" % n, n == 3)
	check("a second pass finds nothing to do", PauseScope.still(main) == 0)
	one.resets = 0
	mover.resets = 0
	get_tree().paused = true
	check("a leaf resets itself alone now (%d)" % one.resets, one.resets == 1)
	check("so does what moves (%d)" % mover.resets, mover.resets == 1)
	get_tree().paused = false
	check("a leaf is still interpolated", one.is_physics_interpolated() and mover.is_physics_interpolated())
	var late := Leaf.new()
	var under := Node3D.new()
	late.add_child(under)
	main.add_child(late)
	var late2 := Leaf.new()
	holder.add_child(late2)
	var top := Node3D.new()
	get_tree().root.add_child(top)
	check("what comes later is interpolated too, and what hangs from it", late.is_physics_interpolated() and under.is_physics_interpolated() and late2.is_physics_interpolated() and top.is_physics_interpolated())
	var own := Node3D.new()
	own.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	main.add_child(own)
	check("what asked to be left out is left out", not own.is_physics_interpolated())
	main.queue_free()
	top.queue_free()
	print("PAUSE_SCOPE DONE %s" % ("ALL PASS" if bad == 0 else "FAIL %d" % bad))
	get_tree().quit(bad)
