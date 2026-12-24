extends Node
## The Far Reaches' tasks played through in the built world (14 Dec; built like quests_r38_test): the sixteen of
## docs/QUESTS_far_reaches.md (the thirteen and deepen C's three), the eight of quest_chains_far_reaches_more.gd (the deep halls,
## the Drowned Tower, the Moonbridge, the Bellfall, the Greyfell) and the six long story tasks.
##   data     the audits; every task pays and has an ending; every place is on the map; givers have names and talk
##   halls    every deep hall (group `deep_hall`) has its task; the task's pins are the hall's `threshold_at` / `reward_at`; it waits
##            on the HOOKS `done` term of the thread that ended at that door
##   pacing   the Drowned Tower and the Moonbridge have a task each, the Bellfall and the Greyfell two or more
##   chains   each task played with the real pickups, conversations, verbs (clues, tracks, order, vigil, lantern_walk), live steps
##            and conditions, then handed in and paid. A `talk` step is walked through its person's own lines (zz/talk_walk.gd).
##            One shortcut, said where it is taken: a long task whose gate is the story's act, a boss or the ending (stage:, boss:,
##            bosses:, flag:) is started, not offered.
## Never writes the player's save (Travel._busy); Travel's progress is put back before quitting.
## Ends: QUESTS REACHES TEST PASS  /  QUESTS REACHES TEST FAIL n

