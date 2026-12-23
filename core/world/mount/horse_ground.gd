extends RefCounted
## How a ridden horse stands on the ground (horse.gd drives it; this holds the two heights and their follow, and reads the
## ground under each hoof for the rig's legs: hooves()).
## The body rides on two supports, the ground under its fore hooves and under its hind: its height is their mean and its
## pitch their difference, so a ledge is climbed forehand first and the hooves stand on what is under THEM, not on what is
## under the saddle. Each support follows its ground with no step and no lag:
##   a slope   its own rise is taken up as a pace (`ACC`: a ground that keeps rising is kept up with exactly; a spring
##             alone trails a slope by twice its rise over the spring's rate: at a gallop up 12 degrees the horse rode
##             15 cm in the ground, and down it 45 cm over it, far enough to count as a fall)
##   a step    what is left over (a ledge, a kerb, a landing) is closed by a critically damped spring (`W`): the height
##             and its speed are both continuous, so no frame is a jump
## (2 Dec: one spring on the ground under the horse's middle, floored 15 cm under it: a ledge met with no hop, a walk's
## pace or the moment after a landing, was a 39 cm rise in one tick; a 30 cm step 15.)
## Load by path (no class_name): const Ground := preload("res://core/world/mount/horse_ground.gd")

const W := 14.0                    ## /s: a step is closed at this rate (half of it in 0.12 s, a 54 cm ledge at most 4 cm a tick)
const ACC := 40.0                  ## m/s^2: how fast a support takes up, and lets go of, a slope's pace
const RAMP := 0.84                 ## a rise ahead is met as a ramp this steep (40 degrees): the hoof lifts to it before it is there
const BELLY := 0.4                 ## m (a palfrey's): no support stands lower than this under the ground beneath the saddle
const FAR := 1.5                   ## m: a support this far from its ground was moved by another hand; it is set there

const FORE_AT := 0.85              ## m (a palfrey's) the fore hooves stand ahead of the horse's middle, and the hind behind it
const HIND_AT := 0.8
const AHEAD := 0.067               ## s: a swinging hoof's ground is read this far ahead of it (its follow's own lag: HorseRig.HOOF_W)
const SWING_N := 3                 ## points read along a swinging hoof's way to where it is set down
const SWING_MAX := 1.2             ## m (a palfrey's): the most of that way read
const HOOF_PACE := 4.0             ## m/s: a hoof's ground changing faster than this against the plane is a step, not a pace

var under := 0.0                   ## the ground under the horse's middle, this tick
var _h := Vector2.ZERO             ## the supports' heights (x fore, y hind; world y)
var _ev := Vector2.ZERO            ## the speed each closes its step at
var _vt := Vector2.ZERO            ## the slope's pace each has taken up
var _g := Vector2.ZERO             ## the ground under each a tick ago
var _out := NAN                    ## the height last given: another one now, and the horse was set down, landed or moved
var _hoof: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]      ## where each hoof was a tick ago
var _hoof_d: Array[float] = [NAN, NAN, NAN, NAN]                                      ## and its ground over the plane
var _lie := Vector2.ZERO           ## lie(): the last reading, where it was taken, and the frames still to read
var _lie_at := Vector3.INF
var _lie_left := 0
var _rest_at := Vector3.INF        ## rest(): the place and tilt the hooves were last read for, and the readings still due
var _rest_tilt := Vector2.ZERO
var _rest_left := 0


## The tick's standing, after the Horse `h` (heading `f`) has moved: on the ground its height is set from the two supports;
## in the air it keeps its own (the leap, the fall). -> the ground a leap comes down on: where the hooves will stand, the
## forehand's on a bank met in the air.
func stand(h: Variant, f: Vector3, dt: float) -> float:
	var node := h as Node3D
	var sc: float = h._scale()
	var climb := float(h._d.climb)
	var at := node.global_position
	under = (h._ground(at) as Vector3).y
	var pf := at + f * FORE_AT * sc
	var fore: float = h._slope_rise(pf, under, climb)
	var hind: float = h._slope_rise(at - f * HIND_AT * sc, under, climb)
	if bool(h._air):
		_out = NAN
		_h.y = _h.x                    # (level, until it stands again)
		return under + 0.5 * (fore + hind)
	# a rise or a drop within 0.7 m ahead of the fore hooves, or between the hind and the middle, is met as a ramp: the hoof
	# lifts to a step before it is there, and the forehand is already coming down as a hoof is set over an edge. A rise or
	# a drop taller than `climb` is no ground to stand on (a wall, a fall: _slope_rise), and no support hangs far under the
	# ground beneath the saddle (a boulder between the legs)
	var hi := -INF
	var lo := INF
	for d: float in [0.35, 0.7]:
		var r: float = h._slope_rise(pf + f * d, under, climb)
		hi = maxf(hi, r - RAMP * d)
		lo = minf(lo, r + RAMP * d)
	fore = clampf(fore, hi, maxf(hi, lo))
	var mid := 0.5 * HIND_AT * sc
	var rm: float = h._slope_rise(at - f * mid, under, climb)
	hind = clampf(hind, rm - RAMP * mid, rm + RAMP * mid)
	var to := Vector2(under + maxf(fore, -BELLY * sc), under + maxf(hind, -BELLY * sc))
	node.global_position.y = _step(at.y, to, FORE_AT * sc, HIND_AT * sc, float(h.speed), dt)
	return under


