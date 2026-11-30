extends Node
## The weather and sound fixes of 30 Nov (audit 09, docs: /home/claude/audit_reports/fix_09_weather_audio.md), headless, no world:
##   godot --headless --path . res://zz/weather_audio_fix_test.tscn
## WX-1   a strike 1029 m off is heard after its 3 s (the queue outlives the bolt's slot)
## WX-2   the thunder sets never repeat one of the last three takes; the close set has at least its five
## WX-3   the fallback synth beds loop on whole beats (the blood moon's heart five to the 6 s loop)
## WX-4   the weather's law for the small life: a gale and the frost stop the insects, a storm the birds, the frost the frogs
## WX-7   every interior and landmark bed has no dead air and no step at its seam
## WX-8   every kind's home is a real region (the Far Reaches among them)
## WX-9   a night's forecast holds four or five majors, in order, inside the night
## WX-15  a zone has a door only when it says so
## WX-18  a one-shot fades out at its reach rather than stopping
## WX-21  snow, ice and leaves step and hoof sounds render
## Prints PASS or the failures; quits with their count.

const Sounds := preload("res://core/weather/weather_sounds.gd")
const Voices := preload("res://core/weather/weather_voices.gd")
const WxSynth := preload("res://core/weather/weather_synth.gd")
const WxState := preload("res://core/weather/wx_state.gd")
const Kinds := preload("res://core/weather/weather_kinds.gd")
const Director := preload("res://core/weather/weather_director.gd")
const InteriorBeds := preload("res://core/audio/interior_beds.gd")
const LandmarkVoices := preload("res://core/audio/landmark_voices.gd")
const AcousticZones := preload("res://core/audio/acoustic_zones.gd")
const Kit := preload("res://core/audio/synth_kit.gd")
const Foley := preload("res://core/vfx/foley.gd")

var fails := 0


