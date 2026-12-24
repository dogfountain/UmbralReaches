class_name AfflictFx
extends RefCounted
## Afflictions on foes (core/skills/afflict.gd), on the real-FX kit. The old effect was an emitter parented to each foe (made per
## afflicted foe); this is pooled plays re-issued by the manager's own 0.5 s tick, so nothing is allocated per foe.
##   BURN    EMBER: a burst of flame at ignition, then every tick a tongue of fire licking up the foe (a small cone of flowing
##           flame) with a few embers and a thread of smoke; when the fire dies it leaves grey ash sinking
##   CHILL   STORM/GRAVE: hoarfrost on the ground under the foe (the painted frost, ferns and needles of ice) that grows with each
##           stack, pale mist at its feet, no light
##   FREEZE  the crust forms: a pale starburst, slivers of ice, a ring of cold run out over the ground
##   SHATTER the Lance/Nova bonus: a starburst, slivers of ice in every direction (real shards, lit), a cold light and a shock
##   THAW    the ice lets go: a few slivers and a puff of mist
## `at` is the foe's feet unless it says chest; `foe` the one it burns on: the fire rides it, and is as tall as it is (hp_bar_y). The kit's lights and decals are shared and
## capped (4 and 6): the effects here use the lowest priority and short lives.

const BURN := &"ember"
const COLD := &"storm"
const PALE := &"grave"


const ICE := {"mesh": &"shard", "tint": Color(0.5, 0.62, 0.72), "rough": 0.15, "metal": 0.3, "glow": Color(0.5, 0.9, 1.6)}


## A tongue of fire licking up a burning foe.
## A lick of fire up a body (also the Ember Scar: core/world/night_life/vfx_library.gd).
static func lick(chest: Vector3, k: float, foe: Node3D = null) -> void:
	var h := _size(foe)
	RealFx.pillar(chest - Vector3.UP * 0.6 * h, BURN, &"fire", 0.42 * h, 0.1 * h, 1.7 * k * h, 0.65, {"follow": foe, "body": 0.14, "tile": Vector2(2.0, 0.7), "scroll": Vector2(0.1, -1.8),
		"erode": Vector2(0.1, 0.55), "taper": 0.35, "fade": Vector3(0.15, 0.5, 0.0), "tin": 0.15, "tout": 0.5, "distort": 0.14, "edge": 0.14, "fresnel": 0.0,
		"depth": 0.6, "twist": 1.0, "soft": 0.05})            # (soft: the flame is ON the body)


## A foe's height against a man's (1.9 m): a mite's fire is knee-high, a great one's climbs it.
static func _size(foe: Node3D) -> float:
	return clampf(float(foe.get("hp_bar_y")) / 1.9, 0.25, 2.4) if foe != null and "hp_bar_y" in foe else 1.0


