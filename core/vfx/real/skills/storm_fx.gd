class_name StormFx
extends RefCounted
## Rift Storm (core/skills/skill_storm.gd), rebuilt on the real-FX kit. STORM: cold blue-white, branching, flickering, ozone.
## The jagged forks themselves stay CastFx.lightning (the arcs); everything round them is matter and light:
##   GATHER  (the cast, at the staff) a cold core swelling, sparks drawn in, a flickering light, ozone dust lifting under the caster
##   STRIKE  (each link, t0) a 2-frame flash with a long star, the afterimage of the stroke, a refraction ring, sparks bouncing off
##           the floor, fused chips and a scorch where it struck, a light that flickers (the air cracking)
##   TAIL    the scorches re-crackle 0.3 / 0.6 / 0.9 s after, ozone haze
##   HEAD    (Thunderhead) a big flash, the ring to its radius, cold smoke and blue motes rising for 2 s
## Restraint: only the flash, the afterimage and the spark heads go HDR; smoke, dust and the scorch stay dark.


const EL := &"storm"


## The staff gathering the charge an instant before the stroke leaves it.
static func gather(muzzle: Vector3, feet: Vector3) -> void:
	RealFx.core(muzzle, EL, 0.3, 0.22, RealCurves.SWELL, 1.9, 0.7)
	RealFx.sparks(muzzle, Vector3.UP, EL, {"count": 0.5, "radius": 0.5, "cone": PI, "speed": Vector2(0.2, 0.8), "pull": 14.0, "life": 0.22,
		"gravity": Vector3.ZERO, "drag": 0.4, "streak": 0.05, "size": Vector2(0.015, 0.03)})
	RealFx.light(muzzle, EL, 3.5, 6.0, 0.25, RealCurves.PULSE, {"pri": 3, "flicker": 0.5})
	RealFx.haze(muzzle, EL, 0.5, 0.35, 0.012)
	RealFx.dust(feet, Vector3.UP, EL, 1.4, 0.3, {"life": 0.8, "size": Vector2(0.4, 0.8)})


## One stroke landing at `at` (a foe's chest, or the ground). `from` the stroke's origin, `k` 0..1 (a weaker link is smaller).
static func strike(from: Vector3, at: Vector3, k: float) -> void:
	var fy := RealFx.ground(at)
	var on_floor := fy > -9000.0 and at.y - fy < 2.4
	var floor_y := fy if on_floor else -10000.0
	var feet := Vector3(at.x, fy if on_floor else at.y, at.z)
	var kk := clampf(k, 0.4, 1.0)
	ArcFx.afterimage(from, at, EL, kk)
	RealFx.flash(at, EL, 0.7 * kk, 2, 1.0)
	RealFx.light(at, EL, 8.0 * kk, 7.0, 0.22, RealCurves.PULSE, {"pri": 2, "flicker": 0.6})
	RealFx.shock(at, Vector3.ZERO, EL, 1.2 * kk, 0.28, 0.05)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.7 * kk, "cone": PI, "speed": Vector2(2.5, 8.0), "life": 0.55, "ground": floor_y,
		"streak": 0.05, "gravity": Vector3(0.0, -10.0, 0.0), "size": Vector2(0.015, 0.035)})
	if on_floor:
		RealFx.shock(feet + Vector3.UP * 0.05, Vector3.UP, EL, 1.4 * kk, 0.32, 0.04)
		RealFx.dust(feet, Vector3.UP, EL, 1.1, 0.4 * kk, {"life": 0.9, "size": Vector2(0.4, 0.8)})
		RealFx.debris(feet + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.35 * kk, "cone": 1.0, "speed": Vector2(2.0, 5.0), "ground": floor_y, "size": Vector2(0.02, 0.05)})
		RealFx.decal(feet, Vector3.UP, &"scorch", 0.8 * kk, 7.0, EL, 0.9)
	RealFx.kick(at, 0.12 * kk, 10.0)
	# the tail: the stricken spot crackles again, then the ozone hangs
	RealFx.later(0.3, func() -> void: _crackle(at, floor_y, 0.35))
	RealFx.later(0.6, func() -> void: _crackle(at, floor_y, 0.22))
	RealFx.later(0.9, func() -> void:
		_crackle(at, floor_y, 0.14)
		RealFx.haze(at + Vector3.UP * 0.2, EL, 0.7, 1.1, 0.01))


static func _crackle(at: Vector3, floor_y: float, count: float) -> void:
	RealFx.sparks(at, Vector3.UP, EL, {"count": count, "cone": 1.2, "speed": Vector2(1.0, 3.5), "life": 0.3, "ground": floor_y,
		"streak": 0.04, "gravity": Vector3(0.0, -8.0, 0.0), "size": Vector2(0.012, 0.025)})
	RealFx.light(at, EL, 1.6, 4.0, 0.12, RealCurves.PULSE, {"pri": 0, "flicker": 0.8})


## Rank III: the last foe bursts. `radius` the damage radius (BURST_R).
static func thunderhead(at: Vector3, radius: float) -> void:
	var fy := RealFx.ground(at)
	var on_floor := fy > -9000.0 and at.y - fy < 2.4
	var floor_y := fy if on_floor else -10000.0
	var feet := Vector3(at.x, fy if on_floor else at.y - 0.9, at.z)
	RealFx.flash(at, EL, radius * 0.5, 3, 1.0)
	RealFx.core(at, EL, radius * 0.22, 0.3, RealCurves.PULSE, 1.8, 0.5)
	RealFx.light(at, EL, 11.0, radius * 3.0, 0.4, RealCurves.PULSE, {"pri": 3, "flicker": 0.5})
	RealFx.light(at, EL, 2.2, radius * 2.0, 1.6, RealCurves.TAIL, {"pri": 1, "flicker": 0.6})
	RealFx.shock(at, Vector3.ZERO, EL, radius * 1.2, 0.4, 0.06)
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, EL, radius, 0.45, 0.05)           # on the damage radius
	RealFx.smoke(at, EL, {"count": 0.6, "size": Vector2(0.7, 1.3), "life": 2.4, "up": Vector3.UP, "cone": 0.8, "speed": Vector2(0.6, 2.2),
		"radius": 0.3, "lift": 0.8, "grow": 2.2, "hot": 0.2, "decay": 1.2})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 1.0, "cone": PI, "speed": Vector2(3.0, 10.0), "life": 0.7, "ground": floor_y, "streak": 0.05,
		"gravity": Vector3(0.0, -10.0, 0.0)})
	RealFx.embers(at, EL, {"count": 0.7, "life": 2.0, "cone": 1.3, "speed": Vector2(0.4, 1.4), "lift": 1.0, "radius": radius * 0.5})
	RealFx.haze(at, EL, radius * 0.6, 1.8, 0.02)
	if on_floor:
		RealFx.dust(feet, Vector3.UP, EL, radius * 0.9, 0.8, {"life": 1.4})
		RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.8, 9.0, EL, 1.0)
	RealFx.kick(at, 0.35, 14.0)
