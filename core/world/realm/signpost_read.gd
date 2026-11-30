extends Interactable
## A way-post's reading (signposts.gd): where each of its ways leads, in words (30 Nov, the world audit's MAP-3: the arms
## pointed down every way and named none). One line an arm: the next place along the way, the wind it lies in, the paces to it,
## and the place at the way's end when that is another. No class_name: loaded by path.

var lines := PackedStringArray()


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func can_interact() -> bool:
	return not lines.is_empty()


func interact_text() -> String:
	return "[%s]  Read the way-post" % Interactable.prompt_key()


func interact(_by: Node) -> void:
	Events.toast.emit("The way-post reads:\n" + "\n".join(lines))
