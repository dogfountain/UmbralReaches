class_name QuadRig
extends CharacterRig
## Low crawling skeleton for the jumpers (Crawler, Leaper). Same contract Enemy uses on the
## humanoid rig -- animate(vel, on_floor, delta), cast(), socket(), muzzle() -- so Enemy code is
## unchanged. A gait of planted feet: its phase advances with the ground covered, a foot on the ground stays where it stands
## while the body goes over it (the hip and knee are solved to it, whatever the body's bob and pitch), then lifts and is carried
## ahead. A coiled crouch on the windup, and a stretched flight pose (forelegs reaching, hind legs trailing) while airborne.
##
## Layout, facing -Z:  Body ─ Front ─ Head
##                         └─ Tail
##                     Body ─ leg_{fl,fr,bl,br}_hip ─ _knee ─ _foot

@export var body_height := 0.42        ## hip height above the feet at rest
@export var body_len := 0.9
@export var hip_spread := 0.17
@export var upper_len := 0.26          ## hip → knee (goes out and up: spider knees)
@export var stride_len := 0.55         ## metres a foot stays down for at a full pace (a hound's no more than its legs can span)
## Opt-in (r30, the Leaper only): legs under the body like a hound's -- thigh down, elbow back on
## the forelegs, stifle forward and a hock on the hind legs, a lateral-sequence walk. Off by
## default, so every other rig (and the Thornwarden's fitted model) keeps the spider layout.
@export var upright := false

var _body: Node3D
var _front: Node3D
var _tail: Node3D
var _legs: Array[Dictionary] = []      ## {hip, knee, foot, side, front, off (phase), rest (the foot's place, rig space), l1 l2 a1 a2 (the two bones: length, angle at rest in the leg's plane)}
var _leg_len := 0.0                    ## the shortest leg, straight
var _duty := 0.5                       ## share of the cycle a foot is down
var _sweep := 0.0                      ## metres it goes back under the body in that time
var _way := Vector2(0.0, -1.0)         ## the way it is going (rig x, z): a circling beast steps sideways
var _coil := 0.0
var _coil_dur := 0.6
var _snap := 0.0          ## strike: head and forelegs thrown forward
var _snap_t := -1.0
var _flinch := 0.0
var _flinch_side := 0.0
var _reel := 0.0          ## stagger: belly down, legs splayed, for the whole punish
var _flinch_t := 0.0      ## what the flinch and the reel are heading for: the shown values rise to it in a few ticks (no one-tick snap), then follow its decay
var _reel_t := 0.0
var _fold := 0.0          ## death: legs give, belly to the ground
var _fall_base := Transform3D.IDENTITY
var _fall_side := 1.0
var _howl := 0.0          ## a pack call: rears on the hind legs, head thrown up
var _howl_t := -1.0
var _howl_dur := 0.8
@export var heavy := 0.0               ## a boss's wind-up reads at its size (the Thornwarden, 6 m): haunch sunk, head and antlers hauled back, a held coil
const HAUNCH_HIP := 0.9
const HAUNCH_KNEE := -1.6
var _bound := 0.0         ## 0 a trot, 1 a bounding run (upright rigs)


