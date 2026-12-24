extends RefCounted
## The sound rework's instrument shelf: small, deterministic, thread-safe synthesis helpers over a mono float buffer (22.05 kHz).
## Everything renders into a PackedFloat32Array on a worker thread (cue_bank.gd, score_stems.gd), is encoded to 16-bit and cached
## through GenCache, and only wrapped in an AudioStreamWAV on the main thread. Nothing here touches the scene tree or a global RNG.
##   buf(sec)                                       a silent buffer
##   partial(out, t, dur, f, a, atk, dec, f_end)    one sine from t, a glide to f_end, linear attack, exponential decay (s)
##   stack(out, t, dur, f, ratios, amps, a, atk, dec, decays)  a chord of partials over one root (bells, organs, choirs)
##   noise(out, t, dur, a, lo, hi, atk, dec, seed, trem)       band-passed noise with a decay and an optional tremolo (Hz)
##   thud(out, t, f, f_end, dur, a, seed)           a pitch-dropping body with a noise knock: a footfall, a blow, a door
##   bell(out, t, f, a, dec)                        a struck bell (hum, prime, tierce, quint, nominal; detuned pairs beat)
##   pluck(out, t, f, a, dec)                       a plucked string (Karplus-Strong-ish: harmonics falling at their own rates)
##   choir(out, t, dur, f, a, atk)                  a vowel pad: partials weighted by two formants, a slow vibrato
##   horn(out, t, dur, f, a, atk)                   a brass-like swell
##   mix(out, other, t, g)                          add one buffer into another
##   finish(out, peak, fade_out, loop)              fade the edges (a loop keeps its head), normalise to `peak`
##   encode(out, loop) -> PackedByteArray / wav(bytes, loop) -> AudioStreamWAV
## Foley instruments (30 Nov, WX-10: a door was a sine glide and tremolo noise; these give the world's one-shots grain and friction):
##   crackle(out, t, dur, a, rate, lo, hi, seed)    sparse pops, mostly small and a few loud (a fire, an ember, static in the air)
##   creak(out, t, dur, r0, r1, a, res, seed)       stick-slip friction: pulses at a rate gliding r0 -> r1 ringing a resonance (a hinge, a lid)
##   grains(out, t, dur, a, n, lo, hi, seed)        n small impacts thinning out over dur (gravel, a rock's crumble, hail on stone)
##   ring(out, t, f, a, dec)                        a struck bar or plate: inharmonic partials (a latch, an iron tick, a hailstone on metal)
##   sweep(out, t, dur, a, f0, f1, atk, dec, seed)  noise whose band glides f0 -> f1 (a rush, a whistle coming down)
## Loops (30 Nov, WX-7: the interior and landmark beds' air stopped dead every 12 s): render LEN + SEAM, lay the air over all of it, then
##   loop_seam(out, seam) -> PackedFloat32Array     the last `seam` seconds crossfaded (equal power) into the head: a LEN loop with no step
## No class_name. Load by path: const Kit := preload("res://core/audio/synth_kit.gd")

const RATE := 22050


static func buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(1, int(sec * float(RATE))))
	return b


## Samples a note takes to let go: a tone or a breath of noise that is still sounding when its length is up fades over its last 120 ms
## (a fifth of a short one) instead of stopping in one sample (the beacon's horn, the eclipse's choir ended like a cut tape). Held
## material (a loop's hum and its air: a decay of 1e6) has no end to fade: its last sample runs on into its first.
static func _let_go(cnt: int, dec: float) -> int:
	return 0 if dec > 1000.0 else mini(int(0.12 * float(RATE)), cnt / 5)


