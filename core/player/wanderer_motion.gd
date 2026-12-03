extends RefCounted
## The wanderer's life over his clips (WandererClips): procedural layers that make the authored body read as a person
## carrying weight rather than a mannequin gliding (Luke, 25 Nov: "still too stiff"). Every layer is additive on the mixed
## pose (ClipMixer.rotate_global, before commit, so the mixer's tick interpolation draws it smoothly at any frame rate), damped
## by dt (exact springs, exponential eases: the same motion at 60, 120 or 144 Hz) and, while walking, locked to the gait's own
## phase (WandererClips._phase: the LEFT foot down at 0, the right at 0.5).
##   * gait: the lantern arm and the staff arm swing wider against the legs (the elbows pump a little), the shoulders turn
##     against the pelvis, the pelvis bobs (handed to LegIK as a hips shift, so planted feet stay put) and the head rides it
##     with a small nod while its gaze stays level and a little ahead, leading into turns.
##   * breath: chest and shoulders rise and fall at a rate that climbs with exertion and slows again over ~20 s; never a
##     frozen frame, standing or walking.
##   * weight: standing, the weight drifts from foot to foot at uneven intervals (the hips over one foot, the free hip
##     dropped, the chest righting it); now and then a glance off and back.
##   * inertia: the body's acceleration (starts, stops, turns: the centripetal term included) swings the upper chest, the
##     head and the arms on an underdamped spring: a stop tips him forward and he settles back past upright once.
##   * staff: it pivots in the fist on its own spring, its orb trailing the hand's motion.
##   * weather (WxState, read only): he leans into a strong wind with its gusts, hunches in a blizzard, sleet, hail or a
##     heavy rain (shoulders up and in, head down), and raises the lantern before him in fog.
## Nothing is allocated per tick. No class_name (project rule): const WMotion := preload("res://core/player/wanderer_motion.gd")

const WxState := preload("res://core/weather/wx_state.gd")

## WxState.w kinds that make him hunch (weight at full), and those that make him hold the lantern up
const HUNCH := {"blizzard": 1.0, "freezing_sleet": 0.9, "hailstorm": 0.95, "torrential_rain": 0.85, "monsoon": 0.9,
	"thunderstorm": 0.6, "dust_storm": 0.75, "ash_storm": 0.65, "ember_hail": 0.75, "tornado": 0.5, "locust_swarm": 0.5}
## kinds that soak him (weight at full); snow is WxState.snowfall
const RAIN := {"thunderstorm": 0.85, "torrential_rain": 1.0, "monsoon": 1.0, "freezing_sleet": 0.75, "eclipse_storm": 0.4,
	"hailstorm": 0.35}
const LIFT := {"fog_bank": 1.0, "ghost_mist": 0.85, "eclipse_storm": 0.45, "void_storm": 0.35}

var mx: Variant                       ## the wanderer's ClipMixer
var _b := {}                          ## bone name -> index
var _hips := -1
var _spine := -1
var _chest := -1
var _uchest := -1
var _neck := -1
var _head := -1
var _sh := PackedInt32Array([-1, -1])         ## shoulders, upper arms, forearms (left, right)
var _ua := PackedInt32Array([-1, -1])
var _la := PackedInt32Array([-1, -1])
var _thigh := PackedInt32Array([-1, -1])
var _staff := -1
var _m_larm := PackedFloat32Array()           ## the lantern arm, shoulder down (the fog's raised lantern)
var _lift_clip: Animation
var _lift_t := 0.0                            ## the time in idle_lantern where the lantern is highest
var _rng := RandomNumberGenerator.new()

var _t := 0.0
var _gait := 0.0                              ## damped: how much the gait layers apply (moving, in the loops, upper body free)
var _walk := 0.0                              ## damped: the walking end of the gait (the runs swing their own arms)
var _free := 1.0                              ## damped: the upper body is not taken by a cast, blow, hold, act or overlay
var _exert := 0.0                             ## 0..1: rises with speed held, falls over ~20 s
var _bph := 0.0                               ## breath phase
var _brate := 0.24                            ## this breath's rate (Hz)
var _shift := 0.0                             ## idle weight shift (m, + to his right), its velocity, its target
var _shift_v := 0.0
var _shift_to := 0.0
var _shift_next := 3.0
var _still := 0.0
var _gl := Vector2.ZERO                       ## glance (yaw, pitch rad), velocity, target, clock
var _gl_v := Vector2.ZERO
var _gl_to := Vector2.ZERO
var _gl_next := 5.0
var _gl_hold := -1.0
var _acc_f := Vector2.ZERO                    ## filtered body acceleration (x right, y back), m/s2
var _in := Vector2.ZERO                       ## inertia spring (x: roll to the right, y: tip back), rad, and velocity
var _in_v := Vector2.ZERO
var _st := Vector2.ZERO                       ## staff spring (x: orb to the right, y: orb back), rad, and velocity
var _st_v := Vector2.ZERO
var _hand_p := Vector3.INF                    ## the staff hand in the world last tick, and its velocity
var _hand_v := Vector3.ZERO
var _hacc := Vector3.ZERO
var _turn_look := 0.0
var _turn_look_v := 0.0
var _wind := Vector2.ZERO                     ## body-local wind push (x right, y back) the lean answers, damped
var _gust := 0.0
var _hunch := 0.0
var _lift := 0.0
var bob := 0.0                                ## this tick's extra hips height (m) for LegIK (planted feet stay put)
var cloth_wind := Vector3.ZERO                ## the weather's push on his cloth this tick (world, m/s2-ish, ClothSprings.weather)
var robe_wind := Vector3.ZERO                 ## the wind itself where he stands (world, m/s, its travelling gust crest and a gale in it):
                                              ## the skirt's cloth (core/anim/robe_sim.gd) takes it on each panel's face
