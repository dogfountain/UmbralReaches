class_name Sway
extends Node3D
## r36: a thing that hangs, turns or rings, posed every drawn frame (not on the physics tick).
## Its children are built around its origin, the pivot: a lantern's hook, a crane's sheave, a
## wheel's axle, a bell's headstock. The wind (Weather's gusts, `Sway.wind`) swings the hanging
## things harder; a bell can be rung (`ring()`). Past its `reach` from the camera it holds its pose and
## costs nothing but a distance check every half second.
##   var s := Sway.hang(parent, pivot_world, yaw, 0.05, 2.4)  # then add children around (0, 0, 0)

const TickPhase := preload("res://core/util/tick_phase.gd")
const Blows := preload("res://core/world/reactive/blows.gd")
const ClothFree := preload("res://core/world/reactive/cloth_free.gd")
const KICK := 0.5              ## rad: how far the hardest blow close by swings a hanging thing (a flag round its pole: as far)
const LEAN := 0.12             ## rad a thing that hangs is held out down the wind, times the wind squared (a gale: 0.27)
enum { HANG, SPIN, BELL, FLAG, AFLOAT }

## Weather (core/life/wildlife/weather.gd) writes its gust here, 0 (still) .. ~1.6 (a storm).
static var wind := 0.3
## The wind's heading as a yaw (Basis(UP, yaw) turns local +x to the wind): written by core/world/reactive/reactive_world.gd from
## Weather's wind. A flag turns to it, a lantern leans from it.
static var wind_yaw := -0.6435

var mode := HANG
var amp := 0.05                 ## HANG/BELL: radians of swing at calm air
var period := 2.4               ## HANG/BELL: seconds per swing
var spin := 0.0                 ## SPIN: radians per second about `axis`
var axis := Vector3.RIGHT       ## SPIN: local axis
var lead := false               ## FLAG: it swings round its pole to stream down the wind
var _base_yaw := 0.0
var _turn := 0.0
var hinge := false              ## HANG: it turns about its own z alone (a sign on its bracket's rings)
var wind_k := 1.0               ## how much the wind adds (a heavy block barely, a lantern a lot)
const FAR := 45.0
var reach := FAR                ## m from the camera past which it holds its pose: a wheel or a flag is seen turning from farther than a lantern's swing
var _air := -1.0                ## the wind as it has reached this one (eased: the gust itself steps as a front changes)

var _base := Basis.IDENTITY
var _at := Vector3.ZERO         ## AFLOAT: where it lies in still water
var _t := 0.0
var _ring := 0.0
var _far := false
var _check := 0.0
var _seen := 0                  ## the blows it has answered (blows.gd)
var _k := Vector2.ZERO          ## the blow's swing: angles about its own x and z (a flag: about its pole, in x), a damped pendulum's
var _kv := Vector2.ZERO
var _kicked := false


static func hang(parent: Node, at: Vector3, yaw := 0.0, a := 0.05, per := 2.4, wk := 1.0) -> Sway:
	var s := Sway.new()
	s.mode = HANG
	s.amp = a
	s.period = per
	s.wind_k = wk
	return _place(s, parent, at, yaw)


static func turner(parent: Node, at: Vector3, yaw: float, ax: Vector3, rate: float) -> Sway:
	var s := Sway.new()
	s.mode = SPIN
	s.axis = ax.normalized()
	s.spin = rate
	s.reach = 140.0
	return _place(s, parent, at, yaw)


static func bell(parent: Node, at: Vector3, yaw := 0.0, per := 2.0) -> Sway:
	var s := Sway.new()
	s.mode = BELL
	s.amp = 0.012
	s.period = per
	s.wind_k = 0.3
	return _place(s, parent, at, yaw)


