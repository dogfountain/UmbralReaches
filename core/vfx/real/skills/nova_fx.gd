class_name NovaFx
extends RefCounted
## Umbral Nova (core/skills/skill_nova.gd) on the real-FX kit. UMBRAL: a violet-black void that unmakes light. Its shape is a
## WAVE: a low wall of torn void-flame that leaves the wanderer and runs out over the ground to exactly `radius`, a ring of
## flowing shadow under it, slivers of crystal thrown up as it passes and the stone left cracked (docs/skills_aaa/basis.md:
## shape first, a mark on the ground, a light; few particles).
##   t0      a starburst at the chest, a hard light, the wall and the ground ring leave
##   0..0.6  the wave runs out (a second, thinner front behind it), a light-EATING dip under the wanderer, slivers on arcs
##   tail    the backdraft (a ring drawn back in), void motes on the edge, cracks that glow violet then go dead
## The damage ring is exactly `radius`: the wave stops on it and the cracks end on it.


## One front of the wave: a low wall leaning outward, flames running up it, eaten from its top.
static func _wall(feet: Vector3, from: float, to: float, life: float, tall: float, o := {}) -> int:
	var q := {"size": Vector3(from, tall, from), "to": Vector3(to, tall, to), "body": 0.24, "tile": Vector2(6.0, 0.7), "scroll": Vector2(0.03, -1.5),
		"erode": Vector2(0.08, 0.5), "taper": 0.4, "fade": Vector3(0.12, 0.45, 0.0), "tin": 0.0, "tout": 0.5, "distort": 0.05, "edge": 0.2, "fresnel": 0.0, "grow": 2.2,
		"depth": 0.9, "soft": 0.4, "energy": 0.8}   # (soft: where it crosses a step it thins into it, not a hard cut; depth: tinted, not white)
	q.merge(o, true)
	q["normal"] = RealFx.slope(feet, maxf(from, to))              # (it stands on the hill, not on a level plane through it)
	return RealFx.pillar(feet, &"umbral", &"fire", 0.9, 1.0, 1.0, life, q)


static func burst(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	var chest := feet + Vector3.UP * 0.9
	var r := radius
	var floor_y := feet.y + 0.03
	# (10 Dec: a 1.3 m flash and a 3 m star with its flash on, at the chest, drowned the wanderer to a black shape in white-lilac)
	RealFx.flash(chest, el, 0.35, 3, 0.5)
	RealFx.card(chest, el, &"star", r * 0.25, 0.26, {"to": r * 0.7, "erode": Vector2(0.06, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.5,
		"depth": 1.0, "near": 2.0})
	RealFx.light(chest, el, 6.0, r * 2.5, 0.5, RealCurves.PULSE, {"pri": 3})
	RealFx.light(feet + Vector3.UP * 0.3, el, 5.5, r * 1.9, 0.9, RealCurves.SWELL, {"pri": 2, "negative": true})     # the void eats the ground's light
	RealFx.light(chest, el, 1.8, r * 1.7, 2.2, RealCurves.TAIL, {"pri": 1, "flicker": 0.15})
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, el, r * 1.15, 0.5, 0.06)
	# the wave: the wall, the shadow flowing under it, and a thinner front behind
	_wall(feet, maxf(r * 0.16, 0.8), r, 0.6, 1.5)                 # (it leaves outside the body: from 0 it rose through the robe)
	RealFx.ring(feet, Vector3.UP, el, &"wisp", maxf(r * 0.16, 0.8), r * 1.04, 0.66, {"body": 0.2, "width": 0.6, "tile": Vector2(6.0, 0.6), "scroll": Vector2(0.0, -1.2),
		"erode": Vector2(0.08, 0.55), "tin": 0.0, "tout": 0.55, "distort": 0.05, "edge": 0.2, "grow": 2.2, "depth": 0.9, "energy": 0.7})
	RealFx.later(0.13, func() -> void:
		_wall(feet, maxf(r * 0.14, 0.8), r * 0.9, 0.55, 0.8, {"body": 0.12, "tile": Vector2(7.0, 0.6)}))
	# what it throws up: slivers on arcs and a few streaks (no smoke: at night its puffs were dark lumps round the ring)
	RealFx.debris(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 1.0, "cone": 1.25, "speed": Vector2(3.0, 9.0), "ground": floor_y, "mesh": &"shard",
		"size": Vector2(0.12, 0.3), "life": 1.4})
	RealFx.sparks(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 0.35, "ring": r * 0.1, "ring_out": r * 2.0, "cone": 1.3, "speed": Vector2(0.5, 2.5),
		"life": 0.85, "ground": floor_y, "streak": 0.045, "gravity": Vector3(0.0, -10.0, 0.0), "drag": 0.5})
	# the tail
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.4, "ring": r * 0.95, "life": 2.6, "lift": 1.0, "speed": Vector2(0.2, 0.8), "cone": 0.7})
	RealFx.decal(feet, Vector3.UP, &"crack", minf(r * 0.4, 2.4), 11.0, el, 0.8)
	RealFx.decal(feet, Vector3.UP, &"scorch", r * 1.0, 8.0, el, 0.12)
	# the backdraft: what was thrown out comes back in
	RealFx.later(0.3, func() -> void:
		RealFx.ring(feet, Vector3.UP, el, &"wisp", r * 0.95, r * 0.2, 0.42, {"body": 0.08, "width": 0.5, "tile": Vector2(8.0, 0.6), "scroll": Vector2(0.0, 1.6),
			"erode": Vector2(0.2, 0.55), "tin": 0.25, "tout": 0.5, "distort": 0.14, "edge": 0.2, "energy": 0.7}))


