extends RefCounted
## Village sounds, synthesised once at load (village system; no class_name, no asset files):
## the anvil's ring (inharmonic partials, a hard transient), the quench's hiss (filtered noise
## with a falling bubble), an axe biting wood, a cutter's hammer on stone, a spade in earth, a slow knock on a plank door.
## (30 Nov, NPC-1: the street was mute) and the street's own: the fiddler's reel (a bowed string over an open-string drone, one
## 6.4 s phrase played phrase after phrase while he plays), a dog's bark, a hen's cluck and her alarm, a goat's bleat, a pig's grunt.
## Played through Sfx.play_stream (pooled positional voices). Load by path.

const RATE := 22050

const KINDS := ["anvil", "quench", "chop", "dress", "dig", "knock", "fiddle", "bark", "cluck", "squawk", "bleat", "grunt"]
const FIDDLE_LEN := 6.4                  ## s: one phrase of the reel (folk_roles.gd plays the next as one ends)
## The reel in eighth notes, semitones from D4 (a dorian tune that turns on itself: two bars out, two home).
const REEL := [0, 2, 4, 7, 9, 7, 4, 2, 0, 2, 4, 2, 0, -3, -5, -3, 0, 2, 4, 7, 9, 12, 9, 7, 4, 7, 4, 2, 0, 0, -5, 0]
const GenCache := preload("res://core/world/realm/gen_cache.gd")

static var _cache := {}


## Drop the engine resources held in static vars (called when the night is torn down): statics
## outlive the renderer at quit ("RID allocations leaked at exit"). Rebuilt on next use.
static func release() -> void:
	_cache.clear()


## Build every sound now (the village calls this during load). Synthesising one sample at a time
## in GDScript cost a ~30 ms frame the first time Hild struck the anvil; the PCM is cached too.
static func prewarm() -> void:
	for k: String in KINDS:
		stream(k)


