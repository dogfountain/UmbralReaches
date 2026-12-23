extends RefCounted
## A person's conversation walked the way a player can walk it (tests; no class_name): every line and choice open now is taken, with its
## actions run as core/life/village/village_talk.gd and core/story/story.gd run them, until task `id` moves on.
##   moves(who, id, tree)    true, and the story is left as that talk left it; false, and the story is as it was

const Book := preload("res://core/story/quest_book.gd")
const Giver := preload("res://core/story/quest_giver.gd")
const DialogueDB := preload("res://core/story/dialogue_db.gd")
const TalkDB := preload("res://core/life/village/village_talk_db.gd")
const VState := preload("res://core/life/village/village_state.gd")

const VISITS := 2                                 ## a node is entered at most twice on one path (a hub, and the hub come back to)


static func moves(who: String, id: String, tree: SceneTree = null) -> bool:
	var conv: Dictionary = TalkDB.CONV.get(who, DialogueDB.CONV.get(who, {}))
	if conv.is_empty() or not Book.active(id):
		return false
	var keep := _snap()
	for pair: Array in conv.start:
		if VState.test(String(pair[0]), VState.world(tree), tree):
			if _walk(conv, String(pair[1]), id, Book.step(id), {}, tree):
				return true
			break
	_back(keep)
	return false


static func _walk(conv: Dictionary, nid: String, id: String, s: int, seen: Dictionary, tree: SceneTree) -> bool:
	var n: Dictionary = (conv.nodes as Dictionary).get(nid, {})
	if n.is_empty() or int(seen.get(nid, 0)) >= VISITS:
		return false
	seen = seen.duplicate()
	seen[nid] = int(seen.get(nid, 0)) + 1
	_do(String(n.get("do", "")))
	for pair: Array in n.get("say_if", []):
		if VState.test(String(pair[0]), VState.world(tree), tree):
			_do(String(pair[2]) if pair.size() > 2 else "")
			break
	if _moved(id, s):
		return true
	var open := (n.get("choices", []) as Array).filter(func(ch: Dictionary) -> bool:
		return not ch.has("if") or (VState.test(String(ch["if"]), VState.world(tree), tree) and not Giver.line_held(String(ch["if"]), tree)))
	if open.is_empty():
		return _walk(conv, String(n.get("next", "")), id, s, seen, tree)
	var keep := _snap()
	for ch: Dictionary in open:
		if _do(String(ch.get("do", ""))):
			if _moved(id, s) or _walk(conv, String(ch.get("to", "")), id, s, seen, tree):
				return true
		_back(keep)
	return false


static func _moved(id: String, s: int) -> bool:
	return Book.done(id) or (Book.active(id) and Book.step(id) > s)


## false when a payment in it failed (the box says so and stays where it was).
static func _do(actions: String) -> bool:
	var r := Book.run(actions)
	for a: String in r.rest:
		if a.begins_with("met:"):
			VState.set_met(a.trim_prefix("met:"))
		elif a.begins_with("v:"):
			VState.set_flag(a.trim_prefix("v:"))
		elif a.begins_with("flag:"):
			if not (Travel.story.get("flags") is Dictionary):
				Travel.story["flags"] = {}
			(Travel.story.flags as Dictionary)[a.trim_prefix("flag:")] = true
	return not bool(r.poor)


static func _snap() -> Array:
	return [Travel.story.duplicate(true), Travel.items.duplicate(true), Travel.systems.duplicate(true),
		(VState.sandbox as Dictionary).duplicate(true) if VState.sandbox is Dictionary else null]


static func _back(s: Array) -> void:
	Travel.story = (s[0] as Dictionary).duplicate(true)
	Travel.items = (s[1] as Dictionary).duplicate(true)
	Travel.systems = (s[2] as Dictionary).duplicate(true)
	if s[3] is Dictionary:
		VState.sandbox = (s[3] as Dictionary).duplicate(true)
