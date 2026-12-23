extends RefCounted
## The one ledger of background work (30 Nov, perf audit PERF-1: the crash on quit). Every WorkerThreadPool single task and
## every threaded resource load the game starts goes through here, so each is waited out while scripts can still run.
##
## Why: a single task keeps its Callable in the pool until someone waits for it (worker_thread_pool.cpp at the build's
## commit: a completed task is freed by wait_for_task_completion, else by the pool's finish() at engine teardown). A task
## nobody waited for was freed there, after ScriptServer::finish_languages; a lambda's Callable holds its GDScript, whose
## destructor then locked the gone language's mutex: the SIGSEGV after "PLACEMENT TEST PASS" (gdb, 29 Nov).
##
## - A task belongs to the scene that is current when it is added. When that scene has left the tree (tree_exited: after
##   every node under it has run its own _exit_tree and tree_exiting, so an owner's stop flag and wait come first) each
##   task of it still owed is waited for and named in a TASK_LEDGER line: its owner should have waited in its _exit_tree.
## - When the root leaves (the quit), everything still owed is waited for (an autoload's work, a task started between
##   scenes), and every threaded load never collected is collected if it has landed (one still loading is left to the
##   engine, which waits for it in ResourceLoader::clear_thread_load_tasks, also before the languages finish).
##   Both drains run inside SceneTree::finalize, before main.cpp's cleanup reaches finish_languages.
## - Give the pool a method, not a lambda: a static func with bound arguments (`_work.bind(a, b)`) or an engine method
##   (`Callable(NavigationServer3D, "query_path").bind(q, res)`). Such a Callable holds an object id, not the script, so even a task
##   that escaped the ledger could not crash the quit.
## - Thread budget (project.godot [threading]): the pool follows the machine (max_threads -1) and 0.45 of it may run low
##   priority tasks at once (the default 0.3 of a fixed 8 left 2 for every synthesis, the land's and the flora's group
##   tasks and every path query). 0.45 is the most that still leaves, at every size, the render and physics servers'
##   two pump tasks plus one thread for FrameJobs' per-frame group (4 threads: 1 low, 8: 3, 12: 5, 16: 7): that group
##   is joined with a plain wait on the main thread (worker_thread_pool.cpp wait_for_group_task_completion), so with
##   every thread busy on long work the frame would wait for it. Pass `high` only for work something waits on: the loading
##   screen (the nav bake), or a quit (the save, a few ms). It goes ahead of every low priority task. Keep long work low priority.
##
## Main thread only.
##   var id := TaskLedger.add(_work.bind(a, b), "what")       # in place of WorkerThreadPool.add_task(c, high, what)
##   TaskLedger.done(id)                                       # in place of WorkerThreadPool.is_task_completed(id)
##   TaskLedger.wait(id)                                       # in place of WorkerThreadPool.wait_for_task_completion(id)
##   TaskLedger.load_request(path, hint, sub, mode)            # in place of ResourceLoader.load_threaded_request(...)
##   TaskLedger.load_get(path)                                 # in place of ResourceLoader.load_threaded_get(path)
##   TaskLedger.warm(path)                                     # a cache warm: requested once a path, the site load()s it later
## A site waits for its own task (with its stop flag) in its own _exit_tree; the ledger is the backstop and the record.
## Load by path (no class_name): const TaskLedger := preload("res://core/util/task_ledger.gd")

static var _tasks := {}             ## task id -> [what, owning scene's instance id (0: the session's), ticks ms when added]
static var _loads := {}             ## path -> [requests not yet collected, ticks ms of the first, a warm (never collected by its site)]
static var _scenes := {}            ## scene instance id -> true: its tree_exited drains its tasks
static var _rooted := false         ## the root's tree_exited drains everything


## Start `work` on a worker thread and record it. `high`: ahead of every low priority task (load-critical work only).
static func add(work: Callable, what: String, high := false) -> int:
	assert(OS.get_thread_caller_id() == OS.get_main_thread_id(), "TaskLedger is main-thread only")
	var id := WorkerThreadPool.add_task(work, high, what)
	_tasks[id] = [what, _scene_id(), Time.get_ticks_msec()]
	return id


## Has the task finished (true too for an id no longer owed: waited already, here or by a drain)?
static func done(id: int) -> bool:
	return not _tasks.has(id) or WorkerThreadPool.is_task_completed(id)


## Is this id one the ledger still owes (added here, not yet waited for)?
static func owes(id: int) -> bool:
	return _tasks.has(id)


## Wait for the task and let the pool free it (and its Callable). Safe to call again, or after a drain took it.
static func wait(id: int) -> void:
	if not _tasks.has(id):
		return
	_tasks.erase(id)
	WorkerThreadPool.wait_for_task_completion(id)


