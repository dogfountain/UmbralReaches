extends RefCounted
## The composed music's shelf (rendered offline by tools/music/build.py from the score and the CC0 sample libraries): OGG stems under
## res://art/audio/music/<piece>/<stem>.ogg, the pieces and their tempi listed in music_manifest.gd (generated).
## Everything here is a lookup: nothing renders or decodes on the main thread beyond Godot's own loader, and a piece whose files are
## not there is simply "not available", so callers fall back to today's synthesised stems.
##   MusicBank.available(id)            every stem of the piece exists
##   MusicBank.preload_async(id)        ask the resource loader (its own thread) for every stem now
##   MusicBank.ready(id)                every stem loaded, no wait on the main thread
##   MusicBank.stream(id, stem)         the AudioStreamOggVorbis (looping when the piece loops) or null
##   MusicBank.bar_sec(id) / info(id)   the tempo grid the director syncs transitions to
##   MusicBank.stinger(id)              a composed stinger's stream (stem "main") or null: CueBank plays it in place of the synth cue
## Load by path: const MusicBank := preload("res://core/audio/music_bank.gd")

const Manifest := preload("res://core/audio/music_manifest.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")
const DIR := "res://art/audio/music/"

static var _have := {}                  ## id -> bool (files exist), cached
static var _streams := {}               ## "id/stem" -> AudioStream


static func info(id: String) -> Dictionary:
	return Manifest.PIECES.get(id, {})


static func path_of(id: String, stem: String) -> String:
	return "%s%s/%s.ogg" % [DIR, id, stem]


static func available(id: String) -> bool:
	if _have.has(id):
		return _have[id]
	var inf := info(id)
	var ok := not inf.is_empty()
	if ok:
		for stem: String in (inf["stems"] as Dictionary):
			if not ResourceLoader.exists(path_of(id, stem)):
				ok = false
				break
	_have[id] = ok
	return ok


static func preload_async(id: String) -> void:
	if not available(id):
		return
	for stem: String in (info(id)["stems"] as Dictionary):
		var p := path_of(id, stem)
		if not _streams.has(id + "/" + stem) and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			TaskLedger.load_request(p)


static func ready(id: String) -> bool:
	if not available(id):
		return false
	for stem: String in (info(id)["stems"] as Dictionary):
		if _streams.has(id + "/" + stem):
			continue
		var st := ResourceLoader.load_threaded_get_status(path_of(id, stem))
		if st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			TaskLedger.load_request(path_of(id, stem))
			return false
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			return false
	return true


static func stream(id: String, stem: String) -> AudioStream:
	var k := id + "/" + stem
	if _streams.has(k):
		return _streams[k]
	if not available(id) or not (info(id)["stems"] as Dictionary).has(stem):
		return null
	var p := path_of(id, stem)
	var s: Resource = null
	if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
		s = TaskLedger.load_get(p)
	elif ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		s = load(p)                                 # never asked for ahead: a synchronous load (one stem, once)
	if s == null:
		return null
	if "loop" in s:
		s.set("loop", bool(info(id).get("loop", false)))
	_streams[k] = s
	return s as AudioStream


static func bar_sec(id: String) -> float:
	return float(info(id).get("bar_sec", 4.0))


static func stinger(id: String) -> AudioStream:
	if not id.begins_with("stinger_") or not available(id):
		return null
	return stream(id, "main")


## The night is leaving (ScoreDirector._exit_tree): drop the streams, and take back every stem the loader finished for a piece that
## was asked for ahead (preload_async) and never played: until it is taken the loader keeps it, a stem's OGG for the session.
static func release() -> void:
	for id: String in Manifest.PIECES:
		for stem: String in (Manifest.PIECES[id]["stems"] as Dictionary):
			var p := path_of(id, stem)
			if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
				TaskLedger.load_get(p)
	_streams.clear()
	_have.clear()
