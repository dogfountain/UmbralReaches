class_name BoltFx
extends RefCounted
## Rift Bolt (core/skills/skill_bolt.gd), rebuilt on the real-FX kit. UMBRAL: a violet-black void bolt. Reference build, with
## lance_fx.gd and nova_fx.gd; docs/skills_aaa/kit.md says how each layer was chosen.
##
## A held trigger fires every 0.28 s, so a plain bolt is RESTRAINT: a tiny HDR flash, a few streaks that bounce, one lit wisp and a
## light, the target must read through it. The Rift Lash (every third bolt) is the payoff: a 1-3 frame white-violet flash, the
## shock, a lit void cloud, a skirt of dust, chips, a crack in the ground and a light that lingers.
##   MUZZLE   (anticipation is the cast pose; the staff head flashes as the bolt leaves)
##   FLIGHT   a stream of violet embers shed from the bolt (a pooled trail slot; the ribbon streak stays the bolt's own)
##   IMPACT   t0: flash core + sparks + light + shock; t0..0.6 s: wisps and dust; tail: wisps drifting, a mark on the stone
## `element` is &"umbral" or, for a staff core, an HDR Color (RealPalette.custom).


## The staff head as the bolt leaves it.
static func muzzle(at: Vector3, dir: Vector3, lash: bool, element: Variant = &"umbral") -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	if lash:
		RealFx.flash(at + d * 0.1, element, 0.7, 3, 0.8)
		RealFx.sparks(at, d, element, {"count": 0.8, "cone": 0.3, "speed": Vector2(5.0, 12.0), "life": 0.4, "gravity": Vector3(0.0, -4.0, 0.0), "streak": 0.05})
		RealFx.light(at, element, 4.0, 5.0, 0.16, RealCurves.PULSE, {"pri": 3})
	else:
		RealFx.flash(at + d * 0.08, element, 0.34, 2, 0.5)
		RealFx.sparks(at, d, element, {"count": 0.3, "cone": 0.25, "speed": Vector2(4.0, 9.0), "life": 0.3, "gravity": Vector3.ZERO, "streak": 0.04})
		RealFx.light(at, element, 2.2, 4.0, 0.1, RealCurves.PULSE, {"pri": 3})


## A stream of embers riding the bolt in flight. Null when the trail slots are busy.
static func trail(bolt: Node3D, lash: bool, element: Variant = &"umbral") -> RealHost.Slot:
	return RealFx.stream(bolt, element, {"life": 0.45 if lash else 0.32, "speed": Vector2(0.2, 1.1), "cone": 1.6,
		"size": Vector2(0.03, 0.06) if lash else Vector2(0.02, 0.04), "energy": 1.6 if lash else 1.2, "flicker": 0.4})


## A bolt landing. `n` the surface normal, `blast` the bolt's blast radius, `near` 0.2..1 (a burst at the lens is set smaller),
## `lash` the empowered third bolt, `shard` a split-off sliver (a tiny spray only).
static func impact(at: Vector3, n: Vector3, blast: float, near: float, lash: bool, shard := false, element: Variant = &"umbral") -> void:
	var floor_hit := n.y > 0.6
	var floor_y := at.y - 0.03 if floor_hit else -10000.0
	if shard:
		RealFx.flash(at, element, 0.22 * near, 2, 0.3)
		RealFx.sparks(at, n, element, {"count": 0.25, "cone": 1.0, "speed": Vector2(2.0, 6.0), "life": 0.4, "ground": floor_y})
		return
	if not lash:
		RealFx.flash(at + n * 0.05, element, 0.62 * near, 2, 0.5)
		RealFx.sparks(at, n, element, {"count": 0.5, "cone": 1.1, "speed": Vector2(3.0, 8.0), "life": 0.7, "ground": floor_y})
		RealFx.smoke(at + n * 0.15, element, {"count": 0.16, "size": Vector2(0.2, 0.42), "life": 1.1, "up": n, "speed": Vector2(0.3, 1.0),
			"cone": 1.0, "radius": 0.08, "grow": 2.2, "hot": 0.3, "ground": floor_y})
		RealFx.light(at + n * 0.5, element, 2.8, 4.2, 0.2, RealCurves.PULSE, {"pri": 1})
		if near > 0.5:
			RealFx.shock(at + n * 0.04, n, element, 0.75 * near, 0.2, 0.03)
		if floor_hit:
			RealFx.dust(at, n, element, 0.7, 0.3, {"life": 0.9})
			RealFx.decal(at, n, &"scorch", 0.4, 4.5, element, 0.6)
		return
	# the Rift Lash: the payoff of three
	var k := near
	RealFx.flash(at + n * 0.1, element, blast * 0.5 * k, 3, 0.9)
	RealFx.core(at + n * 0.2, element, blast * 0.34 * k, 0.26, RealCurves.PULSE, 1.8, 0.4)
	RealFx.light(at + n * 0.7, element, 7.0, blast * 2.6, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.light(at + n * 0.7, element, 2.2, blast * 2.0, 1.4, RealCurves.TAIL, {"pri": 2, "flicker": 0.15})
	RealFx.shock(at + n * 0.05, n if floor_hit else Vector3.ZERO, element, blast * 0.85 * k, 0.32, 0.055)
	RealFx.sparks(at, n, element, {"count": 1.0, "cone": 1.0, "speed": Vector2(5.0, 13.0), "life": 1.0, "ground": floor_y, "streak": 0.045})
	RealFx.smoke(at + n * 0.3, element, {"count": 0.7, "size": Vector2(0.55, 1.15), "life": 2.0, "up": n, "speed": Vector2(0.8, 3.2),
		"cone": 1.1, "radius": 0.2, "grow": 2.4, "hot": 0.5, "decay": 1.5, "ground": floor_y})
	RealFx.embers(at + n * 0.3, element, {"count": 0.6, "life": 2.4, "radius": blast * 0.3, "up": n})
	RealFx.haze(at + n * 0.8, element, blast * 0.5, 0.9, 0.018)
	if floor_hit:
		ground_marks(at, blast, element)


## What the Lash leaves on the stone under it: a skirt of dust, chips, a crack that glows then dies, a soot mark.
static func ground_marks(at: Vector3, blast: float, element: Variant = &"umbral") -> void:
	RealFx.dust(at, Vector3.UP, element, blast * 0.75, 0.8, {"life": 1.5})
	RealFx.debris(at + Vector3.UP * 0.1, Vector3.UP, element, {"count": 0.6, "ground": at.y - 0.03, "life": 1.2})
	RealFx.decal(at, Vector3.UP, &"crack", blast * 0.7, 6.0, element, 1.0)
	RealFx.decal(at, Vector3.UP, &"scorch", blast * 0.55, 5.0, element, 0.7)
