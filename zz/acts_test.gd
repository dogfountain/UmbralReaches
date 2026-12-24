extends Node
## The night's acts as gates (core/story/acts.gd; docs/progression_critique.md), headless, no world:
##   godot --headless --path . res://zz/acts_test.tscn
##   stage      read from facts: arrival, Hearthward, the thorn door (three tasks + a fire, or level 4), the crypt
##              door, the peal, the far road, the door shut
##   tasks      a country opens with its act; two of its tasks at a time; finishing one reveals the next; a
##              conversation's own offer line is held back the same way
##   great ones in order, each a level and an item-level check; the first one tuned as a first fight
##   curve      100 + 40 L, the XP table's new rates
## The gates are switched on (Acts.force = 1: under a zz/ harness they are open by default). Never writes the save.
## Ends: ACTS TEST PASS  /  ACTS TEST FAIL n

const Acts := preload("res://core/story/acts.gd")
const Giver := preload("res://core/story/quest_giver.gd")
const Book := preload("res://core/story/quest_book.gd")
const Chains := preload("res://core/story/quest_chains.gd")
const QuestDB := preload("res://core/story/quest_db.gd")
const PathsDB := preload("res://core/life/progression/paths_db.gd")
const LevelDB := preload("res://core/life/progression/level.gd")
const Danger := preload("res://core/life/encounters/danger.gd")

var fails := 0
var _travel := {}


