#!/usr/bin/env python3
"""Unit check of post.py on synthetic layers (no model): onset alignment, band-limits, trim, peak and loudness targets, loop seam.
Run with any python that has numpy:  python tools/sfx_ai/test_post.py"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np
import post
from post import SR


def stereo(x):
    return np.stack([x, x], 1).astype(np.float32)


def main():
    rng = np.random.default_rng(3)
    t = np.arange(int(1.0 * SR)) / SR
    # a transient that starts 300 ms into its clip, a body that starts at once, a tail of low noise
    trans = np.zeros(int(1.0 * SR)); trans[int(0.3 * SR):int(0.31 * SR)] = rng.standard_normal(int(0.01 * SR))
    body = np.sin(2 * np.pi * 200 * t) * np.exp(-t * 6)
    lay = {"transient": stereo(trans), "body": stereo(np.concatenate([np.zeros(int(0.1 * SR)), body])[:SR]), "tail": stereo(0.2 * rng.standard_normal(SR) * np.exp(-t * 3))}
    spec = {"id": "x", "loop": False, "final_seconds": 0.6, "target_lufs": -20.0,
            "layers": [{"role": "transient", "highpass_hz": 1500, "lowpass_hz": 16000, "gain_db": 0, "delay_ms": 0},
                       {"role": "body", "highpass_hz": 90, "lowpass_hz": 10000, "gain_db": 0, "delay_ms": 6},
                       {"role": "tail", "highpass_hz": 250, "lowpass_hz": 8000, "gain_db": -14, "delay_ms": 50}]}
    y = post.process(lay, spec)
    assert abs(np.abs(y).max() - 10 ** (-3 / 20)) < 0.01, np.abs(y).max()        # short one-shot: peak -3 dBFS
    assert abs(float(y.mean())) < 1e-3                                             # no DC
    o = post.onset(y, -40)
    assert o < int(0.02 * SR), o                                                    # transient and body start together after trimming
    assert y.shape[0] <= int((0.6 * 1.6 + 0.5) * SR)
    # band-limit: a 60 Hz tone through a 1500 Hz high-pass is gone, a 5 kHz tone stays
    lo = stereo(np.sin(2 * np.pi * 60 * t)); hi = stereo(np.sin(2 * np.pi * 5000 * t))
    assert np.abs(post.band(lo, 1500, None)[2000:-2000]).max() < 0.05 and np.abs(post.band(hi, 1500, None)[2000:-2000]).max() > 0.9
    # a loop bed: long noise with a slow swell, crossfaded; the seam must be smooth and the loudness on target
    n = 12 * SR
    bed = stereo(rng.standard_normal(n) * (0.3 + 0.2 * np.sin(np.arange(n) / SR * 0.7)))
    lspec = {"id": "b", "loop": True, "final_seconds": 10.0, "target_lufs": -34.0, "loop_crossfade_s": 3.0,
             "layers": [{"role": "body", "highpass_hz": 30, "lowpass_hz": 16000, "gain_db": 0, "delay_ms": 0}]}
    z = post.process({"body": bed}, lspec)
    from dsp import lufs
    assert abs(lufs(z) + 34.0) < 0.6, lufs(z)
    assert z.shape[0] == n - 3 * SR
    cross = post.loop_crossfade(bed, 3.0)
    assert np.abs(cross[:100] - bed[:100]).max() > 0                                # the head carries the blended tail
    print("sfx post: all checks passed")


if __name__ == "__main__":
    main()
