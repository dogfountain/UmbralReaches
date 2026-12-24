class_name PealFx
extends RefCounted
## Founder's Peal (core/skills/skill_peal.gd) on the real-FX kit. LANTERN: warm white radiance. Its shape is the SOUND OF A BELL
## made visible: three wave-fronts of light, each an arc the width of the cone, leaving the wanderer one after another and
## running out over the ground to the reach; a low wall of light riding the last of them; the bell's rim struck at the chest.
##   GATHER  (the instant before the stroke) a warm core at the chest, a light swell, heat shimmer
##   STROKE  the rim (a crescent of light), the three fronts (0, 0.08, 0.16 s), the wall with the last; a light
##   TAIL    motes drifting in the cone for 2 s
## The damage area is the cone (`reach`, `half` degrees): every front is an arc of exactly that cone.

const EL := &"lantern"


## One wave-front, `arc` radians wide about `f`, running out to `far`: a thin bright rim on the ground (the ripple), the rays it
## drags behind it over the stone (streaks, broken, never a filled band), and a veil of light standing on the rim, thinning upward.
static func _front(feet: Vector3, f: Vector3, arc: float, far: float, life: float, k: float) -> void:
	var o := {"dir": f, "arc": arc, "tin": 0.2, "tout": 0.55, "grow": 2.0}       # (in from nothing: at full heat its small first frame was a white disc)
	var rim := o.duplicate()
	rim.merge({"width": 0.22 / far, "body": 0.2, "tile": Vector2(arc * 1.2, 0.3), "erode": Vector2(0.25, 0.7), "fade": Vector3(0.25, 0.25, 0.06), "energy": 0.5 * k, "distort": 0.05})     # (broken and low: whole and hot it was a drawn outline)
	RealFx.ring(feet, Vector3.UP, EL, &"streak", far * 0.25, far, life, rim)
	var rays := o.duplicate()
	rays.merge({"width": 0.45, "body": 0.0, "tile": Vector2(arc * 1.0, 0.5), "scroll": Vector2(0.0, -1.2), "erode": Vector2(0.18, 0.7), "fade": Vector3(0.5, 0.05, 0.06),
		"energy": 0.5 * k, "distort": 0.1, "depth": 0.9})
	RealFx.ring(feet, Vector3.UP, EL, &"wisp", far * 0.25, far, life, rays)        # (wisp: as streaks the drag was a comb of hatch lines)
	var wall := o.duplicate()
	wall["normal"] = RealFx.slope(feet, far)
	wall.merge({"size": Vector3(far * 0.25, 1.6 * k, far * 0.25), "to": Vector3(far, 1.6 * k, far), "body": 0.26, "tile": Vector2(arc * 1.4, 0.45),
		"scroll": Vector2(0.0, -0.9), "erode": Vector2(0.1, 0.6), "taper": 0.3, "fade": Vector3(0.03, 0.8, 0.08), "energy": 0.5 * k, "fresnel": 0.0, "distort": 0.08,
		"edge": 0.3, "depth": 1.0})
	RealFx.pillar(feet, EL, &"wisp", 1.0, 1.0, 1.0, life, wall)


## The stroke. `chest` the caster's chest, `f` the flat unit direction, `reach` and `half` (degrees) the cone.
static func stroke(chest: Vector3, f: Vector3, reach: float, half: float) -> void:
	var feet := Vector3(chest.x, chest.y - 1.1, chest.z)
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	feet.y = fy
	var arc := 2.0 * deg_to_rad(clampf(half, 5.0, 85.0))
	# the bell gathers, and is struck: its rim, a crescent of light thrown forward
	RealFx.core(chest, EL, 0.34, 0.14, RealCurves.SWELL, 2.0, 0.6)
	RealFx.card(chest + f * 1.1, EL, &"crescent", 1.0, 0.26, {"stand": 2.0, "basis": Basis.looking_at(Vector3.DOWN, f), "to": 2.0, "tin": 0.0, "tout": 0.6,
		"erode": Vector2(0.12, 0.6), "energy": 0.55})        # (edge-on to the camera behind you it is a line: kept small and unflashed, or it is a white hoop)
	for k in 3:
		var far := reach * (0.42 + 0.29 * float(k))
		var idx := float(k)
		RealFx.later(0.08 * idx, func() -> void: _front(feet, f, arc, far, 0.42 + 0.06 * idx, 1.0 - 0.18 * idx))
	RealFx.flash(chest + f * 0.8, EL, 0.5, 3, 0.8)
	RealFx.light(chest + f * 1.2, EL, 6.0, reach * 0.9, 0.35, RealCurves.PULSE, {"pri": 3})
	RealFx.light(chest + f * reach * 0.5, EL, 1.8, reach * 0.8, 1.4, RealCurves.TAIL, {"pri": 1})
	RealFx.haze(chest + f * 1.4, EL, 1.0, 0.45, 0.03)                                               # the sound as shimmer
	RealFx.sparks(chest + f * 0.8, f, EL, {"count": 0.15, "cone": arc * 0.5, "speed": Vector2(4.0, 9.0), "life": 0.3, "ground": fy, "streak": 0.05,
		"gravity": Vector3(0.0, -3.0, 0.0)})
	RealFx.embers(feet + f * reach * 0.5 + Vector3.UP * 0.8, EL, {"count": 0.4, "life": 2.0, "cone": PI, "radius": reach * 0.3, "speed": Vector2(0.1, 0.5),
		"lift": 0.5, "energy": 1.2})
	RealFx.kick(chest, 0.2, 10.0)


## One ring of the Carillon, all round (`ring` 0..2; `radius` CAR_R scaled by the caller).
static func carillon(feet: Vector3, radius: float, ring: int) -> void:
	var fy := RealFx.ground(feet + Vector3.UP * 0.3, feet.y)
	var chest := feet + Vector3.UP * 1.1
	RealFx.core(chest, EL, 0.3, 0.14, RealCurves.PULSE, 1.8, 0.5)
	RealFx.light(chest, EL, 4.0, radius * 1.4, 0.3, RealCurves.PULSE, {"pri": 3})
	_front(Vector3(feet.x, fy, feet.z), Vector3.FORWARD, TAU, radius, 0.45, 1.0 - 0.15 * float(ring))
	RealFx.embers(feet + Vector3.UP * 0.1, EL, {"count": 0.3, "ring": radius * 0.95, "life": 1.6, "lift": 0.8, "speed": Vector2(0.2, 0.6), "cone": 0.6})
	if ring == 0:
		RealFx.haze(chest, EL, radius * 0.4, 0.9, 0.02)
	RealFx.kick(feet, 0.12, 8.0)
