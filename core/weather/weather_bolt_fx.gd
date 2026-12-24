extends RefCounted
## The lightning system's impact bursts and flash patterns (split out of weather_bolts.gd). Static; load by path.

## the impact's bursts, gravity + up as Vfx has it (signed the other way, the splinters fell into the sky and the smoke sank) (Vfx pools an emitter per colour and options: these exact ones are built under the loading cover)
const FIREBALL := {"count": 46, "life": 1.1, "speed": Vector2(5.0, 18.0), "size": 0.9, "gravity": 5.0, "spread": 75.0, "damping": 1.8}
const FRAGMENTS := {"count": 34, "life": 2.2, "speed": Vector2(7.0, 19.0), "size": 0.16, "gravity": -9.0, "spread": 65.0, "damping": 0.25, "trail": 0.35}
const DEBRIS := {"count": 40, "life": 2.0, "speed": Vector2(6.0, 17.0), "size": 0.35, "gravity": -9.5, "spread": 60.0, "damping": 0.3, "additive": false}
const SMOKE := {"count": 22, "life": 7.0, "speed": Vector2(2.0, 7.0), "size": 5.0, "gravity": 1.1, "spread": 22.0, "damping": 0.7, "additive": false}
const CORE := {"count": 8, "life": 0.55, "speed": Vector2(0.5, 3.0), "size": 3.2, "gravity": 3.0, "spread": 180.0, "damping": 2.0, "scale_var": 0.4}
const COL_CORE := Color(3.2, 2.2, 1.2)
const BOMB := {"count": 26, "life": 0.9, "speed": Vector2(3.0, 9.0), "size": 0.12, "gravity": -7.0, "spread": 70.0, "damping": 0.6, "trail": 0.2}
const COL_FIRE := Color(2.6, 1.25, 0.45)
const COL_FRAG := Color(2.4, 0.9, 0.25)
const COL_DEBRIS := Color(0.12, 0.1, 0.08, 1.0)
const COL_SMOKE := Color(0.16, 0.145, 0.135, 0.55)

static var _sizes := {}                            ## burst options per size, built once


## The burst's options at size k (three sizes, built once and kept: the same dictionaries every impact).
static func sized(o: Dictionary, k: float) -> Dictionary:
	if k == 1.0:
		return o
	var key := "%s:%s:%s" % [o.count, o.size, k]
	if _sizes.has(key):
		return _sizes[key]
	var d := o.duplicate()
	d.size = float(o.size) * k
	d.speed = (o.speed as Vector2) * sqrt(k)
	_sizes[key] = d
	return d


## The flicker: on, off, a return stroke, a dying glow. `calm` (Reduce Flashes): one swell and a slow fall, no on-off-on.
static func pattern(t: float, calm := false) -> float:
	if calm:
		return 0.85 * minf(t / 0.12, 1.0) * exp(-maxf(t - 0.12, 0.0) * 5.0) if t < 0.9 else 0.0
	if t < 0.06:
		return 1.0
	if t < 0.12:
		return 0.12
	if t < 0.2:
		return 0.85
	if t < 0.9:
		return 0.85 * exp(-(t - 0.2) * 5.0)
	return 0.0


## Sheet lightning: a few flickers inside the cloud over half a second.
static func sheet_pattern(t: float, ln: float, calm := false) -> float:
	if t < 0.0 or t > ln:
		return 0.0
	var x := t / ln
	if calm:
		return 0.55 * sin(x * PI)
	return clampf(sin(x * PI) * (0.55 + 0.45 * sin(t * 47.0) * sin(t * 23.0 + 1.0)), 0.0, 1.0)