var robe_turb := 0.0                          ## its turbulence (0..1: the flutter a gale whips the hem with)
const ROBE_WIND := 12.0                       ## m/s of wind at the weather's full strength (a gale's gusts reach ~25)
var soak := 0.0                               ## 0..1 how wet his clothes are (minutes to soak, longer to dry)
var snow := 0.0                               ## 0..1 snow settled on his hood and shoulders (about 5 s of heavy snowfall covers them)
var _gnoise := FastNoiseLite.new()            ## the robe's gusts (fbm noise in time)
var _gclock := 0.0                            ## the gust field's travel (m), integrated as weather_wind.gd does for the foliage
# --- round 9: the air, starts and stops (Luke: no held pose; the walk's start too gentle; a stroll's stop dead still) ---
var air_t := -1.0                             ## seconds in the air this jump or fall (-1 on the ground): WandererClips sets it
var air_vy := 0.0                             ## the body's vertical speed (m/s)
var air_arms := 1.0                           ## 0..1 how much of the arms the air layer may move (a cast in the air keeps them)
var _air := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])    ## arms out, arms forward, knees tucked, legs reaching, trunk back
var _air_v := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _air_w := 0.0                             ## the air layer's weight (eased: no pop at take-off or touchdown)
var _settle := 0.0                            ## a stop's settling sway: its amplitude (rad) and clock
var _settle_t := 0.0
var _shin := PackedInt32Array([-1, -1])


func setup(m: Variant, clips: Dictionary) -> void:
	mx = m
	_rng.seed = 0x5eed1e
	_hips = mx.bone("Hips")
	_spine = mx.bone("Spine")
	_chest = mx.bone("Chest")
	_uchest = mx.bone("UpperChest")
	if _uchest < 0:
		_uchest = _chest
	_neck = mx.bone("Neck")
	_head = mx.bone("Head")
	var sd := ["Left", "Right"]
	for i in 2:
		_sh[i] = mx.bone(sd[i] + "Shoulder")
		_ua[i] = mx.bone(sd[i] + "UpperArm")
		_la[i] = mx.bone(sd[i] + "LowerArm")
		_thigh[i] = mx.bone(sd[i] + "UpperLeg")
		_shin[i] = mx.bone(sd[i] + "LowerLeg")
	_staff = mx.bone("Prop_Staff")
	_m_larm = mx.make_mask({"LeftShoulder": 1.0})
	_lift_clip = clips.get(&"idle_lantern") as Animation
	if _lift_clip != null:
		_lift_t = _peak(_lift_clip)


## The time in `a` where the left hand is highest (the lantern lifted): scanned once.
func _peak(a: Animation) -> float:
	var hand: int = mx.bone("LeftHand")
	if hand < 0:
		return a.length * 0.5
	var best := -INF
	var at := a.length * 0.5
	var n := 40
	for k in n + 1:
		var t := a.length * float(k) / float(n)
		mx.begin()
		mx.blend(a, t, 1.0)
		var y: float = _gpos(hand).y
		if y > best:
			best = y
			at = t
	mx.begin()
	return at


## A bone's position in the skeleton's space from the mixer's pose.
func _gpos(i: int) -> Vector3:
	var xf := Transform3D.IDENTITY
	var j := i
	while j >= 0:
		xf = Transform3D(Basis(mx.rot[j]), mx.pos[j]) * xf
		j = mx.parent[j]
	return xf.origin


