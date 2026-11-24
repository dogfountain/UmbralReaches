class_name NovaFx
extends RefCounted
## Umbral Nova (core/skills/skill_nova.gd), rebuilt on the real-FX kit. UMBRAL: a violet-black void that unmakes light: a bright
## white-violet flash, then the dark. Reference build with bolt_fx.gd and lance_fx.gd; docs/skills_aaa/kit.md has the reasoning.
##   t0      the flash (3 frames, a streak), a hard light, two refraction fronts, the void body (lit dark smoke that starts with a
##           violet glow inside and burns out) rolling out along the ground
##   0..0.6  the ring of streaks and chips, dust kicked out, a light-EATING dip (a negative light under the wanderer: the ground goes
##           dark), the backdraft (motes pulled back in toward the wanderer)
##   tail    void motes rising on the ring for 3 s, a slow ripple of the air, cracks in the stone that glow violet then go dead
## The damage ring is exactly `radius`: the cracks, the dust and the ring of motes stand on it (the area is told by the matter).


static func burst(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	var chest := feet + Vector3.UP * 0.9
	var r := radius
	var floor_y := feet.y + 0.03
	RealFx.flash(chest, el, r * 0.34, 3, 0.9)
	RealFx.core(chest, el, r * 0.24, 0.3, RealCurves.PULSE, 1.8, 0.4)
	RealFx.light(chest, el, 10.0, r * 2.5, 0.5, RealCurves.PULSE, {"pri": 3})
	RealFx.light(feet + Vector3.UP * 0.3, el, 5.5, r * 1.9, 0.9, RealCurves.SWELL, {"pri": 2, "negative": true})     # the void eats the ground's light
	RealFx.light(chest, el, 1.8, r * 1.7, 2.2, RealCurves.TAIL, {"pri": 1, "flicker": 0.15})
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, el, r * 1.15, 0.5, 0.06)
	RealFx.shock(chest, Vector3.ZERO, el, r * 0.85, 0.38, 0.05)
	# the void body: dark lit smoke rolling out along the ground, and a column rising
	RealFx.smoke(feet + Vector3.UP * 0.4, el, {"count": 1.0, "size": Vector2(1.0, 1.9), "life": 2.3, "ring": r * 0.12, "ring_out": r * 1.15, "flat_k": 0.7,
		"cone": 1.3, "speed": Vector2(0.3, 1.2), "lift": 0.6, "grow": 2.3, "hot": 0.4, "decay": 1.4, "ground": floor_y - 0.3})
	RealFx.smoke(chest, el, {"count": 0.55, "size": Vector2(0.9, 1.6), "life": 2.8, "up": Vector3.UP, "cone": 0.6, "speed": Vector2(1.0, 3.2),
		"radius": 0.4, "lift": 0.9, "grow": 2.4, "hot": 0.25})
	# the ring of streaks and chips
	RealFx.sparks(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 1.0, "ring": r * 0.1, "ring_out": r * 2.0, "cone": 1.3, "speed": Vector2(0.5, 2.5),
		"life": 0.85, "ground": floor_y, "streak": 0.045, "gravity": Vector3(0.0, -10.0, 0.0), "drag": 0.5})
	RealFx.dust(feet, Vector3.UP, el, r * 0.95, 1.0, {"life": 1.7})
	RealFx.debris(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 1.0, "cone": 1.2, "speed": Vector2(3.0, 9.0), "ground": floor_y})
	# the tail
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.8, "ring": r * 0.7, "life": 3.2, "lift": 1.2, "speed": Vector2(0.2, 0.8), "cone": 0.7})
	RealFx.haze(feet + Vector3.UP * 0.7, el, r * 0.6, 1.9, 0.022)
	RealFx.decal(feet, Vector3.UP, &"crack", r * 1.02, 11.0, el, 1.0)
	RealFx.decal(feet, Vector3.UP, &"scorch", r * 0.85, 8.0, el, 0.5)
	# the backdraft: the air that was thrown out comes back in
	RealFx.later(0.22, func() -> void:
		RealFx.sparks(feet + Vector3.UP * 0.5, Vector3.UP, el, {"count": 0.6, "radius": r * 0.7, "cone": PI, "speed": Vector2(0.1, 0.6), "pull": 15.0,
			"life": 0.6, "gravity": Vector3.ZERO, "drag": 0.8, "streak": 0.06, "size": Vector2(0.02, 0.04), "energy": 1.4}))


## The Bone Reliquary's Implosion: everything inside `radius` dragged in, the blast follows 0.35 s later (SkillNova._implode).
static func implode(feet: Vector3, radius: float) -> void:
	var el := &"umbral"
	var chest := feet + Vector3.UP * 0.9
	RealFx.light(feet + Vector3.UP * 0.3, el, 6.0, radius * 1.5, 0.45, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.light(chest, el, 2.4, radius * 1.4, 0.35, RealCurves.SWELL, {"pri": 2})
	RealFx.sparks(feet + Vector3.UP * 0.4, Vector3.UP, el, {"count": 1.0, "ring": radius * 0.9, "cone": 1.2, "speed": Vector2(0.2, 1.0), "pull": 26.0,
		"life": 0.38, "gravity": Vector3.ZERO, "drag": 0.3, "streak": 0.07, "size": Vector2(0.02, 0.045), "energy": 1.5})
	RealFx.smoke(feet + Vector3.UP * 0.4, el, {"count": 0.7, "size": Vector2(0.9, 1.6), "life": 0.7, "ring": radius * 0.85, "ring_out": -radius * 1.8,
		"flat_k": 0.7, "cone": 1.2, "speed": Vector2(0.1, 0.6), "lift": 0.2, "grow": 0.5, "hot": 0.3, "drag": 0.4})
	RealFx.core(chest, el, radius * 0.1, 0.35, RealCurves.SWELL, 1.4, 0.3)


## A marked foe going up in the detonation.
static func mark_pop(at: Vector3) -> void:
	RealFx.flash(at, &"umbral", 0.5, 2, 0.5)
	RealFx.sparks(at, Vector3.UP, &"umbral", {"count": 0.55, "cone": PI, "speed": Vector2(2.5, 6.5), "life": 0.55, "gravity": Vector3(0.0, -6.0, 0.0)})
