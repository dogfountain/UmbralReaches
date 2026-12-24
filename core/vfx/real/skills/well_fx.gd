class_name WellFx
extends RefCounted
## Umbral Well (core/skills/skill_well.gd, umbral_well.gd) on the real-FX kit. UMBRAL: a gravity well. Its shape is a WHIRLPOOL:
## a disc of shadow turning on the ground with its arms spiralling inward, a funnel of void rising out of its middle to the
## heart, and a seal burning on the stone at exactly `radius` for as long as it holds.
##   THREAD   the staff throws the charge down to the aim point (a starburst at the muzzle, a streak to the ground)
##   GATHER   (the 0.25 s opening) a core swelling at the aim point, a light-eating dip, a ring drawn in
##   OPEN     a flash, the seal burns in, the disc and the funnel wind up
##   HOLD     the disc, the funnel and the seal turn for the whole life; a standing negative light (the floor inside is dark);
##            every 0.6 s a few motes are drawn in and the air over the heart bends
##   COLLAPSE the Implosion (NovaFx.implode), then a starburst, a crown of void thrown up, a ring run out, slivers
##   MAELSTROM (an Ember Lance bursting over it) a pillar of fire up the heart, a ring of fire on the radius
## The damage radius is exactly `radius`: the seal's rim and the disc's edge stand on it.

const EL := &"umbral"
const FIRE := &"ember"


static func thread(muzzle: Vector3, at: Vector3) -> void:
	RealFx.core(muzzle, EL, 0.28, 0.2, RealCurves.SWELL, 1.7, 0.6)
	RealFx.card(muzzle, EL, &"star", 0.5, 0.2, {"to": 1.1, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0})
	RealFx.strip(muzzle, at, EL, &"streak", 0.5, 0.26, {"scroll": Vector2(0.0, -4.0), "body": 0.06, "fade": Vector3(0.05, 0.05, 0.4), "tin": 0.2, "tout": 0.6})
	RealFx.light(muzzle, EL, 2.5, 5.0, 0.22, RealCurves.PULSE, {"pri": 3})


## The well appearing at `feet` (its ground point): anticipation now, the opening `open_t` seconds on. `by` a node of the
## well: the disc, the funnel and the seal ride it while it wanders and hold until it leaves the tree (the collapse frees it),
## so a recast, a Maelstrom's extra second or an early end are told by the well, not by a fixed life.
static func open(feet: Vector3, radius: float, life: float, open_t: float, by: Node3D = null) -> void:
	var fy := RealFx.ground(feet, feet.y)
	var heart := feet + Vector3.UP * 1.1
	# gather: the air and the light are drawn in
	RealFx.core(heart, EL, radius * 0.1, open_t, RealCurves.SWELL, 1.6, 0.3)
	RealFx.light(feet + Vector3.UP * 0.3, EL, 5.0, radius * 1.8, open_t + 0.1, RealCurves.SWELL, {"pri": 2, "negative": true})
	RealFx.ring(Vector3(feet.x, fy, feet.z), Vector3.UP, EL, &"wisp", radius, radius * 0.2, open_t + 0.1, {"body": 0.14, "width": 0.5, "tile": Vector2(5.0, 0.6),
		"scroll": Vector2(0.0, 1.8), "tin": 0.25, "tout": 0.4, "distort": 0.1, "edge": 0.2})
	var id := by.get_instance_id() if by != null else 0
	RealFx.later(open_t * 0.85, func() -> void: _opened(Vector3(feet.x, fy, feet.z), radius, life, id))


## The shapes that ride the well: with no node, played for `life` alone.
static func _rides(o: Dictionary, by: Node3D) -> Dictionary:
	if by != null:
		o["follow"] = by
		o["hold"] = true
	return o


