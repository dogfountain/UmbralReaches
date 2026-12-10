class_name WakeFx
extends RefCounted
## The Nova's Wake (core/skills/nova_wake.gd) on the real-FX kit. UMBRAL: the field the Nova leaves behind. A thin sheet of shadow
## creeping over the ground out to exactly its radius for as long as it lasts (the Nova already cracked the stone: no second
## decal), a dark standing light that eats the floor's light, and each second's Mark tick a ripple run out across it.


static func open(feet: Vector3, radius: float, life: float) -> void:
	var el := &"umbral"
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	var hold := maxf(life, 1.0)
	RealFx.light(feet + Vector3.UP * 0.3, el, 3.0, radius * 1.8, life, RealCurves.HOLD, {"pri": 1, "negative": true, "flicker": 0.1})
	RealFx.ring(Vector3(feet.x, fy, feet.z), Vector3.UP, el, &"wisp", radius, radius, hold, {"width": 0.9, "body": 0.1, "tile": Vector2(6.0, 1.0), "spin": 0.15,
		"scroll": Vector2(0.01, -0.12), "erode": Vector2(0.16, 0.16), "fade": Vector3(0.3, 0.12, 0.0), "tin": 0.6 / hold, "tout": 0.8 / hold, "distort": 0.1,
		"edge": 0.3, "depth": 0.6, "energy": 0.55})
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.3, "ring": radius * 0.9, "life": 2.0, "lift": 1.0, "speed": Vector2(0.2, 0.6), "cone": 0.6})


## Each second the field Marks: a ripple run out to its edge and a handful of motes rising off the radius.
static func tick(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	RealFx.ring(feet, Vector3.UP, el, &"wisp", radius * 0.2, radius, 0.7, {"body": 0.08, "width": 0.3, "tile": Vector2(6.0, 0.5), "tin": 0.15, "tout": 0.5,
		"energy": 0.6, "grow": 1.8, "edge": 0.25})
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.2, "ring": radius * 0.85, "life": 1.8, "lift": 1.0, "speed": Vector2(0.2, 0.5), "cone": 0.6})
