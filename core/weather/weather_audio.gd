extends Node
## THE WEATHER'S SOUND (Luke, 24 Nov: each kind has "its sound bed"). One looping AudioStreamPlayer per bed of weather_synth.gd, its level the
## strongest of (the kind's weight at the camera x the kind's bed level), eased per frame (0.9 s), muffled to a third under a roof or indoors,
## stopped when silent. The gale's bed is the recorded wind howl (weather_sounds.gd); thunder is the lightning system's (weather_bolts.gd); rain and wind are the Weather node's beds (the director raises
## what they follow). The streams are built once in setup, behind the loading cover. Load by path.

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Synth := preload("res://core/weather/weather_synth.gd")
const Sounds := preload("res://core/weather/weather_sounds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

## top of each bed in dB at level 1 (the AmbOut bus carries them with the other beds)
const TOPS := {"gale": -12.0, "hail": -10.0, "blizzard": -12.0, "ash": -16.0, "fire": -14.0, "rumble": -9.0, "aurora": -20.0, "void": -15.0,
	"ghost": -18.0, "wisps": -20.0, "locust": -17.0, "blood": -14.0, "dust": -14.0, "quake": -8.0, "tornado": -10.0}

var weather: Variant
var _players := {}
var _lvl := {}
var _want := {}
var _tick := 0.0
var _out := 1.0


func setup(w: Variant) -> void:
	_tick = TickPhase.first(self, 0.2)
	name = "WeatherAudio"
	weather = w
	var bus: StringName = &"AmbOut" if AudioServer.get_bus_index("AmbOut") >= 0 else &"Ambience"
	for id: String in Synth.IDS:
		var p := AudioStreamPlayer.new()
		p.name = id.capitalize()
		p.stream = Sounds.stream("wind_howl") if id == "gale" else Synth.stream(id)       # the gale is the recorded howl (weather_sounds.gd)
		p.bus = bus
		p.volume_db = -80.0
		add_child(p)
		_players[id] = p
		_lvl[id] = 0.0
		_want[id] = 0.0


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = TickPhase.next(_tick, 0.2)
		for id: String in _want:
			_want[id] = 0.0
		for kid: String in WxState.w:
			if not Kinds.KINDS.has(kid):
				continue
			var we := float(WxState.w[kid])
			var beds: Dictionary = Kinds.f(kid, "beds", {})
			for b: String in beds:
				if _want.has(b):
					_want[b] = maxf(float(_want[b]), we * float(beds[b]))
	var roof := float(weather.get("outdoor")) if weather != null else 1.0
	_out = lerpf(_out, roof * (1.0 - Reg.indoor), 1.0 - exp(-delta / 0.5))
	var muffle := lerpf(0.3, 1.0, _out)
	var k := 1.0 - exp(-delta / 0.9)
	for id: String in _players:
		var l := lerpf(float(_lvl[id]), float(_want[id]) * muffle, k)
		_lvl[id] = l
		var p: AudioStreamPlayer = _players[id]
		if l < 0.015:
			if p.playing:
				p.stop()
			continue
		p.volume_db = float(TOPS.get(id, -14.0)) + linear_to_db(clampf(l, 0.0001, 1.3))
		if not p.playing:
			p.play()


## Loading cover: nothing to compile (the streams are built in setup); kept so every weather part has the same warm interface.
func warm(_on: bool, _at := Vector3.ZERO) -> void:
	pass
