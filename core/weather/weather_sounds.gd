extends RefCounted
## THE WEATHER'S RECORDED SOUNDS (Luke, 25 Nov: "why does lightning not sound like lightning"). Thunder, rain and wind are no longer synthesised:
## they are cut and cleaned from CC0 / public-domain recordings (tools/audio/weather_thunder.py, weather_beds.py; docs/weather_sounds.md) into
## art/audio/weather/. This is their bank:
##   THUNDER   three sets by the strike's distance: CLOSE (a sharp, bright crack over a deep body and a sub thump), MID (a softer crack ahead of
##             a roll), FAR (long, low, high-cut rolls). `fit` picks a variant (never one of the last three played in that set: 30 Nov, WX-2,
##             five close takes came round several times a storm) and sets the player's low-pass, which grows with distance; pitch and level
##             jitter come from `pitch_for` / `volume_for`. The delay by distance / 343 m/s is the callers' (weather.gd, weather_voices.gd).
##             A set holds every `thunder_<set>_<n>.ogg` that is imported, up to MAX_TAKES (30 Nov: the close set grew from 5 to 12 takes,
##             new cracks over other rolls; a take not yet imported is simply not in the set).
##             A player still ringing with a roll when it is asked for the next strike hands that roll to a tail player of its own, so a new
##             strike never cuts the last one's roll dead (30 Nov, WX-2: the slow front's one player cut a 14 s far roll at every strike).
##   RAIN      light, heavy and torrential open-ground loops (crossfaded by the rain's strength) and the leaves, roof and water layers.
##   WIND      a steady bed, three gust swells (played when a gust arrives) and the gale's howl.
##   BEDS      the intense kinds' own beds (bed_<id>.ogg, 30 Nov, WX-3: 30-40 s at 32 kHz, high-passed at 35 Hz and levelled by loudness,
##             built from the recordings above and in-house synthesis by tools/audio/weather_beds2.py); `bed()` answers null for one not
##             imported yet and weather_audio.gd falls back to its synth bed.
##   FIRE      `fire_loop()`: a burning tree's and a grass fire's crackle (bed_fire_near.ogg, else the brazier's loop, looped over its length).
## Streams load once (`warm`, behind the loading cover); beds are looped. Static; load by path.

const DIR := "res://art/audio/weather/"
const SETS := {"close": 5, "mid": 6, "far": 7}           ## the takes every build has (the floor of each set; more are found by `count`)
const MAX_TAKES := 16
const NO_REPEAT := 3                                     ## a take is not played again until this many others have been
const CLOSE_M := 400.0     ## a strike nearer than this is a CLOSE crack
const MID_M := 1100.0      ## nearer than this a MID strike, beyond it a FAR roll
const BEDS := ["rain_light", "rain_heavy", "rain_torrential", "rain_leaves", "rain_roof", "rain_water", "wind_bed", "wind_howl"]
const GUSTS := 3
const BRAZIER := "res://art/audio/brazier_loop.wav"
## distance (m) -> low-pass cutoff (Hz): the air takes the top of a far strike
const CUTOFF := [[0.0, 20000.0], [200.0, 15000.0], [400.0, 8500.0], [700.0, 5200.0], [1100.0, 3000.0], [1800.0, 1600.0], [3000.0, 1000.0]]

static var _cache := {}
static var _count := {}      ## set -> how many takes are imported
static var _last := {}       ## set -> [indices just played, newest last]; "gust" -> the index just played
static var _bus := {}        ## player instance id -> {"bus": own low-pass bus, "orig": the bus it was on}
static var _tails := {}      ## player instance id -> its tail player (the roll it was playing when the next strike came)


