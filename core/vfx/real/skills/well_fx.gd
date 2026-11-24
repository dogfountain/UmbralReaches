class_name WellFx
extends RefCounted
## Umbral Well (core/skills/skill_well.gd, umbral_well.gd), rebuilt on the real-FX kit. UMBRAL: a gravity well. The void bends the
## light round it (haze and refraction over the heart), pulls matter in (dust, chips and motes drawn toward it), eats the ground's
## light, then collapses.
##   THREAD   the staff throws the charge down to the aim point (a core and a few sparks at the muzzle)
##   GATHER   (the 0.25 s opening) a core swelling at the aim point, a light-eating dip, sparks and a smoke ring sucked inward
##   OPEN     a flash, a refraction ring on the ground, a column of dark smoke rising on the well's radius
##   HOLD     a standing negative light (the floor inside is dark), a crack that stays the whole life, void motes orbiting up on the
##            radius every 0.6 s, haze over the heart (the bent light), dust and chips pulled in
##   COLLAPSE the Implosion recipe (NovaFx.implode), then a flash, a small inward-biased ring, dust thrown up, chips; the crack dies
##   MAELSTROM (an Ember Lance bursting over it) swaps the palette to ember: a fire column, a ring of embers on the radius
## The damage radius is exactly `radius`: the crack, the smoke column's foot and the motes stand on it.


const EL := &"umbral"
const FIRE := &"ember"


static func thread(muzzle: Vector3, at: Vector3) -> void:
	var d := (at - muzzle).normalized()
	RealFx.core(muzzle, EL, 0.28, 0.2, RealCurves.SWELL, 1.7, 0.6)
	RealFx.sparks(muzzle, d, EL, {"count": 0.5, "cone": 0.4, "speed": Vector2(6.0, 14.0), "life": 0.3, "streak": 0.05, "gravity": Vector3.ZERO})
	RealFx.light(muzzle, EL, 2.5, 5.0, 0.22, RealCurves.PULSE, {"pri": 3})


## The well appearing at `feet` (its ground point): anticipation now, the opening `open_t` seconds on.
static func open(feet: Vector3, radius: float, life: float, open_t: float) -> void:
	var fy := RealFx.ground(feet, feet.y)
	var heart := feet + Vector3.UP * 1.1
	# gather: the air and the light are drawn in
	RealFx.core(heart, EL, radius * 0.1, open_t, RealCurves.SWELL, 1.6, 0.3)
	RealFx.light(feet + Vector3.UP * 0.3, EL, 5.0, radius * 1.8, open_t + 0.1, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.sparks(heart, Vector3.UP, EL, {"count": 0.9, "ring": radius * 0.9, "cone": 1.3, "speed": Vector2(0.2, 1.0), "pull": 22.0, "life": open_t + 0.05,
		"gravity": Vector3.ZERO, "drag": 0.3, "streak": 0.07, "size": Vector2(0.02, 0.045), "energy": 1.5})
	RealFx.smoke(feet + Vector3.UP * 0.4, EL, {"count": 0.6, "size": Vector2(0.9, 1.6), "life": open_t + 0.3, "ring": radius * 0.9, "ring_out": -radius * 1.8,
		"flat_k": 0.7, "cone": 1.2, "speed": Vector2(0.1, 0.5), "lift": 0.2, "grow": 0.5, "hot": 0.3, "drag": 0.4, "ground": fy})
	# the opening, as the heart comes up
	RealFx.later(open_t * 0.85, func() -> void: _opened(feet, radius, life, fy))


static func _opened(feet: Vector3, radius: float, life: float, fy: float) -> void:
	var heart := feet + Vector3.UP * 1.1
	RealFx.flash(heart, EL, radius * 0.22, 3, 0.7)
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, EL, radius * 1.05, 0.5, 0.05)
	RealFx.smoke(feet + Vector3.UP * 0.3, EL, {"count": 0.7, "size": Vector2(0.8, 1.5), "life": 2.2, "ring": radius * 0.85, "radius": 0.3,
		"up": Vector3.UP, "cone": 0.25, "speed": Vector2(0.8, 2.2), "lift": 0.9, "grow": 1.8, "hot": 0.25, "ground": fy})   # a dark column rising on the radius
	RealFx.dust(feet, Vector3.UP, EL, radius * 0.9, 0.6, {"life": 1.4})
	RealFx.decal(feet, Vector3.UP, &"crack", radius * 1.02, life + 0.6, EL, 1.0)                    # stays the whole life
	RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.8, life + 0.6, EL, 0.4)
	RealFx.light(feet + Vector3.UP * 0.3, EL, 4.0, radius * 1.9, life, RealCurves.HOLD, {"pri": 2, "negative": true, "flicker": 0.1})   # the floor inside is dark
	RealFx.kick(feet, 0.2, 12.0)


