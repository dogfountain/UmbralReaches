class_name SkillBolt
extends Skill
## Rift Bolt: the spammable primary. Each hit leaves an Umbral Mark that Nova detonates.
## Look (the real-FX redesign, 24 Nov): element UMBRAL, built by core/vfx/real/skills/bolt_fx.gd (muzzle, ember trail, impact; the
## Rift Lash is the big one). Damage, timing and hit areas are this file and MagicBolt's, unchanged.

const ELEMENT := RealPalette.UMBRAL


func _init() -> void:
	id = &"bolt"
	title = "Rift Bolt"
	blurb = "Fast bolt, marks what it hits. Every 3rd shot in a chain is a Rift Lash: big blast, 2 Marks."
	action = &"skill_bolt"
	cooldown = 0.28
	trigger = Trigger.HOLD_REPEAT
	color = Color("#A98BFF")
	glyph = &"bolt"


const CHAIN_WINDOW := 0.9     ## seconds between shots that still count as one chain
## The bolt and the Lash, once: the progression's Bolt (core/life/progression/skills/bolt.gd) builds on these (it carried a copy)
const SHOT := {"dmg": 1.0, "blast": 1.8, "speed": 34.0, "marks": 1}
const LASH := {"dmg": 2.0, "blast": 3.2, "speed": 38.0, "marks": 2, "empower": true}
var _chain := 0
var _last := -10.0


## Game seconds (the wanderer's physics clock: slowed with the world) for the chain window (WAN-19, 30 Nov: it was the
## wall clock, so a slow-motion beat ate the window). The Kindling's bolt keeps its own clock for its own window.
static func _clock(book: SkillBook) -> float:
	if book != null and book.player != null:
		return book.player.now()
	return Time.get_ticks_msec() * 0.001


## Where the chain stands: two pips fill, the third is the Lash (the slot lights when it is next).
func pips(book: SkillBook) -> Vector2i:
	var now := _clock(book)
	if now - _last > CHAIN_WINDOW:
		return Vector2i(0, 3)
	return Vector2i(_chain % 3, 3)


func primed(book: SkillBook) -> bool:
	if book.player and book.player.get("_riposte_ready") == true:
		return true
	var now := _clock(book)
	return now - _last <= CHAIN_WINDOW and _chain % 3 == 2


func cast(book: SkillBook, _charge: float) -> bool:
	var now := _clock(book)
	var n := _chain + 1 if now - _last <= CHAIN_WINDOW else 1
	var lash := book.player._riposte_ready or n % 3 == 0
	var cfg: Dictionary = (LASH if lash else SHOT).duplicate()
	var power := spell_power()
	cfg.dmg = float(cfg.dmg) * power
	cfg.power = power
	var thorn := String(Travel.relics.get("thorn", ""))
	if thorn != "":
		cfg["thorn"] = thorn
	if book.player.fire_bolt(cfg) == null:
		return false                              # no bolt to be had: the riposte and the chain wait for the next press
	_chain = n
	_last = now
	book.player.consume_riposte()
	if lash:
		book.player.kick(0.25)
	return true
