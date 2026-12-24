extends Node
## The menus' cursors, sizes and presses, without the night (world-free, about ten seconds):
##   - the character screen's close hint stays clear of the tabs on the canvases a 1280 x 720, 1600 x 900 and 1920 x 1080 window get
##   - the Journal has a cursor before anything is found, turns the screen's page with A / D, and scrolls after its cursor
##   - the Kindling: a slot is picked by a press and not by passing over it, a rank bought low in the list leaves the list where it
##     was, Down visits every relic, Unremember asks first, and the longest spell's detail keeps its button on the page
##   - the Gear page: a sort or a filter takes the cursor with the chosen piece; every key chip lies on its own button
##   - a set piece's card in the loot window ends on the screen
##   - pads by name; mending counted right after lava, a death and the waking; narration waits under a menu; the credits asked
##     for under a menu play when it closes; no menu opens over the opening shot
##   HOME=<scratch>/home godot --headless --path . res://zz/ui_pages_test.tscn
## Never writes a save (Travel._busy). Ends: PAGES PASS  /  PAGES FAIL n

const Prog := preload("res://core/life/progression/progression.gd")
const DB := preload("res://core/life/progression/upgrade_db.gd")
const HearthDB := preload("res://core/life/progression/hearth_db.gd")
const GearDB := preload("res://core/items/gear_db.gd")
const GearStats := preload("res://core/items/gear_stats.gd")
const GearRuntime := preload("res://core/items/gear_runtime.gd")
const CharScreen := preload("res://ui/character_screen.gd")
const Growth := preload("res://ui/growth.gd")
const GearPanel := preload("res://ui/gear_panel.gd")
const Codex := preload("res://ui/codex.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const LoreIndex := preload("res://core/world/realm/lore/lore_index.gd")
const LootWindow := preload("res://ui/loot_window.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const MenuGate := preload("res://ui/menu_gate.gd")
const CombatText := preload("res://ui/combat_text.gd")
const Dialogue := preload("res://ui/dialogue.gd")

var fails := 0
var world: Node3D
var cs: CharScreen
var growth: Growth
var gear: GearPanel
var codex: Codex
var night: NightPanel


class FakePlayer extends Node3D:
	var wounds := 10.0
	var wounds_max := 120.0


class Bag extends Node3D:
	var title := "the remains"
	var entries: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Travel._busy = true
	Travel.story = {"flags": {"arrived": true, "met_keep": true}, "picked": {}}
	Travel.items = {"grave_ash": 3000, "relic_fragment": 60, "ember_shard": 70, "thorn_heart": 1}
	_run.call_deferred()


func ok(c: bool, what: String) -> void:
	print("  ok    " if c else "  FAIL  ", what)
	if not c:
		fails += 1


func _frames(n := 4) -> void:
	for i in n:
		await get_tree().process_frame


func _tap(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _canvas(w: int, h: int) -> void:
	get_window().content_scale_size = Vector2i(w, h)
	get_window().size = Vector2i(w, h)
	await _frames()


func _pad(on: bool) -> void:
	Settings.using_pad = on
	Settings.input_device_changed.emit(on)
	await _frames()


## Hearthward's own fire, for the pages that ask for it.
func _at_fire() -> void:
	var f := Node3D.new()
	world.add_child(f)
	f.position = Vector3(HearthDB.HOME.x, 0.0, HearthDB.HOME.y)
	growth._fire = f
	growth._rebuild()
	growth._show()
	await _frames()


func _run() -> void:
	world = Node3D.new()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	Prog.build(world)
	for script: GDScript in [Codex, load("res://ui/quest_log.gd"), load("res://ui/tally_panel.gd"), CharScreen]:
		world.add_child(script.new())
	night = NightPanel.new()
	world.add_child(night)
	cs = get_tree().get_first_node_in_group(&"character_screen") as CharScreen
	growth = get_tree().get_first_node_in_group(&"growth") as Growth
	gear = get_tree().get_first_node_in_group(&"gear_panel") as GearPanel
	codex = get_tree().get_first_node_in_group(&"codex") as Codex
	gear._doll._rig = CharacterRig.new()            # a stand-in, never in the tree: the real one bakes the wanderer's body
	var st := Travel.system_state("progression")
	st["known"] = ["tether", "well", "familiar", "peal", "storm", "knives"]
	st["taught"] = ["lance", "nova", "ward", "step"]
	st["ranks"] = {"bolt": 1}
	await _header()
	await _canvas(1600, 900)
	await _journal()
	await _kindling(st)
	await _gear_page()
	await _loot()
	_pads()
	await _mending()
	await _narration()
	await _credits()
	_gate()
	Travel._busy = true
	gear._doll._rig.free()
	print("PAGES PASS" if fails == 0 else "PAGES FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)


func _header() -> void:
	for size: Vector2i in [Vector2i(1440, 810), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		await _canvas(size.x, size.y)
		for pad: bool in [false, true]:
			cs.open_at("journal", "journal")
			await _pad(pad)
			var last: Control = cs._top_keys[1] if pad else cs._top_btns[-1]
			ok(last.get_global_rect().end.x < cs._hint.get_global_rect().position.x, "%s, %s: the close hint is clear of the tabs" % [size, "pad" if pad else "keys"])
			cs.close()
	await _pad(false)


func _journal() -> void:
	cs.open_at("journal", "journal")
	await _frames()
	ok(get_viewport().gui_get_focus_owner() is Button, "a new game's Journal has a cursor")
	await _tap(KEY_D)
	ok(cs.showing() == ["journal", "stories"], "D turns the screen's page (%s)" % [cs.showing()])
	await _tap(KEY_E)
	ok(cs.showing() == ["journal", "writings"], "and E goes on from there (%s)" % [cs.showing()])
	var i := 0
	for id: String in LoreIndex.texts():
		CodexStore.read[id] = i
		i += 1
	cs.open_at("journal", "writings")
	await _frames()
	for k in 30:
		await _tap(KEY_DOWN)
	var row := get_viewport().gui_get_focus_owner()
	ok(row != null and codex._list_scroll.get_global_rect().grow(1.0).encloses(row.get_global_rect()), "30 rows down the lit row is in view")
	CodexStore.read.clear()
	cs.close()


func _kindling(st: Dictionary) -> void:
	cs.open_at("kindling", "loadout")
	await _at_fire()
	growth.hover_card(growth._cards[2])
	await _frames()
	ok(growth._slot_pick == 1, "passing over a slot does not pick it")
	growth.click_card(growth._cards[2])
	await _frames()
	ok(growth._slot_pick == 3 and growth._cards[2].look == "owned", "a press picks it, and its plate says so")
	var foot := 0.0
	for i in growth._cards.size():
		if growth._cards[i].kind == "pick":
			growth._sel = i
			growth._show()
			await _frames(2)
			foot = maxf(foot, growth._foot.get_global_rect().end.y)
	ok(foot < 900.0 - 30.0, "every spell's detail leaves the button and the foot on the page (%.0f of 900)" % foot)
	cs.open_at("kindling", "spells")
	await _at_fire()
	for i in growth._cards.size():
		if growth._cards[i].kind == "rank" and growth._cards[i].id == "storm" and growth._cards[i].sub == 1:
			growth._sel = i
	growth._show()
	await _frames()
	var at := growth._scroll.scroll_vertical
	growth.act()
	await _frames()
	ok(DB.rank(st, "storm") == 1 and at > 0 and growth._scroll.scroll_vertical == at, "a rank bought low in the list: the list stays (%d, %d)" % [at, growth._scroll.scroll_vertical])
	cs.open_at("wanderer", "relics")
	await _frames()
	growth._sel = 0
	growth._show()
	var seen := {}
	for k in Growth.RELIC_ROWS.size() + 1:
		seen[growth._cards[growth._sel].id] = true
		await _tap(KEY_DOWN)
	ok(Growth.RELIC_ROWS.all(func(id: String) -> bool: return seen.has(id)), "Down visits every relic (%d of %d)" % [seen.size(), Growth.RELIC_ROWS.size()])
	st["memory"] = 3000
	st["paths"] = {"h_hands": 1}
	st["rested_xp"] = 1240
	cs.open_at("kindling", "paths")
	await _at_fire()
	ok(growth._d_btn.get_global_rect().end.x < 1600.0 - 30.0, "a rested Paths page is no wider than the window")
	growth._sel = growth._cards.size() - 1
	growth._show()
	growth.act()
	ok((st.paths as Dictionary).size() == 1, "Unremember asks first (%s)" % growth._d_btn.text)
	growth.act()
	ok((st.paths as Dictionary).is_empty(), "and does it at the second press")
	cs.close()


func _gear_page() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 12:
		GearRuntime.store(GearDB.make(rng, {"rarity": 1 + i % 3, "slot": GearDB.SLOTS[i % GearDB.SLOTS.size()], "set": "kindler"}))
	for id: String in ItemDB.DEFS:
		if String(ItemDB.def(id).get("kind", "")) == "relic":
			Travel.items[id] = 1
	cs.open_at("wanderer", "gear")
	await _frames(6)
	ok(gear._cell.get_combined_minimum_size().x < 1830.0, "every relic found: the page keeps its width (%.0f)" % gear._cell.get_combined_minimum_size().x)
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	for k: Key in [KEY_V, KEY_V, KEY_F, KEY_F, KEY_F]:
		await _tap(k)
		var at := get_viewport().gui_get_focus_owner() as GearPanel.SlotView
		ok(at != null and at.uid() == gear._sel_uid, "sort %d, filter '%s': the cursor is on the chosen piece" % [gear._sort, gear._filter])
	for b: Button in [gear._b_wear, gear._b_up, gear._b_forge, gear._b_line, gear._b_salv]:
		var chip := (b.get_meta(&"name") as Control).get_parent().get_child(1) as Control
		ok(not b.visible or chip.get_global_rect().end.x <= b.get_global_rect().end.x, "%s: its key chip lies on it" % (b.get_meta(&"name") as Label).text)
	cs.close()


func _loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := GearStats.state()
	for p: Dictionary in (st.bag as Array).duplicate():
		(get_tree().get_first_node_in_group(&"gear") as GearRuntime).equip(int(p.uid))
	var bag := Bag.new()
	world.add_child(bag)
	bag.entries = [{"kind": "gear", "piece": GearDB.make(rng, {"rarity": 3, "slot": "focus", "set": "kindler"})}]
	var lw := get_tree().get_first_node_in_group(&"loot_window") as LootWindow
	lw.open_bag(bag)
	await _frames(6)
	var r := lw._tip.get_global_rect()
	ok(r.position.y >= 0.0 and r.end.y <= 900.0, "a set piece's card stands on the screen (%.0f to %.0f of 900)" % [r.position.y, r.end.y])
	lw.close()


func _pads() -> void:
	for n: Array in [["Xbox Wireless Controller", "xbox"], ["Wireless Controller", "ps"], ["Sony Interactive Entertainment Wireless Controller", "ps"],
			["DualSense Wireless Controller", "ps"], ["Nintendo Switch Pro Controller", "nintendo"], ["Xbox Series X Controller", "xbox"]]:
		ok(KeyCap.family_of(String(n[0])) == String(n[1]), "%s is %s" % n)


func _golds(ct: CombatText) -> int:
	return ct._pops.filter(func(p: Dictionary) -> bool: return p.kind == "heal").size()


func _mending() -> void:
	var p := FakePlayer.new()
	p.add_to_group(Groups.PLAYER)
	world.add_child(p)
	var ct := CombatText.new()
	world.add_child(ct)
	await _frames()
	p.wounds += 18.0                                # lava, the pit's catch: the wound, then the signal
	Events.player_hurt.emit(18.0, Vector3.ZERO)
	await get_tree().create_timer(0.8).timeout
	Events.player_hurt.emit(500.0, Vector3.ZERO)    # a killing blow, then the waking
	p.wounds = p.wounds_max
	await _frames()
	p.wounds = 0.0
	Events.respawned.emit(Vector3.ZERO)
	await get_tree().create_timer(0.8).timeout
	ok(_golds(ct) == 0, "lava, a death and the waking show no mending")
	p.wounds = 40.0
	await _frames()
	p.wounds = 25.0
	await _frames()
	ok(_golds(ct) == 1, "a real mending still does")
	ct.queue_free()
	p.queue_free()


func _narration() -> void:
	var d := Dialogue.new()
	world.add_child(d)
	await _frames()
	d.narrate(["A line that waits for you."])
	await _frames()
	var left: float = d._sub_t
	get_tree().paused = true
	await get_tree().create_timer(0.5, true).timeout
	ok(is_equal_approx(d._sub_t, left) and not d._sub.visible, "under a menu the narration waits, unseen")
	get_tree().paused = false
	await _frames()
	ok(d._sub.visible and d._sub_t > 0.0, "and is there when it closes")
	d.queue_free()


func _credits() -> void:
	get_tree().paused = true
	night.show_credits()
	await _frames()
	ok(not night._open, "the credits do not open under a menu")
	get_tree().paused = false
	await _frames()
	ok(night._open and night._credits, "they play when it closes")
	night.close()


func _gate() -> void:
	ok(not MenuGate.blocked(world), "a menu may open in the night")
	var shot := Node.new()
	shot.add_to_group(&"opening_shot")
	world.add_child(shot)
	ok(MenuGate.blocked(world) and not MenuGate.blocked(world, true), "none over the opening shot but the pause page")
	shot.free()
