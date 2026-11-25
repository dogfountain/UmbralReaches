#!/usr/bin/env python3
"""Builds the weather's rain and wind loops and gust swells (art/audio/weather/*.ogg) from CC0 recordings.

Sources (not committed; all CC0): Ylmir "Rain_OGG" 1-4 (OpenGameArt), amb_rain2 (a GoPro rain field recording), rubberduck sfx_100_v2 water
loops and air breaths (OpenGameArt), IgnasD Wind / Wind2 / Wind3 (gust swells), dungeon_ambient_1 (low wind with drips; the drips are median-filtered out).
Every loop is cross-faded to an exact-length seam (equal power); the seam is tested and the numbers written to the report.
Usage: weather_beds.py <sources_dir> <out_dir> [<report_dir>]      (run through tools/blender/run_guarded.sh; numpy, scipy, soundfile, pyloudnorm)
"""
import sys, os, json
import numpy as np, scipy.signal as ss, soundfile as sf
from scipy.ndimage import median_filter, uniform_filter1d

SR = 44100
SRC = sys.argv[1].rstrip('/') + '/'
OUT = sys.argv[2].rstrip('/') + '/'
REP = (sys.argv[3].rstrip('/') + '/') if len(sys.argv) > 3 else None
os.makedirs(OUT, exist_ok=True)
if REP:
    os.makedirs(REP, exist_ok=True)


def load(path, mono=False):
    x, s = sf.read(path, always_2d=True)
    x = x.T
    if mono:
        x = x.mean(0, keepdims=True)
    if s != SR:
        from math import gcd
        g = gcd(int(s), SR)
        x = ss.resample_poly(x, SR // g, s // g, axis=-1)
    return x


def filt(x, kind, fc, order=2):
    return ss.sosfilt(ss.butter(order, fc, kind, fs=SR, output='sos'), x, axis=-1)


def peaking(x, f0, gain_db, q=1.0):
    """RBJ peaking EQ"""
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w), 1 - al * A]
    a = [1 + al / A, -2 * np.cos(w), 1 - al / A]
    return ss.lfilter(np.array(b) / a[0], np.array(a) / a[0], x, axis=-1)


def shelf_low(x, f0, gain_db):
    lo = filt(x, 'lp', f0, 2)
    return x + lo * (10 ** (gain_db / 20) - 1)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def lufs(x):
    import pyloudnorm as pl
    return pl.Meter(SR).integrated_loudness(x.T if x.shape[0] <= 2 else x)


def set_lufs(x, target, ceil=-1.0):
    """gain to the target integrated LUFS; peaks over the ceiling are soft-limited (tanh), then the gain is re-found"""
    c = 10 ** (ceil / 20)
    for _ in range(4):
        x = x * 10 ** ((target - lufs(x)) / 20)
        if np.abs(x).max() <= c:
            return x
        x = c * np.tanh(x / c)
    return x * min(1.0, c / np.abs(x).max())


def make_loop(x, L, xf):
    """exact-length loop of x[:L]: the head is crossfaded (equal power) with the audio that follows the loop point"""
    assert x.shape[-1] >= L + xf, (x.shape, L, xf)
    y = x[..., :L].copy()
    w = np.linspace(0, np.pi / 2, xf)
    y[..., :xf] = x[..., :xf] * np.sin(w) + x[..., L:L + xf] * np.cos(w)
    return y


def seam_test(y, win=0.05):
    """returns (level step in dB across the seam vs the file's typical 50 ms step, spectral distance z-score, jump z-score)"""
    m = y.mean(0)
    n = int(win * SR)
    def seg_rms(a):
        return np.sqrt(np.mean(m[a:a + n] ** 2))
    L = len(m)
    wrap = np.concatenate([m[-n:], m[:n]])
    # level step: the 50 ms before the seam vs the 50 ms after, against the same measure at 200 random places
    rng = np.random.default_rng(3)
    d_seam = abs(20 * np.log10(seg_rms(L - n) / seg_rms(0)))
    d_rand = []
    for _ in range(200):
        a = int(rng.integers(n, L - 2 * n))
        d_rand.append(abs(20 * np.log10(seg_rms(a) / seg_rms(a + n))))
    def spec(s):
        f, p = ss.welch(s, SR, nperseg=1024)
        return 10 * np.log10(p + 1e-14)
    ds = np.sqrt(np.mean((spec(m[L - 4 * n:L]) - spec(m[:4 * n])) ** 2))
    dr = []
    for _ in range(100):
        a = int(rng.integers(4 * n, L - 8 * n))
        dr.append(np.sqrt(np.mean((spec(m[a:a + 4 * n]) - spec(m[a + 4 * n:a + 8 * n])) ** 2)))
    sj = abs(m[0] - m[-1])
    typ = np.abs(np.diff(m)).max()
    return {'level_step_db': round(float(d_seam), 2), 'level_step_typ_p90_db': round(float(np.percentile(d_rand, 90)), 2),
            'spec_dist_db': round(float(ds), 2), 'spec_dist_typ_p90_db': round(float(np.percentile(dr, 90)), 2),
            'seam_jump': round(float(sj), 4), 'max_sample_step': round(float(typ), 4)}


