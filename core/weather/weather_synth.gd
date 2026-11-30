extends RefCounted
## THE WEATHER'S SOUND BEDS (Luke, 24 Nov: each intense kind "its own sound"). Procedural loops built once, behind the loading cover
## (weather_audio.gd builds them all in its setup; nothing is synthesised during play): gale, hail, blizzard, ash, fire, rumble, aurora, void,
## ghost, wisps, locust, blood, blood_beat, dust, quake, tornado. Rain, thunder and the wind bed are the Weather node's recorded beds.
## 16 kHz mono, a 6.0 s loop (6.5 s rendered, the last half second crossfaded into the head), high-passed at 35 Hz (the sub-bass under
## it set the peak and nothing else). 30 Nov (WX-3): these are now the FALLBACK: weather_audio.gd plays each kind's 40 s recorded bed
## (weather_sounds.gd bed) once it is imported, and this only until then. The blood moon's heartbeat is its own bed, `blood_beat`, at
## 1.2 s a beat (five to the loop: it stumbled at every turn of the old 5.5 s loop with a 0.9 s beat). Static; load by path.

const RATE := 16000
const SECS := 6.5
const IDS := ["gale", "hail", "blizzard", "ash", "fire", "rumble", "aurora", "void", "ghost", "wisps", "locust", "blood", "blood_beat", "dust", "quake", "tornado"]
static var _cache := {}


static func stream(id: String) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var pcm := _build(id)
	if pcm.is_empty():
		return null
	var s := _wav(pcm)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = s.data.size() / 2
	_cache[id] = s
	return s


static func _noise(n: int, seed_v: int) -> PackedFloat32Array:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = r.randf_range(-1.0, 1.0)
	return out


