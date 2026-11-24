class_name StepFx
extends RefCounted
## Rift Step (core/player/player_evasion.gd shadowstep), rebuilt on the real-FX kit. UMBRAL: the body is torn out of the air, and
## the air remembers. No tear sprite, no ribbon: matter and light.
##   depart   the light under the wanderer dips (a negative light), a shock of air along the line, a 2-frame flash, streaks torn
##            toward the far end, the dust displaced in a skirt, and a ghost of the body: lit void smoke in its shape that thins
##   line     motes and wisps strung along the path over 0.28 s (the marked corridor, told by matter)
##   arrive   a flash and a hard light at the far end, a shock of air facing the travel plus one along the ground, streaks fanned
##            forward bouncing on the floor, dust, a few chips
##   reveal   0.2 s later the body re-forms out of the dark: motes drawn in, a small flash
## Gameplay is the caller's (range, i-frames, marks); this is only what is seen.

const EL := &"umbral"


static func depart(from: Vector3, dir: Vector3) -> void:
	var body := from + Vector3.UP * 0.95
	var floor_y := RealFx.ground(from, from.y - 0.02)
	RealFx.light(from + Vector3.UP * 0.4, EL, 4.5, 4.5, 0.5, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.shock(body, dir, EL, 1.7, 0.36, 0.055)
	RealFx.flash(body, EL, 0.55, 2, 0.4)
	RealFx.sparks(body, dir, EL, {"count": 0.6, "cone": 0.35, "speed": Vector2(4.0, 9.0), "life": 0.35, "streak": 0.06, "gravity": Vector3.ZERO, "drag": 0.5})
	RealFx.dust(from, Vector3.UP, EL, 1.1, 0.8, {"life": 1.2, "ground": floor_y})
	# the ghost: the body's own shape in lit void smoke, left standing a moment, thinning as it drifts
	RealFx.smoke(body, EL, {"count": 0.6, "size": Vector2(0.7, 1.2), "life": 1.7, "up": Vector3.UP, "radius": 0.32, "cone": 0.5, "speed": Vector2(0.05, 0.5),
		"lift": 0.25, "grow": 1.2, "hot": 0.25, "decay": 2.4})
	RealFx.embers(body, EL, {"count": 0.3, "life": 1.8, "radius": 0.35, "cone": PI, "speed": Vector2(0.1, 0.5), "lift": 0.6})
	RealFx.haze(body, EL, 0.7, 1.0, 0.016)


## The path between: four knots of motes along the line and wisps through its middle, over the time of the step.
static func line(from: Vector3, to: Vector3, reach: float) -> void:
	var a := from + Vector3.UP
	var b := to + Vector3.UP
	for i in 4:
		var u := (float(i) + 0.5) / 4.0
		var p := a.lerp(b, u)
		RealFx.later(u * 0.28, func() -> void:
			RealFx.embers(p, EL, {"count": 0.12, "life": 1.4, "radius": reach * 0.5, "cone": PI, "lift": 0.3, "speed": Vector2(0.05, 0.3)})
			if i % 2 == 1:
				RealFx.smoke(p, EL, {"count": 0.12, "size": Vector2(0.4, 0.8), "life": 1.2, "radius": 0.25, "speed": Vector2(0.05, 0.3), "lift": 0.2, "grow": 1.4, "hot": 0.15}))


static func arrive(to: Vector3, dir: Vector3) -> void:
	var body := to + Vector3.UP * 0.95
	var floor_y := RealFx.ground(to, to.y - 0.02)
	RealFx.flash(body, EL, 0.85, 3, 0.7)
	RealFx.core(body, EL, 0.45, 0.25, RealCurves.PULSE, 1.6, 0.3)
	RealFx.light(body, EL, 5.0, 6.0, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.shock(body, dir, EL, 2.0, 0.4, 0.07)                                         # the shock of air that faces the travel
	RealFx.shock(to + Vector3.UP * 0.08, Vector3.UP, EL, 1.8, 0.45, 0.05)
	RealFx.sparks(body, dir, EL, {"count": 1.0, "cone": 0.8, "speed": Vector2(3.0, 8.0), "life": 0.55, "ground": floor_y, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045})
	RealFx.dust(to, Vector3.UP, EL, 1.3, 0.9, {"life": 1.4, "ground": floor_y})
	RealFx.debris(to + Vector3.UP * 0.15, Vector3.UP, EL, {"count": 0.25, "speed": Vector2(2.0, 5.0), "ground": floor_y})
	RealFx.embers(body, EL, {"count": 0.35, "life": 2.0, "radius": 0.4, "cone": PI, "speed": Vector2(0.1, 0.6), "lift": 0.5})


## The body re-forms out of the dark at the far end.
static func reveal(at: Vector3) -> void:
	var body := at + Vector3.UP
	RealFx.sparks(body, Vector3.UP, EL, {"count": 0.5, "ring": 0.7, "cone": PI, "speed": Vector2(0.1, 0.5), "pull": 10.0, "life": 0.25, "gravity": Vector3.ZERO,
		"drag": 0.4, "streak": 0.05, "size": Vector2(0.018, 0.035)})
	RealFx.flash(body, EL, 0.4, 2, 0.3)
	RealFx.light(body, EL, 2.0, 3.5, 0.3, RealCurves.PULSE, {"pri": 2})
	RealFx.smoke(body, EL, {"count": 0.3, "size": Vector2(0.5, 0.9), "life": 1.0, "radius": 0.3, "speed": Vector2(0.1, 0.6), "lift": 0.3, "grow": 1.3, "hot": 0.2})
