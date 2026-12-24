class_name PhysLate
extends RefCounted
## Physics queries asked from a rendered frame (_process) by code that draws every frame: a camera boom, an aim ring, a
## cinematic lens. With physics on its own thread (core/util/phys.gd) a query cannot run there. Each query here is asked
## under a key: in the physics window, or single-threaded, it runs at once as before; outside it the answer is the one this
## key got on the latest physics tick, and the query is asked again, exactly as the frame asked it, at the start of the next
## physics frame. A frame then sees answers one or two frames old (8-16 ms at 120 fps), well inside the easing the callers
## already have. A key never answered yet reads as "nothing in the way" ({} / [] / [1, 1]).
##
##   var _late := PhysLate.new(host)                 # host: the node whose world is queried
##   var hit := _late.ray(1, q)                      # intersect_ray under key 1 (an int: no string built per frame)
##   var hits := _late.shape(2, q, 1)                # intersect_shape
##   var frac := _late.cast(3, q)                    # cast_motion
##   var y: float = _late.fn(4, nav.floor_at, [x, z], INF)   # any query function, `miss` until it has an answer
##   var ok: bool = _late.probe(5, nav.clear, [p], false, p, 0.1)   # fn for a place: `miss` unless its answer is of a place near p

var _host: Node
var _rays := {}          ## key -> PhysicsRayQueryParameters3D (a copy, as last asked)
var _shapes := {}        ## key -> [PhysicsShapeQueryParameters3D copy, max results]
var _casts := {}         ## key -> PhysicsShapeQueryParameters3D copy
var _fns := {}           ## key -> [Callable, args]
var _ans := {}           ## key -> the answer it got on the latest tick
var _fans := {}          ## key -> what fn's function gave on the latest tick
var _fargs := {}         ## key -> the args it gave that for
var _fprev := {}         ## key -> [args, answer] of the tick before (ground: the slope between the two)
var _pat := {}           ## probe key -> the place it was asked about since the last tick
var _fat := {}           ## probe key -> the place its latest answer is of
var _hooked := false
## One copy per key, refreshed on each late ask rather than made new (30 Nov, perf audit: a query object per late query per
## frame); a key's copy is read only at the next tick, and the latest ask is the one that counts.
var _ray_copy := {}      ## key -> PhysicsRayQueryParameters3D
var _shape_copy := {}    ## key -> PhysicsShapeQueryParameters3D (shape())
var _cast_copy := {}     ## key -> PhysicsShapeQueryParameters3D (cast())


func _init(host: Node) -> void:
	_host = host


## Whether the answers are late (physics on its own thread and this is not the physics window).
func late() -> bool:
	return not Phys.open()


func ray(key: int, q: PhysicsRayQueryParameters3D) -> Dictionary:
	var sp := _space_now()
	if sp != null:
		return sp.intersect_ray(q)
	var c: PhysicsRayQueryParameters3D = _ray_copy.get(key)
	if c == null:
		c = PhysicsRayQueryParameters3D.new()
		_ray_copy[key] = c
	c.from = q.from
	c.to = q.to
	c.collision_mask = q.collision_mask
	c.exclude = q.exclude
	c.collide_with_areas = q.collide_with_areas
	c.collide_with_bodies = q.collide_with_bodies
	c.hit_from_inside = q.hit_from_inside
	c.hit_back_faces = q.hit_back_faces
	_rays[key] = c
	_hook()
	var a: Variant = _ans.get(key)
	return a if a is Dictionary else {}


func shape(key: int, q: PhysicsShapeQueryParameters3D, max_results := 32) -> Array[Dictionary]:
	var sp := _space_now()
	if sp != null:
		return sp.intersect_shape(q, max_results)
	_shapes[key] = [_copy(q, _shape_copy, key), max_results]
	_hook()
	var a: Variant = _ans.get(key)
	var out: Array[Dictionary] = []
	if a is Array:
		out.assign(a as Array)
	return out


func cast(key: int, q: PhysicsShapeQueryParameters3D) -> PackedFloat32Array:
	var sp := _space_now()
	if sp != null:
		return sp.cast_motion(q)
	_casts[key] = _copy(q, _cast_copy, key)
	_hook()
	var a: Variant = _ans.get(key)
	return a if a is PackedFloat32Array else PackedFloat32Array([1.0, 1.0])


## A query function (a nav's floor_at or clear, a spawn rule) with `args`: called at once in the window or single-threaded;
## outside it, what it gave on the latest tick for this key's args as last asked, or `miss` until it has given anything.
func fn(key: int, f: Callable, args: Array, miss: Variant) -> Variant:
	if Phys.open():
		return f.callv(args)
	_fns[key] = [f, args]
	_hook()
	return _fans.get(key, miss)


