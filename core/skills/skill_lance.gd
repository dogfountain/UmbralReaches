class_name SkillLance
extends Skill
## Ember Lance: hold to charge, release to throw. Damage, blast and speed scale with charge;
## from half a charge the burst kindles the Marks it meets; a full charge bursts at its first body and flies on.
## Look (the real-FX redesign, 24 Nov): element EMBER, built by core/vfx/real/skills/lance_fx.gd (the held charge, the snap at full,
## the release, the ember trail, the solar blast and its scorch). Damage, timing and hit areas are this file and MagicBolt's.

const ELEMENT := RealPalette.EMBER


func _init() -> void:
	id = &"lance"
	title = "Ember Lance"
	blurb = "Hold to charge, release to throw. From half a charge its burst kindles Marks; a full charge pierces and hits hardest."
	action = &"skill_lance"
	cooldown = 1.0              # r30: was 1.4 + 4 Gloom; the heavy verb lost to a held bolt at everything
	gloom_cost = 0.0
	trigger = Trigger.CHARGE
	max_charge = 0.9
	color = Color("#FF7A4A")
	glyph = &"lance"
	school = &"ember"


const BLAST_MIN := 3.0      ## blast radius at a tap ...
const BLAST_MAX := 4.6      ## ... and at full charge (the aim circle reads these too)
const SPEED := Vector2(18.0, 30.0)   ## m/s at a tap .. at full charge (the progression's Lance reads these too)
## (23 Dec: 2.0 -> 1.0, and no kindling under half a charge) a tap a second between bolts did four times the held bolt and
## as much as a full charge, which asks you to stand slowed and open for it
const DMG_TAP := 1.0        ## damage at a tap ...
const DMG_FULL := 6.5       ## ... and at full charge (r30: was 4; ~3.4 dps on a 1.9 s cycle vs the held bolt's ~4.8 / 3.6 hot)
const KINDLE_AT := 0.5      ## the charge from which the burst kindles the Marks it meets (MagicBolt._kindle_marks)
const PYRE_MULT := 1.25        ## a full charge under the Oath of the Pyre (23 Dec: 1.5, with the faster charge three quarters more Lance, against an eighth more bolt from the Oath of the Lash)


## Burst radius a throw at charge `c` will have (the aim circle should read this, not the consts).
func blast_at(c: float) -> float:
	return lerpf(BLAST_MIN, BLAST_MAX, clampf(c, 0.0, 1.0))


func cast(book: SkillBook, charge: float) -> bool:
	var c := clampf(charge, 0.0, 1.0)
	var cfg := {
		"heavy": true,
		"dmg": lerpf(DMG_TAP, DMG_FULL, c) * spell_power(),        # (x power: WAN-14, 30 Nov)
		"power": spell_power(),
		"blast": lerpf(BLAST_MIN, BLAST_MAX, c),
		"speed": lerpf(SPEED.x, SPEED.y, c),
		"pierce": c >= 0.98,
		"kindle": c >= KINDLE_AT,
	}
	if book.player.fire_bolt(cfg) == null:
		return false
	book.player.kick(0.25 + c * 0.6)
	return true
