class_name StepFx
extends RefCounted
## Rift Step (core/player/player_evasion.gd shadowstep) on the real-FX kit. UMBRAL. Its shape is a RIFT: a tall wound torn in
## the air where the wanderer stood, a smear of void drawn along the line of the step, a second wound opening at the far end.
##   depart   the light under the wanderer dips (a negative light), the rift tears open where the body was and is eaten shut
##   line     a band of streaming void along the path for a third of a second (the marked corridor)
##   arrive   the far rift, a ring of shadow run out over the ground under it, slivers thrown up, a hard light
##   reveal   0.2 s later the body re-forms out of the dark: a ring drawn in, a small flash
## Gameplay is the caller's (range, i-frames, marks); this is only what is seen.

const EL := &"umbral"


## A wound in the air: tall, narrow, black at its heart, its edges streaming upward.
static func _rift(body: Vector3, tall: float, life: float) -> void:
	RealFx.card(body, EL, &"wisp", 1.0, life, {"size": Vector3(0.5, tall * 0.5, 1.0), "to": Vector3(1.9, tall, 1.0), "roll": 0.0, "grow": 5.0,
		"tile": Vector2(0.7, 0.9), "scroll": Vector2(0.0, -1.6), "body": 0.6, "erode": Vector2(0.16, 0.7), "fade": Vector3(0.25, 0.25, 0.44), "tin": 0.0,
		"tout": 0.6, "distort": 0.16, "edge": 0.25, "depth": 0.5})


static func depart(from: Vector3, dir: Vector3) -> void:
	var body := from + Vector3.UP * 0.95
	RealFx.light(from + Vector3.UP * 0.4, EL, 2.5, 3.5, 0.45, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.shock(body, dir, EL, 1.7, 0.36, 0.055)
	RealFx.flash(body, EL, 0.4, 2, 0.4)
	_rift(body, 2.4, 0.6)
	RealFx.sparks(body, dir, EL, {"count": 0.25, "cone": 0.35, "speed": Vector2(4.0, 9.0), "life": 0.35, "streak": 0.06, "gravity": Vector3.ZERO, "drag": 0.5})
	RealFx.embers(body, EL, {"count": 0.2, "life": 1.6, "radius": 0.35, "cone": PI, "speed": Vector2(0.1, 0.5), "lift": 0.6})


## The path between: a band of void streaming from the one rift to the other.
static func line(from: Vector3, to: Vector3, _reach: float) -> void:
	var a := from + Vector3.UP
	var b := to + Vector3.UP
	# (10 Dec: 1.7 m wide and cream inside it ran from under the lens as a fan of white ribbons: now a narrow tapered lilac wake)
	RealFx.strip(a, b, EL, &"wisp", 0.6, 0.45, {"tile": Vector2(1.0, 0.5), "scroll": Vector2(0.0, -3.0), "body": 0.12, "erode": Vector2(0.16, 0.7),
		"fade": Vector3(0.25, 0.25, 0.5), "tin": 0.15, "tout": 0.6, "distort": 0.08, "edge": 0.3, "depth": 1.1, "energy": 0.7, "near": 3.0})
	RealFx.embers(a.lerp(b, 0.5), EL, {"count": 0.2, "life": 1.2, "radius": a.distance_to(b) * 0.3, "cone": PI, "lift": 0.3, "speed": Vector2(0.05, 0.3)})


static func arrive(to: Vector3, dir: Vector3) -> void:
	var body := to + Vector3.UP * 0.95
	var floor_y := RealFx.ground(to, to.y - 0.02)
	var feet := Vector3(to.x, floor_y, to.z)
	RealFx.flash(body, EL, 0.6, 3, 0.7)
	RealFx.light(body, EL, 5.0, 6.0, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.shock(body, dir, EL, 2.0, 0.4, 0.07)                                         # the shock of air that faces the travel
	_rift(body, 2.6, 0.7)
	RealFx.ring(feet, Vector3.UP, EL, &"wisp", 0.3, 2.0, 0.45, {"body": 0.16, "width": 0.55, "tile": Vector2(4.0, 0.6), "tin": 0.0, "tout": 0.6,
		"distort": 0.12, "edge": 0.2})
	RealFx.sparks(body, dir, EL, {"count": 0.3, "cone": 0.8, "speed": Vector2(3.0, 8.0), "life": 0.55, "ground": floor_y, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045})
	RealFx.debris(to + Vector3.UP * 0.15, Vector3.UP, EL, {"count": 0.4, "speed": Vector2(2.0, 5.0), "ground": floor_y, "mesh": &"shard", "size": Vector2(0.08, 0.2)})
	RealFx.decal(feet, Vector3.UP, &"scorch", 1.0, 5.0, EL, 0.6)


## The body re-forms out of the dark at the far end.
static func reveal(at: Vector3) -> void:
	var body := at + Vector3.UP
	RealFx.ring(at, Vector3.UP, EL, &"wisp", 1.3, 0.25, 0.3, {"body": 0.1, "width": 0.5, "tile": Vector2(4.0, 0.6), "scroll": Vector2(0.0, 1.8), "tin": 0.25,
		"tout": 0.4, "edge": 0.2, "energy": 0.7})
	RealFx.flash(body, EL, 0.3, 2, 0.3)
	RealFx.light(body, EL, 2.0, 3.5, 0.3, RealCurves.PULSE, {"pri": 2})
