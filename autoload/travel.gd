extends Node
## Cross-zone travel. Mirrors hand off spawn, facing, and Gloom; this autoload
## keeps them across change_scene_to_file and fades the glass between nights.

var pending := false
var returning := false
var gloom := 0.0
var wounds := 0.0                    ## r35: carried across a scene change with the Gloom
var hollow_count := 0
var spawn := Vector3.ZERO
var yaw := 0.0
var lit_by_path: Dictionary = {}
var area_lit: Dictionary = {}      ## "area_id/brazier" -> true; survives streaming and travel
var relics: Dictionary = {}        ## reliquary id -> chosen variant (StringName)
var seals_broken: Dictionary = {}  ## seal id -> true (WardSeal / EnemySpawner camps)
var bosses_slain: Dictionary = {}  ## boss id -> true (BossArena)
var items: Dictionary = {}         ## ItemDB id -> count (the Satchel)
var checkpoints: Dictionary = {}   ## scene path -> Vector3 (last kindled brazier's spawn point)
var saved_hollows := 0
## Loot bags still on the ground (core/items/loot_bag.gd): [{pos: Vector3, title, entries}]. Written with the
## save so a quit does not leave the piece in a bag that is gone, and Continue lays each one back.
var loot_bags: Array = []
var leaving := false               ## the game is closing: a bag the save kept is not poured on the way out
var _bag_restore_t := 0.0
var _to_lay: Array = []:            ## bags read from the save, laid back once (not the live record)
	set(v):
		_to_lay = v
		set_process(true)                   # (_process stops itself when nothing is owed)
var _wrote_ok := false             ## a write has succeeded this session: the .bak (the night before) stays as it is
## Per-system saved state for the living-world systems (docs/LIFE_PLAN.md): one sub-dictionary
## per system id ("progression", "village", "life", "secrets", "encounters"), saved in its own
## [systems] section. Each system reads/writes ONLY its own key; call save_game() after changing it.
var systems: Dictionary = {}
var story: Dictionary = {}         ## story state (core/story/story.gd): {"flags": {}, "picked": {}}; own [story] section

## Progress save (user://slot_<n>/savegame.cfg, see use_slot): kindles (hub + areas), relics, checkpoint, hollow count.
## Written ~0.6 s after any change (kill ash: ~10 s, see save_lazy) by a worker; read once at boot. Launch with
## `-- --fresh` to ignore it, `-- --save-dir=/scratch` to keep every save file there (tests).
const StateMigrate := preload("res://core/util/state_migrate.gd")
const HudPrefs := preload("res://ui/hud_prefs.gd")
const SaveDir := preload("res://core/util/save_dir.gd")
const MacHelpers := preload("res://core/util/mac_helpers.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")
const SLOTS := 3                     ## save slots: <dir>/slot_<n>/savegame.cfg
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const TickPhase := preload("res://core/util/tick_phase.gd")
var slot := 1                        ## the slot in play (use_slot); the last one used is remembered in slots.cfg
var forced_title := false            ## set by to_title(): ui/title_boot.gd shows the title even under a harness flag
var title_page := ""                 ## set before to_title() by the pause menu's Load Game: "continue" opens the slot list at once
var SAVE_PATH: String = SaveDir.path("savegame.cfg")
## Format version written to [progress] version. Readers take what they know from any version and
## carry the rest along: keys this build doesn't know (a newer build's, or a section another system
## adds) survive a save. Writes go to SAVE_PATH.tmp, then are renamed over the save (SaveDir.write_atomic); the save
## the session began with is kept as SAVE_PATH.bak and loaded if the main file is ever unreadable.
## Cost: a save asked for in play copies the state on the main thread and is encoded and written by a worker; it never
## walks the scene tree (lit braziers come from the Groups.BRAZIER registry) and never re-parses a file: whether the main
## file is a good save is remembered, not re-read.
const SAVE_VERSION := 2                ## 2: the Realm spread 1.5x (24 Nov): an older save's world points are mapped on load
const LAZY_S := 10.0                 ## kill ash: rides the next save, or this long at most
var _due := 0                        ## the tick (ms) the save asked for is written at, 0 = none: the soonest ask wins, and any save answers them all
var _task := -1                      ## the worker writing a save (a TaskLedger id), -1 = none
var _answer: Array = [OK]            ## what that write came to (SaveDir.save_into)
var _told := false                   ## the player knows the night is not being saved: said once, until a save is written again
var _save_missed := false            ## a save was asked for during a scene change: written when it ends
var _loaded_cfg: ConfigFile = null   ## the save as read: the keys this build does not know ride along from it (_snapshot)
var from_save := false               ## this session continues a save read from disk (not a new game)
var _main_ok: Variant = null         ## SAVE_PATH holds a good save: true/false once known, null = not checked
## Set by erase_save(): the running night still holds the old progress in its nodes (lit fires,
## systems, the story), so nothing more is written this session; the next launch starts clean.
var erased := false

