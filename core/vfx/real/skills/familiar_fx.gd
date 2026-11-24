class_name FamiliarFx
extends RefCounted
## Bound Shade (core/skills/skill_familiar.gd; the shade itself is bound_shade.gd), rebuilt on the real-FX kit. UMBRAL: a living
## light creature, a body of embers and smoke, not a sprite.
##   summon   the air is drawn in (NovaFx.implode, radius 2), then 0.32 s later, as the shade finishes forming: a flash, a column
##            of lit void smoke, a shock, streaks up, a light, a small crack that glows where it was bound
##   live     per shade: an ember stream riding it (the first two shades), a breathing core, a wisp of smoke, motes it sheds
##            (dress() hides the old additive aura and sprite trail; its dark body and eyes stay as the heart of the smoke)
##   despawn  the summon in reverse: smoke out in a ring, a flash, motes rising for 2 s
## Dart strikes and the dive's detonation are bound_shade.gd's (it uses NovaFx.mark_pop on a foe it Marks).

const BoundShade := preload("res://core/skills/bound_shade.gd")   # (not "Shade": that is the enemy shade's class_name)
const EL := &"umbral"
const TICK := 0.3


static func summon(feet: Vector3, at: Vector3) -> void:
	NovaFx.implode(feet, 2.0)
	RealFx.core(at, EL, 0.3, 0.32, RealCurves.SWELL, 1.5, 0.0)
	RealFx.later(0.32, func() -> void: _pop(feet, at))


static func _pop(feet: Vector3, at: Vector3) -> void:
	var floor_y := RealFx.ground(feet, feet.y - 0.02)
	RealFx.flash(at, EL, 0.7, 3, 0.6)
	RealFx.light(at, EL, 4.0, 6.0, 0.5, RealCurves.PULSE, {"pri": 3})
	RealFx.shock(at, Vector3.ZERO, EL, 1.0, 0.35, 0.05)
	RealFx.shock(feet + Vector3.UP * 0.08, Vector3.UP, EL, 1.3, 0.4, 0.045)
	RealFx.smoke(feet + Vector3.UP * 0.3, EL, {"count": 0.7, "size": Vector2(0.8, 1.4), "life": 2.0, "up": Vector3.UP, "radius": 0.3, "cone": 0.4,
		"speed": Vector2(0.6, 2.2), "lift": 0.7, "grow": 1.8, "hot": 0.35, "decay": 1.4})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.8, "cone": 0.6, "speed": Vector2(2.0, 6.0), "life": 0.6, "gravity": Vector3(0.0, -5.0, 0.0), "ground": floor_y})
	RealFx.dust(feet, Vector3.UP, EL, 0.7, 0.7, {"life": 1.2, "ground": floor_y})
	RealFx.embers(feet + Vector3.UP * 0.2, EL, {"count": 0.6, "ring": 0.8, "life": 2.4, "lift": 0.9, "speed": Vector2(0.1, 0.5), "cone": 0.5})
	RealFx.decal(feet, Vector3.UP, &"crack", 1.2, 5.0, EL, 0.6)


## Dress a freshly added Bound Shade: hide its old additive aura and sprite trail, give it an ember stream (the first two) and start
## its breathing loop. `n` is the shade's index in the cast.
static func dress(s: BoundShade, n: int) -> void:
	var vis := s._vis
	if vis != null and vis.get_child_count() > 1:
		(vis.get_child(1) as Node3D).visible = false          # the soft additive aura quad
	var trail: Node3D = s._trail
	if trail != null:
		trail.visible = false
	if n < 2:
		RealFx.stream(s, EL, {"life": 0.7, "size": Vector2(0.015, 0.03), "speed": Vector2(0.05, 0.3), "lift": 0.3, "energy": 1.5})
	RealFx.later(0.1 + 0.11 * float(n), func() -> void: _tick(s, n, 0))


static func _tick(s: BoundShade, n: int, k: int) -> void:
	if not is_instance_valid(s) or not s.is_inside_tree() or s._gone:
		return
	var at := s.global_position
	if n < 2:
		RealFx.core(at, EL, 0.2, 0.34, RealCurves.SWELL, 1.5, 0.0)                    # the heart breathing
		if k % 3 == 0:
			RealFx.smoke(at, EL, {"count": 0.08, "size": Vector2(0.22, 0.4), "life": 1.1, "radius": 0.1, "speed": Vector2(0.05, 0.2), "lift": 0.35, "grow": 1.6,
				"hot": 0.35, "decay": 2.0})
		if k % 3 == 1:
			RealFx.embers(at, EL, {"count": 0.1, "life": 1.3, "radius": 0.1, "cone": PI, "speed": Vector2(0.03, 0.3), "lift": 0.35})
	RealFx.later(TICK, func() -> void: _tick(s, n, k + 1))


## The shade goes: the summon in reverse. Call only for a shade that is going on purpose (its `_gone`), not at a scene teardown.
static func despawn(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.4, 2, 0.3)
	RealFx.smoke(at, EL, {"count": 0.5, "size": Vector2(0.5, 0.9), "life": 1.0, "ring": 0.1, "ring_out": 1.4, "flat_k": 0.7, "cone": 1.2,
		"speed": Vector2(0.1, 0.6), "hot": 0.2})
	RealFx.sparks(at, Vector3.UP, EL, {"count": 0.5, "cone": PI, "speed": Vector2(1.0, 3.5), "life": 0.5, "gravity": Vector3(0.0, -3.0, 0.0)})
	RealFx.embers(at, EL, {"count": 0.5, "life": 2.0, "radius": 0.3, "cone": PI, "lift": 0.9, "speed": Vector2(0.1, 0.6)})
	RealFx.light(at, EL, 1.8, 4.0, 0.35, RealCurves.PULSE, {"pri": 1})
