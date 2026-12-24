extends SkillWard
## Lantern Ward with the Kindling's ranks (progression system).
##   I   Long Wick: burns 3 s longer (and Corvin's Lamp-Glass adds 2), and its flame pulses every
##       2 s, throwing foes back off its edge (WardAura.pulse).
##   II  Close Watch: recovers in 17 s (the runtime sets cooldown); in its light your other spells
##       recover 30% faster (WardAura.kindred -> SkillBook.boost_until).
##   III Mirror Flame: spit reaching the light is turned on the nearest spitter.
## Rite of the Thorn Heart: Bramble Ward roots what crosses it.
## Every second it is made to burn longer counts (glass, affix, charms, Edda's Hands, the night-ward), and it is always dark
## GAP s before the next: its recovery waits for the burn. (The burn was cut to fit the recovery, so haste shortened the
## Ward and cancelled every "burns longer" line, and enough of it left a Ward that never went out.)

const DB := preload("res://core/life/progression/upgrade_db.gd")
const WardAura := preload("res://core/life/progression/fx/ward_aura.gd")
const WardRite := preload("res://core/life/progression/fx/ward_rite.gd")
const GAP := 4.0


## Seconds it burns past LanternWard.LIFE at rank `r` under the modifiers `m`.
static func burn_more(r: int, m: Dictionary) -> float:
	return (3.0 if r >= 1 else 0.0) + float(m.get("ward_life", 0.0))


## The least it takes to come back: its own burn and GAP.
static func floor_s(r: int, m: Dictionary) -> float:
	return LanternWard.LIFE + burn_more(r, m) + GAP


func min_recovery(_book: SkillBook) -> float:
	return floor_s(int(DB.get_mod("ward", 0)), DB.live)


func cast(book: SkillBook, _charge: float) -> bool:
	var w := LanternWard.plant(book.player)
	if w == null:
		return false
	var r := int(DB.get_mod("ward", 0))
	var extra := burn_more(r, DB.live)
	if extra > 0.0:
		w.set("_t", -extra)          # LanternWard counts _t up to LIFE: starting below 0 burns longer
	var a := WardAura.new()
	a.pulse = r >= 1
	a.kindred = r >= 2
	a.mirror = r >= 3
	a.bramble = bool(DB.get_mod("bramble", false))
	a.book = book
	a.life = LanternWard.LIFE + extra
	if a.pulse or a.kindred or a.mirror or a.bramble:
		w.add_child(a)
	else:
		a.free()
	# r36 Kin-Caller's Lamp: Hearth mends you in its light (and burns shorter); Cinder burns its edge
	var v := Reliquary.variant("kin")
	if v != &"":
		var rite := WardRite.new()
		rite.mode = v
		rite.player = book.player
		rite.power = float(DB.get_mod("power", 1.0))
		w.add_child(rite)
		if v == &"hearth":
			w.set("_t", float(w.get("_t")) + WardRite.HEARTH_SHORT)
	return true
