#!/usr/bin/env python3
"""Instrument probe: renders one note per (instrument, midi, art) at a fixed velocity and prints its level and where its energy sits,
so instruments can be balanced by number instead of by ear.

  probe.py cello_ens:45 choir_ah:57 taiko:48:hit sub:33 [--vel 80] [--dur 4] [--wav DIR]
Prints: peak dBFS, RMS dBFS over the sounding part, spectral centroid Hz, and the share of energy below 120 Hz / 120-500 / 500-2k / above 2k."""
import argparse, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402

import dsp  # noqa: E402
from render import Library, render_track  # noqa: E402
from score import Piece, Track  # noqa: E402


def bands(x):
    m = x.mean(axis=1)
    sp = np.abs(np.fft.rfft(m)) ** 2
    fr = np.fft.rfftfreq(m.size, 1.0 / dsp.SR)
    tot = max(sp.sum(), 1e-12)
    cen = float((sp * fr).sum() / tot)
    sh = [float(sp[(fr >= a) & (fr < b)].sum() / tot) for a, b in ((0, 120), (120, 500), (500, 2000), (2000, 24000))]
    return cen, sh


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("specs", nargs="+")
    ap.add_argument("--vel", type=int, default=80)
    ap.add_argument("--dur", type=float, default=4.0)
    ap.add_argument("--lib")
    ap.add_argument("--wav")
    a = ap.parse_args()
    root = a.lib or os.environ.get("UMBRAL_MUSIC_LIB") or os.path.join(HERE, "..", "..", "art", "audio", "_libs", "vsco2")
    lib = Library(root, os.path.join(HERE, "instruments.json"), extras_dir=os.path.join(os.path.abspath(root), "_extras"))
    for spec in a.specs:
        p = spec.split(":")
        inst, midi = p[0], int(p[1])
        art = p[2] if len(p) > 2 else "sus"
        pc = Piece(id="probe", title="p", bpm=60, bars=int(a.dur) // 4 + 1, loop=False)
        n_total = int((a.dur + 4) * dsp.SR)
        t = Track(name="t", instrument=inst, art=art, humanize={"ms": 0.0, "vel": 0})
        t.add(0.0, a.dur, midi, a.vel, art)
        y = render_track(pc, t, lib, np.random.default_rng(1), n_total)
        if y is None:
            print("%-14s MISSING" % inst)
            continue
        pk = float(np.abs(y).max())
        live = np.abs(y).max(axis=1) > 10 ** (-60 / 20)
        idx = np.where(live)[0]
        seg = y[idx[0]:idx[-1] + 1] if len(idx) else y
        rms = float(np.sqrt(np.mean(seg ** 2)))
        cen, sh = bands(seg)
        print("%-14s midi %3d %-5s peak %6.1f dB  rms %6.1f dB  len %5.1fs  centroid %6.0f Hz  <120 %2.0f%%  120-500 %2.0f%%  .5-2k %2.0f%%  >2k %2.0f%%" % (
            inst, midi, art, 20 * np.log10(max(pk, 1e-9)), 20 * np.log10(max(rms, 1e-9)), len(seg) / dsp.SR, cen, *(100 * s for s in sh)))
        if a.wav:
            dsp.write_wav(os.path.join(a.wav, "%s_%d.wav" % (inst, midi)), np.clip(y, -1, 1), dsp.SR, 16)


if __name__ == "__main__":
    main()
