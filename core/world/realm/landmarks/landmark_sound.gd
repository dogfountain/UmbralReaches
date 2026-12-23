extends RefCounted
## The landmarks' sound beds, synthesised once as seamless 16-bit loops (the way well_rush.gd makes the Well's fall; no class_name):
##   roar()   the Falling Mountain: a low body of water on rock under a broken hiss; much louder and deeper than the Well's rush
##   hum()    the Moonbridge: wind finding the arch, a slow breathy chord that swells and falls
##   lap()    the Drowned Tower: water against stone, the slow slap of a lake round an island

const GenCache := preload("res://core/world/realm/gen_cache.gd")
const SELF := "res://core/world/realm/landmarks/landmark_sound.gd"

static var _cache := {}


## The loop `id`: its 16-bit samples from the disk cache, or made by `make` (of the script `src`) and kept there (GenCache). Made at every
## load, the three beds here and the Well's fall were 415,000 samples of script on the main thread.
static func loop(id: String, make: Callable, src := SELF, rate := 22050) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var key := "landmark_loop_" + id
	var kept: Variant = GenCache.load_var(key, src)
	var pcm := PackedByteArray()
	if kept is PackedByteArray and not (kept as PackedByteArray).is_empty():
		pcm = kept
	else:
		pcm = make.call()
		GenCache.save_var(key, src, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = pcm
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = pcm.size() / 2
	_cache[id] = wav
	return wav


static func _pcm(raw: PackedFloat32Array, n: int, fade: int, gain: float) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	for i in n:
		var v := raw[i]
		if i < fade:
			var t := float(i) / float(fade)
			v = raw[i] * t + raw[n + i] * (1.0 - t)       # the tail's overrun fades into the head: no click at the loop
		pcm.encode_s16(i * 2, clampi(int(v * gain), -32000, 32000))
	return pcm


static func roar() -> AudioStreamWAV:
	return loop("roar", _roar)


static func _roar() -> PackedByteArray:
	var n := 66150                                   # 3 s at 22.05 kHz
	var fade := 4000
	var rng := RandomNumberGenerator.new()
	rng.seed = 41101
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	var d := 0.0
	for i in n + fade:
		var w := rng.randf_range(-1.0, 1.0)
		a += (w - a) * 0.035                          # the deep body
		b += (a - b) * 0.12
		c += (w - c) * 0.22                           # the mid rush
		d += (c - d) * 0.5
		var swell := 0.82 + 0.18 * sin(float(i) * 0.00031) * sin(float(i) * 0.00083 + 1.0)
		raw[i] = (b * 2.6 + d * 0.55 + (w - c) * 0.1) * swell
	return _pcm(raw, n, fade, 7800.0)


static func hum() -> AudioStreamWAV:
	return loop("hum", _hum)


static func _hum() -> PackedByteArray:
	var n := 88200                                   # 4 s
	var fade := 5000
	var rng := RandomNumberGenerator.new()
	rng.seed = 41102
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var a := 0.0
	var b := 0.0
	for i in n + fade:
		var w := rng.randf_range(-1.0, 1.0)
		a += (w - a) * 0.05
		b += (a - b) * 0.2
		var t := float(i) / 22050.0
		var gust := 0.5 + 0.5 * sin(t * TAU / 4.0)       # one slow breath per loop: it joins up at the seam
		var tone := sin(t * TAU * 110.0) * 0.12 + sin(t * TAU * 165.0 + 0.7) * 0.07 + sin(t * TAU * 220.5) * 0.04
		raw[i] = (b * 1.5 + tone * gust) * (0.35 + 0.65 * gust)
	return _pcm(raw, n, fade, 6200.0)


static func lap() -> AudioStreamWAV:
	return loop("lap", _lap)


static func _lap() -> PackedByteArray:
	# 9.6 s: both slaps' periods (3.2 s and 4.8 s) divide it, so the rhythm runs on through the seam (30 Nov, the assets audit: 3.1 and
	# 4.3 s in a 4 s loop restarted the rhythm at the seam every 4 s, which the cross-fade blurred but did not hide)
	var n := 211680
	var fade := 5000
	var rng := RandomNumberGenerator.new()
	rng.seed = 41103
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var a := 0.0
	var b := 0.0
	for i in n + fade:
		var w := rng.randf_range(-1.0, 1.0)
		a += (w - a) * 0.09
		b += (a - b) * 0.3
		var t := float(i) / 22050.0
		var slap := pow(maxf(0.0, sin(t * TAU / 3.2 + 0.6)), 6.0) * 0.6 + pow(maxf(0.0, sin(t * TAU / 4.8 + 2.0)), 8.0) * 0.45
		raw[i] = b * (0.18 + slap)
	return _pcm(raw, n, fade, 8000.0)


static func release() -> void:
	_cache.clear()
