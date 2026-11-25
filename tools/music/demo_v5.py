#!/usr/bin/env python3
"""The v5 demo: the director's new behaviours at in-game levels (one constant gain, nothing normalised per excerpt):
dusk, deep night and dawn on one bed (Hearthward; the hour shaping in score_director.gd), rest at the fire (the old 0.8/0.5 against the new 0.42/0.4),
a hall, a crypt and a cave (the interior pieces), and two cutscene cues ("bed" over the breath's trough, "dread" over the bed).
  demo_v5.py --music art/audio/music --out OUT.mp3 [--level -24]"""
import argparse, math, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402

import dsp  # noqa: E402
from analyze import STEM_DB, load_piece  # noqa: E402
from demo import smoothstep, move, slewed_gain, tile, DT, SR  # noqa: E402

REST_LOW, REST_MID = 0.42, 0.4


def hour_mults(c):
    dusk = 1.0 - smoothstep(0.1, 0.3, c)
    late = smoothstep(0.5, 0.62, c) * (1.0 - smoothstep(0.84, 0.92, c))
    dawn = smoothstep(0.88, 0.97, c)
    return 1.0 - 0.3 * dusk + 0.2 * late - 0.25 * dawn, 1.0 - 0.45 * dusk - 0.1 * dawn, 1.0 + 0.1 * dusk - 0.35 * late + 0.45 * dawn


def render(stems, levels_fn, length):
    """levels_fn(t) -> {stem: k}; mixed like the game: STEM_DB + 20 log10 k, slew-limited."""
    n = int(length * SR)
    steps = int(length / DT)
    k = {s: np.zeros(steps) for s in stems}
    for i in range(steps):
        lv = levels_fn(i * DT)
        for s in stems:
            k[s][i] = lv.get(s, 0.0)
    out = np.zeros((n, 2), dtype=np.float32)
    for s, x in stems.items():
        out += tile(x, n) * slewed_gain(k[s], STEM_DB.get(s, 0.0), n)[:, None]
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--music", default=os.path.join(HERE, "..", "..", "art", "audio", "music"))
    ap.add_argument("--out", required=True)
    ap.add_argument("--level", type=float, default=-24.0, help="short-term LUFS of the dusk bed: the one constant gain")
    a = ap.parse_args()
    hw = load_piece(os.path.join(a.music, "hearthward"))[1]
    au = load_piece(os.path.join(a.music, "aurel"))[1]
    br = 0.9

    def bed(c, k=br):
        ml, mm, mh = hour_mults(c)
        return {"bed_low": k * ml, "bed_mid": k * 0.9 * mm, "bed_high": k * mh}
    secs = []
    for name, c in (("dusk (clock 0.10): thin, the middle drawn back", 0.1), ("deep night (clock 0.70): the floor up, the top sparse", 0.7), ("dawn (clock 0.95): the high bed brighter, the floor easing", 0.95)):
        secs.append((name, render(hw, lambda t, c=c: bed(c), 20.0)))

    def rest_fn(low, mid):
        def f(t):
            r = min(max((t - 8.0) / 4.0, 0.0), 1.0)
            b = bed(0.7, 0.9 * (1.0 - r))
            return {"bed_low": max(b["bed_low"], r * low), "bed_mid": max(b["bed_mid"], r * mid), "bed_high": b["bed_high"] * (1.0 - r * 0.6), "rest": r}
        return f
    secs.append(("rest at the fire, the old 0.8 / 0.5 (v4)", render(hw, rest_fn(0.8, 0.5), 26.0)))
    secs.append(("rest at the fire, the new 0.42 / 0.4 (the quietest state)", render(hw, rest_fn(REST_LOW, REST_MID), 26.0)))
    for pid, label in (("interior_hall", "a stone hall"), ("interior_crypt", "a crypt"), ("interior_cave", "a cave")):
        st = load_piece(os.path.join(a.music, pid))[1]
        kin = 0.9 * (0.55 + 0.45 * 0.8)
        secs.append(("interior: %s (%s)" % (label, pid), render(st, lambda t: {"bed_low": kin * min(t / 3.0, 1.0), "bed_mid": kin * 0.9 * min(t / 3.0, 1.0), "bed_high": kin * min(t / 3.0, 1.0)}, 26.0)))

    def cue_fn(kind, stems):
        def f(t):
            ck = min(max((t - 4.0) / 1.5, 0.0), 1.0) * (1.0 - min(max((t - 14.0) / 3.0, 0.0), 1.0))
            breath = 0.18 + (1.0 - 0.18) * ck if kind == "bed" else 0.7
            b = bed(0.5, breath)
            if kind == "dread":
                tens = 0.85 * ck
                for s in b:
                    b[s] *= (1.0 - tens * 0.6)
                b["tension"] = tens
            return b
        return f
    secs.append(("cutscene cue \"bed\" (first fire, the door): the bed held at the top of its breath from a trough", render(hw, cue_fn("bed", hw), 22.0)))
    secs.append(("cutscene cue \"dread\" (Aurel at the summit): the tension layer brought up under the bed", render(au, cue_fn("dread", au), 22.0)))
    gap = np.zeros((int(1.5 * SR), 2), dtype=np.float32)
    full = np.concatenate([np.concatenate([s, gap]) for _, s in secs])
    ref = dsp.lufs(secs[0][1][int(4 * SR):int(16 * SR)])
    g = 10.0 ** ((a.level - ref) / 20.0)
    full *= g
    peak = float(np.abs(full).max())
    if peak > 0.89:
        full *= 0.89 / peak
        print("scaled by %.2f to stay under the ceiling" % (0.89 / peak))
    t = 0.0
    marks = []
    for name, s in secs:
        marks.append((t, name))
        seg = full[int(t * SR):int((t + s.shape[0] / SR) * SR)]
        print("%5.0f s  %6.1f LUFS  %s" % (t, dsp.lufs(seg), name))
        t += (s.shape[0] + gap.shape[0]) / SR
    with tempfile.TemporaryDirectory() as td:
        wav = os.path.join(td, "d.wav")
        dsp.write_wav(wav, full, SR, 16)
        meta = os.path.join(td, "m.txt")
        with open(meta, "w") as f:
            f.write(";FFMETADATA1\ntitle=Umbral Reaches v5 demo\n")
            for i, (s0, name) in enumerate(marks):
                s1 = marks[i + 1][0] if i + 1 < len(marks) else t
                f.write("[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\ntitle=%s\n" % (s0 * 1000, s1 * 1000, name))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-i", meta, "-map_metadata", "1", "-c:a", "libmp3lame", "-b:a", "256k", a.out], check=True)
    with open(os.path.splitext(a.out)[0] + "_tracklist.txt", "w") as f:
        f.write("v5 demo: the director's new behaviours at in-game levels (one constant gain)\n\n")
        for s0, name in marks:
            f.write("%d:%02d  %s\n" % (s0 // 60, s0 % 60, name))
    print("wrote", a.out)


if __name__ == "__main__":
    main()
