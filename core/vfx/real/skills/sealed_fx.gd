class_name SealedFx
extends RefCounted
## The sealed hotbar slot (core/skills/skill_sealed.gd), on the real-FX kit. GRAVE: a seal that will not open. There is no cast; pressing
## the slot makes the staff refuse: a pale core at the staff head, three streaks that die at once, and a rune that burns into the
## stone under the wanderer's feet (a scorch that glows for a breath and goes cold) with a thread of ash smoke rising from it.
## Debounced (a held key must not flood the pools): at most one refusal per 0.35 s.

static var _last := -1.0


static func refuse(head: Vector3, feet: Vector3) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _last < 0.35:
		return
	_last = now
	RealFx.core(head, &"grave", 0.14, 0.15, RealCurves.PULSE, 0.8, 0.0)
	RealFx.sparks(head, Vector3.UP, &"grave", {"count": 0.1, "cone": 0.9, "speed": Vector2(1.5, 3.5), "life": 0.2, "gravity": Vector3(0.0, -3.0, 0.0)})
	RealFx.decal(feet, Vector3.UP, &"scorch", 0.4, 1.6, &"grave", 0.7)
	RealFx.smoke(feet + Vector3.UP * 0.05, &"grave", {"count": 0.08, "size": Vector2(0.12, 0.24), "life": 1.4, "up": Vector3.UP, "speed": Vector2(0.15, 0.5),
		"cone": 0.4, "radius": 0.12, "grow": 2.0, "lift": 0.5, "hot": 0.0})
