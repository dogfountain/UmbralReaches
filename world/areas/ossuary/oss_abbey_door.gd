extends Interactable
## The Charnel Abbey's charnel door (oss_abbey.gd, on the east gable): it does not open (the church is a closed shell), but it answers a
## hand, so the brightest building in the south says why it is lit and why it is shut (30 Nov, the world audit's MAP-8: "a church
## that big is the strongest pull on the map and pays nothing"). No class_name: loaded by path.


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func can_interact() -> bool:
	return true


func interact_text() -> String:
	return "[%s]  Try the charnel door" % Interactable.prompt_key()


func interact(_by: Node) -> void:
	if Travel.bosses_slain.has("bone_abbot"):
		Events.toast.emit("The charnel door is barred from within. The lamps burn on behind it, for a count no one keeps.")
	else:
		Events.toast.emit("The charnel door is barred from within. Behind it the Order's lamps burn, and someone is counting.")
