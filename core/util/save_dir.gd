extends RefCounted
## Where the player's files live: user:// by default. Tests and tools point every save at a scratch
## folder instead, so they can never write Luke's savegame.cfg / settings.cfg / codex.cfg:
##   godot --path . res://zz/some_test.tscn -- --save-dir=/private/tmp/scratch_saves
## (or the env var UMBRAL_SAVE_DIR). Read by Travel (savegame.cfg), Settings (settings.cfg) and
## CodexStore (codex.cfg) when they start. No class_name: preload by path.
##   const SaveDir := preload("res://core/util/save_dir.gd")

## three save slots: savegame.cfg lives in <dir>/slot_<n>/ (an old <dir>/savegame.cfg is copied into
## slot_1 on first launch: Travel._migrate_legacy). The Journal's codex.cfg is per slot too, but slot 1 keeps
## the original <dir>/codex.cfg (the Journal of every existing save, and CodexStore's test guard), slots 2 and 3
## use <dir>/slot_<n>/codex.cfg. Everything else (settings.cfg, hud.cfg, slots.cfg) is shared.
const SLOTS := 3

static var _dir: Variant = null
static var slot := 1                 ## the slot in play (Travel.use_slot sets it)


## The folder (ends in "/"): user:// unless a --save-dir / UMBRAL_SAVE_DIR override was given.
static func dir() -> String:
	if _dir == null:
		var d := OS.get_environment("UMBRAL_SAVE_DIR")
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--save-dir="):
				d = a.trim_prefix("--save-dir=")
		if d == "":
			_dir = "user://"
		else:
			_dir = d if d.ends_with("/") else d + "/"
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	return String(_dir)


## `file` inside dir(), e.g. path("settings.cfg"); a per-slot file inside the current slot's folder.
static func path(file: String) -> String:
	if file == "savegame.cfg" or (file == "codex.cfg" and slot > 1):
		return slot_path(slot, file)
	return dir() + file


## `file` of save slot `n`: <dir>/slot_<n>/<file>. The folder is made.
static func slot_path(n: int, file: String) -> String:
	var d := dir() + "slot_%d/" % n
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	return d + file


## Write `cfg` to `path` whole or not at all: quitting mid-write or a full disk leaves the old file, never half of a new
## one. Returns OK or the error.
static func save_atomic(cfg: ConfigFile, path: String, keep_bak := false) -> int:
	return write_atomic(cfg.encode_to_text().to_utf8_buffer(), path, keep_bak)


## The same as a worker's job (Travel.save_game): the answer goes into out[0]. `cfg` must be the job's own.
static func save_into(out: Array, cfg: ConfigFile, path: String, keep_bak: bool) -> void:
	out[0] = save_atomic(cfg, path, keep_bak)


## The same for bytes already made (no node and no static is touched, so a worker task may call it). The temp file's length is
## what says it was written: on a full disk ConfigFile.save, FileAccess.store_buffer and its get_error all answered OK over a
## file cut short, and the rename then put that over the good save. `keep_bak`: the file it replaces becomes <path>.bak, by a
## rename (a copy needs room of its own, and on a full disk came out cut short with no error). A crash between the two
## renames leaves the whole new file in <path>.tmp, which Travel reads before the .bak.
static func write_atomic(bytes: PackedByteArray, path: String, keep_bak := false) -> int:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		var oerr := FileAccess.get_open_error()
		push_error("SaveDir: could not open %s (error %d); the previous file stands" % [tmp, oerr])
		return oerr
	f.store_buffer(bytes)
	f.close()
	if FileAccess.get_size(tmp) != bytes.size():
		push_error("SaveDir: could not write %s whole (is the disk full?); the previous file stands" % tmp)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return ERR_FILE_CANT_WRITE
	if keep_bak and FileAccess.file_exists(path):
		move(path, path + ".bak")
	return move(tmp, path)


## A file that is there but cannot be read, moved out of the next write's way as <path>.damaged: writing over it lost whatever
## could still have been got out of it by hand.
static func set_aside(path: String) -> void:
	if FileAccess.file_exists(path) and move(path, path + ".damaged") == OK:
		push_warning("SaveDir: %s cannot be read; it is kept as %s.damaged" % [path, path.get_file()])


## Rename a file over another (all or nothing); a failure is logged.
static func move(from: String, to: String) -> int:
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))
	if err != OK:
		push_error("SaveDir: could not rename %s to %s (error %d)" % [from, to, err])
	return err
