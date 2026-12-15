extends Node
## THE LIGHTNING SYSTEM'S SOUNDS (fix 09, 30 Nov; a child of weather_bolts.gd, split out so the bolts stay one readable file):
##   THUNDER   every bolt's, sheet's and meteor's sound is queued here and counted down on its own clock, distance / 343 m/s after the
##             flash (WX-1: the countdown lived on the bolt's slot, which is recycled a second after the flash, so no strike beyond about
##             343 m ever thundered: an approaching storm flickered on the horizon in silence). A close strike is a crack and its body;
##             now and then a longer roll is laid under it a beat later (a mid or far take, lower and quieter), and a mid strike may
##             trail a far roll: with twelve close takes and pitch, no two cracks of a storm are the same (WX-2).
##             Five players: a new thunder takes a free one, else the one nearest its end, and a roll still ringing is handed to that
##             player's tail (weather_sounds.gd fit), never cut. Two thunders due within 0.25 s are one sound (the nearer).
##   FIRES     the crackle of the three nearest burning things within 45 m (a struck tree, a grass fire), positional (WX-14, WX-22:
##             both burned in silence for most of a minute).
##   METEORS   a falling meteor's tearing rush as it comes down, by its bearing (WX-22; the warned spot's rising whine is a cue there).
## The weather's `thundered` signal goes out as each thunder arrives (herds startle). Load by path; no class_name.

const TickPhase := preload("res://core/util/tick_phase.gd")
const Sounds := preload("res://core/weather/weather_sounds.gd")
const CueBank := preload("res://core/audio/cue_bank.gd")

const PLAYERS := 5
const FIRE_VOICES := 3
const FIRE_R := 45.0                          ## m: a fire further off than this is not heard
const MERGE_S := 0.25                         ## s: thunders due closer together than this are one
const OUT := 25.0                             ## m: a far sound is placed this far out along its bearing (direction, no distance attenuation)

var bolts: Node                               ## weather_bolts.gd
var rng := RandomNumberGenerator.new()
var heard := 0                                ## thunders played (tests)
var _q: Array[Dictionary] = []                ## {t, kind ("strike" | "layer" | "roll" | "boom"), at, dist, dir, big, emit}
var _p: Array[AudioStreamPlayer3D] = []
var _fire: Array[AudioStreamPlayer3D] = []
var _fire_t := 0.0
var _rush: AudioStreamPlayer3D
var _last_ms := -100000
var _last_dist := 0.0


func setup(b: Node, seed_v: int) -> void:
	name = "WeatherVoices"
	bolts = b
	rng.seed = seed_v + 343
	_fire_t = TickPhase.first(self, 0.5)
	var bus: StringName = &"AmbOut" if AudioServer.get_bus_index("AmbOut") >= 0 else &"Ambience"
	for i in PLAYERS:
		var p := AudioStreamPlayer3D.new()
		p.name = "Thunder%d" % i
		p.bus = bus
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		p.panning_strength = 0.6
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		_p.append(p)
		Sounds.prepare(p)                       # its low-pass bus and its tail, now, under the loading cover
	for i in FIRE_VOICES:
		var f := AudioStreamPlayer3D.new()
		f.name = "Fire%d" % i
		f.bus = &"Ambience"
		f.unit_size = 5.0                       # (A-FIRE, 14 Dec: 9 m and -6 dB put a burning tree over the steps and the fight)
		f.max_db = -10.0
		f.attenuation_filter_cutoff_hz = 3500.0
		f.attenuation_filter_db = -8.0
		f.max_distance = FIRE_R + 5.0
		f.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		f.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		f.volume_db = -60.0
		add_child(f)
		_fire.append(f)
	_rush = AudioStreamPlayer3D.new()
	_rush.name = "MeteorRush"
	_rush.bus = bus
	_rush.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_rush.panning_strength = 0.8
	_rush.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(_rush)


## Anything queued or burning near (the bolts keep stepping while this is busy).
func busy() -> bool:
	if not _q.is_empty():
		return true
	for f in _fire:
		if f.playing:
			return true
	return false