func ok(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	Travel._busy = true
	for k: String in ["seals_broken", "bosses_slain", "items", "story", "lit_by_path", "systems"]:
		_travel[k] = (Travel.get(k) as Dictionary).duplicate(true)
		Travel.set(k, {})
	Book.quiet = true
	await get_tree().process_frame
	Acts.force = 1
	_stage()
	_tasks()
	_great_ones()
	_curve()
	Acts.force = 0
	ok(Acts.stage({}) == Acts.NAMES.size() - 1 and Acts.why_not("thornwarden") == "", "gates off: every act open, no great one held")
	Acts.force = -1
	ok(not Acts.gates_on(), "under a zz/ harness the gates are open by default")
	for k: String in _travel:
		Travel.set(k, _travel[k])
	Book.quiet = false
	print("ACTS TEST %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _ws(flags := {"met_keep": true}, kindled := 0) -> Dictionary:
	return {"flags": flags, "kindled": kindled, "seals": Travel.seals_broken, "bosses": Travel.bosses_slain, "items": Travel.items}


func _mem(n: int) -> void:
	Travel.system_state("progression")["memory"] = n


func _stage() -> void:
	print("stage")
	ok(Acts.stage(_ws({})) == 0, "fresh: arrival")
	ok(Acts.stage(_ws()) == 1, "the keep spoken to: Hearthward")
	var one_time := Chains.ORDER.filter(func(id: String) -> bool: return String((Chains.QUESTS.get(id, {}) as Dictionary).get("repeat", "")) != "daily")
	for id: String in one_time.slice(0, 3):
		Book.start(id)
		Book.complete(id)
	ok(Acts.errands() == 3, "three tasks handed in (%d)" % Acts.errands())
	ok(Acts.stage(_ws()) == 1, "three tasks but no fire: still Hearthward")
	ok(Acts.stage(_ws({"met_keep": true}, 1)) == 2, "three tasks and a fire: the thorn door")
	Travel.story = {}
	_mem(640)
	ok(Acts.level() == 4 and Acts.stage(_ws()) == 2, "or the fourth level alone (level %d)" % Acts.level())
	_mem(0)
	Travel.seals_broken["oss_gallery"] = true
	ok(Acts.stage(_ws()) == 2, "an old save with a seal broken lands at the doors")
	Travel.seals_broken.clear()
	Travel.bosses_slain["thornwarden"] = true
	ok(Acts.stage(_ws()) == 3, "the Thornwarden down: the crypt door")
	Travel.bosses_slain["bone_abbot"] = true
	ok(Acts.stage(_ws()) == 4, "both keepers down: the peal")
	# 30 Nov (fix_01_story.md "Tests to run": stages 5/6/7 are the Anchoress, the Crown and the Warden, not a bell)
	Book.start(String(Chains.BELLS[0]))
	Book.choose(String(Chains.BELLS[0]), "rung")
	ok(Acts.stage(_ws()) == 4, "a bell answered moves no act: still the Vow")
	Travel.bosses_slain["r37_anchoress"] = true
	ok(Acts.stage(_ws()) == 5, "the Anchoress down: the Voice")
	Travel.bosses_slain["r37_hierarch"] = true
	ok(Acts.stage(_ws()) == 6, "the Speaking Crown down: the door")
	Travel.bosses_slain["ascended_warden"] = true
	ok(Acts.stage(_ws()) == 7, "the Warden down: the door shut")
	Travel.bosses_slain.clear()
	Travel.story = {}
	ok(QuestDB.test("stage:1", _ws()) and not QuestDB.test("stage:2", _ws()) and QuestDB.audit_cond("stage:2,level:4") == "", "stage:n and level:n terms")


func _offered(zone: String, ws: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in Chains.ORDER:
		if String((Chains.QUESTS.get(id, {}) as Dictionary).get("zone", "")) == zone and Acts.windowed(id) and Giver.available(id, null, ws):
			out.append(id)
	return out


## The most tasks any one giver has in `ids` (Acts.WINDOW is per giver).
func _most_per_giver(ids: Array[String]) -> int:
	var per := {}
	for id: String in ids:
		var g := Chains.giver(id)
		per[g] = int(per.get(g, 0)) + 1
	var most := 0
	for g: String in per:
		most = maxi(most, int(per[g]))
	return most


func _tasks() -> void:
	print("tasks")
	var ws := _ws()
	ok(not Giver.available("edda_tongs", null, _ws({})), "nothing before the keep")
	ok(Acts.quest_stage("thorn_door") == 2 and not Giver.available("thorn_door", null, ws), "the Thornwood's tasks wait for the thorn door")
	# 30 Nov (fix_01_story.md "Quest unlock trees"): Hearthward opens on the keep's errand alone (unwindowed); Hild's, Abel's
	# and the keep's tab follow it (avail qd:keg_thief), Fennick's coal a lit fire
	ok(Giver.available("keg_thief", null, ws) and _offered("hearth", ws).is_empty(), "Hearthward opens on the keep's errand alone %s" % [_offered("hearth", ws)])
	Book.start("keg_thief")
	Book.complete("keg_thief")
	ws = _ws({"met_keep": true}, 1)
	# 30 Nov (fix_01_story.md: WINDOW is per giver and 1): each person offers one thing at a time
	var hearth := _offered("hearth", ws)
	ok(hearth.size() >= 1 and _most_per_giver(hearth) <= Acts.WINDOW, "Hearthward: each giver shows at most %d task at once %s" % [Acts.WINDOW, hearth])
	var far := 0
	for id: String in Chains.ORDER:
		if Acts.quest_stage(id) >= 3 and Giver.available(id, null, ws):
			far += 1
	ok(far == 0, "no task past the thorn door is offered in Hearthward's act (%d)" % far)
	for id: String in hearth:
		Book.start(id)
	ok(_offered("hearth", ws).is_empty(), "each giver's task under way: none offers a second")
	if hearth.is_empty():
		return
	Book.complete(hearth[0])
	var next := _offered("hearth", ws)
	ok(_most_per_giver(next) <= Acts.WINDOW and next.filter(func(id: String) -> bool: return id in hearth).is_empty(), "one handed in: no task under way offered again, one at most per giver %s" % [next])
	ok(Giver.line_held("!q:thorn_door,flag:met_keep", null, ws), "a conversation's offer of a Thornwood task is held back")
	ok(not Giver.line_held("!q:keg_thief,flag:met_keep", null, ws), "...the keep's own errand is not")
	_mem(640)
	ok(Giver.available("thorn_door", null, _ws()) and not Giver.line_held("!q:thorn_door", null, _ws()), "the thorn door open: the Thornwood offers")
	_mem(0)
	Travel.story = {}


func _great_ones() -> void:
	print("great ones")
	ok(Acts.why_not("thornwarden").contains("level 5"), "the Thornwarden waits for level 5: %s" % Acts.why_not("thornwarden"))
	_mem(900)
	# 30 Nov (fix_01_story.md: the gear check warns, why_not no longer says "item level")
	ok(Acts.level() == 5 and Acts.why_not("thornwarden") == "" and Acts.gear_warning("thornwarden").contains("item level %d " % int(Acts.BOSSES.thornwarden.ilvl)), "level 5, no gear: he wakes, with the gear warning (%s)" % Acts.gear_warning("thornwarden"))
	var st := Travel.system_state("gear")
	st["bag"] = []
	st["worn"] = {}
	for slot: String in ["focus", "vestment", "lantern", "girdle"]:
		st.worn[slot] = st.bag.size() + 1
		st.bag.append({"uid": st.worn[slot], "slot": slot, "rarity": 1, "level": 0, "aff": [], "set": "", "legend": ""})
	ok(Acts.gear() == 15 and Acts.why_not("thornwarden") == "" and Acts.gear_warning("thornwarden") == "", "a Kindled piece in every slot (item level %d): no warning" % Acts.gear())
	ok(Acts.why_not("bone_abbot").contains("Thornwarden falls first"), "the Bone Abbot waits for the Thornwarden: %s" % Acts.why_not("bone_abbot"))
	Travel.bosses_slain["thornwarden"] = true
	ok(Acts.why_not("bone_abbot").contains("level 9"), "...then for level 9")
	ok(Acts.why_not("r37_anchoress").contains("Bone Abbot falls first") and Acts.why_not("ascended_warden").contains("Bone Abbot"), "the Anchoress and the Warden wait for the Abbot")
	Travel.bosses_slain["bone_abbot"] = true
	# 30 Nov (fix_01_story.md: the Warden waits for all four)
	ok(Acts.why_not("ascended_warden").contains("Anchorholds"), "the Warden waits for the Anchoress too: %s" % Acts.why_not("ascended_warden"))
	Travel.bosses_slain["r37_anchoress"] = true
	ok(Acts.why_not("ascended_warden").contains("Siege Lines"), "...and for the Speaking Crown: %s" % Acts.why_not("ascended_warden"))
	Travel.bosses_slain["r37_hierarch"] = true
	ok(Acts.why_not("ascended_warden").contains("level %d " % int(Acts.BOSSES.ascended_warden.level)), "then the Warden wants his level: %s" % Acts.why_not("ascended_warden"))
	ok(Danger.boss_level(get_tree(), "bone_abbot") == 9 and Acts.note("thornwarden").contains("level 5") and Acts.note("thornwarden").contains("item level %d " % int(Acts.BOSSES.thornwarden.ilvl)), "the map and the danger plate read the checks")
	var levels: Array = []
	for id: String in ["thornwarden", "bone_abbot", "r37_anchoress", "r37_hierarch", "ascended_warden"]:
		levels.append(int(Acts.BOSSES[id].level))
	var rising := true
	for i in range(1, levels.size()):
		rising = rising and int(levels[i]) > int(levels[i - 1])
	ok(rising, "each great one asks more than the last %s" % [levels])
	var e := Enemy.new()
	e.max_hp = 600
	e.hp = 600.0
	e.poise = 132.0
	Acts.tune(e, "thornwarden")
	ok(e.max_hp == 300 and is_equal_approx(e.hp, 300.0) and is_equal_approx(e.poise, 66.0) and is_equal_approx(e.dmg_mult, 0.7), "the first great one is a first fight: 300 hp, x0.7 damage (%d, %.2f)" % [e.max_hp, e.dmg_mult])
	e.free()
	Travel.bosses_slain.clear()
	Travel.systems.erase("gear")
	_mem(0)


func _curve() -> void:
	print("curve")
	ok(PathsDB.need(0) == 100 and PathsDB.need(10) == 500, "need(L) = 100 + 40 L")
	var at := {5: 900, 9: 2340, 13: 4420, 15: 5700, 18: 7920, 30: 20400}
	for lv: int in at:
		ok(int(PathsDB.level_of(int(at[lv])).level) == lv and int(PathsDB.level_of(int(at[lv]) - 1).level) == lv - 1, "level %d at %d" % [lv, at[lv]])
	ok(LevelDB.xp_for("kill") == 2 and LevelDB.xp_for("discover") == 15 and LevelDB.xp_for("discover_spot") == 5 and LevelDB.xp_for("boss") == 400, "the XP table's rates")
	ok(LevelDB.xp_for("tough") == 4 and LevelDB.xp_for("tough", 1) == 4 and LevelDB.xp_for("tough", 5) == 8 and LevelDB.xp_for("elite", 5) == LevelDB.XP.elite, "a tough foe teaches more on deeper ground, a named one its own")
	ok(LevelDB.quest_xp(20) == 54, "a task still pays 24 + 1.5 x its ash (%d)" % LevelDB.quest_xp(20))
