extends Node
## Old saves on the reshaped tasks (30 Nov, ST-11), headless: godot --headless --path . res://zz/quest_migrate_test.tscn
## For every task whose steps changed (the ten regional long tasks, the seven favours, the four doors and their folded payoffs) it
## builds the saved entry the OLD shape wrote at every step, and done, runs core/story/quest_migrate.gd, and checks: the step
## lands inside the new shape and never goes back past where the player stood; an old place / lantern walk / turn-in lands on the
## same kind (the place on the task's own place, the walk on the walk carrying the same light); a step's counts carry only to the
## same kind of step; a finished task stays finished with its new length; a door with its payoff finished is done with the
## joined pick, a payoff under way re-opens the door on its watch / answer / turn-in, and every payoff entry is gone; the joined
## picks are known to the data (outcome, leaves, alt); a task begun now carries its shape and is never moved; a second run moves
## nothing; and the hook in core/util/state_migrate.gd runs it. Data only: no world. Ends: MIGRATE PASS / MIGRATE FAIL n
## Holds Travel._busy (no save) and puts Travel.story back after.

const Chains := preload("res://core/story/quest_chains.gd")
const Book := preload("res://core/story/quest_book.gd")
const QuestMigrate := preload("res://core/story/quest_migrate.gd")
const StateMigrate := preload("res://core/util/state_migrate.gd")

## The shapes the saves were written on (before 30 Nov). Written out here, not read from quest_migrate.gd, so a wrong table there fails.
const OLD_LONG := ["clues", "tracks", "find", "lantern_walk", "clues", "vigil", "place", "turnin"]
const OLD_FAVOUR := ["find", "visit", "clues", "place", "turnin"]
const OLD_DOOR := ["visit", "clues", "vigil", "place", "turnin"]
const OLD_PAYOFF := ["vigil", "place", "turnin"]
const LONG := ["lanternwood_debt", "cairn_count", "oak_memory", "brine_road", "arches_keeper", "rim_three", "quarry_step",
	"foundry_tenor", "rim_watch", "last_mile"]
const FAVOURS := ["bet_letter", "dorrit_ledger", "gwyn_cob", "tansy_stone", "marra_count", "gorse_eels", "wystan_page"]
const DOORS := {"wr_door_kings": ["seal", "ajar", "call"], "ds_door_castellum": ["run", "keep", "name"],
	"ds_door_witch": ["leave", "pull", "knock"], "er_door_nave": ["second", "take", "names"]}
## Each step kind a save may stand on that must land on the same kind (the thing in hand, the choice, the hand-in).
const SAME := ["place", "lantern_walk", "turnin"]

var bad := 0


func ok(c: bool, what: String) -> void:
	print(("MIGRATE ok   " if c else "MIGRATE FAIL ") + what)
	if not c:
		bad += 1


