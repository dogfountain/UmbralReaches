class_name RealmStream
extends Node
## The Realm's late building: what is far from where the wanderer wakes is built after the loading cover lifts.
##
## A builder hands this node its work as JOBS (`submit`): a place on the map (centre, radius, how far it can be seen from),
## a `step` Callable (returns true when the job is finished, anything else when it wants another go: a big job is cut into
## steps) and a `kind`. When the builder is done it calls `commit`:
##   - a job inside a RING (RING_SPAWN round where the wanderer wakes, RING_STOP round each stop of the loading screen's warm
##     tour) is built at once, behind the cover, and so is the nearest job of every kind the rings do not cover (the tour
##     then shows one instance of every material, so nothing compiles in play);
##   - the others are queued in a grid of CELL metre cells. `start_pumping` (the cover has lifted) builds them nearest-first
##     in the physics window, BUDGET_US of work a tick at most, never on a frame already slow, and never one the camera can
##     see inside its own fade range (it waits; after a STALL_TICKS wait it is built anyway: the dither fade hides most of it).
## The placement DATA stays whole and global (quests, the map, POI hosts, the nav and the tests read it); only the node and mesh
## emission waits. Headless runs, the tests and windowed runs with no loading screen build everything where they stand
## (`submit` runs the job in place), so the tree they read is the one they always read. `RealmStream.force_on` turns the
## stream on in a headless run (a test that drains it).
## One node per night under the zone (RealmStream.of(root)); no statics hold nodes or callables.

signal drained                              ## the queue is empty (every streamed job is built)

const RING_SPAWN := 150.0                   ## built behind the cover: everything within this of the wanderer's wake
const RING_STOP := 90.0                     ## ... and within this of each stop of the warm-up tour
const CELL := 64.0                          ## the queue's grid
const BUDGET_US := 1200                     ## main-thread work a physics tick in play
const COVER_US := 45000                     ## ... and a render frame while the loading cover is still up (its frames are hidden)
const SLOW_DT := 0.0135                     ## a render frame this slow gets no slice
const STALL_TICKS := 120                    ## a tick count of nothing buildable (all in view): build the nearest anyway
const RESORT_M := 8.0                       ## the queue's cell order is redone after the wanderer moves this far
const LOOK_CHECKS := 24                     ## jobs looked at in a cell before it is given up for this tick

static var active := false                  ## this night streams (set by begin; the placement cache keys on it)
static var wake := Vector2.ZERO             ## where the first ring lies: the place the wanderer wakes (the placement cache keys on it)
static var force_on := false                ## a test turns the stream on in a headless run before it builds the night

var rings: Array = []                       ## [Vector2 centre, radius]
var _seq := 0                               ## numbers the jobs
var _held: Array = []                       ## submitted since the last commit: Dictionaries {pos, r, view, step, kind}
var _cells := {}                            ## Vector2i -> Array of jobs
var _order: Array = []                      ## the non-empty cells, nearest the wanderer first
var _order_at := Vector2(INF, INF)
var _dirty := true
var _n := 0                                 ## jobs queued
var _total := 0
var _started := false
var _active: Dictionary = {}                ## the job a stepped build is in the middle of
var _frame_dt := 0.0
var _paces: Array[float] = []               ## the last render frame times (the median is this machine's own pace)
var _pace_n := 0
var _median := 0.0
var _stalled := 0
var _t_first := 0
var _busy_us := 0
var _worst_us := 0
var _over := 0                              ## ticks that ran past twice the budget
var _steps := 0
var _kinds_ring := 0
var _kinds_extra := 0
var _eager := 0
var _log_steps := "--hitch-log" in OS.get_cmdline_user_args()   ## (measurement) each step over 2 ms, with its kind
var _cover_frame := -1                      ## the render frame the covered pump last ran in (one slice a frame, not a tick)
var _covered_us := 0                        ## work done behind the cover after start_pumping


## The night streams: a window with a loading screen over it (the first boot), or a test that asked.
static func wanted(root: Node) -> bool:
	if force_on:
		return true
	if DisplayServer.get_name() == "headless" or "--build-all" in OS.get_cmdline_user_args():
		return false
	return root != null and root.is_inside_tree() and root.get_tree().get_first_node_in_group(&"loading_screen") != null


## The stream of the night under `root`, or null when none was set up.
static func of(root: Node) -> RealmStream:
	return root.get_node_or_null("RealmStream") as RealmStream if root != null else null


## Set up at the start of the Realm's build (realm.gd): `at` is where the wanderer wakes. Null when the night builds all at once.
static func begin(root: Node, at: Vector2) -> RealmStream:
	var s := of(root)
	if s != null:
		return s
	active = wanted(root)
	if not active:
		return null
	s = RealmStream.new()
	s.name = "RealmStream"
	s.rings.append([at, RING_SPAWN])
	wake = at
	for v: Variant in _tour_stops():
		s.rings.append([v, RING_STOP])
	root.add_child(s)
	s.set_process(true)
	s.set_physics_process(false)
	return s


