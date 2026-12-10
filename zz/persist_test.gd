extends Node
var t := 0
var done := false
func _ready() -> void:
	var main: Node = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
func _physics_process(_d: float) -> void:
	t += 1
	# (it printed at tick 260 whatever was built, and could not fail) wait for the night's seals, up to 240 s of ticks
	var seals := get_tree().get_nodes_in_group(&"ward_seal")
	if done or t < 260 or (seals.is_empty() and t < 60 * 240): return
	done = true
	var open := 0
	for s in seals:
		if (s as WardSeal).is_open(): open += 1
	var guards := 0
	for sp in get_tree().root.find_children("EnemySpawner", "", true, false):
		for slot in sp._slots:
			if slot.get("seal", "") != "": guards += 1
	print("PERSIST seals open=", open, "/", get_tree().get_nodes_in_group(&"ward_seal").size(), " seal guards spawned=", guards, " bosses=", Travel.bosses_slain.keys(), " relic=", Travel.relics, " reliquary_in_world=", get_tree().root.find_child("BoneReliquary", true, false) != null)
	if seals.is_empty():
		print("FAIL persist: no ward seal in the tree (the night did not build)")
	elif open > 0 and Travel.bosses_slain.is_empty():
		print("FAIL persist: %d seal(s) open on a save with no great one down" % open)
	else:
		print("PASS persist")
	get_tree().quit()