func _ready() -> void:
	Travel._busy = true
	var story0: Dictionary = Travel.story.duplicate(true)
	Book.quiet = true
	_data()
	for id: String in LONG:
		_task(id, OLD_LONG)
	for id2: String in FAVOURS:
		_task(id2, OLD_FAVOUR)
	_doors()
	_fresh()
	_hook()
	Book.quiet = false
	Travel.story = story0
	print("MIGRATE %s (%d failed)" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(0 if bad == 0 else 1)


func _kinds(id: String) -> Array:
	return (Chains.QUESTS[id].steps as Array).map(func(s: Dictionary) -> String: return String(s.kind))


## The data and the table agree: every reshaped task has its shape mark, and the table's length is the data's.
func _data() -> void:
	ok(Chains.audit().is_empty(), "the quest audit is clean %s" % [Chains.audit()])
	for id: String in LONG + FAVOURS + DOORS.keys():
		ok(Chains.QUESTS.has(id), "%s is a task" % id)
		ok(int(Chains.QUESTS[id].get("shape", 1)) == QuestMigrate.SHAPE, "%s carries shape %d" % [id, QuestMigrate.SHAPE])
	for id2: String in LONG + FAVOURS:
		ok(QuestMigrate.MAPS.has(id2) and int(QuestMigrate.MAPS[id2].size) == _kinds(id2).size(),
			"%s: the migration knows its new length (%d)" % [id2, _kinds(id2).size()])
	for door: String in DOORS:
		ok(not Chains.QUESTS.has(door + "_after"), "%s's payoff is no longer a task of its own" % door)
		ok(_kinds(door).size() == QuestMigrate.DOOR_SIZE, "%s: six steps" % door)
	# ST-11: the ten long tasks no longer share one skeleton, nor the seven favours
	var seen := {}
	for id3: String in LONG:
		var sk := "+".join(_kinds(id3))
		ok(not seen.has(sk), "%s has a shape of its own (%s)" % [id3, sk])
		seen[sk] = true
	var seen2 := {}
	for id4: String in FAVOURS:
		var sk2 := "+".join(_kinds(id4))
		ok(not seen2.has(sk2), "%s has a shape of its own (%s)" % [id4, sk2])
		seen2[sk2] = true


func _entry(s: int, done: bool, pick := "") -> Dictionary:
	return {"s": s, "d": done, "p": pick, "f": {"c:x": true}, "n": 3, "o": 1, "left": 12.0, "lamp_post": {"s": s, "i": 0}, "t": 5, "b": 1}


func _run_one(id: String, e: Dictionary) -> Dictionary:
	Travel.story = {"quests": {id: e}}
	QuestMigrate.run(Travel.story)
	return (Travel.story.quests as Dictionary).get(id, {})


func _task(id: String, old: Array) -> void:
	var new := _kinds(id)
	var old_place := old.find("place")
	var new_place := new.find("place")
	var last := -1
	for s in old.size():
		var d := _run_one(id, _entry(s, false))
		var to := int(d.get("s", -1))
		var tag := "%s old step %d (%s) -> %d (%s)" % [id, s, old[s], to, new[to] if to >= 0 and to < new.size() else "?"]
		ok(to >= 0 and to < new.size() and not bool(d.d), tag + ": inside the new shape, still under way")
		ok(to >= last, tag + ": never behind an earlier old step")
		last = to
		if String(old[s]) in SAME:
			ok(to < new.size() and new[to] == old[s], tag + ": lands on the same kind")
		if s == old_place:
			ok(to == new_place, tag + ": the choice is the task's own place")
		elif s < old_place:
			ok(to <= new_place, tag + ": a choice not yet made is still ahead")
		if String(old[s]) == "lantern_walk":
			ok(String(Chains.step(id, to).get("from", "")) == id + "_coal", tag + ": the same light is carried")
		if to < new.size() and new[to] == old[s]:
			ok(int(d.get("n", 0)) == 3 and float(d.get("left", 0.0)) == 12.0, tag + ": the step's counts carry")
			if d.get("lamp_post") is Dictionary:
				ok(int(d.lamp_post.s) == to, tag + ": the last lit post moves with its step")
		else:
			ok(int(d.get("n", -1)) == 0 and not d.has("left") and not d.has("o") and not d.has("lamp_post"), tag + ": another kind of step starts from nothing")
		ok((d.get("f", {}) as Dictionary).has("c:x"), tag + ": clues read are kept")
		ok(int(d.get("v", 1)) == QuestMigrate.SHAPE, tag + ": marked as moved")
		Travel.story = {"quests": {id: d}}
		ok(QuestMigrate.run(Travel.story) == 0 and int(d.s) == to, tag + ": a second load moves nothing")
		ok(Chains.step_text(id, to, d) != "", tag + ": the tracker has a line for it")
	# finished: stays finished, the new length, the pick kept
	var dn := _run_one(id, _entry(old.size(), true, "kept_pick"))
	ok(bool(dn.d) and int(dn.s) == new.size() and String(dn.p) == "kept_pick", "%s done: stays done (step %d, pick kept)" % [id, int(dn.s)])
	Travel.story = {"quests": {id: dn}}
	ok(Book.done(id), "%s done: QuestBook reads it done" % id)


func _doors() -> void:
	for door: String in DOORS:
		var new := _kinds(door)
		var picks: Array = DOORS[door]
		var p0 := String(picks[0])
		# under way on the old door
		var want := [0, 1, 2, 2, 3]
		var kinds := ["visit", "clues", "place", "place", "vigil"]
		for s in OLD_DOOR.size():
			var e := _entry(s, false, p0 if s == 4 else "")
			Travel.story = {"quests": {door: e}}
			QuestMigrate.run(Travel.story)
			var d: Dictionary = (Travel.story.quests as Dictionary)[door]
			ok(int(d.s) == int(want[s]) and new[int(d.s)] == kinds[s] and not bool(d.d),
				"%s old step %d (%s) -> %d (%s)" % [door, s, OLD_DOOR[s], int(d.s), new[int(d.s)]])
		# done, payoff done: the joined pick
		for ans: String in ["take", "leave"]:
			var st := {door: _entry(5, true, p0), door + "_after": _entry(3, true, ans)}
			Travel.story = {"quests": st}
			QuestMigrate.run(Travel.story)
			var dd: Dictionary = (Travel.story.quests as Dictionary)[door]
			ok(Book.done(door) and int(dd.s) == 6 and String(dd.p) == p0 + "_" + ans, "%s and its payoff done (%s): done, pick %s" % [door, ans, dd.p])
			ok(not (Travel.story.quests as Dictionary).has(door + "_after"), "%s: the payoff's entry is gone" % door)
		# done, payoff under way: the door's task opens on the payoff's step
		for k in OLD_PAYOFF.size():
			var pay := _entry(k, false, "take" if k == 2 else "")
			pay["rw"] = [{"name": "a test piece"}]
			Travel.story = {"quests": {door: _entry(5, true, p0), door + "_after": pay}}
			QuestMigrate.run(Travel.story)
			var dk: Dictionary = (Travel.story.quests as Dictionary)[door]
			ok(Book.active(door) and new[int(dk.s)] == OLD_PAYOFF[k] and int(dk.s) == 3 + k,
				"%s, payoff at %d (%s): the door re-opens on step %d (%s)" % [door, k, OLD_PAYOFF[k], int(dk.s), new[int(dk.s)]])
			ok(String(dk.p) == (p0 + "_take" if k == 2 else p0), "%s, payoff at %d: pick %s" % [door, k, dk.p])
			ok(dk.get("rw") is Array, "%s, payoff at %d: the gear offered is kept for the turn-in" % [door, k])
			ok(not (Travel.story.quests as Dictionary).has(door + "_after"), "%s, payoff at %d: its entry is gone" % [door, k])
		# done, no payoff: stays done
		Travel.story = {"quests": {door: _entry(5, true, p0)}}
		QuestMigrate.run(Travel.story)
		ok(Book.done(door) and String(Book.pick(door)) == p0, "%s done, no payoff begun: stays done" % door)
		# every pick the door can end on is known to the data
		var qd: Dictionary = Chains.QUESTS[door]
		for dp: String in picks:
			for kp: String in [dp, dp + "_take", dp + "_leave"]:
				ok((qd.outcome as Dictionary).has(kp) and (qd.leaves as Dictionary).has(kp) and (qd.alt as Dictionary).has(kp),
					"%s: pick %s has an outcome, a thing left and a turn-in line" % [door, kp])
		ok(Chains.gather_keys(door, 4).size() == 1, "%s: the door's answer has its pickup on step 4" % door)


## A task begun on this build carries its shape and is left alone.
func _fresh() -> void:
	Travel.story = {}
	for id: String in ["cairn_count", "gwyn_cob", "wr_door_kings"]:
		ok(Book.start(id), "%s starts" % id)
		Book.advance(id, 2)
		var d: Dictionary = Book.q(id)
		ok(int(d.get("v", 1)) == QuestMigrate.SHAPE, "%s: begun now, marked with its shape" % id)
	ok(QuestMigrate.run(Travel.story) == 0, "a save from this build is not moved")
	ok(Book.step("cairn_count") == 2 and Book.step("gwyn_cob") == 2 and Book.step("wr_door_kings") == 2, "and its steps are as they were")


## The load path: StateMigrate.run moves an old entry.
func _hook() -> void:
	var story := {"quests": {"rim_watch": _entry(7, false, "up"), "er_door_nave_after": _entry(1, false)}}
	StateMigrate.run(story, {})
	var d: Dictionary = (story.quests as Dictionary).rim_watch
	ok(int(d.s) == _kinds("rim_watch").size() - 1 and int(d.get("v", 1)) == QuestMigrate.SHAPE, "a loaded save's old turn-in is the new turn-in (step %d)" % int(d.s))
	ok(not (story.quests as Dictionary).has("er_door_nave_after"), "a loaded save's stray payoff entry is removed")
