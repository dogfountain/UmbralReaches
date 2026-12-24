extends RefCounted
## Quests, attitudes and remembered choices (story; no class_name). Pure static functions over
## Travel.story (saved in its own [story] section):
##   quests {id: {"s": step, "d": done, "p": pick, "f": {found key: true}, "t": touched tick, "b": begun tick}}
##   att    {npc id: int}            how someone feels about the wanderer (-5 .. 5)
##   tick   int                      bumps on every quest change (the newest task is shown first)
##   follow String                   the tracked task (ui/quest_log.gd's Track; "main" = the story; "" = the default)
##   track  {id: false}              an older save's tasks taken off its many-line tracker (no longer read)
## "v" the task's data `shape` it was begun on (30 Nov; none = 1: quest_migrate.gd moves an older one onto the new steps).
## r33 per task: "n" the current step's count (slay / collect / seal), "of" a seal's guard total,
## "rw" the gear offered at the accept screen (one is chosen at the turn-in), "day" the village
## night a daily was handed in, "c" how many times it was, "left" a carried coal's seconds.
## Quest data (names, steps, rewards): quest_chains.gd. The world side (pickups, the escort, the
## hollowed man, the props that show an outcome) is quest_world.gd; the conversations drive the
## steps through `run()` actions, and test them through `term()` conditions (QuestDB.test and
## VillageState.test both ask here).
##
## Actions (comma separated, in a dialogue node's or choice's `do`):
##   qs:id          start a quest (step 0)                qa:id      next step
##   qt:id:n        set step n                            qc:id      complete (reward, toast)
##   qp:id:val      remember the choice made              att:npc:n  attitude += n (n may be -2)
##   qx:id          set an unfinished task aside (as if never begun: it can be taken up again)
##   give:item:n    put n of an item in the satchel      pay:n      take n grave ash (fails -> {"poor"})
##   grant:charm:item:n   the charm if ItemDB has it (progression's), else n of item
##   shop:who       open a merchant's shop (ui/shop.gd)   scene:x    a tavern scene (keg_scenes.gd)
## Conditions (QuestDB terms):
##   q:id  started    q:id:n  at step n or past it (or done)    qat:id:n  active and on step n
##   qd:id done       qp:id:val  that choice was made           att:npc:n  attitude >= n
##   qc:id:key  that clue was examined (clues steps)
##   ash:n  that much grave ash      secret:group:id / secrets:n  the secrets system's record
##   elite:id  that named elite was put down (the encounters system's record)
## Load by path: const QuestBook := preload("res://core/story/quest_book.gd")

