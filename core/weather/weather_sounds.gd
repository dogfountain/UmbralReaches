extends RefCounted
## THE WEATHER'S RECORDED SOUNDS (Luke, 25 Nov: "why does lightning not sound like lightning"). Thunder, rain and wind are no longer synthesised:
## they are cut and cleaned from CC0 / public-domain recordings (tools/audio/weather_thunder.py, weather_beds.py; docs/weather_sounds.md) into
## art/audio/weather/. This is their bank:
##   THUNDER   three sets by the strike's distance: CLOSE (a sharp, bright crack over a deep body and a sub thump), MID (a softer crack ahead of
##             a roll), FAR (long, low, high-cut rolls). `fit` picks a variant (never the one just played in that set) and sets the player's
##             low-pass, which grows with distance; pitch and level jitter come from `pitch_for` / `volume_for`. The delay by distance / 343 m/s
##             is the callers' (weather.gd, weather_bolts.gd).
##   RAIN      light, heavy and torrential open-ground loops (crossfaded by the rain's strength) and the leaves, roof and water layers.
##   WIND      a steady bed, three gust swells (played when a gust arrives) and the gale's howl.
## Streams load once (`warm`, behind the loading cover); beds are looped. Static; load by path.

const DIR := "res://art/audio/weather/"
const SETS := {"close": 5, "mid": 6, "far": 7}
const CLOSE_M := 400.0     ## a strike nearer than this is a CLOSE crack
const MID_M := 1100.0      ## nearer than this a MID strike, beyond it a FAR roll
const BEDS := ["rain_light", "rain_heavy", "rain_torrential", "rain_leaves", "rain_roof", "rain_water", "wind_bed", "wind_howl"]
const GUSTS := 3
## distance (m) -> low-pass cutoff (Hz): the air takes the top of a far strike
const CUTOFF := [[0.0, 20000.0], [200.0, 15000.0], [400.0, 8500.0], [700.0, 5200.0], [1100.0, 3000.0], [1800.0, 1600.0], [3000.0, 1000.0]]

static var _cache := {}
static var _last := {}       ## set / "gust" -> the index just played
static var _bus := {}        ## player instance id -> {"bus": own low-pass bus, "orig": the bus it was on}


static func stream(id: String) -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var s := load(DIR + id + ".ogg") as AudioStream
	if s != null and id in BEDS:
		(s as AudioStreamOggVorbis).loop = true
	_cache[id] = s
	return s


## Load everything once (the loading cover): the decoded files are small, the beds stream.
static func warm() -> void:
	for id: String in BEDS:
		stream(id)
	for k: String in SETS:
		for i in int(SETS[k]):
			stream("thunder_%s_%d" % [k, i])
	for i in GUSTS:
		stream("wind_gust_%d" % i)


static func kind_for(dist: float) -> String:
	return "close" if dist < CLOSE_M else ("mid" if dist < MID_M else "far")


## The variant of a set that was not the last one played.
static func pick(kind: String, rng: RandomNumberGenerator) -> AudioStream:
	var n := int(SETS[kind])
	var i := rng.randi_range(0, n - 1)
	if n > 1 and i == int(_last.get(kind, -1)):
		i = (i + 1 + rng.randi_range(0, n - 2)) % n
	_last[kind] = i
	return stream("thunder_%s_%d" % [kind, i])


static func gust(rng: RandomNumberGenerator) -> AudioStream:
	var i := rng.randi_range(0, GUSTS - 1)
	if i == int(_last.get("gust", -1)):
		i = (i + 1 + rng.randi_range(0, GUSTS - 2)) % GUSTS
	_last["gust"] = i
	return stream("wind_gust_%d" % i)


static func pitch_for(kind: String, dist: float, rng: RandomNumberGenerator) -> float:
	match kind:
		"close":
			return rng.randf_range(0.94, 1.06)
		"mid":
			return rng.randf_range(0.9, 1.04)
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
## (`pitch_for`, `volume_for`), so each site keeps its own trim.
static func fit(p: AudioStreamPlayer3D, kind: String, dist: float, rng: RandomNumberGenerator) -> void:
	p.stream = pick(kind, rng)
	var id := p.get_instance_id()
	if not _bus.has(id):
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		var nm := "WxThunder%d" % _bus.size()
		AudioServer.set_bus_name(idx, nm)
		AudioServer.set_bus_send(idx, p.bus)
		AudioServer.add_bus_effect(idx, AudioEffectLowPassFilter.new())
		_bus[id] = {"bus": StringName(nm), "orig": p.bus}
	var b := int(AudioServer.get_bus_index(_bus[id].bus))
	if b < 0:
		return
	var fx := AudioServer.get_bus_effect(b, 0) as AudioEffectLowPassFilter
	if fx != null:
		fx.cutoff_hz = cutoff_for(dist)
	p.bus = _bus[id].bus
