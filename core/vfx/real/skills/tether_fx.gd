class_name TetherFx
extends RefCounted
## Rift Tether (core/skills/skill_tether.gd, tether_chain.gd, tether_drag.gd), rebuilt on the real-FX kit. A bond of rift-teal
## light on a real chain: it flies out with a hot head, bites with a flash and a spray, hangs with weight and sags until it goes
## taut, spits sparks where it strains, drags dust off the floor behind what it hauls, and sheds embers as it lets go.
##   muzzle   a 2-frame flash and a few streaks down the line at the staff head, a light
##   head     a small core on the chain's tip every 0.04 s while it flies (the chain's own links and filament are the body)
##   hook     the bite: a flash, a shock of air, streaks thrown back along the chain, a wisp, a light of 3.5
##   strain   sparks off the hook while the chain is taut (more the faster it is hauled)
##   drag     pale dust off the floor behind the hauled foe
##   arrive   the foe lands: a ground shock, dust skirt, streaks up, a small flash
##   reel     rank III: the Marks burst: a flash, a ground shock to REEL_R, a ring of streaks, a light, a crack that glows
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


static func muzzle(from: Vector3, dir: Vector3) -> void:
	var e := el()
	RealFx.flash(from, e, 0.3, 2, 0.4)
	RealFx.sparks(from, dir, e, {"count": 0.5, "cone": 0.3, "speed": Vector2(4.0, 9.0), "life": 0.3, "streak": 0.05, "gravity": Vector3.ZERO, "drag": 0.5})
	RealFx.light(from, e, 2.5, 5.0, 0.18, RealCurves.PULSE, {"pri": 3})


## The chain's tip while it flies.
static func head(at: Vector3) -> void:
	RealFx.core(at, el(), 0.16, 0.1, RealCurves.PULSE, 1.7, 0.0)


## The bite at the hook. `back` points from the hook toward the wanderer (the way the streaks are thrown).
static func hook(at: Vector3, back: Vector3) -> void:
	var e := el()
	RealFx.flash(at, e, 0.5, 3, 0.6)
	RealFx.shock(at, back, e, 0.8, 0.3, 0.05)
	RealFx.sparks(at, back, e, {"count": 0.8, "cone": 0.7, "speed": Vector2(3.0, 8.0), "life": 0.5, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045})
	RealFx.smoke(at, e, {"count": 0.15, "size": Vector2(0.3, 0.6), "life": 0.9, "radius": 0.15, "speed": Vector2(0.2, 0.8), "lift": 0.2, "grow": 1.4, "hot": 0.25})
	RealFx.light(at, e, 3.5, 5.0, 0.25, RealCurves.PULSE, {"pri": 2})


## A missed throw biting stone (or air): the head snaps; on stone chips fly and a thin soot mark stays.
static func snap(at: Vector3, back: Vector3, stone: bool) -> void:
	var e := el()
	RealFx.flash(at, e, 0.3, 2, 0.4)
	RealFx.sparks(at, back, e, {"count": 0.5, "cone": 0.9, "speed": Vector2(2.0, 6.0), "life": 0.45, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.04})
	if stone:
		RealFx.debris(at, back, e, {"count": 0.3, "speed": Vector2(1.5, 4.0)})
		RealFx.decal(at, back, &"scorch", 0.35, 4.0, e, 0.8)


## Sparks off the hook while the chain is taut. `k` 0..1: how hard it is straining.
static func strain(at: Vector3, back: Vector3, k: float) -> void:
	RealFx.sparks(at, back, el(), {"count": 0.1 + 0.25 * k, "cone": 0.6, "speed": Vector2(1.5, 4.0), "life": 0.3, "gravity": Vector3(0.0, -8.0, 0.0), "streak": 0.04, "energy": 1.4 + k})


## Dust off the floor behind a hauled foe (called every 0.2 s from the haul): only while it is low over the ground.
static func drag(at: Vector3) -> void:
	var g := RealFx.ground(at, -10000.0)
	if g < -9000.0 or at.y - g > 1.6:
		return
	var p := Vector3(at.x, g, at.z)
	RealFx.dust(p, Vector3.UP, el(), 0.8, 0.3, {"life": 0.9, "ground": g})


static func arrive(at: Vector3) -> void:
	var e := el()
	var floor_y := at.y + 0.03
	RealFx.flash(at + Vector3.UP * 0.2, e, 0.5, 2, 0.3)
	RealFx.shock(at + Vector3.UP * 0.08, Vector3.UP, e, 1.1, 0.35, 0.05)
	RealFx.dust(at, Vector3.UP, e, 0.7, 0.8, {"life": 1.1, "ground": floor_y})
	RealFx.sparks(at + Vector3.UP * 0.2, Vector3.UP, e, {"count": 0.5, "cone": 1.2, "speed": Vector2(1.5, 4.5), "life": 0.5, "ground": floor_y, "gravity": Vector3(0.0, -9.0, 0.0)})
	RealFx.light(at + Vector3.UP * 0.4, e, 2.0, 4.0, 0.2, RealCurves.PULSE, {"pri": 1})


