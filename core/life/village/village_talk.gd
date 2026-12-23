extends Node
## Conversations with Hearthward's people (village system; no class_name). Uses the story's
## dialogue box (ui/dialogue.gd, owned by the story director in group "story") through its public
## API only: open(), line(), close(), is_open(), typing() and its advanced/chosen/closed signals.
## The story director ignores those signals while it is not running a conversation of its own.
## The box's portrait only knows dwarves, so this driver opens it with no portrait. Her face is in the talk's own shot; only
## where that camera has no room (or is switched off) a bust of her own rig is put in the box's square, its jaw moving
## while the line types.
## The camera (30 Nov: audit CAM-1): every conversation here is staged by core/cine/talk_frame.gd exactly as the story's are:
## the shot / reverse-shot over the two shoulders, the two turned to face each other, the villager awake through the box's
## pause (her own turn, look and mouth); begin as the box opens, line() as each node shows, end() as it closes (Esc too).
## Data: village_talk_db.gd. Actions in `do` go through QuestBook.run first (tasks, attitudes,
## gifts, payments, `shop:who`), then met:/v: here. A payment that fails shows a "not enough ash"
## line and returns to the node. `shop:grisel` opens the ash-wife's shop (ui/shop.gd, through the
## story director) when the conversation ends.

const DB := preload("res://core/life/village/village_talk_db.gd")
const VState := preload("res://core/life/village/village_state.gd")
const Cast := preload("res://core/life/village/village_cast.gd")
const Dialogue := preload("res://ui/dialogue.gd")
const FaceBus := preload("res://core/face/face_bus.gd")
const Rig := preload("res://core/life/village/villager_rig.gd")
const Life := preload("res://core/npc/npc_life.gd")
const Voice := preload("res://core/npc/npc_voice.gd")
const QuestBook := preload("res://core/story/quest_book.gd")
const QuestGiver := preload("res://core/story/quest_giver.gd")
const Guide := preload("res://core/story/guide.gd")
const GuideLines := preload("res://core/story/guide_lines.gd")

var director: Node
var ui: CanvasLayer
var conv := ""
var node_id := ""
var who: Node3D
var player: Node3D
var _choices: Array = []
var _syn := {}
var _portrait: Node3D
var _busted := false                 ## this talk's bust was made (_process)
var _t := 0.0
var _life: Life
var said: Array[String] = []          ## lines shown (tests)
var _shop_after := ""
var _quest_after := ""               ## "offer:id" / "turnin:id": the task screen to open after (r33)
var _poor := false
var last_npc: Node3D
var _frame: TalkFrame                ## the conversation's camera and staging, while one is up


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func active() -> bool:
	return conv != ""


## Start talking with villager `v`. false when the box is busy or missing.
func start(v: Node3D, by: Node) -> bool:
	var story := get_tree().get_first_node_in_group(Groups.STORY)
	var box: Variant = story.get("ui") if story else null
	if box == null or not is_instance_valid(box) or bool(box.call("is_open")):
		return false
	var cid := String(v.get("id"))
	if not DB.CONV.has(cid):
		return false
	ui = box
	conv = cid
	who = v
	last_npc = v
	_shop_after = ""
	_busted = false
	player = by as Node3D
	for sig: Array in [["advanced", _on_advanced], ["chosen", _on_chosen], ["closed", _on_closed]]:
		if not ui.is_connected(String(sig[0]), sig[1]):
			ui.connect(String(sig[0]), sig[1])
	ui.call("open", String(DB.CONV[cid].name), {})
	ui.call("set_voice", Voice.for_node(v), String(DB.CONV[cid].name))   # her own voice (family by age/sex)
	ui.call("set_mood", QuestBook.att(cid))
	FaceBus.set_talker(v, player)            # a face-rigged villager looks at the wanderer and talks with the voice (dormant otherwise)
	if player != null:                       # the two framed in shot / reverse-shot (core/cine/talk_frame.gd); the follow camera in a tight spot
		var stood: Variant = v.get_meta(&"cine_eye") if v.has_meta(&"cine_eye") else null
		if stood != null and v.has_method("eye_now"):
			v.set_meta(&"cine_eye", v.call("eye_now"))      # (one who sits stays down: the lens is set for her face where it is)
		_frame = TalkFrame.begin(self, player, v, ui as Dialogue)
		if stood != null:
			v.set_meta(&"cine_eye", stood)
	_show(_start_node(cid))
	return true


