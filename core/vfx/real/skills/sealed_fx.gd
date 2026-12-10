class_name SealedFx
extends RefCounted
## The sealed hotbar slot (core/skills/skill_sealed.gd) on the real-FX kit. GRAVE: a seal that will not open. There is no cast;
## pressing the slot makes the staff refuse: a pale starburst at the staff head that is snuffed at once, and the seal itself
## shown for a breath on the stone under the wanderer's feet (an engraved circle in ash-grey that glows and goes cold).
## Debounced (a held key must not flood the pools): at most one refusal per 0.35 s.

static var _last := -1.0


static func refuse(head: Vector3, feet: Vector3) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _last < 0.35:
		return
	_last = now
	RealFx.core(head, &"grave", 0.14, 0.15, RealCurves.PULSE, 0.8, 0.0)
	RealFx.card(head, &"grave", &"star", 0.6, 0.2, {"to": 0.25, "erode": Vector2(0.05, 0.7), "tin": 0.0, "tout": 0.7, "solid": 0.0})
	RealFx.decal(feet, Vector3.UP, &"sigil_umbral", 0.7, 1.6, &"grave", 1.2, {"cool": 5.0})
	RealFx.ring(feet, Vector3.UP, &"grave", &"wisp", 0.8, 0.3, 0.35, {"body": 0.1, "width": 0.4, "tile": Vector2(4.0, 0.6), "scroll": Vector2(0.0, 1.5), "tin": 0.2,
		"tout": 0.5, "energy": 0.6, "edge": 0.25})
