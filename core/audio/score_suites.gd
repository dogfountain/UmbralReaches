extends Node
## The composed score's player (children of ScoreDirector). Two kinds of music, both from music_bank.gd (OGG stems rendered from the
## composed score), both silent until their files exist:
##
##   suite    a looping set of stems that share one tempo, key and length (bed_low .. rest). Every stem of the active suite plays all the
##            time, started on the same frame, so they stay locked; the director only moves their volumes (vertical layering).
##            Changing suite (an act turns, the ending) waits for the next BAR LINE of the one playing, then crossfades over one bar
##            (horizontal re-sequencing on the beat grid, never a cut mid-phrase).
##   region   a long ambient piece (Thornwood, the Fen, ...) played once, then a long silence before the next: ambient-first.
##
## The director calls `drive(suite, levels)` every frame (stem -> 0..1) and `region_step(...)`; this node eases, schedules and plays.
## Nothing here builds audio: no main-thread rendering. No class_name.

const MusicBank := preload("res://core/audio/music_bank.gd")

const BUS := &"Score"
const STEM_DB := {"bed_low": 0.0, "bed_mid": 0.0, "bed_high": 0.0, "tension": -1.0, "combat_lo": -1.0, "combat_hi": -1.0, "aftermath": 0.0, "rest": 0.0}
const IDLE_STOP_S := 12.0               ## every stem at zero this long: stop decoding (the suite restarts together, on the grid, when needed)
const REGION_DB := -1.0
const SLEW_DB_S := 30.0                 ## stem volume moves at most this fast (dB/s): no zipper, no click

var voice_id := ""                      ## the suite sounding (and, for tests, the one asked for: `want`)
var want := ""
var _voices: Array = []                 ## [{id, players: {stem: AudioStreamPlayer}, k: 0..1 (the voice's own fade), goal: 0|1}]
var _switch_at := 0.0                   ## seconds (engine time) at which the pending suite starts, or 0
var _levels := {}
var _left_at := {}                      ## suite id -> seconds into it when its voice was last stopped
var _loud_t := 0.0                      ## the clock (_t) when a stem was last wanted
var _up := 0.0                          ## s since the stems' levels were last eased
var _region: AudioStreamPlayer
var _region_id := ""
var _region_k := 0.0
var _region_goal := 0.0
var _region_gap := 25.0                 ## seconds of silence before the next regional piece may begin
var _was_region := false
var _t := 0.0
var _urgent := false                    ## drive(..., urgent): hand over now, fast (see drive)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_region = AudioStreamPlayer.new()
	_region.name = "Region"
	_region.bus = BUS if AudioServer.get_bus_index(BUS) >= 0 else &"Master"
	_region.volume_db = -80.0
	add_child(_region)


func _exit_tree() -> void:
	for v: Dictionary in _voices:
		_free_voice(v)
	_voices.clear()


## The suite is on disk and loaded: the director may rely on it.
func ready_for(id: String) -> bool:
	if id == "":
		return false
	MusicBank.preload_async(id)
	return MusicBank.ready(id)


## Every frame: which suite is wanted and how loud each of its stems is (linear 0..1).
## `urgent`: a fight (or a hostile close by) wants the suite NOW: the one sounding fades out in about 0.7 s and the wanted one starts at once
## (its stems all start together, so combat_lo enters on the new suite's first beat) instead of waiting for the next bar line.
func drive(id: String, levels: Dictionary, urgent := false) -> void:
	want = id
	_urgent = urgent
	_levels = levels
	var loud := false
	for k: Variant in levels.values():
		if float(k) > 0.02:
			loud = true
	if loud:
		_loud_t = _t


## A region's long piece: `id` the piece for the place (or ""), `weight` how much the explore bed is wanted (0 in a fight or a hush).
## Starts at most one piece, then keeps a long silence before the next: the quiet is part of the score. Returns true while one sounds.
func region_step(id: String, weight: float, dt: float) -> bool:
	_region_gap -= dt
	if _region.playing:
		_was_region = true
		_region_goal = 1.0 if (id == _region_id and weight >= 0.05) else 0.0     # the wanderer left the place, or a fight began: it dies away
	elif _was_region:
		_was_region = false
		_region_gap = randf_range(60.0, 150.0)
	elif id != "" and weight > 0.6 and _region_gap <= 0.0 and ready_for(id):
		var s := MusicBank.stream(id, "main")
		if s != null:
			_region.stream = s
			_region_id = id
			_region.volume_db = -80.0
			_region.play()
			_region_goal = 1.0
			_region_k = 0.0
	_region_k = move_toward(_region_k, _region_goal * clampf(weight, 0.0, 1.0), dt / (6.0 if _region_goal > _region_k else 5.0))
	if _region.playing:
		_region.volume_db = REGION_DB + linear_to_db(maxf(_region_k, 0.0001))
		if _region_k <= 0.001 and _region_goal <= 0.0:
			_region.stop()
	return _region.playing


