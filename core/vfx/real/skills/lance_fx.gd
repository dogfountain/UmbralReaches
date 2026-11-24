class_name LanceFx
extends RefCounted
## Ember Lance (core/skills/skill_lance.gd), rebuilt on the real-FX kit. EMBER: gold-orange heat, white-hot at the core, sparks,
## soot. Reference build with bolt_fx.gd and nova_fx.gd; docs/skills_aaa/kit.md has the layer-by-layer reasoning.
##   CHARGE   (anticipation) a core that swells and burns white, a heat haze growing round the staff head, sparks drawn in from the
##            air, the player's charge light flickering; a ring snap at full, a hard pulse at the overcharge peak
##   RELEASE  a 3-frame flash with a streak, a cone of white-gold streaks, a puff of lit smoke, a pulse of light
##   FLIGHT   an ember stream shed behind the spear (the heat shell and the ribbon streak stay the bolt's own)
##   IMPACT   t0: a white flash, light 12, two refraction fronts; 0..0.5 s: the fireball (smoke that starts hot and burns out),
##            the spark fountain bouncing off the floor, the dust skirt, chips on arcs; tail: soot rising for 3.5 s, embers on a
##            ring at the blast radius (the danger area told by matter), heat shimmer, a scorch and cracks that glow then cool


## Every rendered frame while charging, at the staff head as drawn. c 0..1, over 0..1 (the overcharge).
static func charge(at: Vector3, c: float, over: float, delta: float) -> void:
	RealFx.charge(at, &"ember", c, over, delta)


static func charge_end() -> void:
	RealFx.charge_end()


## Full charge reached: the ring snap that says it will pierce. `peak` the overcharge peak (the throw fires itself).
static func snap(at: Vector3, peak: bool) -> void:
	RealFx.flash(at, &"ember", 0.9 if peak else 0.6, 3, 0.9)
	RealFx.shock(at, Vector3.ZERO, &"ember", 0.9 if peak else 0.6, 0.22, 0.035)
	RealFx.sparks(at, Vector3.UP, &"ember", {"count": 0.5, "cone": PI, "speed": Vector2(2.0, 5.0), "life": 0.35, "gravity": Vector3.ZERO, "streak": 0.05})


## The throw leaving the staff.
static func muzzle(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	RealFx.flash(at + d * 0.1, &"ember", 1.0, 3, 1.0)
	RealFx.core(at + d * 0.25, &"ember", 0.55, 0.2, RealCurves.PULSE, 2.0, 0.5)
	RealFx.sparks(at, d, &"ember", {"count": 1.0, "cone": 0.35, "speed": Vector2(8.0, 18.0), "life": 0.5, "gravity": Vector3(0.0, -6.0, 0.0), "streak": 0.05})
	RealFx.smoke(at + d * 0.2, &"ember", {"count": 0.3, "size": Vector2(0.25, 0.5), "life": 1.1, "up": d, "speed": Vector2(1.0, 3.0), "cone": 0.5,
		"radius": 0.06, "grow": 2.2, "hot": 0.6, "lift": 0.4})
	RealFx.haze(at + d * 0.5, &"ember", 0.8, 0.5, 0.025)
	RealFx.light(at, &"ember", 5.0, 6.0, 0.22, RealCurves.PULSE, {"pri": 3})


## A stream of embers riding the spear in flight.
static func trail(bolt: Node3D, pierce: bool) -> RealHost.Slot:
	return RealFx.stream(bolt, &"ember", {"life": 0.6, "speed": Vector2(0.3, 1.8), "cone": 1.5, "size": Vector2(0.035, 0.07),
		"energy": 2.2 if pierce else 1.8, "lift": 1.2, "flicker": 0.6})


## The solar blast. `n` the surface normal, `radius` the blast radius (the damage radius: the ring of embers stands on it).
static func impact(at: Vector3, n: Vector3, radius: float, pierce: bool) -> void:
	var el := &"ember"
	var floor_hit := n.y > 0.6
	var floor_y := at.y - 0.03 if floor_hit else -10000.0
	var r := radius
	# t0: the flash and the light, on the first frame
	RealFx.flash(at + n * 0.3, el, r * (1.1 if pierce else 0.9), 3, 1.0)
	RealFx.core(at + n * 0.5, el, r * 0.75, 0.24, RealCurves.PULSE, 1.7, 0.3)
	RealFx.light(at + n * 0.8, el, 13.0, r * 3.8, 0.5, RealCurves.PULSE, {"pri": 3, "hue": Color(1.0, 0.78, 0.5) if pierce else Color("#FF8A55")})
	RealFx.light(at + n * 0.8, el, 3.4, r * 2.6, 2.6, RealCurves.EMBER, {"pri": 2, "flicker": 0.45})
	RealFx.shock(at + n * 0.05, n if floor_hit else Vector3.ZERO, el, r * 1.2, 0.4, 0.075)
	RealFx.shock(at + n * 0.6, Vector3.ZERO, el, r * 0.9, 0.3, 0.045)
	# the fireball: smoke that starts hot and burns out, then the soot that stays
	RealFx.smoke(at + n * 0.5, el, {"count": 1.0, "size": Vector2(r * 0.3, r * 0.55), "life": 1.5, "up": n, "cone": 1.15, "speed": Vector2(r * 0.4, r * 1.5),
		"radius": r * 0.12, "lift": 2.4, "grow": 1.9, "hot": 1.0, "decay": 1.5, "ground": floor_y, "erode": 0.8})
	RealFx.later(0.1, func() -> void:
		RealFx.smoke(at + n * 0.6, el, {"count": 0.8, "size": Vector2(r * 0.3, r * 0.6), "life": 3.6, "up": n, "cone": 0.9, "speed": Vector2(0.6, r * 0.7),
			"radius": r * 0.2, "lift": 1.1, "grow": 2.4, "hot": 0.18, "decay": 1.0, "erode": 1.0}))
	# sparks, embers, the ring of embers on the blast radius
	RealFx.sparks(at + n * 0.2, n, el, {"count": 1.0, "cone": 0.95, "speed": Vector2(6.0, r * 3.4), "life": 1.2, "ground": floor_y, "streak": 0.05,
		"size": Vector2(0.035, 0.075), "gravity": Vector3(0.0, -12.0, 0.0)})
	RealFx.embers(at + n * 0.3, el, {"count": 1.0, "life": 3.0, "radius": r * 0.6, "lift": 2.0, "up": n, "cone": 1.3})
	RealFx.embers(at + n * 0.1, el, {"count": 0.7, "life": 2.4, "ring": r * 0.98, "cone": 0.5, "speed": Vector2(0.1, 0.5), "lift": 1.4, "energy": 1.9})
	if floor_hit:
		RealFx.dust(at, n, el, r, 1.0, {"life": 1.7})
		RealFx.debris(at + n * 0.15, n, el, {"count": 1.0, "speed": Vector2(4.0, 9.0), "life": 1.5, "ground": floor_y})
		RealFx.decal(at, n, &"scorch", r * 1.05, 10.0, el, 1.0)
		RealFx.decal(at, n, &"crack", r * 0.95, 13.0, el, 1.0)
	else:
		RealFx.decal(at, n, &"scorch", r * 0.8, 8.0, el, 0.9)
	# the tail: heat shimmer over the scorch
	RealFx.haze(at + n * 0.9, el, r * 0.9, 2.6, 0.035)
