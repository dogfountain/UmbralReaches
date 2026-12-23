class_name NavAssist
extends RefCounted
## The fallback behind flat steering (docs: enemy.gd header). One per agent that needs it, made on first use.
## An agent walks straight at its goal. Only when the straight line is walled (a chest-high ray against
## WORLD, taken at the agent's think rate) or it has made no progress for ~STALL_T, it asks the baked
## navigation mesh (core/world/realm/realm_nav.gd) for a path ONCE, follows its corners, and asks again
## at most every REQUERY seconds. Not a NavigationAgent3D: those tick every physics frame.
## With no mesh (still baking) every call answers "no help" and flat steering carries on.

const TaskLedger := preload("res://core/util/task_ledger.gd")
const REQUERY := 0.5
const STALL_T := 0.45
const BALK_T := 6.0                ## stalled this long on the way (a door the mesh thinks is open): the chase is given up
const CORNER_R := 0.8            ## a corner this close (planar) is reached
const BEND := 1.5                ## a path bending less than this off the straight line is not worth following
const CLEAR_THINKS := 3          ## consecutive clear thinks before it drops back to the straight line

static var map: RID
static var region_id := 0                ## one of the night's regions (0: no mesh, flat steering only)
## A point deep inside each tile (RealmNav): the map has taken every tile once each answers for its own. The
## small Reach tiles join long before the big middle ones, and a map missing a tile answers from the nearest
## one it has: a chaser by Hearthward was sent 200 m west, to the West Reach's edge.
static var probes := PackedVector3Array()
const PROBES_PER_LOOK := 1               ## closest-point asks a look may make: each walks every polygon of the map (3.4 ms; five at once were the trail's 17 ms tick)
static var _joined := 0                  ## probes answered so far, in order
static var _looked := -1                 ## the physics frame of the last look that failed (one a frame, however many ask)
static var _synced := false
## Path queries made, and the time they took (tests and the perf watch read these).
static var queries := 0
static var query_usec := 0
const MAX_POLYS := 100000               ## the server's default search stops after 4096 polygons and returns the best so far: on this mesh (75k polygons) any route over ~100 m ended far short of its goal


## A path over the shared map with the search cap lifted (map_get_path stops at 4096 polygons).
## `max_polys` limits the search (0: MAX_POLYS): a chase across a fight's few dozen metres needs a few thousand.
static func path(from: Vector3, to: Vector3, max_polys := 0) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	q.path_search_max_polygons = max_polys if max_polys > 0 else MAX_POLYS
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path

var pts := PackedVector3Array()
var idx := 0
var _since := 9.0                ## seconds since the last query
var _wait := REQUERY             ## how long until the next query may go: doubles (to WAIT_MAX) while queries teach nothing
const WAIT_MAX := 4.0
## Polygons searched per metre to the goal (at least 4096). An unreachable goal searched the whole 75k-polygon mesh, 25 ms
## of physics, every REQUERY: a boss whose wanderer stood off the mesh hitched the night twice a second (the Crown's yard).
const POLYS_PER_M := 160
var _goal := Vector3.INF
var _clear := 0
var _prog_pos := Vector3.INF
var _prog_t := 0.0
var stalled := false
var _balk := 0.0                 ## seconds into the current headway window, while chasing
var _balk_pos := Vector3.INF     ## where the window began
var _balked := false
var _balk_walled := false
## A chaser held at a lip (a chasm, deep water, a drop) with him in plain sight over it has no wall to blame and was never balked:
## it stood there to be shot for as long as he liked. Stalled for this many looks on end with no way round, it gives up the same.
var gives_up := false            ## (not a great one: its arena has its own answer)
var _stalls := 0
const STALLS := 11               ## of the 12 or so in BALK_T
## Corners asked on a stall with the chest-high line open: a knee-high wall the ray does not see (a tree's roots, a stone:
## the 1 Dec solids). Clear thinks do not drop them; it walks them out (2 Dec, nav_test: a wretch pinned on an oak's roots
## asked, dropped the corners three thinks later and stalled again for 40 s).
var _held := false
var _ask_low := false
var _task_low := false


static func ready() -> bool:
	if region_id == 0 or not is_instance_valid(instance_from_id(region_id)):
		_synced = false
		return false
	if not _synced:
		_synced = _all_joined()
	return _synced


