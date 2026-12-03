extends RefCounted
## Foot locks for a clip-driven biped: a ball that comes down (its height in the mixed pose under ON) is held on the ground
## point where it landed; while it stays down, LegIK carries the foot by whatever the clips' blend would have slid it (a
## speed change, a stick swung round in the lock-on, a blend into a one-shot). A hold that grows past STEP is not dragged:
## the foot is let go as a quick step (lifted, carried to where the clips put it, set down there, held again), as a body
## re-plants a foot it has turned or pushed off: one foot at a time, unless a hold passes MAX or would straighten its
## leg (REACH), which steps whatever the other foot does. A hold is never dragged. Lifted by the clip, the hold lets go
## smoothly. Value types in preallocated arrays: nothing allocated per tick.
## No class_name (project rule): const FootLock := preload("res://core/anim/foot_lock.gd")

const ON := 0.045                   ## ball height (m at the clips' scale) under which a foot is down
const OFF := 0.075                  ## ...and over which it is up again
const MAX := 0.18                   ## the farthest a hold carries a foot from where the clips put it
const STEP := 0.09                  ## a hold this far from the clips' foot is re-planted by a step...
const STEP_T := 0.16                ## ...taking this long (s)...
const LIFT := 0.06                  ## ...the foot this high (m) at its middle
const REACH := 0.985                ## a hold that would straighten the leg past this share of its length is re-planted too

var at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])      ## world point each ball is held on
var on := PackedByteArray([0, 0])
var off := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])     ## world offset the IK carries each foot by
var sk := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])      ## the same in the skeleton's space (LegIK.set_lock)
var rest := PackedFloat32Array([0.02, 0.02])                    ## each ball's height at rest on this model (rig space)
var step_t := PackedFloat32Array([-1.0, -1.0])                  ## a step's clock (s); -1: none
var steps := 0                                                  ## steps taken (the review counts them)
var reach := PackedFloat32Array([0.0, 0.0])                     ## each leg's length, hip to ankle (setup)
var ratio := PackedFloat32Array([0.0, 0.0])                     ## the last hold's reach over the leg's length (a probe)
var seen := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])     ## each ball where the clips put it this tick (world; a probe)
var _from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])   ## the offset a step starts from


## The balls' rest heights from the model's own skeleton (a model's toes sit at its own height off the ground), and each
## leg's reach (hip to ankle, straight) from its thigh, shin and foot bones (`legs`: up, low, end per leg; may be empty).
func setup(skel: Skeleton3D, toes: PackedInt32Array, skel_in_rig: Transform3D, legs := PackedInt32Array()) -> void:
	for i in 2:
		if toes[i] >= 0:
			rest[i] = (skel_in_rig * skel.get_bone_global_rest(toes[i])).origin.y
		if legs.size() == 6 and legs[i * 3] >= 0 and legs[i * 3 + 1] >= 0 and legs[i * 3 + 2] >= 0:
			var a := skel.get_bone_global_rest(legs[i * 3]).origin
			var b := skel.get_bone_global_rest(legs[i * 3 + 1]).origin
			var c := skel.get_bone_global_rest(legs[i * 3 + 2]).origin
			reach[i] = (b - a).length() + (c - b).length()


## balls: each ball's place in the rig's space from this tick's mixed pose; k: the model's scale over the clips'.
## ankles / hips: each leg's ankle and hip joint in the rig's space (the same pose): a hold the leg could not reach
## without straightening past REACH of its length is re-planted by a step rather than dragged (the clamp slid it).
func update(balls: PackedVector3Array, rig_xf: Transform3D, skel_basis: Basis, k: float, allowed: bool, dt: float,
		ankles := PackedVector3Array(), hips := PackedVector3Array()) -> void:
	var inv := skel_basis.inverse()
	var rel := 1.0 - exp(-18.0 * dt)
	var kw := k * rig_xf.basis.get_scale().y            # k in world metres (the wanderer's rig is scaled: Player.BODY_SCALE)
	for i in 2:
		var h := (balls[i].y - rest[i]) / k + 0.02         # over its own rest, on the clips' scale (rest 0.02)
		var w := rig_xf * balls[i]
		var w_prev := seen[i] if seen[i] != Vector3.ZERO else w
		seen[i] = w
		if step_t[i] >= 0.0:
			if allowed:
				step_t[i] += dt
				var u := minf(step_t[i] / STEP_T, 1.0)
				var o := _from[i] * (1.0 - u * u * (3.0 - 2.0 * u))
				o.y = LIFT * kw * sin(PI * u) * (1.0 - smoothstep(ON, OFF * 2.0, h))     # a foot the clip lifts needs no more
				off[i] = o
				if u >= 1.0:
					step_t[i] = -1.0
					off[i] = Vector3.ZERO
				sk[i] = inv * off[i]
				continue
			step_t[i] = -1.0
		if allowed and on[i] == 0 and h < ON:
			on[i] = 1
			# held where it was drawn at the last tick (a release still running carries on): the frames drawn between that
			# tick and this one show the foot there, not still closing the last few mm of its swing (at 120 or 144 Hz)
			at[i] = w_prev + off[i]
			at[i].y = w.y
		elif on[i] == 1 and (not allowed or h > OFF):
			on[i] = 0
		if on[i] == 1:
			var o := at[i] - w
			o.y = 0.0
			var lim := MAX * kw
			if o.length() > 1.0 * kw:                    # a teleport: a new hold
				at[i] = w
				o = Vector3.ZERO
			elif (o.length() > STEP * kw and step_t[1 - i] < 0.0) or o.length() > lim or (o.length() > 0.01 * kw and _short(i, o, rig_xf, ankles, hips)):
				on[i] = 0                                # let go: a step to where the clips have the foot
				step_t[i] = 0.0
				_from[i] = o
				steps += 1
			off[i] = o
		else:
			off[i] = off[i].lerp(Vector3.ZERO, rel)
		sk[i] = inv * off[i]


## The hold would ask leg i past REACH of its length.
func _short(i: int, o: Vector3, rig_xf: Transform3D, ankles: PackedVector3Array, hips: PackedVector3Array) -> bool:
	if ankles.size() != 2 or hips.size() != 2 or reach[i] <= 0.0:
		return false
	ratio[i] = (rig_xf * ankles[i] + o - rig_xf * hips[i]).length() / (reach[i] * rig_xf.basis.get_scale().y)     # (reach: skeleton metres)
	return ratio[i] > REACH


func clear() -> void:
	on.fill(0)
	off.fill(Vector3.ZERO)
	sk.fill(Vector3.ZERO)
	step_t.fill(-1.0)
