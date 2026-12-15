#!/usr/bin/env python3
"""Fix 09 (30 Nov 2026): the weather's beds and takes rebuilt from the game's own CC0 recordings and in-house synthesis.

WX-3   bed_<id>.ogg for the intense kinds (art/audio/weather/): 40 s loops at 32 kHz mono, an equal-power seam, high-passed at 35 Hz,
       levelled by loudness (ffmpeg ebur128) to TARGET_LUFS, true peak under -1.5 dBFS. Recorded material (the storm rolls, the wind
       bed, the howl, the rain, the brazier's crackle) is cut, pitched and layered with synthesis; nothing is downloaded or generated
       by a model. Beds: hail, blizzard, ash, fire, fire_near, rumble, aurora, void, ghost, wisps, locust, blood, blood_beat, dust,
       quake, tornado.
WX-2   thunder_close_5..11.ogg: new close takes: the crack of one take (or a designed crack) over another take's roll, a new sub sweep.
WX-11  art/audio/life/crickets.wav: 24 s, four crickets whose chirp periods divide 24 s (no stutter at the seam), and
       art/audio/brazier_loop.wav: 24 s of fire granulated from the old 1.02 s loop with designed pops and a roar under it
       (A-FIRE, 14 Dec: remade soft: a low roar, flutter, the old loop low-passed, woody snaps; -24 LUFS, peaks under -6 dBFS).

Run (any python with numpy and scipy, ffmpeg with libvorbis on the PATH):
    python3 tools/audio/weather_beds2.py .           # from the repo root; writes the files in place; then `godot --headless --path . --import --quit`
brazier_loop_orig.wav (the old 1.02 s loop it granulates) lives beside it in tools/audio/ (.gdignore: a source, not a game asset).
Deterministic (fixed seeds). Prints each file's length, loudness and peak.
"""
import os, sys, subprocess, tempfile
import numpy as np
from scipy.signal import butter, sosfilt

ROOT = sys.argv[1] if len(sys.argv) > 1 else '.'
W = os.path.join(ROOT, 'art/audio/weather/')
SR = 32000
LEN = 40.0
SEAM = 2.0
TARGET_LUFS = -20.0
## the brazier's original 1.02 s loop (kept beside this script: the build replaces art/audio/brazier_loop.wav with the 24 s one)
BRAZIER_LUFS = -24.0          # the brazier's loop (A-FIRE): a fire sits under the steps and the score; its players set the rest
BRAZIER_SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'brazier_loop_orig.wav')


def load(path, sr=SR):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', str(sr), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def sos(kind, f, sr=SR, order=2):
    return butter(order, f, btype=kind, fs=sr, output='sos')


def hp(x, f, sr=SR, order=2): return sosfilt(sos('highpass', f, sr, order), x)
def lp(x, f, sr=SR, order=2): return sosfilt(sos('lowpass', f, sr, order), x)
def bp(x, lo, hi, sr=SR, order=2): return sosfilt(sos('bandpass', [lo, hi], sr, order), x)


def smooth_noise(rng, n, rate_hz, sr=SR):
    """A slow random curve (0..1), its changes at about rate_hz: gusts, swells."""
    k = max(2, int(n / sr * rate_hz) + 3)
    pts = rng.random(k)
    xs = np.linspace(0, k - 1, n)
    i = np.floor(xs).astype(int)
    f = xs - i
    f = f * f * (3 - 2 * f)
    return pts[np.minimum(i, k - 1)] * (1 - f) + pts[np.minimum(i + 1, k - 1)] * f


def looped(material, n, rng):
    """`material` laid end to end from a random start, each join crossfaded over 0.5 s, to n samples."""
    out = np.zeros(n)
    pos = 0
    fade = int(0.5 * SR)
    m = material
    while pos < n:
        start = rng.integers(0, max(1, len(m) - fade * 3))
        seg = m[start:]
        ln = min(len(seg), n - pos + fade)
        seg = seg[:ln].copy()
        if pos > 0:
            seg[:fade] *= np.sin(np.linspace(0, np.pi / 2, fade)) if ln > fade else 1
        if ln > fade:
            seg[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade))
        end = min(n, pos + ln)
        out[pos:end] += seg[:end - pos]
        pos += max(1, ln - fade)
    return out


def resample(x, ratio):
    """Pitch/speed by ratio (> 1 higher and shorter), linear interpolation."""
    n = int(len(x) / ratio)
    return np.interp(np.arange(n) * ratio, np.arange(len(x)), x)


def seam(x, s=SEAM):
    """x holds LEN + s seconds: its tail crossfaded (equal power) into its head; returns LEN."""
    f = int(s * SR)
    n = len(x) - f
    o = x[:n].copy()
    k = (np.arange(f) + 0.5) / f
    o[:f] = x[:f] * np.sin(k * np.pi / 2) + x[n:n + f] * np.cos(k * np.pi / 2)
    return o


def tone(n, f, a=1.0, ph=0.0, sr=SR):
    return a * np.sin(2 * np.pi * f * np.arange(n) / sr + ph)


def fit(f, ln=LEN):
    return max(1.0, round(f * ln)) / ln


def ping(rng, f, dec, ln=0.12, sr=SR):
    """A struck small thing: inharmonic partials and a click."""
    n = int(ln * sr)
    t = np.arange(n) / sr
    o = np.zeros(n)
    for r, a, d in [(1.0, 1.0, 1.0), (2.756, 0.5, 0.6), (5.404, 0.25, 0.35)]:
        if f * r < sr * 0.45:
            o += a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / (dec * d))
    o += hp(rng.uniform(-1, 1, n), 2000) * np.exp(-t / 0.002) * 0.6
    return o


def add(out, at, ev, g=1.0, wrap=True):
    i0 = int(at * SR)
    n = len(out)
    for k in range(0, len(ev)):
        j = i0 + k
        if j >= n:
            if not wrap:
                break
            j %= n
        out[j] += ev[k] * g


def add_fast(out, at, ev, g=1.0):
    i0 = int(at * SR) % len(out)
    end = min(len(out), i0 + len(ev))
    out[i0:end] += ev[:end - i0] * g
    rest = len(ev) - (end - i0)
    if rest > 0:
        out[:rest] += ev[end - i0:end - i0 + rest] * g


def pop(rng, size, sr=SR):
    """A fire's pop: a short band of noise, bigger is lower and longer."""
    ln = 0.004 + 0.03 * size
    n = int(ln * sr)
    t = np.arange(n) / sr
    f = 6000 - 4500 * size
    x = bp(rng.uniform(-1, 1, n), max(300, f * 0.4), min(sr * 0.45, f * 1.8))
    return x * np.exp(-t / (0.002 + 0.01 * size))


# --- loudness and writing --------------------------------------------------------------------------------------------

def lufs(x, sr=SR):
    with tempfile.NamedTemporaryFile(suffix='.wav') as f:
        write_wav(f.name, x, sr)
        r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-i', f.name, '-af', 'ebur128=peak=true', '-f', 'null', '-'], capture_output=True, text=True).stderr
    il = [l for l in r.splitlines() if l.strip().startswith('I:')]
    return float(il[-1].split()[1]) if il else -70.0


def write_wav(path, x, sr):
    import wave
    d = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(d)


def level(x, target=TARGET_LUFS, sr=SR, ceiling=0.84):
    pad = int(2.0 * sr)                   # the loop's own tail warms the filter: a causal high-pass started cold clicks at the seam
    x = hp(np.concatenate([x[-pad:], x]), 35.0, sr)[pad:]
    g = 10 ** ((target - lufs(x, sr)) / 20.0)
    x = x * g
    pk = np.max(np.abs(x))
    if pk > ceiling:                      # a soft knee above the ceiling (only the rare loudest grains are touched)
        x = np.where(np.abs(x) > ceiling * 0.8, np.sign(x) * (ceiling * 0.8 + ceiling * 0.2 * np.tanh((np.abs(x) - ceiling * 0.8) / (ceiling * 0.2))), x)
    return x


def write_ogg(path, x, sr=SR, q=3):
    with tempfile.NamedTemporaryFile(suffix='.wav') as f:
        write_wav(f.name, x, sr)
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', f.name, '-c:a', 'libvorbis', '-q:a', str(q), path], check=True)
    print(f"{os.path.basename(path):24s} {len(x) / sr:5.1f} s  {lufs(x, sr):6.1f} LUFS  peak {20 * np.log10(np.max(np.abs(x)) + 1e-9):5.1f} dBFS  {os.path.getsize(path) // 1024} KB")


# --- the source material ----------------------------------------------------------------------------------------------

def sources():
    s = {}
    s['wind'] = load(W + 'wind_bed.ogg')
    s['howl'] = load(W + 'wind_howl.ogg')
    s['rain'] = load(W + 'rain_heavy.ogg')
    s['far'] = [load(W + 'thunder_far_%d.ogg' % i) for i in range(7)]
    s['mid'] = [load(W + 'thunder_mid_%d.ogg' % i) for i in range(6)]
    s['brazier'] = load(BRAZIER_SRC)
    return s


def rolls(rng, src, n, pitch=(0.8, 1.0), every=(2.0, 5.0), lpf=320.0):
    """A continuous rumble: the storm's own far rolls laid over each other, pitched down, low-passed."""
    out = np.zeros(n)
    t = 0.0
    while t < n / SR:
        r = src['far'][rng.integers(0, 7)] if rng.random() < 0.7 else src['mid'][rng.integers(0, 6)]
        r = lp(resample(r, rng.uniform(*pitch)), lpf)
        env = np.ones(len(r))
        f = min(len(r) // 3, int(0.8 * SR))
        env[:f] = np.linspace(0, 1, f)
        add_fast(out, t, r * env, rng.uniform(0.4, 1.0))
        t += rng.uniform(*every)
    return out


def grains_layer(rng, n, rate, lo, hi, dec=(0.003, 0.012), amp=(0.2, 1.0), env=None):
    out = np.zeros(n)
    k = int(rate * n / SR)
    for i in range(k):
        at = rng.random() * n / SR
        g = rng.uniform(*amp) * (env[int(at * SR) % n] if env is not None else 1.0)
        ln = int(0.04 * SR)
        t = np.arange(ln) / SR
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        ev = bp(rng.uniform(-1, 1, ln), f * 0.6, min(SR * 0.45, f * 1.6)) * np.exp(-t / rng.uniform(*dec))
        add_fast(out, at, ev, g)
    return out


# --- the beds -------------------------------------------------------------------------------------------------------

def bed(id, src, rng):
    n = int((LEN + SEAM) * SR)
    if id == 'hail':
        base = hp(looped(src['rain'], n, rng), 500) * 0.35                       # the melt-rain under the stones
        gust = 0.5 + 0.5 * smooth_noise(rng, n, 0.3)
        out = base * gust
        for i in range(int(22 * LEN)):                                         # stones on stone, slate, leaves and ground
            at = rng.random() * (LEN + SEAM)
            hard = rng.random()
            f = rng.uniform(2400, 6500) if hard < 0.6 else rng.uniform(700, 1800)
            add_fast(out, at, ping(rng, f, rng.uniform(0.004, 0.02), 0.08), rng.uniform(0.05, 0.4) * gust[int(at * SR) % n])
        for i in range(int(1.5 * LEN)):                                        # the big ones: a dull knock
            at = rng.random() * (LEN + SEAM)
            ln = int(0.08 * SR)
            t = np.arange(ln) / SR
            add_fast(out, at, np.sin(2 * np.pi * rng.uniform(140, 260) * t) * np.exp(-t / 0.02), rng.uniform(0.2, 0.5))
        return out
    if id == 'blizzard':
        howl = looped(src['howl'], n, rng)
        wind = bp(looped(src['wind'], n, rng), 150, 3000)
        gust = smooth_noise(rng, n, 0.25)
        snow = bp(rng.uniform(-1, 1, n), 3000, 9000) * (0.2 + 0.8 * gust) * 0.12          # driven snow hissing on everything
        return howl * (0.5 + 0.6 * gust) + wind * 0.7 + snow
    if id == 'ash':
        wind = lp(looped(src['wind'], n, rng), 1200) * 0.8
        roar = bp(rng.uniform(-1, 1, n), 70, 300) * (0.5 + 0.5 * smooth_noise(rng, n, 0.15)) * 0.5
        grit = grains_layer(rng, n, 30, 2500, 7000, amp=(0.02, 0.1))                     # ash settling: the finest grit
        return wind + roar + grit
    if id in ('fire', 'fire_near'):
        near = id == 'fire_near'
        # (A-FIRE, 14 Dec: the recording's spit low-passed off, soft snaps, no hiss layer: a burning tree roars, it does not hiss)
        crackle = looped(lp(hp(src['brazier'], 200), 2000, SR, 4), n, rng) * (0.8 if near else 0.45)     # the brazier's own recording, granulated
        roar = bp(rng.uniform(-1, 1, n), 90, 700) * (0.55 + 0.45 * smooth_noise(rng, n, 0.4)) * (0.35 if near else 0.7)
        out = crackle + roar
        for i in range(int((14 if near else 6) * (LEN + SEAM))):
            at = rng.random() * (LEN + SEAM)
            size = rng.random() ** 2.2
            add_fast(out, at, soft_pop(rng, size, SR), rng.uniform(0.3, 1.0) * (0.4 + size))
        return lp(out, 5000, SR, 4)
    if id == 'rumble':
        return rolls(rng, src, n, (0.78, 0.98), (1.8, 4.5), 700.0) + rolls(rng, src, n, (0.6, 0.75), (3.0, 7.0), 220.0) * 0.5
    if id == 'aurora':
        out = np.zeros(n)
        for f, a in [(196.0, 1.0), (293.66, 0.7), (392.0, 0.6), (587.33, 0.35), (783.99, 0.25), (1174.66, 0.12)]:
            for det in (-0.25, 0.3):                                            # a slow beat between two voices of each
                sw = 0.5 + 0.5 * np.sin(2 * np.pi * fit(0.05 + rng.random() * 0.06) * np.arange(n) / SR + rng.random() * 6.28)
                out += tone(n, fit(f + det), a * 0.18) * sw
        air = bp(rng.uniform(-1, 1, n), 4000, 11000) * 0.02 * (0.5 + smooth_noise(rng, n, 0.2))
        return out + air
    if id == 'void':
        out = np.zeros(n)
        for f, a in [(82.4, 0.6), (87.3, 0.45), (164.8, 0.45), (174.6, 0.35), (247.0, 0.35), (329.6, 0.3), (493.9, 0.15), (659.3, 0.08)]:
            out += tone(n, fit(f), a) * (0.6 + 0.4 * np.sin(2 * np.pi * fit(0.11) * np.arange(n) / SR + f))
        out += tone(n, fit(41.2), 0.35)                                         # the old sub, now under the audible drone
        t = 0.0
        while t < LEN + SEAM:                                                   # swells drawn in reverse: the air pulled into it
            ln = int(rng.uniform(3.0, 5.0) * SR)
            sw = bp(rng.uniform(-1, 1, ln), 200, 1800) * np.linspace(0, 1, ln) ** 3
            sw[-int(0.08 * SR):] *= np.linspace(1, 0, int(0.08 * SR))      # (it ends sharp, not with a click)
            add_fast(out, t, sw, 0.6)
            t += rng.uniform(6.0, 10.0)
        return out
    if id == 'ghost':
        wind = lp(looped(src['wind'], n, rng), 900) * 0.6
        out = wind.copy()
        t = 0.0
        while t < LEN + SEAM:                                                   # whispers: breath through a moving vowel
            ln = int(rng.uniform(1.2, 2.6) * SR)
            br = rng.uniform(-1, 1, ln)
            f0, f1 = rng.uniform(500, 900), rng.uniform(900, 2200)
            v = bp(br, f0, f0 * 1.6) * 0.6 + bp(br, f1, f1 * 1.4) * 0.4
            env = np.sin(np.linspace(0, np.pi, ln)) ** 2
            add_fast(out, t, v * env, rng.uniform(0.15, 0.4))
            t += rng.uniform(1.0, 3.5)
        return out
    if id == 'wisps':
        out = bp(rng.uniform(-1, 1, n), 3000, 9000) * 0.015
        scale = [523.25, 587.33, 698.46, 783.99, 880.0, 1046.5, 1174.66, 1396.9]
        t = 0.0
        while t < LEN + SEAM:
            f = scale[rng.integers(0, len(scale))]
            ln = int(2.5 * SR)
            tt = np.arange(ln) / SR
            ev = (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * f * 2.01 * tt) + 0.1 * np.sin(2 * np.pi * f * 3.98 * tt)) * np.exp(-tt / rng.uniform(0.5, 1.1))
            ev *= np.minimum(1, tt / 0.01)
            add_fast(out, t, ev, rng.uniform(0.05, 0.18))
            t += rng.uniform(0.4, 2.8)
        return out
    if id == 'locust':
        out = np.zeros(n)
        tt = np.arange(n) / SR
        for v in range(36):                                                     # a swarm of wings, each its own pitch, beat and drift
            f = rng.uniform(170, 330)
            ph = 2 * np.pi * np.cumsum(f * (1 + 0.04 * (smooth_noise(rng, n, 0.5) - 0.5))) / SR
            saw = 2 * ((ph / (2 * np.pi)) % 1.0) - 1
            am = 0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(18, 40) * tt + rng.random() * 6)
            near = smooth_noise(rng, n, 0.2) ** 2
            out += saw * am * near * 0.06
        return bp(out, 150, 4000) + bp(rng.uniform(-1, 1, n), 3000, 8000) * 0.03
    if id == 'blood':
        out = np.zeros(n)
        for f in (73.42, 110.0, 146.83, 220.0):                                 # a low, dark chord breathing
            for h in range(1, 7):
                hf = f * h
                form = np.exp(-((hf - 500) / 220) ** 2) + 0.6 * np.exp(-((hf - 900) / 300) ** 2) + 0.25 / h
                sw = 0.6 + 0.4 * np.sin(2 * np.pi * fit(0.075) * tt_(n) + f)
                out += tone(n, fit(hf * (1 + 0.002 * h)), 0.12 * form) * sw
        return out + lp(looped(src['wind'], n, rng), 500) * 0.2
    if id == 'blood_beat':
        out = np.zeros(n)
        period = 1.25                                                          # 48 a minute; 32 beats in the 40 s loop
        for k in range(int((LEN + SEAM) / period) + 1):
            at = k * period + rng.uniform(-0.01, 0.01)
            for j, (d, g) in enumerate([(0.0, 1.0), (0.28, 0.65)]):            # lub, dub
                ln = int(0.25 * SR)
                t = np.arange(ln) / SR
                ph = 2 * np.pi * np.cumsum(55 + 25 * np.exp(-t / 0.03)) / SR
                body = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)) * np.exp(-t / 0.07)
                knock = bp(rng.uniform(-1, 1, ln), 250, 1000) * np.exp(-t / 0.012) * 1.6          # heard on a laptop's speaker too
                add_fast(out, at + d, (body + knock) * g, 1.0)
        return out
    if id == 'dust':
        wind = looped(src['wind'], n, rng)
        gust = smooth_noise(rng, n, 0.35)
        sand = bp(rng.uniform(-1, 1, n), 1500, 8000) * (0.15 + 0.85 * gust) * 0.18
        hits = grains_layer(rng, n, 60, 2000, 7000, amp=(0.02, 0.12), env=gust)
        return wind * (0.6 + 0.5 * gust) + sand + hits
    if id == 'quake':
        out = rolls(rng, src, n, (0.5, 0.65), (2.0, 4.0), 220.0) * 1.2
        t = 0.0
        while t < LEN + SEAM:                                                   # a bout of crumbling: stones rattling down a face
            ln = int(rng.uniform(1.0, 2.5) * SR)
            g = grains_layer(rng, ln, rng.uniform(30, 70), 300, 2500, amp=(0.05, 0.3))
            add_fast(out, t, g * np.sin(np.linspace(0, np.pi, ln)), 1.0)
            t += rng.uniform(2.0, 6.0)
        return out
    if id == 'tornado':
        howl = looped(src['howl'], n, rng)
        howl2 = resample(looped(src['howl'], int(n * 0.8) + 10, rng), 0.8)[:n]
        roar = bp(rng.uniform(-1, 1, n), 60, 320) * (0.7 + 0.3 * smooth_noise(rng, n, 0.5)) * 0.8
        debris = grains_layer(rng, n, 25, 300, 4000, amp=(0.05, 0.25))
        return howl * 0.8 + howl2 * 0.6 + roar + debris
    raise ValueError(id)


def tt_(n):
    return np.arange(n) / SR


BEDS = ['hail', 'blizzard', 'ash', 'fire', 'fire_near', 'rumble', 'aurora', 'void', 'ghost', 'wisps', 'locust', 'blood', 'blood_beat', 'dust', 'quake', 'tornado']
LEVEL = {'fire_near': -21.0, 'blood_beat': -20.0, 'aurora': -22.0, 'wisps': -22.0}       # loudness per bed (default TARGET_LUFS)


# --- new close thunder ---------------------------------------------------------------------------------------------

def designed_crack(rng, sr=44100):
    """A 1 ms snap, a one-cycle N-wave and a sizzle of sparse clicks (the recipe of docs/weather_sounds.md)."""
    n = int(0.45 * sr)
    t = np.arange(n) / sr
    o = np.zeros(n)
    o[:int(0.001 * sr)] += np.linspace(1, 0, int(0.001 * sr))
    nw = int(sr / rng.uniform(70, 110))
    o[:nw] += np.linspace(0.9, -0.9, nw)
    for i in range(rng.integers(40, 90)):
        at = int(rng.random() ** 1.6 * 0.35 * sr)
        ln = int(0.003 * sr)
        if at + ln < n:
            o[at:at + ln] += hp(rng.uniform(-1, 1, ln), 2000, sr) * rng.uniform(0.1, 0.6) * np.exp(-at / sr / 0.12)
    return hp(o, 250, sr) * np.exp(-t / 0.15)


def close_takes(rng):
    sr = 44100
    lw = lambda p: load(p, sr)
    close = [lw(W + 'thunder_close_%d.ogg' % i) for i in range(5)]
    mid = [lw(W + 'thunder_mid_%d.ogg' % i) for i in range(6)]
    far = [lw(W + 'thunder_far_%d.ogg' % i) for i in range(7)]
    ref = np.sqrt(np.mean(np.concatenate([c[:sr] for c in close]) ** 2))
    plans = [(0, ('mid', 4)), (1, ('mid', 3)), (2, ('far', 0)), (3, ('mid', 1)), (4, ('far', 5)), (None, ('mid', 0)), (None, ('far', 2))]
    out = []
    for crack_of, (kind, j) in plans:
        body = (mid if kind == 'mid' else far)[j]
        body = lp(resample(body, rng.uniform(0.9, 1.0)), 650, sr) * (1.6 if kind == 'far' else 1.2)
        if crack_of is not None:
            c = hp(close[crack_of][:int(0.4 * sr)], 300, sr) * np.linspace(1, 0, int(0.4 * sr)) ** 0.7
        else:
            c = designed_crack(rng)
        n = min(len(body) + int(0.05 * sr), int(7.5 * sr))
        x = np.zeros(n)
        x[:len(c)] += c
        b = body[:n - int(0.05 * sr)]
        x[int(0.05 * sr):int(0.05 * sr) + len(b)] += b
        t = np.arange(n) / sr
        sub = np.sin(2 * np.pi * np.cumsum(30 + 42 * np.exp(-t / 0.6)) / sr) * np.exp(-t / 1.1) * 0.35
        x += sub
        fo = int(0.4 * sr)
        x[-fo:] *= np.linspace(1, 0, fo)
        x *= ref / np.sqrt(np.mean(x[:sr] ** 2))
        x *= 10 ** ((-20.5 + rng.uniform(-1.0, 1.0) - lufs(x, sr)) / 20.0)     # the old takes' loudness (-21.3 .. -19.9 LUFS)
        pk = np.max(np.abs(x))
        if pk > 0.9:
            x *= 0.9 / pk
        out.append(x)
    return out


# --- crickets and the brazier ----------------------------------------------------------------------------------------

def crickets(rng, sr=22050, ln=24.0):
    n = int(ln * sr)
    out = np.zeros(n)
    for ci in range(4):
        f = rng.uniform(4200, 4900)
        beats = int(round(ln / rng.uniform(0.42, 0.62)))
        period = ln / beats                                                     # divides the loop: no stutter at the seam
        g = rng.uniform(0.3, 1.0)
        t0 = rng.uniform(0, period)
        drift = smooth_noise(rng, beats + 1, 3.0, sr=1)                        # a cricket swells and fades over the loop
        for b in range(beats):
            t = t0 + b * period + rng.uniform(-0.004, 0.004)
            for p in range(3):
                i0 = int((t + p * 0.032) * sr)
                ns = int(0.02 * sr)
                lt = np.arange(ns) / sr
                ev = np.sin(2 * np.pi * f * lt) * np.sin(np.pi * lt / 0.02) * g * (0.5 + 0.5 * drift[b])
                idx = (i0 + np.arange(ns)) % n
                out[idx] += ev
    return out / np.max(np.abs(out)) * 0.85


def soft_pop(rng, size, sr):
    """A fire's snap, soft (PROBLEMS A-FIRE, 14 Dec): a short burst of noise low in the mids (500-2200 Hz, bigger is lower and
    longer), the big ones with a little woody body under them; nothing above ~4 kHz, so it ticks rather than spits."""
    ln = 0.006 + 0.045 * size
    n = max(16, int(ln * sr))
    t = np.arange(n) / sr
    f = 2200.0 - 1600.0 * size
    x = bp(rng.uniform(-1, 1, n), f * 0.5, min(f * 1.6, 3800.0), sr) * np.exp(-t / (0.0025 + 0.012 * size))
    if size > 0.35:                                                             # a log splitting: a dull knock under the snap
        x += np.sin(2 * np.pi * rng.uniform(140, 260) * t) * np.exp(-t / 0.018) * 0.5 * size
    x[:min(n, 12)] *= np.linspace(0.0, 1.0, min(n, 12))                         # no step onset: a click is what reads as harsh
    return x


def brazier(src, rng, sr=22050, ln=24.0):
    """The brazier's loop (A-FIRE, 14 Dec: the 30 Nov loop was the old 1.02 s recording granulated with bright pops, 78 % of
    its energy over 1 kHz and peak-normalised, never levelled: a hiss and a spit, and with the player's default 10 m unit size
    as loud as a bolt's impact). Now a fire heard from a few steps: the low roar of the draught through the coals, the flames'
    soft flutter, the old recording low-passed under them for grain, and sparse woody snaps in little runs; all of it low-passed
    at 4.5 kHz, levelled to -24 LUFS with its peaks under -6 dBFS."""
    n = int((ln + 1.0) * sr)
    out = np.zeros(n)
    breath = smooth_noise(rng, n, 0.35, sr)                                    # the fire draws and settles
    out += lp(bp(rng.uniform(-1, 1, n), 45, 420, sr), 300, sr) * (0.45 + 0.55 * breath) * 1.1     # the roar
    lick = smooth_noise(rng, n, 1.8, sr)
    out += bp(rng.uniform(-1, 1, n), 260, 1100, sr) * (0.15 + 0.85 * lick * breath) ** 2 * 0.35   # the flames' flutter
    b = lp(load(BRAZIER_SRC, sr), 1800, sr, 4)                                 # the old recording, its spit filtered off
    g = np.zeros(n)
    pos = 0
    while pos < n:
        gl = int(rng.uniform(0.12, 0.4) * sr)
        s = rng.integers(0, max(1, len(b) - gl))
        end = min(n, pos + gl)
        g[pos:end] += (b[s:s + gl] * np.hanning(gl))[:end - pos] * rng.uniform(0.6, 1.0)
        pos += gl // 2
    out += g * 0.25
    at = 0.0
    while at < ln:                                                              # snaps, mostly small, often in little runs
        at += rng.exponential(0.32)
        size = rng.random() ** 2.6
        run = 1 if rng.random() < 0.6 else int(rng.integers(2, 6))
        t = at
        for k in range(run):
            ev = soft_pop(rng, size if k == 0 else size * rng.uniform(0.2, 0.6), sr)
            i0 = int(t * sr)
            m = max(0, min(len(ev), n - i0))
            out[i0:i0 + m] += ev[:m] * rng.uniform(0.6, 1.4) * (0.55 + 0.45 * breath[min(i0, n - 1)])
            t += rng.uniform(0.006, 0.05)
    out = lp(hp(out, 40, sr), 4500, sr, 4)
    f = int(1.0 * sr)
    m = n - f
    o = out[:m].copy()
    k = (np.arange(f) + 0.5) / f
    o[:f] = out[:f] * np.sin(k * np.pi / 2) + out[m:m + f] * np.cos(k * np.pi / 2)
    return level(o, BRAZIER_LUFS, sr, ceiling=0.5)


def main():
    src = sources()
    only = os.environ.get('ONLY', '')
    for i, id in enumerate(BEDS):
        if only and id not in only.split(','):
            continue
        rng = np.random.default_rng(9000 + i)
        x = seam(bed(id, src, rng)) if id != 'fire_near' else None
        if id == 'fire_near':
            global LEN
            keep = LEN
            LEN = 24.0
            x = seam(bed(id, src, rng))
            LEN = keep
        x = level(x, LEVEL.get(id, TARGET_LUFS))
        write_ogg(W + 'bed_%s.ogg' % id, x)
    if not only or 'thunder' in only:
        for k, x in enumerate(close_takes(np.random.default_rng(343))):
            write_ogg(W + 'thunder_close_%d.ogg' % (5 + k), x, 44100, 4)
    if not only or 'crickets' in only:
        c = crickets(np.random.default_rng(47))
        write_wav(os.path.join(ROOT, 'art/audio/life/crickets.wav'), c, 22050)
        print('crickets.wav', len(c) / 22050, 's')
    if not only or 'brazier' in only:
        b = brazier(src, np.random.default_rng(1102))
        write_wav(os.path.join(ROOT, 'art/audio/brazier_loop.wav'), b, 22050)
        print('brazier_loop.wav', len(b) / 22050, 's')


if __name__ == '__main__':
    main()