static func stream(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var path := DIR + id + ".ogg"
	var s: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
	if s is AudioStreamOggVorbis and (id in BEDS or id.begins_with("bed_")):
		(s as AudioStreamOggVorbis).loop = true
	_cache[id] = s
	return s


## The takes of a thunder set that are imported (the build's own, and the new ones once `--import` has run).
static func count(kind: String) -> int:
	if _count.has(kind):
		return int(_count[kind])
	var n := 0
	for i in MAX_TAKES:
		if not ResourceLoader.exists("%sthunder_%s_%d.ogg" % [DIR, kind, i]):
			break
		n = i + 1
	n = maxi(n, int(SETS.get(kind, 1)))
	_count[kind] = n
	return n


## Load everything once (the loading cover): the decoded files are small, the beds stream.
static func warm() -> void:
	for id: String in BEDS:
		stream(id)
	for k: String in SETS:
		for i in count(k):
			stream("thunder_%s_%d" % [k, i])
	for i in GUSTS:
		stream("wind_gust_%d" % i)


static func kind_for(dist: float) -> String:
	return "close" if dist < CLOSE_M else ("mid" if dist < MID_M else "far")


## A variant of the set that is none of the last few played (NO_REPEAT, fewer when the set is small).
static func pick(kind: String, rng: RandomNumberGenerator) -> AudioStream:
	var n := count(kind)
	var recent: Array = _last.get(kind, [])
	var keep := mini(NO_REPEAT, n - 1)
	var free: Array[int] = []
	for i in n:
		if not recent.slice(maxi(0, recent.size() - keep)).has(i):
			free.append(i)
	var i2: int = free[rng.randi() % free.size()] if not free.is_empty() else rng.randi_range(0, n - 1)
	recent.append(i2)
	while recent.size() > NO_REPEAT:
		recent.pop_front()
	_last[kind] = recent
	var s := stream("thunder_%s_%d" % [kind, i2])
	return s if s != null else stream("thunder_%s_0" % kind)


static func gust(rng: RandomNumberGenerator) -> AudioStream:
	var i := rng.randi_range(0, GUSTS - 1)
	if i == int(_last.get("gust", -1)):
		i = (i + 1 + rng.randi_range(0, GUSTS - 2)) % GUSTS
	_last["gust"] = i
	return stream("wind_gust_%d" % i)


static func pitch_for(kind: String, dist: float, rng: RandomNumberGenerator) -> float:
	match kind:
		"close":
			return rng.randf_range(0.9, 1.08)
		"mid":
			return rng.randf_range(0.88, 1.05)
	return rng.randf_range(0.84, 1.03) * lerpf(1.0, 0.88, clampf((dist - MID_M) / 1800.0, 0.0, 1.0))


## Player level in dB (the files are levelled to the old synth's loudness; this is the old sites' distance ramp).
static func volume_for(kind: String, dist: float) -> float:
	match kind:
		"close":
			return lerpf(0.0, -5.0, clampf((dist - 40.0) / (CLOSE_M - 40.0), 0.0, 1.0))
		"mid":
			return lerpf(-4.0, -8.0, clampf((dist - CLOSE_M) / (MID_M - CLOSE_M), 0.0, 1.0))
	return lerpf(-8.0, -13.0, clampf((dist - MID_M) / 1800.0, 0.0, 1.0))


static func cutoff_for(dist: float) -> float:
	for i in range(1, CUTOFF.size()):
		var a: Array = CUTOFF[i - 1]
		var b: Array = CUTOFF[i]
		if dist <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (dist - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(CUTOFF[CUTOFF.size() - 1][1])


## A variant of the set for `dist` into the player, behind a low-pass that grows with distance. Pitch and level are the caller's
## (`pitch_for`, `volume_for`), so each site keeps its own trim. A roll still sounding on the player goes on in its tail player.
static func fit(p: AudioStreamPlayer3D, kind: String, dist: float, rng: RandomNumberGenerator) -> void:
	_hand_off(p)
	p.stream = pick(kind, rng)
	_lowpass(p, cutoff_for(dist))


## The player's own low-pass bus (made once, sending to the bus it was on), its cutoff set. 14 Dec: a bus whose player is gone (the
## last night's, freed with its zone) is taken over by name before a new one is added: every load added about twelve more, never removed.
static func _lowpass(p: AudioStreamPlayer3D, cutoff: float, orig: StringName = &"") -> void:
	var id := p.get_instance_id()
	if not _bus.has(id):
		var send: StringName = orig if orig != &"" else p.bus
		var nm := _free_bus()
		if nm == &"":
			var k := 0
			while AudioServer.get_bus_index("WxThunder%d" % k) >= 0:
				k += 1
			nm = StringName("WxThunder%d" % k)
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, nm)
			AudioServer.add_bus_effect(idx, AudioEffectLowPassFilter.new())
		AudioServer.set_bus_send(AudioServer.get_bus_index(nm), send)
		_bus[id] = {"bus": nm, "orig": send}
	var b := int(AudioServer.get_bus_index(_bus[id].bus))
	if b < 0:
		return
	var fx := AudioServer.get_bus_effect(b, 0) as AudioEffectLowPassFilter
	if fx != null:
		fx.cutoff_hz = cutoff
	p.bus = _bus[id].bus


## `a` onto a bus `nm` with a low-pass on it, sending to `send` (made once, found again by name on the next load); returns its filter,
## or null when `send` does not exist (a bare test scene: `a` stays where it was). 14 Dec: the wind bed's (weather.gd), its gust
## opening the filter instead of raising the pitch.
static func lowpass_bus(a: AudioStreamPlayer, nm: StringName, send: StringName) -> AudioEffectLowPassFilter:
	if AudioServer.get_bus_index(send) < 0:
		return null
	a.bus = nm
	var bi := AudioServer.get_bus_index(nm)
	if bi < 0:
		bi = AudioServer.bus_count
		AudioServer.add_bus(bi)
		AudioServer.set_bus_name(bi, nm)
		AudioServer.add_bus_effect(bi, AudioEffectLowPassFilter.new())
	AudioServer.set_bus_send(bi, send)
	return AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter


## A low-pass bus left by a player that no longer exists (its entry and its tail's dropped), or &"" when every one is in use.
static func _free_bus() -> StringName:
	for old_id: int in _bus.keys():
		if is_instance_id_valid(old_id):
			continue
		var nm: StringName = _bus[old_id].bus
		_bus.erase(old_id)
		_tails.erase(old_id)
		if AudioServer.get_bus_index(nm) >= 0:
			return nm
	return &""


## Make `p`'s low-pass bus and its tail player now (behind the loading cover: a bus added to the audio server mid-storm is a lock on
## the audio thread at the first strike). `p` must already have its parent.
static func prepare(p: AudioStreamPlayer3D) -> void:
	_lowpass(p, 20000.0)
	_tail(p)


## The roll `p` is still playing goes on, from where it is, in `p`'s tail player (made once, beside it), with its own low-pass.
static func _hand_off(p: AudioStreamPlayer3D) -> void:
	if not p.playing or p.stream == null or p.get_parent() == null:
		return
	var at := p.get_playback_position()
	if p.stream.get_length() - at < 0.5:
		return                                    # the last half second of a roll: let it go
	var id := p.get_instance_id()
	var t := _tail(p)
	var cut := 20000.0
	if t == null:
		return
	if _bus.has(id):
		var bi := AudioServer.get_bus_index(_bus[id].bus)
		var fx := AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter if bi >= 0 else null
		cut = fx.cutoff_hz if fx != null else cut
	_lowpass(t, cut, _bus[id].orig if _bus.has(id) else p.bus)
	t.stream = p.stream
	t.pitch_scale = p.pitch_scale
	t.volume_db = p.volume_db - 1.5
	t.global_position = p.global_position
	t.play(at)


## A big fire's crackle, looped over its whole length (a burning tree, a grass fire): the weather's own when imported, else the
## brazier's. (The brazier's import has no loop points: a loop end is set here from its length, in samples, whatever its compression.)
static func fire_loop() -> AudioStream:
	if _cache.has("_fire"):
		return _cache["_fire"]
	var s: AudioStream = stream("bed_fire_near")
	if s == null and ResourceLoader.exists(BRAZIER):
		var w := (load(BRAZIER) as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * float(w.mix_rate))
		s = w
	_cache["_fire"] = s
	return s


## An intense kind's recorded bed (bed_<id>.ogg), or null when it is not imported (the synth bed stands in).
static func bed(id: String) -> AudioStream:
	return stream("bed_" + id)


## `p`'s tail player, made once beside it (null when `p` has no parent).
static func _tail(p: AudioStreamPlayer3D) -> AudioStreamPlayer3D:
	var id := p.get_instance_id()
	var tv: Variant = _tails.get(id)
	if is_instance_valid(tv):
		return tv as AudioStreamPlayer3D
	if p.get_parent() == null:
		return null
	var t := AudioStreamPlayer3D.new()
	t.name = String(p.name) + "Tail"
	t.attenuation_model = p.attenuation_model
	t.panning_strength = p.panning_strength
	t.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.get_parent().add_child(t)
	_tails[id] = t
	var orig: StringName = _bus[id].orig if _bus.has(id) else p.bus
	_lowpass(t, 20000.0, orig)
	return t
