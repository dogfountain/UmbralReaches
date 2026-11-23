extends Node
## GenCache housekeeping: size per generator, stale entries (generator edited or deleted since the
## entry was written), duplicate geometry. `--prune` deletes the stale entries of the shipped cache (dev only);
## `--prune-user` those of the user cache too (it only grows: 8962 files, 1.5 GB on 23 Nov).
##   godot --headless --path . res://zz/storage_cache.tscn [-- --prune] [--prune-user]
const GenCache := preload("res://core/world/realm/gen_cache.gd")


func _ready() -> void:
	var prune := "--prune" in OS.get_cmdline_user_args()
	var prune_user := "--prune-user" in OS.get_cmdline_user_args()
	for dir: String in [GenCache.RES_DIR, GenCache.user_dir()]:
		var r := GenCache.report(dir)
		print("CACHE %s  %d files  %.2f MB" % [dir, int(r.files), int(r.bytes) / 1048576.0])
		var rows: Dictionary = r.by_script
		for k: String in rows:
			print("  %-48s %4d files %7.2f MB" % [k, int(rows[k][0]), int(rows[k][1]) / 1048576.0])
		print("  stale: %d   duplicate geometry: %d" % [(r.stale as Array).size(), (r.dupes as Array).size()])
		for d: Array in r.dupes:
			print("    dupe %s == %s" % [d[0], d[1]])
		if (prune and dir == GenCache.RES_DIR) or (prune_user and dir == GenCache.user_dir()):
			print("  pruned %d stale entries" % GenCache.prune(dir))
	print("STORAGE_CACHE done")
	get_tree().quit()