## Every 0.6 s while the well holds (`burning`: a maelstrom).
static func hold(feet: Vector3, radius: float, burning: bool) -> void:
	var el := FIRE if burning else EL
	var heart := feet + Vector3.UP * 1.1
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.5, "ring": radius * 0.9, "radius": 0.0, "life": 1.6, "lift": 1.4, "speed": Vector2(0.2, 0.7),
		"cone": 0.5, "swirl": 2.0 if not burning else 0.0, "energy": 1.3})
	RealFx.haze(heart, EL, radius * 0.32, 0.8, 0.03)                                                # the bent light over the heart
	RealFx.sparks(feet + Vector3.UP * 0.3, Vector3.UP, el, {"count": 0.3, "ring": radius * 0.95, "cone": 1.2, "speed": Vector2(0.2, 0.7), "pull": 12.0,
		"life": 0.7, "gravity": Vector3.ZERO, "drag": 0.5, "streak": 0.06, "size": Vector2(0.015, 0.03)})
	RealFx.smoke(feet + Vector3.UP * 0.2, EL, {"count": 0.25, "size": Vector2(0.5, 1.0), "life": 0.9, "ring": radius * 0.9, "ring_out": -radius * 1.5, "flat_k": 0.7,
		"cone": 1.2, "speed": Vector2(0.1, 0.4), "grow": 0.5, "hot": 0.0, "drag": 0.4, "ground": RealFx.ground(feet, feet.y)})   # dust drawn in


## An Ember Lance over the well: MAELSTROM.
static func ignite(feet: Vector3, radius: float, remain: float) -> void:
	var fy := RealFx.ground(feet, feet.y)
	var heart := feet + Vector3.UP * 1.1
	RealFx.flash(heart, FIRE, radius * 0.35, 3, 1.0)
	RealFx.light(heart, FIRE, 9.0, radius * 3.0, 0.45, RealCurves.PULSE, {"pri": 3})
	RealFx.light(heart, FIRE, 3.0, radius * 2.2, remain, RealCurves.EMBER, {"pri": 2, "flicker": 0.45})
	RealFx.shock(feet + Vector3.UP * 0.1, Vector3.UP, FIRE, radius * 1.1, 0.45, 0.06)
	RealFx.smoke(feet + Vector3.UP * 0.3, FIRE, {"count": 0.9, "size": Vector2(0.9, 1.7), "life": 2.0, "ring": radius * 0.4, "up": Vector3.UP, "cone": 0.3,
		"speed": Vector2(2.0, 5.0), "lift": 1.4, "grow": 2.0, "hot": 0.9, "ground": fy})                # a fire column up the heart
	RealFx.embers(feet + Vector3.UP * 0.2, FIRE, {"count": 1.0, "ring": radius * 0.95, "life": 2.0, "lift": 2.0, "speed": Vector2(0.3, 1.0), "cone": 0.5})   # the radius, in embers
	RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.95, remain + 0.5, FIRE, 1.0)
	RealFx.haze(heart, FIRE, radius * 0.5, remain, 0.025)
	RealFx.kick(feet, 0.25, 12.0)


## The collapse: the implosion, then the release. `burning` a maelstrom collapses in fire.
static func collapse(feet: Vector3, radius: float, burning: bool) -> void:
	var el := FIRE if burning else EL
	var heart := feet + Vector3.UP * 1.1
	var fy := RealFx.ground(feet, feet.y)
	NovaFx.implode(feet, radius * 0.9)                                                              # everything dragged in...
	RealFx.later(0.18, func() -> void:                                                              # ...then let go
		RealFx.flash(heart, el, radius * 0.38, 3, 0.9)
		RealFx.core(heart, el, radius * 0.18, 0.3, RealCurves.PULSE, 1.8, 0.4)
		RealFx.light(heart, el, 9.0, radius * 2.6, 0.4, RealCurves.PULSE, {"pri": 3})
		RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, el, radius * 1.1, 0.5, 0.07)
		RealFx.shock(heart, Vector3.ZERO, el, radius * 0.4, 0.3, 0.05)                             # the small inward-biased ring
		RealFx.smoke(heart, el, {"count": 0.8, "size": Vector2(0.9, 1.6), "life": 2.2, "cone": PI, "speed": Vector2(1.5, 4.5), "radius": 0.3, "lift": 0.5,
			"grow": 2.2, "hot": 0.6 if burning else 0.4, "ground": fy})
		RealFx.sparks(heart, Vector3.UP, el, {"count": 1.0, "cone": PI, "speed": Vector2(3.0, 9.0), "life": 0.7, "ground": fy, "streak": 0.045,
			"gravity": Vector3(0.0, -10.0, 0.0)})
		RealFx.dust(feet, Vector3.UP, el, radius * 0.9, 1.0, {"life": 1.6})
		RealFx.debris(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 0.8, "cone": 1.2, "speed": Vector2(3.0, 8.0), "ground": fy}))