func _process(dt: float) -> void:
	_t += dt
	var wanted := want != "" and _t - _loud_t <= IDLE_STOP_S and MusicBank.ready(want)
	if not wanted:
		_switch_at = 0.0
		for v: Dictionary in _voices:
			v["goal"] = 0.0
		_ease(dt)
		voice_id = ""
		return
	var cur: Variant = _current()
	if cur == null:
		_start(want)
	elif String((cur as Dictionary)["id"]) != want:
		# a different suite: wait for the next bar line of the one sounding, then start the new one on it
		if _urgent:
			_switch_at = 0.0
			(cur as Dictionary)["goal"] = 0.0
			_start(want)
		elif _switch_at <= 0.0:
			_switch_at = _t + _to_bar(cur as Dictionary)
		elif _t >= _switch_at:
			_switch_at = 0.0
			(cur as Dictionary)["goal"] = 0.0
			_start(want)
	else:
		_switch_at = 0.0
	_ease(dt)
	var c2: Variant = _current()
	voice_id = String((c2 as Dictionary)["id"]) if c2 != null else ""


func _current() -> Variant:
	for i in range(_voices.size() - 1, -1, -1):
		if float((_voices[i] as Dictionary)["goal"]) > 0.0:
			return _voices[i]
	return null


## Seconds until the voice's next bar line (position of its first stem against the piece's bar length).
func _to_bar(v: Dictionary) -> float:
	var bs := MusicBank.bar_sec(String(v["id"]))
	var pl: AudioStreamPlayer = (v["players"] as Dictionary).values()[0]
	if not pl.playing or bs <= 0.0:
		return 0.0
	var pos := pl.get_playback_position() + AudioServer.get_time_since_last_mix()
	return bs - fmod(pos, bs)


func _start(id: String) -> void:
	var players := {}
	var stems: Dictionary = MusicBank.info(id)["stems"]
	for stem: String in stems:
		var s := MusicBank.stream(id, stem)
		if s == null:
			for p: AudioStreamPlayer in players.values():
				p.queue_free()
			return
		var p := AudioStreamPlayer.new()
		p.name = "%s_%s" % [id, stem]
		p.stream = s
		p.bus = BUS if AudioServer.get_bus_index(BUS) >= 0 else &"Master"
		p.volume_db = -80.0
		add_child(p)
		players[stem] = p
	# back in on the bar it was stopped in: a suite silent IDLE_STOP_S under a great one's theme came back from bar 1 every time
	var bs := MusicBank.bar_sec(id)
	var from := floorf(float(_left_at.get(id, 0.0)) / bs) * bs
	for p: AudioStreamPlayer in players.values():
		p.play(from)                                        # all in one frame, from one place: the stems cannot drift
	_voices.append({"id": id, "players": players, "k": 0.0, "goal": 1.0, "db": {}})


## The levels move at 30 dB a second at most: eased thirty times a second, a decibel a step (a bar line is still met to the frame).
func _ease(dt: float) -> void:
	_up += dt
	if _up >= 1.0 / 30.0:
		_update(_up)
		_up = 0.0


func _update(dt: float) -> void:
	for i in range(_voices.size() - 1, -1, -1):
		var v: Dictionary = _voices[i]
		v["k"] = move_toward(float(v["k"]), float(v["goal"]), dt / (0.7 if _urgent else maxf(MusicBank.bar_sec(String(v["id"])), 1.0)))      # a bar to cross over (0.7 s when urgent)
		var dbs: Dictionary = v["db"]
		for stem: String in (v["players"] as Dictionary):
			var p: AudioStreamPlayer = v["players"][stem]
			var lvl := float(_levels.get(stem, 0.0))
			var goal_db := -80.0
			if lvl * float(v["k"]) > 0.0008:
				goal_db = float(STEM_DB.get(stem, 0.0)) + linear_to_db(lvl * float(v["k"]))
			var now_db := float(dbs.get(stem, -80.0))
			var was_db := now_db
			now_db = move_toward(now_db, goal_db, SLEW_DB_S * dt)
			if now_db != was_db:                        # a settled stem sends nothing to the audio thread
				dbs[stem] = now_db
				p.volume_db = now_db
		if float(v["goal"]) <= 0.0 and float(v["k"]) <= 0.0:
			_free_voice(v)
			_voices.remove_at(i)


func _free_voice(v: Dictionary) -> void:
	for p: AudioStreamPlayer in (v["players"] as Dictionary).values():
		if is_instance_valid(p):
			_left_at[v["id"]] = p.get_playback_position()
			p.stop()
			p.queue_free()