## ResourceLoader.load_threaded_request, recorded (each request is one load_get owed, as the engine counts them).
static func load_request(path: String, type_hint := "", sub_threads := false, mode := ResourceLoader.CACHE_MODE_REUSE) -> Error:
	var err := ResourceLoader.load_threaded_request(path, type_hint, sub_threads, mode)
	if err == OK:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			_root_hook(tree)
		var e: Variant = _loads.get(path)
		_loads[path] = [int((e as Array)[0]) + 1 if e is Array else 1, int((e as Array)[1]) if e is Array else Time.get_ticks_msec(), false]
	return err


## Warm the loader's cache with `path` on its threads, for a site that load()s it later (a model, its maps, a boss's
## textures). Such a request is never collected by its site, and each one more held the engine's load token (and
## counted up on every call): here a path is requested once while its warm is outstanding, and collected at the quit.
static func warm(path: String, type_hint := "") -> void:
	if _loads.has(path):
		return
	if ResourceLoader.load_threaded_request(path, type_hint) == OK:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			_root_hook(tree)
		_loads[path] = [1, Time.get_ticks_msec(), true]


## ResourceLoader.load_threaded_get (blocks until it has landed), recorded.
static func load_get(path: String) -> Resource:
	var e: Variant = _loads.get(path)
	if e is Array:
		if int((e as Array)[0]) <= 1:
			_loads.erase(path)
		else:
			(e as Array)[0] = int((e as Array)[0]) - 1
	return ResourceLoader.load_threaded_get(path)


## What is still owed, one line each (tools/quit_probe.gd, tests).
static func owed() -> PackedStringArray:
	var out := PackedStringArray()
	for id: int in _tasks:
		out.append("task \"%s\" (%s)" % [_tasks[id][0], "done, not yet waited for" if WorkerThreadPool.is_task_completed(id) else "running"])
	for path: String in _loads:
		out.append("load %s x%d (%s)" % [path, int(_loads[path][0]), _load_state(path)])
	return out


static func _scene_id() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 0
	_root_hook(tree)
	var sc := tree.current_scene
	if sc == null or not sc.is_inside_tree():
		return 0
	var sid := sc.get_instance_id()
	if not _scenes.has(sid):
		_scenes[sid] = true
		sc.tree_exited.connect(_scene_left.bind(sid), CONNECT_ONE_SHOT)
	return sid


static func _root_hook(tree: SceneTree) -> void:
	if _rooted or tree.root == null:
		return
	_rooted = true
	tree.root.tree_exited.connect(_root_left, CONNECT_ONE_SHOT)


static func _scene_left(sid: int) -> void:
	_scenes.erase(sid)
	for id: int in _tasks.keys():
		if int(_tasks[id][1]) == sid:
			_settle(id, "its scene left the tree")


static func _root_left() -> void:
	_rooted = false
	for id: int in _tasks.keys():
		_settle(id, "the game quit")
	var warms := 0
	for path: String in _loads.keys():
		var e: Array = _loads[path]
		var state := _load_state(path)
		if state == "loading":
			print("TASK_LEDGER load %s x%d never collected, still loading at the quit (left to the engine; requested %d ms before)" % [path, int(e[0]), Time.get_ticks_msec() - int(e[1])])
			continue
		for i in int(e[0]):
			ResourceLoader.load_threaded_get(path)          # (landed or failed: returns at once; frees the load's token now)
		if bool(e[2]):
			warms += 1                                     # (a warm is collected here by design)
		else:
			print("TASK_LEDGER load %s x%d never collected (%s): collected at the quit" % [path, int(e[0]), state])
	if warms > 0:
		print("TASK_LEDGER %d cache warms collected at the quit" % warms)
	_loads.clear()


## Wait for an owed task that its owner did not wait for, and say so (the owner is the bug).
static func _settle(id: int, when: String) -> void:
	var e: Array = _tasks[id]
	_tasks.erase(id)
	var t0 := Time.get_ticks_msec()
	var was := "done" if WorkerThreadPool.is_task_completed(id) else "running"
	WorkerThreadPool.wait_for_task_completion(id)
	print("TASK_LEDGER task \"%s\" still owed when %s (%s, %d ms after it started; waited %d ms)" % [e[0], when, was, t0 - int(e[2]), Time.get_ticks_msec() - t0])


static func _load_state(path: String) -> String:
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return "loading"
		ResourceLoader.THREAD_LOAD_LOADED:
			return "landed"
		ResourceLoader.THREAD_LOAD_FAILED:
			return "failed"
	return "not known to the loader"
