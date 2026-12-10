class_name BoltFx
extends RefCounted
## Rift Bolt (core/skills/skill_bolt.gd) on the real-FX kit. UMBRAL: a violet-black void bolt, built from painted shapes the way
## a Path of Exile projectile is (docs/skills_aaa/basis.md), not from sprays of dots.
##
## A held trigger fires every 0.28 s, so a plain bolt is RESTRAINT: it is a small dark COMET (a cone of torn void behind the
## dart, black inside a burning violet rim) that ends in an INK SPLAT, a torn ring on what it struck and a small scorch. The
## Rift Lash (every third bolt) is the payoff: a starburst, a void shell that swells and tears open, a ring running out over the
## ground, slivers of crystal thrown up, a crack in the stone that glows and dies.
##   MUZZLE   the staff head tears: a small starburst and a ring facing down the throw
##   FLIGHT   the comet (a cone riding the bolt; the ribbon streak stays the bolt's own) and a few motes shed behind it
##   IMPACT   t0: flash + splat + ring + light; then the mark on the stone
## `element` is &"umbral" or, for a staff core, an HDR Color (RealPalette.custom).

const BACK := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)      ## a surface's axis laid back along a projectile's flight


## The staff head as the bolt leaves it.
static func muzzle(at: Vector3, dir: Vector3, lash: bool, element: Variant = &"umbral") -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var k := 1.6 if lash else 1.0
	RealFx.card(at + d * 0.1, element, &"star", 0.75 * k, 0.16, {"erode": Vector2(0.02, 0.4), "tin": 0.0, "tout": 0.6, "solid": 0.0, "flash": 1.0})
	RealFx.flash(at + d * 0.08, element, 0.3 * k, 2, 0.4)
	RealFx.light(at, element, 2.2 * k, 4.0 + k, 0.1 * k, RealCurves.PULSE, {"pri": 3})
	if lash:
		RealFx.sparks(at, d, element, {"count": 0.35, "cone": 0.3, "speed": Vector2(5.0, 12.0), "life": 0.4, "gravity": Vector3(0.0, -4.0, 0.0), "streak": 0.05})


## The comet riding the bolt in flight (and the few motes it sheds). Null when the trail slots are busy.
static func trail(bolt: Node3D, lash: bool, element: Variant = &"umbral") -> RealHost.Slot:
	var s := RealFx.stream(bolt, element, {"life": 0.4, "speed": Vector2(0.1, 0.6), "cone": 1.6, "size": Vector2(0.015, 0.03), "energy": 1.2, "flicker": 0.4})
	if s != null:
		s.node.amount_ratio = 0.25
		var k := 1.5 if lash else 1.0
		RealFx.stream_layer(s, RealFx.surf(bolt.global_position, element, &"wisp", {"follow": bolt, "rot": true, "basis": BACK, "hold": true, "life": 0.5,
			"tin": 0.3, "tout": 0.4, "r0": 0.17 * k, "r1": 0.03, "h": 1.7 * k, "tile": Vector2(2.0, 0.7), "scroll": Vector2(0.3, -2.6), "body": 0.22,
			"erode": Vector2(0.1, 0.1), "fade": Vector3(0.03, 0.6, 0.0), "taper": 0.25, "fresnel": 0.2, "distort": 0.1, "edge": 0.2, "solid": 0.5, "soft": 0.04}))      # (soft: it wraps the bolt's own core)
	return s


