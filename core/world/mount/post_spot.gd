extends Interactable
## The rail of a hitching post as something to use: "Tend the stable". Opens the stable panel (ui/horse_panel.gd) for the
## breed kept at this post: care (feed, groom), tack, saddlebags and the courier board. Always available; a horse not yet bought
## shows what it is and what it costs. Load by path (no class_name).
## A rail with `breed` ANY (Lastlight's stable, 30 Nov) tends the horse you ride or last rode, whichever breed it is.

const HorsePanel := preload("res://ui/horse_panel.gd")
const Horse := preload("res://core/world/mount/horse.gd")
const ANY := "*"

var breed := ""


## The breed this rail opens the panel for: its own, or (ANY) the horse you ride or last rode, if it is yours ("" none).
func tended() -> String:
	if breed != ANY:
		return breed
	var st := Horse.state()
	var b := String(st.get("ride", ""))
	return b if b != "" and (st.owned as Array).has(b) else ""


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func interact_reach() -> float:
	return 1.8


func can_interact() -> bool:
	return tended() != ""


func interact_text() -> String:
	return "[%s]  Tend the stable" % Interactable.prompt_key() if breed != ANY else "[%s]  Tend your horse" % Interactable.prompt_key()


func interact_feel() -> StringName:
	return &"use"


func interact(_by: Node) -> void:
	var p := get_tree().get_first_node_in_group(&"horse_panel") as HorsePanel
	if p != null:
		p.open_for(tended())
