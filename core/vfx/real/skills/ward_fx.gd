class_name WardFx
extends RefCounted
## Lantern Ward (core/skills/lantern_ward.gd), rebuilt on the real-FX kit. LANTERN: warm radiance, steady, never harsh: a dome of
## light with dust caught in it, the ground lit, its edge refracting a little. No flat ring, no sigil: the safe radius is told by
## the matter (a ring of motes on it, light seeping through cracks of the stone, a slow ripple of the air running out to it).
##   anticipation  0.28 s: air gathered into the lantern (inward streaks, a swelling core and light)
##   plant         a soft flash, a ripple of the air to the radius, a pale dust skirt, a ring of motes on the radius, a warm mist
##   hold          motes drifting up through the whole dome (pulse(), every 0.42 s), the heart breathing, an edge ripple, a steady light
##   fade          the light and the motes thin over the last 1.2 s; the end is a gentle exhale of embers and pale smoke
##   unmake()      a shade coming apart on the edge (callable by whoever dissipates it)

const EL := &"lantern"
const PULSE_EVERY := 0.42


static func plant(at: Vector3, radius: float, life: float) -> void:
	var lamp := at + Vector3.UP * 1.35
	# anticipation: the air is drawn into the lantern, then it opens
	RealFx.light(lamp, EL, 2.4, radius * 1.1, 0.3, RealCurves.SWELL, {"pri": 2})
	RealFx.core(at + Vector3.UP * 0.5, EL, 0.3, 0.3, RealCurves.SWELL, 1.5, 0.0)
	RealFx.sparks(at + Vector3.UP * 0.6, Vector3.UP, EL, {"count": 0.7, "ring": 1.7, "cone": 1.3, "speed": Vector2(0.2, 0.8), "pull": 12.0, "life": 0.3,
		"gravity": Vector3.ZERO, "drag": 0.4, "streak": 0.05, "size": Vector2(0.018, 0.035), "energy": 1.3})
	RealFx.later(0.28, func() -> void: _open(at, radius, life))
	# the ground stays lit and warm for the whole ward (a kit light that eases out with it; the ward's own OmniLight is the key)
	RealFx.light(lamp, EL, 1.5, radius * 1.25, life, RealCurves.HOLD, {"pri": 1, "flicker": 0.05})


static func _open(at: Vector3, radius: float, life: float) -> void:
	var lamp := at + Vector3.UP * 1.35
	var floor_y := at.y + 0.03
	RealFx.flash(lamp, EL, 0.9, 3, 0.4)
	RealFx.core(lamp, EL, 0.5, 0.5, RealCurves.PULSE, 1.4, 0.2)
	RealFx.light(lamp, EL, 5.5, radius * 1.6, 0.6, RealCurves.PULSE, {"pri": 2})
	RealFx.shock(at + Vector3.UP * 0.1, Vector3.UP, EL, radius, 0.9, 0.012)             # radiance, not a blast: a slow ripple of the air
	RealFx.dust(at, Vector3.UP, EL, radius * 0.52, 0.7, {"life": 1.6, "size": Vector2(0.5, 0.9)})
	RealFx.embers(at + Vector3.UP * 0.1, EL, {"count": 1.0, "ring": radius * 0.97, "life": 3.0, "lift": 0.8, "speed": Vector2(0.1, 0.4), "cone": 0.5})
	RealFx.smoke(at + Vector3.UP * 0.3, EL, {"count": 0.35, "size": Vector2(0.6, 1.0), "life": 2.0, "up": Vector3.UP, "cone": 0.5, "speed": Vector2(0.2, 0.8),
		"radius": 0.4, "lift": 0.5, "grow": 1.6, "hot": 0.6, "decay": 1.2, "ground": floor_y - 0.3})
	RealFx.haze(lamp, EL, 0.9, 1.6, 0.012)
	# the area told by matter: light seeping out of the stone on the edge, and a warm pool under the lantern, both for the ward's life
	RealFx.decal(at, Vector3.UP, &"crack", radius, life, EL, 0.8)
	RealFx.decal(at, Vector3.UP, &"scorch", radius * 0.5, life, EL, 0.7)


## Called every PULSE_EVERY seconds while the ward stands (`n` counts the calls, `fade` is 1 -> 0 over the last 1.2 s). Motes
## drifting up through the dome (a ring of a different radius each time fills it), a few round the heart, the heart breathing,
## an edge ripple every third call, a faint haze over the lantern every fourth, and the warm pool re-issued once at ~3 s.
static func pulse(at: Vector3, radius: float, life: float, fade: float, n: int) -> void:
	if fade < 0.05:
		return
	var lamp := at + Vector3.UP * 1.4
	var r := radius * (0.25 + 0.7 * fposmod(float(n) * 0.381, 1.0))
	RealFx.embers(at + Vector3.UP * 0.1, EL, {"count": 0.3 * fade, "life": 3.6, "ring": r, "lift": 0.5, "speed": Vector2(0.05, 0.3), "cone": 0.6, "energy": 1.3})
	RealFx.embers(lamp - Vector3.UP * 0.25, EL, {"count": 0.25 * fade, "life": 1.2, "radius": 0.5, "swirl": 2.0, "lift": 0.3, "speed": Vector2(0.05, 0.3)})
	RealFx.core(lamp, EL, 0.55, 0.62, RealCurves.SWELL, 1.2 * fade, 0.0)
	if n % 3 == 0:
		RealFx.shock(at + Vector3.UP * 0.1, Vector3.UP, EL, radius, 1.6, 0.008 * fade)
	if n % 4 == 1:
		RealFx.haze(lamp, EL, 1.1, 1.8, 0.010 * fade)
	if n == 7:
		RealFx.decal(at, Vector3.UP, &"scorch", radius * 0.5, maxf(life - 3.0, 1.0), EL, 0.7)


## The ward's end: an exhale of embers, a pale mist dissolving, the light's last breath.
static func end(lamp: Vector3) -> void:
	RealFx.embers(lamp, EL, {"count": 0.7, "life": 2.0, "radius": 0.4, "lift": 0.9, "speed": Vector2(0.2, 0.9), "cone": PI})
	RealFx.smoke(lamp, EL, {"count": 0.3, "size": Vector2(0.5, 0.9), "life": 1.6, "radius": 0.3, "speed": Vector2(0.1, 0.5), "lift": 0.5, "grow": 1.8, "hot": 0.4, "decay": 1.6})
	RealFx.core(lamp, EL, 0.5, 0.4, RealCurves.PULSE, 1.2, 0.0)
	RealFx.light(lamp, EL, 2.0, 7.0, 0.9, RealCurves.TAIL, {"pri": 1})


## A shade coming apart on the ward's edge: a white flash, a ring of streaks, pale smoke thinning to nothing.
static func unmake(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.6, 2, 0.5)
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.6, "cone": PI, "speed": Vector2(1.5, 4.5), "life": 0.5, "gravity": Vector3(0.0, -4.0, 0.0)})
	RealFx.smoke(at, EL, {"count": 0.25, "size": Vector2(0.4, 0.7), "life": 1.2, "radius": 0.2, "speed": Vector2(0.1, 0.6), "lift": 0.4, "grow": 1.6, "hot": 0.3})
