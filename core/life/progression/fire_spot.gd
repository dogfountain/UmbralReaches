extends Interactable
## The one prompt at a kindled brazier (progression): "Claim the fire · Kindling" when the fire is not yet the
## wanderer's checkpoint (the press makes it the one the fire takes you back to, then opens the Kindling), "Tend the
## fire · Kindling" once it is. (30 Nov, SYS-9: it said "Rest", beside "Rested" (home's buff), rested XP and "camp":
## four things, one word. The checkpoint is "claimed" now; Rested and camp keep theirs.) The brazier itself only speaks while unlit ("Kindle the brazier"). Relics swap in the
## satchel (sheets 117, 118). Held, the same prompt makes camp (camp_spot.gd; SYS-9, 30 Nov: one prompt, two actions).

const CampSpot := preload("res://core/world/camp_spot.gd")

var brazier: Node3D


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func can_interact() -> bool:
	return brazier is Brazier and (brazier as Brazier).lit


func interact_text() -> String:
	var rest := brazier is Brazier and not (brazier as Brazier).is_checkpoint()
	return "[%s]  %s  ·  Kindling" % [Interactable.prompt_key(), "Claim the fire" if rest else "Tend the fire"]


func can_alt() -> bool:
	return CampSpot.can_camp(brazier)


func alt_text() -> String:
	return CampSpot.text()


func alt_interact(by: Node) -> void:
	CampSpot.begin(brazier, by)


func interact_feel() -> StringName:
	return &"cast"


func interact(by: Node) -> void:
	if brazier is Brazier and not (brazier as Brazier).is_checkpoint():
		(brazier as Brazier).remember(by)       # claiming it moves the checkpoint (sheet 117)
	var g := get_tree().get_first_node_in_group("growth")
	if g:
		g.call("open_menu", true)
