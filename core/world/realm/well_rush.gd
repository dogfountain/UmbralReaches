extends RefCounted
## (No class_name: const WellRush := preload("res://core/world/realm/well_rush.gd").) The Well of Echoes' fall's sound.

const Loops := preload("res://core/world/realm/landmarks/landmark_sound.gd")
const SELF := "res://core/world/realm/well_rush.gd"


## A loop of filtered noise: the rush of a fall. 1.6 s at 22.05 kHz, seamless (the ends crossfade).
static func rush() -> AudioStreamWAV:
	return Loops.loop("well_rush", _rush, SELF)


static func _rush() -> PackedByteArray:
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
	return Loops._pcm(raw, n, fade, 9000.0)
