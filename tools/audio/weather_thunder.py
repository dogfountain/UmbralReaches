#!/usr/bin/env python3
"""Builds the weather thunder sets (art/audio/weather/thunder_{close,mid,far}_N.ogg) from CC0 / public-domain recordings.

Sources (not committed): CluckFox thunderstorm recordings (public domain; low rolls, rain bed removed by spectral subtraction) and the rain
recording Dark_Rainy_Night (CC0; its crackle events, rain removed), layered with a designed crack and a sub-bass thump.
Usage: weather_thunder.py <sources_dir> <out_dir> [<report_dir>]      (run through tools/blender/run_guarded.sh; numpy, scipy, soundfile)
"""
import sys, os, json
import numpy as np, scipy.signal as ss, soundfile as sf
from scipy.ndimage import uniform_filter1d, percentile_filter

SR = 44100
SRC = sys.argv[1].rstrip('/') + '/'
OUT = sys.argv[2].rstrip('/') + '/'
REP = (sys.argv[3].rstrip('/') + '/') if len(sys.argv) > 3 else None
os.makedirs(OUT, exist_ok=True)


def load(path):
    x, s = sf.read(path, always_2d=True)
    x = x.mean(1)
    if s != SR:
        from math import gcd
        g = gcd(int(s), SR)
        x = ss.resample_poly(x, SR // g, s // g)
    return x


def filt(x, kind, fc, order=4):
    return ss.sosfilt(ss.butter(order, fc, kind, fs=SR, output='sos'), x)


def denoise(x, floor_win_s=6.0, over=1.3, keep=0.12, pct=25, n=2048, hop=512):
    """spectral subtraction against a rolling per-bin percentile floor (the rain bed)"""
    f, t, Z = ss.stft(x, SR, nperseg=n, noverlap=n - hop, boundary='zeros', padded=True)
    A = np.abs(Z)
    As = uniform_filter1d(A, max(1, int(0.3 * SR / hop)), axis=1)
    d = 4
    fw = int(floor_win_s * SR / hop) | 1
    fl = percentile_filter(As[:, ::d], pct, size=(1, max(3, (fw // d) | 1)), mode='nearest')
    fl = np.repeat(fl, d, axis=1)[:, :A.shape[1]]
    if fl.shape[1] < A.shape[1]:
        fl = np.pad(fl, ((0, 0), (0, A.shape[1] - fl.shape[1])), mode='edge')
    G = np.maximum(A - over * fl, keep * A) / (A + 1e-12)
    _, y = ss.istft(Z * G, SR, nperseg=n, noverlap=n - hop, boundary=True)
    return y[:len(x)]


def fade(x, a=0.0, b=0.0):
    y = x.copy()
    na, nb = int(a * SR), int(b * SR)
    if na > 0:
        y[:na] *= 0.5 - 0.5 * np.cos(np.pi * np.linspace(0, 1, na))
    if nb > 0:
        y[-nb:] *= 0.5 - 0.5 * np.cos(np.pi * np.linspace(1, 0, nb))
    return y


def peak_db(x):
    return 20 * np.log10(np.abs(x).max() + 1e-12)


def lufs(x):
    import pyloudnorm as pl
    return pl.Meter(SR).integrated_loudness(x)


def to_peak(x, db):
    return x * 10 ** (db / 20) / (np.abs(x).max() + 1e-12)


# --- the rolls (CluckFox, rain bed removed) ---------------------------------------------------------------------------------
CF = SRC + 'x_cluckfox/'
FILES = {'P1': '01 - CluckFox - Porch 1.flac', 'P2': '02 - CluckFox - Porch 2.flac', 'C2': '05 - CluckFox - Chimney 2.flac'}
# (file, start s, end s): each opens on an onset the recordings show (abrupt rise in the 25-250 Hz band) and rolls out
SEGS = {
    'a1': ('P1', 2.0, 6.9), 'a2': ('P1', 6.9, 11.8), 'c': ('P1', 24.8, 32.5), 'd': ('P1', 54.9, 63.4),
    'e': ('P2', 2.2, 7.5), 'f': ('P2', 14.8, 26.5), 'f1': ('P2', 14.8, 19.0), 'f2': ('P2', 18.4, 22.6), 'f3': ('P2', 22.4, 27.0),
    'g': ('P2', 33.3, 36.2), 'h': ('P2', 40.8, 47.0), 'i': ('C2', 0.05, 8.0),
}
_dn = {}


def roll(name, lp, order=4, hp=22.0):
    k, a, b = SEGS[name]
    if k not in _dn:
        _dn[k] = denoise(load(CF + FILES[k]))
    s = _dn[k][int(a * SR):int(b * SR)]
    s = filt(filt(s, 'hp', hp, 2), 'lp', lp, order)
    return s


def onset(x, win=0.02):
    """sample index of the steepest rise of the smoothed envelope in the first 1.2 s"""
    h = int(win * SR)
    e = np.sqrt(uniform_filter1d(x[:int(1.2 * SR)] ** 2, h))
    d = np.gradient(uniform_filter1d(e, h // 2))
    return int(np.argmax(d))


# --- the crack ----------------------------------------------------------------------------------------------------------------
_dark = None


def dark_crackle(t0, ln=0.9):
    """a real crackle burst from the rain-and-thunder recording, rain removed"""
    global _dark
    if _dark is None:
        _dark = denoise(load(SRC + 'dl/Dark_Rainy_Night.ogg')[:int(120 * SR)], 4.0, 1.2, 0.08, 30)
    s = _dark[int((t0 - 0.02) * SR):int((t0 - 0.02 + ln) * SR)]
    s = filt(s, 'hp', 350, 2)
    return s


DARK_AT = [31.98, 35.08, 107.92, 109.38]


def crack(seed, bright=1.0, ln=1.4):
    """designed crack: a 2 ms click, a snap burst, a sizzle of sparse clicks, and a real crackle from the recordings"""
    r = np.random.default_rng(seed)
    n = int(ln * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # the snap: broadband noise, 1 ms attack, 22 ms decay
    sn = r.standard_normal(n)
    snap = filt(filt(sn, 'hp', 900, 2), 'lp', 9000 * bright + 2500, 2) * np.minimum(t / 0.001, 1) * np.exp(-t / 0.022)
    out += snap * 1.0
    # an N-wave: one bipolar cycle ~ 6 ms (the shock front)
    nw = np.sin(2 * np.pi * 170 * t) * (t < 0.0059) * (1 - t / 0.0059)
    out += nw * 0.9
    # the sizzle / crackle: sparse impulses with random polarity, shaped by decay, band 1.5-9 kHz
    imp = np.zeros(n)
    rate = 900 * np.exp(-t / 0.22) + 40
    hit = r.random(n) < rate / SR
    imp[hit] = r.standard_normal(hit.sum()) * np.exp(-t[hit] / 0.30)
    siz = filt(filt(imp, 'hp', 1500, 2), 'lp', 7000 * bright + 2000, 2)
    out += siz * 5.0
    # the real crackle: one of the recorded bursts, rebuilt to this decay
    cr = dark_crackle(DARK_AT[seed % len(DARK_AT)])
    cr = cr[:n] * np.exp(-np.arange(len(cr[:n])) / SR / 0.5)
    cr = to_peak(cr, -8) if np.abs(cr).max() > 0 else cr
    out[:len(cr)] += cr * 0.55
    # the crack leaves the ground quickly, a tail of the near roll follows (the body's job)
    return out


def sub(seed, f0=72.0, f1=30.0, tau=0.42, ln=2.2):
    n = int(ln * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.18)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.minimum(t / 0.006, 1) * np.exp(-t / tau)


def mix(parts, total):
    n = int(total * SR)
    out = np.zeros(n)
    for x, at, g in parts:
        a = int(at * SR)
        m = min(len(x), n - a)
        if m > 0:
            out[a:a + m] += x[:m] * g
    return out


def save(name, x, peak, target=None, drive=0.0):
    """peak ceiling in dBFS; target integrated LUFS (the old synth beds' level) reached with a soft limiter (drive) under the ceiling"""
    x = fade(x, 0.003, 0.0)
    x = to_peak(x, 0.0)
    if drive > 0:
        x = np.tanh(x * drive) / np.tanh(drive)
    if target is not None:
        g = 10 ** ((target - lufs(x)) / 20)
        x = x * g
        if peak_db(x) > peak:
            x = np.tanh(x / 10 ** (peak / 20) * 1.0) * 10 ** (peak / 20)
    x = to_peak(x, peak) if target is None or peak_db(x) > peak else x
    path = OUT + name + '.ogg'
    sf.write(path, x, SR, format='OGG', subtype='VORBIS', compression_level=0.45)
    if REP:
        os.makedirs(REP, exist_ok=True)
        sf.write(REP + name + '.wav', x, SR, subtype='PCM_16')
    return {'name': name, 'secs': round(len(x) / SR, 2), 'peak': round(peak_db(x), 1), 'lufs': round(lufs(x), 1)}


def body(name, lp, gain=1.0, ln=None, tail=2.5, boost=0.0):
    r = roll(name, lp)
    on = onset(r)
    r = r[max(0, on - int(0.04 * SR)):]
    if ln:
        r = r[:int(ln * SR)]
    r = fade(r, 0.03, tail)
    if boost:  # a short lift of the opening, the way a close strike's body punches
        t = np.arange(len(r)) / SR
        r = r * (1 + boost * np.exp(-t / 0.5))
    return r * gain / (np.sqrt(np.mean(r ** 2)) + 1e-9) * 0.12


report = []
# CLOSE: crack over a deep, near body with a sub thump; 5 variants
close = [('a1', 0, 1.0), ('c', 1, 0.95), ('d', 2, 1.0), ('f1', 3, 0.9), ('e', 0, 1.05)]
for i, (nm, cs, br) in enumerate(close):
    b = body(nm, 650, ln=6.2, tail=2.8, boost=1.5)
    c = crack(cs * 7 + i, br)
    s = sub(i, 70 + 4 * i, 30 + 2 * i)
    x = mix([(b, 0.0, 1.0), (c, 0.0, 0.62), (s, 0.0, 0.9)], len(b) / SR)
    report.append(save('thunder_close_%d' % i, x, -1.0, -20.0, 2.4))
# MID: a softer, further crack ahead of a longer roll; 6 variants
mid = [('a1', 0), ('c', 1), ('f1', 2), ('h', 3), ('i', 0), ('e', 1)]
for i, (nm, cs) in enumerate(mid):
    b = body(nm, 950, ln=8.5, tail=3.5, boost=0.6)
    c = filt(crack(cs * 5 + 20 + i, 0.55), 'lp', 4500, 2)
    s = sub(i + 9, 52, 30, 0.5)
    x = mix([(b, 0.0, 1.0), (c, 0.0, 0.30), (s, 0.0, 0.45)], len(b) / SR)
    report.append(save('thunder_mid_%d' % i, x, -2.0, -22.0, 1.8))
# FAR: long low rolls, high-cut, slow onset; 7 variants
far = [('a1', 'a2'), ('f',), ('c',), ('d',), ('h',), ('e', 'g'), ('i',)]
for i, ns in enumerate(far):
    parts = []
    for nm in ns:
        r = roll(nm, 330, 4)
        parts.append(fade(r, 0.35, 0.0))
    if len(parts) == 2:  # two rolls, equal-power crossfade of 1.6 s
        xf = int(1.6 * SR)
        a, b = parts
        w = np.linspace(0, np.pi / 2, xf)
        mid_ = a[-xf:] * np.cos(w) + b[:xf] * np.sin(w)
        x = np.concatenate([a[:-xf], mid_, b[xf:]])
    else:
        x = parts[0]
    x = fade(x, 0.35, 3.5)
    report.append(save('thunder_far_%d' % i, x, -3.0, -22.0, 0.0))
print(json.dumps(report, indent=1))
if REP:
    json.dump(report, open(REP + 'thunder_report.json', 'w'), indent=1)