## Has the map taken every tile? The server merges each region on its own over seconds (the middle tiles take
## longest); before its first sync the map answers nothing (and logs an error if asked).
static func _all_joined() -> bool:
	var f := Engine.get_physics_frames()
	if f == _looked or probes.is_empty() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var asked := 0
	while _joined < probes.size():
		if asked >= PROBES_PER_LOOK:
			_looked = f                        # the rest on the next physics frame
			return false
		asked += 1
		var pr := probes[_joined]
		if NavigationServer3D.map_get_closest_point(map, pr).distance_to(pr) >= 1.0:
			_looked = f
			return false
		_joined += 1
	return true


## Called by RealmNav when the night's regions go in: one of them, and a point inside each tile.
static func set_regions(id: int, on_mesh: PackedVector3Array) -> void:
	region_id = id
	probes = on_mesh
	_joined = 0
	_looked = -1
	_synced = false


## A wall across the chest-high line from -> to on WORLD. Only a face steeper than ~70 degrees counts: a
## steep bump or bank the body can climb is not a wall, and the mesh (max slope 40) would send it the long way.
static func line_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: RID) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	if exclude.is_valid():
		q.exclude = [exclude]
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and absf((hit.normal as Vector3).y) <= 0.35


func active() -> bool:
	return not pts.is_empty()


func reset() -> void:
	pts = PackedVector3Array()
	idx = 0
	_task_goal = Vector3.INF                    # a search still out is of the errand before: dropped when it lands
	_clear = 0
	_held = false
	_prog_pos = Vector3.INF
	_prog_t = 0.0
	stalled = false
	_stalls = 0
	# (the headway window runs on through a reset: the stuck nudge's hop and a re-path reset this every second at
	# a shut gate, and the window never filled)


## True once the agent has made no headway for BALK_T seconds (it jitters at a shut gate the baked mesh routes
## through: the Fen's postern): the caller lets the chase go and walks home, as a leash would.
func balked() -> bool:
	return _balked


## The give-up, once: true if it was balked (and the window starts again), for the caller's calm-down.
func spend_balk() -> bool:
	var was := _balked
	_balked = false
	_balk = 0.0
	_balk_pos = Vector3.INF
	_balk_walled = false
	return was


## Planar progress watch: call once per think while the agent is trying to move (`moving`), `dt` since the
## last call. Sets `stalled` when it covered less than 30% of `expect` m/s over STALL_T.
func watch(pos: Vector3, dt: float, expect: float, moving: bool) -> void:
	if not moving:
		_prog_pos = Vector3.INF
		_prog_t = 0.0
		stalled = false
		_stalls = 0
		return
	if _prog_pos == Vector3.INF:
		_prog_pos = pos
		_prog_t = 0.0
		return
	_prog_t += dt
	if _prog_t >= STALL_T:
		var moved := Vector2(pos.x - _prog_pos.x, pos.z - _prog_pos.z).length()
		stalled = moved < expect * 0.3 * _prog_t
		_stalls = _stalls + 1 if stalled else 0
		_prog_pos = pos
		_prog_t = 0.0


## The next point to walk to on the way to `goal`, or Vector3.INF for "go straight". `blocked` is the
## caller's ray result for the straight line. Call at think rate (dt = 1 / think_hz).
func next_point(pos: Vector3, goal: Vector3, blocked: bool, dt: float) -> Vector3:
	_since += dt
	# headway over BALK_T, counted only if the goal was walled off some time in it (a ranged foe holding its
	# distance in the open is not balked; a foe jittering at a shut gate sees the line clear now and then)
	if _balk_pos == Vector3.INF:
		_balk_pos = pos
	_balk += dt
	_balk_walled = _balk_walled or blocked
	if _balk >= BALK_T:
		_balked = (_balk_walled or (gives_up and _stalls >= STALLS)) and Vector2(pos.x - _balk_pos.x, pos.z - _balk_pos.z).length() < 2.5
		_balk_pos = pos
		_balk = 0.0
		_balk_walled = false
	_collect()
	if not ready():
		if not pts.is_empty():
			reset()
		return Vector3.INF
	if not pts.is_empty() and Vector2(goal.x - _goal.x, goal.z - _goal.z).length() > 8.0:
		reset()                                 # a different errand (chase -> home, a teleport): old corners are void
	var need := blocked or stalled
	_ask_low = not blocked
	if pts.is_empty():
		if not need or _since < _wait:
			return Vector3.INF
		_query(pos, goal)
	else:
		if need:
			_clear = 0
			# a moving goal, a stall or a path used up: ask again, but not more than every REQUERY
			if _since >= _wait and (stalled or idx >= pts.size() or Vector2(goal.x - _goal.x, goal.z - _goal.z).length() > 1.5):
				_query(pos, goal)
		else:
			_clear += 1
			if _clear >= CLEAR_THINKS and (not _held or Vector2(goal.x - _goal.x, goal.z - _goal.z).length() > 3.0):
				pts = PackedVector3Array()
				return Vector3.INF
	stalled = false
	while idx < pts.size():
		if Vector2(pts[idx].x - pos.x, pts[idx].z - pos.z).length() < CORNER_R:
			idx += 1
		else:
			return pts[idx]
	pts = PackedVector3Array()                  # arrived: straight line for the last stretch
	return Vector3.INF