func _build() -> void:
	_sockets.clear()
	_equipped.clear()
	_body = ProcMesh.node(self, "Body", Vector3(0, body_height, 0))
	_sockets["body"] = _body
	_sockets["chest"] = _body           # Enemy.attach_rig checks for "chest"
	_sockets["pelvis"] = _body
	_front = ProcMesh.node(_body, "Front", Vector3(0, 0.04, -body_len * 0.45))
	_sockets["front"] = _front
	_head = ProcMesh.node(_front, "Head", Vector3(0, 0.03, -0.16))
	_sockets["head"] = _head
	_tail = ProcMesh.node(_body, "Tail", Vector3(0, 0.02, body_len * 0.45))
	_sockets["tail"] = _tail
	_pelvis = _body                     # base-class guards read _pelvis / _chest / _head
	_chest = _front
	var defs := [
		["fl", -1.0, true, 0.0], ["fr", 1.0, true, PI],
		["bl", -1.0, false, PI], ["br", 1.0, false, 0.0],
	]
	if upright:
		# lateral sequence: left hind, left fore, right hind, right fore, a quarter cycle apart
		defs = [
			["fl", -1.0, true, PI * 0.5], ["fr", 1.0, true, PI * 1.5],
			["bl", -1.0, false, 0.0], ["br", 1.0, false, PI],
		]
	for d in defs:
		var tag: String = d[0]
		var sx: float = d[1]
		var is_front: bool = d[2]
		var z := -body_len * 0.36 if is_front else body_len * 0.34
		var hip := ProcMesh.node(_body, "Hip_" + tag, Vector3(sx * hip_spread, -0.02, z))
		var knee_at := Vector3(sx * upper_len, 0.1, 0.0)
		var foot_at := Vector3(sx * 0.07, -(body_height + 0.08), 0.0)
		if upright:
			var seg := (body_height - 0.05) * 0.5
			knee_at = Vector3(0.0, -seg, 0.06 if is_front else -0.08)
			foot_at = Vector3(0.0, -seg, -0.04 if is_front else 0.1)
		var knee := ProcMesh.node(hip, "Knee", knee_at)
		var foot := ProcMesh.node(knee, "Foot", foot_at)
		_sockets["leg_%s_hip" % tag] = hip
		_sockets["leg_%s_knee" % tag] = knee
		_sockets["leg_%s_foot" % tag] = foot
		# the leg's plane: up and back for a hound's, outward and up for a spider's
		var u := Vector2(knee_at.y, knee_at.z) if upright else Vector2(sx * knee_at.x, knee_at.y)
		var l := Vector2(foot_at.y, foot_at.z) if upright else Vector2(sx * foot_at.x, foot_at.y)
		_legs.append({"hip": hip, "knee": knee, "foot": foot, "side": sx, "front": is_front, "off": d[3], "rest": _body.position + hip.position + knee_at + foot_at,
			"l1": u.length(), "l2": l.length(), "a1": u.angle(), "a2": l.angle()})
		_leg_len = minf(_leg_len, u.length() + l.length()) if _leg_len > 0.0 else u.length() + l.length()