static func partial(out: PackedFloat32Array, t: float, dur: float, f: float, a: float, atk := 0.005, dec := 0.3, f_end := -1.0) -> void:
	var n := out.size()
	var s0 := int(t * float(RATE))
	var cnt := mini(int(dur * float(RATE)), n - s0)
	if cnt <= 0 or s0 < 0:
		return
	var an := maxf(1.0, atk * float(RATE))
	var k := exp(-1.0 / maxf(dec * float(RATE), 1.0))
	var env := 1.0
	var rel := _let_go(cnt, dec)
	var ph := 0.0
	var f1 := f if f_end <= 0.0 else f_end
	for i in cnt:
		if cnt - i < rel:
			env *= float(cnt - i) / float(cnt - i + 1)
		var fi := lerpf(f, f1, float(i) / float(cnt))
		ph += TAU * fi / float(RATE)
		out[s0 + i] += sin(ph) * a * minf(1.0, float(i) / an) * env
		env *= k


static func stack(out: PackedFloat32Array, t: float, dur: float, f: float, ratios: Array, amps: Array, a: float, atk := 0.01, dec := 1.0, decays: Array = []) -> void:
	for i in ratios.size():
		var d := dec * (float(decays[i]) if i < decays.size() else 1.0)
		var fr := f * float(ratios[i])
		if fr > 9000.0:
			continue
		partial(out, t, dur, fr, a * float(amps[i]), atk, d)


static func noise(out: PackedFloat32Array, t: float, dur: float, a: float, lo := 200.0, hi := 4000.0, atk := 0.005, dec := 0.2, seed_v := 1, trem := 0.0) -> void:
	var n := out.size()
	var s0 := int(t * float(RATE))
	var cnt := mini(int(dur * float(RATE)), n - s0)
	if cnt <= 0 or s0 < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 13
	var ah := clampf(TAU * hi / float(RATE), 0.0, 0.95)
	var al := clampf(TAU * lo / float(RATE), 0.0, 0.95)
	var h1 := 0.0
	var h2 := 0.0
	var l1 := 0.0
	var an := maxf(1.0, atk * float(RATE))
	var k := exp(-1.0 / maxf(dec * float(RATE), 1.0))
	var env := 1.0
	var rel := _let_go(cnt, dec)
	for i in cnt:
		if cnt - i < rel:
			env *= float(cnt - i) / float(cnt - i + 1)
		var x := rng.randf() * 2.0 - 1.0
		h1 += ah * (x - h1)
		h2 += ah * (h1 - h2)
		l1 += al * (h2 - l1)
		var v := h2 - l1
		var m := 1.0
		if trem > 0.0:
			m = 0.6 + 0.4 * sin(TAU * trem * float(i) / float(RATE))
		out[s0 + i] += v * a * 2.4 * minf(1.0, float(i) / an) * env * m
		env *= k


static func thud(out: PackedFloat32Array, t: float, f: float, f_end: float, dur: float, a: float, seed_v := 1) -> void:
	partial(out, t, dur, f, a, 0.002, dur * 0.35, f_end)
	noise(out, t, dur * 0.5, a * 0.5, 80.0, 1800.0, 0.001, dur * 0.12, seed_v)


static func bell(out: PackedFloat32Array, t: float, f: float, a: float, dec := 2.0) -> void:
	var parts := [[0.5, 0.5, 1.3], [1.0, 1.0, 1.0], [1.19, 0.45, 0.7], [1.5, 0.35, 0.55], [2.0, 0.4, 0.45], [2.01, 0.22, 0.4], [2.76, 0.12, 0.25], [4.07, 0.07, 0.15]]
	for p: Array in parts:
		var fr := f * float(p[0])
		if fr < 9000.0:
			partial(out, t, dec * float(p[2]) * 2.4, fr, a * float(p[1]), 0.003, dec * float(p[2]) * 0.5)


static func pluck(out: PackedFloat32Array, t: float, f: float, a: float, dec := 0.8) -> void:
	for h in 6:
		var fr := f * float(h + 1)
		if fr > 8000.0:
			break
		partial(out, t, dec * 2.0, fr, a / float(h + 1) * (1.0 if h % 2 == 0 else 0.7), 0.002, dec / float(h + 1.4))


