class_name AfflictFx
extends RefCounted
## Afflictions on foes (core/skills/afflict.gd), on the real-FX kit. The old effect was an emitter parented to each foe (made per
## afflicted foe); this is pooled plays re-issued by the manager's own 0.5 s tick, so nothing is allocated per foe.
##   BURN    EMBER: a lit spark of ignition, then every tick a few embers and a thread of hot smoke rising off the foe; when the
##           fire dies it leaves grey ash (GRAVE motes sinking, a pinch of dust): the creeping rot of what burned
##   CHILL   STORM/GRAVE: a frost crust on the ground under the foe that grows with each stack, pale mist at its feet, no light
##   FREEZE  the crust forms: a pale flash and chips of ice, a ring of cold air
##   SHATTER the Lance/Nova bonus: a flash, ice chips in every direction, pale streaks, a cold light and a shock
##   THAW    the ice lets go: a few chips and a puff of mist
## `at` is the foe's feet unless it says chest; `h` the foe's height (hp_bar_y). The kit's lights and decals are shared and
## capped (4 and 6): the effects here use the lowest priority and short lives.

const BURN := &"ember"
const COLD := &"storm"
const PALE := &"grave"


## Ignition: the first frame a foe catches.
static func burn_start(chest: Vector3) -> void:
	RealFx.flash(chest, BURN, 0.45, 2, 0.4)
	RealFx.sparks(chest, Vector3.UP, BURN, {"count": 0.45, "cone": 1.2, "speed": Vector2(1.5, 4.5), "life": 0.5, "gravity": Vector3(0.0, -3.0, 0.0)})
	RealFx.light(chest, BURN, 2.5, 4.0, 0.3, RealCurves.PULSE, {"pri": 0, "flicker": 0.4})
	burn_tick(chest)


## Every 0.5 s while the foe burns: embers off its body and a thread of hot smoke rising.
static func burn_tick(chest: Vector3) -> void:
	RealFx.embers(chest, BURN, {"count": 0.12, "life": 1.3, "speed": Vector2(0.2, 0.9), "cone": 1.3, "lift": 1.6, "radius": 0.3})
	RealFx.smoke(chest + Vector3.UP * 0.25, BURN, {"count": 0.1, "size": Vector2(0.18, 0.34), "life": 1.5, "up": Vector3.UP, "speed": Vector2(0.2, 0.7),
		"cone": 0.5, "radius": 0.22, "grow": 2.2, "lift": 0.9, "hot": 0.3})


## The fire dies: ash.
static func burn_end(chest: Vector3) -> void:
	RealFx.embers(chest, PALE, {"count": 0.2, "life": 1.6, "speed": Vector2(0.1, 0.4), "cone": 1.4, "lift": -0.25, "radius": 0.3})
	RealFx.smoke(chest, PALE, {"count": 0.08, "size": Vector2(0.2, 0.4), "life": 1.4, "up": Vector3.UP, "speed": Vector2(0.1, 0.4), "cone": 0.7,
		"radius": 0.2, "grow": 1.8, "lift": 0.35})


## One chill landed: `stacks` 1..3 grows the frost; the crust under the foe lasts as long as the chill does.
static func chill(feet: Vector3, stacks: int, secs: float) -> void:
	var k := float(clampi(stacks, 1, 3))
	RealFx.decal(feet, Vector3.UP, &"frost", 0.55 + 0.3 * k, secs + 0.6, PALE, 0.5)
	RealFx.sparks(feet + Vector3.UP * 0.9, Vector3.UP, COLD, {"count": 0.18, "cone": PI, "speed": Vector2(0.4, 1.4), "life": 0.4, "gravity": Vector3(0.0, -2.0, 0.0), "streak": 0.03})
	chill_mist(feet)


## Pale mist at the feet of a chilled foe (re-issued by the manager's tick).
static func chill_mist(feet: Vector3) -> void:
	RealFx.dust(feet, Vector3.UP, PALE, 0.5, 0.12, {"life": 1.2, "tint": Color(0.5, 0.58, 0.66, 0.35)})


## The third chill: the crust forms.
static func freeze(chest: Vector3, feet: Vector3) -> void:
	RealFx.flash(chest, PALE, 0.5, 3, 0.4)
	RealFx.debris(chest, Vector3.UP, PALE, {"count": 0.5, "cone": 1.4, "speed": Vector2(1.5, 4.0), "life": 0.9, "ground": feet.y + 0.03})
	RealFx.shock(feet + Vector3.UP * 0.1, Vector3.UP, COLD, 1.0, 0.3, 0.03)
	RealFx.sparks(chest, Vector3.UP, COLD, {"count": 0.35, "cone": PI, "speed": Vector2(2.0, 5.0), "life": 0.35, "gravity": Vector3(0.0, -4.0, 0.0)})


## The ice lets go.
static func thaw(chest: Vector3, feet: Vector3) -> void:
	RealFx.debris(chest, Vector3.UP, PALE, {"count": 0.3, "cone": 1.2, "speed": Vector2(1.0, 2.5), "life": 0.8, "ground": feet.y + 0.03})
	chill_mist(feet)


## The Lance or the Nova breaks a frozen foe (the SHATTER combo).
static func shatter(chest: Vector3, feet: Vector3) -> void:
	RealFx.flash(chest, COLD, 0.9, 3, 0.8)
	RealFx.light(chest, COLD, 4.0, 6.0, 0.3, RealCurves.PULSE, {"pri": 2})
	RealFx.shock(chest, Vector3.ZERO, COLD, 1.6, 0.26, 0.04)
	RealFx.debris(chest, Vector3.UP, PALE, {"count": 1.0, "cone": PI, "speed": Vector2(3.0, 8.0), "life": 1.0, "ground": feet.y + 0.03})
	RealFx.sparks(chest, Vector3.UP, COLD, {"count": 0.6, "cone": PI, "speed": Vector2(3.0, 8.0), "life": 0.6, "gravity": Vector3(0.0, -9.0, 0.0), "streak": 0.045, "ground": feet.y + 0.03})
	RealFx.dust(feet, Vector3.UP, PALE, 1.0, 0.3, {"life": 1.0})