static func _opened(feet: Vector3, radius: float, life: float, id: int) -> void:
	var by := instance_from_id(id) as Node3D if id != 0 else null
	if id != 0 and (by == null or not by.is_inside_tree()):
		return                                                   # it collapsed before it opened
	var heart := feet + Vector3.UP * 1.1
	var hold := life + 0.4
	RealFx.flash(heart, EL, radius * 0.18, 3, 0.7)
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, EL, radius * 1.05, 0.5, 0.05)
	RealFx.decal(feet, Vector3.UP, &"sigil_umbral", radius * 1.04, hold, EL, 0.9, _rides({"cool": 0.0, "spin": 0.5}, by))
	# the whirlpool: arms of shadow spiralling in over the ground, and the funnel they climb to the heart
	RealFx.ring(feet, Vector3.UP, EL, &"wisp", radius, radius, hold, _rides({"width": 0.88, "twist": 2.6, "spin": 1.1, "body": 0.16, "tile": Vector2(3.0, 0.8),
		"scroll": Vector2(0.0, 0.5), "erode": Vector2(0.1, 0.1), "fade": Vector3(0.25, 0.2, 0.0), "tin": 0.5 / hold, "tout": 0.5 / hold, "distort": 0.1,
		"edge": 0.25, "depth": 0.5, "energy": 0.8}, by))
	RealFx.pillar(feet, EL, &"wisp", 0.55, 0.1, 1.2, hold, _rides({"size": Vector3(radius, 1.0, radius), "twist": 3.2, "spin": 2.2, "body": 0.12, "tile": Vector2(3.0, 0.8),
		"scroll": Vector2(0.0, -0.9), "erode": Vector2(0.12, 0.12), "fade": Vector3(0.3, 0.12, 0.0), "tin": 0.5 / hold, "tout": 0.5 / hold, "distort": 0.1,
		"edge": 0.25, "depth": 0.5, "fresnel": 0.0}, by))
	RealFx.light(feet + Vector3.UP * 0.3, EL, 4.0, radius * 1.9, life, RealCurves.HOLD, {"pri": 2, "negative": true, "flicker": 0.1, "follow": by})   # the floor inside is dark
	RealFx.kick(feet, 0.2, 12.0)


## Every 0.6 s while the well holds (`burning`: a maelstrom).
static func hold(feet: Vector3, radius: float, burning: bool) -> void:
	var el := FIRE if burning else EL
	var heart := feet + Vector3.UP * 1.1
	RealFx.embers(feet + Vector3.UP * 0.2, el, {"count": 0.25, "ring": radius * 0.9, "radius": 0.0, "life": 1.6, "lift": 1.4, "speed": Vector2(0.2, 0.7),
		"cone": 0.5, "swirl": 2.0 if not burning else 0.0, "energy": 1.3})
	RealFx.haze(heart, EL, radius * 0.32, 0.8, 0.03)                                                # the bent light over the heart
	RealFx.sparks(feet + Vector3.UP * 0.3, Vector3.UP, el, {"count": 0.15, "ring": radius * 0.95, "cone": 1.2, "speed": Vector2(0.2, 0.7), "pull": 12.0,
		"life": 0.7, "gravity": Vector3.ZERO, "drag": 0.5, "streak": 0.06, "size": Vector2(0.015, 0.03)})


