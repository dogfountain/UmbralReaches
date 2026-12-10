extends RefCounted
## Combat lessons (r30): one-line hints the first time a mechanic matters, shown in the HUD's tip
## line and remembered in Travel.story["lessons"], so each is taught once per save, not per launch.
## Preload it where needed (`const Hints := preload("res://ui/hints.gd")`); no class_name.
##
## One lesson per system (30 Nov, UI audit UI-8 / UI-2): the Gloom, the Ember Road, the map, the Count and the horse were each
## taught twice by two owners (the HUD, core/story/first_hour.gd, feature_tips.gd, guide.gd), once wrongly ("at the top of the
## bar the dark takes you": a Shade takes shape there, player_vitals.gd), the road's tip sent the player to the Hearth's Bells
## (locked until the Hearth is Blazing, hearth_db.gd) and several named keyboard letters to pad players. Every id in SYSTEM
## below belongs to one system: whichever owner's moment comes first teaches it, in the words of WORDS (checked against the
## code on 30 Nov, each with its {action} tokens so the caps follow the device in hand), and every other id of that system is
## marked learned with it. The owners' own texts for these ids are not shown. A lesson the HUD could not take (its queue full)
## is not marked, so it comes again at its next moment instead of being lost (UI-34).

## lesson id -> the system it teaches.
const SYSTEM := {
	&"tip_gloom": "gloom", &"tip_h_gloom": "gloom",
	&"tip_h_road": "road", &"ft_road": "road",
	&"tip_guide_map": "map", &"ft_map": "map",
	&"tip_h_count": "count", &"ft_count": "count",
	&"tip_h_post": "horse", &"ft_stable": "horse", &"ft_whistle": "horse",
	&"ft_race": "stable", &"ft_gear": "gear", &"nova_marks": "nova_marks",
}
## system -> the one lesson for it. Facts: Gloom at gloom_max makes a Shade and a lit fire drains it and unmakes the Shade
## (player_vitals.gd); every lit fire's iron post is a road stop and the map takes the road from within 9 m of a lit fire, the toll
## grows with the distance (world_map_travel.gd, fire_road.gd toll); a gallop is 11.5-14 m/s against the 6.75 m/s sprint
## (horse_db.gd, player.gd); the Count opens with its key, and from the fire for six seconds after a camp (tally_panel.gd).
const WORDS := {
	"gloom": "The Gloom fills away from light. Full, it takes shape and hunts you. Firelight drains it.",
	"road": "Two fires burn. Each lit fire is a stop on the Ember Road: take it at the iron post beside one, or open {world_map} beside a lit fire and choose another. The longer the road, the more grave ash it keeps.",
	"map": "{world_map} The map: the ground you have seen, the mark you follow and every fire you have lit. Its filters hide tasks, fires, lamps, rares and horses.",
	"count": "{tally} The Count keeps your night: every hollowed thing you put down, named, and the Chronicle of what you did. Read it when you rest.",
	"horse": "A hitching post: horses are sold here for grave ash. A galloping horse far outruns your sprint, and {mount} calls yours to you wherever you stand.",
	"stable": "At the rail, {interact} tends the stable: feed, groom, tack, saddlebags, parcels to carry and the Hearthward races.",
	"gear": "A piece of gear lies unworn in your pack: {gear} the Gear page wears it. Raise and Reforge are at a lit fire.",
	"nova_marks": "{skill_nova}  Umbral Nova detonates Marks: each one is another blow. Marks last 5 seconds.",
}


static func seen(id: StringName) -> bool:
	var l: Variant = Travel.story.get("lessons", {})
	return l is Dictionary and (l as Dictionary).has(String(id))


## The lesson is learned without being shown (the player did the thing already).
static func mark(id: StringName) -> void:
	var l: Variant = Travel.story.get("lessons", {})
	var d: Dictionary = l if l is Dictionary else {}
	d[String(id)] = true
	Travel.story["lessons"] = d


## The lesson is owed again (the HUD dropped it before it was read: a fight retired a control lesson still in the queue), and so is
## every other id of its system (they were marked with it).
static func unmark(id: StringName) -> void:
	var l: Variant = Travel.story.get("lessons", {})
	if l is Dictionary:
		for s: StringName in siblings(id):
			(l as Dictionary).erase(String(s))


## The ids that teach the same system as `id` (itself included; just itself when it has no system).
static func siblings(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = [id]
	var sys: String = SYSTEM.get(id, "")
	if sys == "":
		return out
	for k: StringName in SYSTEM:
		if k != id and String(SYSTEM[k]) == sys:
			out.append(k)
	return out


## `basic`: a control lesson (move, jump): the HUD retires it when a fight starts.
static func once(id: StringName, text: String, basic := false) -> void:
	if seen(id):
		return
	var sib := siblings(id)
	for s: StringName in sib:
		if s != id and seen(s):
			mark(id)                 # its system was taught by another owner's moment: this one is learned too
			return
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.current_scene and tree.current_scene.get_node_or_null("LoadingScreen") != null:
		return            # the loading screen's warm-up freezes and casts on stand-ins: nothing is learned under the cover
	var words: String = WORDS.get(String(SYSTEM.get(id, "")), text)
	var hud := tree.get_first_node_in_group(&"hud") if tree else null
	if hud and hud.has_method("lesson"):
		if not bool(hud.call("lesson", words, basic, id)):
			return                   # the lesson lane is full: not marked, so its next moment offers it again
	else:
		Events.toast.emit(words)
	for s2: StringName in sib:
		mark(s2)


## The first key (or pad button, when `pad`; by default the device in hand) bound to `action`, for a lesson's text. On a pad
## with no button for it this is "" rather than the keyboard's letter (a pad player was told "The Count (B)", B being the slide).
static func key(action: String, fallback: String, pad: Variant = null) -> String:
	var on_pad: bool = Settings.using_pad if pad == null else bool(pad)
	if on_pad and InputSetup.first_event(action, "pad") == null:
		return ""
	return InputSetup.live_label(action, on_pad, fallback)
