extends RefCounted
## Moves a save's tasks onto their current shape (30 Nov, ST-11: the ten regional long tasks and the seven favours were reshaped, and
## the four doors' payoffs were folded into their door tasks, so the step a save holds no longer means what it did). Pure and
## static over Travel.story; core/util/state_migrate.gd calls run() when a slot is loaded. Nothing here reads the quest data, so the
## tables below must be kept in step with quest_chains_regions*.gd, quest_chains_favours2.gd and quest_chains_doors.gd (the test
## zz/quest_migrate_test.gd checks them against the data).
##   Which entries move: each reshaped task's data carries `shape` (2); QuestBook.start stamps it on the entry as "v". An entry
##   without "v", or with a lower one, was begun on the old shape. So the migration runs once per entry, a save from this build is
##   never touched, and loading twice changes nothing.
##   A task under way goes to MAPS[id].map[old step] (a step that was cut lands on the next one kept, never behind where the player
##   stood, except where a step moved ahead of it: Wystan's and Marra's read their place first). The step's own counts ("n" marks or
##   kills, "o" an order's place, "left" a vigil's or a coal's seconds, "lamp_post" the last lit post) are kept only where the new
##   step is the same kind (`keep`), else cleared; found clues ("f") always stay. A finished task stays finished, its step set to the
##   new length. A pick ("p") is never changed, except a door's (below).
##   The doors: an old door task stood on visit, clues, vigil, place, turn-in; now visit, clues, place, vigil, the door's answer,
##   turn-in. Under way: DOOR_MAP. Finished, with its old payoff (`<door>_after`) also finished: done, its pick becomes "<pick>_take"
##   or "<pick>_leave" (the payoff's pick). Finished with the payoff under way: the door task opens again on the payoff's step
##   (ANSWER_MAP), so the watch or the reading is not lost; its turn-in then pays the joined reward (the door's own was paid before).
##   Finished with no payoff begun: stays done (the answer was a separate, optional task then). Every old payoff entry is removed.
## Load by path (no class_name): const QuestMigrate := preload("res://core/story/quest_migrate.gd")

const SHAPE := 2
## The step a save's counts belong to: cleared when the step's kind changes.
const PER_STEP := ["n", "o", "left", "lamp_post"]