## An Ember Lance over the well: MAELSTROM. `by` as in open().
static func ignite(feet: Vector3, radius: float, remain: float, by: Node3D = null) -> void:
	var heart := feet + Vector3.UP * 1.1
	RealFx.flash(heart, FIRE, radius * 0.3, 3, 1.0)
	RealFx.light(heart, FIRE, 9.0, radius * 3.0, 0.45, RealCurves.PULSE, {"pri": 3})
	RealFx.light(heart, FIRE, 3.0, radius * 2.2, remain, RealCurves.EMBER, {"pri": 2, "flicker": 0.45, "follow": by})
	RealFx.shock(feet + Vector3.UP * 0.1, Vector3.UP, FIRE, radius * 1.1, 0.45, 0.06)
	var hold := maxf(remain, 0.6)
	RealFx.pillar(feet, FIRE, &"fire", 0.45, 0.07, 3.4, hold, _rides({"size": Vector3(radius, 1.0, radius), "twist": 2.0, "spin": 2.0, "body": 0.2, "tile": Vector2(3.0, 1.0),
		"scroll": Vector2(0.0, -1.6), "erode": Vector2(0.08, 0.12), "taper": 0.3, "fade": Vector3(0.1, 0.65, 0.0), "tin": 0.3 / hold, "tout": 0.5 / hold,
		"distort": 0.14, "fresnel": 0.4, "depth": 0.6}, by))          # (a cone to a point: with a wide top it was a drum of fire)
	RealFx.ring(feet, Vector3.UP, FIRE, &"fire", radius * 0.3, radius, 0.6, {"body": 0.2, "width": 0.5, "tile": Vector2(6.0, 0.6), "tin": 0.0, "tout": 0.6, "distort": 0.1})
	RealFx.embers(feet + Vector3.UP * 0.2, FIRE, {"count": 0.5, "ring": radius * 0.95, "life": 2.0, "lift": 2.0, "speed": Vector2(0.3, 1.0), "cone": 0.5})
	RealFx.decal(feet, Vector3.UP, &"scorch", radius * 0.95, remain + 0.5, FIRE, 1.0, _rides({}, by))
	RealFx.haze(heart, FIRE, radius * 0.5, remain, 0.025, by)
	RealFx.kick(feet, 0.25, 12.0)


## The collapse: the implosion, then the release. `burning` a maelstrom collapses in fire.
static func collapse(feet: Vector3, radius: float, burning: bool) -> void:
	var el := FIRE if burning else EL
	var heart := feet + Vector3.UP * 1.1
	var fy := RealFx.ground(feet, feet.y)
	NovaFx.implode(feet, radius * 0.9)                                                              # everything dragged in...
	RealFx.later(0.18, func() -> void:                                                              # ...then let go
		RealFx.flash(heart, el, radius * 0.3, 3, 0.9)
		RealFx.card(heart, el, &"star", radius * 0.8, 0.26, {"to": radius * 1.8, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "flash": 1.0})
		RealFx.light(heart, el, 9.0, radius * 2.6, 0.4, RealCurves.PULSE, {"pri": 3})
		RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, el, radius * 1.1, 0.5, 0.07)
		RealFx.pillar(feet, el, &"fire", 0.4, 1.0, 0.8, 0.5, {"normal": RealFx.slope(feet, radius), "size": radius * 0.3, "to": radius * 0.9, "body": 0.2, "tile": Vector2(5.0, 0.7), "scroll": Vector2(0.0, -1.6),
			"erode": Vector2(0.08, 0.5), "taper": 0.45, "fade": Vector3(0.04, 0.4, 0.0), "tin": 0.0, "tout": 0.6, "distort": 0.1, "edge": 0.16, "fresnel": 0.0})
		RealFx.ring(Vector3(feet.x, fy, feet.z), Vector3.UP, el, &"wisp", radius * 0.2, radius * 1.05, 0.5, {"body": 0.16, "width": 0.55, "tile": Vector2(5.0, 0.6),
			"tin": 0.0, "tout": 0.6, "distort": 0.1, "edge": 0.2})
		RealFx.sparks(heart, Vector3.UP, el, {"count": 0.35, "cone": PI, "speed": Vector2(3.0, 9.0), "life": 0.7, "ground": fy, "streak": 0.045,
			"gravity": Vector3(0.0, -10.0, 0.0)})
		RealFx.debris(feet + Vector3.UP * 0.2, Vector3.UP, el, {"count": 0.8, "cone": 1.2, "speed": Vector2(3.0, 8.0), "ground": fy, "mesh": &"shard",
			"size": Vector2(0.1, 0.24)}))