static func stream(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var cached: Variant = GenCache.load_var("village_audio_" + kind, "res://core/life/village/village_audio.gd")
	if cached is PackedByteArray:
		_cache[kind] = _wav(cached)
		return _cache[kind]
	var s: AudioStreamWAV
	match kind:
		"anvil":
			s = _make(0.9, func(t: float, rng: RandomNumberGenerator) -> float:
				var v := 0.0
				for p: Array in [[612.0, 1.0, 5.0], [1187.0, 0.6, 7.0], [1903.0, 0.42, 9.0], [2741.0, 0.3, 12.0], [3622.0, 0.18, 16.0]]:
					v += sin(TAU * float(p[0]) * t) * float(p[1]) * exp(-t * float(p[2]))
				v += (rng.randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.8
				return v * 0.32)
		"quench":
			var lp := [0.0]
			s = _make(1.4, func(t: float, rng: RandomNumberGenerator) -> float:
				var n := rng.randf() * 2.0 - 1.0
				lp[0] = lerpf(lp[0], n, 0.35)
				var env := minf(t * 30.0, 1.0) * exp(-t * 2.2)
				var bub := sin(TAU * (380.0 - 160.0 * t) * t) * 0.12 * exp(-t * 3.0) * (0.5 + 0.5 * sin(t * 47.0))
				return (n - lp[0]) * env * 0.5 + bub)
		"chop":
			s = _make(0.35, func(t: float, rng: RandomNumberGenerator) -> float:
				var thud := sin(TAU * (160.0 - 90.0 * t) * t) * exp(-t * 22.0)
				var crack := (rng.randf() * 2.0 - 1.0) * exp(-t * 60.0)
				return (thud * 0.7 + crack * 0.5) * 0.6)
		"dress":
			s = _make(0.22, func(t: float, rng: RandomNumberGenerator) -> float:
				var tick := sin(TAU * 1480.0 * t) * 0.5 * exp(-t * 48.0) + sin(TAU * 2370.0 * t) * 0.3 * exp(-t * 70.0)
				return (tick + (rng.randf() * 2.0 - 1.0) * exp(-t * 110.0) * 0.7 + sin(TAU * 210.0 * t) * 0.35 * exp(-t * 40.0)) * 0.6)
		"dig":
			var lp2 := [0.0]
			s = _make(0.45, func(t: float, rng: RandomNumberGenerator) -> float:
				var n := rng.randf() * 2.0 - 1.0
				lp2[0] = lerpf(lp2[0], n, 0.12)
				return lp2[0] * minf(t * 40.0, 1.0) * exp(-t * 9.0) * 1.4)
		"knock":
			s = _make(0.3, func(t: float, rng: RandomNumberGenerator) -> float:
				return (sin(TAU * 120.0 * t) * 0.8 + sin(TAU * 247.0 * t) * 0.3 + (rng.randf() - 0.5) * 0.4 * exp(-t * 80.0)) * exp(-t * 26.0) * 0.7)
		"fiddle":
			# a bowed string: a bright harmonic stack on a phase that carries across the notes (no clicks), a little vibrato that
			# grows into each held note, the bow's grit, and the open D below it as a drone
			var ph := [0.0, 0.0]
			s = _make(FIDDLE_LEN, func(t: float, rng: RandomNumberGenerator) -> float:
				var step := 0.2
				var i := mini(int(t / step), REEL.size() - 1)
				var lt := t - float(i) * step
				var f := 293.66 * pow(2.0, float(REEL[i]) / 12.0) * (1.0 + 0.006 * sin(TAU * 5.6 * t) * smoothstep(0.04, 0.16, lt))
				ph[0] = fmod(float(ph[0]) + TAU * f / RATE, TAU)
				ph[1] = fmod(float(ph[1]) + TAU * 146.83 / RATE, TAU)
				var p0: float = ph[0]
				var v := sin(p0) + 0.5 * sin(p0 * 2.0) + 0.33 * sin(p0 * 3.0) + 0.22 * sin(p0 * 4.0) + 0.12 * sin(p0 * 5.0)
				var env := smoothstep(0.0, 0.025, lt) * (0.82 + 0.18 * exp(-lt * 9.0)) * (1.0 - 0.25 * smoothstep(0.17, 0.2, lt))
				var p1: float = ph[1]
				var drone := (sin(p1) + 0.4 * sin(p1 * 2.0) + 0.2 * sin(p1 * 3.0)) * 0.22
				return (v * env * 0.36 + drone * 0.5 + (rng.randf() - 0.5) * 0.035 * env) * smoothstep(0.0, 0.05, t))
		"bark":
			# a dog's "wuf": a falling voiced body with a breathy onset
			var bp := [0.0]
			s = _make(0.32, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := lerpf(520.0, 310.0, minf(t / 0.12, 1.0))
				bp[0] = fmod(float(bp[0]) + TAU * f / RATE, TAU)
				var p: float = bp[0]
				var voice := sin(p) * 0.6 + sin(p * 2.0) * 0.5 + sin(p * 3.0) * 0.35 + sin(p * 4.0) * 0.2
				var env := minf(t * 120.0, 1.0) * exp(-t * 13.0)
				return (voice * 0.55 + (rng.randf() - 0.5) * 0.7 * exp(-t * 40.0)) * env * 0.8)
		"cluck":
			# a hen's low "buk": two quick pulses of a nasal voice
			var cp := [0.0]
			s = _make(0.26, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := 430.0 - 60.0 * t
				cp[0] = fmod(float(cp[0]) + TAU * f / RATE, TAU)
				var p: float = cp[0]
				var pulse := exp(-t * 34.0) + 0.7 * exp(-maxf(t - 0.11, 0.0) * 34.0) * float(t > 0.11)
				return ((sin(p) * 0.4 + sin(p * 3.0) * 0.45 + sin(p * 5.0) * 0.2) + (rng.randf() - 0.5) * 0.25) * pulse * minf(t * 300.0, 1.0) * 0.8)
		"squawk":
			# her alarm: a high, harsh rising-falling cry
			var qp := [0.0]
			s = _make(0.5, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := 820.0 + 260.0 * sin(PI * minf(t / 0.45, 1.0))
				qp[0] = fmod(float(qp[0]) + TAU * f / RATE, TAU)
				var p: float = qp[0]
				var rasp := 0.65 + 0.35 * sin(TAU * 71.0 * t)
				return (sin(p) * 0.4 + sin(p * 2.0) * 0.35 + sin(p * 3.0) * 0.25 + (rng.randf() - 0.5) * 0.3) * rasp * minf(t * 60.0, 1.0) * (1.0 - smoothstep(0.3, 0.5, t)) * 0.7)
		"bleat":
			# a goat's "meh-eh-eh": a nasal voice shaken at 8 Hz
			var gp := [0.0]
			s = _make(0.85, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := 340.0 + 25.0 * sin(TAU * 1.2 * t)
				gp[0] = fmod(float(gp[0]) + TAU * f / RATE, TAU)
				var p: float = gp[0]
				var trem := 0.55 + 0.45 * sin(TAU * 8.0 * t)
				var v := sin(p) * 0.3 + sin(p * 2.0) * 0.35 + sin(p * 3.0) * 0.4 + sin(p * 4.0) * 0.25 + sin(p * 6.0) * 0.1
				return (v + (rng.randf() - 0.5) * 0.15) * trem * minf(t * 25.0, 1.0) * (1.0 - smoothstep(0.55, 0.85, t)) * 0.6)
		"grunt":
			# a pig's grunt: a low buzz through the snout
			var lp3 := [0.0]
			s = _make(0.36, func(t: float, rng: RandomNumberGenerator) -> float:
				var buzz := pow(absf(sin(PI * 92.0 * t)), 6.0) * 2.0 - 0.4
				lp3[0] = lerpf(float(lp3[0]), buzz + (rng.randf() - 0.5) * 0.6, 0.25)
				return float(lp3[0]) * minf(t * 40.0, 1.0) * exp(-t * 6.0) * 0.9)
		_:
			return null
	_cache[kind] = s
	GenCache.save_var("village_audio_" + kind, "res://core/life/village/village_audio.gd", s.data)
	return s


static func _make(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var data := PackedByteArray()
	data.resize(n * 2)
	var fade := int(0.02 * RATE)
	for i in n:
		var v := float(fn.call(float(i) / RATE, rng))
		if i > n - fade:
			v *= float(n - i) / float(fade)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return _wav(data)


static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


static func play(kind: String, at: Vector3, volume_db := -6.0, pitch := 1.0) -> void:
	var s := stream(kind)
	if s:
		Sfx.play_stream(s, at, volume_db, pitch, 0.06)
