class_name ShadeFx
extends RefCounted
## The Bound Shade (core/skills/bound_shade.gd) on the real-FX kit. UMBRAL: a wisp of the void that rides the wanderer's shoulder.
##   SUMMON  (anticipation) a starburst drawn in to the point and a core that swells; then the arrival: a flash, a starburst out,
##           a blot of void
##   LIFE    an ember stream riding the shade (the pooled slot; none when they are busy)
##   DART    a thin band of void thrown along the line, a hot point at the shade; where it strikes: a flash, a blot, a light;
##           Wisp-Jar: a wider starburst and a shock of air on the neighbours
##   DIVE    Last Breath: a hard flash and a blot of void, a negative light dip (the void eats the ground), a crown of void thrown
##           up, a ring run out to the blast radius, slivers, a crack that glows violet then goes dead
##   FADE    the summon in reverse

const EL := &"umbral"


static func _star(at: Vector3, from: float, to: float, life: float) -> void:
	RealFx.card(at, EL, &"star", from, life, {"to": to, "erode": Vector2(0.02, 0.5), "tin": 0.0 if to > from else 0.15, "tout": 0.7, "solid": 0.0})


static func _blot(at: Vector3, size: float, life := 0.34) -> void:
	RealFx.card(at, EL, &"splat", size * 0.5, life, {"to": size, "tin": 0.0, "tout": 0.7, "grow": 4.0, "distort": 0.07, "edge": 0.2, "soft": 0.06})


static func summon(at: Vector3) -> void:
	_star(at, 1.6, 0.3, 0.3)
	RealFx.core(at, EL, 0.16, 0.34, RealCurves.SWELL, 1.4, 0.2)
	RealFx.light(at, EL, 2.6, 4.0, 0.34, RealCurves.SWELL, {"pri": 2})
	RealFx.later(0.3, func() -> void:
		RealFx.flash(at, EL, 0.4, 3, 0.7)
		_star(at, 0.6, 1.5, 0.22)
		_blot(at, 1.0))


## The ember stream riding a shade; null when the pool's are in use.
static func life_stream(shade: Node3D) -> RealHost.Slot:
	var s := RealFx.stream(shade, EL, {"life": 0.7, "speed": Vector2(0.05, 0.5), "cone": 1.6, "size": Vector2(0.02, 0.04), "energy": 1.2, "flicker": 0.5, "lift": 0.3})
	if s != null:
		s.node.amount_ratio = 0.5
	return s


## A dart leaving the shade for `to`.
static func dart(from: Vector3, to: Vector3) -> void:
	RealFx.core(from, EL, 0.16, 0.12, RealCurves.PULSE, 1.8, 0.3)
	RealFx.strip(from, to, EL, &"streak", 0.22, 0.18, {"scroll": Vector2(0.0, -6.0), "body": 0.1, "fade": Vector3(0.05, 0.1, 0.4), "tin": 0.0, "tout": 0.7,
		"solid": 0.3})


## A dart striking.
static func strike(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.3, 2, 0.5)
	_blot(at, 0.8, 0.28)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.2, "cone": PI, "speed": Vector2(2.5, 6.5), "life": 0.5, "gravity": Vector3(0.0, -6.0, 0.0)})
	RealFx.light(at, EL, 2.0, 3.5, 0.14, RealCurves.PULSE, {"pri": 1})


## The Wisp-Jar: the dart bursts on its neighbours.
static func jar(at: Vector3, radius: float) -> void:
	RealFx.shock(at, Vector3.ZERO, EL, radius, 0.24, 0.03)
	_star(at, radius * 0.5, radius * 1.3, 0.22)


## Last Breath: the dive ends. `radius` is the detonation's. On the physics tick: the shade's dive is a tween's, and off the tick no floor is found
## under it (the ring, the crown, the slivers and the crack that show how far it reaches were never drawn).
static func dive(at: Vector3, radius: float) -> void:
	Phys.at_tick(func() -> void: _dive(at, radius))


static func _dive(at: Vector3, radius: float) -> void:
	var fy := RealFx.ground(at)
	var low := absf(at.y - fy) < 1.8
	var feet := Vector3(at.x, fy, at.z)
	RealFx.flash(at, EL, radius * 0.14, 3, 0.9)
	_blot(at, radius * 1.2, 0.45)
	RealFx.light(at, EL, 6.0, radius * 2.4, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.light(at, EL, 4.0, radius * 1.8, 0.8, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.shock(at, Vector3.UP if low else Vector3.ZERO, EL, radius * 1.05, 0.4, 0.05)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.35, "cone": PI, "speed": Vector2(4.0, 11.0), "life": 0.8, "ground": fy, "streak": 0.045})
	if low:
		RealFx.pillar(feet, EL, &"fire", 0.4, 1.0, 0.8, 0.5, {"normal": RealFx.slope(feet, radius), "size": radius * 0.3, "to": radius * 0.9, "body": 0.1, "energy": 0.6, "depth": 0.9, "tile": Vector2(5.0, 0.7), "scroll": Vector2(0.0, -1.6),
			"erode": Vector2(0.08, 0.5), "taper": 0.45, "fade": Vector3(0.04, 0.4, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.1, "edge": 0.16, "fresnel": 0.0})
		RealFx.ring(feet, Vector3.UP, EL, &"wisp", radius * 0.2, radius * 1.03, 0.5, {"body": 0.16, "width": 0.55, "tile": Vector2(5.0, 0.6), "tin": 0.0, "tout": 0.6,
			"distort": 0.1, "edge": 0.2})
		RealFx.debris(feet + Vector3.UP * 0.1, Vector3.UP, EL, {"count": 0.5, "ground": fy, "life": 1.1, "mesh": &"shard", "size": Vector2(0.1, 0.22)})
		RealFx.decal(feet, Vector3.UP, &"crack", radius * 0.7, 5.0, EL, 0.9)
		RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.5, 4.0, EL, 0.5)
	RealFx.kick(at, 0.3, 10.0)


## The time runs out: the summon in reverse.
static func fade(at: Vector3) -> void:
	_star(at, 1.0, 0.25, 0.3)
	_blot(at, 0.7, 0.4)
	RealFx.embers(at, EL, {"count": 0.25, "life": 2.0, "radius": 0.25, "speed": Vector2(0.1, 0.5), "cone": 1.2, "lift": 0.7})