## A cloth flag on a pole, held by its edge at `at` (the middle of its height), `yaw` the way it lies in still air: the node swings it round
## the pole until it streams down the wind and takes a blow's kick; the wave that runs out along the cloth, and its droop in still air, are the
## cloth shader's (reactive/cloth_free.gdshaderinc). (24 Dec: it was 4 to 6 stiff boards hinged edge to edge, a node and a script call
## each, that turned at most 34 degrees toward the wind and stood frozen past 45 m, where a flag is still plain to see.)
static func flag(parent: Node, at: Vector3, yaw: float, _key: String, size: Vector2, _segs := 6) -> Sway:
	var s := Sway.new()
	s.mode = FLAG
	s.period = 1.6
	s.lead = true
	s.reach = 110.0
	_place(s, parent, at, yaw)
	s.name = "Flag"
	s._base_yaw = atan2(-s.global_basis.x.z, s.global_basis.x.x)
	var m := MeshInstance3D.new()
	m.mesh = ClothFree.flag(size)
	m.material_override = ClothFree.mat()
	m.extra_cull_margin = size.x                 # (it streams and droops out of its flat sheet's box)
	m.visibility_range_end = 110.0
	m.visibility_range_end_margin = 10.0
	m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	s.add_child(m)
	return s


## A moored boat: it lifts and rolls a little on the water, more as the wind gets up, and a blow close by rocks it. Its solid stays where it
## is (a few centimetres: nobody's feet see it).
static func afloat(parent: Node, at: Vector3, yaw := 0.0, per := 3.4) -> Sway:
	var s := Sway.new()
	s.mode = AFLOAT
	s.period = per
	s.reach = 80.0
	return _place(s, parent, at, yaw)


static func _place(s: Sway, parent: Node, at: Vector3, yaw: float) -> Sway:
	s.name = "Sway"
	parent.add_child(s)
	s.global_position = at
	s.global_basis = Basis(Vector3.UP, yaw)
	s._base = s.basis
	s._at = s.position
	s._base_yaw = atan2(-s.global_basis.x.z, s.global_basis.x.x)
	# each one on its own beat: the phase from where it stands
	s._t = fposmod(at.x * 1.731 + at.z * 2.417, 37.0)
	return s


## Builds `k` (an OssKit filled around (0, 0, 0)) as meshes under this pivot, so they swing with it.
func take(k: OssKit, far := 70.0) -> void:
	k.commit(self, "SwayBody")
	for c in get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = far
			(c as GeometryInstance3D).visibility_range_end_margin = 8.0
		elif c is StaticBody3D:
			c.queue_free()                       # nothing that moves keeps a static collider


## A bell: a swing that dies away over ~12 s (k 1 = a full peal).
func ring(k := 1.0) -> void:
	_ring = maxf(_ring, k)
	_far = false
	_wake()


func _ready() -> void:
	_seen = Blows.count
	_check = TickPhase.first(self, 0.5)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


var _nap: SceneTreeTimer = null  ## while far: the engine timer that wakes it for its next look


## Back from a nap (its timer, or a ring): its clock takes the game time it slept, so the swing's phase is as if
## it had run, and it looks again at once.
func _wake(tm: SceneTreeTimer = null) -> void:
	if _nap == null or (tm != null and tm != _nap):
		return
	_t += _nap.get_meta(&"len", 0.0) - maxf(_nap.time_left, 0.0)
	_nap = null
	_check = 0.0
	set_process(true)


