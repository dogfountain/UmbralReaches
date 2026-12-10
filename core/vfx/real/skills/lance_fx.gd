class_name LanceFx
extends RefCounted
## Ember Lance (core/skills/skill_lance.gd) on the real-FX kit. EMBER: gold-orange fire, white-hot inside, dying red at its torn
## edges; soot, molten stone. Built from painted, flowing shapes (docs/skills_aaa/basis.md), with real smoke and thrown stone.
##   CHARGE   (anticipation) a core that swells and burns white, a heat haze growing round the staff head, sparks drawn in from the
##            air, the player's charge light flickering; a starburst at full, a harder one at the overcharge peak
##   RELEASE  a starburst and a cone of flame thrown down the line of the throw, a puff of fire that turns to smoke
##   FLIGHT   a comet of fire: a long cone of flame streaming back off the spear (the ribbon streak stays the bolt's own)
##   IMPACT   t0: a white flash and a starburst, light 13; 0..0.6 s: a dome of fire that swells and is eaten away, a CROWN of
##            flame thrown up and out, a ring of fire running out over the ground to exactly the blast radius, the fireball
##            (simulated smoke that starts burning), glowing stones on arcs; tail: soot rising, embers, heat shimmer, a scorch and
##            cracks that glow like cooling slag


## Every rendered frame while charging, at the staff head as drawn. c 0..1, over 0..1 (the overcharge).
static func charge(at: Vector3, c: float, over: float, delta: float) -> void:
	RealFx.charge(at, &"ember", c, over, delta)


static func charge_end() -> void:
	RealFx.charge_end()


