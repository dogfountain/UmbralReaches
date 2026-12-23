class_name WardFx
extends RefCounted
## Lantern Ward (core/skills/lantern_ward.gd) on the real-FX kit. LANTERN: warm radiance, steady, never harsh. Its shape is a
## CIRCLE DRAWN IN LIGHT: an engraved sigil that turns slowly on the ground for the ward's whole life (the safe radius, told
## exactly), a low curtain of light standing on its edge, motes rising. (No dome: a lit hemisphere hid the fight inside it.)
##   anticipation  0.28 s: air gathered into the lantern (inward streaks, a swelling core and light)
##   plant         a starburst at the lantern, a ring of light running out to the radius, the sigil burning in
##   hold          the sigil breathing, the curtain flowing up, a soft ripple out to the edge (pulse(), every 0.42 s), motes
##   fade          everything thins over the last 1.2 s; the end is a gentle exhale
##   unmake()      a shade coming apart on the edge (callable by whoever dissipates it)

const EL := &"lantern"
const PULSE_EVERY := 0.42


## `ward` the ward node: the circle rides it and goes with it when a new plant replaces it or it ends early.
static func plant(at: Vector3, radius: float, life: float, ward: Node3D = null) -> void:
	var lamp := at + Vector3.UP * 1.35
	# anticipation: the air is drawn into the lantern, then it opens
	RealFx.light(lamp, EL, 2.4, radius * 1.1, 0.3, RealCurves.SWELL, {"pri": 2})
	RealFx.core(at + Vector3.UP * 0.5, EL, 0.3, 0.3, RealCurves.SWELL, 1.5, 0.0)
	RealFx.sparks(at + Vector3.UP * 0.6, Vector3.UP, EL, {"count": 0.3, "ring": 1.7, "cone": 1.3, "speed": Vector2(0.2, 0.8), "pull": 12.0, "life": 0.3,
		"gravity": Vector3.ZERO, "drag": 0.4, "streak": 0.05, "size": Vector2(0.018, 0.035), "energy": 1.3})
	var id := ward.get_instance_id() if ward != null else 0
	RealFx.later(0.28, func() -> void: _open(at, radius, life, id))
	# the ground stays lit and warm for the whole ward (a kit light that eases out with it; the ward's own OmniLight is the key)
	RealFx.light(lamp, EL, 1.5, radius * 1.25, life, RealCurves.HOLD, {"pri": 1, "flicker": 0.05, "follow": ward})


static func _open(at: Vector3, radius: float, life: float, id: int) -> void:
	var ward := instance_from_id(id) as Node3D if id != 0 else null
	if id != 0 and (ward == null or not ward.is_inside_tree()):
		return                                                   # it was replaced before it opened
	var lamp := at + Vector3.UP * 1.35
	var out := 1.2 / maxf(life, 1.3)
	RealFx.flash(lamp, EL, 0.7, 3, 0.4)
	RealFx.card(lamp, EL, &"star", 1.0, 0.3, {"to": 2.0, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "flash": 1.0})
	RealFx.light(lamp, EL, 5.5, radius * 1.6, 0.6, RealCurves.PULSE, {"pri": 2})
	RealFx.ring(at, Vector3.UP, EL, &"wisp", 0.3, radius * 1.02, 0.7, {"body": 0.25, "width": 0.07, "tile": Vector2(10.0, 0.5), "tin": 0.1, "tout": 0.6,
		"grow": 2.4, "energy": 0.4, "edge": 0.35, "depth": 1.2})
	# (the streak look here was a ring of hatch dashes across the grass; 10 Dec: a band 0.4 of the radius wide pooled the wisp's
	# cream inside colour as flat blotches over the sigil: now a thin line, and a deep colour ramp keeps it warm, not cream)
	# the circle, for the ward's life: the sigil turning on the stone, a curtain of light on its edge, the dome's rim
	RealFx.decal(at, Vector3.UP, &"sigil_lantern", radius * 1.03, life, EL, 1.0, {"cool": 0.0, "spin": 0.1, "follow": ward})
	# (10 Dec: seen from inside the circle, low, the curtain by the lens stood as flat cream sheets taller than a man: now lower, a
	# deep colour ramp keeps the wisps warm-edged, not cream-filled, and it is gone within 4 m of the lens)
	RealFx.pillar(at, EL, &"wisp", 1.0, 1.0, 0.2, life, {"normal": RealFx.slope(at, radius), "size": radius, "tile": Vector2(12.0, 0.5), "scroll": Vector2(0.01, -0.4), "body": 0.08,
		"erode": Vector2(0.18, 0.18), "taper": 0.35, "fade": Vector3(0.04, 0.8, 0.0), "tin": 0.4 / life, "tout": out, "energy": 0.4, "fresnel": 0.0, "soft": 0.35,
		"distort": 0.05, "edge": 0.3, "depth": 1.3, "near": 4.0, "follow": ward})
	RealFx.embers(at + Vector3.UP * 0.1, EL, {"count": 0.5, "ring": radius * 0.97, "life": 3.0, "lift": 0.8, "speed": Vector2(0.1, 0.4), "cone": 0.5})
	RealFx.haze(lamp, EL, 0.9, 1.6, 0.012)


## Called every PULSE_EVERY seconds while the ward stands (`n` counts the calls, `fade` is 1 -> 0 over the last 1.2 s): a few motes
## rising through the circle, the heart breathing, and every third call a soft ripple of light running out to the edge.
static func pulse(at: Vector3, radius: float, _life: float, fade: float, n: int) -> void:
	if fade < 0.05:
		return
	var lamp := at + Vector3.UP * 1.4
	var r := radius * (0.25 + 0.7 * fposmod(float(n) * 0.381, 1.0))
	RealFx.embers(at + Vector3.UP * 0.1, EL, {"count": 0.16 * fade, "life": 3.6, "ring": r, "lift": 0.5, "speed": Vector2(0.05, 0.3), "cone": 0.6, "energy": 1.3})
	RealFx.core(lamp, EL, 0.55, 0.62, RealCurves.SWELL, 1.2 * fade, 0.0)
	if n % 3 == 0:
		RealFx.ring(at, Vector3.UP, EL, &"wisp", radius * 0.2, radius, 1.5, {"body": 0.2, "width": 0.06, "tile": Vector2(10.0, 0.5), "tin": 0.2, "tout": 0.5,
			"energy": 0.35 * fade, "grow": 1.6, "edge": 0.35, "depth": 1.2})


## The ward's end: an exhale of embers, a last ring drawn back in to the lantern, the light's last breath.
static func end(lamp: Vector3) -> void:
	RealFx.embers(lamp, EL, {"count": 0.5, "life": 2.0, "radius": 0.4, "lift": 0.9, "speed": Vector2(0.2, 0.9), "cone": PI})
	RealFx.card(lamp, EL, &"star", 1.2, 0.5, {"to": 0.4, "erode": Vector2(0.05, 0.6), "tin": 0.1, "tout": 0.6})
	RealFx.core(lamp, EL, 0.5, 0.4, RealCurves.PULSE, 1.2, 0.0)
	RealFx.light(lamp, EL, 2.0, 7.0, 0.9, RealCurves.TAIL, {"pri": 1})


## A shade coming apart on the ward's edge: a white flash, a burst of light, a few streaks.
static func unmake(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.5, 2, 0.5)
	RealFx.card(at, EL, &"star", 0.7, 0.3, {"to": 1.5, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.25, "cone": PI, "speed": Vector2(1.5, 4.5), "life": 0.5, "gravity": Vector3(0.0, -4.0, 0.0)})
