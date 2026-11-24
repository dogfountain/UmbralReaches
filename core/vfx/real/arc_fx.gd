class_name ArcFx
extends RefCounted
## What the kit lacked for lightning (new file, kit files untouched): the AFTERIMAGE of a stroke. The jagged arc itself stays
## CastFx.lightning (a fork, a flicker); this leaves the stroke's heat in the air for a few frames after it is gone: a couple of
## small over-bright cores strung on the path, a streak of sparks thrown off its middle. Pooled kit plays only, no node made.


## `a` to `b`: the glow that stays where the stroke ran. `k` 0..1 scales it (a weaker link is dimmer).
static func afterimage(a: Vector3, b: Vector3, element: Variant, k := 1.0) -> void:
	var d := b - a
	var dist := d.length()
	if dist < 0.5:
		return
	var n := d / dist
	# the points on the path, pushed off it a little (the stroke was not straight)
	var side := n.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var s := 0.35 * clampf(dist / 8.0, 0.4, 1.0)
	RealFx.core(a + d * 0.33 + side * s, element, 0.22 * k, 0.2, RealCurves.TAIL, 1.5 * k, 0.9)
	RealFx.core(a + d * 0.68 - side * s * 0.8, element, 0.18 * k, 0.16, RealCurves.TAIL, 1.3 * k, 0.9)
	RealFx.sparks(a + d * 0.5, side, element, {"count": 0.25 * k, "cone": 1.4, "speed": Vector2(1.5, 4.5), "life": 0.3, "streak": 0.05,
		"gravity": Vector3(0.0, -8.0, 0.0), "size": Vector2(0.015, 0.03)})
