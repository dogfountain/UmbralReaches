class_name Sway
extends Node3D
## r36: a thing that hangs, turns or rings, posed every drawn frame (not on the physics tick).
## Its children are built around its origin, the pivot: a lantern's hook, a crane's sheave, a
## wheel's axle, a bell's headstock. The wind (Weather's gusts, `Sway.wind`) swings the hanging
## things harder; a bell can be rung (`ring()`). Past FAR from the camera it holds its pose and
## costs nothing but a distance check every half second.
##   var s := Sway.hang(parent, pivot_world, yaw, 0.05, 2.4)  # then add children around (0, 0, 0)

const TickPhase := preload("res://core/util/tick_phase.gd")
const Blows := preload("res://core/world/reactive/blows.gd")
const KICK := 0.5              ## rad: how far the hardest blow close by swings a hanging thing (a flag's strip: a third of it, and they add up)
enum { HANG, SPIN, BELL, FLAG }

## Weather (core/life/wildlife/weather.gd) writes its gust here, 0 (still) .. ~1.6 (a storm).
static var wind := 0.3
## The wind's heading as a yaw (Basis(UP, yaw) turns local +x to the wind): written by core/world/reactive/reactive_world.gd from
## Weather's wind. A flag's lead strip turns toward it, so cloth streams downwind and not along its authored yaw.
static var wind_yaw := -0.6435

var mode := HANG
var amp := 0.05                 ## HANG/BELL: radians of swing at calm air
var period := 2.4               ## HANG/BELL: seconds per swing
var spin := 0.0                 ## SPIN: radians per second about `axis`
var axis := Vector3.RIGHT       ## SPIN: local axis
var lead := false               ## FLAG: the strip at the pole: it also swings round toward the wind
var _base_yaw := 0.0
var _turn := 0.0
var wind_k := 1.0               ## how much the wind adds (a heavy block barely, a lantern a lot)
const FAR := 45.0

var _base := Basis.IDENTITY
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
	return _place(s, parent, at, yaw)


static func bell(parent: Node, at: Vector3, yaw := 0.0, per := 2.0) -> Sway:
	var s := Sway.new()
	s.mode = BELL
	s.amp = 0.012
	s.period = per
	s.wind_k = 0.3
	return _place(s, parent, at, yaw)


## A cloth banner on a pole: `segs` strips chained edge to edge, each turning a little about the
## one before it with a lag, so a wave runs out along the cloth (stronger in the gusts). One shared
## strip mesh; returns the root at the pole.
static func flag(parent: Node, at: Vector3, yaw: float, key: String, size: Vector2, segs := 6) -> Sway:
	var w := size.x / float(segs)
	var kt := OssKit.new()
	kt.keep_lanes = false
	kt.box(key, Vector3(w * 0.5, 0, 0), Vector3(w * 1.04, size.y, 0.025), Basis.IDENTITY, false, 0.45)
	var tmp := Node3D.new()
	kt.commit(tmp, "x")
	var strip: MeshInstance3D = null
	for c in tmp.get_children():
		if c is MeshInstance3D:
			strip = c
	var root: Sway = null
	var prev: Node = parent
	for i in segs:
		var s := Sway.new()
		s.mode = FLAG
		s.amp = 0.1 + 0.03 * float(i)
		s.period = 1.6
		s.name = "Flag%d" % i
		prev.add_child(s)
		if i == 0:
			s.global_position = at
			s.global_basis = Basis(Vector3.UP, yaw)
		else:
			s.position = Vector3(w, 0, 0)
		s._base = s.basis
		if i == 0:
			s.lead = true
			s._base_yaw = atan2(-s._base.x.z, s._base.x.x)
		s._t = 0.55 * float(segs - i) + fposmod(at.x * 1.7 + at.z, 9.0)   # the wave runs outward
		var m := MeshInstance3D.new()
		m.mesh = strip.mesh
		m.material_override = strip.material_override
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 110.0
		s.add_child(m)
		if root == null:
			root = s
		prev = s
	tmp.free()
	return root


static func _place(s: Sway, parent: Node, at: Vector3, yaw: float) -> Sway:
	s.name = "Sway"
	parent.add_child(s)
	s.global_position = at
	s.global_basis = Basis(Vector3.UP, yaw)
	s._base = s.basis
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
		_far = cam != null and cam.global_position.distance_squared_to(global_position) > FAR * FAR and _ring <= 0.0
	if _far:
		# no script call a frame till the next look (an engine timer wakes it): 83 of them, nearly all far
		set_process(false)
		_nap = get_tree().create_timer(_check, false)
		_nap.set_meta(&"len", _check)
		_nap.timeout.connect(_wake.bind(_nap), CONNECT_ONE_SHOT)     # one-shot: a bind of the timer into its own signal held it forever (147 timers a second leaked, 23 Nov)
		return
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
			var g := amp * (0.6 + wind * 1.4 * wind_k)
			var ax := sin(_t * w) * g + sin(_t * w * 0.37 + 1.3) * g * 0.35
			var az := sin(_t * w * 0.88 + 0.7) * g * 0.6
			basis = _base * Basis.from_euler(Vector3(ax + _k.x, 0.0, az + _k.y))
		SPIN:
			basis = _base * Basis(axis, fposmod(_t * spin, TAU))
		FLAG:
			var f := amp * (0.35 + wind * 1.5)
			var turn := 0.0
			if lead:
				# a flag on its pole swings to stream downwind (up to ~34 degrees off its authored way, more in a stronger wind), eased
				var want := clampf(wrapf(wind_yaw - _base_yaw, -PI, PI), -0.6, 0.6) * clampf(0.2 + wind * 0.6, 0.0, 1.0)
				_turn = lerpf(_turn, want, minf(dt * 1.2, 1.0))
				turn = _turn
			basis = _base * Basis(Vector3.UP, turn + _k.x + sin(_t * w) * f + sin(_t * w * 2.3 + 0.9) * f * 0.3)
		BELL:
			_ring = maxf(0.0, _ring - dt * 0.08)
			var a := amp * (0.6 + wind * 1.4 * wind_k) + 0.55 * _ring * _ring
			basis = _base * Basis(Vector3.RIGHT, sin(_t * w) * a)


## A hard blow near by (blows.gd) swings it out, away from the blow; what already swings takes it on top.
func _blown(w: float) -> void:
	var from := _seen
	_seen = Blows.count
	if mode != HANG and mode != FLAG:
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
		if mode == HANG:
			_kv += Vector2(-out.z, out.x) * push * clampf(wind_k, 0.2, 1.0)      # (what hangs down goes out: a turn about up x out)
		else:
			_kv.x += (-signf(out.z) if absf(out.z) > 0.05 else 1.0) * push * 0.33
		_kicked = true