const Chains := preload("res://core/story/quest_chains.gd")
const Days := preload("res://core/story/days.gd")
const GearDB := preload("res://core/items/gear_db.gd")
const Acts := preload("res://core/story/acts.gd")
const GearRuntime := preload("res://core/items/gear_runtime.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const LevelDB := preload("res://core/life/progression/level.gd")
const ASH := "grave_ash"

## Tests: no toasts.
static var quiet := false
## Tests: the day the dailies count by ("" = the saved night count, Days.today(): never the machine's date).
static var day_override := ""


static func st() -> Dictionary:
	var s := Travel.story
	if not (s.get("quests") is Dictionary):
		s["quests"] = {}
	if not (s.get("att") is Dictionary):
		s["att"] = {}
	if not s.has("tick"):
		s["tick"] = 0
	return s


static func q(id: String) -> Dictionary:
	var qs: Dictionary = st().quests
	return qs.get(id, {}) if qs.get(id) is Dictionary else {}


## A save whose task stands past its last step (the task lost one since) is put back on the last: it could never be handed in.
static func mend() -> void:
	for id: String in (st().quests as Dictionary):
		if Chains.QUESTS.has(id) and active(id):
			q(id)["s"] = mini(step(id), (Chains.QUESTS[id].steps as Array).size() - 1)


static func started(id: String) -> bool:
	return not q(id).is_empty()


static func done(id: String) -> bool:
	return bool(q(id).get("d", false))


static func active(id: String) -> bool:
	return started(id) and not done(id)


## The step index (-1 = not started).
static func step(id: String) -> int:
	var d := q(id)
	return int(d.get("s", 0)) if not d.is_empty() else -1


static func pick(id: String) -> String:
	return String(q(id).get("p", ""))


static func found(id: String) -> Dictionary:
	var d := q(id)
	if d.is_empty():
		return {}
	if not (d.get("f") is Dictionary):
		d["f"] = {}
	return d.f


static func _touch(d: Dictionary) -> void:
	var s := st()
	s["tick"] = int(s.get("tick", 0)) + 1
	d["t"] = s.tick


static func _changed(id: String) -> void:
	Events.quest_changed.emit(id, step(id), done(id))
	save()


static func save() -> void:
	Travel.save_soon()


# --- moving quests on ------------------------------------------------------------------------------

static func start(id: String) -> bool:
	if not Chains.QUESTS.has(id) or (started(id) and not repeatable(id)):
		return false
	var c := int(q(id).get("c", 0))
	var d := {"s": 0, "d": false, "p": "", "f": {}, "n": 0}
	var shape := int((Chains.QUESTS[id] as Dictionary).get("shape", 1))
	if shape > 1:
		d["v"] = shape                         # (30 Nov) begun on this shape: core/story/quest_migrate.gd leaves it alone
	if c > 0:
		d["c"] = c
		d["day"] = String(q(id).get("day", ""))    # the day it was last handed in: a daily set aside goes back to it (drop)
	(st().quests as Dictionary)[id] = d
	_touch(d)
	d["b"] = d.t                               # begun: the tracker's "newest task" (the touch tick moves with every count)
	_changed(id)
	_announce(id, 0, d)                        # the banner (ui/quest_log.gd) names the task
	gift_spell(String((Chains.QUESTS[id] as Dictionary).get("start_spell", "")))
	return true


## Go to step `to` (-1 = the next one). Past the last step the quest completes.
static func advance(id: String, to := -1) -> void:
	if not active(id):
		return
	var d := q(id)
	var n := (Chains.QUESTS[id].steps as Array).size()
	var nx := int(d.s) + 1 if to < 0 else to
	if nx >= n:
		complete(id)
		return
	if nx == int(d.s):
		return
	d["s"] = nx
	d["n"] = 0
	d.erase("left")
	d.erase("o")                               # a verb's own count (an order's place) belongs to the step it was kept on
	_touch(d)
	_changed(id)
	_announce(id, nx, d)


## Toast the step just landed on. A world condition that is already true (the heart already cut, the
## bells already rung) is spoken in the past from the step's `past`, then the task moves on at once.
static func _announce(id: String, s: int, d: Dictionary) -> void:
	var stp := Chains.step(id, s)
	if String(stp.get("kind", "")) == "cond" and stp.has("past"):
		if _met_now(String(stp.get("cond", ""))):
			_toast(String(stp.past))
			advance(id, s + 1)
			return
	_toast(String(Chains.step_text(id, s, d)))


static func complete(id: String, choice := -1) -> void:
	if not active(id):
		return
	var d := q(id)
	var rw := reward(id)                       # (read before the count below: it is what tells a repeat)
	d["d"] = true
	d["s"] = (Chains.QUESTS[id].steps as Array).size()
	d["day"] = today()
	d["c"] = int(d.get("c", 0)) + 1
	d.erase("left")
	_touch(d)
	var got := grant(rw)
	var pieces: Array = d.get("rw", [])
	if choice >= 0 and choice < pieces.size():
		var gl := GearRuntime.store((pieces[choice] as Dictionary).duplicate(true))
		got = (got.trim_suffix(")") + ", " if got != "" else "(") + String((pieces[choice] as Dictionary).get("name", "gear")) + ")"
		if not quiet and gl != "":
			Events.toast.emit(gl)
	d.erase("rw")
	_toast("Task done: %s.  %s%s" % [String(Chains.QUESTS[id].name), "+%d xp" % xp(id), ("  " + got) if got != "" else ""])
	# r34: the last task of a raid's attunement chain loosens the boss's hold
	for boss: String in Chains.ATTUNE:
		if String(Chains.ATTUNE[boss]) == id:
			if not (Travel.story.get("flags") is Dictionary):
				Travel.story["flags"] = {}
			(Travel.story.flags as Dictionary)["attuned_" + boss] = true
			_toast(String(ATTUNE_TOAST.get(boss, "")))
	_changed(id)


## A new cycle (the Deeper Night): every task's hand-in count goes, so a daily's first hand-in pays in full again (reward, xp).
static func new_cycle() -> void:
	for d: Variant in (st().quests as Dictionary).values():
		if d is Dictionary:
			(d as Dictionary).erase("c")


## What handing `id` in pays now (the accept and turn-in screens should show this, not the table). (9 Dec) A daily handed
## in before pays half its ash and half of each thing (rounded up), as its XP already did (xp()), and its gear comes a step
## plainer (offered_gear): every night paid the first night's reward in full.
static func reward(id: String) -> Dictionary:
	var rw: Dictionary = (Chains.QUESTS.get(id, {}) as Dictionary).get("reward", {})
	if int(q(id).get("c", 0)) < 1:
		return rw
	rw = rw.duplicate(true)
	rw["ash"] = ceili(float(rw.get("ash", 0)) * 0.5)
	var things: Dictionary = rw.get("items", {})
	for k: String in things.keys():
		things[k] = ceili(float(things[k]) * 0.5)
	return rw


## The task whose coal the wanderer is carrying ("" none). For the Ember Road (core/world/fire_road.gd blocked_code): it flew a
## timed coal across the Realm.
static func carrying() -> String:
	for id: String in Chains.ORDER:
		if active(id) and String(Chains.step(id, step(id)).get("kind", "")) == "carry":
			return id
	return ""


## r36 Act II: how many of the Founder's bells have been answered for (rung where they lie, or their
## tongue carried to Hearthward): the bell quest's choice is made at the bell, so a picked bell counts
## before it is handed in.
static func bells() -> int:
	var n := 0
	for id: String in Chains.BELLS:
		if pick(id) != "":
			n += 1
	return n


## The summit door's peal: `need` bells answered for (one; the door is hung to a bell, not a count). Every answered
## bell, the first with them, costs the Ascended Warden some of his hold (core/enemy/warden_peal.gd).
static func peal_open(need: int) -> bool:
	return bells() >= need


## r36: the bells whose tongues hang at the Keg (each costs the Ascended Warden some of his hold).
static func bells_carried() -> int:
	var n := 0
	for id: String in Chains.BELLS:
		if pick(id) == "carried":
			n += 1
	return n


## r34: the raids' attunements. True once the boss's pre-raid chain is handed in (Chains.ATTUNE);
## the raid fights read it (a loosened hold: the boss agents decide what that costs it).
static func attuned(boss: String) -> bool:
	var f: Variant = Travel.story.get("flags", {})
	return f is Dictionary and bool((f as Dictionary).get("attuned_" + boss, false))


const ATTUNE_TOAST := {
	"thornwarden": "Attuned: the Thornwarden will hold back a hand in the Ring.",
	"bone_abbot": "Attuned: the Bone Abbot's count is short. He doubts.",
	"ascended_warden": "Attuned: the great bell in the Warden's hand will ring wrong.",
}


## Can an open task be set aside? Not a bell that has been answered: the answer is the task (the peal and the door count it),
## and there is only the telling left.
static func can_drop(id: String) -> bool:
	return active(id) and not (id in Chains.BELLS and pick(id) != "")


## Set an unfinished task aside: forgotten as if never begun (the giver can offer it again). A
## finished task is never dropped. A daily goes back to the day it was last handed in, with its count: forgotten whole, the
## next one paid as the first did.
static func drop(id: String) -> void:
	if not can_drop(id):
		return
	var c := int(q(id).get("c", 0))
	if c > 0:
		(st().quests as Dictionary)[id] = {"s": (Chains.QUESTS[id].steps as Array).size(), "d": true, "p": "", "f": {}, "n": 0, "c": c, "day": String(q(id).get("day", ""))}
	else:
		(st().quests as Dictionary).erase(id)
	_toast("Set aside: %s." % String(Chains.QUESTS[id].name))
	_changed(id)


static func choose(id: String, val: String) -> void:
	var d := q(id)
	if d.is_empty():
		return
	d["p"] = val
	_touch(d)
	_changed(id)


## A found thing (a gather step's slate, a clue). Returns how many of the step's own things are found now: the clues of the
## steps before it are kept in the same table.
static func find(id: String, key: String) -> int:
	var f := found(id)
	f[key] = true
	var n := Chains.gather_keys(id, step(id)).filter(func(k: String) -> bool: return f.has(k)).size()
	_touch(q(id))
	_changed(id)
	return n


# --- r33: offered tasks, the turn-in, dailies, counts, the tracker --------------------------------

## A daily's "day" is the saved night count (core/story/days.gd): a night passes when the wanderer makes camp after
## enough play, never the machine's date and never a session's restart.
static func today() -> String:
	if day_override != "":
		return day_override
	return Days.today()


## A daily handed in on an earlier day may be taken up again.
static func repeatable(id: String) -> bool:
	var qd: Dictionary = Chains.QUESTS.get(id, {})
	return String(qd.get("repeat", "")) == "daily" and done(id) and String(q(id).get("day", "")) != today()


## Done today (a daily waiting for tomorrow).
static func resting(id: String) -> bool:
	return String((Chains.QUESTS.get(id, {}) as Dictionary).get("repeat", "")) == "daily" and done(id) and not repeatable(id)


## Every step behind it is done: only the turn-in is left.
static func ready(id: String) -> bool:
	return active(id) and String(Chains.step(id, step(id)).get("kind", "")) == "turnin"


## Take up an offered task (the accept screen): its gear choices are rolled now and kept, so the
## turn-in hands over what the accept screen showed.
static func accept(id: String) -> bool:
	if not start(id):
		return false
	var d := q(id)
	var pieces := offered_gear(id)
	if not pieces.is_empty():
		d["rw"] = pieces
	return true


## Hand a ready task in; `choice` picks one of the offered gear (-1 when there is none).
static func turn_in(id: String, choice := -1) -> bool:
	if not ready(id):
		return false
	var pieces: Array = q(id).get("rw", offered_gear(id))
	if not pieces.is_empty():
		q(id)["rw"] = pieces
		if choice < 0 or choice >= pieces.size():
			return false
	complete(id, choice)
	return true


## The plainest gear a task offers, by the stage its country opens at (Acts.ZONE_STAGE).
const GEAR_FLOOR := [0, 0, 0, 2, 2, 3, 3, 3]


## The gear a task offers at its turn-in: the accepted roll, else a fresh one (same for the same
## task on the same day and round, so the accept screen and the turn-in agree).
static func offered_gear(id: String) -> Array:
	var kept: Variant = q(id).get("rw")
	if kept is Array and not (kept as Array).is_empty():
		return kept
	var opts: Array = (Chains.QUESTS.get(id, {}) as Dictionary).get("choose", [])
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	var again := int(q(id).get("c", 0)) > 0         # handed in before: a daily's gear comes a step plainer (never under Kindled)
	rng.seed = hash("%s|%s|%d" % [id, today(), int(q(id).get("c", 0))])
	for o: Dictionary in opts:
		# a legend is one of a kind: one already in the satchel is offered as a Reliquary set piece for its slot
		var lg := String(o.get("legend", ""))
		if lg != "" and (GearStats.state().get("bag", []) as Array).any(func(p: Variant) -> bool: return p is Dictionary and String((p as Dictionary).get("legend", "")) == lg):
			var sets: Array = GearDB.SETS.keys()
			o = {"slot": String(GearDB.LEGENDS[lg].slot), "set": String(sets[rng.randi_range(0, sets.size() - 1)]), "rarity": 3}
		var r := maxi(int(o.get("rarity", 0)), int(GEAR_FLOOR[Acts.quest_stage(id)]))
		out.append(GearDB.make(rng, o.merged({"rarity": r - 1 if again and r > 1 else r}, true)))
	return out


## A small count a verb keeps in the task's saved state: "n" (a trail's marks found), "o" (an order's next place).
## It is saved with the task and reset when the step moves on. See docs/QUEST_VERBS.md.
static func note(id: String, field: String, v: int) -> void:
	var d := q(id)
	if d.is_empty():
		return
	d[field] = v
	_touch(d)
	_changed(id)


static func noted(id: String, field: String) -> int:
	return int(q(id).get(field, 0))


## One more for the current counted step (a kill, a drop, a seal guard). Moves the task on when
## the count is full. Returns the new count.
static func bump(id: String, by := 1, total := -1) -> int:
	if not active(id):
		return 0
	var d := q(id)
	var s := int(d.s)
	var stp := Chains.step(id, s)
	if not String(stp.get("kind", "")) in Chains.COUNTED:
		return 0
	if total >= 0:
		d["of"] = total
	d["n"] = int(d.get("n", 0)) + by
	var c := Chains.count_of(id, s, d)
	_touch(d)
	progress("%s: %d/%d" % [String(stp.get("label", Chains.QUESTS[id].name)), int(c[0]), int(c[1])], int(c[0]) >= int(c[1]))
	if int(c[0]) >= int(c[1]) and String(stp.kind) != "seal":
		advance(id)
	else:
		_changed(id)
	return int(d.n)


## The objective toast in the middle of the screen (ui/quest_log.gd), e.g. "Bone ash: 3/5".
static func progress(text: String, full := false) -> void:
	if quiet:
		return
	var tree := Engine.get_main_loop() as SceneTree
	var lg: Node = tree.get_first_node_in_group("quest_log") if tree else null
	if lg and lg.has_method("progress"):
		lg.call("progress", text, full)


## The tracked task (docs/quest_trail.md): the one the HUD follows, with the waypoint, the compass mark and the trail.
## Saved as story key "follow": "" = nothing picked (core/story/quest_track.gd chooses: the guided first act, else the
## newest task, else the story), MAIN = the story's own way, else a task id. A save from before keeps its old "track"
## dict ({id: false}: tasks once taken off a many-line tracker); it is no longer read.
const MAIN := "main"
const MAIN_TITLE := "The Night's Road"


## The ledger's pick ("" = none).
static func followed() -> String:
	return String(st().get("follow", ""))


## Pick the task to follow (the ledger's Track): MAIN for the story, "" to let the tracker choose again.
static func follow(id: String) -> void:
	if id == followed():
		return
	st()["follow"] = id
	Events.quest_tracked.emit(id)
	save()


## The task followed now: the tracker's choice (the pick, else its default); without one in the tree, the pick if it is
## still under way, else the newest task.
static func tracked_id() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var t: Node = tree.get_first_node_in_group("quest_track") if tree else null
	if t != null:
		return String(t.get("current_id"))
	var f := followed()
	return f if f == MAIN or active(f) else newest()


static func tracked(id: String) -> bool:
	return id != "" and tracked_id() == id


## The ledger's Track (and its tests): on picks the task; off goes back to the story's own way (the story itself:
## to the tracker's default).
static func set_tracked(id: String, on: bool) -> void:
	follow(id if on else (MAIN if id != MAIN else ""))


## The task under way that moved last (the tracker's default), "" when none is.
static func newest() -> String:
	var best := ""
	var bt := -1
	for id: String in Chains.ORDER:
		var b := int(q(id).get("b", q(id).get("t", 0)))
		if active(id) and not Chains.hidden(id) and b > bt:
			bt = b
			best = id
	return best


static func att(npc: String) -> int:
	return int((st().att as Dictionary).get(npc, 0))


const NAMES := {"hild": "Hild", "fennick": "Fennick", "oswin": "Joram", "nan": "Nan", "col": "Col", "bet": "Bet",
	"wenna": "Wenna", "wyck": "Wyck", "abel": "Abel", "grisel": "Grisel", "keep": "The keep", "hesk": "Hesk",
	"harrow": "Ostrin", "brannoc": "Brannoc", "ruan": "Gammer Ruan", "jory": "Jory", "ysolt": "Ysolt",
	"elspeth": "Elspeth", "linnet": "Linnet", "agathe": "Sister Agathe", "cadoc": "Cadoc",
	# --- south marches ---
	"dunstan": "Dunstan"}


static func add_att(npc: String, n: int) -> void:
	var a: Dictionary = st().att
	a[npc] = clampi(int(a.get(npc, 0)) + n, -5, 5)
	var nm := String(NAMES.get(npc, Chains.GIVER_NAMES.get(npc, "")))       # the short name, else the giver's (the towns, the Marches, the story's five)
	if absi(n) >= 2 and nm != "":
		_toast("%s will remember that." % nm)
	save()


## A choice's text as the box shows it. The task mark is not in the text: `task_mark` says which painted mark
## (the dialogue paints it in the button), so nothing tests the string for a glyph.
static func label(text: String, _actions: String) -> String:
	return text


## The painted mark a choice carries: the choice's own `task` flag for the offered / handed-in lines the givers
## add, "offer" (the available-task mark) for one that sets a task going, else "".
static func task_mark(ch: Dictionary) -> String:
	if ch.has("task"):
		return String(ch.task)
	return "offer" if String(ch.get("do", "")).contains("qs:") else ""


## The memory (XP) a finished task pays (the same call the Hearth makes when it gives it): by its ash, half on a repeat.
static func xp(id: String) -> int:
	var ash := int(((Chains.QUESTS.get(id, {}) as Dictionary).get("reward", {}) as Dictionary).get("ash", 0))
	return LevelDB.quest_xp(ash, int(q(id).get("c", 0)) > 1)


## The Kindling learns spell `sp` for free (true when it was new to them).
static func gift_spell(sp: String) -> bool:
	if sp == "":
		return false
	var ml := Engine.get_main_loop() as SceneTree
	var kn: Node = ml.get_first_node_in_group("progression") if ml else null
	return kn != null and kn.has_method("gift") and bool(kn.call("gift", sp))


## Give a reward {ash, items: {id: n}, charm: id, else: {id: n}} (a charm only if ItemDB knows it and the wanderer does
## not hold one already; otherwise `else`). Returns a short note of what was given. The ash is paid at the economy's share
## for `source` (ItemDB.scaled_ash: a task pays 0.35 of its table's number); the memory (xp()) still reads the table's.
static func grant(r: Dictionary, source := "quest") -> String:
	var parts: PackedStringArray = []
	var a := ItemDB.scaled_ash(int(r.get("ash", 0)), source)
	if a > 0:
		Travel.give(ASH, a, false)
		parts.append("+%d grave ash" % a)
	var items: Dictionary = (r.get("items", {}) as Dictionary).duplicate()
	var charm := String(r.get("charm", ""))
	if charm != "":
		if ItemDB.DEFS.has(charm) and Travel.count(charm) <= 0:
			items[charm] = 1
		else:
			for k: String in r.get("else", {}):
				items[k] = int(items.get(k, 0)) + int(r["else"][k])
	for id: String in items:
		Travel.give(id, int(items[id]), false)
		var nm := String(ItemDB.def(id).get("name", id))
		parts.append(nm if int(items[id]) == 1 else "%s x%d" % [nm, int(items[id])])
	# r36: a spell the story gives (the Founder's Peal): the Kindling learns it for free
	if gift_spell(String(r.get("spell", ""))):
		parts.append("a spell")
	return "(" + ", ".join(parts) + ")" if not parts.is_empty() else ""


## A step's condition, read as it stands (the QuestDB language: "," and, "|" or, "!" not): the terms this book and the save
## can answer alone (boss:, seal:, flag:, and the task terms); anything else (kindled:, stage:, a world count) is false here,
## and the quest runner moves the step on when the world says so.
static func _met_now(cond: String) -> bool:
	for alt in cond.split("|"):
		var ok := alt.strip_edges() != ""
		for t: String in alt.split(","):
			var tt := t.strip_edges()
			var neg := tt.begins_with("!")
			var kv := tt.trim_prefix("!").split(":", true, 1)
			if kv.size() < 2:
				ok = false
				break
			var v: Variant = null
			match kv[0]:
				"boss":
					v = Travel.bosses_slain.has(kv[1])
				"seal":
					v = Travel.seals_broken.has(kv[1])
				"flag":
					v = bool((Travel.story.get("flags", {}) as Dictionary).get(kv[1], false))
				_:
					v = term(kv[0], kv[1])
			if v == null or bool(v) == neg:
				ok = false
				break
		if ok:
			return true
	return false


static func _toast(s: String) -> void:
	if not quiet and s != "":
		Events.toast.emit(s)


# --- actions and conditions ------------------------------------------------------------------------

## Run quest actions; unknown ones are left to the caller (flag:, v:, met:, shop). Returns
## {"poor": bool (a pay: failed and stopped the rest), "shop": who, "scene": id, "rest": [actions]}.
static func run(actions: String) -> Dictionary:
	var out := {"poor": false, "shop": "", "scene": "", "rest": []}
	for a0 in actions.split(","):
		var a := a0.strip_edges()
		if a == "":
			continue
		var p := a.split(":")
		match p[0]:
			"qs":
				start(p[1])
			"qa":
				advance(p[1])
			"qt":
				advance(p[1], int(p[2]))
			"qc":
				# qc:id:n -- complete, taking gear n of the task's `choose` (a talk that ends a task with a keepsake)
				if p.size() > 2 and active(p[1]):
					q(p[1])["rw"] = offered_gear(p[1])
					complete(p[1], int(p[2]))
				else:
					complete(p[1])
			"qx":
				drop(p[1])
			"qp":
				choose(p[1], p[2])
			"att":
				add_att(p[1], int(p[2]))
			"give":
				var n := int(p[2]) if p.size() > 2 else 1
				Travel.give(p[1], n, false)          # the Satchel's feed shows it
			"grant":
				# grant:charm:else_item:n -- the charm if ItemDB knows it, else n of else_item
				grant({"charm": p[1], "else": {p[2]: int(p[3]) if p.size() > 3 else 1}} if p.size() > 2 else {"items": {p[1]: 1}})
			"pay":
				var cost := int(p[1])
				if Travel.count(ASH) < cost:
					out.poor = true
					return out
				Travel.take(ASH, cost, false)          # (14 Dec: Travel.take: the Satchel is told; saved here)
				save()
			"teach":
				# r35: teach:ward -- the story teaches a spell (kindling.gd teach)
				var ml := Engine.get_main_loop() as SceneTree
				var kn: Node = ml.get_first_node_in_group("progression") if ml else null
				if kn and kn.has_method("teach") and p.size() > 1:
					kn.call("teach", p[1])
			"shop":
				out.shop = p[1] if p.size() > 1 else "grisel"
			"scene":
				out.scene = p[1]
			_:
				(out.rest as Array).append(a)
	return out


## A quest condition term, or null when `key` is not one of ours.
static func term(key: String, val: String) -> Variant:
	var p := val.split(":")
	match key:
		"q":
			if p.size() > 1:
				return done(p[0]) or step(p[0]) >= int(p[1])
			return started(p[0])
		"qat":
			return active(p[0]) and p.size() > 1 and step(p[0]) == int(p[1])
		"qd":
			return done(p[0])
		"qp":
			return p.size() > 1 and pick(p[0]) == p[1]
		"qc":
			# a clue examined (a `clues` step: docs/QUEST_VERBS.md); stays true once the task is done
			return p.size() > 1 and found(p[0]).has("c:" + p[1])
		"att":
			return p.size() > 1 and att(p[0]) >= int(p[1])
		"ash":
			return Travel.count(ASH) >= int(val)
		"secret":
			var s: Variant = Travel.systems.get("secrets", {})
			if not (s is Dictionary) or p.size() < 2:
				return false
			var g: Variant = (s as Dictionary).get(p[0], {})
			return g is Dictionary and (g as Dictionary).has(p[1])
		"elite":
			# a named elite put down (encounters: Travel.systems.encounters.slain)
			var en: Variant = Travel.systems.get("encounters", {})
			var sl: Variant = (en as Dictionary).get("slain", {}) if en is Dictionary else {}
			return sl is Dictionary and (sl as Dictionary).has(val)
		"bells":
			return bells() >= int(val)
		"peal":
			return peal_open(int(val))
		"secrets":
			var s2: Variant = Travel.systems.get("secrets", {})
			var f: Variant = (s2 as Dictionary).get("found", {}) if s2 is Dictionary else {}
			return f is Dictionary and (f as Dictionary).size() >= int(val)
	return null


const TERMS := ["q", "qat", "qd", "qp", "qc", "att", "ash", "secret", "secrets", "elite", "bells", "peal"]


# --- the objective line -----------------------------------------------------------------------------

## The objective line's block for task `id` ({} when it is not under way): {id, text, still (the text with a full clock: what
## it says apart from the seconds running down), main: false, quest: true, title, n, of (0 = not counted), ready (only the
## turn-in left)}.
static func line(id: String) -> Dictionary:
	if not active(id):
		return {}
	var c := Chains.count_of(id, step(id), q(id))
	var full := q(id).duplicate()
	full.erase("left")
	return {"id": "quest:" + id, "text": Chains.step_text(id, step(id), q(id)), "still": Chains.step_text(id, step(id), full), "main": false, "quest": true,
		"title": String(Chains.QUESTS[id].name), "n": int(c[0]), "of": int(c[1]), "ready": ready(id)}


## The tracked task's block, as a list (one task is tracked; `limit` is kept for older callers).
static func lines(limit := 1) -> Array:
	var l := line(tracked_id())
	return [l] if not l.is_empty() and limit > 0 else []