func animate(vel: Vector3, on_floor: bool, delta: float) -> void:
	if _body == null or delta <= 0.0:
		return
	_t += delta
	if skin_parked != null:
		skin_parked.call(&"unpark")              # a sleeping hound's skin follows this pose again (the studio poses by hand)
	var flat := Vector3(vel.x, 0.0, vel.z)
	var speed := flat.length()
	var target_stride := clampf(speed / maxf(walk_speed, 0.1), 0.0, 1.4)
	if not on_floor:
		target_stride = 0.0
	_stride = lerpf(_stride, target_stride, 1.0 - exp(-6.2 * delta))
	var reach := minf(stride_len, (body_height - 0.05) * 1.06) if upright else stride_len
	_duty = lerpf(0.6, 0.3, smoothstep(0.15, 1.1, _stride)) if upright else 0.5       # a hound at a run is mostly in the air
	_sweep = reach * lerpf(0.6, 1.0, minf(_stride, 1.0))
	if on_floor:
		# a stride is the rig's own length: a boss at 3.8x steps 3.8x as far per cycle (a heavy beast
		# does not patter at a dog's cadence)
		_phase += speed * delta * _duty / (_sweep * maxf(scale.x, 0.25)) * TAU
		if speed > 0.3:
			var v := (global_basis if is_inside_tree() else basis).inverse() * flat
			_way = _way.lerp(Vector2(v.x, v.z).normalized(), 1.0 - exp(-8.0 * delta))
	_air = move_toward(_air, 0.0 if on_floor else 1.0, delta * 4.6)
	if on_floor and not _was_floor:
		_land = clampf(-_prev_vel.y / 8.0, 0.3, 1.0)
	_was_floor = on_floor
	_land = move_toward(_land, 0.0, delta * 2.2)
	_prev_vel = vel
	var yaw := rotation.y
	_turn = lerpf(_turn, wrapf(yaw - _prev_yaw, -PI, PI) / maxf(delta, 0.0001), 1.0 - exp(-4.6 * delta))
	_prev_yaw = yaw
	if _gesture_t >= 0.0:
		_gesture_t += delta
		# coil fast, hold it trembling for the rest of the telegraph, then let go
		var k := _gesture_t / _coil_dur
		var ease := smoothstep(0.0, 0.35, k) * (1.0 - smoothstep(1.0, 1.2, k))
		_gesture = ease * (1.0 + sin(_t * 12.0) * 0.03 + sin(_t * 4.5) * 0.05 * heavy)
		if k > 1.2:
			_gesture_t = -1.0
	else:
		_gesture = move_toward(_gesture, 0.0, delta * 2.6)
	if _snap_t >= 0.0:
		_snap_t += delta
		_snap = sin(smoothstep(0.0, 1.0, clampf(_snap_t / 0.34, 0.0, 1.0)) * PI)
		if _snap_t > 0.34:
			_snap_t = -1.0
			_snap = 0.0
	_flinch_t = move_toward(_flinch_t, 0.0, delta * 3.4)
	_flinch = move_toward(_flinch, _flinch_t, delta * 18.0)
	_reel_t = move_toward(_reel_t, 0.0, delta * 0.75)
	_reel = move_toward(_reel, _reel_t, delta * 9.0)
	if _fold > 0.0:
		_fold = minf(_fold + delta * 1.2, 1.0)
	# coil = the crouch before a pounce; Enemy squashes the whole visual too, this bends the legs
	_coil = move_toward(_coil, _gesture, delta * 4.4)
	if _howl_t >= 0.0:
		_howl_t += delta
		_howl = sin(smoothstep(0.0, 1.0, clampf(_howl_t / _howl_dur, 0.0, 1.0)) * PI)
		if _howl_t > _howl_dur:
			_howl_t = -1.0
			_howl = 0.0

	var st := _stride
	# hound rigs run: past a walk the gait gathers into a bound (fore pair, then hind pair) and the back flexes
	# (only a light hound bounds: past 2x its size it lopes, the gather and the back flex barely there)
	_bound = smoothstep(0.75, 1.15, st) * (1.0 - 0.75 * smoothstep(1.4, 2.6, scale.x)) if upright else 0.0
	var up := 1.0 if upright else 0.0
	var flex := sin(_phase * (1.0 if _bound > 0.5 else 2.0))          # the back's rock: twice a trot cycle, once a bound
	var rise := 0.03 + 0.03 * _bound if upright else 0.035
	var bob := absf(sin(_phase)) * rise * st
	if upright:                                  # it runs low enough for its feet to reach the ground at both ends of the step
		var low := _leg_len - sqrt(_leg_len * _leg_len - _sweep * _sweep * 0.25) - (_leg_len - body_height + 0.05)
		bob -= (maxf(low, 0.0) + rise * sin(_duty * PI) * minf(st, 1.0)) * smoothstep(0.0, 0.25, st)
	var breathe := sin(_t * 2.4) * 0.012 * (1.0 - clampf(st, 0.0, 1.0))
	_body.position.y = body_height + bob + breathe - _land * 0.14 - _coil * (0.16 + 0.2 * up + 0.2 * heavy) + _air * 0.05 - _fold * body_height * 0.75 - _reel * body_height * 0.35
	_body.rotation.x = (0.06 + 0.03 * up + 0.12 * _bound) * flex * st - _air * 0.12 + _coil * (0.18 + 0.12 * heavy) + _land * 0.1 + _snap * 0.22 - _flinch * 0.3 - _howl * 0.35
	# a stagger is not a pose held still: flat on its belly it shudders, shakes its head and scrabbles
	var shake := _reel * (1.0 - _fold)
	_body.rotation.z = -_turn * 0.05 + sin(_phase) * 0.04 * st + _flinch * _flinch_side * 0.35 + _fold * 0.4 * (1.0 - 0.7 * up) + sin(_t * 9.0) * 0.07 * shake + (0.3 * _fall_side + sin(_t * 3.4) * 0.14) * shake * up
	_body.rotation.x -= 0.32 * shake * up                                  # a hound reels back onto its haunch, the chest up (a coil is the opposite: low in front)
	_body.rotation.x += 0.12 * _coil * up                                  # the coil pitches the shoulders down, the haunches loaded
	_body.rotation.y = sin(_t * 2.7) * 0.22 * shake * up
	_body.position.x = sin(_t * 5.3) * 0.03 * shake + sin(_t * 3.4) * 0.1 * shake * up
	_front.rotation.y = -_turn * (0.08 + 0.1 * up) + sin(_phase) * (0.05 + 0.07 * up) * st * (1.0 - _bound)
	_front.rotation.x = _snap * 0.3 - _coil * (0.2 + 0.12 * heavy) - (0.05 + 0.14 * _bound) * flex * st * up
	_head.rotation.x = -0.1 * st + (0.07 + 0.08 * _bound) * flex * st * up + _coil * (0.35 + 0.25 * up + 0.5 * heavy) + sin(_t * 1.1) * 0.05 * (1.0 - st) - _air * 0.25 - _snap * 0.55 - _flinch * 0.5 + _fold * 0.4 - _howl * 0.9
	_head.rotation.y = sin(_t * 0.6) * 0.18 * (1.0 - clampf(st, 0.0, 1.0)) + sin(_t * 7.0) * 0.4 * shake
	_head.rotation.x += (-0.95 * shake) if upright else (0.35 * shake)      # a hound's head is thrown back at the blow
	_tail.rotation.y = sin(_phase + 1.4) * 0.35 * st * (1.0 - 0.6 * _bound) + sin(_t * 1.7) * 0.12 - _turn * 0.1
	_tail.rotation.x = -0.15 + _air * 0.35 + _coil * 0.2 + (0.1 + 0.2 * _bound) * sin(_phase * (1.0 if _bound > 0.5 else 2.0) - 0.9) * st * up + 0.25 * _bound * st

	if upright:
		_animate_upright(st)
		if _fold > 0.0:
			_topple()
		return
	_animate_spider(st)
	if _fold > 0.0:
		_topple()


## How far behind its place a foot is at `ph` (metres; stance is centred on 0), and how high.
func _step(ph: float) -> Vector2:
	var c := wrapf(ph, -PI, PI) / TAU
	if absf(c) < _duty * 0.5:
		return Vector2(c / _duty * _sweep, 0.0)          # down: back at the pace of the ground
	var s := fposmod(c - _duty * 0.5, 1.0) / (1.0 - _duty)
	var m := minf((1.0 - _duty) / _duty, 1.0)           # (it leaves the ground and meets it again already moving with it)
	return Vector2(_sweep * (0.5 - s * s * (3.0 - 2.0 * s) + m * s * (1.0 - s) * (1.0 - 2.0 * s)), sin(s * PI) * body_height * (0.2 + 0.12 * _bound if upright else 0.3))


## Where a leg's foot belongs now, seen from its hip in the body's frame (`inv`: rig space into it).
func _foot_goal(leg: Dictionary, ph: float, st: float, inv: Transform3D) -> Vector3:
	var at := _step(ph) * smoothstep(0.0, 0.2, st)
	return inv * ((leg.rest as Vector3) + Vector3(-_way.x * at.x, at.y, -_way.y * at.x)) - (leg.hip as Node3D).position


## The turns of the hip and the knee that put the foot on `t`, all in the leg's plane; `side`: the way the knee goes from the line to it.
static func _solve(leg: Dictionary, t: Vector2, side: float) -> Vector2:
	var l1: float = leg.l1
	var l2: float = leg.l2
	var d := clampf(t.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.999)
	var up := t.angle() + side * acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var low := (t.normalized() * d - Vector2.from_angle(up) * l1).angle()
	var hip := wrapf(up - float(leg.a1), -PI, PI)
	return Vector2(hip, wrapf(low - float(leg.a2) - hip, -PI, PI))


