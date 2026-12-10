class_name TetherFx
extends RefCounted
## Rift Tether (core/skills/skill_tether.gd, tether_chain.gd, tether_drag.gd) on the real-FX kit. A bond of rift-teal light on a
## real chain (the links and the filament are tether_chain.gd's): its shapes are the BITE (a starburst where the hook lands), the
## RING run out over the ground where the hauled foe is set down, and the SEAL that pins an anchored foe.
##   muzzle   a small starburst at the staff head, a light
##   head     a small core on the chain's tip every 0.04 s while it flies
##   hook     the bite: a starburst, a shock of air, a few streaks thrown back along the chain, a light of 3.5
##   strain   a few sparks off the hook while the chain is taut (more the faster it is hauled)
##   drag     pale dust off the floor behind the hauled foe
##   arrive   the foe lands: a ring of teal run out over the ground, dust, a small flash
##   reel     rank III: the Marks burst: a starburst, a ring of arcs to REEL_R, a light, a crack that glows
##   anchor   a seal burning on the stone under the pinned foe for as long as it holds
##   dissolve embers shed along the links for a second as it lets go; a miss on stone snaps with chips and a soot mark
## Gameplay is the caller's; this is only what is seen. The element is one HDR teal palette, made once.

const TEAL := Color(0.45, 2.4, 2.1)

static var _pal: Dictionary


## The one palette (RealPalette.custom, dark smoke and dust tinted toward the chain), made on the first call.
static func el() -> Dictionary:
	if _pal.is_empty():
		_pal = RealPalette.custom(TEAL)
		_pal["smoke"] = Color(0.03, 0.05, 0.05, 0.9)
		_pal["dust"] = Color(0.18, 0.21, 0.2, 0.55)
		_pal["light"] = Color("#5FE3D0")
		_pal["decal_glow"] = Color(0.4, 1.9, 1.7)
	return _pal


static func _star(at: Vector3, size: float, life := 0.22) -> void:
	RealFx.card(at, el(), &"star", size * 0.5, life, {"to": size, "erode": Vector2(0.02, 0.5), "tin": 0.0, "tout": 0.7, "flash": 1.0, "soft": 0.06})


static func _ground_ring(at: Vector3, radius: float, life: float, look := &"wisp") -> void:
	RealFx.ring(at, Vector3.UP, el(), look, radius * 0.2, radius, life, {"body": 0.14 if look == &"wisp" else 0.0, "width": 0.55, "tile": Vector2(5.0, 0.6),
		"scroll": Vector2(0.0, -1.4), "tin": 0.0, "tout": 0.6, "distort": 0.08, "edge": 0.2, "depth": 0.5})


static func muzzle(from: Vector3, _dir: Vector3) -> void:
	var e := el()
	_star(from, 0.8, 0.16)
	RealFx.light(from, e, 2.5, 5.0, 0.18, RealCurves.PULSE, {"pri": 3})


## The chain's tip while it flies.
static func head(at: Vector3) -> void:
	RealFx.core(at, el(), 0.16, 0.1, RealCurves.PULSE, 1.7, 0.0)


## The bite at the hook. `back` points from the hook toward the wanderer (the way the streaks are thrown).
static func hook(at: Vector3, back: Vector3) -> void:
	var e := el()
	RealFx.flash(at, e, 0.4, 3, 0.6)
	_star(at, 1.6)
	RealFx.shock(at, back, e, 0.8, 0.3, 0.05)
	RealFx.sparks(at, back, e, {"count": 0.18, "cone": 0.7, "speed": Vector2(3.0, 8.0), "life": 0.4, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045})
	RealFx.light(at, e, 3.5, 5.0, 0.25, RealCurves.PULSE, {"pri": 2})


## A missed throw biting stone (or air): the head snaps; on stone chips fly and a thin soot mark stays.
static func snap(at: Vector3, back: Vector3, stone: bool) -> void:
	var e := el()
	_star(at, 0.9, 0.18)
	RealFx.sparks(at, back, e, {"count": 0.12, "cone": 0.9, "speed": Vector2(2.0, 6.0), "life": 0.35, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.04})
	if stone:
		RealFx.debris(at, back, e, {"count": 0.3, "speed": Vector2(1.5, 4.0)})
		RealFx.decal(at, back, &"scorch", 0.35, 4.0, e, 0.8)