func _step(y: float, to: Vector2, fore_at: float, hind_at: float, speed: float, dt: float) -> float:
	if is_nan(_out) or absf(y - _out) > 0.0005:
		_h = Vector2(y, y)             # from where it is: a landing is closed as a step is
		_ev = Vector2.ZERO
		_vt = Vector2.ZERO
		_g = to
	var top := speed + 0.5           # (no slope rises faster than the horse goes: a ledge's whole height in a tick is no pace)
	var ex := exp(-W * dt)
	for i in 2:
		_vt[i] = move_toward(_vt[i], clampf((to[i] - _g[i]) / maxf(dt, 0.0001), -top, top), ACC * dt)
		var e := _h[i] + _vt[i] * dt - to[i]
		if absf(e) > FAR:
			e = 0.0
			_ev[i] = 0.0
		var j := _ev[i] + W * e
		_h[i] = to[i] + (e + j * dt) * ex
		_ev[i] = (_ev[i] - W * j * dt) * ex
	_g = to
	_out = (_h.x * hind_at + _h.y * fore_at) / (fore_at + hind_at)
	return _out


## The lie of the ground under a horse nobody rides (pitch + nose up, roll + right side up), from the ground's normal. Read
## only while it has moved since the last reading (and a few frames after: off the physics tick the ray answers late).
func lie(h: Variant) -> Vector2:
	var node := h as Node3D
	var at := node.global_position
	if at.distance_squared_to(_lie_at) > 0.0025:
		_lie_at = at
		_lie_left = 4
	if _lie_left > 0:
		_lie_left -= 1
		var n: Vector3 = h.late.normal(at)
		var b := node.global_basis.orthonormalized()
		_lie = Vector2(atan2(n.dot(b.z), n.y), atan2(-n.dot(b.x), n.y))
	return _lie


## A horse nobody rides, standing: its hooves' ground is read while it moves or settles to the slope, a few times more,
## and then held (no rays).
func rest(h: Variant) -> void:
	var node := h as Node3D
	if node.global_position.distance_squared_to(_rest_at) > 0.0001 or (h._tilt as Vector2).distance_squared_to(_rest_tilt) > 0.00001:
		_rest_at = node.global_position
		_rest_tilt = h._tilt
		_rest_left = 8             # (the legs are posed after the first reading: the later ones are of where they are drawn)
	if _rest_left > 0:
		Phys.at_tick(_read.bind(h))


func _read(h: Variant) -> void:
	if is_instance_valid(h):
		_rest_left -= 1
		hooves(h)


## The pitch the two supports stand at (rad, + nose up), `base` metres apart.
func pitch(base: float) -> float:
	return atan2(_h.x - _h.y, base)


## Each hoof's own ground against the plane the body stands on (this tick's place and tilt), for the rig's legs
## (HorseRig.hoof_dy: the leg is lifted or let down to it). A swinging hoof's is the higher of the ground under it and the
## ground it is about to be over, so it clears a step's edge and does not reach down before it is past one. A drop, or a
## rise taller than the horse climbs, is no ground for a hoof: it keeps to the plane there.
func hooves(h: Variant) -> void:
	var node := h as Node3D
	var xf: Transform3D = node.global_transform * Transform3D(h._tilt_basis(h._tilt) as Basis, Vector3.ZERO)
	var sc: float = h._scale()
	if bool(h._air):
		for i in 4:
			_hoof[i] = Vector3.INF
			_hoof_d[i] = NAN
			h._rig.hoof_dy[i] = 0.0
			h._rig.hoof_vy[i] = 0.0
			h._rig.hoof_gy[i] = NAN
		return
	for i in 4:
		var at: Vector3 = xf.affine_inverse() * (h._rig.hoof_at[i] as Vector3)
		var flat := xf * Vector3(at.x, 0.0, at.z)        # the plane under the hoof, where it is drawn
		var was := _hoof[i]
		_hoof[i] = flat
		var d := (h._ground(Vector3(flat.x, node.global_position.y, flat.z)) as Vector3).y - flat.y
		var go := (flat - was) * AHEAD * float(Engine.physics_ticks_per_second) if was != Vector3.INF else Vector3.ZERO
		if Vector2(go.x, go.z).length() > 0.05 and go.length() < 1.0:
			var next := flat + go          # (on the plane still: each ground against the plane at its own place, so a slope is none)
			d = maxf(d, (h._ground(Vector3(next.x, node.global_position.y, next.z)) as Vector3).y - next.y)
			# and the rest of its swing, to where it will be set down (2 Dec: read only AHEAD, a hoof that lifted at a ledge's foot
			# found the ledge a frame before its corner and the follow's lag cut it, 26 cm for four frames at a walk): the
			# highest ground on its way is its ground from lift-off, so it rises over the edge as it comes forward
			var rem: float = h._rig.hoof_rem[i]
			if rem > AHEAD:
				var way := go * (rem / AHEAD)
				if way.length() > SWING_MAX * sc:
					way = way.normalized() * SWING_MAX * sc
				for k in range(1, SWING_N + 1):
					var q := flat + way * (float(k) / SWING_N)
					var dq := (h._ground(Vector3(q.x, node.global_position.y, q.z)) as Vector3).y - q.y
					if dq < float(h._d.climb):
						d = maxf(d, dq)
		var ok := d > -0.5 * sc and d < float(h._d.climb)
		# (its pace: a steady one is a tilted plane or a slope's crease passing; a step's whole height in a tick is none)
		var rate := (d - _hoof_d[i]) * float(Engine.physics_ticks_per_second) if ok and not is_nan(_hoof_d[i]) else 0.0
		_hoof_d[i] = d if ok else NAN
		h._rig.hoof_dy[i] = d if ok else 0.0
		h._rig.hoof_vy[i] = rate if absf(rate) < HOOF_PACE else 0.0
		h._rig.hoof_gy[i] = flat.y + d if ok else NAN
