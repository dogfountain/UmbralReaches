extends Node
## What gear, loot and haste promise (headless, no world):
##   godot --headless --path . res://zz/item_rules_test.tscn     (tools/run_tests.sh item_rules)
## A roll's pips, what a comparison says is lost, what a merchant will price, what a full satchel burns, what a quit keeps,
## what a summoned add teaches, and that no haste or longer burn is sold for nothing (Kindling.recovery).
## Holds Travel._busy (no save) and puts the state back after. Ends: ITEM RULES PASS  /  ITEM RULES FAIL n

const GearDB := preload("res://core/items/gear_db.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const GearRuntime := preload("res://core/items/gear_runtime.gd")
const GearDrop := preload("res://core/items/gear_drop.gd")
const LootBag := preload("res://core/items/loot_bag.gd")
const LootDB := preload("res://core/items/loot_db.gd")
const Vendor := preload("res://core/items/vendor.gd")
const DB := preload("res://core/life/progression/upgrade_db.gd")
const HearthDB := preload("res://core/life/progression/hearth_db.gd")
const HearthRT := preload("res://core/life/progression/hearth.gd")
const Kindling := preload("res://core/life/progression/kindling.gd")
const WardSkill := preload("res://core/life/progression/skills/ward.gd")

var fails := 0
var rng := RandomNumberGenerator.new()


func ok(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	Travel._busy = true
	var was := [Travel.systems, Travel.items]
	Travel.systems = {}
	Travel.items = {}
	rng.seed = 7
	_pips()
	_shown()
	_full_satchel()
	await _left_lying()
	_haste()
	_summoned()
	Travel.systems = was[0]
	Travel.items = was[1]
	print("ITEM RULES %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(0 if fails == 0 else 1)


func _pips() -> void:
	var bad := PackedStringArray()
	for a: String in GearDB.AFFIX:
		var r: Array = GearDB.AFFIX[a].roll
		var best := float(r[0]) if absf(float(r[0])) > absf(float(r[1])) else float(r[1])
		var worst := float(r[1]) if best == float(r[0]) else float(r[0])
		if GearDB.affix_tier([a, best]) != GearDB.TIERS or GearDB.affix_tier([a, worst]) != 1:
			bad.append(a)
	ok(bad.is_empty(), "every line's best roll shows %d pips and its worst one %s" % [GearDB.TIERS, bad])
	for id: String in DB.ELITE_CHARMS:
		ok(LootDB.item_quality(id) == 3, "%s is a Reliquary bounty" % id)


func _shown() -> void:
	var st := GearStats.state()
	GearStats.apply({"power": 1.0})
	var door := GearDB.make(rng, {"legend": "door_splinter", "uid": 1})
	var plain := GearDB.make(rng, {"slot": "focus", "rarity": 3, "uid": 2})
	st.bag = [door, plain]
	st.worn = {"focus": 1}
	var lost := GearStats.compare(plain, door, st).filter(func(l: Array) -> bool: return String(l[0]) == "flag")
	ok(lost.size() == 1 and not bool(lost[0][2]), "taking off a legend says what is lost: %s" % [lost])
	GearStats.apply({"power": 1.0, "door": true})
	ok(GearStats.compare(plain, door, st).all(func(l: Array) -> bool: return String(l[0]) != "flag"), "not when an oath gives the same")
	st.worn = {}
	for r: Dictionary in Vendor.sell_rows():
		if r.has("piece"):
			ok(bool(r.ok) == (int(r.piece.uid) == 2), "a merchant %s: %s" % ["prices it" if bool(r.ok) else "refuses it at once", r.name])


func _full_satchel() -> void:
	var st := GearStats.state()
	st.bag = []
	st.worn = {"focus": 9001, "vestment": 9001, "lantern": 9001, "girdle": 9001}
	var hallow := GearDB.make(rng, {"set": "bell", "slot": "girdle", "rarity": 2, "uid": 10})
	var named := GearDB.make(rng, {"named": "digger_glass", "uid": 11})
	(st.bag as Array).append_array([hallow, named])
	for i in GearDB.BAG_CAP - 2:
		(st.bag as Array).append(GearDB.make(rng, {"rarity": 3, "uid": 20 + i}))
	GearRuntime.store(GearDB.make(rng, {"rarity": 3, "uid": 100}))
	ok((st.bag as Array).has(hallow) and (st.bag as Array).has(named) and (st.bag as Array).size() == GearDB.BAG_CAP, "a full satchel burns a plain Reliquary piece before the only Hallowed one of a set or a name")
	var twin := GearDB.make(rng, {"set": "bell", "slot": "girdle", "rarity": 2, "uid": 12})
	GearRuntime.store(twin)
	ok((st.bag as Array).has(hallow) != (st.bag as Array).has(twin), "a second copy of it is the first to go")


## A quit or a return to the title with loot on the ground: the save's own record keeps it, nothing is poured or burnt.
func _left_lying() -> void:
	var st := GearStats.state()
	st.bag = []
	st.worn = {}
	var rt := GearRuntime.new()
	add_child(rt)
	var piece := GearDB.make(rng, {"rarity": 2, "uid": 50})
	rt.drop_at(piece, Vector3.ZERO)
	ok(GearRuntime.ground().size() == 1, "a piece on the ground is in the save")
	Travel.items.erase("ember_shard")
	Travel.forced_title = true
	for d in get_tree().get_nodes_in_group("gear_drop"):
		d.free()
	var bag: Node3D = LootBag.new()
	bag.set("entries", [{"kind": "item", "id": "ember_shard", "n": 3}])
	add_child(bag)
	bag.set("kept", true)
	bag.free()
	Travel.forced_title = false
	ok((st.bag as Array).is_empty() and Travel.count("ember_shard") == 0 and GearRuntime.ground().size() == 1, "back to the title: nothing is poured, the record stands")
	rt.free()
	add_child(GearRuntime.new())                    # Continue
	ok((st.bag as Array).size() == 1 and GearRuntime.ground().is_empty(), "the next night puts it in the satchel, once")
	await get_tree().process_frame


func _haste() -> void:
	var worst := 1.0
	for cd: float in [1.0, 0.8, 0.6, 0.4]:
		for life: float in [0.0, 4.0, 12.0]:
			var m := {"cd": cd, "ward_life": life}
			for r in [0, 1, 2, 3]:
				var back := Kindling.recovery(&"ward", 24.0, r, m)
				worst = minf(worst, 1.0 - (LanternWard.LIFE + WardSkill.burn_more(r, m)) / back)
				ok(is_equal_approx(WardSkill.burn_more(r, m), (3.0 if r >= 1 else 0.0) + life) and back - LanternWard.LIFE - WardSkill.burn_more(r, m) >= WardSkill.GAP - 0.001,
						"Ward %d, haste %.1f, +%d s: burns all of it, back in %.1f s" % [r, cd, int(life), back])
	print("  the Ward is dark at least %d%% of the time" % roundi(worst * 100.0))
	var door := {"cd": 0.8, "door": true, "step_evade_add": 0.1}
	var more := door.duplicate()
	more["step_cd"] = 0.8
	ok(is_equal_approx(Kindling.recovery(&"step", 2.1, 3, door), 1.05) and is_equal_approx(Kindling.recovery(&"step", 2.1, 3, more), 1.05), "the Step's window always closes")
	ok(Kindling.step_over(2.1, 3, more) > Kindling.step_over(2.1, 3, door) + 0.3, "haste past that is reach: %.1f m, %.1f m with the Ferrule" % [Kindling.step_over(2.1, 3, door), Kindling.step_over(2.1, 3, more)])
	ok(Kindling.step_over(2.1, 0, {}) == 0.0, "none of it without haste to spare")
	ok(is_equal_approx(Kindling.recovery(&"bolt", 0.28, 3, {"cd": 0.4}), 0.28 * Kindling.BOLT_LEAST), "haste on the held bolt stops at x%.1f" % Kindling.BOLT_LEAST)
	ok(HearthDB.past_height(HearthDB.WARD_FX, {}) == "" and HearthDB.past_height(HearthDB.WARD_FX, {"gloom_full": true}) != "", "a buyer past the Gloom's cap is told")


func _summoned() -> void:
	var h := HearthRT.new()
	add_child(h)
	var foe := Node3D.new()
	add_child(foe)
	var m0 := h.memory()
	foe.set_meta(&"summoned_by", "x")
	h._on_killed(foe)
	ok(h.memory() == m0, "a summoned add teaches nothing")
	foe.remove_meta(&"summoned_by")
	h._on_killed(foe)
	ok(h.memory() > m0, "a foe that came by itself does")
	h.free()
	foe.free()