static func choir(out: PackedFloat32Array, t: float, dur: float, f: float, a: float, atk := 0.4) -> void:
	for h in 12:
		var hf := f * float(h + 1)
		if hf > 3400.0:
			break
		var form := exp(-pow((hf - 700.0) / 260.0, 2.0)) + 0.7 * exp(-pow((hf - 1150.0) / 320.0, 2.0)) + 0.2 / float(h + 1)
		partial(out, t, dur, hf * (1.0 + 0.003 * sin(float(h))), a * form * 0.5, atk, dur * 0.8)


static func horn(out: PackedFloat32Array, t: float, dur: float, f: float, a: float, atk := 0.25) -> void:
	for h in 8:
		var hf := f * float(h + 1)
		if hf > 4200.0:
			break
		partial(out, t, dur, hf, a / float(h + 1) * (1.5 if h < 3 else 1.0), atk, dur * 0.9)


static func mix(out: PackedFloat32Array, other: PackedFloat32Array, t: float, g := 1.0) -> void:
	var s0 := int(t * float(RATE))
	for i in other.size():
		var j := s0 + i
		if j >= out.size():
			break
		out[j] += other[i] * g


## Fade the first 2 ms and the last 8 ms (no click at either end), then scale so the loudest sample is `peak`. A loop (`loop`) keeps
## its head and tail as they are: its seam is made by loop_seam, and a fade there would put a 2 ms dip in every turn (WX-7).
static func finish(out: PackedFloat32Array, peak := 0.85, fade_out := 0.008, loop := false) -> void:
	var n := out.size()
	if loop:
		fade_out = 0.0
	var fi := 0 if loop else mini(n, int(0.002 * float(RATE)))
	var fo := mini(n, int(fade_out * float(RATE)))
	for i in fi:
		out[i] *= float(i) / float(maxi(fi, 1))
	for i in fo:
		out[n - 1 - i] *= float(i) / float(maxi(fo, 1))
	var m := 0.0001
	for v in out:
		m = maxf(m, absf(v))
	var g := peak / m
	for i in n:
		out[i] *= g


## A loop's seam: `out` holds the loop and `seam` seconds more of the same material; that tail is crossfaded (equal power) into the head
## and dropped, so the last sample runs on into the first as the material itself does. Sustained partials fitted to the loop are best
## added after this (they already meet).
static func loop_seam(out: PackedFloat32Array, seam: float) -> PackedFloat32Array:
	var f := int(seam * float(RATE))
	var n := out.size() - f
	if f <= 0 or n <= f:
		return out
	var o := out.slice(0, n)
	for i in f:
		var k := (float(i) + 0.5) / float(f)
		o[i] = out[i] * sin(k * PI * 0.5) + out[n + i] * cos(k * PI * 0.5)
	return o


# --- foley instruments (30 Nov) ------------------------------------------------------------------------------------------------------