## Sparks off the hook while the chain is taut. `k` 0..1: how hard it is straining.
static func strain(at: Vector3, back: Vector3, k: float) -> void:
	RealFx.sparks(at, back, el(), {"count": 0.05 + 0.12 * k, "cone": 0.6, "speed": Vector2(1.5, 4.0), "life": 0.3, "gravity": Vector3(0.0, -8.0, 0.0), "streak": 0.04, "energy": 1.4 + k})


## Dust off the floor behind a hauled foe (called every 0.2 s from the haul): only while it is low over the ground.
static func drag(at: Vector3) -> void:
	var g := RealFx.ground(at, -10000.0)
	if g < -9000.0 or at.y - g > 1.6:
		return
	RealFx.dust(Vector3(at.x, g, at.z), Vector3.UP, el(), 0.8, 0.25, {"life": 0.9, "ground": g})


static func arrive(at: Vector3) -> void:
	var e := el()
	RealFx.flash(at + Vector3.UP * 0.2, e, 0.4, 2, 0.3)
	_ground_ring(at, 1.5, 0.4)
	RealFx.dust(at, Vector3.UP, e, 0.7, 0.5, {"life": 1.1, "ground": at.y + 0.03})
	RealFx.light(at + Vector3.UP * 0.4, e, 2.0, 4.0, 0.2, RealCurves.PULSE, {"pri": 1})


## Rank III Reel: the Marks burst on arrival, within `radius`.
static func reel(at: Vector3, radius: float) -> void:
	var e := el()
	var chest := at + Vector3.UP
	RealFx.flash(chest, e, radius * 0.25, 3, 0.7)
	_star(chest, radius * 1.2, 0.26)
	RealFx.light(chest, e, 4.0, radius * 2.5, 0.35, RealCurves.PULSE, {"pri": 2})
	_ground_ring(at, radius * 1.02, 0.45, &"arc")
	_ground_ring(at, radius * 0.9, 0.5)
	RealFx.sparks(at + Vector3.UP * 0.2, Vector3.UP, e, {"count": 0.14, "ring": radius * 0.1, "ring_out": radius * 2.0, "cone": 1.3, "speed": Vector2(0.5, 2.5),
		"life": 0.45, "ground": at.y + 0.03, "streak": 0.045, "gravity": Vector3(0.0, -10.0, 0.0), "drag": 0.5})
	RealFx.decal(at, Vector3.UP, &"crack", minf(radius, 2.6), 5.0, e, 1.0)


## A boss hauls the wanderer along the chain: a dust skirt where she stood and a smear of teal strung along the way.
static func haul(from: Vector3, to: Vector3) -> void:
	var e := el()
	RealFx.dust(from, Vector3.UP, e, 0.9, 0.6, {"life": 1.1})
	RealFx.strip(from + Vector3.UP, to + Vector3.UP, e, &"streak", 0.9, 0.35, {"scroll": Vector2(0.0, -3.0), "fade": Vector3(0.1, 0.1, 0.4), "tin": 0.1, "tout": 0.6})
	arrive(to)


## Rank-less variant: the landing shock of the Haul (everything within `radius` thrown back).
static func haul_shock(at: Vector3, radius: float) -> void:
	var e := el()
	RealFx.flash(at + Vector3.UP * 0.5, e, 0.5, 3, 0.5)
	RealFx.shock(at + Vector3.UP * 0.1, Vector3.UP, e, radius, 0.4, 0.06)
	_ground_ring(at, radius, 0.45)
	RealFx.debris(at + Vector3.UP * 0.2, Vector3.UP, e, {"count": 0.4, "speed": Vector2(2.0, 6.0), "ground": at.y + 0.03})
	RealFx.light(at + Vector3.UP * 0.5, e, 3.0, radius * 2.0, 0.3, RealCurves.PULSE, {"pri": 2})


## The Anchor pin (foe held where it stands for `secs`): a seal burning teal on the stone under it, turning, for as long as it holds.
static func anchor(at: Vector3, secs: float) -> void:
	var e := el()
	RealFx.decal(at, Vector3.UP, &"sigil_umbral", 1.2, secs, e, 1.0, {"cool": 0.0, "spin": -0.6})
	_ground_ring(at, 1.2, 0.4)


## A foe on the line marked by the Ferryman's Hook.
static func mark(at: Vector3) -> void:
	_star(at, 0.8, 0.2)


## The chain lets go: embers shed along its links for a second. `pts` are up to three points on the chain.
static func dissolve(pts: Array) -> void:
	var e := el()
	for p: Vector3 in pts:
		RealFx.embers(p, e, {"count": 0.08, "life": 1.1, "radius": 0.15, "cone": PI, "lift": 0.5, "speed": Vector2(0.1, 0.5)})
