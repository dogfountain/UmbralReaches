extends Node
## THE WEATHER'S SOUND (Luke, 24 Nov: each kind has "its sound bed"). One looping player per bed, its level the strongest of (the kind's
## weight at the camera x the kind's bed level), eased per frame (0.9 s), muffled to a third under a roof or indoors, stopped when
## silent. Thunder is the lightning system's (weather_bolts.gd, weather_voices.gd); rain and wind are the Weather node's beds (the
## director raises what they follow). Load by path.
## 30 Nov (WX-3): the beds were 5.5 s synth loops at 16 kHz, most of their energy under 80 Hz, peak-normalised (so the inaudible sub set
## the level): a blood moon's heartbeat stumbled at every turn, wisps, hail and fire repeated every 5.5 s, and the void storm, eclipse,
## tremors and blood moon were close to silent on a laptop or a TV. Each bed is now a 40 s loop built from the game's own recordings and
## synthesis (weather_sounds.gd `bed`: bed_<id>.ogg, levelled by loudness, high-passed at 35 Hz) at REC_TOPS; until it is imported the
## synth bed (weather_synth.gd) plays at its old TOPS. The gale's bed is the recorded wind howl. The tornado's roar comes from its
## funnel's bearing (WX-22: it was all round the listener). The blood moon's heartbeat is a bed of its own, `blood_beat`, and steps
## back while the Gloom's own heart beats (cue_router.gd past 80 %: two hearts out of step, WX-16).

const TickPhase := preload("res://core/util/tick_phase.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Synth := preload("res://core/weather/weather_synth.gd")
const Sounds := preload("res://core/weather/weather_sounds.gd")
const Reg := preload("res://core/world/night_life/night_registry.gd")

## top of each synth bed in dB at level 1 (the AmbOut bus carries them with the other beds)
const TOPS := {"gale": -12.0, "hail": -10.0, "blizzard": -12.0, "ash": -16.0, "fire": -14.0, "rumble": -9.0, "aurora": -20.0, "void": -15.0,
	"ghost": -18.0, "wisps": -20.0, "locust": -17.0, "blood": -14.0, "blood_beat": -14.0, "dust": -14.0, "quake": -8.0, "tornado": -10.0}
## top of each recorded bed (the files sit at -20 LUFS, aurora and wisps at -22): at full a bed lands about -26 to -31 LUFS on the
## bus, under a heavy rain's -26 (the rain bed's -15.5 LUFS at its -10.5 dB top)
const REC_TOPS := {"hail": -7.0, "blizzard": -8.0, "ash": -9.0, "fire": -9.0, "rumble": -7.0, "aurora": -9.0, "void": -8.0,
	"ghost": -10.0, "wisps": -9.0, "locust": -10.0, "blood": -10.0, "blood_beat": -9.0, "dust": -8.0, "quake": -6.0, "tornado": -6.0}
const POSITIONAL := ["tornado"]            ## beds placed on a bearing (attenuation off: the kind's weight already carries the distance)
const OUT := 25.0
const GLOOM_HEART := 0.8                   ## the Gloom's heart beats past this (cue_router.gd)

var weather: Variant
var _players := {}                         ## id -> AudioStreamPlayer or AudioStreamPlayer3D
var _top := {}                             ## id -> its top dB (recorded or synth)
var _lvl := {}
var _want := {}
var _tick := 0.0
var _acc := 0.0
var _out := 1.0
var _gloom := 0.0


func setup(w: Variant) -> void:
	_tick = TickPhase.first(self, 0.2)
	name = "WeatherAudio"
	weather = w
	var bus: StringName = &"AmbOut" if AudioServer.get_bus_index("AmbOut") >= 0 else &"Ambience"
	for id: String in Synth.IDS:
		var s: AudioStream = Sounds.stream("wind_howl") if id == "gale" else Sounds.bed(id)
		var rec := s != null
		if s == null:
			s = Synth.stream(id)
		var p: Node
		if id in POSITIONAL:
			var p3 := AudioStreamPlayer3D.new()
			p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			p3.panning_strength = 0.9
			p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
			p3.stream = s
			p3.bus = bus
			p3.volume_db = -80.0
			p = p3
		else:
			var p2 := AudioStreamPlayer.new()
			p2.stream = s
			p2.bus = bus
			p2.volume_db = -80.0
			p = p2
		p.name = id.capitalize()
		add_child(p)
		_players[id] = p
		_top[id] = float(REC_TOPS.get(id, -10.0)) if (rec and id != "gale") else float(TOPS.get(id, -14.0))
		_lvl[id] = 0.0
		_want[id] = 0.0
	Events.gloom_changed.connect(func(v: float, m: float) -> void: _gloom = v / maxf(m, 0.001))


func _process(delta: float) -> void:
	_acc += delta
	if _acc < 1.0 / 30.0:                      # (a bed eased over 0.9 s: thirty steps a second, not one for each of the frames)
		return
	delta = _acc
	_acc = 0.0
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
		if _gloom > GLOOM_HEART and _want.has("blood_beat"):
			_want["blood_beat"] = float(_want["blood_beat"]) * 0.15
		_place()
	var roof := float(weather.get("outdoor")) if weather != null else 1.0
	_out = lerpf(_out, roof * (1.0 - Reg.indoor), 1.0 - exp(-delta / 0.5))
	var muffle := lerpf(0.3, 1.0, _out)
	var k := 1.0 - exp(-delta / 0.9)
	for id: String in _players:
		var l := lerpf(float(_lvl[id]), float(_want[id]) * muffle, k)
		_lvl[id] = l
		var p: Node = _players[id]
		if l < 0.015:
			if p.playing:
				p.stop()
			continue
		p.volume_db = float(_top[id]) + linear_to_db(clampf(l, 0.0001, 1.3))
		if not p.playing:
			p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0))        # a random start: two nights' storms are not the same 40 s


## The positional beds on their bearing from the camera (the tornado's roar from its funnel).
func _place() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	for id: String in POSITIONAL:
		var p := _players[id] as AudioStreamPlayer3D
		if p == null or float(_want[id]) <= 0.0 and not p.playing:
			continue
		var cp := cam.global_position
		var f := WxState.funnel
		var to := (f - cp) if f != Vector3.INF else -cam.global_basis.z * 50.0
		to.y = 0.0
		p.global_position = cp + (to.normalized() if to.length() > 0.5 else Vector3.FORWARD) * OUT + Vector3(0, 4, 0)


## Loading cover: nothing to compile (the streams are built in setup); kept so every weather part has the same warm interface.
func warm(_on: bool, _at := Vector3.ZERO) -> void:
	pass