## A rotation in the rig's axes (x right, y up, -z forward) as one in the skeleton's (the model is turned round).
static func _rq(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(Vector3(-axis.x, axis.y, -axis.z), angle)


## A damped spring stepped exactly over dt toward `target` (zeta < 1 overshoots once and settles): [x, v].
static func spring_z(x: float, v: float, target: float, omega: float, zeta: float, dt: float) -> Vector2:
	var d := x - target
	if zeta >= 0.999:
		var e := exp(-omega * dt)
		var j := v + omega * d
		return Vector2(target + (d + j * dt) * e, (v - omega * j * dt) * e)
	var wd := omega * sqrt(1.0 - zeta * zeta)
	var e2 := exp(-zeta * omega * dt)
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	var b := (v + zeta * omega * d) / wd
	var nd := e2 * (d * c + b * s)
	var nv := e2 * ((b * wd - zeta * omega * d) * c - (d * wd + zeta * omega * b) * s)
	return Vector2(target + nd, nv)


## The tick. lv: body-local velocity (x right, -z forward), acc: its change this tick, yaw_rate (rad/s, + left), phase: the
## gait's, moving: the loops' weight (0 standing .. 1 moving), loco: 1 in the locomotion state (not a one-shot, air, move),
## free: 1 when no authored upper-body action plays, calm: the same but an idle act allowed (the legs are his), still_t: seconds standing still, on_floor, world: the rig's transform,
## hand_r: the staff hand in the rig's space from this tick's pose, look_busy: a look target holds the head.
func tick(lv: Vector3, acc: Vector3, yaw_rate: float, phase: float, moving: float, loco: float, free: float, calm: float,
		still_t: float, on_floor: bool, world: Transform3D, hand_r: Vector3, look_busy: bool, wx: Dictionary, dt: float) -> void:
	_t += dt
	var speed := Vector2(lv.x, lv.z).length()
	var fwd := -lv.z
	var a := 1.0 - exp(-6.0 * dt)
	_free = lerpf(_free, free, 1.0 - exp(-10.0 * dt))
	var walkish := 1.0 - smoothstep(2.4, 4.2, speed)
	var gt := moving * loco * (1.0 if on_floor else 0.0)
	# (round 9: the gait's own layers come in twice as fast as they leave: a start commits from its first step)
	_gait = lerpf(_gait, gt, 1.0 - exp(-(12.0 if gt > _gait else 6.0) * dt))
	_walk = lerpf(_walk, walkish, a)
	_exert = clampf(_exert + dt * (smoothstep(2.0, 7.5, speed) * 0.09 - 0.05 * (1.0 - smoothstep(0.5, 2.0, speed))), 0.0, 1.0)
	var g := _gait * _free
	var gw := g * _walk

	# --- the gait (phase-locked) ---
	var c1 := cos(TAU * phase)
	var arm := -cos(TAU * (phase - 0.06))                    # the arms trail the legs a little: -1 lantern arm back
	# (round 7: the clips now swing both arms, turn the shoulders and the pelvis and bob the body themselves; these are the
	# runtime's smaller share on top, faded with the walk)
	var swing_l := deg_to_rad(3.0) * arm * gw
	var swing_r := -deg_to_rad(3.0) * arm * gw
	if _ua[0] >= 0 and absf(swing_l) > 0.0001:
		mx.rotate_global(_ua[0], _rq(Vector3.RIGHT, swing_l))
		mx.rotate_global(_la[0], _rq(Vector3.RIGHT, absf(swing_l) * 0.25 + maxf(swing_l, 0.0) * 0.5))    # the elbow pumps forward
	if _ua[1] >= 0 and absf(swing_r) > 0.0001:
		mx.rotate_global(_ua[1], _rq(Vector3.RIGHT, swing_r))
		mx.rotate_global(_la[1], _rq(Vector3.RIGHT, maxf(swing_r, 0.0) * 0.4))
	# shoulders turn against the pelvis (the staff shoulder comes forward with its arm), the pelvis a touch more with them
	var tw := deg_to_rad(2.0) * cos(TAU * (phase - 0.08)) * gw
	var pt := -deg_to_rad(1.0) * c1 * gw
	if absf(tw) > 0.0001:
		mx.rotate_global(_spine, _rq(Vector3.UP, tw * 0.25))
		mx.rotate_global(_chest, _rq(Vector3.UP, tw * 0.4))
		mx.rotate_global(_uchest, _rq(Vector3.UP, tw * 0.35))
		var hq := _rq(Vector3.UP, pt)
		mx.rotate_global(_hips, hq)
		mx.rotate_global(_spine, hq.inverse())               # the trunk keeps its own turn
		for i in 2:
			mx.rotate_global(_thigh[i], hq.inverse())        # the legs keep theirs (the feet stay where the clip has them)
	# the shoulders dip over the loaded leg, the far one rises: a roll of the upper chest at the step's rate
	var sroll := deg_to_rad(1.4) * sin(TAU * (phase - 0.08)) * gw
	mx.rotate_global(_uchest, _rq(Vector3.BACK, sroll))
	# the pelvis bob: lowest just after each foot lands, highest at mid-stance (LegIK shifts the hips, planted feet stay)
	bob = 0.003 * -cos(TAU * 2.0 * (phase - 0.06)) * _gait * _walk * smoothstep(0.4, 1.4, speed)
	# the head: its gaze held level and a little ahead (the chest's turn and roll taken back out), a small nod after each
	# step, and a lead into the turn
	var nod := deg_to_rad(1.6) * sin(TAU * 2.0 * (phase - 0.14)) * g
	var tl := _crit(_turn_look, _turn_look_v, clampf(yaw_rate * 0.2, -0.48, 0.48) * smoothstep(0.1, 0.8, speed + absf(yaw_rate) * 0.3), 6.0, dt)
	_turn_look = tl.x
	_turn_look_v = tl.y
	# round 7: the trunk leads the turn under the head (eyes, then shoulders, then the hips the Player turns), a smaller
	# share of the same lead down the spine
	if absf(_turn_look) > 0.002:
		mx.rotate_global(_spine, _rq(Vector3.UP, _turn_look * 0.1))
		mx.rotate_global(_chest, _rq(Vector3.UP, _turn_look * 0.14))
		mx.rotate_global(_uchest, _rq(Vector3.UP, _turn_look * 0.16))
	var ahead := deg_to_rad(2.5) * gw                           # looks a few metres down the road
	mx.rotate_global(_neck, _rq(Vector3.UP, -tw * 0.5 + _turn_look * 0.3) * _rq(Vector3.RIGHT, -ahead * 0.4))
	mx.rotate_global(_head, _rq(Vector3.UP, -tw * 0.5 + _turn_look * 0.45) * _rq(Vector3.BACK, -sroll * 0.8) * _rq(Vector3.RIGHT, -ahead * 0.6 - nod))

	# --- breath ---
	var target_rate := lerpf(0.22, 0.55, _exert) + 0.05 * moving
	_bph += dt * _brate
	if _bph >= 1.0:
		_bph -= 1.0
		_brate = target_rate * _rng.randf_range(0.88, 1.12)     # each breath a little different
	var inhale := _bph / 0.42 if _bph < 0.42 else 1.0 - (_bph - 0.42) / 0.58     # in quicker than out
	var bw := smoothstep(0.0, 1.0, inhale) * lerpf(1.0, 1.9, _exert) * lerpf(1.0, 0.75, _gait)
	var lift := deg_to_rad(2.4) * bw
	mx.rotate_global(_chest, _rq(Vector3.RIGHT, lift * 0.35))
	mx.rotate_global(_uchest, _rq(Vector3.RIGHT, lift * 0.5))
	mx.rotate_global(_neck, _rq(Vector3.RIGHT, -lift * 0.6))     # the gaze stays where it was
	if _sh[0] >= 0:
		var sh := deg_to_rad(3.0) * bw
		mx.rotate_global(_sh[0], _rq(Vector3.BACK, -sh))
		mx.rotate_global(_sh[1], _rq(Vector3.BACK, sh))

	# --- weight from foot to foot, standing; a glance now and then ---
	var standing := on_floor and loco > 0.5 and still_t > 0.3 and calm > 0.6
	_still = _still + dt if standing else 0.0
	if standing and _still > _shift_next:
		_shift_to = (-1.0 if _shift_to > 0.0 else 1.0) * _rng.randf_range(0.018, 0.032)
		_shift_next = _still + _rng.randf_range(4.5, 10.0)
	if not standing:
		_shift_to = 0.0
		_shift_next = _still + _rng.randf_range(0.7, 2.0)
	var sv := spring_z(_shift, _shift_v, _shift_to, 2.6, 0.85, dt)
	_shift = sv.x
	_shift_v = sv.y
	if absf(_shift) > 0.0002 and _hips >= 0:
		var hp: Vector3 = mx.pos[_hips]
		hp.x -= _shift                                       # (the skeleton's x is the rig's -x)
		mx.pos[_hips] = hp
		var rl := _shift / 0.026 * deg_to_rad(4.0)             # the free hip drops, the chest rights it, the head stays level
		mx.rotate_global(_hips, _rq(Vector3.BACK, rl))
		for i in 2:
			mx.rotate_global(_thigh[i], _rq(Vector3.BACK, -rl))
		mx.rotate_global(_spine, _rq(Vector3.BACK, -rl * 0.7))
		mx.rotate_global(_chest, _rq(Vector3.BACK, -rl * 0.4))
	# standing never holds a frozen frame: a slow postural sway of the trunk (two incommensurate rates, under a degree)
	var calm_k := (1.0 - _gait) * calm
	if calm_k > 0.01:
		var sp := deg_to_rad(0.9) * sin(_t * 0.41 + 0.3) * sin(_t * 0.173 + 1.9) * calm_k
		var sr := deg_to_rad(0.8) * sin(_t * 0.29 + 2.2) * sin(_t * 0.131) * calm_k
		var pq := _rq(Vector3.RIGHT, sp) * _rq(Vector3.BACK, sr)
		mx.rotate_global(_spine, pq)
		mx.rotate_global(_neck, pq.inverse())
	var can_glance := not look_busy and _free > 0.7 and on_floor
	if _gl_hold >= 0.0:
		_gl_hold -= dt
		if _gl_hold < 0.0 or not can_glance:
			_gl_to = Vector2.ZERO
			_gl_hold = -1.0
	elif can_glance and _t > _gl_next:
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		_gl_to = Vector2(side * _rng.randf_range(0.22, 0.55) * (0.6 if speed > 1.0 else 1.0), _rng.randf_range(-0.07, 0.06))
		_gl_hold = _rng.randf_range(0.8, 1.9)
		_gl_next = _t + _gl_hold + _rng.randf_range(3.5, 9.0)
	var gx := spring_z(_gl.x, _gl_v.x, _gl_to.x, 5.5, 0.9, dt)
	var gy := spring_z(_gl.y, _gl_v.y, _gl_to.y, 5.5, 0.9, dt)
	_gl = Vector2(gx.x, gy.x)
	_gl_v = Vector2(gx.y, gy.y)
	if _gl.length_squared() > 0.00001:
		mx.rotate_global(_uchest, _rq(Vector3.UP, _gl.x * 0.12))
		mx.rotate_global(_neck, _rq(Vector3.UP, _gl.x * 0.35) * _rq(Vector3.RIGHT, _gl.y * 0.4))
		mx.rotate_global(_head, _rq(Vector3.UP, _gl.x * 0.53) * _rq(Vector3.RIGHT, _gl.y * 0.6))

	# --- inertia: the body's acceleration (the turn's centripetal pull included) swings the upper body and arms ---
	var ab := Vector2(acc.x - yaw_rate * fwd, acc.z)
	if ab.length() > 60.0:
		ab = ab.normalized() * 60.0
	_acc_f = _acc_f.lerp(ab, 1.0 - exp(-22.0 * dt))
	# (round 7: a fuller, slower swing: a stop tips him on by ~10 degrees and he rocks back past upright before settling)
	var want := Vector2(clampf(-_acc_f.x * 0.0065, -0.17, 0.17), clampf(-_acc_f.y * 0.0085, -0.22, 0.22)) * (0.4 + 0.6 * _free)
	var ix := spring_z(_in.x, _in_v.x, want.x, 6.5, 0.32, dt)
	var iy := spring_z(_in.y, _in_v.y, want.y, 6.5, 0.32, dt)
	_in = Vector2(ix.x, iy.x)
	_in_v = Vector2(ix.y, iy.y)
	if _in.length_squared() > 0.000001:
		var iq := _rq(Vector3.RIGHT, _in.y) * _rq(Vector3.BACK, -_in.x)      # tips toward where inertia carries him
		mx.rotate_global(_spine, Quaternion.IDENTITY.slerp(iq, 0.2))
		mx.rotate_global(_chest, Quaternion.IDENTITY.slerp(iq, 0.35))
		mx.rotate_global(_uchest, Quaternion.IDENTITY.slerp(iq, 0.45))
		mx.rotate_global(_head, Quaternion.IDENTITY.slerp(iq, 0.35))
		var aq := _rq(Vector3.RIGHT, -_in.y * 1.8) * _rq(Vector3.BACK, _in.x * 1.2)   # the hanging arms swing the same way
		for i in 2:
			if _ua[i] >= 0:
				mx.rotate_global(_ua[i], Quaternion.IDENTITY.slerp(aq, _free))

	# --- the staff pivots in the fist: its orb trails the hand ---
	var hw := world * hand_r
	if _hand_p == Vector3.INF:
		_hand_p = hw
	var hv := (hw - _hand_p) / dt
	_hand_p = hw
	var ha := (hv - _hand_v) / dt
	_hand_v = hv
	var hl := world.basis.orthonormalized().inverse() * ha
	if hl.length() > 80.0:
		hl = hl.normalized() * 80.0
	_hacc = _hacc.lerp(hl, 1.0 - exp(-25.0 * dt))
	var sw := Vector2(clampf(-_hacc.x * 0.0042, -0.1, 0.1), clampf(-_hacc.z * 0.0042, -0.1, 0.1)) * _free      # (round 7: the arm now swings harder: a gentler drive, more damping)
	var sx := spring_z(_st.x, _st_v.x, sw.x, 11.0, 0.45, dt)
	var sy := spring_z(_st.y, _st_v.y, sw.y, 11.0, 0.45, dt)
	_st = Vector2(sx.x, sy.x)
	_st_v = Vector2(sx.y, sy.y)
	if _staff >= 0:
		# a walking staff is carried upright: the fist swings it fore and aft, the staff turns back most of the arm's swing
		# in the fist, and its orb trails the hand (back / right: the staff's up toward +z / +x)
		var keep := -(swing_r * 0.3)
		mx.rotate_global(_staff, _rq(Vector3.RIGHT, _st.y + keep) * _rq(Vector3.BACK, -_st.x))

	# --- weather ---
	# under a roof, in a room or underground none of it reaches him (28 Nov: the wind, the gale's flutter, the lean into it, the
	# hunch and the soaking all read the open sky's weather, so his robe streamed and he was drenched inside the Keg in a storm)
	var open: float = 1.0 - clampf(float(wx.get("shelter", WxState.shelter)), 0.0, 1.0)
	var wdir: Vector2 = wx.get("dir", WxState.dir)
	var wst: float = float(wx.get("strength", WxState.strength)) * open
	var gale: float = float(wx.get("gale", WxState.gale)) * open
	var turb: float = float(wx.get("turbulence", WxState.turbulence)) * open
	var kinds: Dictionary = wx.get("w", WxState.w)
	# the cloth: the wind's push, its travelling gusts (the foliage's gust field: the same speed and wavelength, so a gust that
	# runs through the trees runs through his robe the same way), and in a strong wind a flutter that a gale makes a whipping
	var shear: float = float(wx.get("shear", WxState.shear)) * open
	_gclock = fposmod(_gclock + dt * 2.4 * (0.6 + 2.0 * wst) * (1.0 + 0.5 * shear), 100000.0)
	var wd3 := Vector3(wdir.x, 0.0, wdir.y)
	var crest := 0.5 + 0.5 * sin((world.origin.x * wdir.x + world.origin.z * wdir.y - _gclock) * 0.07)
	var gk := (0.6 + 0.4 * crest + 0.4 * shear) * (1.0 + 0.5 * gale * gale)
	var fl := wst * wst * (0.25 + turb) * (1.0 + gale) * 0.6
	var side := Vector3(-wd3.z, 0.0, wd3.x)
	var flutter := side * (sin(_t * 9.1) * 0.6 + sin(_t * 14.3 + 1.7) * 0.4) + Vector3.UP * (sin(_t * 11.7 + 0.4) * 0.2 + sin(_t * 22.9) * 0.1) \
		+ wd3 * sin(_t * 7.3 + 2.1) * 0.5
	cloth_wind = wd3 * (wst * 1.7 * gk) * (1.0 - 0.5 * soak) + flutter * fl * 1.4 * (1.0 - 0.8 * soak)
	# its gusts on the robe (W30): noise, not a sine (the crest above is a 90 m wave: a slow swell), so the skirt is pushed back and
	# forth irregularly, about a gust a second, and the gusts veer
	var gn := _gnoise.get_noise_1d(_t * 90.0)                        # (FastNoiseLite's default frequency 0.01: ~0.9 Hz features)
	var gv := _gnoise.get_noise_1d(_t * 70.0 + 5000.0)
	robe_wind = wd3.rotated(Vector3.UP, gv * (0.25 + 0.35 * turb)) * (wst * ROBE_WIND * gk * maxf(1.0 + (0.6 + 0.2 * turb) * gn * 1.6, 0.25))
	robe_turb = clampf(turb * (0.5 + 0.5 * gale) + 0.2 * gale, 0.0, 1.0)
	# the chains (mantle, hood, sleeves, bells, tail, the lantern's chain; the skirt is its own simulation since round 10): at most
	# ~45 degrees off the hang (the chains' gravity is 2.2). The 1.5 cap (~35 degrees) was set when the chains carried the skirt
	# too and a gale lifted it to his waist; with the skirt now leaning and billowing in a gale (28 Nov) the cape and sleeves at
	# 1.5 hung nearly still beside it
	if cloth_wind.length() > 2.2:
		cloth_wind = cloth_wind.normalized() * 2.2
	var push := smoothstep(0.3, 1.0, wst) * (0.55 + 0.45 * gale)
	var wl := world.basis.orthonormalized().inverse() * Vector3(wdir.x, 0.0, wdir.y)
	_gust = 0.6 * sin(_t * 1.7) * sin(_t * 0.63 + 1.1) + 0.4 * sin(_t * 4.3 + 0.7) * turb
	var wpush := Vector2(wl.x, wl.z) * push * (1.0 + 0.25 * _gust)
	_wind = _wind.lerp(wpush, 1.0 - exp(-3.0 * dt))
	if _wind.length_squared() > 0.0001:
		# into the wind: the trunk tips toward where it blows from (a head wind pitches him forward)
		var lean := -_wind * deg_to_rad(10.0)
		var lq := _rq(Vector3.RIGHT, lean.y) * _rq(Vector3.BACK, -lean.x)
		mx.rotate_global(_spine, Quaternion.IDENTITY.slerp(lq, 0.3))
		mx.rotate_global(_chest, Quaternion.IDENTITY.slerp(lq, 0.35))
		mx.rotate_global(_uchest, Quaternion.IDENTITY.slerp(lq, 0.35))
		mx.rotate_global(_neck, Quaternion.IDENTITY.slerp(lq.inverse(), 0.35))   # the head keeps to the road
	var hn := 0.0
	var lf := 0.0
	for k: String in kinds:
		hn = maxf(hn, float(kinds[k]) * float(HUNCH.get(k, 0.0)))
		lf = maxf(lf, float(kinds[k]) * float(LIFT.get(k, 0.0)))
	_hunch = lerpf(_hunch, hn * open * (0.5 + 0.5 * _free), 1.0 - exp(-1.5 * dt))
	# wet and snow on his clothes: soaked in a minute or so of heavy rain, dried over a few; snow settles slowly, rain melts it
	var rn := 0.0
	for k: String in kinds:
		rn = maxf(rn, float(kinds[k]) * float(RAIN.get(k, 0.0)))
	var dry: float = open * (1.0 - clampf(float(wx.get("cover", WxState.cover)), 0.0, 1.0))      # (a porch, a stall or a crown keeps the rain off; not the wind)
	rn = maxf(rn, 0.6 * WxState.front_rain) * dry             # (the slow front's ordinary rain wets him too; a roof keeps him dry)
	rn = float(wx.get("soak", rn))
	soak = clampf(soak + dt * (0.045 * rn if rn > soak else -0.006), 0.0, maxf(rn, soak))
	var sf: float = wx.get("snowfall", maxf(WxState.snowfall, float(kinds.get("blizzard", 0.0))) * dry)
	snow = clampf(snow + dt * (0.2 * sf - 0.004 - 0.05 * rn * (1.0 - sf)), 0.0, maxf(sf, snow)) if sf > 0.01 or snow > 0.0 else 0.0
	if wx.has("soak_set"):                                    # (a review scene: soaked or snowed on at once)
		soak = float(wx["soak_set"])
	if wx.has("snow_set"):
		snow = float(wx["snow_set"])
	_lift = lerpf(_lift, lf * _free, 1.0 - exp(-2.0 * dt))
	if _hunch > 0.002:
		var h := _hunch
		mx.rotate_global(_chest, _rq(Vector3.RIGHT, -deg_to_rad(3.0) * h))
		mx.rotate_global(_uchest, _rq(Vector3.RIGHT, -deg_to_rad(5.0) * h))
		mx.rotate_global(_neck, _rq(Vector3.RIGHT, -deg_to_rad(4.0) * h))
		mx.rotate_global(_head, _rq(Vector3.RIGHT, -deg_to_rad(6.0) * h))
		if _sh[0] >= 0:                                      # shoulders up and in, the arms drawn close
			mx.rotate_global(_sh[0], _rq(Vector3.BACK, -deg_to_rad(5.0) * h) * _rq(Vector3.UP, -deg_to_rad(4.0) * h))
			mx.rotate_global(_sh[1], _rq(Vector3.BACK, deg_to_rad(5.0) * h) * _rq(Vector3.UP, deg_to_rad(4.0) * h))
			mx.rotate_global(_ua[0], _rq(Vector3.BACK, deg_to_rad(4.0) * h))
			mx.rotate_global(_ua[1], _rq(Vector3.BACK, -deg_to_rad(3.0) * h))
	if _lift > 0.002 and _lift_clip != null:
		# the lantern held up before him (idle_lantern's own lifted arm), still carried with the walk's sway
		mx.over(_lift_clip, _lift_t, _lift * (1.0 - 0.25 * _gait), _m_larm)
		mx.rotate_global(_ua[0], _rq(Vector3.RIGHT, swing_l * 0.35 * _lift))
	_air_layer(dt)
	_settle_layer(dt)


## Round 9 (Luke: the jump and fall held a still pose): in the air he is never a statue. Rising, the arms lift out and a little
## forward to balance and the knees draw up; past the apex the arms spread wider, the legs reach for the ground (the lead leg
## more), the trunk leans in and the head looks down for the landing; and a slow sway of the arms and a pedal of the legs
## run through it, growing with the time aloft. Every channel on its own spring toward its target (no pop at take-off), the
## layer eased in and out by weight; the landing clips take over with their own inertialization.
func _air_layer(dt: float) -> void:
	var aloft := air_t >= 0.0
	_air_w = lerpf(_air_w, 1.0 if aloft else 0.0, 1.0 - exp(-(10.0 if aloft else 14.0) * dt))
	var rise := clampf(air_vy / 5.0, 0.0, 1.0) if aloft else 0.0
	var fall := clampf(-air_vy / 6.0, 0.0, 1.0) if aloft else 0.0
	var tgt := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	if aloft:
		tgt[0] = 0.12 + 0.12 * rise + 0.3 * fall          # arms out (rad)
		tgt[1] = 0.22 * rise - 0.12 * fall                 # arms forward
		tgt[2] = 0.38 * rise * (1.0 - fall)                # knees drawn up
		tgt[3] = 0.32 * fall                               # legs reach for the ground
		tgt[4] = 0.07 * rise - 0.12 * fall                 # trunk back (+) or in (-)
	for k in 5:
		var sp := spring_z(_air[k], _air_v[k], tgt[k], 9.0, 0.62, dt)
		_air[k] = sp.x
		_air_v[k] = sp.y
	var w := _air_w
	if w < 0.002:
		return
	var at := maxf(air_t, 0.0)
	var grow := smoothstep(0.05, 0.5, at)
	var sway := sin(at * 6.3) * 0.07 * grow                # the arms' balance sway and the legs' pedal (rad)
	var pedal := sin(at * 5.1 + 0.8) * 0.09 * grow
	var arms := w * air_arms
	if _ua[0] >= 0 and arms > 0.002:
		# left arm out = a turn about the back axis one way, the right the other (x right, y up, -z forward)
		mx.rotate_global(_ua[0], _rq(Vector3.BACK, -(_air[0] + sway) * arms) * _rq(Vector3.RIGHT, (_air[1] + sway * 0.6) * arms))
		mx.rotate_global(_ua[1], _rq(Vector3.BACK, (_air[0] - sway) * arms) * _rq(Vector3.RIGHT, (_air[1] - sway * 0.6) * arms))
		mx.rotate_global(_la[0], _rq(Vector3.RIGHT, (0.15 * _air[0] + 0.1) * arms))
		mx.rotate_global(_la[1], _rq(Vector3.RIGHT, (0.15 * _air[0] + 0.1) * arms))
	if _thigh[0] >= 0:
		# the left leg leads the reach, the right trails a little; knees tuck on the rise, extend toward the ground in the fall
		var lead := (_air[2] + _air[3] * 1.0 + pedal) * w
		var trail := (_air[2] * 0.8 + _air[3] * 0.35 - pedal) * w
		mx.rotate_global(_thigh[0], _rq(Vector3.RIGHT, lead))
		mx.rotate_global(_thigh[1], _rq(Vector3.RIGHT, trail))
		if _shin[0] >= 0:
			mx.rotate_global(_shin[0], _rq(Vector3.RIGHT, -(_air[2] * 1.3 + _air[3] * 0.4 + maxf(pedal, 0.0)) * w))
			mx.rotate_global(_shin[1], _rq(Vector3.RIGHT, -(_air[2] * 1.1 + _air[3] * 0.9 + maxf(-pedal, 0.0)) * w))
	var tq := _rq(Vector3.RIGHT, _air[4] * w)
	mx.rotate_global(_spine, Quaternion.IDENTITY.slerp(tq, 0.4))
	mx.rotate_global(_chest, Quaternion.IDENTITY.slerp(tq, 0.6))
	mx.rotate_global(_head, _rq(Vector3.RIGHT, (-_air[3] * 0.5 - _air[4] * 0.5) * w))     # looks down to where he lands


## A start (WandererClips: the start one-shot begins): the weight thrown forward over the first step, a little more the faster
## he means to go (the inertia spring is kicked: he commits, then the run's own lean takes it).
func start_kick(target_speed: float) -> void:
	_in_v.y -= lerpf(0.9, 1.6, smoothstep(1.0, 4.5, target_speed))


## A stop (WandererClips: a stop one-shot begins, or a stroll halts under it): the body settles over a second and a half (a
## decaying sway of the trunk), and the first weight shift comes soon after he stands instead of seconds later.
func stop_kick(from_speed: float) -> void:
	_settle = lerpf(0.018, 0.04, smoothstep(0.8, 4.5, from_speed))
	_settle_t = 0.0
	_shift_next = _still + _rng.randf_range(0.35, 0.7)


func _settle_layer(dt: float) -> void:
	if _settle <= 0.0005:
		return
	_settle_t += dt
	var env := exp(-_settle_t * 1.9) * smoothstep(0.0, 0.25, _settle_t)
	if _settle_t > 3.0:
		_settle = 0.0
		return
	var p := sin(_settle_t * 5.2) * _settle * env           # rocks fore and aft over the planted feet, settling
	var r := sin(_settle_t * 3.1 + 1.2) * _settle * 0.6 * env
	var q := _rq(Vector3.RIGHT, p) * _rq(Vector3.BACK, r)
	mx.rotate_global(_spine, Quaternion.IDENTITY.slerp(q, 0.5))
	mx.rotate_global(_chest, Quaternion.IDENTITY.slerp(q, 0.4))
	mx.rotate_global(_neck, Quaternion.IDENTITY.slerp(q.inverse(), 0.5))    # the head keeps its gaze
	for i in 2:
		if _ua[i] >= 0:
			mx.rotate_global(_ua[i], _rq(Vector3.RIGHT, -p * 1.4 * _free))   # the hanging arms swing on with it


static func _crit(x: float, v: float, target: float, omega: float, dt: float) -> Vector2:
	var d := x - target
	var e := exp(-omega * dt)
	var j := v + omega * d
	return Vector2(target + (d + j * dt) * e, (v - omega * j * dt) * e)
