class_name WakeFx
extends RefCounted
## The Nova's Wake (core/skills/nova_wake.gd), rebuilt on the real-FX kit. UMBRAL: the field the Nova leaves behind. The ground stays
## (the Nova already cracked it: no second decal) void motes drift up off it, a dark standing light eats
## the floor's light, and each second's Mark tick breathes a ripple across it. Standing on the exact radius.


static func open(feet: Vector3, radius: float, life: float) -> void:
	var el := &"umbral"
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	RealFx.light(feet + Vector3.UP * 0.3, el, 3.0, radius * 1.8, life, RealCurves.HOLD, {"pri": 1, "negative": true, "flicker": 0.1})
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.6, "ring": radius * 0.9, "life": 2.0, "lift": 1.0, "speed": Vector2(0.2, 0.6), "cone": 0.6})
	RealFx.smoke(feet + Vector3.UP * 0.3, el, {"count": 0.4, "size": Vector2(0.7, 1.3), "life": 1.6, "ring": radius * 0.2, "ring_out": radius * 0.8, "flat_k": 0.7,
		"cone": 1.3, "speed": Vector2(0.2, 0.8), "grow": 1.8, "hot": 0.2, "ground": fy})


## Each second the field Marks: a ripple of the air and a handful of motes rising off the radius.
static func tick(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, el, radius * 0.95, 0.6, 0.025)
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.35, "ring": radius * 0.85, "life": 1.8, "lift": 1.0, "speed": Vector2(0.2, 0.5), "cone": 0.6})
