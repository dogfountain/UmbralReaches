class_name PealFx
extends RefCounted
## Founder's Peal (core/skills/skill_peal.gd), rebuilt on the real-FX kit. LANTERN: warm white radiance, a bell's shockwave you can
## see in the air and the dust it lifts off the ground.
##   GATHER  (the instant before the stroke) a warm core at the chest, motes drawn in, a light swell, heat shimmer: the sound made visible
##   STROKE  three refraction rings running out on the ground in the cone (0, 0.08, 0.16 s), the last at the reach; dust lifted off
##           the floor in a ring at each; a gold-white flash; pale smoke and motes carried out along the cone; chips shed; a light
##   TAIL    motes drifting in the cone for 2 s, a faint haze
## The damage area is the cone (`reach`, `half` degrees): each ring is a circle tangent to the cone's two edges, so it stays inside it.

const EL := &"lantern"


## The stroke. `chest` the caster's chest, `f` the flat unit direction, `reach` and `half` (degrees) the cone.
static func stroke(chest: Vector3, f: Vector3, reach: float, half: float) -> void:
	var feet := Vector3(chest.x, chest.y - 1.1, chest.z)
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	var sn := sin(deg_to_rad(clampf(half, 5.0, 85.0)))
	var halfr := deg_to_rad(clampf(half, 5.0, 85.0))
	# anticipation: the bell gathers (a hair of time before the rings)
	RealFx.core(chest, EL, 0.34, 0.14, RealCurves.SWELL, 2.0, 0.6)
	RealFx.sparks(chest, Vector3.UP, EL, {"count": 0.5, "radius": 0.7, "cone": PI, "speed": Vector2(0.2, 0.8), "pull": 14.0, "life": 0.16,
		"gravity": Vector3.ZERO, "drag": 0.4, "streak": 0.05, "size": Vector2(0.015, 0.03), "energy": 1.4})
	# the three rings: circles inside the cone, each reaching further, the last at the reach
	for k in 3:
		var far := reach * (0.42 + 0.29 * float(k))
		var r := far * sn / (1.0 + sn)
		var c := feet + f * (r / sn)
		var delay := 0.08 * float(k)
		var idx := k
		RealFx.later(delay, func() -> void: _ring(c, r, idx, fy))
	# t0
	RealFx.flash(chest + f * 0.8, EL, 0.7, 3, 0.8)
	RealFx.light(chest + f * 1.2, EL, 6.0, reach * 0.9, 0.35, RealCurves.PULSE, {"pri": 3})
	RealFx.light(chest + f * reach * 0.5, EL, 1.8, reach * 0.8, 1.4, RealCurves.TAIL, {"pri": 1})
	RealFx.haze(chest + f * 1.4, EL, 1.0, 0.45, 0.03)                                               # the sound as shimmer
	RealFx.smoke(chest + f * 0.8, EL, {"count": 0.5, "size": Vector2(0.5, 1.0), "life": 1.4, "up": f, "cone": halfr, "speed": Vector2(2.5, 6.0),
		"radius": 0.2, "grow": 2.0, "hot": 0.15, "drag": 0.9, "ground": fy})
	RealFx.sparks(chest + f * 0.8, f, EL, {"count": 0.9, "cone": halfr, "speed": Vector2(4.0, 10.0), "life": 0.45, "ground": fy, "streak": 0.05,
		"gravity": Vector3(0.0, -3.0, 0.0)})
	RealFx.debris(feet + f * reach * 0.6 + Vector3.UP * 0.2, Vector3.UP, EL, {"count": 0.3, "cone": 1.0, "speed": Vector2(1.5, 4.0), "ground": fy, "size": Vector2(0.02, 0.05)})
	# the tail
	RealFx.embers(feet + f * reach * 0.5 + Vector3.UP * 0.8, EL, {"count": 0.6, "life": 2.0, "cone": PI, "radius": reach * 0.3, "speed": Vector2(0.1, 0.5),
		"lift": 0.5, "energy": 1.2})
	RealFx.kick(chest, 0.2, 10.0)


static func _ring(c: Vector3, r: float, k: int, fy: float) -> void:
	var at := Vector3(c.x, fy + 0.08, c.z)
	RealFx.shock(at, Vector3.UP, EL, r, 0.4 + 0.06 * float(k), 0.055 - 0.01 * float(k))
	RealFx.dust(Vector3(c.x, fy, c.z), Vector3.UP, EL, r, 0.55 - 0.1 * float(k), {"life": 1.2, "ground": fy})   # lifted off the floor on the ring
	if k == 2:
		RealFx.shock(at + Vector3.UP * 1.0, Vector3.ZERO, EL, r * 0.7, 0.35, 0.03)                  # and a ring standing in the air


## One ring of the Carillon, all round (`ring` 0..2; `radius` CAR_R scaled by the caller).
static func carillon(feet: Vector3, radius: float, ring: int) -> void:
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	var chest := feet + Vector3.UP * 1.1
	RealFx.core(chest, EL, 0.3, 0.14, RealCurves.PULSE, 1.8, 0.5)
	RealFx.flash(chest, EL, 0.5, 2, 0.5)
	RealFx.light(chest, EL, 4.0, radius * 1.4, 0.3, RealCurves.PULSE, {"pri": 3})
	RealFx.shock(Vector3(feet.x, fy + 0.08, feet.z), Vector3.UP, EL, radius, 0.4, 0.05)
	RealFx.dust(Vector3(feet.x, fy, feet.z), Vector3.UP, EL, radius * 0.9, 0.6, {"life": 1.2, "ground": fy})
	RealFx.embers(feet + Vector3.UP * 0.1, EL, {"count": 0.5, "ring": radius * 0.95, "life": 1.6, "lift": 0.8, "speed": Vector2(0.2, 0.6), "cone": 0.6})   # the ring's edge, in matter
	RealFx.sparks(chest, Vector3.UP, EL, {"count": 0.5 - 0.1 * float(ring), "ring": radius * 0.2, "ring_out": radius * 1.5, "cone": 1.2, "speed": Vector2(0.5, 2.0), "life": 0.5,
		"ground": fy, "streak": 0.04, "gravity": Vector3(0.0, -6.0, 0.0)})
	if ring == 0:
		RealFx.haze(chest, EL, radius * 0.4, 0.9, 0.02)
	RealFx.kick(feet, 0.12, 8.0)