## Old step -> new step; keep[i] = 1 when the new step is the same kind as old step i (its counts carry); size = the new length.
const MAPS := {
	"lanternwood_debt": {"map": [0, 1, 2, 3, 4, 4, 4, 5], "keep": [1, 1, 1, 1, 0, 0, 1, 1], "size": 6},   # clues track find lante clues vigil place turni -> clues track find lante place turni
	"cairn_count": {"map": [0, 2, 3, 4, 5, 5, 5, 6], "keep": [1, 1, 1, 1, 0, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues order track find lante place turni
	"oak_memory": {"map": [0, 0, 2, 3, 4, 5, 5, 6], "keep": [0, 1, 1, 1, 1, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> track vigil find lante clues place turni
	"brine_road": {"map": [0, 1, 3, 4, 5, 5, 5, 6], "keep": [1, 1, 1, 1, 0, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues track defen find lante place turni
	"arches_keeper": {"map": [0, 1, 2, 3, 4, 4, 5, 6], "keep": [1, 1, 1, 1, 0, 1, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues track find lante vigil place turni
	"rim_three": {"map": [0, 1, 2, 3, 4, 5, 5, 6], "keep": [1, 1, 1, 1, 1, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues track find lante clues place turni
	"quarry_step": {"map": [0, 1, 3, 4, 5, 5, 5, 6], "keep": [1, 1, 1, 1, 0, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues track slay find lante place turni
	"foundry_tenor": {"map": [0, 0, 1, 2, 3, 4, 5, 6], "keep": [0, 1, 1, 1, 1, 1, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> track find lante clues vigil place turni
	"rim_watch": {"map": [0, 2, 3, 4, 5, 5, 5, 6], "keep": [1, 1, 1, 1, 0, 0, 1, 1], "size": 7},   # clues track find lante clues vigil place turni -> clues vigil track find lante place turni
	"last_mile": {"map": [0, 0, 1, 2, 3, 4, 4, 5], "keep": [0, 1, 1, 1, 1, 0, 1, 1], "size": 6},   # clues track find lante clues vigil place turni -> track find lante clues place turni
	"bet_letter": {"map": [0, 1, 1, 2, 3], "keep": [1, 0, 1, 1, 1], "size": 4},   # find visit clues place turni -> find clues place turni
	"dorrit_ledger": {"map": [0, 2, 2, 3, 4], "keep": [1, 0, 1, 1, 1], "size": 5},   # find visit clues place turni -> find track clues place turni
	"gwyn_cob": {"map": [0, 1, 1, 3, 4], "keep": [1, 0, 1, 1, 1], "size": 5},   # find visit clues place turni -> find clues vigil place turni
	"tansy_stone": {"map": [1, 2, 2, 2, 3], "keep": [1, 0, 0, 1, 1], "size": 4},   # find visit clues place turni -> clues find place turni
	"marra_count": {"map": [0, 0, 0, 2, 3], "keep": [0, 0, 1, 1, 1], "size": 4},   # find visit clues place turni -> clues track place turni
	"gorse_eels": {"map": [0, 1, 1, 3, 4], "keep": [1, 0, 1, 1, 1], "size": 5},   # find visit clues place turni -> find clues order place turni
	"wystan_page": {"map": [0, 0, 0, 3, 4], "keep": [0, 0, 1, 1, 1], "size": 5},   # find visit clues place turni -> clues vigil find place turni
}

const DOORS := ["wr_door_kings", "ds_door_castellum", "ds_door_witch", "er_door_nave"]
const PAYOFF := "_after"
const DOOR_MAP := [0, 1, 2, 2, 3]      ## visit, clues, vigil, place, turnin -> visit, clues, PLACE, place->PLACE, turnin->VIGIL (the pick is made)
const DOOR_KEEP := [1, 1, 0, 0, 0]
const ANSWER_MAP := [3, 4, 5]          ## the payoff's vigil, place, turnin -> the door task's vigil, answer, turnin
const DOOR_SIZE := 6
const ANSWER_PICKS := ["take", "leave"]


## Move every old-shape entry in `story`. Returns how many entries were moved or removed (0 = nothing to do).
static func run(story: Dictionary) -> int:
	var qs: Variant = story.get("quests")
	if not (qs is Dictionary):
		return 0
	var quests := qs as Dictionary
	var moved := 0
	for id: String in MAPS:
		var e: Variant = quests.get(id)
		if e is Dictionary and _old(e as Dictionary):
			_reshape(e as Dictionary, MAPS[id] as Dictionary)
			moved += 1
	for door: String in DOORS:
		var dd: Variant = quests.get(door)
		var pd: Variant = quests.get(door + PAYOFF)
		if dd is Dictionary and _old(dd as Dictionary):
			_door(dd as Dictionary, pd as Dictionary if pd is Dictionary else {})
			moved += 1
		if quests.has(door + PAYOFF):
			quests.erase(door + PAYOFF)
			moved += 1
	return moved


static func _old(e: Dictionary) -> bool:
	return int(e.get("v", 1)) < SHAPE


static func _reshape(e: Dictionary, m: Dictionary) -> void:
	var map: Array = m.map
	var keep: Array = m.keep
	var size := int(m.size)
	if bool(e.get("d", false)):
		e["s"] = size
		_clear(e)
	else:
		var s := clampi(int(e.get("s", 0)), 0, map.size() - 1)
		var to := int(map[s])
		if int(keep[s]) == 1:
			_restep(e, to)
		else:
			_clear(e)
		e["s"] = to
	e["v"] = SHAPE


static func _door(e: Dictionary, pay: Dictionary) -> void:
	var pick := String(e.get("p", ""))
	if not bool(e.get("d", false)):
		var s := clampi(int(e.get("s", 0)), 0, DOOR_MAP.size() - 1)
		if int(DOOR_KEEP[s]) == 0:
			_clear(e)
		e["s"] = int(DOOR_MAP[s])
	elif pay.is_empty():
		e["s"] = DOOR_SIZE                                  # done, and the answer never begun: it stays done
		_clear(e)
	elif bool(pay.get("d", false)):
		e["s"] = DOOR_SIZE
		_clear(e)
		var ans := String(pay.get("p", ""))
		if pick != "" and ans in ANSWER_PICKS:
			e["p"] = pick + "_" + ans
	else:
		# the answer was under way: the door's task opens again where it stood
		var k := clampi(int(pay.get("s", 0)), 0, ANSWER_MAP.size() - 1)
		_clear(e)
		e["d"] = false
		e["s"] = int(ANSWER_MAP[k])
		if k == 0 and pay.has("left"):
			e["left"] = pay.left                             # the watch's seconds still to keep
		var ans2 := String(pay.get("p", ""))
		if k == ANSWER_MAP.size() - 1 and pick != "" and ans2 in ANSWER_PICKS:
			e["p"] = pick + "_" + ans2
		if pay.get("rw") is Array:
			e["rw"] = pay.rw                                 # the gear offered when the answer was taken up
		if pay.has("t"):
			e["t"] = pay.t                                   # the tracker's newest task: the one being played
	e["v"] = SHAPE


static func _clear(e: Dictionary) -> void:
	e["n"] = 0
	for k: String in PER_STEP:
		if k != "n":
			e.erase(k)


## The same kind of step under a new number: a lantern's last lit post names its step, so it moves with it.
static func _restep(e: Dictionary, to: int) -> void:
	var lp: Variant = e.get("lamp_post")
	if lp is Dictionary:
		(lp as Dictionary)["s"] = to