## Ignition: the first frame a foe catches.
static func burn_start(chest: Vector3, foe: Node3D = null) -> void:
	var h := _size(foe)
	RealFx.flash(chest, BURN, 0.2, 2, 0.4)
	RealFx.card(chest, BURN, &"star", 0.5 * h, 0.2, {"follow": foe, "to": 1.2 * h, "erode": Vector2(0.04, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0})
	RealFx.light(chest, BURN, 2.5, 4.0, 0.3, RealCurves.PULSE, {"pri": 0, "flicker": 0.4, "follow": foe})
	lick(chest, 1.3, foe)
	burn_tick(chest, foe)


## Every 0.5 s while the foe burns: a tongue of fire and embers off its body (no smoke: at night it was a black clump over the fire).
static func burn_tick(chest: Vector3, foe: Node3D = null) -> void:
	lick(chest, 1.0, foe)
	if foe != null:                  # (a body on fire lit nothing round it after its first third of a second)
		RealFx.light(chest, BURN, 1.3, 3.2 + 1.2 * _size(foe), 0.8, RealCurves.HOLD, {"pri": 0, "flicker": 0.35, "follow": foe, "renew": true})
	RealFx.embers(chest, BURN, {"count": 0.08, "life": 1.3, "speed": Vector2(0.2, 0.9), "cone": 1.3, "lift": 1.6, "radius": 0.3 * _size(foe)})


## The fire dies: ash.
static func burn_end(chest: Vector3) -> void:
	RealFx.embers(chest, PALE, {"count": 0.2, "life": 1.6, "speed": Vector2(0.1, 0.4), "cone": 1.4, "lift": -0.25, "radius": 0.3})


## One chill landed: `stacks` 1..3 grows the frost; the crust under the foe lasts as long as the chill does.
static func chill(feet: Vector3, stacks: int, secs: float) -> void:
	var k := float(clampi(stacks, 1, 3))
	RealFx.decal(feet, Vector3.UP, &"frost", 0.6 + 0.35 * k, secs + 0.6, COLD, 0.35, {"hue": Color(0.8, 0.9, 1.0), "cool": 2.0})
	chill_mist(feet)


## Pale mist at the feet of a chilled foe (re-issued by the manager's tick).
static func chill_mist(feet: Vector3) -> void:
	RealFx.dust(feet, Vector3.UP, PALE, 0.5, 0.1, {"life": 1.2, "tint": Color(0.5, 0.58, 0.66, 0.3)})


## The third chill: the crust forms.
static func freeze(chest: Vector3, feet: Vector3) -> void:
	RealFx.flash(chest, PALE, 0.12, 2, 0.4)
	RealFx.card(chest, COLD, &"star", 0.6, 0.24, {"to": 1.5, "erode": Vector2(0.04, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.6})      # (at full heat it was a white ball)
	RealFx.ring(feet, Vector3.UP, COLD, &"wisp", 0.2, 1.3, 0.4, {"body": 0.1, "width": 0.5, "tile": Vector2(4.0, 0.6), "tin": 0.0, "tout": 0.6, "energy": 0.6, "edge": 0.25})
	var o := ICE.duplicate()
	o.merge({"count": 0.4, "cone": 1.4, "speed": Vector2(1.5, 4.0), "life": 0.9, "ground": feet.y + 0.03, "size": Vector2(0.06, 0.14)})
	RealFx.debris(chest, Vector3.UP, COLD, o)


## The ice lets go.
static func thaw(chest: Vector3, feet: Vector3) -> void:
	var o := ICE.duplicate()
	o.merge({"count": 0.3, "cone": 1.2, "speed": Vector2(1.0, 2.5), "life": 0.8, "ground": feet.y + 0.03, "size": Vector2(0.05, 0.12)})
	RealFx.debris(chest, Vector3.UP, COLD, o)
	chill_mist(feet)


## The Lance or the Nova breaks a frozen foe (the SHATTER combo).
static func shatter(chest: Vector3, feet: Vector3) -> void:
	RealFx.flash(chest, COLD, 0.2, 3, 0.8)
	RealFx.card(chest, COLD, &"star", 1.0, 0.26, {"to": 2.6, "erode": Vector2(0.04, 0.6), "tin": 0.0, "tout": 0.7, "solid": 0.0, "energy": 0.7})
	RealFx.light(chest, COLD, 4.0, 6.0, 0.3, RealCurves.PULSE, {"pri": 2})
	RealFx.shock(chest, Vector3.ZERO, COLD, 1.6, 0.26, 0.04)
	var o := ICE.duplicate()
	o.merge({"count": 1.0, "cone": PI, "speed": Vector2(3.0, 8.5), "life": 1.2, "ground": feet.y + 0.03, "size": Vector2(0.08, 0.24)})
	RealFx.debris(chest, Vector3.UP, COLD, o)
	RealFx.ring(feet, Vector3.UP, COLD, &"wisp", 0.3, 1.8, 0.45, {"body": 0.1, "width": 0.5, "tile": Vector2(4.0, 0.6), "tin": 0.0, "tout": 0.6, "energy": 0.6, "edge": 0.25})
	RealFx.dust(feet, Vector3.UP, PALE, 1.0, 0.2, {"life": 1.0, "tint": Color(0.5, 0.58, 0.66, 0.3)})