var _fade_layer: CanvasLayer
var _fade: ColorRect
var _busy := false
var _awaiting_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_migrate_legacy()
	slot = clampi(int(_slots_cfg().get_value("slots", "last", 1)), 1, SLOTS)
	SaveDir.slot = slot
	SAVE_PATH = SaveDir.path("savegame.cfg")
	CodexStore.path = SaveDir.path("codex.cfg")      # (its own default is slot 1's: a run that skips the title kept slot 2's Journal there)
	if not (OS.is_debug_build() and "--fresh" in OS.get_cmdline_user_args()):
		load_game()
	Events.brazier_kindled.connect(func(_b: Node3D) -> void: save_soon())
	Events.seal_broken.connect(func(id: String) -> void:
		seals_broken[id] = true
		save_next())
	Events.boss_slain.connect(func(id: String) -> void:
		bosses_slain[id] = true
		save_next())
	_fade_layer = CanvasLayer.new()
	_fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_fade_layer.layer = 80
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0.06, 0.01, 0.03, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false                      # shown only while it fades: clear, it was still a full-screen blend every frame
	_fade_layer.add_child(_fade)
	add_child(_fade_layer)


func busy() -> bool:
	return _busy


func consume() -> void:
	pending = false


func go(path: String, at: Vector3, facing: float, player: Node) -> void:
	if _busy:
		return
	_busy = true
	pending = true
	returning = true
	spawn = at
	yaw = facing
	_awaiting_path = path
	_remember_kindles()
	if player and is_instance_valid(player):
		gloom = player.gloom
		wounds = player.wounds
		hollow_count = player.hollow_count
		saved_hollows = hollow_count               # (a window closed on the way saves what was carried)
	Events.interact_hint.emit("")

	# Hold black through the whole swap: a night can take seconds to dress.
	TaskLedger.load_request(path)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade.visible = true
	tw.tween_property(_fade, "color:a", 1.0, 0.45)
	await tw.finished

	var keep_mouse := Input.mouse_mode
	var packed := await _threaded_scene(path)
	if packed == null:
		Input.mouse_mode = keep_mouse
		await _fail_open("missing packed scene %s" % path)
		return

	_end_write()                               # the worker's save ends with the night that asked for it
	var old_scene := get_tree().current_scene
	var again := old_scene != null and old_scene.scene_file_path == path
	var err := get_tree().change_scene_to_packed(packed)
	if err != OK:
		Input.mouse_mode = keep_mouse
		await _fail_open("change_scene err=%s path=%s" % [err, path])
		return

	# a menu open as the night was left goes with it, and nothing else would lift its pause off the next night
	get_tree().paused = false
	# only now: cleared before the load, a load that failed left the wanderer in the old night with no safe light at all
	# (every lit fire still burning, none of them a refuge). The night that arrives registers its own after this.
	LightGrid.clear()
	Interiors.clear()                          # (9 Dec: it had no caller) the night left behind kept its rooms, and the next scene read them as its own indoors
	if again:
		# the same night begun again (the Deeper Night): the save still woke her at the last cycle's fire, and a death at this
		# arrival point (player.gd takes it as her checkpoint). One place now.
		checkpoints[path] = at
		_save_missed = true
	var arrived := await _wait_for_new_scene(old_scene, 30.0)
	if not arrived:
		Input.mouse_mode = keep_mouse
		await _fail_open("timeout waiting for %s" % path)
		return

	# Let the new Zone finish its first deferred dress ticks before revealing.
	await get_tree().create_timer(0.35).timeout
	Input.mouse_mode = keep_mouse
	var out := create_tween()
	out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	out.tween_property(_fade, "color:a", 0.0, 0.75)
	await out.finished
	_fade.visible = false
	_awaiting_path = ""
	_busy = false
	restore_kindles(get_tree().current_scene)  # before the save below, which records the fires it finds burning
	_flush_missed()
	print("Travel arrived ", path)


func _threaded_scene(path: String) -> PackedScene:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			return TaskLedger.load_get(path) as PackedScene
		if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			return load(path) as PackedScene
		await get_tree().process_frame
	return load(path) as PackedScene


