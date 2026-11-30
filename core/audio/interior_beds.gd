extends Node
## A bed of its own for every interior (Luke: every enterable interior and cave gets its own layered bed and reverb). The reverb room comes from
## AcousticZones (hall, cave, crypt, with the tavern, the Ossuary and the Rift already Ambience's own); this adds the bed: when the wanderer stands in a
## registered zone, the zone's named loop fades in (non-positional, on the Ambience bus, so the outdoor layers' indoor muffle does not touch it) and fades out
## on leaving. Eight beds, twenty seconds each, rendered once on a worker thread and cached (the same way as the landmarks'):
##   hall     stone hum and a far drip          cave     drips and a draught             crypt    a cold hum and bones settling
##   tower    wind in iron and a fire's tick    hollow   wood groaning, leaves far up    heart    a furnace's slow pulse and breath
##   hold     a ship's timbers and slopping water    nave   a choir's held chord and dripping water
## A builder registers a zone with `AcousticZones.register(aabb, room, label)` (label = one of the names above, else the room's); a zone with no bed of its
## own gets its room's. Polled twice a second; two players that crossfade (walking from one zone into the next eases one bed out under the other); nothing
## runs while the wanderer is outdoors. No class_name.
## 30 Nov (WX-6, WX-7): a bed played the first time only (on re-entry the cached stream was "already set", so play() never ran; a bed not rendered yet
## was never asked for again that visit); the air of every bed stopped dead at 11.5 s with half a second of silence; and the loop's first 2 ms were faded
## each turn. The air now runs over the whole loop with a crossfaded seam (synth_kit.loop_seam), the tremolos and hums are fitted to the loop, and a
## bed is (re)started whenever its zone is entered or it finishes rendering.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Kit := preload("res://core/audio/synth_kit.gd")
const GenCache := preload("res://core/world/realm/gen_cache.gd")
const TaskLedger := preload("res://core/util/task_ledger.gd")
const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
const SELF := "res://core/audio/interior_beds.gd"
const VERSION := 2
const LEN := 20.0
const SEAM := 1.5                       ## s of air rendered past the loop and crossfaded into its head
const BEDS := ["hall", "cave", "crypt", "tower", "hollow", "heart", "hold", "nave"]
const DB := -14.0
const FADE := 2.0

static var _bytes := {}
static var _streams := {}
static var _mutex := Mutex.new()
static var _task := -1
static var _stop := false               ## set before _exit_tree waits: the worker ends after the bed it is on

var ambience: Ambience
var stage: Node
var current := ""
var _p: Array[AudioStreamPlayer] = []
var _g := [0.0, 0.0]                    ## each player's fade, 0..1
var _sent := [-1.0, -1.0]               ## the fade each player's volume was last set for
var _on := -1                           ## the player carrying `current` (-1: none, every bed fading out)
var _pending := ""                      ## a bed asked for that has not rendered yet: asked again each poll
var _t := 0.0


func _ready() -> void:
	_t = TickPhase.first(self, 0.5)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _task < 0:
		_stop = false
		_task = TaskLedger.add(_work, "interior_beds")
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "InteriorBed%d" % i
		p.bus = &"Ambience"
		p.volume_db = -80.0
		add_child(p)
		_p.append(p)


func _exit_tree() -> void:
	if _task >= 0:
		_stop = true
		TaskLedger.wait(_task)
	_stop = false
	_task = -1
	_mutex.lock()
	_bytes.clear()
	_mutex.unlock()
	_streams.clear()


static func _work() -> void:
	for id: String in BEDS:
		if _stop:
			return
		var key := "interior_%s_v%d" % [id, VERSION]
		var data: Variant = GenCache.load_var(key, SELF)
		var bytes: PackedByteArray
		if data is PackedByteArray and (data as PackedByteArray).size() > 64:
			bytes = data
		else:
			var pcm := build(id)
			Kit.finish(pcm, 0.8, 0.0, true)
			bytes = Kit.encode(pcm)
			if _stop:
				return                              # a bed cut short by the stop is not saved
			GenCache.save_var(key, SELF, bytes)
		_mutex.lock()
		_bytes[id] = bytes
		_mutex.unlock()