## The path is searched on a worker thread (a search was 0.2-25 ms of the physics tick on the main thread): asked at
## one think, taken up at the next if it is done (else the previous corners are kept and it is looked at again later).
var _task := -1
var _task_from := Vector3.ZERO
var _task_goal := Vector3.ZERO
var _task_r: NavigationPathQueryResult3D
var _task_us: Array                      ## [usec the search took] (an Array: the worker's lambda writes into it)
const MAX_IN_FLIGHT := 4                 ## searches running at once over every agent (so a crowd cannot fill the worker pool)
static var _running: Array[int] = []     ## main thread only: the searches asked and not yet seen finished (pruned at each ask:
                                         ## a sleeping agent that never collects its finished search does not hold a place)


func _query(pos: Vector3, goal: Vector3) -> void:
	_since = 0.0
	if _goal == Vector3.INF or Vector2(goal.x - _goal.x, goal.z - _goal.z).length() > 6.0:
		_wait = REQUERY                           # a new errand: ask freely again
	_goal = goal
	_clear = 0
	if _task >= 0:
		return                                    # one search at a time
	_running = _running.filter(func(id: int) -> bool: return not TaskLedger.done(id))
	if _running.size() >= MAX_IN_FLIGHT:
		return                                    # the pool is busy with other agents' searches: asked again at a later think
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = pos
	q.target_position = goal
	q.path_search_max_polygons = maxi(4096, int(Vector2(goal.x - pos.x, goal.z - pos.z).length() * float(POLYS_PER_M)))
	var r := NavigationPathQueryResult3D.new()
	var us := [0]
	_task_r = r
	_task_us = us
	_task_from = pos
	_task_goal = goal
	_task_low = _ask_low
	_task = TaskLedger.add(_search.bind(q, r, us), "NavAssist path")
	_running.append(_task)
	queries += 1
	_wait = minf(_wait * 2.0, WAIT_MAX)       # until a query earns its corners, each waits twice as long


## The worker's half of a search: a static method, so the task holds no lambda of this script (perf audit PERF-1, row C).
static func _search(q: NavigationPathQueryParameters3D, r: NavigationPathQueryResult3D, us: Array) -> void:
	var t := Time.get_ticks_usec()
	NavigationServer3D.query_path(q, r)
	us[0] = Time.get_ticks_usec() - t


## The search asked at the last think: its corners taken up now (dropped if the errand changed meanwhile).
func _collect() -> void:
	if _task < 0:
		return
	if not TaskLedger.done(_task):
		return                                    # still searching: the corners in hand are kept, looked at again next think
	_running.erase(_task)                     # (a waited task's id is gone from the pool: never asked about again)
	TaskLedger.wait(_task)
	_task = -1
	query_usec += int(_task_us[0])
	if Vector2(_goal.x - _task_goal.x, _goal.z - _task_goal.z).length() > 6.0:
		return                                    # a different errand since it was asked
	_take(_task_from, _task_goal, _task_r.path)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		_running.erase(_task)
		TaskLedger.wait(_task)      # (a freed agent's search is let finish, not leaked)


func _take(pos: Vector3, goal: Vector3, p: PackedVector3Array) -> void:
	if p.size() < 2:
		pts = PackedVector3Array()                # unreachable on the mesh: flat steering
		return
	# a path that never leaves the straight line (by more than BEND m) has nothing to teach flat steering,
	# and walking its stale, collinear corners fights the local wall-following round a wall the mesh does
	# not know (a gate, a briar): the mesh only helps where it bends
	var a2 := Vector2(pos.x, pos.z)
	var line := Vector2(goal.x, goal.z) - a2
	var ll := line.length()
	var bend := 0.0
	if ll > 0.1:
		for q in p:
			bend = maxf(bend, absf(line.cross(Vector2(q.x, q.z) - a2)) / ll)
	if bend < BEND:
		pts = PackedVector3Array()
		return
	pts = p
	idx = 1
	_held = _task_low
	_wait = REQUERY