const Book := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const Giver := preload("res://core/story/quest_giver.gd")
const Kit := preload("res://core/story/encounter_kit.gd")
const Runner := preload("res://core/story/quest_runner.gd")
const QuestWorld := preload("res://core/story/quest_world.gd")
const DialogueDB := preload("res://core/story/dialogue_db.gd")
const TalkDB := preload("res://core/life/village/village_talk_db.gd")
const VState := preload("res://core/life/village/village_state.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const Acts := preload("res://core/story/acts.gd")
const More := preload("res://core/story/quest_chains_far_reaches_more.gd")
const TalkWalk := preload("res://zz/talk_walk.gd")

const FAR := ["wr_stand_down", "wr_kings_lamp", "wr_cold_light", "wr_fourth_stone", "wr_tansys_boat", "ds_water_road", "ds_unmade",
	"ds_witchs_price", "ds_clapper", "er_ringers_candle", "er_nave_fire", "er_halter_bell", "er_inn_slate", "wr_relief", "ds_charcoal", "er_rope"]
const LONG := ["last_ringer", "lamp_road", "long_walk", "name_on_roll", "seventh_day", "aurel_edicts"]
const FOUND := ["wr_tansys_boat", "st_tower_lamp", "dn_moon_key"]
## region -> the fewest tasks with a place in it (the pacing pass)
const PACE := {"drowned_tower": 1, "moonbridge": 1, "bellfall": 2, "greyfell": 2}

var fails := 0
var t := 0.0
var started := false
var village: Node3D
var story: Node
var markers: Node
var runner: Node
var quests: Node
var verbs: Node
var player: Node3D
var _travel := {}
var _main: Node
var _mine: Array[String] = []


func _init() -> void:
	Engine.set_meta(&"full_night", true)


func ok(c: bool, what: String) -> void:
	if c:
		print("  ok   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	for key: String in ["seals_broken", "bosses_slain", "items", "story", "lit_by_path", "systems"]:
		_travel[key] = (Travel.get(key) as Dictionary).duplicate(true)
	Travel.seals_broken = {}
	Travel.bosses_slain = {}
	Travel.items = {}
	Travel.lit_by_path = {}
	Travel.systems = {}
	_mine.assign(FAR + (More.ORDER as Array) + LONG)
	# every task a played one waits on that is not played here (ll_gate, coal_shrine, forty_days...) is marked handed in
	var done := {}
	for id: String in _mine:
		for tok: String in String((Chains.QUESTS[id] as Dictionary).get("avail", "")).split(","):
			var first := tok.split("|")[0]
			if first.begins_with("qd:") and not first.trim_prefix("qd:") in _mine:
				done[first.trim_prefix("qd:")] = {"d": true}
	Travel.story = {"flags": {"arrived": true, "met_keep": true}, "picked": {}, "quests": done}
	Acts.force = 0                                  # the acts held open: stage: gates read the last act
	VState.sandbox = {}
	VState.kindled_override = 4
	Book.quiet = true
	_data()
	_main = load("res://world/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(_main)


func _physics_process(d: float) -> void:
	t += d
	if started:
		return
	if t > 280.0:
		ok(false, "timeout inside the runner's 300 s")
		_end()
		return
	village = get_tree().root.find_child("Village", true, false) as Node3D
	if village == null or not village.has_meta("village_done") or _main == null or not _main.has_meta("realm_done"):
		if t > 240.0:
			ok(false, "the village never finished building")
			_end()
		return
	started = true
	_run()


func _end() -> void:
	started = true
	get_tree().paused = false
	for key: String in _travel:
		Travel.set(key, _travel[key])
	VState.sandbox = null
	VState.kindled_override = -1
	Acts.force = -1
	Book.quiet = false
	Runner.chance_override = -1.0
	print("QUESTS REACHES TEST %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await Phys.frame(get_tree())


func _v(id: String) -> Node3D:
	return (village.get("villagers") as Dictionary).get(id)


func _pts(id: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var qd: Dictionary = Chains.QUESTS[id]
	if qd.has("found_at"):
		out.append(qd.found_at)
	for s: Dictionary in qd.steps:
		for key: String in ["at", "to"]:
			if s.get(key) is Vector2:
				out.append(s[key])
		for list: String in ["marks", "clues", "things"]:
			for m: Dictionary in s.get(list, []):
				out.append(m.at as Vector2)
	for k: String in Chains.PICKUPS:
		if String(Chains.PICKUPS[k].quest) == id:
			out.append(Chains.PICKUPS[k].near)
	return out


# --- data -------------------------------------------------------------------------------------------------

func _data() -> void:
	print("data")
	ok(Chains.audit().is_empty(), "chains audit %s" % [Chains.audit()])
	ok(DialogueDB.audit().is_empty(), "dialogue audit %s" % [DialogueDB.audit()])
	ok(FAR.size() == 16 and (More.ORDER as Array).size() == 8, "sixteen Far Reaches tasks and eight more")
	for id: String in _mine:
		var qd: Dictionary = Chains.QUESTS.get(id, {})
		ok(not qd.is_empty() and id in Chains.ORDER, "%s is a task in the ledger's order" % id)
		if qd.is_empty():
			continue
		ok(int((qd.get("reward", {}) as Dictionary).get("ash", 0)) > 0, "%s pays ash" % id)
		ok(qd.has("outcome") and not (qd.outcome as Dictionary).is_empty(), "%s has an ending" % id)
		ok(_pts(id).all(func(p: Vector2) -> bool: return RealmLayout.BOUNDS.has_point(p)), "%s: every place is on the map" % id)
		ok(Chains.GIVER_NAMES.has(Chains.giver(id)), "%s: giver %s has a name" % [id, Chains.giver(id)])
		var who := Giver.turnin_of(id)
		# (the long walk's hand-in is the Keep at the hub, not a village talker: a name is enough for the long tasks)
		ok(Chains.GIVER_NAMES.has(who) and (id in LONG or TalkDB.CONV.has(who)), "%s: the hand-in is to %s, who talks" % [id, who])
		if id in More.ORDER:
			ok(TalkDB.CONV.has(Chains.giver(id)), "%s: its giver talks" % id)
			for o: String in qd.outcome:
				ok(String(qd.outcome[o]).length() <= 330, "%s: the ending fits its banner (%d chars)" % [id, String(qd.outcome[o]).length()])
		if id in FOUND:
			ok(qd.has("found_at") and qd.has("found_say") and qd.has("found_r"), "%s is found in the world" % id)
	print("pacing")
	for rid: String in PACE:
		var n := 0
		for id: String in Chains.QUESTS:
			if _pts(id).any(func(p: Vector2) -> bool: return String(RealmLayout.region_at(p.x, p.y).get("id", "")) == rid):
				n += 1
		ok(n >= int(PACE[rid]), "%s: %d tasks reach it (>= %d)" % [rid, n, PACE[rid]])
	for id: String in ["st_tower_lamp", "dn_moon_key", "er_ringers_round", "wr_morning_count"]:
		var want := {"st_tower_lamp": "drowned_tower", "dn_moon_key": "moonbridge", "er_ringers_round": "bellfall", "wr_morning_count": "greyfell"}[id] as String
		var p: Vector2 = Chains.QUESTS[id].steps[0].get("at", (Chains.QUESTS[id].steps[0].get("marks", [{}]) as Array)[0].get("at", Vector2.INF))
		ok(String(RealmLayout.region_at(p.x, p.y).get("id", "")) == want, "%s begins in %s (%s)" % [id, want, RealmLayout.region_at(p.x, p.y).get("id", "-")])


## The deep halls' metadata, as built, against the tasks that go down them.
func _halls() -> void:
	print("halls")
	var seen := {}
	for h: Node in get_tree().get_nodes_in_group(&"deep_hall"):
		var hid := String(h.get_meta("hall_id", ""))
		seen[hid] = true
		ok(More.HALLS.has(hid), "hall %s has a task" % hid)
		if not More.HALLS.has(hid):
			continue
		var qid := String(More.HALLS[hid][0])
		var hook: Dictionary = More.HALLS[hid][1]
		var qd: Dictionary = Chains.QUESTS[qid]
		ok(String(qd.get("avail", "")) == String(hook.done), "%s waits on its door's thread (%s)" % [qid, hook.done])
		var th: Vector3 = h.get_meta("threshold_at", Vector3.INF)
		var rw: Vector3 = h.get_meta("reward_at", Vector3.INF)
		var a0: Vector2 = qd.steps[0].at
		var a1: Vector2 = qd.steps[1].at
		ok(a0.distance_to(Vector2(th.x, th.z)) < 3.0, "%s: the first pin is the stair's head (%.1f m off %s)" % [qid, a0.distance_to(Vector2(th.x, th.z)), th])
		ok(a1.distance_to(Vector2(rw.x, rw.z)) < 3.0, "%s: the second is the end room (%.1f m off %s)" % [qid, a1.distance_to(Vector2(rw.x, rw.z)), rw])
	ok(seen.size() == More.HALLS.size(), "every hall stands (%d of %d)" % [seen.size(), More.HALLS.size()])


# --- the run ----------------------------------------------------------------------------------------------

func _run() -> void:
	story = get_tree().get_first_node_in_group("story")
	markers = story.get("markers") if story else null
	runner = story.get("runner") if story else null
	quests = village.get("quests")
	player = get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
	verbs = quests.get_node_or_null("Verbs") if quests else null
	var have := story != null and markers != null and runner != null and quests != null and player != null and verbs != null
	ok(have, "pieces present (story, marks, runner, quests, verbs, wanderer)")
	if not have:
		_end()
		return
	village.set("clock", 600.0 * 0.2)
	village.set("time_scale", 0.0)
	await _frames(3)
	_halls()
	for line: String in QuestWorld.report:
		ok(false, "quest spots: %s" % line)
	Runner.chance_override = 1.0
	for id: String in _mine:
		await _chain(id)
	_end()


func _refresh() -> void:
	markers.call("_find_givers")
	markers.call("refresh")


func _chain(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	print("chain: %s" % id)
	var qd: Dictionary = Chains.QUESTS[id]
	if id in FOUND:
		var at: Vector2 = qd.found_at
		quests.call("sync")
		await _frames(2)
		var keep := player.global_position
		player.global_position = Vector3(at.x + float(qd.found_r) + 25.0, keep.y, at.y)
		quests.call("_found", player)
		ok(not Book.started(id), "%s: not found from far off" % id)
		player.global_position = Vector3(at.x + 2.0, keep.y, at.y)
		quests.call("_found", player)
		await _frames(3)
		ok(Book.active(id) and Book.step(id) == 0, "%s: found by walking up to it" % id)
		player.global_position = keep
	elif id in LONG and not Giver.available(id, get_tree()):
		ok(Book.start(id) or Book.active(id), "%s started (its gate is the story's: %s)" % [id, qd.get("avail", "")])
	else:
		_refresh()
		ok(Giver.available(id, get_tree()), "%s is offered" % id)
		ok(Book.accept(id), "%s taken" % id)
	var guard := 0
	while Book.active(id) and not Book.ready(id) and guard < 16:
		guard += 1
		var s := Book.step(id)
		await _step(id, s)
		if Book.step(id) == s and Book.active(id) and not Book.ready(id):
			ok(false, "%s: step %d (%s) did not move on" % [id, s, Chains.step(id, s).kind])
			break
	if not Book.ready(id):
		ok(false, "%s: ready to hand in" % id)
		return
	_refresh()
	var wn := _v(Giver.turnin_of(id))
	if wn != null:
		ok(String(markers.call("mark_of", wn)) == "turnin", "%s wears the '?' for %s" % [Giver.turnin_of(id), id])
	var pieces: Array = Book.offered_gear(id)
	(GearStats.state().bag as Array).clear()
	var ash0 := Travel.count("grave_ash")
	ok(Book.turn_in(id, 0 if not pieces.is_empty() else -1) and Book.done(id), "%s handed in" % id)
	ok(Travel.count("grave_ash") == ash0 + ItemDB.scaled_ash(int((qd.reward as Dictionary).ash), "quest"), "%s paid its ash" % id)
	var o: Dictionary = qd.outcome
	ok(o.has(Book.pick(id)) or o.has(""), "%s: its ending is written for the choice made ('%s')" % [id, Book.pick(id)])
	await _frames(2)
	ok(not Giver.available(id, get_tree()) and not Book.active(id), "%s is not offered again" % id)
	print("       %s played in %d ms" % [id, Time.get_ticks_msec() - t0])


func _pick_conv() -> void:
	var st := get_tree().get_first_node_in_group("story")
	ok(st != null and st.get("ui") != null and bool(st.get("ui").call("is_open")), "the pickup asks what to do")
	if st != null:
		st.call("_on_chosen", 0)
		await _frames(1)
		st.call("_on_advanced")
		await _frames(1)


func _step(id: String, s: int) -> void:
	var stp := Chains.step(id, s)
	await _frames(2)                                 # (QuestWorld.sync and the verbs follow the step a frame late)
	match String(stp.kind):
		"slay", "collect":
			var kinds: Array = stp.get("kinds", [])
			var kind := String(kinds[0]) if not kinds.is_empty() else "wretch"
			var at: Vector2 = _in_region(String(stp.get("region", "")).split(",")[0], stp.get("at", Vector2.ZERO))
			var rares: Array = stp.get("rares", [])
			if not rares.is_empty():
				runner.call("note_kill", kind, at)
				ok(int(Book.q(id).get("n", 0)) == 0, "%s: a common foe does not count for the bounty" % id)
			for i in int(stp.get("of", 1)):
				runner.call("note_kill", kind, at, String(rares[0]) if not rares.is_empty() else "")
		"gather", "find", "place":
			for k: String in Chains.gather_keys(id, s).slice(0, int(stp.get("of", 99)) if String(stp.kind) == "gather" else 99):
				var p: Node = (quests.get("pickups") as Dictionary).get(k)
				ok(p != null and p.is_in_group("map_marker"), "%s: %s waits in the world, on the map" % [id, k])
				if p == null:
					continue
				p.call("interact", player)
				await _frames(1)
				if (Chains.PICKUPS[k] as Dictionary).has("conv"):
					await _pick_conv()
					# a choice is remembered only where the task's ending turns on it (the long walk's places just move it on)
					if (Chains.QUESTS[id].outcome as Dictionary).keys().any(func(o: String) -> bool: return o != ""):
						ok(Book.pick(id) != "", "%s: a choice was made at %s (%s)" % [id, k, Book.pick(id)])
		"visit":
			await _stand(stp.at as Vector2)
		"carry":
			await _stand(stp.to as Vector2)
		"talk":
			var who := String(stp.get("who", ""))
			for i in 600:                       # (he comes on the village's own tick, once his last self is out of sight)
				if _v(who) != null:
					break
				await _frames(1)
			ok(_v(who) != null, "%s: %s stands in the world to be talked to" % [id, who])
			ok(TalkWalk.moves(who, id, get_tree()), "%s: a line of %s's moves it on" % [id, who])
		"clues":
			var n := 0
			for c: Dictionary in stp.clues:
				if n >= int(stp.get("need", (stp.clues as Array).size())) or Book.step(id) != s:
					break
				ok(bool(verbs.call("examine", id, String(c.key))), "%s: %s is read" % [id, c.key])
				n += 1
		"tracks":
			for i in (stp.marks as Array).size():
				verbs.call("_reveal", id, i)
		"order":
			for k: String in stp.order:
				ok(bool(verbs.call("touch", id, k)), "%s: %s touched in its turn" % [id, k])
		"lantern_walk":
			runner.call("check")
			var keep := player.global_position
			player.global_position = Vector3((stp.to as Vector2).x, keep.y, (stp.to as Vector2).y)
			var n2 := 0
			while Book.step(id) == s and n2 < 60:
				n2 += 1
				await get_tree().process_frame      # (the lamp looks once a frame)
			if Book.step(id) == s:
				var lw: Variant = (runner.get("_enc") as Dictionary).get(id)
				print("       the lamp of %s: %s, he stands at %s" % [id, "lit %s, %.1f s old, why '%s'" % [lw._lit, lw._age, lw._why()] if is_instance_valid(lw) else "none", player.global_position])
			player.global_position = keep
		"defend", "escort", "vigil":
			_stand_at(stp.get("at", Vector2.ZERO))
			runner.call("check")
			var live: Node3D = (runner.get("_enc") as Dictionary).get(id) as Node3D
			ok(live != null, "%s: the %s step stands up in the world" % [id, stp.kind])
			var keep2 := player.global_position
			var n3 := 0
			while live != null and is_instance_valid(live) and not bool(live.get("done")) and n3 < 4000:
				n3 += 1
				player.global_position = live.global_position + Vector3(1.5, 0.0, 0.0)
				for f: Enemy in Kit.foes_near(get_tree(), live.global_position, 14.0):
					f.queue_free()
				live.call("tick", 0.5)
			player.global_position = keep2
			await _frames(1)
		"cond":
			var c2 := String(stp.cond)
			if c2.begins_with("secret:lamps:"):
				for ln: Node in get_tree().get_nodes_in_group(&"lamp"):
					if String(ln.get("lamp_id")) == c2.trim_prefix("secret:lamps:"):
						ln.call("interact", player)
			elif c2.begins_with("secret:"):
				var parts := c2.split(":")
				var sec: Dictionary = Travel.system_state("secrets")
				if not (sec.get(parts[1]) is Dictionary):
					sec[parts[1]] = {}
				(sec[parts[1]] as Dictionary)[parts[2]] = true
			elif c2.begins_with("elite:"):
				var en: Dictionary = Travel.system_state("encounters")
				if not (en.get("slain") is Dictionary):
					en["slain"] = {}
				(en.slain as Dictionary)[c2.trim_prefix("elite:")] = true
			elif c2.begins_with("boss:"):
				Travel.bosses_slain[c2.trim_prefix("boss:")] = true
			runner.call("check")
			await _frames(1)
	await _frames(1)


func _in_region(rid: String, at: Vector2) -> Vector2:
	if rid == "" or Runner.in_region(rid, at.x, at.y):
		return at
	for r: Dictionary in RealmLayout.REGIONS:
		if String(r.id) == rid and r.has("c"):
			return r.c as Vector2
	return at


func _stand_at(at: Variant) -> void:
	if at is Vector2:
		player.global_position = Vector3((at as Vector2).x, player.global_position.y, (at as Vector2).y)


func _stand(at: Vector2) -> void:
	var keep := player.global_position
	var hall := Kit.hall_at(get_tree(), at)     # (a room under a hill is reached on its own floor)
	player.global_position = Vector3(at.x, keep.y if hall == null else (hall.get_meta(&"reward_at") as Vector3).y + 0.1, at.y)
	runner.call("check")
	await _frames(1)
	player.global_position = keep