func _wait_for_new_scene(old_scene: Node, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur != null and cur != old_scene:
			return true
	return false


func _fail_open(why: String) -> void:
	pending = false
	returning = false                  # (30 Nov, UI-34: left true, it swallowed the next zone's title card, ui/hud.gd _on_zone)
	_awaiting_path = ""
	push_error("Travel.go failed: ", why)
	Events.toast.emit("The way would not open.")
	var out := create_tween()
	out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	out.tween_property(_fade, "color:a", 0.0, 0.5)
	await out.finished
	_fade.visible = false
	_busy = false
	_flush_missed()


func _remember_kindles() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var path := scene.scene_file_path
	if path.is_empty():
		return
	if scene.has_meta(&"realm_built") and not scene.has_meta(&"realm_done") and lit_by_path.has(path):
		return                                  # the Realm is still building its fires: a save now (quitting on the loading screen) would keep only the few built so far
	var names := PackedStringArray()
	for node in _braziers(scene):
		if (node as Brazier).lit:
			names.append(node.name)
	lit_by_path[path] = names


## The braziers under `root`, in tree order, from the registry (Brazier joins Groups.BRAZIER in
## _ready) instead of walking ~9,500 nodes: that walk was 2 ms of every save.
func _braziers(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for node in get_tree().get_nodes_in_group(Groups.BRAZIER):
		if node is Brazier and root.is_ancestor_of(node):
			out.append(node)
	return out


func was_lit(b_name: String) -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	var names: PackedStringArray = lit_by_path.get(scene.scene_file_path, PackedStringArray())
	return b_name in names


func restore_kindles(root: Node) -> void:
	if root == null:
		return
	var path := root.scene_file_path
	var names: PackedStringArray = lit_by_path.get(path, PackedStringArray())
	if names.is_empty():
		return
	for node in _braziers(root):
		if node.name in names:
			(node as Brazier).kindle_quiet()


# --- progress save ---------------------------------------------------------------------------

## Put something in the Satchel. Unique kinds (relics, trophies) never stack past 1.
## `save` = write the save now (key items); else it rides the next save (`soon`: within 0.6 s;
## false = the caller schedules it, e.g. kill ash via save_lazy).
func give(id: String, amount := 1, save := true, soon := true) -> void:
	var kind := String(ItemDB.def(id).kind)
	var have := int(items.get(id, 0))
	var total := mini(have + amount, 1) if kind != "material" else have + amount
	if total == have:
		return
	items[id] = total
	Events.item_gained.emit(id, total - have, total)
	if save:
		save_game(true)
	elif soon:
		save_soon()


## Take `n` of `id` out of the Satchel: clamped at what is there, the entry erased at 0, a negative item_gained for
## whatever counts it (the Satchel's feed reads <= 0 as a spend, not a pickup), the save within 0.6 s (`save` false: the
## caller saves). True when all `n` were there. (14 Dec: code audit: seventeen spends wrote items[...] by hand; some
## let a count go negative, most told no one, and none erased an emptied entry.)
func take(id: String, n: int, save := true) -> bool:
	if n <= 0:
		return true
	var have := count(id)
	var left := maxi(0, have - n)
	if left > 0:
		items[id] = left
	else:
		items.erase(id)
	if have > left:
		Events.item_gained.emit(id, left - have, left)
		if save:
			save_soon()
	return have >= n


func count(id: String) -> int:
	return int(items.get(id, 0))


## Older saves knew relics and bosses but had no Satchel: fill it from what they did record.
func _migrate_items() -> void:
	if relics.has("bone"):
		items["bone_reliquary"] = 1
	for b in bosses_slain:
		if ItemDB.BOSS_TROPHY.has(b):
			items[ItemDB.BOSS_TROPHY[b]] = 1
	if bosses_slain.has("thornwarden") and not relics.has("thorn"):
		relics["thorn"] = &"splinter"


## Progress you can lose by quitting is progress lost: save on the way out too. Not from the title screen (30 Nov, UI-14:
## closing the window there wrote slot 1 from empty memory on a first launch, and the next launch lit "Continue" for
## "0 fires kindled"; save_game refuses); the night that led back to the title was saved on the way (the pause menu saves first).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leaving = true
	if (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED) and is_inside_tree():
		save_game()
	if what == NOTIFICATION_EXIT_TREE:
		_end_write()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		MacHelpers.reap()                      # after the save: up to 1.5 s of waiting on macOS's helpers must not come before it (perf audit PERF-16)


## The title screen is up (its first scene, ui/title_boot.tscn): no night is in play.
func on_title() -> bool:
	var sc := get_tree().current_scene if is_inside_tree() else null
	return sc != null and sc.scene_file_path == "res://ui/title_boot.tscn" and sc.get_node_or_null("TitleScreen") != null


## Every loot bag still standing: where it is and what is in it. Each is marked `kept` (its _exit_tree
## does not pour it while the game closes). When the game is closing and the bags are already freed,
## the last record stands.
func _collect_bags() -> void:
	if not is_inside_tree():
		return
	var out: Array = []
	for b: Node in get_tree().get_nodes_in_group("loot_bag"):
		if not is_instance_valid(b) or not b.is_inside_tree() or not (b is Node3D):
			continue
		var bag: Variant = b                   # loot_bag.gd (no class_name; it reads Travel, so no preload here)
		if not bag.can_interact():
			continue
		bag.kept = true
		out.append({"pos": (b as Node3D).global_position, "title": String(bag.title), "entries": (bag.entries as Array).duplicate(true)})
	out.append_array(_to_lay)                  # read from the save but not laid back yet: still owed
	if out.is_empty() and leaving:
		return
	loot_bags = out


## Runs only while something is owed: a save asked for or being written, a bag to lay back.
func _process(delta: float) -> void:
	if _task >= 0 and TaskLedger.done(_task):
		_end_write()
	if _due > 0 and Time.get_ticks_msec() >= _due:
		save_game(true)
	if not _to_lay.is_empty():
		_lay_bags(delta)
	elif _due == 0 and _task < 0:
		set_process(false)


func _lay_bags(delta: float) -> void:
	if _busy:
		return
	_bag_restore_t -= delta
	if _bag_restore_t > 0.0:
		return
	_bag_restore_t = TickPhase.next(_bag_restore_t, 0.5)
	# Continue: lay each saved bag back once the night has a wanderer and a gear service to lay it
	var gear: Variant = get_tree().get_first_node_in_group("gear")        # gear_runtime.gd (no class_name)
	if gear == null or get_tree().get_first_node_in_group(Groups.PLAYER) == null or get_tree().current_scene == null:
		return
	# once only: each laid bag joins the "loot_bag" group, which is what the next save records
	var saved := _to_lay
	_to_lay = []
	for r: Variant in saved:
		var b: Variant = gear.drop_bag((r as Dictionary).entries, (r as Dictionary).pos - Vector3(0, 0.05, 0), String((r as Dictionary).title))
		if b is Node:
			(b as Node).set("kept", true)


## Save now, and say whether it is written (the pause menu): a failure is told every time.
func save_now() -> bool:
	_told = false
	return save_game()


func save_soon() -> void:
	_ask(0.6)


## High-stakes moments (a boss slain, a seal broken, an elite's bounty): saved a breath later, not in the
## kill's own frame, so all that a kill sets off is in the one save. Quitting inside it still saves.
func save_next() -> void:
	_ask(0.05)


## Low-stakes changes (kill ash): ride whatever save comes next (kindle, rest, area change, quit),
## or LAZY_S at most.
func save_lazy() -> void:
	_ask(LAZY_S)


## A save within `sec` real seconds: pauses and slow motion do not stretch it.
func _ask(sec: float) -> void:
	var at := Time.get_ticks_msec() + int(sec * 1000.0)
	if _due == 0 or at < _due:
		_due = at
	set_process(true)


func note_checkpoint(scene_path: String, at: Vector3) -> void:
	if scene_path != "":
		checkpoints[scene_path] = at
		save_soon()


func checkpoint_for(scene_path: String) -> Vector3:
	return checkpoints.get(scene_path, Vector3.INF)


## Write the night to the slot. True: it is written (`in_play`: a worker has it; the frame does not wait for the encoding or
## the disk). False: nothing was, as no night is in play, a scene change holds it (it is written when that ends) or the disk
## refused it (the player is told, the save before it stands, and it is tried again within LAZY_S).
func save_game(in_play := false) -> bool:
	_due = 0
	if erased or forced_title or on_title():
		return false                         # (a save still owed on the title wrote over the slot Load Game went back for, or brought back one deleted there)
	var between := _awaiting_path != ""      # in the dark between two nights: a window closed there still saves
	if _busy and not (between and leaving):
		_save_missed = true
		return false
	if in_play and _task >= 0 and not TaskLedger.done(_task):
		_ask(0.0)                            # the last one is still being written: straight after it
		return true
	_end_write()
	var t0 := Time.get_ticks_usec()
	if not between:                          # (go() took these with it, and the scene now in the tree is not the one they are of)
		_remember_kindles()
		var p := get_tree().get_first_node_in_group(Groups.PLAYER)
		if p and "hollow_count" in p:
			saved_hollows = int(p.hollow_count)
	_collect_bags()
	var cfg := _snapshot()
	if _main_ok == null:
		_main_ok = _sound(SAVE_PATH) != null       # e.g. a --fresh run: the file on disk was never read
	var bak: bool = _main_ok and (not _wrote_ok or not FileAccess.file_exists(SAVE_PATH + ".bak"))     # once a session: the night before it started
	var gathered := Time.get_ticks_usec() - t0
	if gathered > 4000:
		print("SAVE slow: %.1f ms to gather" % (float(gathered) / 1000.0))
	if in_play:
		# high: a quit waits for it, and must not stand behind seconds of low-priority synthesis in the pool
		_task = TaskLedger.add(SaveDir.save_into.bind(_answer, cfg, SAVE_PATH, bak), "save", true)
		set_process(true)
		return true
	SaveDir.save_into(_answer, cfg, SAVE_PATH, bak)
	return _written()


## Wait for the save a worker has, if any, and take its answer.
func _end_write() -> void:
	if _task < 0:
		return
	TaskLedger.wait(_task)
	_task = -1
	_written()


func _written() -> bool:
	if int(_answer[0]) != OK:                # (SaveDir logged why)
		if not _told:
			_told = true
			Events.toast.emit("The night could not be saved. Is the disk full?")
		_ask(LAZY_S)
		return false
	_told = false
	_main_ok = true
	_wrote_ok = true
	return true


## The whole save as it stands now, shared with nothing: the night goes on changing its own while a worker writes this.
func _snapshot() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "version", SAVE_VERSION)     # first in the file: _sound reads it from one cut short
	if _loaded_cfg != null:
		for s: String in _loaded_cfg.get_sections():
			for k: String in _loaded_cfg.get_section_keys(s):
				if not cfg.has_section_key(s, k):
					cfg.set_value(s, k, _loaded_cfg.get_value(s, k))
	var rel := {}
	for k in relics:
		rel[k] = String(relics[k])
	var own := {"lit_by_path": _compact_kindles(), "area_lit": area_lit, "relics": rel, "checkpoints": checkpoints,
		"seals": seals_broken, "bosses": bosses_slain, "items": items, "loot_bags": loot_bags, "hollows": saved_hollows}
	own = own.duplicate(true)
	for k: String in own:
		cfg.set_value("progress", k, own[k])
	cfg.set_value("story", "state", story.duplicate(true))        # story agent: its own section (older saves lack it)
	cfg.set_value("systems", "state", systems.duplicate(true))
	return cfg


func load_game() -> void:
	var cfg := _read_save()
	if cfg == null:
		return
	_loaded_cfg = cfg
	from_save = true
	var format := _format(cfg)
	if format > SAVE_VERSION:
		push_warning("Travel: save is format %s (this build writes %d); unknown keys are kept" % [format, SAVE_VERSION])
	# every value is checked as it comes in: a hand-edited or damaged save loads what it can and
	# drops the rest, instead of a script error the first time something reads a wrong-typed entry
	lit_by_path = {}
	var lit := _dict(cfg, "lit_by_path")
	for k in lit:
		var names: Variant = lit[k]
		if (k is String or k is StringName) and (names is PackedStringArray or names is Array):
			var clean := PackedStringArray()
			for n: Variant in names:
				if n is String or n is StringName:
					clean.append(String(n))
			lit_by_path[String(k)] = clean
	area_lit = _flags(_dict(cfg, "area_lit"))
	relics.clear()
	var rel := _dict(cfg, "relics")
	for k in rel:
		if (k is String or k is StringName) and (rel[k] is String or rel[k] is StringName):
			relics[String(k)] = StringName(String(rel[k]))
	checkpoints = {}
	var cps := _dict(cfg, "checkpoints")
	for k in cps:
		if (k is String or k is StringName) and _sane_point(cps[k]):
			checkpoints[String(k)] = cps[k]
	seals_broken = _flags(_dict(cfg, "seals"))
	bosses_slain = _flags(_dict(cfg, "bosses"))
	items = {}
	var its := _dict(cfg, "items")
	for k in its:
		var n: Variant = its[k]
		if (k is String or k is StringName) and (n is int or n is float or (n is String and String(n).is_valid_int())):
			var c := clampi(int(n), 0, 999999)
			if c > 0:
				items[String(k)] = c
	_migrate_items()
	loot_bags = []
	var lb: Variant = cfg.get_value("progress", "loot_bags", [])
	if lb is Array:
		for r: Variant in lb:
			if r is Dictionary and (r as Dictionary).get("pos") is Vector3 and _sane_point((r as Dictionary).pos) and (r as Dictionary).get("entries") is Array:
				var ents: Array = []
				for e: Variant in (r.entries as Array):
					if e is Dictionary:          # a bag entry the bag code reads as a Dictionary: anything else is dropped, not a script error
						ents.append((e as Dictionary).duplicate(true))
				if not ents.is_empty():
					loot_bags.append({"pos": r.pos, "title": String(r.get("title", "the remains")), "entries": ents})
	_to_lay = loot_bags.duplicate(true)
	var hv: Variant = cfg.get_value("progress", "hollows", 0)
	saved_hollows = maxi(0, int(hv)) if (hv is int or hv is float) else 0
	var st: Variant = cfg.get_value("story", "state", {})
	story = (st as Dictionary).duplicate(true) if st is Dictionary else {}
	var sy: Variant = cfg.get_value("systems", "state", {})
	systems = (sy as Dictionary).duplicate(true) if sy is Dictionary else {}
	StateMigrate.run(story, systems)           # the keys added since the first saves: made, checked, repaired
	if format < 2:
		_migrate_spread()
	print("SAVE loaded: %d scenes with kindles, %d area fires, %d relics" % [lit_by_path.size(), area_lit.size(), relics.size()])


## A save from before the Realm spread 1.5x (24 Nov, docs/world_aaa/basis.md): its checkpoint in the night, its dropped bags
## and its ash heap were world points of the old Realm; each moves where its place went (RealmLayout.moved3: rigidly inside a
## place, spread elsewhere). Kindles, relics and quests are by name and need nothing.
func _migrate_spread() -> void:
	var main := "res://world/main.tscn"
	if checkpoints.has(main) and checkpoints[main] is Vector3:
		checkpoints[main] = RealmLayout.moved3(checkpoints[main])
	for r: Dictionary in loot_bags:
		r["pos"] = RealmLayout.moved3(r.pos)
	_to_lay = loot_bags.duplicate(true)
	var ash: Variant = systems.get("ash_mound")
	if ash is Dictionary and String((ash as Dictionary).get("scene", "")) == main and (ash as Dictionary).get("at") is Vector3:
		ash["at"] = RealmLayout.moved3(ash["at"])
	# the wanderer's own hand on the map (17 Nov, before the spread) and the horse's remembered place were left in the old
	# Realm: the trail and the cairns are flat [x, z, ...] (a break is -99999), a horse's place [x, z, heading]; the charcoal
	# sketch is drawn again from the moved trail (its version is cleared)
	for k: String in ["trail", "pins"]:
		var flat: Variant = story.get(k)
		if flat is Array or flat is PackedInt32Array:
			for i in range(0, int(flat.size()) - 1, 2):
				if int(flat[i]) != -99999:
					var q := RealmLayout.moved2(Vector2(float(flat[i]), float(flat[i + 1])))
					flat[i] = roundi(q.x)
					flat[i + 1] = roundi(q.y)
			story[k] = flat
	story.erase("sketch_v")
	var stable: Variant = systems.get("stable")
	if stable is Dictionary and (stable as Dictionary).get("left") is Dictionary:
		for spot: Variant in ((stable as Dictionary)["left"] as Dictionary).values():
			if spot is Array and (spot as Array).size() >= 2:
				var q2 := RealmLayout.moved2(Vector2(float(spot[0]), float(spot[1])))
				spot[0] = roundi(q2.x)
				spot[1] = roundi(q2.y)
	print("SAVE migrated to the spread Realm (format 1 -> 2)")


## Delete one save file if it is there; a failure is logged with the path and code.
func _remove_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("Travel: could not delete %s (error %d)" % [path, err])


## Wipe this slot's progress (settings menu). The running night keeps its state, so nothing more is
## written this session (`erased`); the settings menu then returns to the title screen (to_title), where
## the next use_slot starts clean and saving works again (r35 B10: the session used to go on, never saving).
func erase_save() -> void:
	_end_write()                         # (a worker's save landing after the files are gone would bring them back)
	_reset_progress()
	HudPrefs.forget()
	erased = true
	for suffix: String in ["", ".bak", ".tmp"]:
		_remove_file(SAVE_PATH + suffix)
	# the Journal keeps its own file: a full erase clears it too
	CodexStore.reset(true)


## Writes the save that was asked for while a scene change held the door.
func _flush_missed() -> void:
	if _save_missed:
		_save_missed = false
		save_game(true)


## Forget everything held in memory (not the files).
func _reset_progress() -> void:
	lit_by_path.clear()
	area_lit.clear()
	relics.clear()
	checkpoints.clear()
	seals_broken.clear()
	bosses_slain.clear()
	items.clear()
	loot_bags.clear()
	_to_lay.clear()
	saved_hollows = 0
	story.clear()
	systems.clear()
	_loaded_cfg = null
	from_save = false
	_main_ok = null
	_due = 0
	_save_missed = false


# --- save slots ---------------------------------------------------------------------------------

## Play slot `n` (1..SLOTS). `fresh`: a New Game: whatever the slot held is wiped first. Otherwise its save
## is loaded. Saving works again afterwards (an erased session is over).
func use_slot(n: int, fresh := false) -> void:
	_end_write()
	slot = clampi(n, 1, SLOTS)
	SaveDir.slot = slot
	SAVE_PATH = SaveDir.path("savegame.cfg")
	_reset_progress()
	erased = false
	_wrote_ok = false                    # this slot's .bak is its own night before: a write in another slot does not stand for it
	hollow_count = 0
	pending = false
	returning = false
	# the Journal follows the slot
	CodexStore.use_path(SaveDir.path("codex.cfg"), not fresh)
	if fresh:
		if _sound(SAVE_PATH) == null:
			SaveDir.set_aside(SAVE_PATH)     # (the title showed a save it could not read as an empty slot: nobody agreed to lose it)
		for suffix: String in ["", ".bak", ".tmp"]:
			_remove_file(SAVE_PATH + suffix)
		_remove_file(CodexStore.path)
	else:
		load_game()
	var c := _slots_cfg()
	c.set_value("slots", "last", slot)
	SaveDir.save_atomic(c, SaveDir.dir() + "slots.cfg")


## The title screen's line about slot `n`: {exists, text, fires, bosses, hollows}.
func slot_summary(n: int) -> Dictionary:
	var out := {"exists": false, "text": "", "fires": 0, "bosses": 0, "hollows": 0}
	var got := _best_save(SaveDir.slot_path(n, "savegame.cfg"))
	return out if got[0] == null else _summary(out, got[0], String(got[1]))


## The same line about the night in play, from memory: the pause menu read and parsed the whole save each time it opened.
func night_summary() -> Dictionary:
	_remember_kindles()
	return _summary({}, _snapshot(), SAVE_PATH)


func _summary(out: Dictionary, cfg: ConfigFile, p: String) -> Dictionary:
	var from_bak := p.ends_with(".bak")
	var fires := 0
	var lit: Variant = cfg.get_value("progress", "lit_by_path", {})
	if lit is Dictionary:
		for k in lit:
			if lit[k] is Array or lit[k] is PackedStringArray:
				fires += (lit[k] as Variant).size()
	var al: Variant = cfg.get_value("progress", "area_lit", {})
	if al is Dictionary:
		# an area fire (the ossuary gate) is also a lit brazier by name under its scene: count it once
		var named := {}
		if lit is Dictionary:
			for k2 in lit:
				if lit[k2] is Array or lit[k2] is PackedStringArray:
					for nm: Variant in lit[k2]:
						named[String(nm)] = true
		for ak in al:
			if not named.has(String(ak).get_file()):
				fires += 1
	var bs: Variant = cfg.get_value("progress", "bosses", {})
	var bosses: int = (bs as Dictionary).size() if bs is Dictionary else 0
	# (30 Nov, SYS-2: the Deeper Night clears this cycle's kills, so a finished save read "0 keepers slain"; the great
	# ones ever felled are kept in the progression state, and the story keeps "keeper" for the two seal bosses)
	var sys: Variant = cfg.get_value("systems", "state", {})
	var prog: Variant = (sys as Dictionary).get("progression", {}) if sys is Dictionary else {}
	var felled: Variant = (prog as Dictionary).get("felled", []) if prog is Dictionary else []
	if felled is Array:
		bosses = maxi(bosses, (felled as Array).size())
	var enc: Variant = (sys as Dictionary).get("encounters", {}) if sys is Dictionary else {}
	var ngc: int = int((enc as Dictionary).get("ng", 0)) if enc is Dictionary else 0
	var hv: Variant = cfg.get_value("progress", "hollows", 0)
	var hollows := int(hv) if (hv is int or hv is float) else 0
	# the file's day in the player's own time zone (30 Nov, UI audit: UTC, so near midnight the title showed the wrong day)
	var when := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(p) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60).substr(0, 10)
	var sv: Variant = cfg.get_value("story", "state", {})
	var cl: Variant = (sv as Dictionary).get("chronicle", []) if sv is Dictionary else []
	out["last"] = ""
	if cl is Array and not (cl as Array).is_empty() and (cl as Array).back() is Dictionary:
		var ce: Dictionary = (cl as Array).back()
		out["last"] = "Night %d: %s" % [int(ce.get("n", 1)), String(ce.get("t", ""))]
	out.exists = true
	out.fires = fires
	out.bosses = bosses
	out.hollows = hollows
	out.text = "%d fire%s kindled  ·  %d great one%s felled%s  ·  %s%s" % [fires, "" if fires == 1 else "s", bosses, "" if bosses == 1 else "s",
		("  ·  the Deeper Night" + ("" if ngc == 1 else " %d" % ngc)) if ngc > 0 else "", when, "  ·  from the backup" if from_bak else ""]
	out["backup"] = from_bak
	return out