## One-pole low-pass (k 0..1: larger is brighter).
static func _lp(x: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(x.size())
	var y := 0.0
	for i in x.size():
		y += (x[i] - y) * k
		out[i] = y
	return out


## A band between two low-pass corners (a rough band-pass: lp(k_hi) - lp(k_lo)).
static func _band(x: PackedFloat32Array, k_hi: float, k_lo: float) -> PackedFloat32Array:
	var a := _lp(x, k_hi)
	var b := _lp(x, k_lo)
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		out[i] = a[i] - b[i]
	return out


static func _build(id: String) -> PackedFloat32Array:
	var n := int(RATE * SECS)
	var out := PackedFloat32Array()
	out.resize(n)
	var nz := _noise(n, 700 + IDS.find(id) * 13)
	match id:
		"gale":
			var lo := _lp(nz, 0.05)
			var wh := _band(_noise(n, 31), 0.09, 0.05)
			for i in n:
				var t := float(i) / RATE
				var sw := 0.5 + 0.3 * sin(TAU * t / 3.0) + 0.2 * sin(TAU * t / 1.5 + 1.0)
				out[i] = lo[i] * sw * 7.0 + wh[i] * (0.4 + 0.6 * sw * sw) * 5.0 * (0.6 + 0.4 * sin(TAU * t * (0.5 + 0.25 * sin(t))))
		"hail":
			var hiss := _band(nz, 0.5, 0.1)
			var r := RandomNumberGenerator.new()
			r.seed = 5
			var ping := 0.0
			for i in n:
				if r.randf() < 0.0035:
					ping = r.randf_range(0.5, 1.0)
				ping *= 0.985
				out[i] = hiss[i] * 0.25 + (nz[(i * 7) % n] * ping) * 0.9
		"blizzard":
			var hi := _band(nz, 0.3, 0.05)
			var lo2 := _lp(_noise(n, 77), 0.02)
			for i in n:
				var t := float(i) / RATE
				out[i] = hi[i] * (0.6 + 0.4 * sin(TAU * t / 2.0)) * 3.0 + lo2[i] * (0.5 + 0.5 * sin(TAU * t / 3.0 + 1.0)) * 6.0
		"ash":
			var soft := _lp(nz, 0.2)
			var roar := _lp(_noise(n, 9), 0.008)
			for i in n:
				var t := float(i) / RATE
				out[i] = soft[i] * (0.4 + 0.3 * sin(TAU * t / 4.0)) * 1.2 + roar[i] * 14.0
		"fire":
			var roar2 := _lp(nz, 0.015)
			var r2 := RandomNumberGenerator.new()
			r2.seed = 8
			var crack := 0.0
			var cr := _lp(_noise(n, 12), 0.35)
			for i in n:
				if r2.randf() < 0.0012:
					crack = r2.randf_range(0.4, 1.0)
				crack *= 0.992
				out[i] = roar2[i] * 12.0 + cr[i] * crack * 2.0
		"rumble":
			var low := _lp(nz, 0.006)
			for i in n:
				var t := float(i) / RATE
				out[i] = low[i] * 30.0 * (0.6 + 0.4 * sin(TAU * t / 3.0)) + sin(TAU * 36.0 * t) * 0.25 * (0.5 + 0.5 * sin(TAU * t / 6.0))
		"aurora":
			for i in n:
				var t := float(i) / RATE
				var v := 0.0
				for h in 4:
					var f: float = 196.0 * float([1.0, 1.5, 2.0, 3.0][h]) * (1.0 + 0.003 * sin(t * (0.3 + float(h) * 0.17)))
					v += sin(TAU * f * t + sin(t * 0.7 + float(h))) * (0.5 / float(h + 1))
				out[i] = v * (0.5 + 0.5 * sin(TAU * t / 6.0 * 2.0)) * 0.5
		"void":
			var lo3 := _lp(nz, 0.01)
			for i in n:
				var t := float(i) / RATE
				out[i] = sin(TAU * 41.0 * t) * 0.5 + sin(TAU * 43.3 * t) * 0.5 + lo3[i] * 10.0 + sin(TAU * 0.5 * t * 2.0) * sin(TAU * 82.0 * t) * 0.25
		"ghost":
			var br := _band(nz, 0.06, 0.02)
			var br2 := _band(_noise(n, 41), 0.12, 0.05)
			for i in n:
				var t := float(i) / RATE
				var sw2 := 0.5 + 0.5 * sin(TAU * t / 3.0)
				out[i] = br[i] * 5.0 * sw2 + br2[i] * 4.0 * (1.0 - sw2) * (0.6 + 0.4 * sin(TAU * t * 0.35))
		"wisps":
			var r3 := RandomNumberGenerator.new()
			r3.seed = 3
			var freqs := [523.0, 587.0, 698.0, 784.0, 880.0, 1046.0]
			var i := 0
			while i < n:
				if r3.randf() < 0.00045:
					var f2: float = freqs[r3.randi() % freqs.size()]
					var ln := int(RATE * 0.9)
					for j in mini(ln, n - i):
						var tt := float(j) / RATE
						out[i + j] += sin(TAU * f2 * tt) * exp(-tt * 4.5) * 0.5
				i += 1
			var air := _lp(nz, 0.03)
			for k in n:
				out[k] += air[k] * 0.6
		"locust":
			var hi2 := _band(nz, 0.55, 0.3)
			for i in n:
				var t := float(i) / RATE
				out[i] = hi2[i] * (0.5 + 0.5 * sin(TAU * 58.0 * t)) * (0.6 + 0.4 * sin(TAU * t * 1.3)) * 3.0
		"blood":
			var lo4 := _lp(nz, 0.01)
			for i in n:
				var t := float(i) / RATE
				out[i] = lo4[i] * 6.0 + sin(TAU * 110.0 * t) * 0.15 * (0.6 + 0.4 * sin(TAU * t / 6.0)) + sin(TAU * 165.0 * t) * 0.08
		"blood_beat":
			for i in n:
				var t := float(i) / RATE
				var ph := fposmod(t, 1.2)
				var beat: float = exp(-ph * 14.0) + 0.7 * exp(-maxf(ph - 0.28, 0.0) * 16.0) * (1.0 if ph >= 0.28 else 0.0)
				out[i] = (sin(TAU * 52.0 * t) + 0.5 * sin(TAU * 104.0 * t) + 0.3 * sin(TAU * 156.0 * t)) * beat * 0.9
		"dust":
			var sand := _band(nz, 0.35, 0.05)
			for i in n:
				var t := float(i) / RATE
				out[i] = sand[i] * (0.5 + 0.5 * sin(TAU * t / 2.5)) * 4.0
		"quake":
			var low2 := _lp(nz, 0.008)
			var r4 := RandomNumberGenerator.new()
			r4.seed = 17
			var crumble := 0.0
			var cr2 := _lp(_noise(n, 18), 0.18)
			for i in n:
				if r4.randf() < 0.0004:
					crumble = r4.randf_range(0.5, 1.0)
				crumble *= 0.9985
				var t := float(i) / RATE
				out[i] = low2[i] * 26.0 * (0.7 + 0.3 * sin(TAU * t * 7.0)) + cr2[i] * crumble * 2.0
		"tornado":
			var low3 := _lp(nz, 0.02)
			var wh2 := _band(_noise(n, 55), 0.08, 0.05)
			for i in n:
				var t := float(i) / RATE
				out[i] = low3[i] * 14.0 + wh2[i] * 4.0 + sin(TAU * (150.0 + 20.0 * sin(t * 0.8)) * t) * 0.12
		_:
			return PackedFloat32Array()
	return _hp(_seam(out), 35.0)


## A one-pole high-pass at `fc` Hz, run twice round the loop so its state at the head is the loop's own tail (no step at the seam).
static func _hp(x: PackedFloat32Array, fc: float) -> PackedFloat32Array:
	var a := clampf(TAU * fc / RATE, 0.0, 0.95)
	var y := 0.0
	for i in x.size():
		y += a * (x[i] - y)
	var out := PackedFloat32Array()
	out.resize(x.size())
	for i in x.size():
		y += a * (x[i] - y)
		out[i] = x[i] - y
	return out


## Make a loop seamless: the last half second crossfades into the first.
static func _seam(x: PackedFloat32Array) -> PackedFloat32Array:
	var fade := int(RATE * 0.5)
	var n := x.size()
	var out := PackedFloat32Array()
	out.resize(n - fade)
	for i in n - fade:
		out[i] = x[i]
	for i in fade:
		var k := float(i) / float(fade)
		out[i] = x[i] * k + x[n - fade + i] * (1.0 - k)
	return out


static func _wav(pcm: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(pcm.size() * 2)
	var peak := 0.0001
	for v in pcm:
		peak = maxf(peak, absf(v))
	var g := 0.85 / peak
	for i in pcm.size():
		bytes.encode_s16(i * 2, int(clampf(pcm[i] * g, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s
