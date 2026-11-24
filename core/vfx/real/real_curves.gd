class_name RealCurves
extends RefCounted
## Timing helpers of the real-FX kit (basis rule 4: timing like physics): anticipation, a 1-3 frame flash, impact, and a long
## tail, all as ease curves, never linear fades. Pure and static.
##
## A SHAPE is the envelope of a core or a light over its life `u` (0..1): `env(shape, u)` returns Vector2(k, size) where k is
## the brightness 0..1 and size a scale 0..1+ the core grows through.
##   FLASH   born at full, gone in a few frames (`life` 0.05 s = 3 frames at 60): the white-hot frame of an impact
##   PULSE   a fast rise (18% of the life) and an eased fall: a cast light, a bloom
##   SWELL   a rise and a fall, symmetric: a charge peaking, an anticipation
##   TAIL    a short rise then a long ease-out: the glow that lingers after a blast
##   HOLD    steady, easing off over the last 30%: a lit orb
##   EMBER   a cooling fire: fast drop then a slow, flickering glow (use with flicker)

enum { FLASH, PULSE, SWELL, TAIL, HOLD, EMBER }


static func env(shape: int, u: float) -> Vector2:
	u = clampf(u, 0.0, 1.0)
	match shape:
		FLASH:
			return Vector2(pow(1.0 - u, 1.6), 1.0 + 0.45 * u)
		PULSE:
			var a := 0.18
			var k := pow(u / a, 2.0) if u < a else pow(1.0 - (u - a) / (1.0 - a), 2.2)
			return Vector2(k, 0.8 + 0.2 * smoothstep(0.0, a, u))
		SWELL:
			return Vector2(pow(sin(PI * u), 1.2), 0.6 + 0.6 * u)
		TAIL:
			return Vector2(minf(1.0, u * 24.0) * pow(1.0 - u, 2.6), 1.0)
		HOLD:
			return Vector2(1.0 - smoothstep(0.7, 1.0, u), 1.0)
		EMBER:
			return Vector2(0.55 * pow(1.0 - u, 3.2) + 0.45 * pow(1.0 - u, 1.2), 1.0)
	return Vector2(1.0 - u, 1.0)


static func ease_out(u: float, p := 3.0) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), p)


static func ease_in(u: float, p := 2.5) -> float:
	return pow(clampf(u, 0.0, 1.0), p)


## 0 until `a`, 1 from `b`, an ease between (the gathering of an anticipation: air pulled in before the release).
static func anticipation(u: float, a := 0.0, b := 1.0) -> float:
	return ease_in(clampf((u - a) / maxf(b - a, 0.0001), 0.0, 1.0), 2.2)


## A steady 1 with a lively flicker (two incommensurate sines and a fast one): a fire's light. `amount` 0..1.
static func flicker(t: float, seed := 0.0, amount := 0.3) -> float:
	return 1.0 + amount * (0.5 * sin(t * 37.0 + seed * 11.0) + 0.3 * sin(t * 23.0 + 1.3 + seed * 7.0) + 0.2 * sin(t * 71.0 + seed * 3.0))