func _start_node(cid: String) -> String:
	var ws := VState.world(get_tree())
	for pair: Array in DB.CONV[cid].start:
		if VState.test(String(pair[0]), ws, get_tree()):
			return String(pair[1])
	return "hub"


func _node(id: String) -> Dictionary:
	if id == "#syn":
		return _syn
	if id == "#guide":
		return {"say": _guide_answer(), "next": "hub"}
	return (DB.CONV[conv].nodes as Dictionary).get(id, {})


func _text(n: Dictionary) -> String:
	var ws := VState.world(get_tree())
	var s := String(n.get("say", ""))
	if n.has("say_if"):
		for pair: Array in n.say_if:
			if VState.test(String(pair[0]), ws, get_tree()):
				s = String(pair[1])
				if pair.size() > 2 and String(pair[2]) != "":
					_do(String(pair[2]))          # a line said once, then retired
				break
	s = s.replace("{ash}", str(VState.ash())).replace("{hollows}", str(VState.hollows(get_tree()))).replace("{kindled}", str(int(ws.kindled)))
	return s


func _show(id: String) -> void:
	node_id = id
	var n := _node(id)
	if n.is_empty() or id == "":
		_end()
		return
	if n.has("do"):
		_do(String(n["do"]))
	var text := _text(n)                       # (before the choices: a line may move a task on, and its hand-in is then offered here)
	_choices.clear()
	var ws := VState.world(get_tree())
	for ch: Dictionary in n.get("choices", []):
		if ch.has("if") and (not VState.test(String(ch["if"]), ws, get_tree()) or QuestGiver.line_held(String(ch["if"]), get_tree(), ws)):
			continue                             # (line_held: a task's offer waits for its act, core/story/acts.gd)
		if bool(ch.get("once", false)) and _picked(ch):
			continue
		_choices.append(ch)
	# r33: an offered task's mark becomes a line in the hub (the available / hand-in mark: the accept and
	# turn-in screens, ui/quest_offer.gd, open when the conversation ends)
	if id == "hub":
		_choices = QuestGiver.merge(_choices, conv, get_tree())
		if _guide_answer() != "":
			# a guided first act: anyone can be asked the way (core/story/guide.gd), before the goodbye
			_choices.insert(maxi(0, _choices.size() - 1), {"text": GuideLines.ASK, "to": "#guide"})
	var labels: Array[String] = []
	var marks: Array[String] = []
	for ch2: Dictionary in _choices:
		labels.append(QuestBook.label(String(ch2.text), String(ch2.get("do", ""))))
		marks.append(QuestBook.task_mark(ch2))
	said.append("%s: %s" % [conv, text])
	if is_instance_valid(_frame):
		_frame.line(_choices.size())       # a new line is hers: the speaker's shot
	ui.call("set_mood", QuestBook.att(conv))
	ui.call("line", String(DB.CONV[conv].name), text, labels, marks)
	if is_instance_valid(who):
		who.set("speaking", true)


## What this person says when asked "Which way?" ("" while the guide is off).
func _guide_answer() -> String:
	var g := get_tree().get_first_node_in_group("guide") as Guide
	return g.answer() if g != null else ""


func _picked(ch: Dictionary) -> bool:
	var d := VState.data()
	if not d.has("picked"):
		d["picked"] = {}
	return (d.picked as Dictionary).has("%s:%s" % [conv, ch.text])


## Apply a node's or choice's actions (QuestBook first: tasks, attitudes, gifts, ash, shops).
## Sets _poor when a payment failed (and nothing after it ran).
func _do(actions: String) -> void:
	var r := QuestBook.run(actions)
	_poor = bool(r.poor)
	if String(r.shop) != "":
		_shop_after = String(r.shop)
	for a: String in r.rest:
		if a == "shop":
			_shop_after = "grisel"
		elif a.begins_with("met:"):
			VState.set_met(a.trim_prefix("met:"))
		elif a.begins_with("v:"):
			VState.set_flag(a.trim_prefix("v:"))


func _on_advanced() -> void:
	if conv == "":
		return
	var n := _node(node_id)
	if not _choices.is_empty():
		return
	var nx := String(n.get("next", ""))
	if nx == "":
		_end()
	else:
		_show(nx)