func ok(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", msg)


func _ready() -> void:
	_thunder_sets()
	await _thunder_queue()
	_synth_loops()
	_life_law()
	_bed_seams()
	_homes()
	_forecast()
	_doors()
	_edge()
	_foley()
	print("WXFIX %s" % ("PASS" if fails == 0 else "FAIL %d" % fails))
	get_tree().quit(fails)


func _thunder_sets() -> void:
	ok(Sounds.count("close") >= 5 and Sounds.count("mid") >= 6 and Sounds.count("far") >= 7, "the thunder sets have their takes (%d/%d/%d)" % [Sounds.count("close"), Sounds.count("mid"), Sounds.count("far")])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var last: Array = []
	var bad := 0
	for i in 60:
		var s := Sounds.pick("close", rng)
		if s != null and last.slice(maxi(0, last.size() - mini(3, Sounds.count("close") - 1))).has(s):
			bad += 1
		last.append(s)
	ok(bad == 0, "no close take repeats one of the last three (%d repeats)" % bad)


func _thunder_queue() -> void:
	var v: Node = Voices.new()
	add_child(v)
	v.setup(null, 7)
	v.strike(Vector3(1029, 0, 0), 1029.0, 1029.0 / 343.0)
	for i in 20:
		v.step(0.1, Vector3.ZERO)                 # two seconds: not yet
	ok(int(v.get("heard")) == 0, "a 1029 m strike is not heard after 2 s")
	for i in 15:
		v.step(0.1, Vector3.ZERO)                 # 3.5 s: it has arrived (a bolt's slot lives 1 s: WX-1)
	ok(int(v.get("heard")) >= 1, "a 1029 m strike is heard after its 3 s (%d)" % int(v.get("heard")))
	await get_tree().process_frame
	v.queue_free()


func _synth_loops() -> void:
	var s := WxSynth.stream("blood_beat")
	ok(s != null and absf(float(s.data.size()) * 0.5 / float(WxSynth.RATE) - 6.0) < 0.01, "the fallback heartbeat loops at 6.0 s (five 1.2 s beats)")


func _life_law() -> void:
	WxState.reset()
	WxState.ground_frost = 0.0
	ok(WxState.life("insects") > 0.99 and WxState.life("birds") > 0.99 and WxState.life("frogs") > 0.99, "a clear night: all sing")
	WxState.w["gale"] = 1.0
	ok(WxState.life("insects") < 0.05 and WxState.life("birds") < 0.05, "a gale hushes insects and birds")
	WxState.reset()
	WxState.ground_frost = 1.0
	ok(WxState.life("insects") < 0.05 and WxState.life("frogs") < 0.05 and WxState.life("birds") > 0.6, "the frost stops the insects and frogs, not the owls (%.2f)" % WxState.life("birds"))
	WxState.ground_frost = 0.0
	WxState.w["thunderstorm"] = 1.0
	ok(WxState.life("birds") < 0.05, "a thunderstorm hushes the birds")
	WxState.reset()
	WxState.ground_frost = 0.0


func _bed_seams() -> void:
	for id: String in InteriorBeds.BEDS:
		_loop_ok("interior " + id, InteriorBeds.build(id), InteriorBeds.LEN)
	for id2: String in LandmarkVoices.BEDS:
		_loop_ok("landmark " + id2, LandmarkVoices.build(id2), LandmarkVoices.LEN)


func _loop_ok(what: String, pcm: PackedFloat32Array, ln: float) -> void:
	ok(absf(float(pcm.size()) / float(Kit.RATE) - ln) < 0.01, "%s is %.0f s" % [what, ln])
	var w := int(0.25 * float(Kit.RATE))
	var rms: Array[float] = []
	var peak := 0.0
	var i := 0
	while i + w <= pcm.size():
		var sq := 0.0
		for j in w:
			sq += pcm[i + j] * pcm[i + j]
			peak = maxf(peak, absf(pcm[i + j]))
		rms.append(sqrt(sq / float(w)))
		i += w
	var sorted := rms.duplicate()
	sorted.sort()
	var med: float = sorted[int(sorted.size() * 0.5)]
	ok(sorted[0] > 0.15 * med, "%s has no dead air (quietest quarter second %.3f, median %.3f)" % [what, sorted[0], med])
	# the step from the last sample to the first is no bigger than the bed's own steps (its 99th percentile, with room)
	var steps: Array[float] = []
	var k := 1
	while k < pcm.size():
		steps.append(absf(pcm[k] - pcm[k - 1]))
		k += 7
	steps.sort()
	var p99: float = steps[int(float(steps.size()) * 0.99)]
	var wrap := absf(pcm[pcm.size() - 1] - pcm[0])
	ok(wrap <= 1.5 * p99 + 0.002, "%s has no step at its seam (%.4f against its own %.4f)" % [what, wrap, p99])


func _homes() -> void:
	var missing: Array[String] = []
	for id: String in Kinds.IDS:
		for h: String in Kinds.f(id, "home", []):
			if Kinds.home_centre(h) == Vector2.INF:
				missing.append("%s:%s" % [id, h])
	ok(missing.is_empty(), "every home is a region (%s)" % str(missing))
	ok((Kinds.f("wisp_swarm", "home", []) as Array).has("lanternwood") and (Kinds.f("blizzard", "home", []) as Array).has("greyfell"), "the Far Reaches are homes")


func _forecast() -> void:
	var d: Node = Director.new()
	d.setup(null, 11)
	var plan: Dictionary = d.get("plan")
	var m: Array = plan.get("majors", [])
	var sorted := m.duplicate()
	sorted.sort()
	ok(m.size() >= 4 and m.size() <= 5 and m == sorted and float(m[0]) >= 0.12 and float(m[m.size() - 1]) <= 0.94, "a night's majors: four or five, in order, in the night (%s)" % str(m))
	ok(int(Director.MAX_EVENTS) == 2, "two events at once at most")
	d.free()
	WxState.reset()


func _doors() -> void:
	AcousticZones.clear()
	AcousticZones.register(AABB(Vector3(0, 0, 0), Vector3(10, 5, 10)), "cave", "cave")
	AcousticZones.register(AABB(Vector3(20, 0, 0), Vector3(10, 5, 10)), "hall", "hall", true)
	ok(not AcousticZones.door_at(Vector3(5, 2, 5)) and AcousticZones.door_at(Vector3(25, 2, 5)), "a cave has no door, a hall said to have one has")
	AcousticZones.clear()


func _edge() -> void:
	ok(Sfx.edge_db(20.0, 40.0) == 0.0 and Sfx.edge_db(40.0, 40.0) <= -47.0 and Sfx.edge_db(32.0, 40.0) < 0.0, "a one-shot fades toward its reach")
	ok(Sfx.reach_of(null) == Sfx.MAX_D, "a one-shot of no kind reaches the default")


func _foley() -> void:
	for k: String in ["step_snow", "step_ice", "step_leaves", "hoof_snow", "hoof_ice", "hoof_leaves"]:
		var pcm := Foley.render(k, 1)
		var peak := 0.0
		for x in pcm:
			peak = maxf(peak, absf(x))
		ok(pcm.size() > 800 and peak > 0.001 and is_finite(peak), "%s renders (peak %.3f)" % [k, peak])
