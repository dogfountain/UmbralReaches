extends Node
## The save, the Journal and travel at the worst moments (no world is built): a full disk, a file cut short, a quit in the dark
## between two nights, a save still queued when the slot changes, a menu open when the night is left.
##   HOME=<scratch> godot --headless --path . res://zz/worst_moments_test.tscn
## Ends: WORST MOMENTS PASS / WORST MOMENTS FAIL n
const SaveDir := preload("res://core/util/save_dir.gd")
const CodexStore := preload("res://core/world/realm/lore/codex_store.gd")
const StateMigrate := preload("res://core/util/state_migrate.gd")
const SessionState := preload("res://core/world/session_state.gd")
const Profile := preload("res://core/util/profile.gd")
const Combo := preload("res://core/skills/combo.gd")
const NIGHT := "user://tiny_night.tscn"
var bad := 0
var _toasts: PackedStringArray = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SaveDir._dir = "user://worst_moments/"         # never the player's own files, however this is started
	DirAccess.make_dir_recursive_absolute(_abs(SaveDir.dir()))
	Settings.PATH = SaveDir.path("settings.cfg")
	Travel._busy = false
	Events.toast.connect(func(t: String) -> void: _toasts.append(t))
	_full_disk()
	_cut_short()
	await _worker()
	await _queue()
	_quit_between()
	_on_the_way_to_the_title()
	_journal()
	_choices()
	_tasks()
	await _left_with_a_menu_open()
	Travel.use_slot(1, true)
	print("WORST MOMENTS PASS" if bad == 0 else "WORST MOMENTS FAIL %d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	print(("WORST ok   " if cond else "WORST FAIL ") + what)
	if not cond:
		bad += 1


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _rm(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(_abs(p))


func _ash(path: String) -> int:
	var c := ConfigFile.new()
	return int((c.get_value("progress", "items", {}) as Dictionary).get("grave_ash", 0)) if FileAccess.file_exists(path) and c.load(path) == OK else -1


## A write that fails: the save before it stands and the player hears of it.
func _full_disk() -> void:
	Travel.use_slot(1, true)
	Travel.items["grave_ash"] = 5
	_ok(Travel.save_game() and _ash(Travel.SAVE_PATH) == 5, "a save says it is written")
	var tmp := Travel.SAVE_PATH + ".tmp"
	Travel.items["grave_ash"] = 6
	DirAccess.make_dir_absolute(_abs(tmp))         # a folder where the temp file goes: it cannot be written
	_toasts.clear()
	_ok(not Travel.save_game(), "the disk refuses: the save says it failed")
	_ok(_ash(Travel.SAVE_PATH) == 5, "...the good save stands (%d)" % _ash(Travel.SAVE_PATH))
	Travel.save_game()
	_ok(_toasts.size() == 1, "...and the player is told, once (%s)" % [_toasts])
	_ok(not Travel.save_now() and _toasts.size() == 2, "...and again when it is asked for by hand")
	_ok(Travel._due > 0, "...and it is tried again by itself")
	DirAccess.remove_absolute(_abs(tmp))
	_ok(Travel.save_game() and _ash(Travel.SAVE_PATH) == 6, "room again: the next save is written")


## A save cut off at any byte loads the night before it, or itself where only its last line end is missing; never half a night.
func _cut_short() -> void:
	Travel.use_slot(1, true)
	var main := Travel.SAVE_PATH
	Travel.items["grave_ash"] = 40
	Travel.story["flags"] = {"arrived": true}
	Travel.system_state("progression")["xp"] = 111
	Travel.save_game()
	var before := FileAccess.get_file_as_bytes(main)
	Travel.items["grave_ash"] = 90
	Travel.system_state("progression")["xp"] = 222
	Travel.save_game()
	var whole := FileAccess.get_file_as_bytes(main)
	var half := 0
	for n in range(0, whole.size(), 7):
		_put(main, whole.slice(0, n))
		_put(main + ".bak", before)
		var got: Array = Travel._best_save(main)
		if got[0] == null or int(((got[0] as ConfigFile).get_value("systems", "state", {}) as Dictionary).get("progression", {}).get("xp", 0)) == 0:
			half += 1
	_ok(half == 0, "a save cut short anywhere: the backup is read, never a night without its tasks and levels (%d cuts of %d bytes got through)" % [half, whole.size()])
	_put(main, whole.slice(0, whole.size() / 3))
	Travel.use_slot(1)
	_ok(Travel.count("grave_ash") == 40, "...Continue lands on the night before")
	_ok(FileAccess.file_exists(main + ".damaged"), "...and what is left of the damaged save is kept")
	_rm(main + ".damaged")
	# nothing to fall back on: the slot reads as empty, and a New Game there does not wipe it
	_put(main, whole.slice(0, 40))
	_rm(main + ".bak")
	_ok(not bool(Travel.slot_summary(1).exists), "a save that cannot be read at all shows as an empty slot")
	Travel.use_slot(1, true)
	_ok(FileAccess.get_file_as_bytes(main + ".damaged").size() == 40, "...and a New Game over it keeps the file")
	_rm(main + ".damaged")
	# a save from before the tasks and systems had their sections is whole as it is
	var old := ConfigFile.new()
	old.set_value("progress", "version", 1)
	old.set_value("progress", "items", {"grave_ash": 3})
	old.save(main)
	_put(main + ".bak", before)
	Travel.use_slot(1)
	_ok(Travel.count("grave_ash") == 3, "an old save without those sections still loads itself")
	_rm(main + ".bak")


func _put(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


## A save nobody waits for is written by a worker, from the state as it was when it was asked for.
func _worker() -> void:
	Travel.use_slot(1, true)
	Travel.story["trail"] = range(4000)
	Travel.items["grave_ash"] = 7
	Travel.lit_by_path["res://world/main.tscn"] = PackedStringArray(["Sanctuary"])
	_ok(Travel.save_game(true), "a save in play goes to the worker")
	Travel.items["grave_ash"] = 8                       # the night goes on under it
	(Travel.story["trail"] as Array).clear()
	(Travel.lit_by_path["res://world/main.tscn"] as PackedStringArray).append("Shrine")
	for i in 600:
		if Travel._task < 0:
			break
		await get_tree().process_frame
	var c := ConfigFile.new()
	_ok(Travel._task < 0 and c.load(Travel.SAVE_PATH) == OK, "...and is taken in when it is done")
	_ok(_ash(Travel.SAVE_PATH) == 7 and ((c.get_value("story", "state", {}) as Dictionary).get("trail", []) as Array).size() == 4000
		and (c.get_value("progress", "lit_by_path", {}) as Dictionary).get("res://world/main.tscn") == PackedStringArray(["Sanctuary"]), "...with the state it was asked for")
	Travel.save_game(true)
	Travel.items["grave_ash"] = 9
	Travel.save_game()
	_ok(_ash(Travel.SAVE_PATH) == 9 and Travel._task < 0, "a quit on top of a worker's save: the newest is what stays")


func _queue() -> void:
	Travel.use_slot(1, true)
	Travel.items["grave_ash"] = 1
	Travel.save_lazy()
	Travel.save_soon()
	Travel.save_next()
	Travel.save_next()
	await _real(0.3)
	Travel._end_write()
	_ok(_ash(Travel.SAVE_PATH) == 1, "four asks: the soonest writes")
	_rm(Travel.SAVE_PATH)
	await _real(0.7)
	Travel._end_write()
	_ok(not FileAccess.file_exists(Travel.SAVE_PATH), "...and the others do not write again")
	# a save still queued when another slot is taken up
	Travel.save_game()
	Travel.items["grave_ash"] = 2
	Travel.save_soon()
	var one := Travel.SAVE_PATH
	Travel.use_slot(2, true)
	await get_tree().create_timer(0.8).timeout
	Travel._end_write()
	_ok(not FileAccess.file_exists(Travel.SAVE_PATH) and _ash(one) == 1, "a save queued in one slot writes in neither once another is taken up")


func _quit_between() -> void:
	Travel.use_slot(1, true)
	Travel.lit_by_path["res://world/main.tscn"] = PackedStringArray(["Sanctuary", "Shrine"])
	Travel.items["grave_ash"] = 12
	Travel._busy = true
	Travel.leaving = true
	_ok(not Travel.save_game() and not FileAccess.file_exists(Travel.SAVE_PATH), "held (a tool or a test): nothing is written, not even on the way out")
	Travel._awaiting_path = "res://world/main.tscn"
	Travel.save_game()
	var c := ConfigFile.new()
	_ok(c.load(Travel.SAVE_PATH) == OK and _ash(Travel.SAVE_PATH) == 12 and ((c.get_value("progress", "lit_by_path", {}) as Dictionary).get("res://world/main.tscn", []) as PackedStringArray).size() == 2,
		"the window closed in the dark between two nights: what was carried and kindled is saved")
	Travel._awaiting_path = ""
	Travel.leaving = false
	Travel._busy = false


## Load Game and Return to Title: what the night still asks for as it goes is not written over what the player left.
func _on_the_way_to_the_title() -> void:
	Travel.use_slot(1, true)
	Travel.items["grave_ash"] = 3
	Travel.save_game()
	Travel.items["grave_ash"] = 4
	Travel.forced_title = true
	Combo.count["SHATTER"] = 2
	_ok(not Travel.save_game() and not Travel.save_game(true) and _ash(Travel.SAVE_PATH) == 3, "on the way to the title nothing is saved")
	SessionState.reset_night()
	_ok(Combo.count.is_empty(), "...and the run's combo totals stay with the run")
	Travel.forced_title = false
	Combo.count["SHATTER"] = 2
	SessionState.reset_night()
	_ok(int(Combo.count.get("SHATTER", 0)) == 2, "a Deeper Night keeps them")
	Combo.reset()


## Settings and the profile: a file that cannot be read is kept aside, and what is written next does not go over it.
func _choices() -> void:
	for p: String in [Settings.PATH, SaveDir.path(Profile.FILE)]:
		_put(p, "[display\n\nfull".to_utf8_buffer())
	Settings.load_settings()
	Profile.forget()
	Profile.note_ending()
	_ok(FileAccess.file_exists(Settings.PATH + ".damaged") and FileAccess.file_exists(SaveDir.path(Profile.FILE) + ".damaged"), "unreadable settings and profile are kept aside")
	Profile.note_ending()
	_put(SaveDir.path(Profile.FILE), "[profile".to_utf8_buffer())
	Profile.forget()
	Profile.ensure()
	_ok(Profile.endings == 1, "the profile's backup is read (%d)" % Profile.endings)
	for f: String in [Settings.PATH, SaveDir.path(Profile.FILE)]:
		for s: String in ["", ".damaged", ".bak"]:
			_rm(f + s)
	Profile.forget()


func _tasks() -> void:
	var st := {"quests": {"a": {"s": 2, "d": false, "f": {"x": true}}, "b": 7, "c": {"s": "two", "f": 1}}}
	StateMigrate.run(st, {})
	var qs: Dictionary = st.quests
	_ok(not qs.has("b") and int(qs.a.s) == 2 and (qs.a.f as Dictionary).has("x") and int(qs.c.s) == 0 and qs.c.f is Dictionary, "damaged tasks are mended, the sound ones kept (%s)" % [qs])


func _journal() -> void:
	var p := "user://worst_codex.cfg"
	_put(p, "[codex]\n\nread={\"a\": 1, \"b\"".to_utf8_buffer())
	CodexStore.use_path(p)
	CodexStore.record_read("new")
	_ok(FileAccess.file_exists(p + ".damaged"), "a Journal that cannot be read is kept, not written over")
	var c := ConfigFile.new()
	c.set_value("codex", "version", 1)
	c.set_value("codex", "read", {"first": 1, "second": 4, "odd": "x", 5: 2})
	c.set_value("codex", "places", {"road": 6})
	c.save(p)
	CodexStore.use_path(p)
	CodexStore.record_read("third")
	_ok(CodexStore.read_in_order() == (["first", "second", "third"] as Array[String]) and int(CodexStore.read["third"]) == 7, "a Journal with junk in it keeps the rest, and the next page comes last (%s)" % [CodexStore.read])
	CodexStore.reset(true)
	_rm(p + ".damaged")
	CodexStore.use_path(SaveDir.path("codex.cfg"))


## Travel.go for real, between two empty nights. This test steps out of the way: a stand-in is the current scene.
func _left_with_a_menu_open() -> void:
	Travel.use_slot(1, true)
	var n := Node3D.new()
	n.name = "TinyNight"
	var ps := PackedScene.new()
	ps.pack(n)
	ResourceSaver.save(ps, NIGHT)
	n.free()
	var stand_in := Node3D.new()
	get_tree().root.add_child.call_deferred(stand_in)
	await get_tree().process_frame
	get_tree().current_scene = stand_in
	await Travel.go(NIGHT, Vector3(1, 2, 3), 0.0, null)
	_ok(get_tree().current_scene.scene_file_path == NIGHT and not Travel.busy(), "travel arrives")
	get_tree().paused = true                             # the map, opened as the bell rings
	await Travel.go(NIGHT, Vector3(4, 5, 6), 0.0, null)
	_ok(not get_tree().paused, "a menu open when the night is left does not leave the next one paused")
	Travel._end_write()
	_ok(Travel.checkpoint_for(NIGHT) == Vector3(4, 5, 6) and FileAccess.file_exists(Travel.SAVE_PATH), "the same night begun again wakes at its arrival, and that is saved")
	get_tree().paused = false
	var here := get_tree().current_scene
	_toasts.clear()
	await Travel.go("user://no_such_night.tscn", Vector3.ZERO, 0.0, null)
	_ok(get_tree().current_scene == here and not Travel.busy() and not Travel.pending and _toasts.size() == 1, "a night that cannot be loaded: still in the old one, able to go again, and told (%s)" % [_toasts])
	_rm(NIGHT)

## `sec` seconds by the clock on the wall, as the game's own guard counts them: a test runner's frames (--fixed-fps) run ahead of it.
func _real(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame
