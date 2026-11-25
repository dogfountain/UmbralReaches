"""Synthesised voices for what the sample libraries do not have: a choir, a sub-bass and a pitched breath.  Pure numpy.

  choir   sustained sung vowels. A band-limited wavetable (the harmonics of the note shaped by the formants of a real vowel for a bass,
          tenor, alto or soprano voice) read by several voices at once, each with its own detune, vibrato (which grows in after the
          note has begun, as a singer's does) and slow pitch drift, the vowel easing from one to the next over the note, and a little
          formant-shaped breath. It is an ensemble of sung 'ah/oh/oo', not a synth pad: no saw stack, no filter sweep.
  sub     a sine with a faint second and third harmonic (so a laptop speaker hears it), breathing slowly: the floor under the cellos.
  air     noise filtered to a narrow band round the note and its octave: a hollow pitched wind, a ghost's breath.

Each `*_note(...)` returns float32 (n, 2): n = (dur + release) seconds at SR, the note's own attack and release already in it."""
import numpy as np

from dsp import SR

# (centre Hz, level dB, bandwidth Hz) of the first five formants: the Csound formant table (after Dodge / Bell Labs)
FORMANTS = {
    "bass": {
        "a": [(600, 0, 60), (1040, -7, 70), (2250, -9, 110), (2450, -9, 120), (2750, -20, 130)],
        "e": [(400, 0, 40), (1620, -12, 80), (2400, -9, 100), (2800, -12, 120), (3100, -18, 120)],
        "i": [(250, 0, 60), (1750, -30, 90), (2600, -16, 100), (3050, -22, 120), (3340, -28, 120)],
        "o": [(400, 0, 40), (750, -11, 80), (2400, -21, 100), (2600, -20, 120), (2900, -40, 120)],
        "u": [(350, 0, 40), (600, -20, 80), (2400, -32, 100), (2675, -28, 120), (2950, -36, 120)]},
    "tenor": {
        "a": [(650, 0, 80), (1080, -6, 90), (2650, -7, 120), (2900, -8, 130), (3250, -22, 140)],
        "e": [(400, 0, 70), (1700, -14, 80), (2600, -12, 100), (3200, -14, 120), (3580, -20, 120)],
        "i": [(290, 0, 40), (1870, -15, 90), (2800, -18, 100), (3250, -20, 120), (3540, -30, 120)],
        "o": [(400, 0, 40), (800, -10, 80), (2600, -12, 100), (2800, -12, 120), (3000, -26, 120)],
        "u": [(350, 0, 40), (600, -20, 60), (2700, -17, 100), (2900, -14, 120), (3300, -26, 120)]},
    "alto": {
        "a": [(800, 0, 80), (1150, -4, 90), (2800, -20, 120), (3500, -36, 130), (4950, -60, 140)],
        "e": [(400, 0, 60), (1600, -24, 80), (2700, -30, 120), (3300, -35, 150), (4950, -60, 200)],
        "i": [(350, 0, 50), (1700, -20, 100), (2700, -30, 120), (3700, -36, 150), (4950, -60, 200)],
        "o": [(450, 0, 70), (800, -9, 80), (2830, -16, 100), (3500, -28, 130), (4950, -55, 135)],
        "u": [(325, 0, 50), (700, -12, 60), (2530, -30, 170), (3500, -40, 180), (4950, -64, 200)]},
    "soprano": {
        "a": [(800, 0, 80), (1150, -6, 90), (2900, -32, 120), (3900, -20, 130), (4950, -50, 140)],
        "e": [(350, 0, 60), (2000, -20, 100), (2800, -15, 120), (3600, -40, 150), (4950, -56, 200)],
        "i": [(270, 0, 60), (2140, -12, 90), (2950, -26, 100), (3900, -26, 120), (4950, -44, 120)],
        "o": [(450, 0, 70), (800, -11, 80), (2830, -22, 100), (3800, -22, 130), (4950, -50, 135)],
        "u": [(325, 0, 50), (700, -16, 60), (2700, -35, 170), (3800, -40, 180), (4950, -60, 200)]},
}
TABLE_N = 4096


def voice_of(midi):
    return "bass" if midi < 50 else "tenor" if midi < 62 else "alto" if midi < 74 else "soprano"


def _formant_curve(freqs, voice, vowel, widen=1.5, fs=1.0):
    resp = np.zeros_like(freqs, dtype=np.float64)
    for fc, db, bw in FORMANTS[voice][vowel]:
        fc = fc * fs
        resp += 10.0 ** (db / 20.0) / np.sqrt(1.0 + ((freqs - fc) / (0.5 * bw * widen)) ** 2)
    return resp


_tables = {}


def _table(voice, vowel, f0, tilt, seed=3, fs=1.0):
    """One cycle (TABLE_N + 1 samples) of the voice singing `vowel` at f0 Hz."""
    key = (voice, vowel, round(f0, 2), round(tilt, 2), round(fs, 2))
    t = _tables.get(key)
    if t is not None:
        return t
    nh = int(min(TABLE_N // 2 - 1, 9500.0 / f0))
    k = np.arange(1, nh + 1)
    amp = _formant_curve(k * f0, voice, vowel, fs=fs) * k ** (-tilt)
    rng = np.random.default_rng(seed + int(f0 * 10))
    ph = rng.uniform(0, 2 * np.pi, nh)
    spec = np.zeros(TABLE_N // 2 + 1, dtype=np.complex128)
    spec[1:nh + 1] = amp * np.exp(1j * ph)
    w = np.fft.irfft(spec, TABLE_N)
    w /= max(np.sqrt(np.mean(w ** 2)), 1e-9)
    t = np.append(w, w[0]).astype(np.float32)
    _tables[key] = t
    return t


def _lookup(table, phase):
    x = (phase % 1.0) * TABLE_N
    i = x.astype(np.int64)
    fr = (x - i).astype(np.float32)
    return table[i] * (1.0 - fr) + table[i + 1] * fr


def _smooth_noise(n, rate_hz, rng):
    """Slow random wander in -1..1, one new target every 1/rate_hz seconds."""
    k = max(2, int(n / SR * rate_hz) + 2)
    pts = rng.uniform(-1, 1, k)
    return np.interp(np.arange(n), np.linspace(0, n - 1, k), pts).astype(np.float32)


def _env(n, atk, rel_n, gate_n):
    env = np.ones(n, dtype=np.float32)
    a = max(8, min(n, int(atk * SR)))
    env[:a] = np.sin(np.linspace(0, np.pi / 2, a, dtype=np.float32)) ** 2
    r = max(8, min(n - gate_n, rel_n)) if gate_n < n else 0
    if r > 0:
        env[gate_n:gate_n + r] *= np.cos(np.linspace(0, np.pi / 2, r, dtype=np.float32)) ** 2
        env[gate_n + r:] = 0.0
    env[-1] = 0.0
    return env


def choir_note(midi, dur, vel, atk=-1.0, rel=-1.0, vowels=("a",), voices=6, tilt=1.25, seed=1, voice=None, vib=0.22, breath_lvl=0.09, cons=""):
    """A choir chord tone. dur, atk, rel in seconds."""
    atk = 0.55 if atk < 0 else atk
    rel = 0.9 if rel < 0 else rel
    n = int((dur + rel) * SR)
    if n < 64:
        return None
    rng = np.random.default_rng(seed * 7919 + int(midi) * 31 + int(dur * 100))
    f0 = 440.0 * 2.0 ** ((midi - 69) / 12.0)
    vt = voice or voice_of(midi)
    tabs = [_table(vt, v, f0, tilt) for v in vowels]
    t = np.arange(n, dtype=np.float32) / SR
    morph = np.clip(t / max(dur + rel, 0.1), 0.0, 1.0)
    morph = (morph * morph * (3.0 - 2.0 * morph)) * (len(tabs) - 1)         # 0..len-1, eased
    vib_in = np.clip((t - 0.35) / 1.0, 0.0, 1.0)                              # vibrato grows in
    out = np.zeros((n, 2), dtype=np.float32)
    for v in range(voices):
        det = rng.normal(0.0, 13.0) / 1200.0
        vr = rng.uniform(4.7, 5.9)
        vd = vib * rng.uniform(0.6, 1.1) / 12.0
        drift = _smooth_noise(n, 0.5, rng) * (10.0 / 1200.0)
        lfo = np.sin(2 * np.pi * vr * t + rng.uniform(0, 2 * np.pi))
        f = f0 * 2.0 ** (det + drift + lfo * vd * vib_in)
        phase = np.cumsum(f.astype(np.float64)) / SR
        fs_v = round(float(rng.uniform(0.93, 1.07)), 2)                              # each singer has their own vocal tract
        tabs = [_table(vt, vw, f0, tilt, fs=fs_v) for vw in vowels]
        if len(tabs) == 1:
            w = _lookup(tabs[0], phase)
        else:
            seg = np.minimum(morph.astype(np.int32), len(tabs) - 2)
            fr = (morph - seg).astype(np.float32)
            w = np.zeros(n, dtype=np.float32)
            for s in range(len(tabs) - 1):
                m = seg == s
                if m.any():
                    ph = phase[m]
                    w[m] = _lookup(tabs[s], ph) * (1 - fr[m]) + _lookup(tabs[s + 1], ph) * fr[m]
        # singers do not enter together: each starts a few tens of ms late, and swells in at its own rate
        d = int(rng.uniform(0.0, 0.07 if atk < 0.3 else 0.16) * SR)
        if d:
            w = np.concatenate([np.zeros(d, dtype=np.float32), w[:-d]])
        # per-singer breath, shaped by the vowel, riding the loudness (more air on the attack and release)
        nz = rng.normal(0, 1, n).astype(np.float32)
        sp = np.fft.rfft(nz)
        fr_hz = np.fft.rfftfreq(n, 1.0 / SR)
        sp *= _formant_curve(fr_hz, vt, vowels[0], widen=2.5, fs=fs_v) / (1.0 + fr_hz / 2500.0) * (fr_hz / (fr_hz + 200.0)) ** 3
        br = np.fft.irfft(sp, n).astype(np.float32)
        br *= breath_lvl / max(float(np.sqrt(np.mean(br ** 2))), 1e-9) * (0.7 + 0.3 * _smooth_noise(n, 1.3, rng))
        w = w + br
        if cons:
            w = w + _consonant(cons, n, d, rng)
        pan = (v / max(voices - 1, 1) - 0.5) * 1.5 + rng.uniform(-0.1, 0.1)
        out[:, 0] += w * np.sqrt(0.5 * (1.0 - np.clip(pan, -1, 1)))
        out[:, 1] += w * np.sqrt(0.5 * (1.0 + np.clip(pan, -1, 1)))
    out /= np.sqrt(voices)
    env = _env(n, atk, int(rel * SR), int(dur * SR))
    return (out * env[:, None] * (vel / 127.0) ** 1.5 * 0.55).astype(np.float32)


def _consonant(kind, n, start, rng):
    """A syllable-onset noise burst at sample `start`: t/k a click, s a hiss, h an exhaled breath, m/n a murmur ('mmah'). Level is relative to the voice."""
    m = int({"t": 0.035, "k": 0.05, "s": 0.12, "h": 0.14, "m": 0.10, "n": 0.09}.get(kind, 0.05) * SR)
    m = min(m, n - start - 1)
    if m < 32:
        return np.zeros(n, dtype=np.float32)
    nz = rng.normal(0, 1, m)
    sp = np.fft.rfft(nz)
    fr = np.fft.rfftfreq(m, 1.0 / SR)
    lo, hi, lv = {"t": (2500, 9000, 0.9), "k": (1200, 4500, 0.9), "s": (4500, 11000, 0.55), "h": (400, 5000, 0.35), "m": (100, 700, 0.7), "n": (150, 1200, 0.6)}.get(kind, (1000, 5000, 0.5))
    sp *= 1.0 / (1.0 + ((np.maximum(fr, 1.0) / hi) ** 4)) * (1.0 - 1.0 / (1.0 + (fr / lo) ** 4))
    b = np.fft.irfft(sp, m)
    b *= lv * 0.25 / max(float(np.sqrt(np.mean(b ** 2))), 1e-9)
    ramp = np.concatenate([np.linspace(0, 1, max(2, m // 6)), np.ones(m)])[:m] * np.linspace(1, 0.0, m) ** (0.5 if kind in ("s", "h", "m", "n") else 2.0)
    out = np.zeros(n, dtype=np.float32)
    out[start:start + m] = (b * ramp).astype(np.float32)
    return out


def sub_note(midi, dur, vel, atk=-1.0, rel=-1.0, seed=1, **_):
    atk = 0.5 if atk < 0 else atk
    rel = 1.2 if rel < 0 else rel
    n = int((dur + rel) * SR)
    if n < 64:
        return None
    f0 = 440.0 * 2.0 ** ((midi - 69) / 12.0)
    t = np.arange(n, dtype=np.float64) / SR
    rng = np.random.default_rng(seed * 101 + int(midi))
    slow = 1.0 + 0.012 * np.sin(2 * np.pi * 0.11 * t + rng.uniform(0, 6.28))
    ph = 2 * np.pi * np.cumsum(f0 * slow) / SR
    y = np.sin(ph) + 0.30 * np.sin(2 * ph + 0.4) + 0.12 * np.sin(3 * ph + 1.1)
    y = np.tanh(y * 0.9) * (0.9 + 0.1 * np.sin(2 * np.pi * 0.13 * t))
    env = _env(n, atk, int(rel * SR), int(dur * SR))
    y = (y * env * (vel / 127.0) ** 1.4 * 0.5).astype(np.float32)
    return np.stack([y, y], axis=1)


def air_note(midi, dur, vel, atk=-1.0, rel=-1.0, seed=1, width=0.012, **_):
    atk = 1.2 if atk < 0 else atk
    rel = 2.0 if rel < 0 else rel
    n = int((dur + rel) * SR)
    if n < 2048:
        return None
    rng = np.random.default_rng(seed * 313 + int(midi) * 7 + int(dur * 50))
    f0 = 440.0 * 2.0 ** ((midi - 69) / 12.0)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    h = np.zeros_like(fr)
    for k, lvl in ((1, 1.0), (2, 0.5), (3, 0.28), (5, 0.12)):
        h += lvl / (1.0 + ((fr - k * f0) / (k * f0 * width)) ** 2)
    outs = []
    for _ in range(2):
        nz = rng.normal(0, 1, n)
        y = np.fft.irfft(np.fft.rfft(nz) * h, n)
        y /= max(float(np.sqrt(np.mean(y ** 2))), 1e-9)
        t = np.arange(n) / SR
        y *= 0.75 + 0.25 * _smooth_noise(n, 0.7, rng)
        outs.append(y.astype(np.float32))
    out = np.stack(outs, axis=1)
    env = _env(n, atk, int(rel * SR), int(dur * SR))
    return (out * env[:, None] * (vel / 127.0) ** 1.4 * 0.22).astype(np.float32)


KINDS = {"choir": choir_note, "sub": sub_note, "air": air_note}