## fn for a question about a place `at` (a walker's next step: is it clear, where is its floor). Outside the window the
## latest answer is used only when the place it was asked about lies within `near` of `at`, else `miss`: a walker's
## answers are of where it stood a tick or two ago, and a key's answer from an earlier walk is of somewhere else (taken
## as this place's, a follower stepped where its probe would have refused it, or teleported to another place's floor).
func probe(key: int, f: Callable, args: Array, miss: Variant, at: Vector3, near: float) -> Variant:
	if Phys.open():
		return f.callv(args)
	_fns[key] = [f, args]
	_pat[key] = at
	_hook()
	var w: Variant = _fat.get(key)
	if not _fans.has(key) or not (w is Vector3) or (w as Vector3).distance_to(at) > near:
		return miss
	return _fans[key]


## A walker's ground for a rendered frame: `f.call(x, z)` (a height that rays the floor) at once in the window or single-
## threaded; outside it the latest tick's height for this key carried along the slope between its last two answers to
## (x, z) (a walker moves centimetres between ticks; a step's edge is held, not extrapolated), `miss` before any, and
## `miss` while the latest answer is of a point further than `near` from (x, z) (a walker stood somewhere else since).
func ground(key: int, f: Callable, x: float, z: float, miss: float, near := INF) -> float:
	if Phys.open():
		return float(f.call(x, z))
	_fns[key] = [f, [x, z]]
	_hook()
	if not _fans.has(key):
		return miss
	var a1: Array = _fargs[key]
	if near < INF and Vector2(x - float(a1[0]), z - float(a1[1])).length() > near:
		return miss
	var y1 := float(_fans[key])
	var pv: Variant = _fprev.get(key)
	if pv is Array:
		var a0: Array = (pv as Array)[0]
		var y0 := float((pv as Array)[1])
		var d := Vector2(float(a1[0]) - float(a0[0]), float(a1[1]) - float(a0[1]))
		var l2 := d.length_squared()
		if l2 > 0.0001 and l2 < 4.0 and absf(y1 - y0) < 0.7 * sqrt(l2):
			var t := Vector2(x - float(a1[0]), z - float(a1[1])).dot(d) / l2
			return y1 + (y1 - y0) * clampf(t, 0.0, 2.0)
	return y1


## Whether `key` has an answer a frame may read now (a first answer waited for, rather than taken as "nothing in the way").
func answered(key: int) -> bool:
	return Phys.open() or _ans.has(key)


## Forget every answer (a teleport, a new shot: the old ones are of another place).
func clear() -> void:
	_ans.clear()
	_fans.clear()
	_fargs.clear()
	_fprev.clear()
	_fat.clear()


func _space_now() -> PhysicsDirectSpaceState3D:
	if not is_instance_valid(_host):
		return null
	return Phys.try_space(_host)


func _hook() -> void:
	if _hooked or not is_instance_valid(_host) or not _host.is_inside_tree():
		return
	_hooked = true
	_host.get_tree().physics_frame.connect(_tick, CONNECT_ONE_SHOT)


## The start of a physics frame: every query the frames asked since the last tick, asked again as they asked it.
func _tick() -> void:
	_hooked = false
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return
	var sp := Phys.space(_host)
	if sp == null:
		return
	for k: int in _rays:
		_ans[k] = sp.intersect_ray(_rays[k] as PhysicsRayQueryParameters3D)
	for k: int in _shapes:
		var e: Array = _shapes[k]
		_ans[k] = sp.intersect_shape(e[0] as PhysicsShapeQueryParameters3D, int(e[1]))
	for k: int in _casts:
		_ans[k] = sp.cast_motion(_casts[k] as PhysicsShapeQueryParameters3D)
	for k: int in _fns:
		var c: Array = _fns[k]
		if (c[0] as Callable).is_valid():
			if _fans.has(k):
				_fprev[k] = [_fargs[k], _fans[k]]
			_fans[k] = (c[0] as Callable).callv(c[1] as Array)
			_fargs[k] = c[1]
			_fat[k] = _pat.get(k, Vector3.INF)
	_rays.clear()
	_shapes.clear()
	_casts.clear()
	_fns.clear()
	_pat.clear()


static func _copy(q: PhysicsShapeQueryParameters3D, pool: Dictionary, key: int) -> PhysicsShapeQueryParameters3D:
	var c: PhysicsShapeQueryParameters3D = pool.get(key)
	if c == null:
		c = PhysicsShapeQueryParameters3D.new()
		pool[key] = c
	if q.shape != null:
		c.shape = q.shape
	else:
		c.shape_rid = q.shape_rid
	c.transform = q.transform
	c.motion = q.motion
	c.margin = q.margin
	c.collision_mask = q.collision_mask
	c.exclude = q.exclude
	c.collide_with_areas = q.collide_with_areas
	c.collide_with_bodies = q.collide_with_bodies
	return c