## The Bone Reliquary's Implosion: everything inside `radius` dragged in, the blast follows 0.35 s later (SkillNova._implode).
static func implode(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	var chest := feet + Vector3.UP * 0.9
	RealFx.light(feet + Vector3.UP * 0.3, el, 6.0, radius * 1.5, 0.45, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.light(chest, el, 2.4, radius * 1.4, 0.35, RealCurves.SWELL, {"pri": 2})
	_wall(feet, radius, radius * 0.12, 0.38, 1.1, {"scroll": Vector2(0.3, -1.0), "tin": 0.25, "tout": 0.3})
	RealFx.ring(feet, Vector3.UP, el, &"wisp", radius * 1.02, radius * 0.15, 0.38, {"body": 0.16, "width": 0.6, "tile": Vector2(8.0, 0.6),
		"scroll": Vector2(0.0, 2.0), "tin": 0.25, "tout": 0.3, "distort": 0.14, "edge": 0.2})
	RealFx.sparks(feet + Vector3.UP * 0.4, Vector3.UP, el, {"count": 0.4, "ring": radius * 0.9, "cone": 1.2, "speed": Vector2(0.2, 1.0), "pull": 26.0,
		"life": 0.38, "gravity": Vector3.ZERO, "drag": 0.3, "streak": 0.07, "size": Vector2(0.02, 0.045), "energy": 1.5})
	RealFx.core(chest, el, radius * 0.1, 0.35, RealCurves.SWELL, 1.4, 0.3)


## A marked foe going up in the detonation.
static func mark_pop(at: Vector3) -> void:
	RealFx.flash(at, &"umbral", 0.4, 2, 0.5)
	RealFx.card(at, &"umbral", &"splat", 0.6, 0.34, {"to": 1.3, "tin": 0.0, "tout": 0.7, "grow": 4.0, "distort": 0.07, "edge": 0.2})
	RealFx.sparks(at, Vector3.UP, &"umbral", {"count": 0.25, "cone": PI, "speed": Vector2(2.5, 6.5), "life": 0.55, "gravity": Vector3(0.0, -6.0, 0.0)})