REPORT = []


def save(name, x, target, ceil=-1.0, loop=None):
    x = set_lufs(x, target, ceil)
    path = OUT + name + '.ogg'
    sf.write(path, x.T if x.shape[0] > 1 else x[0], SR, format='OGG', subtype='VORBIS', compression_level=0.4)
    item = {'name': name, 'secs': round(x.shape[-1] / SR, 2), 'channels': x.shape[0], 'lufs': round(lufs(x), 1), 'peak': round(20 * np.log10(np.abs(x).max() + 1e-12), 1)}
    if loop:
        item['seam'] = seam_test(x)
    REPORT.append(item)
    if REP:
        sf.write(REP + name + '.wav', x.T if x.shape[0] > 1 else x[0], SR, subtype='PCM_16')
    print(item, flush=True)


def trim_silence(x, thr=0.003):
    m = np.abs(x).max(0)
    a = int(np.argmax(m > thr))
    b = len(m) - int(np.argmax(m[::-1] > thr))
    return x[..., a:b]


# ---------------------------------------------------------------------------------------------------------------------------- RAIN
R = SRC + 'x_Rain_OGG/'
r1, r2, r3, r4 = (load(R + '%d.ogg' % i) for i in (1, 2, 3, 4))


def transient_expand(x, ratio=1.8, tc=0.04):
    """downward expander on the 1.5 kHz+ band's envelope: rain becomes patter (drops stand out of the wash)"""
    m = x.mean(0)
    e = np.sqrt(uniform_filter1d(filt(m, 'hp', 1500, 2) ** 2, int(tc * SR)))
    ref = np.median(e)
    g = np.clip((e / (ref + 1e-9)) ** (ratio - 1.0), 0.2, 3.0)
    return x * g


def open_eq(x, boom=-9.0, hp=110):
    """the Ylmir recordings carry a strong 150-250 Hz bump: tamed so the hiss (1-6 kHz) carries the rain"""
    x = filt(x, 'hp', hp, 2)
    x = peaking(x, 190, boom, 0.9)
    return peaking(x, 2600, 2.5, 0.8)