func _slots_cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(SaveDir.dir() + "slots.cfg")
	return c


## Before slots there was one <dir>/savegame.cfg. The first launch with slots copies it into slot 1,
## keeping its .bak, and renames the old files to *.migrated: nothing is lost, and an erased slot 1 is
## not refilled from it. (The Journal's codex.cfg stays where it was: it is slot 1's.)
func _migrate_legacy() -> void:
	var legacy := SaveDir.dir() + "savegame.cfg"
	var s1 := SaveDir.slot_path(1, "savegame.cfg")
	if FileAccess.file_exists(legacy) and not FileAccess.file_exists(s1):
		for suffix: String in ["", ".bak"]:
			if FileAccess.file_exists(legacy + suffix):
				var cerr := SaveDir.write_atomic(FileAccess.get_file_as_bytes(legacy + suffix), s1 + suffix)
				if cerr != OK:
					push_error("Travel: could not copy %s to %s (error %d); the old file is left in place" % [legacy + suffix, s1 + suffix, cerr])
					continue                      # not renamed away: the next launch tries again
				var rerr := DirAccess.rename_absolute(ProjectSettings.globalize_path(legacy + suffix), ProjectSettings.globalize_path(legacy + suffix + ".migrated"))
				if rerr != OK:
					push_error("Travel: could not rename %s to .migrated (error %d)" % [legacy + suffix, rerr])