# --- the queue ------------------------------------------------------------------------------------------------------------------------

## A bolt's thunder, `delay` seconds from now (distance / 343 m/s, the caller's).
func strike(at: Vector3, dist: float, delay: float) -> void:
	_q.append({"t": delay, "kind": "strike", "at": at, "dist": dist, "emit": true})
	var k := Sounds.kind_for(dist)
	if k == "close" and rng.randf() < 0.45:
		# a longer roll laid under the crack, a beat behind it: the body of the strike rolling off the hills
		_q.append({"t": delay + rng.randf_range(0.25, 0.9), "kind": "layer", "at": at, "dist": dist + rng.randf_range(450.0, 900.0), "emit": false})
	elif k == "mid" and rng.randf() < 0.3:
		_q.append({"t": delay + rng.randf_range(0.6, 1.6), "kind": "layer", "at": at, "dist": dist + rng.randf_range(800.0, 1400.0), "emit": false})


## Sheet lightning's far roll from the direction `dir` (unit, from the camera), `delay` seconds from now.
func roll(dir: Vector3, delay: float) -> void:
	_q.append({"t": delay, "kind": "roll", "dir": dir, "dist": 2400.0, "emit": false})


## A meteor's impact: a deep boom with a far roll under it.
func boom(at: Vector3, dist: float, delay: float, big: float) -> void:
	_q.append({"t": delay, "kind": "boom", "at": at, "dist": dist, "big": big, "emit": true})


func step(dt: float, cp: Vector3) -> void:
	var i := _q.size() - 1
	while i >= 0:
		var q := _q[i]
		q.t = float(q.t) - dt
		if float(q.t) <= 0.0:
			_q.remove_at(i)
			_play(q, cp)
		i -= 1
	_fire_t -= dt
	if _fire_t <= 0.0:
		_fire_t = TickPhase.next(_fire_t, 0.5)
		_fires(cp)


func _play(q: Dictionary, cp: Vector3) -> void:
	var kind := String(q.kind)
	var dist := float(q.dist)
	var now := Time.get_ticks_msec()
	if bool(q.get("emit", false)) and bolts != null and bolts.get("weather") != null:
		bolts.weather.thundered.emit(q.at)
	if kind != "layer" and now - _last_ms < int(MERGE_S * 1000.0) and dist >= _last_dist:
		return                                            # a farther thunder on the heels of a nearer one: heard as one
	var dir: Vector3 = q.get("dir", Vector3.ZERO)
	if dir == Vector3.ZERO:
		var to: Vector3 = (q.at as Vector3) - cp
		to.y = 0.0
		dir = to.normalized() if to.length() > 0.1 else Vector3.FORWARD
	var p := _player()
	p.global_position = cp + dir * OUT + Vector3(0, 6, 0)
	match kind:
		"boom":
			Sounds.fit(p, "close", maxf(dist, 120.0), rng)
			p.pitch_scale = rng.randf_range(0.5, 0.62)
			p.volume_db = lerpf(2.0, -9.0, clampf((dist - 40.0) / 300.0, 0.0, 1.0))
			_q.append({"t": rng.randf_range(0.12, 0.3), "kind": "layer", "at": q.at, "dist": 1500.0, "emit": false})
			var player := get_tree().get_first_node_in_group(Groups.PLAYER) if is_inside_tree() else null
			if player != null:
				var cc: Variant = player.get("camera_ctl")
				if cc != null:
					cc.kick_dir(clampf(70.0 / maxf(dist, 1.0), 0.08, 1.0), (cp - (q.at as Vector3)).normalized())
		"roll":
			Sounds.fit(p, "far", dist, rng)
			p.pitch_scale = rng.randf_range(0.72, 0.9)
			p.volume_db = rng.randf_range(-17.0, -13.0)
		"layer":
			var lk := Sounds.kind_for(dist)
			Sounds.fit(p, lk, dist, rng)
			p.pitch_scale = Sounds.pitch_for(lk, dist, rng) * rng.randf_range(0.88, 0.97)
			p.volume_db = Sounds.volume_for(lk, dist) - rng.randf_range(4.0, 7.0)
		_:
			var sk := Sounds.kind_for(dist)
			Sounds.fit(p, sk, dist, rng)
			p.pitch_scale = Sounds.pitch_for(sk, dist, rng)
			p.volume_db = Sounds.volume_for(sk, dist)
	p.play()
	heard += 1
	if kind != "layer":
		_last_ms = now
		_last_dist = dist


