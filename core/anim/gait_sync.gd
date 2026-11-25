extends RefCounted
## Contact sync for blended cycles: every cycle puts a foot down at 0 and 0.5; what differs is when feet lift (its duty).
## Blending two cycles at one phase would then blend a planted foot with a lifted one. Instead each is sampled where its
## own lift-off falls at the blend's: piecewise linear in each half cycle. A cycle's event is its own lift-off when it runs
## (duty < 0.5) and the other foot's lift-off when it walks (duty - 0.5); only cycles of one class are synced together.
## No class_name (project rule): const GaitSync := preload("res://core/anim/gait_sync.gd")


static func event(duty: float) -> float:
	return duty if duty < 0.5 else duty - 0.5


## The phase cycle of `duty` is sampled at when the blend's event sits at `ebar` and the shared phase is `phase`.
static func local(phase: float, ebar: float, duty: float) -> float:
	var e := clampf(event(duty), 0.02, 0.48)
	var eb := clampf(ebar, 0.02, 0.48)
	var h := 0.0 if phase < 0.5 else 0.5
	var p := phase - h
	if p < eb:
		return h + p * e / eb
	return h + e + (p - eb) * (0.5 - e) / (0.5 - eb)
