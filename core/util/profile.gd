extends RefCounted
## The player's profile: what belongs to the person, not to a save slot (profile.cfg beside settings.cfg). Today: how many
## times the night has been ended ("endings"), which a New Game reads to open differently (the second night's opening), and
## the best ride times of the road (see core/world/mount/courier.gd). Versioned: `version` is bumped when a key changes
## meaning, and a file that cannot be read is replaced by defaults, never an error.
## Load by path (no class_name): const Profile := preload("res://core/util/profile.gd")
##
## It outlives the slots (30 Nov, UI-16). Deleting a slot on the title (ui/title_screen.gd _delete_pressed) and Travel's
## erase_save remove that slot's savegame.cfg and codex.cfg only; profile.cfg is the person's, so a New Game after an ending
## still opens as the second night, whichever slot saw the ending and whether or not it still exists. What could lose the count
## was this file itself: one that could not be read (a crash mid-write on a disk without atomic renames, a hand edit) left
## the defaults in memory, and the next best time written over it with endings = 0. Now the last good file is kept as
## profile.cfg.bak and read when profile.cfg cannot be, the values are type-checked, and a file that still cannot be read is
## never written over (save() refuses until a readable copy exists or the game has a count of its own to keep).

const SaveDir := preload("res://core/util/save_dir.gd")
const FILE := "profile.cfg"
const VERSION := 1

static var endings := 0
static var best: Dictionary = {}          ## courier route id -> best seconds (and horse_race.gd's course keys)
static var _loaded := false
static var _unreadable := false           ## a profile.cfg (and its .bak) is on disk but neither could be read


static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_unreadable = false
	var path := SaveDir.path(FILE)
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		cfg = ConfigFile.new()
		if cfg.load(path + ".bak") != OK:
			_unreadable = FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
			if _unreadable:
				push_warning("Profile: %s cannot be read; it is kept as it is until the night has something new to write" % path)
			return
		push_warning("Profile: %s cannot be read; read its backup" % path)
	var e: Variant = cfg.get_value("profile", "endings", 0)
	endings = maxi(0, int(e)) if (e is int or (e is float and is_finite(e))) else 0
	var b: Variant = cfg.get_value("profile", "best", {})
	best = {}
	if b is Dictionary:
		for k: Variant in b:
			var v: Variant = (b as Dictionary)[k]
			if (k is String or k is StringName) and (v is float or v is int) and float(v) > 0.0:
				best[String(k)] = float(v)


## Write the profile. The file it replaces is kept as profile.cfg.bak first (when it could be read: a damaged file is
## not copied over the good backup).
static func save() -> void:
	ensure()
	var path := SaveDir.path(FILE)
	if not _unreadable and FileAccess.file_exists(path):
		var probe := ConfigFile.new()
		if probe.load(path) == OK:
			DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bak"))
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "version", VERSION)
	cfg.set_value("profile", "endings", endings)
	cfg.set_value("profile", "best", best)
	if SaveDir.save_atomic(cfg, path) == OK:
		_unreadable = false


static func note_ending() -> void:
	ensure()
	endings += 1
	save()


## Read the file again on the next ensure() (a test that changes the save dir, or profile.cfg edited by hand).
static func forget() -> void:
	_loaded = false
	endings = 0
	best = {}
