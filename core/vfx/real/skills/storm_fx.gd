class_name StormFx
extends RefCounted
## Rift Storm (core/skills/skill_storm.gd) on the real-FX kit. STORM: cold blue-white. Its shape is LIGHTNING: painted strokes
## (CastFx.lightning draws them with RealFx.bolt: a white core in a blue glow, re-striking as it burns out), and what a stroke
## does to what it hits: a starburst, arcs crawling out over the ground, a branching burn left in the stone.
##   GATHER  (the cast, at the staff) a cold core swelling, a small starburst, a flickering light
##   STRIKE  (each link, t0) a 2-frame flash and a starburst, a ring of arcs run out over the floor, a few sparks, fused slivers,
##           the burn (a lightning figure that glows and cools), a light that flickers
##   TAIL    the stricken spot arcs again 0.3 / 0.6 / 0.9 s after (short strokes to the ground round it)
##   HEAD    (Thunderhead) a big starburst, a dome of arcs out to its radius, the ring on the ground, a larger burn

const EL := &"storm"


## The staff gathering the charge an instant before the stroke leaves it.
static func gather(muzzle: Vector3, _feet: Vector3) -> void:
	RealFx.core(muzzle, EL, 0.3, 0.22, RealCurves.SWELL, 1.9, 0.7)
	RealFx.card(muzzle, EL, &"star", 0.5, 0.24, {"to": 1.2, "erode": Vector2(0.02, 0.5), "tin": 0.2, "tout": 0.6, "flash": 1.0})
	RealFx.light(muzzle, EL, 3.5, 6.0, 0.25, RealCurves.PULSE, {"pri": 3, "flicker": 0.5})


## One stroke landing at `at` (a foe's chest, or the ground). `from` the stroke's origin, `k` 0..1 (a weaker link is smaller).
static func strike(_from: Vector3, at: Vector3, k: float) -> void:
	var fy := RealFx.ground(at)
	var on_floor := fy > -9000.0 and at.y - fy < 2.4
	var floor_y := fy if on_floor else -10000.0
	var feet := Vector3(at.x, fy if on_floor else at.y, at.z)
	var kk := clampf(k, 0.4, 1.0)
	RealFx.flash(at, EL, 0.3 * kk, 2, 1.0)
	RealFx.card(at, EL, &"star", 1.0 * kk, 0.2, {"to": 2.2 * kk, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "flash": 1.0})
	RealFx.light(at, EL, 8.0 * kk, 7.0, 0.22, RealCurves.PULSE, {"pri": 2, "flicker": 0.6})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.3 * kk, "cone": PI, "speed": Vector2(2.5, 8.0), "life": 0.55, "ground": floor_y,
		"streak": 0.05, "gravity": Vector3(0.0, -10.0, 0.0), "size": Vector2(0.015, 0.035)})
	if on_floor:
		RealFx.ring(feet, Vector3.UP, EL, &"arc", 0.3, 1.9 * kk, 0.32, {"width": 0.7, "tile": Vector2(3.0, 0.7), "scroll": Vector2(0.0, -2.0), "erode": Vector2(0.1, 0.5),
			"tin": 0.0, "tout": 0.6, "distort": 0.06, "depth": 0.5})
		RealFx.debris(feet + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.3 * kk, "cone": 1.0, "speed": Vector2(2.0, 5.0), "ground": floor_y, "mesh": &"shard",
			"size": Vector2(0.06, 0.14)})
		RealFx.decal(feet, Vector3.UP, &"lichtenberg", 1.2 * kk, 7.0, EL, 1.0, {"cool": 6.0})
	RealFx.kick(at, 0.12 * kk, 10.0)
	# the tail: the stricken spot arcs again
	for i in 3:
		RealFx.later(0.3 * float(i + 1), func() -> void: _crackle(feet if on_floor else at, 0.9 - 0.2 * float(i)))


static func _crackle(at: Vector3, k: float) -> void:
	var out := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * randf_range(0.5, 1.1)
	RealFx.bolt(at + Vector3.UP * randf_range(0.5, 1.1), at + out, EL, {"width": 0.3 * k, "life": 0.14, "strobe": 0.04, "glow": 0.2})
	RealFx.light(at, EL, 1.6 * k, 4.0, 0.12, RealCurves.PULSE, {"pri": 0, "flicker": 0.8})


## Rank III: the last foe bursts. `radius` the damage radius (BURST_R).
static func thunderhead(at: Vector3, radius: float) -> void:
	var fy := RealFx.ground(at)
	var on_floor := fy > -9000.0 and at.y - fy < 2.4
	var floor_y := fy if on_floor else -10000.0
	var feet := Vector3(at.x, fy if on_floor else at.y - 0.9, at.z)
	RealFx.flash(at, EL, radius * 0.22, 3, 1.0)             # (at 0.4 it was a white ball over the strokes)
	RealFx.card(at, EL, &"star", radius * 0.5, 0.28, {"to": radius * 1.6, "erode": Vector2(0.04, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.4})    # (whole and flashed it was a white ball over the strokes; at 0.7, 9 Dec, still a solid white disc a metre wide at 0.15 s where the five strokes meet)
	RealFx.light(at, EL, 11.0, radius * 3.0, 0.4, RealCurves.PULSE, {"pri": 3, "flicker": 0.5})
	RealFx.light(at, EL, 2.2, radius * 2.0, 1.6, RealCurves.TAIL, {"pri": 1, "flicker": 0.6})
	RealFx.dome(feet, EL, &"arc", radius * 0.25, radius, 0.42, {"normal": RealFx.slope(feet, radius) if on_floor else Vector3.UP, "tile": Vector2(4.0, 1.0), "scroll": Vector2(0.0, -1.6), "erode": Vector2(0.1, 0.5), "tin": 0.0,
		"tout": 0.6, "fresnel": 0.0, "depth": 0.5, "distort": 0.06})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.4, "cone": PI, "speed": Vector2(3.0, 10.0), "life": 0.7, "ground": floor_y, "streak": 0.05,
		"gravity": Vector3(0.0, -10.0, 0.0)})
	if on_floor:
		RealFx.ring(feet, Vector3.UP, EL, &"arc", radius * 0.25, radius * 1.02, 0.45, {"width": 0.7, "tile": Vector2(6.0, 0.7), "scroll": Vector2(0.0, -2.0),
			"erode": Vector2(0.1, 0.5), "tin": 0.0, "tout": 0.6, "distort": 0.06, "depth": 0.5})
		RealFx.decal(feet, Vector3.UP, &"lichtenberg", radius * 0.9, 9.0, EL, 1.0, {"cool": 5.0})
	RealFx.kick(at, 0.35, 14.0)
