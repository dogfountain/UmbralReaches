extends Interactable
## Someone to greet: the ambient folk answer when spoken to (the wanderer's [E], as a villager's talk prompt). A child of the
## person (folk_actor.gd `setup`, every role but the trader, who has his counter: trade_spot.gd), so it moves with them and
## its prompt goes when they sleep, hide, run or fall quiet at a foe. The answer is the person's own: a wave (a nod if both
## hands are full or they mourn), a word of babble in their voice (Luke's rule: voices stay babble) and a line under it, as the
## roads' people give theirs (wayfarers.gd answer). Load by path (no class_name).

const Trades := preload("res://core/life/folk/folk_trades.gd")

## role -> [what the prompt calls them, what they say]. A role not listed answers as DEFAULT.
## NOTE FOR LUKE: all 22 lines below were written by an agent (not by you): placeholders, to be rewritten in your voice.
const LINES := {
	"sweeper": ["sweeper", "Dust still comes in the dark. I sweep it out all the same."],
	"porter": ["porter", "Mind the sack. Everything here is heavier than it looks."],
	"waterbearer": ["water-bearer", "The well's still sweet. I don't ask why."],
	"watchman": ["watchman", "Keep to the fires. The dark is patient."],
	"fiddler": ["fiddler", "One reel, over and over. It keeps the quiet off."],
	"dancer": ["dancer", "While the fiddle plays, we dance. It is the only light we can make."],
	"mourner": ["mourner", "I'm keeping someone company. Go gently."],
	"kneeler": ["kneeler", "A word with the shrine. Go gently."],
	"netmender": ["net-mender", "Nothing left to catch. I mend them regardless."],
	"talk_a": ["neighbour", "We were only passing the night. It passes slowly."],
	"talk_b": ["neighbour", "I'd keep my voice down, but who is there left to wake?"],
	"kid": ["child", "You're the one with the light!"],
	"romp": ["child", "You're the one with the light!"],
	"shepherd": ["shepherd", "The flock stays near the fire. So do I."],
	"priest": ["priest", "Kindle a brazier when you can. I'll say a word over it."],
	"drunk": ["drinker", "Have you any... no. No, that was the last of it."],
	"woodcutter": ["woodcutter", "Wood burns. That's all I've learned this winter."],
	"smith": ["smith", "The forge stays lit. That is the whole of my work now."],
	"lamplighter": ["lamplighter", "One lamp, then the next. They don't do much, but they're company."],
	"guard": ["guard", "Quiet tonight. I don't trust it."],
	"stroller": ["stroller", "Only walking. Standing still is worse."],
	"washer": ["washer", "The water's cold, but it's clean. Small mercies."],
}
const DEFAULT := ["neighbour", "Good night to you. Stay near the light."]

var npc: Variant                      ## the person (folk_actor.gd)


func _ready() -> void:
	add_to_group(Groups.INTERACTABLE)


func interact_reach() -> float:
	return 1.6


func yields_prompt() -> bool:
	return true                       # a fire's Kindle, a well, a shrine are not stolen by the one standing at them


func interact_feel() -> StringName:
	return &"talk"


func can_interact() -> bool:
	return npc != null and npc.awake and not npc.held and not (npc.act in ["run", "hide", "count"]) and not bool(npc.data.get("hush", false))


func interact_text() -> String:
	return "[%s]  Greet the %s" % [Interactable.prompt_key(), String(_row()[0])]


func interact(_by: Node) -> void:
	if not can_interact():
		return
	var hands_full: bool = String(npc.look.get("r", "")) != "" and String(npc.look.get("l", "")) != ""
	if hands_full or npc.act == "mourn":
		npc.start_nod()
	else:
		npc.start_wave()
	Trades.greet(npc)
	npc.data["greet_t"] = Trades.GREET_S               # (they stop and turn to him: folk_trades.gd _answering)
	var st := get_tree().get_first_node_in_group(Groups.STORY)       # (core/story/story.gd: not preloaded, it reaches far)
	var box: Variant = st.get("ui") if st != null else null
	if is_instance_valid(box) and not box.narrating():
		box.narrate(["The %s: \"%s\"" % [String(_row()[0]), String(_row()[1])]])


func _row() -> Array:
	return LINES.get(String(npc.role), DEFAULT)
