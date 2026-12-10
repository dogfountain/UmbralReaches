class_name FamiliarFx
extends RefCounted
## Bound Shade (core/skills/skill_familiar.gd; the shade itself is bound_shade.gd) on the real-FX kit. UMBRAL: a creature bound
## out of the void. Its shape is a BINDING: the air drawn in to a point, a seal burnt into the ground under it, a twisting column
## of shadow the shade rises out of.
##   summon   the air is drawn in (NovaFx.implode, radius 2), then 0.32 s later, as the shade finishes forming: a starburst, the
##            column, a ring run out over the ground, the seal glowing where it was bound
##   live     per shade: an ember stream riding it (the first two shades), a breathing core, a few motes it sheds
##            (dress() hides the old additive aura; its dark body and eyes stay)
##   despawn  the summon in reverse: a ring run out, a starburst drawn in, motes rising for 2 s
## Dart strikes and the dive's detonation are bound_shade.gd's (it uses NovaFx.mark_pop on a foe it Marks).

const BoundShade := preload("res://core/skills/bound_shade.gd")   # (not "Shade": that is the enemy shade's class_name)
const EL := &"umbral"
const TICK := 0.3


static func summon(feet: Vector3, at: Vector3) -> void:
	NovaFx.implode(feet, 2.0)
	RealFx.core(at, EL, 0.3, 0.32, RealCurves.SWELL, 1.5, 0.0)
	RealFx.later(0.32, func() -> void: _pop(feet, at))


static func _pop(feet: Vector3, at: Vector3) -> void:
	var fy := RealFx.ground(feet, feet.y - 0.02)
	var g := Vector3(feet.x, fy, feet.z)
	RealFx.flash(at, EL, 0.5, 3, 0.6)
	RealFx.card(at, EL, &"star", 0.7, 0.24, {"to": 1.6, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "solid": 0.0, "flash": 1.0})
	RealFx.light(at, EL, 4.0, 6.0, 0.5, RealCurves.PULSE, {"pri": 3})
	RealFx.pillar(g, EL, &"fire", 0.7, 0.16, 2.8, 0.9, {"twist": 0.8, "spin": 3.0, "body": 0.16, "tile": Vector2(2.0, 0.8), "scroll": Vector2(0.0, -1.8),
		"erode": Vector2(0.1, 0.6), "fade": Vector3(0.1, 0.4, 0.0), "tin": 0.1, "tout": 0.6, "distort": 0.12, "edge": 0.2, "fresnel": 0.0, "depth": 0.5})
	RealFx.ring(g, Vector3.UP, EL, &"wisp", 0.25, 1.5, 0.45, {"body": 0.16, "width": 0.55, "tile": Vector2(4.0, 0.6), "tin": 0.0, "tout": 0.6, "distort": 0.1, "edge": 0.2})
	RealFx.decal(g, Vector3.UP, &"sigil_umbral", 1.3, 4.0, EL, 1.6, {"cool": 1.5, "spin": 0.8})
	RealFx.embers(feet + Vector3.UP * 0.2, EL, {"count": 0.3, "ring": 0.8, "life": 2.4, "lift": 0.9, "speed": Vector2(0.1, 0.5), "cone": 0.5})


## Dress a freshly added Bound Shade: hide its old additive aura (the sprite trail is gone from BoundShade), give it an ember stream (the first two) and start
## its breathing loop. `n` is the shade's index in the cast.
static func dress(s: BoundShade, n: int) -> void:
	var vis := s._vis
	if vis != null and vis.get_child_count() > 1:
		(vis.get_child(1) as Node3D).visible = false          # the soft additive aura quad
	if n < 2:
		RealFx.stream(s, EL, {"life": 0.7, "size": Vector2(0.015, 0.03), "speed": Vector2(0.05, 0.3), "lift": 0.3, "energy": 1.5})
	var id := s.get_instance_id()             # (the id, not the node: a delayed lambda that captured a shade freed since was an error)
	RealFx.later(0.1 + 0.11 * float(n), func() -> void: _tick(id, n, 0))


static func _tick(id: int, n: int, k: int) -> void:
	var s := instance_from_id(id) as BoundShade
	if s == null or not s.is_inside_tree() or s._gone:
		return
	if n < 2:
		RealFx.core(s.global_position, EL, 0.2, 0.34, RealCurves.SWELL, 1.5, 0.0)     # the heart breathing
		if k % 3 == 1:
			RealFx.embers(s.global_position, EL, {"count": 0.08, "life": 1.3, "radius": 0.1, "cone": PI, "speed": Vector2(0.03, 0.3), "lift": 0.35})
	RealFx.later(TICK, func() -> void: _tick(id, n, k + 1))


## The shade goes: the summon in reverse. Call only for a shade that is going on purpose (its `_gone`), not at a scene teardown.
static func despawn(at: Vector3) -> void:
	RealFx.flash(at, EL, 0.3, 2, 0.3)
	RealFx.card(at, EL, &"star", 1.2, 0.3, {"to": 0.3, "erode": Vector2(0.05, 0.6), "tin": 0.1, "tout": 0.6, "solid": 0.0})
	RealFx.card(at, EL, &"splat", 0.5, 0.4, {"to": 1.1, "tin": 0.0, "tout": 0.7, "distort": 0.07, "edge": 0.2})
	RealFx.embers(at, EL, {"count": 0.3, "life": 2.0, "radius": 0.3, "cone": PI, "lift": 0.9, "speed": Vector2(0.1, 0.6)})
	RealFx.light(at, EL, 1.8, 4.0, 0.35, RealCurves.PULSE, {"pri": 1})
