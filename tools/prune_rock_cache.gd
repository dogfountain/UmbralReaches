extends SceneTree
## Deletes the realm cache entries RockKit wrote before it drew the Blender rock library (docs/world_aaa/rocks_blender.md): RockKit no
## longer generates or caches meshes or hulls, so every entry whose recorded generator (gen_script) is rock_kit.gd is stale. Only those
## go; other generators' entries are not touched. Headless, quits itself.
##   godot --headless --path . --script res://tools/prune_rock_cache.gd -- --dir=<absolute folder> [--dry]
const OWNER := "res://core/world/realm/rock_kit.gd"


func _initialize() -> void:
	var dir := ""
	var dry := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.trim_prefix("--dir=").trim_suffix("/") + "/"
		elif a == "--dry":
			dry = true
	var da := DirAccess.open(dir) if dir != "/" else null
	if da == null:
		print("PRUNE_ROCK no such folder: ", dir)
		quit(1)
		return
	var seen := 0
	var gone := 0
	var bytes := 0
	for f in da.get_files():
		var ext := f.get_extension()
		if not ext in ["res", "bin"]:
			continue
		seen += 1
		var path := dir + f
		var owner := ""
		if ext == "res":
			var r := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			if r != null:
				owner = String(r.get_meta("gen_script", ""))
		else:
			var fa := FileAccess.open(path, FileAccess.READ)
			var d: Variant = fa.get_var() if fa != null else null
			if d is Dictionary:
				owner = String((d as Dictionary).get("gen_script", ""))
		if owner != OWNER:
			continue
		bytes += FileAccess.get_file_as_bytes(path).size()
		if dry or DirAccess.remove_absolute(path) == OK:
			gone += 1
	print("PRUNE_ROCK %s: %d entries read, %d RockKit entries %s (%.1f MB)" % [dir, seen, gone, "found" if dry else "deleted", bytes / 1048576.0])
	quit(0)