# light drizzle: the quietest recordings (3 and 4) together
light = r3[:, :int(34 * SR)] + 1.6 * r4[:, int(1 * SR):int(35 * SR)]
light = open_eq(light, -10.0, 150)
save('rain_light', make_loop(light, int(28 * SR), int(5 * SR)), -17.0, loop=True)
# heavy: Ylmir 1
heavy = make_loop(open_eq(r1), int(21.5 * SR), int(5 * SR))
save('rain_heavy', heavy, -15.5, loop=True)
# torrential: Ylmir 2 with the roar lifted
tor = open_eq(r2, -5.0, 70)
tor = make_loop(tor, int(21 * SR), int(5 * SR))
save('rain_torrential', tor, -13.0, loop=True)
# on a roof: a quiet-and-steady stretch of the GoPro rain, hollowed (lows cut, tin resonances, a short comb), drops brought forward
a2 = load(SRC + 'dl/amb_rain2.ogg')
e = np.sqrt(uniform_filter1d(a2.mean(0) ** 2, SR))
best, bi = 1e9, 0
for s0 in range(int(20 * SR), a2.shape[1] - int(40 * SR), 5 * SR):
    seg = e[s0:s0 + 34 * SR:SR // 4]
    sc = seg.std() / seg.mean() + (0 if seg.mean() > 0.02 else 5)   # steady and not the quiet kind
    if sc < best:
        best, bi = sc, s0
print('amb_rain2 steady window at %.0f s (score %.3f)' % (bi / SR, best), flush=True)
rr = a2[:, bi:bi + int(34 * SR)]
roof = filt(rr, 'hp', 260, 2)
roof = peaking(peaking(roof, 950, 6.0, 1.4), 2300, 5.0, 1.2)
roof = roof + 0.33 * np.roll(roof, int(0.0031 * SR), axis=-1) + 0.2 * np.roll(roof, int(0.0079 * SR), axis=-1)
roof = transient_expand(roof, 1.6)
save('rain_roof', make_loop(roof, int(28 * SR), int(5 * SR)), -16.5, loop=True)
# on leaves: 3 again from another start, lows removed, the wash thinned to patter, a hush of high rustle
lv = r3[:, int(9 * SR):int(45 * SR)]
lv = filt(lv, 'hp', 900, 2)
lv = transient_expand(lv, 2.0, 0.025)
lv = peaking(lv, 5200, 4.0, 0.8)
save('rain_leaves', make_loop(lv, int(30 * SR), int(5 * SR)), -15.0, loop=True)
# on water: rain with the top rolled off, 300 Hz body, and the lapping loops of sfx_100_v2 underneath
wt = [load(SRC + 'x_sfx_100_v2/sfx100v2_loop_water_0%d.ogg' % i) for i in (1, 2, 3)]
L = int(28 * SR)
lap = np.zeros((2, L + int(5 * SR)))
for k, w in enumerate(wt):
    reps = int(np.ceil(lap.shape[1] / w.shape[1])) + 1
    t = np.tile(w, (1, reps))
    t = np.roll(t, int(k * 3.7 * SR), axis=-1)
    lap += t[:, :lap.shape[1]] * (1.0 if k == 0 else 0.8)
lap = make_loop(lap, L, int(5 * SR))
w_rain = filt(r4[:, :int(34 * SR)] * 2.5 + 0.5 * r3[:, :int(34 * SR)], 'lp', 3800, 2)
w_rain = peaking(filt(w_rain, 'hp', 100, 2), 320, 1.5, 0.9)
w_rain = make_loop(w_rain, L, int(5 * SR))
save('rain_water', w_rain * 1.0 + lap * 0.55, -16.0, loop=True)

# ---------------------------------------------------------------------------------------------------------------------------- WIND
w1 = trim_silence(load(SRC + 'x_wind/wind/Wind.ogg', mono=True))
w2 = trim_silence(load(SRC + 'x_wind/wind/Wind2.ogg', mono=True))
w3 = trim_silence(load(SRC + 'x_wind/wind/Wind3.ogg', mono=True))
# the steady bed: dungeon_ambient_1 (low wind), the drips removed by a time-median over the magnitude spectrogram
dg = load(SRC + 'dl/dungeon_ambient_1.ogg', mono=True)[0]
f, t, Z = ss.stft(dg, SR, nperseg=2048, noverlap=1536, boundary='zeros', padded=True)
mag = np.abs(Z)
hop = 512
med = median_filter(mag, size=(1, int(1.4 * SR / hop) | 1), mode='nearest')
Zc = Z * (np.minimum(mag, med * 1.15) / (mag + 1e-12))
_, dgc = ss.istft(Zc, SR, nperseg=2048, noverlap=1536, boundary=True)
dgc = dgc[:len(dg)]
bed = dgc[int(24 * SR):int(24 * SR) + int(50 * SR)][None, :]
bed = filt(bed, 'hp', 40, 2)
# a hint of the whistle band: the swells' slow part, tiled, under the bed
whist = np.tile(filt(w1[:, int(4.2 * SR):], 'lp', 900, 2), (1, 40))[:, :bed.shape[1]]
bed = bed + 0.18 * whist
save('wind_bed', make_loop(bed, int(44 * SR), int(6 * SR)), -21.0, loop=True)
# the gust swells: the three one-shots, a fade at each end
for i, g in enumerate((w1, w2, w3)):
    g = g.copy()
    n = g.shape[1]
    g *= np.minimum(np.linspace(0, 1, n) * 40, 1) * np.minimum(np.linspace(1, 0, n) * 14, 1)
    save('wind_gust_%d' % i, g, -17.0, ceil=-2.0)
# the gale's howl: swells pitched up (1.35-2.1x) and laid at random places round a 24 s ring, so the loop has no seam at all
rng = np.random.default_rng(11)
ring = np.zeros(int(24 * SR))
for k in range(34):
    src = (w1, w2, w3)[k % 3][0]
    ratio = rng.uniform(1.35, 2.1)
    n_out = int(len(src) / ratio)
    sh = np.interp(np.linspace(0, len(src) - 1, n_out), np.arange(len(src)), src)
    sh *= np.minimum(np.linspace(0, 1, n_out) * 20, 1) * np.minimum(np.linspace(1, 0, n_out) * 20, 1)
    at = int(rng.uniform(0, len(ring)))
    idx = (at + np.arange(n_out)) % len(ring)
    ring[idx] += sh * rng.uniform(0.6, 1.3)
howl = ring[None, :] + 0.5 * filt(np.roll(bed[:, :len(ring)], 100000, axis=-1), 'lp', 600, 2)
# a faint hiss from the air breaths (the loud gusts' tearing)
for i in (1, 2):
    a = load(SRC + 'x_sfx_100_v2/sfx100v2_air_0%d.ogg' % i, mono=True)
    at = int(rng.uniform(0, howl.shape[1]))
    for rep in range(5):
        idx = (int(rng.uniform(0, howl.shape[1])) + np.arange(a.shape[1])) % howl.shape[1]
        howl[0, idx] += a[0] * 0.05 * rng.uniform(0.6, 1.2)
save('wind_howl', howl, -17.0, loop=True)

if REP:
    json.dump(REPORT, open(REP + 'beds_report.json', 'w'), indent=1)
