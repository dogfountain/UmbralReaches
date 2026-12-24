class_name Phys
extends RefCounted
## Physics runs on its own thread (project setting physics/3d/run_on_separate_thread, Jolt): the server steps the
## world while the main thread runs _process and draws. The world's space state can then be read only inside the
## physics window: _physics_process, the SceneTree's physics_frame signal, physics-mode timers and tweens, and
## deferred calls queued from those. Everywhere else (_ready, _process, idle timers, process_frame, input, deferred
## calls queued from _process) the engine refuses the space state ("Space state is inaccessible right now"), a
## space state kept from the window races the step, and move_and_slide does not move.
## Single-threaded (the setting off) every helper here answers at once, exactly as a direct query did.
##
##   Phys.space(node)              the space state in the window; null outside it (no error; --phys-trace names the place)
##   Phys.try_space(node)          the same, quiet: for code that keeps an answer for outside the window
##   await Phys.window(tree)       a coroutine resumes inside the window (at once when already there)
##   await Phys.frame(tree)        the next frame, then inside the window (a build step that lets the screen draw)
##   Phys.floor_under(node, at)    the floor, deck or prop under a point, foes looked through ({} for none)
##   Phys.at_tick(method)          in place of a direct call: now when a query may run, else on the next physics frame
##   Phys.deferred(method)         in place of call_deferred: deferred, into the physics window
##   Phys.timer(tree, s)           a SceneTree timer that fires inside the window
##   await Phys.secs(tree, s)      s seconds of real time (the time scale aside), then inside the window
##   Phys.drive(step, delta)       a dev tool's per-frame step (zz shots, probes) run in the window with the frame time

## How long a system waits for the Realm's build at most: only so that a build that died does not leave it waiting for good. (24 Dec:
## these waits gave up after two to four minutes. On a machine whose first start takes longer the foes' camps were set down before the
## summit was dressed, so a siege camp's shelter turned round them, and the stored layouts were filed under a world no later start had.)
const BUILD_WAIT_MS := 1800000

static var _mt := -1


## Physics on its own thread (read once: the setting applies at start-up only).
static func threaded() -> bool:
	if _mt < 0:
		_mt = 1 if bool(ProjectSettings.get_setting("physics/3d/run_on_separate_thread", false)) else 0
	return _mt == 1


## A query may run now.
static func open() -> bool:
	return not threaded() or Engine.is_in_physics_frame()


## The world `n` stands in (a Node3D's own, else its viewport's).
static func world_of(n: Node) -> World3D:
	if n == null or not n.is_inside_tree():
		return null
	if n is Node3D:
		return (n as Node3D).get_world_3d()
	var vp := n.get_viewport()
	return vp.find_world_3d() if vp != null else null


## The space state of `n`'s world, for code that runs in the physics window (a tick, a build step). Outside it: null,
## no engine error (callers treat null as "no answer", as for a node out of the tree); with `-- --phys-trace` each place
## that asks there is printed once with its stack (PHYS_LATE), so a missed site shows.
static func space(n: Node) -> PhysicsDirectSpaceState3D:
	if not open():
		_trace()
		return null
	var w := world_of(n)
	return w.direct_space_state if w != null else null


## The same, for code that expects to be asked outside the window and keeps an answer for then: null, no trace.
static func try_space(n: Node) -> PhysicsDirectSpaceState3D:
	if not open():
		return null
	var w := world_of(n)
	return w.direct_space_state if w != null else null


## The surface under `at` (from `up` above it to `down` below, floors, decks and props), looking through any foe: where loot
## lies, where a burst's fire burns. The ray's own answer; {} outside the physics window or over a drop.
static func floor_under(n: Node, at: Vector3, up := 0.6, down := 3.5) -> Dictionary:
	var sp := try_space(n)
	if sp == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * up, at + Vector3.DOWN * down, Layers.WORLD | Layers.PROPS)
	var skip: Array[RID] = []
	for i in 6:
		var hit := sp.intersect_ray(q)
		if hit.is_empty() or not (hit.collider as Node).is_in_group(Groups.ENEMY):
			return hit
		skip.append(hit.rid)
		q.exclude = skip
	return {}


static var _traced := {}
static var _trace_on := -1


static func _trace() -> void:
	if _trace_on < 0:
		_trace_on = 1 if "--phys-trace" in OS.get_cmdline_user_args() else 0
	if _trace_on == 0:
		return
	var st := get_stack()
	var key := str(st.slice(1, 4))
	if _traced.has(key):
		return
	_traced[key] = true
	var where := PackedStringArray()
	for f: Dictionary in st.slice(1, 6):
		where.append("%s:%d %s" % [String(f.get("source", "?")).get_file(), int(f.get("line", 0)), String(f.get("function", "?"))])
	print("PHYS_LATE ", " <- ".join(where))