func _process(dt: float) -> void:
	_t += dt
	_check -= dt
	if _check <= 0.0:
		_check = TickPhase.next(_check, 0.5)
		var cam := get_viewport().get_camera_3d()
		_far = cam != null and cam.global_position.distance_squared_to(global_position) > reach * reach and _ring <= 0.0
	if _far:
		# no script call a frame till the next look (an engine timer wakes it): 83 of them, nearly all far
		set_process(false)
		_nap = get_tree().create_timer(_check, false)
		_nap.set_meta(&"len", _check)
		_nap.timeout.connect(_wake.bind(_nap), CONNECT_ONE_SHOT)     # one-shot: a bind of the timer into its own signal held it forever (147 timers a second leaked, 23 Nov)
		return
	_air = wind if _air < 0.0 else lerpf(_air, wind, minf(dt * 1.5, 1.0))
	var w := TAU / period
	if _seen != Blows.count:
		_blown(w)
	if _kicked:
		var h := minf(dt, 0.04)
		_kv += (_k * -(w * w) - _kv * (0.55 * w)) * h
		_k += _kv * h
		if _k.length_squared() < 2e-6 and _kv.length_squared() < 2e-5:
			_kicked = false
			_k = Vector2.ZERO
	match mode:
		HANG:
			var g := amp * (0.6 + _air * 1.4 * wind_k)
			# the wind holds it out from its hook, harder as it gusts, and it swings about that and not about the plumb line
			var out := LEAN * _air * _air * wind_k * (0.8 + 0.2 * sin(_t * 0.9 + sin(_t * 0.31)))
			var wy := wind_yaw - _base_yaw
			var ax := sin(_t * w) * g + sin(_t * w * 0.37 + 1.3) * g * 0.35
			var az := sin(_t * w * 0.88 + 0.7) * g * 0.6
			basis = _base * Basis.from_euler(Vector3(0.0 if hinge else ax + _k.x + sin(wy) * out, 0.0, az + _k.y + cos(wy) * out))
		SPIN:
			basis = _base * Basis(axis, fposmod(_t * spin, TAU))
		FLAG:
			if lead:
				# round its pole to stream down the wind: quick in a gale, hardly at all in still air
				var pull := clampf((_air - 0.08) * 1.6, 0.0, 1.0)
				_turn += wrapf(wrapf(wind_yaw - _base_yaw, -PI, PI) * pull - _turn, -PI, PI) * minf(dt * (0.3 + 1.6 * _air), 1.0)
			basis = _base * Basis(Vector3.UP, _turn + _k.x + sin(_t * w * 0.6) * (0.03 + 0.1 * _air) + sin(_t * w * 1.7 + 0.9) * 0.05 * _air)
		AFLOAT:
			var h := 0.35 + _air
			position = _at + Vector3.UP * ((sin(_t * w) * 0.018 + sin(_t * w * 1.63 + 1.1) * 0.008) * h)
			basis = _base * Basis.from_euler(Vector3((sin(_t * w * 0.81 + 0.7) * 0.007) * h, sin(_t * 0.23) * 0.012 * h, (sin(_t * w * 0.93 + 0.4) * 0.02 + sin(_t * w * 2.1) * 0.005) * h + _k.y * 0.35))
		BELL:
			_ring = maxf(0.0, _ring - dt * 0.08)
			var a := amp * (0.6 + _air * 1.4 * wind_k) + 0.55 * _ring * _ring
			basis = _base * Basis(Vector3.RIGHT, sin(_t * w) * a)


## A hard blow near by (blows.gd) swings it out, away from the blow; what already swings takes it on top.
func _blown(w: float) -> void:
	var from := _seen
	_seen = Blows.count
	if mode != HANG and mode != FLAG and mode != AFLOAT:
		return
	for n in mini(Blows.count - from, Blows.N):
		var i := (Blows.count - 1 - n) % Blows.N
		var off := global_position - Blows.at[i]
		var far := Blows.reach[i] * 1.6 + 1.0
		var d := off.length()
		if d >= far or Blows.age[i] >= Blows.LIFE:
			continue
		off.y = 0.0
		var push := KICK * Blows.hard[i] * (1.0 - d / far) * w
		var out := global_basis.orthonormalized().inverse() * (off.normalized() if off.length_squared() > 0.01 else Vector3.RIGHT)
		if mode != FLAG:
			_kv += Vector2(-out.z, out.x) * push * clampf(wind_k, 0.2, 1.0)      # (what hangs down goes out: a turn about up x out)
		else:
			_kv.x += (-signf(out.z) if absf(out.z) > 0.05 else 1.0) * push
		_kicked = true
