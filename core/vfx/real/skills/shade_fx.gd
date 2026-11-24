class_name ShadeFx
extends RefCounted
## The Bound Shade (core/skills/bound_shade.gd), on the real-FX kit. UMBRAL: a wisp of the void that rides the wanderer's shoulder.
##   SUMMON  (anticipation) streaks and a lit smoke ring pulled in to the point, a core that swells; then the arrival: a flash, a
##           column of dark lit smoke, a shock ring and streaks thrown up
##   LIFE    an ember stream riding the shade (the pooled slot; none when the four are busy), no additive disc but a faint one
##   DART    a streak thrown along the line (stretched sparks, fast), a hot point at the shade; where it strikes: a flash, a
##           mark-sized spray, a wisp, a light; Wisp-Jar: a ring of cold air on the neighbours
##   DIVE    Last Breath: a hard flash and core, a negative light dip (the void eats the ground), a shock to the blast radius, a
##           lit void cloud, streaks, dust, chips, a crack that glows violet then goes dead
##   FADE    the summon in reverse: a smoke ring running out and motes rising for 2 s
const EL := &"umbral"


static func summon(at: Vector3) -> void:
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.7, "ring": 1.0, "cone": PI, "speed": Vector2(0.2, 0.8), "pull": 14.0, "life": 0.3,
		"gravity": Vector3.ZERO, "drag": 0.3, "streak": 0.06, "size": Vector2(0.018, 0.035), "energy": 1.3})
	RealFx.smoke(at, EL, {"count": 0.4, "size": Vector2(0.35, 0.6), "life": 0.5, "ring": 0.8, "ring_out": -1.6, "flat_k": 0.0, "cone": 1.4,
		"speed": Vector2(0.1, 0.5), "grow": 0.6, "hot": 0.2, "drag": 0.4})
	RealFx.core(at, EL, 0.16, 0.34, RealCurves.SWELL, 1.4, 0.2)
	RealFx.light(at, EL, 2.6, 4.0, 0.34, RealCurves.SWELL, {"pri": 2})
	RealFx.later(0.3, func() -> void:
		RealFx.flash(at, EL, 0.55, 3, 0.7)
		RealFx.smoke(at, EL, {"count": 0.45, "size": Vector2(0.4, 0.8), "life": 1.8, "up": Vector3.UP, "cone": 0.5, "speed": Vector2(0.6, 1.8),
			"radius": 0.15, "grow": 2.2, "hot": 0.3, "decay": 1.4})
		RealFx.shock(at, Vector3.ZERO, EL, 1.0, 0.3, 0.04)
		RealFx.sparks(at, Vector3.UP, EL, {"count": 0.6, "cone": 0.9, "speed": Vector2(3.0, 8.0), "life": 0.6, "gravity": Vector3(0.0, -4.0, 0.0)}))


## The ember stream riding a shade; null when the pool's four are in use.
static func life_stream(shade: Node3D) -> RealHost.Slot:
	return RealFx.stream(shade, EL, {"life": 0.7, "speed": Vector2(0.05, 0.5), "cone": 1.6, "size": Vector2(0.025, 0.05), "energy": 1.2, "flicker": 0.5, "lift": 0.3})


## A dart leaving the shade for `to`.
static func dart(from: Vector3, to: Vector3) -> void:
	var d := (to - from).normalized()
	RealFx.core(from, EL, 0.16, 0.12, RealCurves.PULSE, 1.8, 0.3)
	RealFx.sparks(from, d, EL, {"count": 0.35, "cone": 0.05, "speed": Vector2(26.0, 40.0), "life": 0.14, "gravity": Vector3.ZERO, "drag": 0.0,
		"streak": 0.06, "size": Vector2(0.02, 0.04), "energy": 1.9})


## A dart striking.
static func strike(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.38, 2, 0.5)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.5, "cone": PI, "speed": Vector2(2.5, 6.5), "life": 0.5, "gravity": Vector3(0.0, -6.0, 0.0)})
	RealFx.smoke(at, EL, {"count": 0.1, "size": Vector2(0.16, 0.3), "life": 0.9, "speed": Vector2(0.2, 0.7), "cone": 1.4, "radius": 0.05, "grow": 2.0, "hot": 0.2})
	RealFx.light(at, EL, 2.0, 3.5, 0.14, RealCurves.PULSE, {"pri": 1})


## The Wisp-Jar: the dart bursts on its neighbours.
static func jar(at: Vector3, radius: float) -> void:
	RealFx.shock(at, Vector3.ZERO, EL, radius, 0.24, 0.03)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.4, "cone": PI, "speed": Vector2(2.0, 5.0), "life": 0.4, "gravity": Vector3.ZERO})


## Last Breath: the dive ends. `radius` is the detonation's.
static func dive(at: Vector3, radius: float) -> void:
	var fy := RealFx.ground(at)
	var low := absf(at.y - fy) < 1.8
	var feet := Vector3(at.x, fy, at.z)
	RealFx.flash(at, EL, radius * 0.3, 3, 0.9)
	RealFx.core(at, EL, radius * 0.18, 0.3, RealCurves.PULSE, 1.8, 0.4)
	RealFx.light(at, EL, 6.0, radius * 2.4, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.light(at, EL, 4.0, radius * 1.8, 0.8, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.shock(at, Vector3.UP if low else Vector3.ZERO, EL, radius * 1.05, 0.4, 0.05)
	RealFx.smoke(at, EL, {"count": 0.8, "size": Vector2(0.7, 1.4), "life": 2.2, "ring": radius * 0.1, "ring_out": radius * 0.9, "flat_k": 0.5,
		"cone": 1.3, "speed": Vector2(0.4, 1.4), "lift": 0.5, "grow": 2.3, "hot": 0.4, "decay": 1.4, "ground": fy - 0.2})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.9, "cone": PI, "speed": Vector2(4.0, 11.0), "life": 0.8, "ground": fy, "streak": 0.045})
	if low:
		RealFx.dust(feet, Vector3.UP, EL, radius * 0.8, 0.7, {"life": 1.3})
		RealFx.debris(feet + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.5, "ground": fy, "life": 1.1})
		RealFx.decal(feet, Vector3.UP, &"crack", radius * 0.7, 5.0, EL, 0.9)
		RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.5, 4.0, EL, 0.5)
	RealFx.embers(at, EL, {"count": 0.5, "life": 2.4, "ring": radius * 0.6, "lift": 1.0, "speed": Vector2(0.2, 0.7), "cone": 0.7})
	RealFx.kick(at, 0.3, 10.0)


## The time runs out: the summon in reverse.
static func fade(at: Vector3) -> void:
	RealFx.smoke(at, EL, {"count": 0.35, "size": Vector2(0.3, 0.55), "life": 1.2, "ring": 0.1, "ring_out": 1.2, "cone": 1.4, "speed": Vector2(0.1, 0.5),
		"grow": 2.0, "hot": 0.1})
	RealFx.embers(at, EL, {"count": 0.35, "life": 2.0, "radius": 0.25, "speed": Vector2(0.1, 0.5), "cone": 1.2, "lift": 0.7})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.25, "cone": PI, "speed": Vector2(0.5, 1.6), "life": 0.4, "gravity": Vector3(0.0, 0.8, 0.0)})