## Coroutine: returns inside the physics window (at once when already inside it, or single-threaded).
static func window(tree: SceneTree) -> void:
	if threaded() and not Engine.is_in_physics_frame():
		await tree.physics_frame


## Coroutine: the next frame (as `await tree.process_frame`), then inside the physics window. A build step that let
## the loading screen draw before it carries on with its queries.
static func frame(tree: SceneTree) -> void:
	await tree.process_frame
	if threaded():
		await tree.physics_frame


## Calls `f` (an object's method) now when a query may run, else at the start of the next physics frame. Asked again
## before then, it still runs once; a method with bound arguments runs once with the arguments it was last asked with
## (a signal tells two binds of one method apart only by their count). A freed object's call is dropped with it, and so is a
## node's that left the tree before the tick came (a night freed or rebuilt meanwhile: rebuild_test, 22 Nov).
static func at_tick(f: Callable) -> void:
	if open():
		f.call()
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	# a method is asked once a tick whatever it is bound with (the last binds win); a lambda is its own key (every lambda of one
	# object has the same method name, so it must not stand for another)
	var k: Variant = f if f.is_custom() and f.get_bound_arguments_count() == 0 else [f.get_object_id(), f.get_method()]
	var fresh := not _bound.has(k)
	_bound[k] = f
	if fresh:
		tree.physics_frame.connect(func() -> void:
			var c: Variant = _bound.get(k)
			_bound.erase(k)
			if not (c is Callable) or not (c as Callable).is_valid():
				return
			var o := (c as Callable).get_object()
			if o is Node and not (o as Node).is_inside_tree():
				return
			(c as Callable).call(), CONNECT_ONE_SHOT)


static var _bound := {}                  ## [object id, method] -> the call asked last, waiting for the physics frame


## In place of `f.call_deferred()` for work that queries: a deferred call as before when single-threaded or asked inside
## the physics window (deferred calls queued there are flushed inside it); asked outside it, at the start of the next
## physics frame (once, however often it is asked before then).
static func deferred(f: Callable) -> void:
	if not threaded() or Engine.is_in_physics_frame():
		f.call_deferred()
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.physics_frame.is_connected(f):
		tree.physics_frame.connect(f, CONNECT_ONE_SHOT)


## A one-shot SceneTree timer whose timeout fires inside the physics window (counted on physics frames, which is how
## a node's _physics_process counts time).
static func timer(tree: SceneTree, sec: float, always := true) -> SceneTreeTimer:
	return tree.create_timer(sec, always, true)


## Coroutine: `sec` seconds of real time whatever the time scale (an idle timer that ignores it), then inside the physics
## window. Not a physics timer that ignores the time scale (create_timer(s, always, true, true)): the engine takes the
## whole frame's time off one of those on every physics tick, so under slow frames (up to 8 ticks a frame) it ran out up
## to 8 times early: crypt_r34_test's 400 s guard fired 53 s into a loaded suite, mid-build, and read as a hung build.
## Where a frame is slower than 8 ticks can catch up with (two cores, the whole Realm), the night runs behind the clock: it waits for the
## ticks those seconds should have held too, or a test read a blow before it had landed.
static func secs(tree: SceneTree, sec: float) -> void:
	var from := Engine.get_physics_frames()
	await tree.create_timer(sec, true, false, true).timeout
	while not tree.paused and float(Engine.get_physics_frames() - from) < sec * Engine.physics_ticks_per_second * minf(Engine.time_scale, 1.0) * 0.95:
		await tree.physics_frame
	await window(tree)


## For the zz dev tools (shots, probes, the trailer) whose per-frame step rays the world (a camera's arm, a probe's
## ground): their `_process(delta)` calls `Phys.drive(_frame_step, delta)`. Single-threaded, or in the window, the step runs
## at once (as the _process it was). Outside the window it runs at the start of the next physics frame, once however
## many frames passed before it, with their time added up: a frame slower than a tick steps once, as _process did. Game
## code that rays every frame takes PhysLate instead (it must not wait a tick for its own frame).
static func drive(step: Callable, delta: float) -> void:
	if open():
		step.call(delta)
		return
	var k := [step.get_object_id(), step.get_method()]
	var e: Variant = _drives.get(k)
	if e is Array:
		(e as Array)[1] = float((e as Array)[1]) + delta
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_drives[k] = [step, delta]
	tree.physics_frame.connect(func() -> void:
		var d: Variant = _drives.get(k)
		_drives.erase(k)
		if d is Array and ((d as Array)[0] as Callable).is_valid():
			((d as Array)[0] as Callable).call(float((d as Array)[1])), CONNECT_ONE_SHOT)


static var _drives := {}                 ## [object id, method] -> [the step, frame time saved up], waiting for the physics frame
