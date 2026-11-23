extends Node
## Does the game end when it is quit? Boots the night, waits for the Realm and a moment of play, then quits the way the
## menu does (Settings.flush, Travel.save_now with the save held off, leaving, get_tree().quit()) and prints when.
## The shell times when the process is actually gone:
##   godot --path . res://tools/quit_probe.tscn [-- --mode=navoff|physoff|free|watch --wait=<s after the Realm, 8>]   -> "QUIT_PROBE quit at <unix s>"
## --mode=navoff turns the navigation server off just before quitting, physoff the physics server (which one holds
## the exit up); free frees the night first and times the frames after; watch prints the nav map's iteration each
## second (a map still joining on a worker holds the exit: 23 s after an early quit until edge connections went off).
const Stems := preload("res://core/audio/score_stems.gd")
const Cues := preload("res://core/audio/cue_bank.gd")
const Landmarks := preload("res://core/audio/landmark_voices.gd")
const Interiors := preload("res://core/audio/interior_beds.gd")
const Bell := preload("res://core/story/bell_voice.gd")
const Drone := preload("res://core/world/gloom_drone.gd")

var main: Node
var mode := ""
var wait_s := 8.0
var t := 0.0
var done_t := -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.trim_prefix("--mode=")
		elif a.begins_with("--wait="):
			wait_s = float(a.trim_prefix("--wait="))
	main = (load("res://world/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)


func _process(delta: float) -> void:
	t += delta
	if main == null or not main.is_inside_tree():
		return
	if done_t < 0.0:
		if main.has_meta("realm_done"):
			done_t = t
		return
	if mode == "watch" and int(t) != int(t - delta):
		var map := (main as Node3D).get_world_3d().navigation_map
		print("QUIT_PROBE t %.0f s after the Realm: nav map iteration %d, regions %d, objects %d, nodes %d" % [t - done_t, NavigationServer3D.map_get_iteration_id(map), NavigationServer3D.map_get_regions(map).size(), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		if int(t - done_t) == 3:
			_drop_named()
	if t - done_t < wait_s:
		return
	if mode == "free":
		_free_first()
		return
	if mode == "navoff":
		NavigationServer3D.set_active(false)
	elif mode == "physoff":
		PhysicsServer3D.set_active(false)
	var live := []
	for pair: Array in [["score_stems", Stems._task], ["cue_bank", Cues._task], ["landmark_beds", Landmarks._task], ["interior_beds", Interiors._task], ["bell_voice", Bell._task], ["gloom_drone", Drone._task], ["realm_nav", RealmNav._task]]:
		if int(pair[1]) >= 0 and not WorkerThreadPool.is_task_completed(int(pair[1])):
			live.append(pair[0])
	for n: Node in get_tree().root.find_children("*", "", true, false):
		var v: Variant = n
		if "_task" in n and typeof(v._task) == TYPE_INT and int(v._task) >= 0 and not WorkerThreadPool.is_task_completed(int(v._task)):
			live.append("%s (%s)" % [n.name, n.get_script().resource_path.get_file()])
	print("QUIT_PROBE tasks still running: ", live)
	print("QUIT_PROBE quit at %.3f (mode '%s', realm built at %.1f s)" % [Time.get_unix_time_from_system(), mode, done_t])
	Travel.leaving = true
	get_tree().quit()
	set_process(false)


func _exit_tree() -> void:
	print("QUIT_PROBE tree torn down at %.3f" % Time.get_unix_time_from_system())


## --mode=free: free the night first and time the frames after it (where the servers' clean-up lands), then quit.
func _free_first() -> void:
	set_process(false)
	var t0 := Time.get_ticks_msec()
	main.queue_free()
	await get_tree().process_frame
	print("QUIT_PROBE night freed in %d ms" % (Time.get_ticks_msec() - t0))
	for i in 6:
		var f0 := Time.get_ticks_msec()
		await get_tree().process_frame
		print("QUIT_PROBE frame %d after the free: %d ms" % [i, Time.get_ticks_msec() - f0])
	print("QUIT_PROBE quit at %.3f (mode 'free')" % Time.get_unix_time_from_system())
	get_tree().quit()


## --drop=A,B (with --mode=watch): free the night's nodes of those names (anywhere under it) 3 s in, to see which
## part a growth stops with. --list prints the night's top-level children.
func _drop_named() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--list":
			print("QUIT_PROBE children: ", main.get_children().map(func(c: Node) -> String: return c.name))
		if a.begins_with("--drop-range="):              # free the night's top-level children [a, b) (never the Player)
			var ab := a.trim_prefix("--drop-range=").split(",")
			var kids := main.get_children()
			var gone := []
			for i in range(int(ab[0]), mini(int(ab[1]), kids.size())):
				if kids[i].name != "Player":
					gone.append(kids[i].name)
					kids[i].queue_free()
			print("QUIT_PROBE dropped %d of %d: %s" % [gone.size(), kids.size(), gone])
		if a == "--list-cam":
			var rig := main.find_child("CameraRig", true, false)
			print("QUIT_PROBE camera rig: ", rig.find_children("*", "", true, false).map(func(c: Node) -> String: return "%s(%s)" % [c.name, c.get_script().resource_path.get_file() if c.get_script() else c.get_class()]))
		if a == "--list-player":
			var pl := main.find_child("Player", true, false)
			print("QUIT_PROBE player children: ", pl.get_children().map(func(c: Node) -> String: return "%s(%s)" % [c.name, c.get_script().resource_path.get_file() if c.get_script() else c.get_class()]))
		if a.begins_with("--off="):                     # stop these nodes' process and physics process (index under the Player: #3)
			var pl2 := main.find_child("Player", true, false)
			for nm in a.trim_prefix("--off=").split(","):
				var n2: Node = pl2.get_child(int(nm.trim_prefix("#"))) if nm.begins_with("#") else main.find_child(nm, true, false)
				print("QUIT_PROBE off %s: %s" % [nm, n2.name if n2 else "none"])
				if n2:
					n2.process_mode = Node.PROCESS_MODE_DISABLED
		if a.begins_with("--drop="):
			for nm in a.trim_prefix("--drop=").split(","):
				var n := main.find_child(nm, true, false)
				print("QUIT_PROBE drop %s: %s" % [nm, n != null])
				if n:
					n.queue_free()
