extends RefCounted
## A horse's rays for rendered frames, with physics on its own thread (core/util/phys.gd): the ground under a paddock
## stroll or a riderless fall, the surface under its footfalls, and its paddock's next point and fence ray. Asked off the
## physics tick they are answered from the latest one, or done on the next; single-threaded, at once (as before).
## One per Horse (`horse.late`). Load by path: const HorseLate := preload("res://core/world/mount/horse_late.gd")

const Paddock := preload("res://core/world/mount/horse_paddock.gd")
const Foley := preload("res://core/vfx/foley.gd")

var h                                    ## the Horse (untyped: it reads the horse's own state)
var _want := Vector3.INF
var _at := Vector3.INF                   ## the ground found on the latest tick, and its normal
var _n := Vector3.UP


func _init(horse: Node3D) -> void:
	h = horse


## The ground under `at`: on a tick the ray (Horse._ground); off it the plane of the ground the latest tick found,
## carried to `at` (a horse walks a few cm between ticks; the height is eased after), and the ray is asked again.
func ground(at: Vector3) -> Vector3:
	if Phys.open():
		return h._ground(at)
	_want = at
	Phys.at_tick(_sample)
	if _at == Vector3.INF:
		return at
	var dy := (_n.x * (at.x - _at.x) + _n.z * (at.z - _at.z)) / maxf(_n.y, 0.3)
	return Vector3(at.x, _at.y - dy, at.z)


## The ground's normal under `at` (now on a tick, else the latest tick's).
func normal(at: Vector3) -> Vector3:
	_want = at
	if Phys.open():
		_sample()
	else:
		Phys.at_tick(_sample)
	return _n


func _sample() -> void:
	var sp := Phys.space(h)
	if sp == null or _want == Vector3.INF:
		return
	var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(_want + Vector3.UP * 3.0, _want + Vector3.DOWN * 8.0, Layers.WORLD))
	_at = (hit.position as Vector3) if not hit.is_empty() else _want + Vector3.DOWN * 60.0
	_n = (hit.normal as Vector3) if not hit.is_empty() else Vector3.UP


## The surface under its hooves, read on the tick.
func read_surface() -> void:
	h._surf = Foley.surface_at(Phys.space(h), (h as Node3D).global_position)


## The paddock's next point, picked on the physics tick (its six rays): Paddock.step stands the horse meanwhile.
func paddock_pick() -> void:
	var wd: Dictionary = h._wd
	if wd.has("home"):
		wd["goal"] = Paddock._pick(h, wd.home as Vector3)
	wd["picking"] = false


## The paddock's fence ray, on the physics tick: something solid ahead and it picks another point.
func paddock_fence() -> void:
	var sp := Phys.space(h)
	var wd: Dictionary = h._wd
	if sp == null or not wd.has("home"):
		return
	var node := h as Node3D
	var pos := node.global_position
	var fwd := Vector3(-sin(node.global_rotation.y), 0.0, -cos(node.global_rotation.y))
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.9, pos + Vector3.UP * 0.9 + fwd * 1.8, Layers.WORLD | Layers.PROPS)
	if not sp.intersect_ray(q).is_empty():
		paddock_pick()
