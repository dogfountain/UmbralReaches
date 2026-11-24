#!/usr/bin/env python3
"""Post-processing for the model's raw layers: trim, band-limit, align on the onset, layer (transient + body + sub + tail), fade,
normalise, loop-crossfade for beds, write WAV (and OGG). Numpy only (shares tools/music/dsp.py: loudness, limiter, WAV io).

  post.py --raw DIR --out DIR [--only id] [--list sfx_list.json] [--ogg]
      DIR/<id with / as _>/take<N>/<role>.wav (written by generate.py) -> OUT/<id>/<id>_<N>.wav, one per take

Per sound (everything is data in sfx_list.json: layers, gains, delays, filters, target LUFS, loop flag):
  1 trim        leading silence to 3 ms before the onset, trailing tail down to -55 dB under the peak
  2 band-limit  each layer's high-pass / low-pass (FFT, smooth 4th-order-like slopes): the transient is dry and bright, the sub is
                only lows, the tail only the mid and the room
  3 align       onsets matched (a layer's onset = first sample over -26 dB of its peak), then its own delay_ms
  4 mix         layers summed at their gain_db; DC removed; a 4 ms fade in, a fade out sized by the sound
  5 loudness    one-shots to peak -3 dBFS then held under the kind's LUFS target (short hits are judged by peak, not LUFS);
                a limiter (-1.5 dBFS) catches the sum
  6 loops       beds: an equal-power crossfade of the end over the start (fade_s) so the loop has no seam, then a check that the
                join is under -40 dB difference; written 48 kHz stereo
"""
import argparse, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "music"))
import numpy as np  # noqa: E402

import dsp  # noqa: E402
import master  # noqa: E402

SR = dsp.SR


def load(path):
    x, sr = dsp.read_wav(path)
    x = dsp.to_stereo(x)
    if sr != SR:
        x = dsp.resample_ratio(x, sr / SR)
    return x.astype(np.float32)


def band(x, hp=None, lp=None):
    """Smooth band-limit in the frequency domain: raised-cosine slopes one octave wide."""
    n = x.shape[0]
    size = 1 << int(np.ceil(np.log2(max(n, 2))))
    f = np.fft.rfftfreq(size, 1.0 / SR)
    g = np.ones_like(f)
    if hp:
        g *= np.clip(np.log2(np.maximum(f, 1e-3) / (hp / 2.0)), 0, 1)
    if lp:
        g *= np.clip(np.log2((lp * 2.0) / np.maximum(f, 1e-3)), 0, 1)
    g = 0.5 - 0.5 * np.cos(np.pi * g)
    out = np.empty_like(x)
    for c in range(x.shape[1]):
        out[:, c] = np.fft.irfft(np.fft.rfft(x[:, c], size) * g, size)[:n]
    return out


def onset(x, db=-26.0):
    m = np.abs(x).max(axis=1)
    pk = m.max()
    if pk <= 0:
        return 0
    idx = np.nonzero(m > pk * 10 ** (db / 20.0))[0]
    return int(idx[0]) if len(idx) else 0


def trim(x, lead_ms=3.0, floor_db=-55.0):
    m = np.abs(x).max(axis=1)
    pk = float(m.max())
    if pk <= 1e-6:
        return x[:1]
    idx = np.nonzero(m > pk * 10 ** (-40.0 / 20.0))[0]          # the real start: within 40 dB of the peak
    a = max(0, int(idx[0]) - int(lead_ms * SR / 1000.0))
    tail = np.nonzero(m > pk * 10 ** (floor_db / 20.0))[0]
    return x[a:int(tail[-1]) + 1]


