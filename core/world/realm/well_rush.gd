extends RefCounted
## (No class_name: const WellRush := preload("res://core/world/realm/well_rush.gd").) The Well of Echoes' fall's sound.


## A loop of filtered noise: the rush of a fall. 1.6 s at 22.05 kHz, seamless (the ends crossfade).
static func rush() -> AudioStreamWAV:
	var n := 35280
	var fade := 3000
	var rng := RandomNumberGenerator.new()
	rng.seed = 37301
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n + fade:
		var w := rng.randf_range(-1.0, 1.0)
		lp1 += (w - lp1) * 0.18
		lp2 += (lp1 - lp2) * 0.35
		raw[i] = lp1 * 0.6 + lp2 * 0.7
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	for i in n:
		var v := raw[i]
		if i < fade:
			var t := float(i) / float(fade)
			v = raw[i] * t + raw[n + i] * (1.0 - t)
		pcm.encode_s16(i * 2, clampi(int(v * 9000.0), -32000, 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	wav.data = pcm
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