## A free player, else the one nearest the end of what it plays (its roll goes on in its tail).
func _player() -> AudioStreamPlayer3D:
	var best := _p[0]
	var best_left := INF
	for p in _p:
		if not p.playing:
			return p
		var left := p.stream.get_length() - p.get_playback_position() if p.stream != null else 0.0
		if left < best_left:
			best_left = left
			best = p
	return best


# --- fires ------------------------------------------------------------------------------------------------------------------------------

## The nearest burning things in earshot get the fire voices (their crackle faded in and out by how hard each burns).
func _fires(cp: Vector3) -> void:
	var near: Array = []
	if bolts != null:
		for f: Dictionary in bolts.fires:
			var fp: Vector3 = f.pos
			var d := fp.distance_to(cp)
			if d < FIRE_R:
				var fade := 1.0 - smoothstep(float(f.life) * 0.7, float(f.life), float(f.t))
				near.append([d, fp + Vector3(0, 0.6, 0), 0.85 * fade, 1.0])
		var tr: Variant = bolts.get("trees")
		if tr != null:
			for b: Dictionary in tr.burning():
				var bp: Vector3 = (b.base as Vector3) + Vector3(0, float(b.h) * 0.6, 0)
				var d2 := bp.distance_to(cp)
				if d2 < FIRE_R + 10.0:
					var life := float(b.life)
					var k := smoothstep(0.0, 3.0, float(b.t)) * (1.0 - smoothstep(life * 0.7, life, float(b.t)))
					near.append([d2, bp, k, 0.78])
	near.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	var s: AudioStream = Sounds.fire_loop() if not near.is_empty() else null
	for i in _fire.size():
		var v := _fire[i]
		if i < near.size() and s != null and float(near[i][2]) > 0.02:
			var e: Array = near[i]
			v.global_position = e[1]
			var db := -17.0 + linear_to_db(float(e[2]))
			if not v.playing:
				v.stream = s
				v.pitch_scale = float(e[3]) * rng.randf_range(0.94, 1.06)
				v.volume_db = -40.0
				v.play(rng.randf() * maxf(s.get_length() - 0.5, 0.0))
			v.volume_db = move_toward(v.volume_db, db, 10.0)        # a 0.5 s tick: in over about two ticks, no jump
		elif v.playing:
			v.volume_db -= 12.0
			if v.volume_db < -45.0:
				v.stop()


# --- meteors -----------------------------------------------------------------------------------------------------------------------------

## A meteor starting down onto `at`, landing in `dur` s: a tearing rush by its bearing, timed to end on the impact.
func meteor(at: Vector3, cp: Vector3, dur: float) -> void:
	var s := CueBank.stream("meteor_rush")
	if s == null:
		return
	var to := at - cp
	to.y = 0.0
	var dist := to.length()
	_rush.stream = s
	_rush.global_position = cp + (to.normalized() if dist > 0.1 else Vector3.FORWARD) * OUT + Vector3(0, 12, 0)
	_rush.pitch_scale = clampf(2.2 / maxf(dur, 0.5), 0.8, 1.4) * rng.randf_range(0.95, 1.05)       # the cue is 2.2 s: its tear ends on the impact
	_rush.volume_db = lerpf(-4.0, -16.0, clampf((dist - 30.0) / 280.0, 0.0, 1.0))
	_rush.play()


## The 1.4 s before a strike called for the wanderer: the air crackles with static round him, rising.
func static_rise(at: Vector3) -> void:
	CueBank.play_at("strike_static", at + Vector3(0, 1.4, 0), 0.0)
