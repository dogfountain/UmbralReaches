class_name OrbFx
extends RefCounted
## The orb at the staff head (core/skills/orb_core.gd), on the real-FX kit: a dense core with heat and light, not a glowing ball
## sprite. The orb's own shell, swirl and light stay the wanderer's; this adds what a real light does when it takes a new colour:
##   ATTUNE  the staff core changed: a 3-frame white-hot flash in the new tint, an HDR pulse that settles, a lit breath of heat haze
##           round the orb, a cast light that swells and falls, and a few embers or motes shed in the core's own manner
## Element is the core's HDR tint (RealPalette.custom, made once per change, never per frame). The idle flare is a soft disc
## (a billboard): `FLARE_IDLE` takes it down so the core reads through it rather than being a halo.

const FLARE_IDLE := 0.62                         ## the idle starburst's strength against the 22 Nov look

static var _seen := {}                           ## orb instance id -> the last core it showed (no effect on the first apply)


## The orb changed to the core whose swirl tint is `tint`. Quiet the first time (the night loading in), a breath after.
static func attune(orb: Node3D, core: String, tint: Color) -> void:
	var id := orb.get_instance_id()
	var first := not _seen.has(id)
	var changed: bool = first or String(_seen[id]) != core
	_seen[id] = core
	if first or not changed or not orb.is_inside_tree():
		return
	var at := orb.global_position
	var hot := Color(maxf(tint.r, 0.05) * 1.4, maxf(tint.g, 0.05) * 1.4, maxf(tint.b, 0.05) * 1.4)
	RealFx.flash(at, hot, 0.3, 3, 0.6)
	RealFx.core(at, hot, 0.2, 0.5, RealCurves.PULSE, 1.6, 0.25)
	RealFx.haze(at, hot, 0.22, 0.7, 0.012)
	RealFx.light(at, hot, 2.2, 3.5, 0.5, RealCurves.SWELL, {"pri": 1})
	RealFx.embers(at, hot, {"count": 0.3, "life": 1.2, "speed": Vector2(0.1, 0.5), "cone": PI, "lift": 0.35})
	RealFx.sparks(at, Vector3.UP, hot, {"count": 0.25, "cone": PI, "speed": Vector2(0.8, 2.0), "life": 0.35, "gravity": Vector3.ZERO, "streak": 0.04})


## Forget the orbs of a torn-down night.
static func release() -> void:
	_seen.clear()
