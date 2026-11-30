class_name SkillStep
extends Skill
## Rift Step: a true teleport ~7.5 m in the move direction (camera forward with no input).
## A tear opens where you were and where you arrive; strikes, spit and a shade's touch pass
## through you for a moment, and any enemy on the line between takes an Umbral Mark.


func _init() -> void:
	id = &"step"
	title = "Rift Step"
	blurb = "Teleport ~7.5 m. Briefly untouchable. Marks everything on the line."
	action = &"skill_step"
	cooldown = 2.1
	color = Color("#7FA8FF")
	glyph = &"step"


## (30 Nov, WAN-3) The Open Door, the Step-Weaver, the Forty-First Stone, Quickened Flame, Edda's Ferrule and a girdle took
## the Step's 2.1 s down to 0.57-0.69 s, inside its own untouchable window (0.35 s, 0.6 at rank II, +0.1 Slip the Hand):
## chained, he was untouchable and unseen for as long as he liked, and the Door mended 3 a step. The window now always
## closes, and stays closed for this long, before the next tear can open.
const OPEN_GAP := 0.35


func min_recovery(book: SkillBook) -> float:
	return (float(book.player.step_evade) if book != null and book.player != null else 0.35) + OPEN_GAP


func can_cast(book: SkillBook) -> String:
	return "" if book.player.can_shadowstep() else "busy"


func cast(book: SkillBook, _charge: float) -> bool:
	return book.player.shadowstep()