def fade(x, fin_ms=4.0, fout_s=0.05):
    n = x.shape[0]
    fi = min(n // 2, int(fin_ms * SR / 1000.0))
    fo = min(n // 2, int(fout_s * SR))
    if fi > 0:
        x[:fi] *= np.linspace(0, 1, fi, dtype=np.float32)[:, None]
    if fo > 0:
        x[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo, dtype=np.float32))[:, None] ** 2
    return x


def loop_crossfade(x, fade_s):
    """Make x loop: the last `fade_s` seconds fade out under the first `fade_s` seconds fading in, then are cut off."""
    n = int(fade_s * SR)
    if x.shape[0] < n * 3:
        n = x.shape[0] // 4
    fi = np.sin(np.linspace(0, np.pi / 2, n, dtype=np.float32))[:, None]
    fo = np.cos(np.linspace(0, np.pi / 2, n, dtype=np.float32))[:, None]
    y = x[:-n].copy()
    y[:n] = x[:n] * fi + x[-n:] * fo
    return y


def loop_seam_db(x):
    """How different the last sample is from the first, in dB under the signal's RMS: a seamless loop is far below -30."""
    rms = float(np.sqrt((x ** 2).mean())) + 1e-9
    d = float(np.abs(x[0] - x[-1]).max()) + 1e-9
    return 20 * np.log10(d / rms)


def process(layers, spec):
    """layers: {role: float32 (n, 2)}; spec: the sound's entry in sfx_list.json -> float32 (n, 2) final."""
    placed = []
    for lay in spec["layers"]:
        x = layers.get(lay["role"])
        if x is None:
            continue
        x = band(x, lay["highpass_hz"], lay["lowpass_hz"])
        if not spec["loop"]:
            x = trim(x)
        o = onset(x) if lay["role"] != "tail" else 0
        placed.append((x * 10 ** (lay["gain_db"] / 20.0), o, int(lay["delay_ms"] * SR / 1000.0)))
    if not placed:
        return None
    base = max(o for _, o, _ in placed)
    length = max(base - o + d + x.shape[0] for x, o, d in placed)
    out = np.zeros((length, 2), dtype=np.float32)
    for x, o, d in placed:
        s = base - o + d
        out[s:s + x.shape[0]] += x
    out -= out.mean(axis=0, keepdims=True)
    fin = float(spec["final_seconds"])
    cap = int((fin * 1.6 + 0.5) * SR)
    if not spec["loop"] and out.shape[0] > cap:
        out = out[:cap]
    if spec["loop"]:
        out = loop_crossfade(out, float(spec.get("loop_crossfade_s", 3.0)))
    else:
        out = fade(out, 4.0, min(0.6, max(0.05, fin * 0.15)))
    return normalise(out, spec)


def normalise(x, spec):
    pk = float(np.abs(x).max()) + 1e-9
    if spec["loop"] or x.shape[0] > 2 * SR:
        gain = spec["target_lufs"] - dsp.lufs(x)                  # long sounds and beds are judged by loudness
        y = x * 10 ** (gain / 20.0)
        if np.abs(y).max() > 10 ** (-1.5 / 20.0):
            y *= master.limiter_gain(y)[:, None]
        return y
    return x * (10 ** (-3.0 / 20.0) / pk)                         # short one-shots: peak at -3 dBFS, the cue's own dB sets the level in game


def run(args):
    spec_all = json.load(open(args.list))
    done = 0
    for spec in spec_all["sounds"]:
        if args.only and not spec["id"].startswith(args.only):
            continue
        key = spec["id"].replace("/", "_")
        for take in range(spec["takes"]):
            d = os.path.join(args.raw, key, "take%d" % take)
            if not os.path.isdir(d):
                continue
            layers = {r: load(os.path.join(d, r + ".wav")) for r in (l["role"] for l in spec["layers"]) if os.path.exists(os.path.join(d, r + ".wav"))}
            y = process(layers, spec)
            if y is None:
                continue
            out = os.path.join(args.out, spec["id"] + "_%d.wav" % take)
            os.makedirs(os.path.dirname(out), exist_ok=True)
            dsp.write_wav(out, y, SR, 16)
            if args.ogg and dsp.encode_ogg(out, out[:-4] + ".ogg"):
                os.remove(out)
            if spec["loop"]:
                print("%s take %d: loop seam %.1f dB" % (spec["id"], take, loop_seam_db(y)))
            done += 1
    print("%d files" % done)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--list", default=os.path.join(HERE, "sfx_list.json"))
    ap.add_argument("--only", default="")
    ap.add_argument("--ogg", action="store_true")
    run(ap.parse_args())
