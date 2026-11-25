extends RefCounted
## Foot locks for a clip-driven biped: a ball that comes down (its height in the mixed pose under ON) is held on the ground
## point where it landed; while it stays down, LegIK carries the foot by whatever the clips' blend would have slid it (a
## speed change, a stick swung round in the lock-on, a blend into a one-shot), up to MAX. Lifted, the hold lets go
## smoothly. Value types in preallocated arrays: nothing allocated per tick.
## No class_name (project rule): const FootLock := preload("res://core/anim/foot_lock.gd")

const ON := 0.045                   ## ball height (m at the library's scale) under which a foot is down
const OFF := 0.075                  ## ...and over which it is up again
const MAX := 0.18                   ## the farthest a hold carries a foot from where the clips put it

var at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])      ## world point each ball is held on
var on := PackedByteArray([0, 0])
var off := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])     ## world offset the IK carries each foot by
var sk := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])      ## the same in the skeleton's space (LegIK.set_lock)
var rest := PackedFloat32Array([0.02, 0.02])                    ## each ball's height at rest on this model (rig space)


## The balls' rest heights from the model's own skeleton (a model's toes sit at its own height off the ground).
func setup(skel: Skeleton3D, toes: PackedInt32Array, skel_in_rig: Transform3D) -> void:
	for i in 2:
		if toes[i] >= 0:
			rest[i] = (skel_in_rig * skel.get_bone_global_rest(toes[i])).origin.y


## balls: each ball's place in the rig's space from this tick's mixed pose; k: the model's scale over the library's.
func update(balls: PackedVector3Array, rig_xf: Transform3D, skel_basis: Basis, k: float, allowed: bool, dt: float) -> void:
	var inv := skel_basis.inverse()
	var rel := 1.0 - exp(-18.0 * dt)
	for i in 2:
		var h := (balls[i].y - rest[i]) / k + 0.02         # over its own rest, on the library's scale (rest 0.02)
		var w := rig_xf * balls[i]
		if allowed and on[i] == 0 and h < ON:
			on[i] = 1
			at[i] = w + off[i]                       # held where it shows now (a release still running carries on)
		elif on[i] == 1 and (not allowed or h > OFF):
			on[i] = 0
		if on[i] == 1:
			var o := at[i] - w
			o.y = 0.0
			var lim := MAX * k
			if o.length() > 1.0 * k:                    # a teleport: a new hold
				at[i] = w
				o = Vector3.ZERO
			elif o.length() > lim:                      # past its reach the hold is dragged along, never snapped back
				at[i] = w + o.limit_length(lim)
				o = o.limit_length(lim)
			off[i] = o
		else:
			off[i] = off[i].lerp(Vector3.ZERO, rel)
		sk[i] = inv * off[i]


func clear() -> void:
	on.fill(0)
	off.fill(Vector3.ZERO)
	sk.fill(Vector3.ZERO)