## How much of a leg the ground has: none in the air, coiled, reeling, howling or dying (those are poses of their own, below).
func _planted(front: bool) -> float:
	var held := maxf(maxf(_coil, _reel), maxf(_howl, smoothstep(0.0, 0.3, _fold)))
	return clampf((1.0 - _air) * (1.0 - held) * (1.0 - _snap if front else 1.0), 0.0, 1.0)


func _animate_spider(st: float) -> void:
	var inv := _body.transform.affine_inverse()
	for leg in _legs:
		var hip: Node3D = leg.hip
		var knee: Node3D = leg.knee
		var sx: float = leg.side
		var front: bool = leg.front
		var air_reach := (-0.65 if front else 0.75) * _air   # forelegs reach, hind legs trail
		var reach := (_snap * 0.5) if front else 0.0
		var scrab := maxf(0.0, sin(_t * 6.5 + float(leg.off) * 1.3 + (0.0 if front else 1.1))) * _reel * (1.0 - _fold)
		# death: the legs buckle (knees fold, the thighs drop) and tuck in under the belly as the body goes
		# over: raised over the belly they stood up as straight sticks mid-roll like a tipped toy
		var buckle := smoothstep(0.0, 0.3, _fold)
		# the leg swings about the hip's upright and folds in its own plane, the knee high
		var t := _foot_goal(leg, _phase + float(leg.off), st, inv)
		var ik := _solve(leg, Vector2(Vector2(t.x, t.z).length(), t.y), 1.0)
		var w := _planted(front)
		hip.rotation.y = -sx * lerpf(air_reach, atan2(t.z, sx * t.x), w)
		hip.rotation.z = sx * lerpf(-_coil * 0.25 + _land * 0.2 - _air * 0.15 + reach + _reel * 0.3 + scrab * 0.3 + buckle * 0.15, ik.x, w)
		knee.rotation.z = sx * lerpf(-(_coil * 0.35 - _air * 0.4 + buckle * 1.5 + scrab * 0.35), ik.y, w)
		knee.rotation.x = (0.25 if front else -0.25) * _air
		(leg.foot as Node3D).rotation.z = -(hip.rotation.z + knee.rotation.z)     # the paw stays flat


## Hound legs (upright): the leg swings fore and aft at the hip, the lift folds the knee / hock, and
## a crouch (coil, landing, death) folds every leg in a zig-zag so the paws stay on the ground.
func _animate_upright(st: float) -> void:
	var inv := _body.transform.affine_inverse()
	for leg in _legs:
		var hip: Node3D = leg.hip
		var knee: Node3D = leg.knee
		var sx: float = leg.side
		var front: bool = leg.front
		# a bound: the fore pair lands together, then the hind pair (a small lead between left and right)
		var off_run := (0.0 if front else PI * 0.9) + (0.35 if sx > 0.0 else 0.0)
		var ph: float = _phase + lerp_angle(float(leg.off), off_run, _bound)
		var fb := 1.0 if front else -1.0
		var scrab := maxf(0.0, sin(_t * 6.5 + float(leg.off) * 1.3)) * _reel * (1.0 - _fold)
		var bend := _coil * ((1.0 if front else 0.0) + heavy * (0.55 if not front else 0.2)) + _land * 0.4 + _fold * 0.5 + _howl * (0.0 if front else 0.7) + scrab * 0.5 + smoothstep(0.3, 0.9, _fold) * 0.8 + _reel * (1.0 - _fold) * (0.2 if front else 0.8)
		var reach := (0.75 * _air + _snap * 0.6 + _howl * 0.5 + _reel * (1.0 - _fold) * 0.55) if front else -0.85 * _air
		# the coil loads the haunch: thigh forward and down, hock folded, the rump sunk to level with the chest
		var haunch := 0.0 if front else _coil
		var t := _foot_goal(leg, ph, st, inv)
		var ik := _solve(leg, Vector2(t.y, t.z), -fb)          # the elbow goes back, the stifle forward
		var w := _planted(front)
		hip.rotation.x = lerpf(reach + fb * bend * 0.55 + haunch * HAUNCH_HIP, ik.x, w)
		hip.rotation.z = sx * (_fold * 0.12 + _flinch * 0.1 + _reel * 0.3) + atan2(t.x, -t.y) * w
		hip.rotation.y = 0.0
		knee.rotation.x = lerpf(haunch * HAUNCH_KNEE - fb * (bend + (0.35 if front else 0.2) * _air), ik.y, w)
		knee.rotation.z = 0.0
		(leg.foot as Node3D).rotation.x = -(hip.rotation.x + knee.rotation.x)


