class_name Sfx
extends RefCounted
## Fire-and-forget positional sounds. Streams are loaded once; one-shots share a fixed pool of
## players (a new AudioStreamPlayer3D per sound was a steady stream of node allocations in combat).
##   play(path, at, volume_db, pitch, jitter)        a sound file by path
##   play_stream(stream, at, volume_db, pitch, jitter) a stream built in code (synth.gd, staff_sfx.gd)
## r29 (critique D):
##   - the same stream started again within STACK_S of itself (within 4 m) is turned down 4 dB per repeat (five
##     mites hurt by one Nova, a pack's calls, a chain of hits: summed in phase they clipped at 0 dBFS
##     in real-mix renders and sounded like one flanged smear)
##   - when every voice is busy, the one stolen is the oldest started (it has rung longest), never
##     one started in the last few frames
##   - a sound beyond earshot (MAX_D + 2 m from the camera) is not played at all: it took a voice
##   - freed or foreign voices are dropped (a voice freed with its scene, or reparented, is rebuilt)
##   - `--sfx-trace` prints every one-shot ("SFX <ms> <name> <dB> d=<m>") for mix debugging

const FoleyLib := preload("res://core/vfx/foley.gd")
const Occlusion := preload("res://core/audio/occlusion.gd")

static var _streams := {}


static func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]


## A one-shot loaded ahead (audio_prefetch.gd).
static func keep(path: String, s: AudioStream) -> void:
	if s != null and not _streams.has(path):
		_streams[path] = s


static var _voices: Array[AudioStreamPlayer3D] = []
static var _started: PackedInt64Array = PackedInt64Array()    ## per voice: msec it last started
static var _next := 0
static var _recent := {}                 ## logical kind (see _limit_key) -> [msec, repeats]
static var _trace := -1                  ## -1 unknown, 0 off, 1 on
const VOICES := 24
const STACK_S := 0.04
const STACK_DB := 4.0
const MAX_D := 34.0


static func play(path: String, at: Vector3, volume_db := 0.0, pitch := 1.0, jitter := 0.08) -> void:
	_fire(stream(path), at, volume_db, pitch, jitter, path.get_file())


## Same voice pool for a stream built in code (core/vfx/synth.gd) rather than loaded by path.
static func play_stream(s: AudioStream, at: Vector3, volume_db := 0.0, pitch := 1.0, jitter := 0.08) -> void:
	_fire(s, at, volume_db, pitch, jitter, "")


static func _fire(s: AudioStream, at: Vector3, volume_db: float, pitch: float, jitter: float, label: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if s == null or tree == null or tree.current_scene == null or not tree.current_scene.is_inside_tree():
		return
	if not at.is_finite():
		return
	# out of earshot (voices stop at MAX_D): skip it rather than spend a voice on silence. A third
	# of all one-shots in a render were the village's anvil and spade 50-70 m away, any of which
	# could steal a voice from a fight in front of you.
	var cam := tree.root.get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(at) > (MAX_D + 2.0) * (MAX_D + 2.0):
		return
	var now := Time.get_ticks_msec()
	var key: Variant = _limit_key(s)
	var rec: Array = _recent.get(key, [-100000, 0, at])
	var reps := int(rec[1]) + 1 if now - int(rec[0]) < int(STACK_S * 1000.0) and (rec[2] as Vector3).distance_to(at) < 4.0 else 0
	_recent[key] = [now, reps, at]
	if _recent.size() > 256:
		_recent.clear()
	var late := not Phys.open()                  # physics on its own thread, off its tick: the ray waits for the next one
	var occ := 0.0 if late else Occlusion.db(cam, at)    # a hill or a wall between: quieter and duller
	var db := volume_db - STACK_DB * float(mini(reps, 4)) - occ
	var p := _voice(tree.current_scene, now)
	if p == null:
		return
	p.stream = s
	if s.resource_path.begins_with("res://art/audio/kit/"):
		pitch = pow(maxf(pitch, 0.1), 0.4)        # the kit's takes are rendered with their weight: a call site's 0.5 only darkens them a little
	p.attenuation_filter_cutoff_hz = 3800.0 if occ <= 0.0 else 1600.0
	p.pitch_scale = maxf(pitch * randf_range(1.0 - jitter, 1.0 + jitter), 0.05)
	p.global_position = at
	_rise(p, db)
	p.play()
	if late and cam != null:
		_occlude_late(p, cam, at, db)
	if _trace < 0:
		_trace = 1 if "--sfx-trace" in OS.get_cmdline_user_args() else 0
	if _trace == 1:
		var d := cam.global_position.distance_to(at) if cam != null else -1.0
		var nm := label if label != "" else _name_of(s)
		print("SFX %d %s %.1f d=%.1f%s" % [now, nm, db, d, " (stacked x%d)" % reps if reps > 0 else ""])


## What the repeat limiter counts as the same sound: a file's kind with its take number stripped (flesh_0, flesh_1
## and flesh_2 are one kind: EnemyAudio hands the takes out round-robin, so a wave of hits in one frame was never
## attenuated), else the stream itself (a stream built in code has no path).
static func _limit_key(s: AudioStream) -> Variant:
	var path := s.resource_path
	if path == "":
		return s.get_instance_id()
	var base := path.get_basename()
	var i := base.rfind("_")
	return base.substr(0, i) if i > 0 and base.substr(i + 1).is_valid_int() else base


## A looping voice (the slide's scrape, the lance's charge) in without a click and out without a cut (polish, 20 Nov: both began at full
## level and stopped dead). `loop_on` rises over `rise` s to `db`; `loop_off` falls over `fall` s and then stops; a `loop_on` during a
## fall takes the same voice back up (no restart, so the loop never stutters).
static func loop_on(p: AudioStreamPlayer3D, db: float, rise := 0.09) -> void:
	if p == null:
		return
	var old: Variant = p.get_meta(&"loop_tw") if p.has_meta(&"loop_tw") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	if not p.playing:
		p.volume_db = -42.0
		p.play()
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", db, rise).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	p.set_meta(&"loop_tw", tw)


static func loop_off(p: AudioStreamPlayer3D, fall := 0.2) -> void:
	if p == null or not p.playing:
		return
	var old: Variant = p.get_meta(&"loop_tw") if p.has_meta(&"loop_tw") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -42.0, fall).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(p.stop)
	p.set_meta(&"loop_tw", tw)


## A few milliseconds of rise, so a stolen voice and a hard attack do not click.
## The occlusion of a one-shot started off the physics tick, on the next one (within the 14 ms rise): a hill or a wall
## between turns it down and darkens it from there, as if it had been known at the start.
static var _late_n := 0


static func _occlude_late(p: AudioStreamPlayer3D, cam: Camera3D, at: Vector3, db: float) -> void:
	_late_n += 1
	var n := _late_n
	p.set_meta(&"sfx_late", n)
	var pid := p.get_instance_id()
	var cid := cam.get_instance_id()
	p.get_tree().physics_frame.connect(func() -> void:
		var pp := instance_from_id(pid) as AudioStreamPlayer3D
		var cc := instance_from_id(cid) as Camera3D
		if pp == null or cc == null or not pp.playing or int(pp.get_meta(&"sfx_late", 0)) != n:
			return                               # gone, or the voice already plays another sound
		var occ := Occlusion.db(cc, at)
		if occ <= 0.0:
			return
		pp.attenuation_filter_cutoff_hz = 1600.0
		var old: Variant = pp.get_meta(&"rise") if pp.has_meta(&"rise") else null
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
		pp.set_meta(&"rise_db", db - occ)
		var tw := pp.create_tween()
		tw.tween_property(pp, "volume_db", db - occ, 0.014).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		pp.set_meta(&"rise", tw), CONNECT_ONE_SHOT)


static func _rise(p: AudioStreamPlayer3D, db: float) -> void:
	var old: Variant = p.get_meta(&"rise") if p.has_meta(&"rise") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	p.set_meta(&"rise_db", db)          # where the rise lands (tests read it)
	p.volume_db = db - 8.0
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", db, 0.014).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	p.set_meta(&"rise", tw)


static func _voice(host: Node, now: int) -> AudioStreamPlayer3D:
	# drop voices that died with a previous scene (or were freed under us)
	if not _voices.is_empty():
		var ok := true
		for v in _voices:
			if not is_instance_valid(v) or v.get_parent() != host:
				ok = false
				break
		if not ok:
			for v in _voices:
				if is_instance_valid(v) and v.get_parent() == host:
					v.queue_free()
			_voices.clear()
			_started.clear()
			_next = 0
	if _voices.size() < VOICES:
		var p := AudioStreamPlayer3D.new()
		p.name = "SfxVoice%d" % _voices.size()
		p.max_distance = MAX_D
		p.unit_size = 4.0
		p.max_db = 6.0                          # a toll or a chant may sit a decibel over a roar (+3 asked, +4/5 allowed)
		p.bus = &"SFX"
		p.attenuation_filter_cutoff_hz = 3800.0     # the far ones are duller: a distance low-pass
		p.attenuation_filter_db = -18.0
		p.panning_strength = 1.15                   # a little wider than flat, so a side reads in headphones
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.area_mask = 0                             # no Area3D in the game overrides a bus or adds reverb: no area lookup each tick it plays
		host.add_child(p)
		_voices.append(p)
		_started.append(now)
		return p
	for i in VOICES:
		var j := (_next + i) % VOICES
		var c := _voices[j]
		if not c.playing:
			_next = (j + 1) % VOICES
			_started[j] = now
			return c
	# all busy: steal the one started longest ago
	var best := 0
	for i in VOICES:
		if _started[i] < _started[best]:
			best = i
	_started[best] = now
	_next = (best + 1) % VOICES
	return _voices[best]


## Drop every cached stream and the voice list (Ambience calls it as the zone leaves the tree): the
## static caches otherwise held AudioStreamWAVs past the engine's shutdown ("leaked at exit").
static func release() -> void:
	for v in _voices:
		if is_instance_valid(v):
			v.stop()
	_voices.clear()
	_started.clear()
	_next = 0
	_streams.clear()
	_recent.clear()
	EnemyAudio.release()
	FoleyLib.release()


static var _names := {}


## Trace only: a readable name for a stream built in code (looked up in the synth caches by path, so
## nothing here loads those scripts unless --sfx-trace is on).
static func _name_of(s: AudioStream) -> String:
	if s.resource_path != "":
		return s.resource_path.get_file()
	var id := s.get_instance_id()
	if not _names.has(id):
		for spec: Array in [["res://core/vfx/synth.gd", "_cache", "synth:"], ["res://core/vfx/staff_sfx.gd", "_bank", "staff:"],
				["res://core/life/village/village_audio.gd", "_cache", "village:"], ["res://core/life/wildlife/scape_synth.gd", "_cache", "scape:"]]:
			var scr := load(String(spec[0])) as GDScript
			var bank: Variant = scr.get(String(spec[1])) if scr != null else null
			if not bank is Dictionary:
				continue
			for k: Variant in bank:
				var v: Variant = bank[k]
				for one: Variant in (v if v is Array else [v]):
					if one is Object:
						_names[(one as Object).get_instance_id()] = String(spec[2]) + str(k)
	return String(_names.get(id, "stream#%d" % id))