## A bolt landing. `n` the surface normal, `blast` the bolt's blast radius, `near` 0.2..1 (a burst at the lens is set smaller),
## `lash` the empowered third bolt, `shard` a split-off sliver (a tiny spray only).
static func impact(at: Vector3, n: Vector3, blast: float, near: float, lash: bool, shard := false, element: Variant = &"umbral") -> void:
	var floor_hit := n.y > 0.6
	var floor_y := at.y - 0.03 if floor_hit else -10000.0
	if shard:
		RealFx.card(at + n * 0.1, element, &"splat", 0.45 * near, 0.22, {"tin": 0.0, "tout": 0.7})
		RealFx.sparks(at, n, element, {"count": 0.12, "cone": 1.0, "speed": Vector2(2.0, 6.0), "life": 0.4, "ground": floor_y})
		return
	if not lash:
		RealFx.flash(at + n * 0.05, element, 0.4 * near, 2, 0.4)
		RealFx.card(at + n * 0.12, element, &"splat", 0.6 * near, 0.36, {"to": 1.25 * near, "tin": 0.0, "tout": 0.7, "grow": 4.0, "distort": 0.07, "edge": 0.2})
		RealFx.ring(at, n, element, &"wisp", 0.2, 0.95, 0.32, {"body": 0.12, "tin": 0.0, "tout": 0.7, "tile": Vector2(3.0, 0.6), "distort": 0.14, "edge": 0.2})
		RealFx.sparks(at, n, element, {"count": 0.07, "cone": 1.1, "speed": Vector2(3.0, 7.0), "life": 0.35, "ground": floor_y})
		RealFx.light(at + n * 0.5, element, 2.8, 4.2, 0.2, RealCurves.PULSE, {"pri": 1})
		if floor_hit:
			RealFx.decal(at, n, &"scorch", 0.45, 4.5, element, 0.6)
		return
	# the Rift Lash: the payoff of three
	var k := near
	var r := blast
	RealFx.flash(at + n * 0.1, element, r * 0.4 * k, 3, 0.8)
	RealFx.card(at + n * 0.2, element, &"star", r * 1.1 * k, 0.24, {"to": r * 2.2 * k, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "flash": 1.0})
	RealFx.card(at + n * 0.25, element, &"splat", r * 0.8 * k, 0.5, {"to": r * 1.7 * k, "tin": 0.0, "tout": 0.6, "grow": 4.0, "distort": 0.08, "edge": 0.2})
	# the crown: a wall of torn void thrown up and outward round the strike, eaten from its top down
	RealFx.pillar(at - n * 0.05, element, &"fire", 0.35, 1.0, 0.75, 0.5, {"normal": n, "size": r * 0.4, "to": r * 1.05 * k, "body": 0.2, "tile": Vector2(4.0, 0.7),
		"scroll": Vector2(0.0, -1.6), "erode": Vector2(0.08, 0.5), "taper": 0.45, "fade": Vector3(0.04, 0.4, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.12,
		"edge": 0.16, "fresnel": 0.0})
	RealFx.light(at + n * 0.7, element, 7.0, r * 2.6, 0.4, RealCurves.PULSE, {"pri": 3})
	RealFx.light(at + n * 0.7, element, 2.2, r * 2.0, 1.4, RealCurves.TAIL, {"pri": 2, "flicker": 0.15})
	RealFx.shock(at + n * 0.05, n if floor_hit else Vector3.ZERO, element, r * 0.85 * k, 0.32, 0.045)
	RealFx.sparks(at, n, element, {"count": 0.1, "cone": 1.0, "speed": Vector2(3.0, 8.0), "life": 0.4, "ground": floor_y, "streak": 0.045})
	RealFx.smoke(at + n * 0.3, element, {"count": 0.14, "size": Vector2(0.3, 0.55), "life": 1.2, "up": n, "speed": Vector2(0.4, 1.4),
		"cone": 1.1, "radius": 0.15, "grow": 1.8, "hot": 0.6, "decay": 1.2, "ground": floor_y})
	if floor_hit:
		ground_marks(at, blast, element)


## What the Lash leaves on the stone under it: a ring running out, slivers thrown up, a crack that glows then dies, a soot mark.
static func ground_marks(at: Vector3, blast: float, element: Variant = &"umbral") -> void:
	RealFx.ring(at, Vector3.UP, element, &"wisp", blast * 0.25, blast * 1.3, 0.45, {"body": 0.16, "width": 0.55, "erode": Vector2(0.1, 0.55), "tin": 0.0,
		"tout": 0.6, "scroll": Vector2(0.0, -1.2), "tile": Vector2(4.0, 0.6), "distort": 0.14, "edge": 0.2})
	RealFx.debris(at + Vector3.UP * 0.1, Vector3.UP, element, {"count": 0.6, "ground": at.y - 0.03, "life": 1.3, "mesh": &"shard", "size": Vector2(0.1, 0.24),
		"speed": Vector2(2.5, 6.5), "cone": 0.9})
	RealFx.decal(at, Vector3.UP, &"crack", blast * 0.8, 6.0, element, 1.0)
	RealFx.decal(at, Vector3.UP, &"scorch", blast * 0.55, 5.0, element, 0.7)