static func crackle(out: PackedFloat32Array, t: float, dur: float, a: float, rate: float, lo := 1500.0, hi := 7000.0, seed_v := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 104729 + 7
	var n := int(rate * dur)
	for i in n:
		var tt := t + rng.randf() * dur
		var amp := a * (0.15 + 0.85 * pow(rng.randf(), 2.5))        # mostly small pops, a few loud ones
		var cd := rng.randf_range(0.0015, 0.009)
		noise(out, tt, cd * 5.0, amp, lo * rng.randf_range(0.8, 1.2), hi, 0.0003, cd, seed_v * 31 + i)


static func creak(out: PackedFloat32Array, t: float, dur: float, r0: float, r1: float, a: float, res := 700.0, seed_v := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7727 + 3
	var tt := 0.0
	var i := 0
	while tt < dur and i < 4000:
		var k := tt / maxf(dur, 0.001)
		var env := pow(sin(PI * clampf(k * 0.92 + 0.04, 0.0, 1.0)), 0.6)       # the grind swells in and dies away
		var amp := a * env * rng.randf_range(0.55, 1.0)
		var rf := res * rng.randf_range(0.94, 1.06) * lerpf(1.0, 1.12, k)
		partial(out, t + tt, 0.035, rf, amp, 0.0003, 0.007)
		partial(out, t + tt, 0.025, rf * 2.31, amp * 0.45, 0.0003, 0.004)
		partial(out, t + tt, 0.02, rf * 3.9, amp * 0.2, 0.0003, 0.003)
		noise(out, t + tt, 0.008, amp * 0.35, rf * 0.7, rf * 5.0, 0.0002, 0.002, seed_v + i)
		tt += 1.0 / maxf(lerpf(r0, r1, k) * rng.randf_range(0.75, 1.25), 4.0)
		i += 1


static func grains(out: PackedFloat32Array, t: float, dur: float, a: float, n: int, lo := 400.0, hi := 5000.0, seed_v := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 6151 + 11
	for i in n:
		var tt := t + dur * pow(rng.randf(), 1.8)                    # most early, thinning out (a crumble settling)
		var amp := a * rng.randf_range(0.25, 1.0) * (1.0 - 0.6 * (tt - t) / maxf(dur, 0.001))
		var f := exp(lerpf(log(lo), log(hi), rng.randf()))
		noise(out, tt, 0.03, amp, f * 0.6, f * 1.6, 0.0004, rng.randf_range(0.004, 0.014), seed_v * 17 + i)
		if f < 1800.0 and rng.randf() < 0.4:
			partial(out, tt, 0.05, f * 0.5, amp * 0.5, 0.0005, 0.012)


static func ring(out: PackedFloat32Array, t: float, f: float, a: float, dec := 0.25) -> void:
	for p: Array in [[1.0, 1.0, 1.0], [2.756, 0.55, 0.55], [5.404, 0.3, 0.35], [8.933, 0.16, 0.22]]:
		var fr := f * float(p[0])
		if fr < 10000.0:
			partial(out, t, dec * float(p[2]) * 5.0, fr, a * float(p[1]), 0.0004, dec * float(p[2]))
	noise(out, t, 0.01, a * 0.5, f * 0.8, minf(f * 4.0, 10000.0), 0.0002, 0.003, int(f))


static func sweep(out: PackedFloat32Array, t: float, dur: float, a: float, f0: float, f1: float, atk := 0.05, dec := 0.5, seed_v := 1) -> void:
	var n := out.size()
	var s0 := int(t * float(RATE))
	var cnt := mini(int(dur * float(RATE)), n - s0)
	if cnt <= 0 or s0 < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 3571 + 5
	var h1 := 0.0
	var h2 := 0.0
	var l1 := 0.0
	var an := maxf(1.0, atk * float(RATE))
	var k := exp(-1.0 / maxf(dec * float(RATE), 1.0))
	var env := 1.0
	var rel := _let_go(cnt, dec)
	for i in cnt:
		if cnt - i < rel:
			env *= float(cnt - i) / float(cnt - i + 1)
		var fc := exp(lerpf(log(f0), log(f1), float(i) / float(cnt)))
		var ah := clampf(TAU * fc * 1.5 / float(RATE), 0.0, 0.95)
		var al := clampf(TAU * fc * 0.6 / float(RATE), 0.0, 0.95)
		var x := rng.randf() * 2.0 - 1.0
		h1 += ah * (x - h1)
		h2 += ah * (h1 - h2)
		l1 += al * (h2 - l1)
		out[s0 + i] += (h2 - l1) * a * 3.0 * minf(1.0, float(i) / an) * env
		if float(i) > an:
			env *= k


static func encode(out: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(out.size() * 2)
	for i in out.size():
		bytes.encode_s16(i * 2, int(clampf(out[i], -1.0, 1.0) * 32767.0))
	return bytes


static func wav(bytes: PackedByteArray, loop := false) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = bytes.size() / 2
	return s