func cast(_sound := "") -> void:
	telegraph(_coil_dur)


## The crouch-and-tremble before a strike or pounce, held for `dur` seconds.
func telegraph(dur: float) -> void:
	_coil_dur = maxf(dur, 0.12)
	_gesture_t = 0.0


## A pack call: up on the haunches, head thrown back (no coil: it is not an attack).
func howl(dur: float) -> void:
	_howl_dur = maxf(dur, 0.2)
	_howl_t = 0.0


func strike() -> void:
	_gesture_t = -1.0
	_gesture = 0.0
	_snap_t = 0.0


func flinch(amount: float, side := 0.0) -> void:
	_flinch_t = clampf(maxf(_flinch_t, amount), 0.0, 1.0)
	_flinch_side = side


## (`_dur`, the punish window, is ClipRig's to hold its clip through: this reel eases out by itself)
func stagger(_dur := 0.0) -> void:
	_fall_side = -1.0 if _flinch_side < 0.0 else 1.0
	_gesture_t = -1.0
	_gesture = 0.0
	_flinch_t = 1.0
	_reel_t = 1.0


## The legs give and the body rolls over: a spider onto its back with the legs curled, a hound
## onto its side.
func collapse(_back := false) -> void:
	if _fold <= 0.0:
		_fall_base = transform
		_fall_side = -1.0 if _flinch_side < 0.0 else 1.0
	_fold = maxf(_fold, 0.001)


func _topple() -> void:
	var u := clampf((_fold - 0.1) / 0.9, 0.0, 1.0)
	var fall := u * u * (3.0 - 2.0 * u) * 0.4 + u * u * u * 0.6
	var rebound := sin(clampf((_fold - 0.8) / 0.2, 0.0, 1.0) * PI) * 0.08
	if upright:
		# a hound drops (the legs buckle first, the belly nearly on the ground), then the weight goes over
		# onto one flank and it skids a little and settles, the legs folded under it and not in the air
		var tip := clampf((_fold - 0.3) / 0.7, 0.0, 1.0)
		fall = tip * tip * (3.0 - 2.0 * tip)
		rebound = sin(clampf((_fold - 0.75) / 0.25, 0.0, 1.0) * PI) * 0.05
	var roll := _fall_side * (1.3 if upright else 1.6) * (fall - rebound)
	var rot := Basis.from_euler(Vector3(0.0, 0.0, roll))
	var base := _fall_base.basis
	var scl := base.get_scale()
	var base_rot := base.orthonormalized()
	var pivot := Vector3(0.0, body_height * 0.6, 0.0) * scl                # roll about the body, not the paws
	var lift := 0.0 if upright else body_height * 0.35 * sin(minf(fall, 1.0) * PI * 0.5)
	var skid := Vector3.ZERO
	if upright:
		lift = body_height * 0.1 * fall
		skid = Vector3(0.0, 0.0, -body_len * 0.3 * smoothstep(0.3, 1.0, _fold) * (1.0 - 0.3 * smoothstep(0.7, 1.0, _fold))) * scl.x
	transform = Transform3D(base_rot * rot * Basis.from_scale(scl), _fall_base.origin + base_rot * (pivot - rot * pivot + Vector3(0.0, lift, 0.0) + skid))


func muzzle() -> Vector3:
	return _head.global_position if _head else global_position + Vector3.UP * body_height