func _on_chosen(i: int) -> void:
	if conv == "" or i < 0 or i >= _choices.size():
		return
	var ch: Dictionary = _choices[i]
	if ch.has("quest_ui"):
		_quest_after = String(ch.quest_ui)
		_end()
		return
	if String(ch.get("do", "")) != "":
		_do(String(ch["do"]))
		if _poor:
			_syn = {"say": "You haven't the ash for that. ({ash} in your satchel.)", "next": node_id}
			_show("#syn")
			return
	var d := VState.data()
	if not d.has("picked"):
		d["picked"] = {}
	(d.picked as Dictionary)["%s:%s" % [conv, ch.text]] = true
	var to := String(ch.get("to", ""))
	if to == "":
		_end()
	else:
		_show(to)


func _end() -> void:
	var was_open := ui != null and is_instance_valid(ui) and bool(ui.call("is_open"))
	if is_instance_valid(_frame):
		_frame.end()                       # the lens goes home (a blend from her shot, a cut from his) while the box closes
	_frame = null
	conv = ""
	node_id = ""
	_choices.clear()
	if is_instance_valid(who):
		who.set("speaking", false)
		who.set("attend", null)
	who = null
	_life = null                       # the next speaker's portrait gets her own blink and breath
	if is_instance_valid(_portrait):
		_portrait.queue_free()
	_portrait = null
	if ui and is_instance_valid(ui):
		for sig: Array in [["advanced", _on_advanced], ["chosen", _on_chosen], ["closed", _on_closed]]:
			if ui.is_connected(String(sig[0]), sig[1]):
				ui.disconnect(String(sig[0]), sig[1])
		if was_open:
			ui.call("close")
	VState.save()
	if _quest_after != "":
		var qa := _quest_after
		_quest_after = ""
		var st := get_tree().get_first_node_in_group(Groups.STORY)
		if st and st.has_method("open_quest"):
			st.call_deferred("open_quest", qa, String(DB.CONV.get(String(last_npc.get("id")) if is_instance_valid(last_npc) else "", {}).get("name", "")))
	if _shop_after != "":
		var shop_who := _shop_after
		_shop_after = ""
		var story := get_tree().get_first_node_in_group(Groups.STORY)
		if story and story.has_method("open_shop"):
			story.call_deferred("open_shop", shop_who, last_npc if is_instance_valid(last_npc) else null)


func _on_closed() -> void:
	if conv != "":
		_shop_after = ""
		_end()


# --- the portrait ---------------------------------------------------------------------------------

## Is the talk's camera on her face, or still finding out whether it has room to be? (A bust made before it knew was a whole second
## villager built as the box opened, and thrown away two frames later.)
func _in_shot() -> bool:
	return is_instance_valid(_frame) and (_frame._lensed or (_frame._lens_on and not _frame._decided))


func _portrait_in(v: Node3D) -> void:
	var box := ui as Dialogue
	if box == null:
		return
	var data: Dictionary = v.get("data") if v.get("data") is Dictionary else {}
	var opts: Dictionary = (data.get("rig", {}) as Dictionary).duplicate()
	opts["name"] = String(v.get("id"))
	opts["unlit"] = v.has_method("lit") and not bool(v.call("lit"))
	_portrait = Rig.create(opts)
	var hc: Vector3 = _portrait.get("hc")
	_portrait.position = Vector3(0, 1.37 - hc.y * Rig.SCALE, 0.02)
	box.show_portrait(_portrait)


func _process(delta: float) -> void:
	if conv != "" and (ui == null or not is_instance_valid(ui) or not bool(ui.call("is_open"))):
		_end()           # the box was closed without a signal (another system, a scene change)
		return
	if conv == "":
		return
	var typing := bool(ui.call("typing"))
	if is_instance_valid(who):
		who.set("speaking", typing)       # her mouth in the world, with the line (the bust may be gone: the framed face is in shot)
	if not _busted and is_instance_valid(who) and not _in_shot():
		_busted = true
		_portrait_in(who)
	if not is_instance_valid(_portrait):
		return
	_t += delta
	var pr := _portrait as DwarfRig
	pr.reset()
	for side in 2:
		pr.q(5 + side * 3, Quaternion(Vector3.FORWARD, 0.06 if side == 0 else -0.06))
		pr.q(6 + side * 3, Quaternion(Vector3.RIGHT, 0.3))
	if _life == null:
		_life = Life.new(hash(String(who.get("id")) if is_instance_valid(who) else "v"))
	_life.portrait(pr, delta, typing, 0.15)
	pr.apply()
	_portrait.call("update_glow")