static func stream(id: String) -> AudioStreamWAV:
	if _streams.has(id):
		return _streams[id]
	_mutex.lock()
	var b: Variant = _bytes.get(id)
	_mutex.unlock()
	if b == null:
		return null
	var w := Kit.wav(b as PackedByteArray, true)
	_streams[id] = w
	return w


static func _fit(f: float) -> float:
	return maxf(1.0, roundf(f * LEN)) / LEN


static func _drips(o: PackedFloat32Array, times: Array, f: float) -> void:
	for t: float in times:
		Kit.partial(o, t, 0.25, f, 0.18, 0.001, 0.06, f * 0.7)
		Kit.noise(o, t, 0.05, 0.12, 1500.0, 6000.0, 0.001, 0.02, int(t * 100.0))


## A bed: the air and the events laid over LEN + SEAM, the seam crossfaded, then the sustained partials (fitted to the loop, so they meet
## themselves) over exactly LEN.
static func build(id: String) -> PackedFloat32Array:
	var full := LEN + SEAM
	var o := Kit.buf(full)
	var hum: Array = []                         # [f, a]: sustained partials, added after the seam
	match id:
		"hall":
			hum = [[65.0, 0.4], [98.0, 0.25]]
			Kit.noise(o, 0.0, full, 0.08, 150.0, 900.0, 0.0, 1.0e6, 301, _fit(0.2))
			_drips(o, [2.5, 7.8, 10.6, 14.9, 18.1], 1100.0)
		"cave":
			hum = [[48.0, 0.25]]
			Kit.noise(o, 0.0, full, 0.2, 100.0, 700.0, 0.0, 1.0e6, 311, _fit(0.3))
			_drips(o, [0.8, 2.9, 4.1, 6.6, 9.0, 11.0, 12.7, 15.2, 16.4, 18.9], 1500.0)
		"crypt":
			hum = [[55.0, 0.35], [58.0, 0.3]]
			Kit.noise(o, 0.0, full, 0.05, 120.0, 600.0, 0.0, 1.0e6, 320, _fit(0.15))
			for t: float in [1.5, 5.2, 9.4, 13.8, 17.6]:
				Kit.noise(o, t, 0.06, 0.4, 2000.0, 7500.0, 0.001, 0.02, int(t * 10.0) + 321)
				Kit.thud(o, t + 0.02, 120.0, 70.0, 0.08, 0.25, int(t))
			_drips(o, [3.4, 8.2, 15.5], 1300.0)
		"tower":
			hum = [[110.0, 0.28]]
			Kit.noise(o, 0.0, full, 0.16, 250.0, 1600.0, 0.0, 1.0e6, 331, _fit(0.25))
			var tt := 0.4
			var i := 0
			while tt < LEN - 0.1:
				Kit.noise(o, tt, 0.04, 0.45, 2000.0, 8000.0, 0.001, 0.015, 340 + i)
				tt += 0.95 + 0.1 * float(i % 3) + 0.35 * float((i * 7) % 5) / 5.0
				i += 1
		"hollow":
			hum = [[55.0, 0.35], [82.5, 0.2]]
			Kit.noise(o, 0.0, full, 0.15, 300.0, 1800.0, 0.0, 1.0e6, 351, _fit(0.25))
			Kit.partial(o, 3.0, 1.6, 90.0, 0.25, 0.2, 0.8, 140.0)
			Kit.partial(o, 8.5, 1.8, 120.0, 0.22, 0.2, 0.9, 80.0)
			Kit.partial(o, 15.2, 2.0, 100.0, 0.2, 0.25, 0.9, 72.0)
		"heart":
			hum = [[42.0, 0.45]]
			for k in int(LEN / 1.25):
				Kit.thud(o, 0.2 + 1.25 * float(k), 60.0, 40.0, 0.3, 0.45, k)                  # a slow pulse: the furnace, or what is in it
			Kit.noise(o, 0.0, full, 0.06, 80.0, 500.0, 0.0, 1.0e6, 360, _fit(0.1))
			for b in 4:
				Kit.noise(o, 5.0 * float(b) + 0.4, 4.6, 0.15, 80.0, 600.0, 2.0, 1.2, 361 + b)
		"hold":
			Kit.noise(o, 0.0, full, 0.18, 200.0, 1200.0, 0.0, 1.0e6, 371, _fit(0.35))
			for t: float in [1.4, 5.0, 9.2, 13.1, 17.0]:
				Kit.creak(o, t, 0.9, 30.0, 70.0, 0.2, 380.0, int(t * 10.0) + 372)              # a timber works
				Kit.noise(o, t, 0.8, 0.12, 200.0, 1000.0, 0.05, 0.4, int(t * 10.0) + 373, 11.0)
			for t2: float in [3.0, 7.0, 10.5, 15.0, 18.4]:
				Kit.noise(o, t2, 0.5, 0.3, 300.0, 2500.0, 0.05, 0.2, int(t2 * 10.0) + 380)      # water slops in the bilge
		"nave":
			hum = [[98.0, 0.3], [147.0, 0.3], [196.0, 0.3]]
			Kit.noise(o, 0.0, full, 0.05, 200.0, 1200.0, 0.0, 1.0e6, 390, _fit(0.12))
			_drips(o, [1.2, 3.8, 5.9, 8.5, 10.9, 13.3, 16.0, 18.6], 1000.0)
	o = Kit.loop_seam(o, SEAM)
	for h: Array in hum:
		Kit.partial(o, 0.0, LEN, _fit(float(h[0])), float(h[1]), 0.0, 1.0e6)
	return o


