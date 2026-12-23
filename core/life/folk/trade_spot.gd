extends Interactable
## Something to buy from a nameless trader (30 Nov, NPC-7: the crowd's traders called their goods and waved the wanderer
## over, and the peddlers on the roads carried packs, but nothing could be had from any of them). A child of the person: the
## crowd's stall-keepers (folk_stage.gd) and the roads' peddlers (wayfarers.gd). [E] opens the merchant's shop (ui/shop.gd,
## through the story director: the world pauses while it is open), in the person's own voice; the goods are
## village_shop.gd's `who` rows. Load by path (no class_name).

const Shop := preload("res://core/life/village/village_shop.gd")

var who := ""                         ## village_shop.gd MERCHANTS / GOODS id
var npc: Node3D                       ## whose voice the shop speaks in (Voice.for_node reads its `voice`)
var open := true                      ## false while a stall-keeper is away from his counter (folk_stage.gd _trade_step): the prompt goes with him


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func interact_reach() -> float:
	return 2.4


func ignores_sight() -> bool:
	return true                       # (the counter between you is no wall)


func can_interact() -> bool:
	return open and who != "" and is_visible_in_tree()


func interact_text() -> String:
	var m: Dictionary = Shop.MERCHANTS.get(who, {})
	return "[%s]  Trade  (%s)" % [Interactable.prompt_key(), String(m.get("name", "goods"))]


func interact_feel() -> StringName:
	return &"talk"


func interact(_by: Node) -> void:
	var st: Variant = get_tree().get_first_node_in_group(Groups.STORY)       # (core/story/story.gd: not preloaded, it reaches far)
	if st != null:
		st.open_shop(who, npc)
