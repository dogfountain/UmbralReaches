extends RefCounted
## Keeps what the game writes under user:// bounded (Luke, 24 Nov: "no ... disk leaks"). Two folders only grew:
##   user://logs/        Godot's own file log keeps 5 runs (debug/file_logging/max_log_files) but caps no file's size: a run that
##                       spams an engine error wrote 1.1-1.5 GB in a minute, four such runs held 5 GB (24 Nov). A rotated log
##                       (an earlier run's, never godot.log: that is this run's) over LOG_CAP_MB is deleted.
##   user://realm_cache/ the Realm's mesh cache misses (core/world/realm/gen_cache.gd): every generator edit left its old entries
##                       behind (8962 files, 1.5 GB on 23 Nov; 1.0 GB on 24 Nov). Over CACHE_CAP_MB the oldest entries (by write
##                       time) go until it is under CACHE_KEEP_MB: an entry still in use is rebuilt and written once more (fresh),
##                       a stale one is never rewritten, so the stale ones age out first.
## One worker task per run, started once the Realm is built (PerfWatch); nothing on the main thread but the start. `wait()` joins it
## (PerfWatch._exit_tree), so no task outlives the night. The shipped res:// cache is never touched.
## Load by path (no class_name): const DiskHygiene := preload("res://core/util/disk_hygiene.gd")

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")

const LOG_CAP_MB := 32
const CACHE_CAP_MB := 900
const CACHE_KEEP_MB := 700

static var _task := -1
static var report := {}                   ## what the last run did: {logs_freed_mb, cache_mb, cache_freed_mb, cache_files_freed}
static var _out: Array = [null]          ## the worker writes its report here; `report` is set from it on the main thread, after the wait (perf audit PERF-1)


## Start the trim on a worker (once a run). The paths are resolved here, on the main thread.
static func start() -> void:
	if _task >= 0:
		return
	var logs := ProjectSettings.globalize_path("user://logs/")
	var cache := ProjectSettings.globalize_path(GenCache.user_dir())
	_task = TaskLedger.add(_work.bind(logs, cache, _out), "disk_hygiene")


## Join the worker (the night is closing).
static func wait() -> void:
	if _task >= 0:
		TaskLedger.wait(_task)
		report = _out[0] if _out[0] is Dictionary else report
		_task = -2                        # (done for this run: start() does not run it again)


static func _work(logs: String, cache: String, out_box: Array) -> void:
	var out := {"logs_freed_mb": 0.0, "cache_mb": 0.0, "cache_freed_mb": 0.0, "cache_files_freed": 0}
	var da := DirAccess.open(logs)
	if da != null:
		for f in da.get_files():
			if f == "godot.log" or not f.ends_with(".log"):
				continue
			var sz := _size(logs + f)
			if sz > LOG_CAP_MB * 1048576 and DirAccess.remove_absolute(logs + f) == OK:
				out.logs_freed_mb += sz / 1048576.0
	da = DirAccess.open(cache)
	if da != null:
		var rows: Array = []                  # [mtime, bytes, path]
		var total := 0
		var old := int(Time.get_unix_time_from_system()) - 3600
		for f in da.get_files():
			if f == GenCache.MANIFEST:
				continue
			if ".tmp" in f:                   # a write in flight (another process's), or one a quit cut off an hour or more ago
				if FileAccess.get_modified_time(cache + f) < old:
					DirAccess.remove_absolute(cache + f)
				continue
			var sz := _size(cache + f)
			total += sz
			rows.append([FileAccess.get_modified_time(cache + f), sz, cache + f])
		out.cache_mb = total / 1048576.0
		if total > CACHE_CAP_MB * 1048576:
			rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
			for r: Array in rows:
				if total <= CACHE_KEEP_MB * 1048576:
					break
				if DirAccess.remove_absolute(String(r[2])) == OK:
					total -= int(r[1])
					out.cache_freed_mb += int(r[1]) / 1048576.0
					out.cache_files_freed += 1
	out_box[0] = out


static func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0