func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = TickPhase.next(_t, 0.5)
		var pl := get_tree().get_first_node_in_group(Groups.PLAYER) as Node3D
		var want := AcousticZones.label_at(pl.global_position) if pl != null else ""
		if want != "" and not BEDS.has(want):
			want = _room_bed(want)
		if want != current:
			current = want
			_switch(want)
		elif _pending != "":
			_switch(_pending)                      # rendered since we asked?
	for i in 2:
		var goal := 1.0 if i == _on else 0.0
		_g[i] = move_toward(float(_g[i]), goal, dt / FADE)
		var p := _p[i]
		if float(_g[i]) <= 0.001:
			if p.playing:
				p.stop()
			_sent[i] = -1.0
			continue
		if float(_g[i]) == float(_sent[i]):
			continue                                # a settled bed: the volume is already there
		_sent[i] = _g[i]
		p.volume_db = DB + linear_to_db(float(_g[i]))


## Give `id` a player (the one not carrying the bed now) and fade it in; the other fades out. A bed still sounding on either player is
## taken back up where it is; "" fades everything out; a bed not rendered yet is asked for again at the next poll.
func _switch(id: String) -> void:
	_pending = ""
	if id == "":
		_on = -1
		return
	var s := stream(id)
	if s == null:
		_pending = id
		_on = -1
		return
	for i in 2:
		if _p[i].stream == s and _p[i].playing:
			_on = i
			return
	var j := 1 if _on == 0 else (0 if _on == 1 else (0 if float(_g[0]) <= float(_g[1]) else 1))
	var p := _p[j]
	p.stream = s
	p.volume_db = -80.0
	_g[j] = 0.0
	_sent[j] = -1.0
	p.play(randf() * LEN)
	_on = j


## A zone whose label is not one of the beds (a room name, or nothing): its room's bed.
static func _room_bed(room: String) -> String:
	match room:
		"tavern", "ossuary", "rift", "":
			return ""
	return room if BEDS.has(room) else ""