## The loading screen's warm-up stops, as ground positions (x, z).
static func _tour_stops() -> Array:
	var out: Array = []
	var ls := load("res://ui/loading_screen.gd") as GDScript
	if ls == null:
		return out
	var consts := ls.get_script_constant_map()
	for v: Variant in consts.get("VIEWS", []):
		var p: Vector3 = (v as Array)[0]
		out.append(Vector2(p.x, p.z))
	return out


## Hand over a piece of the build. Without a stream it runs now, to its end. Otherwise it is held for `commit`.
## `pos`/`r`: where it stands and its reach; `view`: how far from the camera any of it can be seen (it waits while the
## camera sees that place inside this); `kind`: a material family (one job of each kind is built behind the cover).
static func submit(root: Node, pos: Vector2, r: float, view: float, step: Callable, kind: Variant = "") -> void:
	var s := of(root)
	if s == null:
		run_to_end(step)
		return
	s._held.append({"pos": pos, "r": r, "view": view, "step": step, "kind": kind, "id": s._seq})
	s._seq += 1


## Run a stepped job to its end.
static func run_to_end(step: Callable) -> void:
	var guard := 0
	while not bool(step.call()):
		guard += 1
		if guard > 100000:
			push_error("RealmStream: a job never finished")
			return


## The builder is done: the jobs the rings cover (and, for every kind they leave out, the one nearest the wake) run now,
## the rest are queued.
func commit() -> void:
	var covered := {}
	var rest: Array = []
	var now: Array = []
	for j: Dictionary in _held:
		if _in_ring(j):
			now.append(j)
			for k: String in _kinds_of(j):
				covered[k] = true
		else:
			rest.append(j)
	_kinds_ring += covered.size()
	var at: Vector2 = (rings[0] as Array)[0] if not rings.is_empty() else Vector2.ZERO
	var near: Array = rest.duplicate()
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.pos as Vector2).distance_squared_to(at) < (b.pos as Vector2).distance_squared_to(at))
	var picked := {}                        # instance of a job -> true
	for j: Dictionary in near:              # (nearest first: a job that brings a kind nothing before it did)
		var fresh := false
		for k: String in _kinds_of(j):
			if not covered.has(k):
				covered[k] = true
				fresh = true
				_kinds_extra += 1
		if fresh:
			picked[j.get("id")] = true
			now.append(j)
	var queued: Array = []
	for j: Dictionary in rest:
		if not picked.has(j.get("id")):
			queued.append(j)
	_held.clear()
	for j: Dictionary in now:
		run_to_end(j.step)
		_eager += 1
	for j: Dictionary in queued:
		var key := Vector2i(floori((j.pos as Vector2).x / CELL), floori((j.pos as Vector2).y / CELL))
		if not _cells.has(key):
			_cells[key] = []
		(_cells[key] as Array).append(j)
		_n += 1
		_total += 1
	_dirty = true