## The pause menu's Return to Title (it saves first) and Load Game (it does not), and anything else that ends a run: back to the title.
func to_title() -> void:
	_end_write()                         # the title reads the slots
	_due = 0
	forced_title = true                  # (from here save_game refuses: what the night pours out as it goes is not saved over what the player left)
	pending = false
	returning = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://ui/title_boot.tscn")


## A [progress] dictionary from the save, or {} if it is missing or the wrong type.
func _dict(cfg: ConfigFile, key: String) -> Dictionary:
	var v: Variant = cfg.get_value("progress", key, {})
	return v if v is Dictionary else {}


## An id -> true set (seals, bosses, area fires): string keys whose value is set; anything else dropped.
func _flags(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		var v: Variant = d[k]
		var on := bool(v) if (v is bool or v is int or v is float) else v != null
		if (k is String or k is StringName) and on:
			out[String(k)] = true
	return out


## A checkpoint the player can stand at: a finite Vector3 inside any world this game builds.
func _sane_point(v: Variant) -> bool:
	if not v is Vector3:
		return false
	var p: Vector3 = v
	return p.is_finite() and absf(p.x) < 5000.0 and absf(p.z) < 5000.0 and p.y > -200.0 and p.y < 2000.0


## Kindle memory without the scenes that have none lit (every test scene visited used to add one).
func _compact_kindles() -> Dictionary:
	var out := {}
	for k in lit_by_path:
		var names: Variant = lit_by_path[k]
		if not ((names is PackedStringArray or names is Array) and names.is_empty()):
			out[k] = names
	return out


## The save read from disk: the best of the three files (_best_save), null if there is none. A main file that is there but no
## use is moved aside, not written over.
func _read_save() -> ConfigFile:
	var got := _best_save(SAVE_PATH)
	var path := String(got[1])
	_main_ok = path == SAVE_PATH
	if _main_ok:
		return got[0]
	SaveDir.set_aside(SAVE_PATH)
	if path != "":
		push_warning("Travel: no whole save at %s; loaded %s" % [SAVE_PATH, path.get_file()])
	if path.ends_with(".tmp"):
		_main_ok = SaveDir.move(path, SAVE_PATH) == OK       # it is the save now: the next write begins by emptying the .tmp
	return got[0]


## [save, its path] for the save at `main`: the file itself, else the unfinished one beside it, else the backup; [null, ""] if
## none can be read.
func _best_save(main: String) -> Array:
	var thin: Array = [null, ""]               # an unfinished save without [story]/[systems]: the .bak is read first
	for path: String in [main, main + ".tmp", main + ".bak"]:
		var cfg := _sound(path)
		if cfg == null:
			continue
		if path.ends_with(".tmp") and not (cfg.has_section("story") and cfg.has_section("systems")):
			thin = [cfg, path]
			continue
		return [cfg, path]
	return thin


## The save in one file, or null when it is not there, cannot be read or was cut short. A file cut between two of its values
## still parses: every save since format 2 carries the story and the systems, so one without them is half a night.
func _sound(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK or not cfg.has_section("progress"):
		return null
	if _format(cfg) >= 2 and not (cfg.has_section_key("story", "state") and cfg.has_section_key("systems", "state")):
		return null
	return cfg


static func _format(cfg: ConfigFile) -> int:
	var v: Variant = cfg.get_value("progress", "version", 1)
	return int(v) if v is int or v is float else 1


## A system's saved state (created empty on first use). Mutate the returned dictionary in place.
func system_state(id: String) -> Dictionary:
	if not systems.has(id) or not (systems[id] is Dictionary):
		systems[id] = {}
	return systems[id]