## Full charge reached: the snap that says it will pierce. `peak` the overcharge peak (the throw fires itself).
static func snap(at: Vector3, peak: bool) -> void:
	var k := 1.5 if peak else 1.0
	RealFx.flash(at, &"ember", 0.14 * k, 3, 0.6)             # (a flash over 0.4 m is a white ball; at the staff it blew out the wanderer)
	RealFx.card(at, &"ember", &"star", 0.3 * k, 0.2, {"to": 0.6 * k, "erode": Vector2(0.08, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.45,
		"depth": 1.0})
	RealFx.sparks(at, Vector3.UP, &"ember", {"count": 0.15, "cone": PI, "speed": Vector2(1.5, 3.5), "life": 0.3, "gravity": Vector3.ZERO, "streak": 0.02,
		"size": Vector2(0.012, 0.022), "energy": 1.0})


## The throw leaving the staff.
static func muzzle(at: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	RealFx.flash(at + d * 0.1, &"ember", 0.18, 3, 0.6)
	RealFx.card(at + d * 0.15, &"ember", &"star", 0.4, 0.2, {"to": 0.8, "erode": Vector2(0.08, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.5,
		"depth": 1.0})
	# a cone of flame down the line of the throw (10 Dec: 1.6 m long, 0.3 body, near-cream inside, it stood at the staff as a flat
	# cream sheet: now staff-sized, torn at both ends, ember-tinted)
	RealFx.pillar(at + d * 0.1, &"ember", &"fire", 0.05, 0.22, 0.8, 0.25, {"normal": d, "body": 0.12, "scroll": Vector2(0.0, -3.0), "tile": Vector2(3.0, 0.6),
		"erode": Vector2(0.12, 0.6), "fade": Vector3(0.2, 0.5, 0.0), "taper": 0.3, "tin": 0.0, "tout": 0.6, "fresnel": 0.2, "depth": 1.0, "energy": 0.6,
		"near": 1.5})
	RealFx.sparks(at, d, &"ember", {"count": 0.15, "cone": 0.35, "speed": Vector2(4.0, 8.0), "life": 0.35, "gravity": Vector3(0.0, -6.0, 0.0), "streak": 0.02,
		"size": Vector2(0.012, 0.022), "energy": 1.0})
	RealFx.haze(at + d * 0.5, &"ember", 0.8, 0.5, 0.025)
	RealFx.light(at, &"ember", 5.0, 6.0, 0.22, RealCurves.PULSE, {"pri": 3})


## The comet of fire riding the spear in flight (and the embers it sheds).
static func trail(bolt: Node3D, pierce: bool) -> RealHost.Slot:
	var s := RealFx.stream(bolt, &"ember", {"life": 0.6, "speed": Vector2(0.3, 1.8), "cone": 1.5, "size": Vector2(0.03, 0.06),
		"energy": 2.2 if pierce else 1.8, "lift": 1.2, "flicker": 0.6})
	if s != null:
		s.node.amount_ratio = 0.45
		RealFx.stream_layer(s, RealFx.surf(bolt.global_position, &"ember", &"fire", {"follow": bolt, "rot": true, "basis": BoltFx.BACK, "hold": true, "life": 0.5,
			"tin": 0.3, "tout": 0.5, "r0": 0.3 if pierce else 0.24, "r1": 0.05, "h": 3.4, "tile": Vector2(2.0, 0.8), "scroll": Vector2(0.2, -3.2), "body": 0.3,
			"erode": Vector2(0.1, 0.1), "fade": Vector3(0.02, 0.7, 0.0), "taper": 0.3, "fresnel": 0.15, "distort": 0.1, "edge": 0.14, "soft": 0.04}))
	return s


## The solar blast. `n` the surface normal, `radius` the blast radius (the damage radius: the ring of fire runs out to it).
static func impact(at: Vector3, n: Vector3, radius: float, pierce: bool) -> void:
	var el := &"ember"
	var floor_hit := n.y > 0.6
	var floor_y := at.y - 0.03 if floor_hit else -10000.0
	var r := radius
	# t0: the flash, the starburst and the light, on the first frame
	RealFx.flash(at + n * 0.3, el, r * (0.36 if pierce else 0.28), 3, 1.0)
	RealFx.card(at + n * 0.4, el, &"star", r * 1.6, 0.26, {"to": r * 3.0, "erode": Vector2(0.04, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "flash": 1.0})
	RealFx.light(at + n * 0.8, el, 13.0, r * 3.8, 0.5, RealCurves.PULSE, {"pri": 3, "hue": Color(1.0, 0.78, 0.5) if pierce else Color("#FF8A55")})
	RealFx.light(at + n * 0.8, el, 3.4, r * 2.6, 2.6, RealCurves.EMBER, {"pri": 2, "flicker": 0.45})
	RealFx.shock(at + n * 0.05, n if floor_hit else Vector3.ZERO, el, r * 1.2, 0.4, 0.075)
	# the body: a dome of fire that swells and is eaten, a crown of flame thrown up and out, a ring of fire to the blast radius
	RealFx.dome(at - n * 0.1, el, &"fire", r * 0.25, r * 0.8, 0.5, {"normal": n, "body": 0.02, "tile": Vector2(4.0, 1.0), "scroll": Vector2(0.0, -1.4),
		"erode": Vector2(0.1, 0.75), "tin": 0.0, "tout": 0.5, "distort": 0.12, "fresnel": 0.0, "edge": 0.14, "depth": 0.9, "energy": 0.75})
	RealFx.pillar(at - n * 0.05, el, &"fire", 0.4, 1.0, 0.9, 0.62, {"normal": n, "size": r * 0.35, "to": r * 1.0, "body": 0.26, "tile": Vector2(5.0, 0.7),
		"scroll": Vector2(0.0, -1.8), "erode": Vector2(0.06, 0.55), "taper": 0.4, "fade": Vector3(0.04, 0.4, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.12,
		"edge": 0.14, "fresnel": 0.0, "depth": 0.8, "energy": 0.8})          # (deeper ramp: ember-gold, not a cream wall)
	if floor_hit:
		RealFx.ring(at, n, el, &"fire", r * 0.3, r * 1.08, 0.6, {"body": 0.1, "width": 0.35, "tile": Vector2(6.0, 0.6), "scroll": Vector2(0.0, -1.3),
			"erode": Vector2(0.12, 0.6), "fade": Vector3(0.35, 0.35, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.12, "edge": 0.3, "depth": 1.0,
			"energy": 0.6})                               # (10 Dec: a cream disc with a hard rim; now both edges torn soft, ember)
	# the fireball: smoke that starts burning (the soot that stayed after it is gone: at night a black clump over the scorch)
	RealFx.smoke(at + n * 0.5, el, {"count": 0.35, "size": Vector2(r * 0.24, r * 0.4), "life": 1.3, "up": n, "cone": 0.9, "speed": Vector2(r * 0.3, r * 1.1),
		"radius": r * 0.12, "lift": 2.0, "grow": 1.6, "hot": 1.0, "decay": 1.5, "ground": floor_y, "erode": 0.8})
	# a few sparks and embers; the stones
	RealFx.sparks(at + n * 0.2, n, el, {"count": 0.3, "cone": 0.95, "speed": Vector2(4.0, r * 2.4), "life": 0.5, "ground": floor_y, "streak": 0.05,
		"size": Vector2(0.035, 0.075), "gravity": Vector3(0.0, -12.0, 0.0)})
	RealFx.embers(at + n * 0.3, el, {"count": 0.5, "life": 3.0, "radius": r * 0.6, "lift": 2.0, "up": n, "cone": 1.3})
	if floor_hit:
		RealFx.debris(at + n * 0.15, n, el, {"count": 1.0, "speed": Vector2(4.0, 9.5), "life": 1.6, "ground": floor_y, "size": Vector2(0.06, 0.16), "glow_decay": 1.6})
		RealFx.decal(at, n, &"scorch", r * 1.05, 10.0, el, 1.0)
		RealFx.decal(at, n, &"crack", r * 0.95, 13.0, el, 1.2, {"cool": 5.0})
	else:
		RealFx.decal(at, n, &"scorch", r * 0.8, 8.0, el, 0.9)
	# the tail: heat shimmer over the scorch
	RealFx.haze(at + n * 0.9, el, r * 0.9, 2.6, 0.035)