## Rank III Reel: the Marks burst on arrival, within `radius`.
static func reel(at: Vector3, radius: float) -> void:
	var e := el()
	var floor_y := at.y + 0.03
	var chest := at + Vector3.UP
	RealFx.flash(chest, e, radius * 0.3, 3, 0.7)
	RealFx.core(chest, e, radius * 0.2, 0.28, RealCurves.PULSE, 1.7, 0.3)
	RealFx.light(chest, e, 4.0, radius * 2.5, 0.35, RealCurves.PULSE, {"pri": 2})
	RealFx.shock(at + Vector3.UP * 0.08, Vector3.UP, e, radius * 1.1, 0.45, 0.06)
	RealFx.sparks(at + Vector3.UP * 0.2, Vector3.UP, e, {"count": 1.0, "ring": radius * 0.1, "ring_out": radius * 2.0, "cone": 1.3, "speed": Vector2(0.5, 2.5),
		"life": 0.8, "ground": floor_y, "streak": 0.045, "gravity": Vector3(0.0, -10.0, 0.0), "drag": 0.5})
	RealFx.dust(at, Vector3.UP, e, radius * 0.4, 0.8, {"life": 1.2, "ground": floor_y})
	RealFx.decal(at, Vector3.UP, &"crack", radius, 5.0, e, 1.0)


## A boss hauls the wanderer along the chain: a dust skirt where she stood and motes strung along the way.
static func haul(from: Vector3, to: Vector3) -> void:
	var e := el()
	RealFx.dust(from, Vector3.UP, e, 0.9, 0.7, {"life": 1.1})
	RealFx.sparks(from + Vector3.UP, (to - from).normalized(), e, {"count": 0.5, "cone": 0.35, "speed": Vector2(4.0, 9.0), "life": 0.3, "streak": 0.06, "gravity": Vector3.ZERO, "drag": 0.5})
	var mid := (from + to) * 0.5 + Vector3.UP
	RealFx.embers(mid, e, {"count": 0.2, "life": 1.2, "radius": maxf(from.distance_to(to) * 0.3, 0.5), "cone": PI, "lift": 0.3, "speed": Vector2(0.05, 0.4)})
	arrive(to)


## Rank-less variant: the landing shock of the Haul (everything within `radius` thrown back).
static func haul_shock(at: Vector3, radius: float) -> void:
	var e := el()
	var floor_y := at.y + 0.03
	RealFx.flash(at + Vector3.UP * 0.5, e, 0.7, 3, 0.5)
	RealFx.shock(at + Vector3.UP * 0.1, Vector3.UP, e, radius, 0.4, 0.06)
	RealFx.dust(at, Vector3.UP, e, radius * 0.5, 0.9, {"life": 1.2, "ground": floor_y})
	RealFx.debris(at + Vector3.UP * 0.2, Vector3.UP, e, {"count": 0.4, "speed": Vector2(2.0, 6.0), "ground": floor_y})
	RealFx.light(at + Vector3.UP * 0.5, e, 3.0, radius * 2.0, 0.3, RealCurves.PULSE, {"pri": 2})


## The Anchor pin (foe held where it stands for `secs`): a crack of teal light in the stone and motes standing on its ring.
static func anchor(at: Vector3, secs: float) -> void:
	var e := el()
	RealFx.decal(at, Vector3.UP, &"crack", 1.0, secs, e, 0.9)
	RealFx.embers(at + Vector3.UP * 0.1, e, {"count": 0.5, "ring": 0.9, "life": minf(secs, 2.4), "lift": 0.6, "speed": Vector2(0.1, 0.4), "cone": 0.5})


## A foe on the line marked by the Ferryman's Hook.
static func mark(at: Vector3) -> void:
	var e := el()
	RealFx.flash(at, e, 0.3, 2, 0.3)
	RealFx.sparks(at, Vector3.UP, e, {"count": 0.3, "cone": PI, "speed": Vector2(1.5, 3.5), "life": 0.35, "gravity": Vector3(0.0, -6.0, 0.0)})


## The chain lets go: embers shed along its links for a second. `pts` are up to three points on the chain.
static func dissolve(pts: Array) -> void:
	var e := el()
	for p: Vector3 in pts:
		RealFx.embers(p, e, {"count": 0.12, "life": 1.1, "radius": 0.15, "cone": PI, "lift": 0.5, "speed": Vector2(0.1, 0.5)})