static func _kinds_of(j: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var k: Variant = j.kind
	if k is String:
		if k != "":
			out.append(k)
	elif k is Array:
		for e: Variant in k:
			out.append(String(e))
	return out


func _in_ring(j: Dictionary) -> bool:
	for rg: Array in rings:
		if (j.pos as Vector2).distance_to(rg[0] as Vector2) - float(j.r) <= float(rg[1]):
			return true
	return false


## True once the cover has lifted: a job that runs now meets the wanderer's frames.
func live() -> bool:
	return _started


## Jobs queued and not yet built.
func pending() -> int:
	return _n + (1 if not _active.is_empty() else 0)


## Start building the queue. The loading screen calls this in its last phase, while the cover is still up: the queue is
## then built in COVER_US slices a frame, nothing waiting on the camera (30 Nov, W24: pumped from the lift at 1.2 ms a tick,
## the far wayside's 63 jobs were 6.7 s of main-thread work in steps of up to 234 ms, the first 13 s of play at 60-140 ms
## frames). Whatever the cover's cap leaves goes on in play at BUDGET_US. (An empty queue is drained at once.)
func start_pumping() -> void:
	if _started:
		return
	_started = true
	_t_first = Time.get_ticks_msec()
	if _n == 0 and _active.is_empty():
		_after()
		return
	set_physics_process(true)


## Build every queued job within `radius` of `pos` now (a jump's landing: it is built before the fade lifts).
func ensure(pos: Vector2, radius := RING_STOP) -> int:
	var built := 0
	if not _active.is_empty():
		run_to_end((_active as Dictionary).step)
		_active = {}
		built += 1
	for key: Vector2i in _cells.keys():
		var list: Array = _cells[key]
		var i := list.size() - 1
		while i >= 0:
			var j: Dictionary = list[i]
			if (j.pos as Vector2).distance_to(pos) - float(j.r) <= radius:
				list.remove_at(i)
				_n -= 1
				run_to_end(j.step)
				built += 1
			i -= 1
		if list.is_empty():
			_cells.erase(key)
	_dirty = true
	_after()
	return built


## Build everything still queued, now (a place that must read all of it; the tests' wait).
func drain() -> void:
	if not _active.is_empty():
		run_to_end((_active as Dictionary).step)
		_active = {}
	for key: Vector2i in _cells.keys():
		for j: Dictionary in _cells[key]:
			run_to_end(j.step)
	_cells.clear()
	_n = 0
	_dirty = true
	_after()


func _process(delta: float) -> void:
	_frame_dt = delta
	_paces.append(delta)
	if _paces.size() > 40:
		_paces.remove_at(0)
	_pace_n += 1
	if _pace_n % 10 == 0 and _paces.size() >= 10:
		var s := _paces.duplicate()
		s.sort()
		_median = s[s.size() >> 1]


func _player_xz() -> Vector2:
	var p := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	if p == null:
		return (rings[0] as Array)[0] if not rings.is_empty() else Vector2.ZERO
	return Vector2(p.global_position.x, p.global_position.z)


func _resort(at: Vector2) -> void:
	_order_at = at
	_dirty = false
	var keyed: Array = []
	for key: Vector2i in _cells:
		var c := Vector2((key.x + 0.5) * CELL, (key.y + 0.5) * CELL)
		keyed.append([c.distance_to(at), key])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	_order.clear()
	for e: Array in keyed:
		_order.append(e[1])


func _physics_process(_dt: float) -> void:
	if _n == 0 and _active.is_empty():
		_after()
		return
	var covered := get_tree().get_first_node_in_group(&"loading_screen") != null
	if covered:
		if Engine.get_process_frames() == _cover_frame:
			return                                  # (a long hidden frame runs several ticks: one slice a frame)
		_cover_frame = Engine.get_process_frames()
	elif _frame_dt > maxf(_median * 1.3, SLOW_DT) and _stalled < STALL_TICKS:
		return                                      # a frame the game already struggles with: the stream never makes a hitch worse
	var budget := COVER_US if covered else BUDGET_US
	var at := _player_xz()
	if _dirty or at.distance_to(_order_at) > RESORT_M:
		_resort(at)
	var cam := get_viewport().get_camera_3d()
	var planes: Array = cam.get_frustum() if cam != null and cam.is_inside_tree() else []
	var py := cam.global_position.y if cam != null else 0.0
	var t0 := Time.get_ticks_usec()
	var did := false
	while Time.get_ticks_usec() - t0 < budget:
		var j := _active
		if j.is_empty():
			j = _pick(at, py, planes, covered or _stalled >= STALL_TICKS)
			if j.is_empty():
				break
			_active = j
		var ts := Time.get_ticks_usec()
		var done := bool(j.step.call())
		var took := Time.get_ticks_usec() - ts
		_worst_us = maxi(_worst_us, took)
		if _log_steps and took > 2000:
			print("STREAM_STEP %.1f ms kind %s at %s (t %d)" % [took / 1000.0, str(j.kind), str(j.pos), Time.get_ticks_msec()])
		_steps += 1
		did = true
		if done:
			_active = {}
		if _n == 0 and _active.is_empty():
			break
	var used := Time.get_ticks_usec() - t0
	_busy_us += used
	if covered:
		_covered_us += used
	elif used > BUDGET_US * 2:
		_over += 1
	_stalled = 0 if did else _stalled + 1
	if _n == 0 and _active.is_empty():
		_after()


## The nearest queued job that is not in the camera's sight inside its view range (or, forced, the nearest of all); it leaves the queue.
func _pick(at: Vector2, py: float, planes: Array, force: bool) -> Dictionary:
	for key: Vector2i in _order:
		var list: Array = _cells.get(key, [])
		var looked := 0
		for i in list.size():
			var j: Dictionary = list[i]
			if not force and _seen(j, at, py, planes):
				looked += 1
				if looked >= LOOK_CHECKS:
					break
				continue
			list.remove_at(i)
			_n -= 1
			if list.is_empty():
				_cells.erase(key)
				_dirty = true
			return j
	return {}


func _seen(j: Dictionary, at: Vector2, py: float, planes: Array) -> bool:
	var pos: Vector2 = j.pos
	var r: float = j.r
	if pos.distance_to(at) - r > float(j.view):
		return false                                # too far to be drawn: nothing appears
	if planes.is_empty():
		return true
	var c := Vector3(pos.x, py, pos.y)
	for pl: Plane in planes:
		if pl.distance_to(c) > r + 8.0:
			return false                            # wholly outside one plane of the frustum
	return true


func _after() -> void:
	if not _started or _n > 0 or not _active.is_empty() or not is_inside_tree():
		return
	set_physics_process(false)
	var root := get_parent()
	if root != null and not root.has_meta(&"realm_streamed"):
		root.set_meta(&"realm_streamed", true)
		print("STREAM drained: %d queued jobs in %d ms, %.1f ms of work (%.1f ms of it behind the cover) in %d steps (worst step %.1f ms), %d ticks in play over twice the budget; %d jobs built at the commit (%d kinds in the rings, %d kinds added)" % [
			_total, Time.get_ticks_msec() - _t_first if _t_first > 0 else 0, _busy_us / 1000.0, _covered_us / 1000.0, _steps, _worst_us / 1000.0, _over, _eager, _kinds_ring, _kinds_extra])
		drained.emit()
