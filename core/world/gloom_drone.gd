extends RefCounted
## The low drone that comes into the night as the Gloom rises (Ambience.gloom, core/world/gloom_world.gd): a
## twelve-second loop of a low fifth-less cluster, two close pitches that beat against each other, a hollow
## octave above and a slow swell. Every partial completes whole cycles in the loop, so it seams silently.
## Synthesised once at 11 kHz (nothing in it sits above 300 Hz): about 130,000 samples. Five sines a sample in
## GDScript is ~60 ms, not "a few": built on the main thread when the Gloom first rose it froze that frame (perf tour
## hitch log, 16 Nov: 62.9 ms of scripts). `request()` builds it on a worker thread; `ready_stream()` hands it over.

const TaskLedger := preload("res://core/util/task_ledger.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://core/world/gloom_drone.gd"
const RATE := 11025
const LEN_S := 12.0
const KEY := "gloom_drone|11025|12"     ## its samples in GenCache (salted by this file's source): built once, not every boot (30 Nov)

static var _task := -1
static var _made: AudioStreamWAV        ## main thread only: taken from _built once the task is completed
static var _built: AudioStreamWAV       ## the worker's result (read only after the task completed)
static var _stop := false               ## set before release() waits: the worker's loop ends early and builds nothing
static var _fresh := false              ## _made was built this run (stored in GenCache at release(), not in play)


## Start the build on a worker thread (once; Ambience calls it as the night starts).
static func request() -> void:
	if _task >= 0 or _made != null:
		return
	var hit: Variant = GenCache.load_var(KEY, SELF)
	if hit is PackedByteArray and (hit as PackedByteArray).size() == int(RATE * LEN_S) * 2:
		_made = _wav(hit)
		return
	_stop = false
	# (30 Nov, perf audit PERF-1: through the ledger, and a static method rather than a lambda, which held this script
	# in the pool until a wait: one never waited for was freed after GDScript had shut down, the crash on quit)
	_task = TaskLedger.add(_build, "gloom drone")


static func _build() -> void:
	_built = make()


## The night is torn down (Ambience._exit_tree): the stream leaves the static before the audio server goes (a static
## AudioStream outlived it at quit: a crash in the exit path, fight bench 16 Nov).
static func release() -> void:
	if _task >= 0:
		_stop = true
		TaskLedger.wait(_task)
		_task = -1
	if _fresh and _made != null:
		GenCache.save_var(KEY, SELF, _made.data)
	_fresh = false
	_stop = false
	_built = null
	_made = null


## The built stream, or null while the worker is still at it (a caller that cannot wait calls make() itself).
static func ready_stream() -> AudioStreamWAV:
	if _made != null:
		return _made
	if _task < 0:
		request()
		return null
	if TaskLedger.done(_task):
		TaskLedger.wait(_task)
		_task = -1
		_made = _built
		_built = null
		_fresh = _made != null
	return _made


## Null if release() asked it to stop part way.
static func make() -> AudioStreamWAV:
	var n := int(RATE * LEN_S)
	var data := PackedByteArray()
	data.resize(n * 2)
	# [frequency Hz (a multiple of 1/12), amplitude]
	var parts := [[73.0, 0.34], [73.75, 0.3], [109.5, 0.16], [146.0, 0.1], [219.25, 0.05]]
	var swell_hz := 2.0 / LEN_S
	for i in n:
		if (i & 4095) == 0 and _stop:
			return null
		var t := float(i) / RATE
		var v := 0.0
		for pt: Array in parts:
			v += sin(TAU * float(pt[0]) * t) * float(pt[1])
		v *= 0.72 + 0.28 * sin(TAU * swell_hz * t)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 0.9 * 32767.0))
	return _wav(data)


static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var n := data.size() / 2
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w
