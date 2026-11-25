#!/usr/bin/env python3
"""An in-game-level demo of the score: no per-excerpt loudness normalisation. The stems are mixed the way the game plays them
(core/audio/score_director.gd + score_suites.gd + boss_themes.gd, simulated here), each at its mastered file level plus the director's own offsets,
and ONE constant gain sets how loud the whole demo is, so quiet sounds quiet and busy sounds busy as in play.

  demo.py --music art/audio/music --out OUT.mp3 [--region region_thornwood] [--boss boss_r37_hierarch] [--top -14]

One Hearthward night: explore (the bed breathing) -> a foe approaches (tension) -> combat (heat rising) -> the foe falls (the victory stinger,
aftermath) -> a lit fire (rest); then a region's piece, then a boss theme with its second phase. --top sets the short-term LUFS of the loudest
part of the night (the same gain applies to everything)."""
import argparse, json, math, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402

import dsp  # noqa: E402
from analyze import STEM_DB, load_piece  # noqa: E402

SR = dsp.SR
DT = 0.1


def smoothstep(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def move(cur, goal, step):
    return cur + max(-step, min(step, goal - cur))


def simulate_night(length, script):
    """script(t) -> dict(near=metres, fight=bool, heat=0..1, restful=bool, after=bool). Returns per-step stem levels {stem: [k...]} (the director's math)."""
    n = int(length / DT)
    lv = {k: np.zeros(n) for k in STEM_DB}
    tension = combat = hot = aftermath = rest = 0.0
    clock = 26.0
    for i in range(n):
        t = i * DT
        s = script(t)
        clock += DT
        tens_t = min(max((45.0 - s["near"]) / (45.0 - 14.0), 0.0), 1.0)
        fight, restful = s["fight"], s["restful"]
        tension = move(tension, 0.0 if (restful or fight) else tens_t, DT / (2.5 if tens_t > tension else 5.0))
        combat = move(combat, 1.0 if fight else 0.0, DT / (1.0 if fight else 5.0))
        hot = move(hot, s["heat"] if fight else 0.0, DT / 2.0)
        aftermath = move(aftermath, 1.0 if (s["after"] and not fight) else 0.0, DT / 3.0)
        rest = move(rest, 1.0 if restful else 0.0, DT / 4.0)
        bed = (1.0 - combat) * (1.0 - tension * 0.6) * (1.0 - aftermath)
        breath = 0.18 + 0.82 * smoothstep(-0.25, 0.55, math.sin(clock * 2 * math.pi / 105.0))
        explore = bed * (1.0 + rest * 0.4)
        k_bed = explore * breath
        lv["bed_low"][i] = max(k_bed, rest * 0.8)
        lv["bed_mid"][i] = max(k_bed * 0.9, rest * 0.5)
        lv["bed_high"][i] = k_bed * (1.0 - rest * 0.6)
        lv["tension"][i] = tension
        lv["combat_lo"][i] = combat
        lv["combat_hi"][i] = hot * combat
        lv["aftermath"][i] = aftermath
        lv["rest"][i] = rest
    return lv


def slewed_gain(k, db_offset, n_samples):
    """Linear level steps -> a gain curve per sample: dB with the stem's offset, slew-limited at 30 dB/s like score_suites.gd, interpolated."""
    db = np.full(k.shape, -80.0)
    cur = -80.0
    for i, v in enumerate(k):
        goal = db_offset + 20 * math.log10(v) if v > 0.0008 else -80.0
        cur = move(cur, goal, 30.0 * DT)
        db[i] = cur
    xs = np.arange(len(k)) * DT * SR
    g = 10.0 ** (np.interp(np.arange(n_samples), xs, db) / 20.0)
    g[np.interp(np.arange(n_samples), xs, db) <= -79.0] = 0.0
    return g.astype(np.float32)


def tile(x, n):
    reps = int(math.ceil(n / x.shape[0]))
    return np.tile(x, (reps, 1))[:n]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--music", default=os.path.join(HERE, "..", "..", "art", "audio", "music"))
    ap.add_argument("--out", required=True)
    ap.add_argument("--region", default="region_thornwood")
    ap.add_argument("--boss", default="boss_r37_hierarch")
    ap.add_argument("--top", type=float, default=-14.0)
    ap.add_argument("--region-secs", type=float, default=50.0)
    ap.add_argument("--boss-secs", type=float, default=60.0)
    ap.add_argument("--interior", default="")
    ap.add_argument("--interior-secs", type=float, default=60.0)
    a = ap.parse_args()
    L = 150.0

    def script(t):
        near = 99.0 if t < 28 else (99.0 - (t - 28) * 85.0 / 22.0 if t < 50 else (12.0 if t < 82 else 999.0))
        fight = 54 <= t < 82
        heat = min(max((t - 54) / 14.0, 0.0), 1.0)
        return {"near": near, "fight": fight, "heat": heat, "restful": t >= 112, "after": 82 <= t < 104}
    lv = simulate_night(L, script)
    pj, st = load_piece(os.path.join(a.music, "hearthward"))
    n = int(L * SR)
    night = np.zeros((n, 2), dtype=np.float32)
    for stem, k in lv.items():
        night += tile(st[stem], n) * slewed_gain(k, STEM_DB[stem], n)[:, None]
    vic = load_piece(os.path.join(a.music, "stinger_victory"))[1]["main"]
    t0 = int(82 * SR)
    night[t0:t0 + vic.shape[0]] += vic[:max(0, n - t0)]                      # the stinger plays over the aftermath, at its file level

    def window(pid, secs, db, at=None):
        p, s = load_piece(os.path.join(a.music, pid))
        x = s["main"]
        blk = int(3 * SR)
        e = [float(np.mean(x[i:i + blk] ** 2)) for i in range(0, max(1, x.shape[0] - blk), blk // 2)]
        k = max(1, int(secs / 1.5) - 1)
        start = int(np.argmax(np.convolve(e, np.ones(k), mode="valid")) * 1.5 * SR) if at is None else int(at * SR)
        y = x[start:start + int(secs * SR)].copy()
        f = min(int(6 * SR), y.shape[0] // 3)
        y[:f] *= np.linspace(0, 1, f, dtype=np.float32)[:, None]
        y[-f:] *= np.linspace(1, 0, f, dtype=np.float32)[:, None]
        return y * 10.0 ** (db / 20.0)

    region = window(a.region, a.region_secs, -1.0)
    bp, bs = load_piece(os.path.join(a.music, a.boss))
    bn = int(a.boss_secs * SR)
    base = tile(bs["base"], bn)
    high = tile(bs["high"], bn)
    hk = np.clip((np.arange(bn) / SR - 20.0) / 3.0, 0.0, 1.0)[:, None].astype(np.float32)              # phase 2 at 20 s: the high stem comes in over 3 s
    fade = np.clip(np.arange(bn) / SR / 4.0, 0, 1)[:, None].astype(np.float32)
    boss = (base + high * hk) * fade * 10.0 ** (-9.0 / 20.0)
    gap = np.zeros((int(2.0 * SR), 2), dtype=np.float32)
    sections = [("Hearthward night: explore, tension, combat, aftermath, rest (director levels)", night), ("A region's piece: %s (-1 dB, the explore bed muted)" % a.region, region),
                ("Boss theme: %s (-9 dB, phase 2 at +20 s)" % a.boss, boss)]
    if a.interior:                                               # an interior piece at the director's level (calm: breath 0.8, three stems)
        ist = load_piece(os.path.join(a.music, a.interior))[1]
        ni = int(a.interior_secs * SR)
        kin = 0.9 * (0.55 + 0.45 * 0.8)
        fi = np.clip(np.arange(ni) / SR / 3.0, 0, 1)[:, None].astype(np.float32)
        room = sum(tile(ist[k], ni) * g for k, g in (("bed_low", kin), ("bed_mid", kin * 0.9), ("bed_high", kin))) * fi
        sections.insert(2, ("An interior: %s (calm, the room's three stems)" % a.interior, room.astype(np.float32)))
    full = np.concatenate([np.concatenate([s, gap]) for _, s in sections])
    # one constant gain: the loudest 3 s of the whole demo sits at --top LUFS short-term
    blk = int(3 * SR)
    peak_st = max(dsp.lufs(full[i:i + blk]) for i in range(0, full.shape[0] - blk, blk))
    g = 10.0 ** ((a.top - peak_st) / 20.0)
    full = full * g
    lim = np.minimum(1.0, 0.89 / np.maximum(np.abs(full).max(axis=1), 1e-9))
    if lim.min() < 1.0:
        print("note: limiter engaged, min gain %.2f" % lim.min())
        full = full * lim[:, None]
    # report short-term LUFS by 10 s stretch
    t = 0.0
    marks = []
    for title, s in sections:
        marks.append((t, title))
        t += (s.shape[0] + gap.shape[0]) / SR
    print("constant gain %.1f dB; loudest 3 s = %.1f LUFS" % (20 * math.log10(g), a.top))
    for i in range(0, int(full.shape[0] / SR), 10):
        seg = full[i * SR:(i + 10) * SR]
        if seg.shape[0] > SR:
            print("%4d s  %6.1f LUFS" % (i, dsp.lufs(seg)))
    with tempfile.TemporaryDirectory() as td:
        wav = os.path.join(td, "d.wav")
        dsp.write_wav(wav, full, SR, 16)
        meta = os.path.join(td, "m.txt")
        with open(meta, "w") as f:
            f.write(";FFMETADATA1\ntitle=Umbral Reaches in-game demo\n")
            for i, (s0, title) in enumerate(marks):
                s1 = marks[i + 1][0] if i + 1 < len(marks) else t
                f.write("[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\ntitle=%s\n" % (s0 * 1000, s1 * 1000, title))
            for s0, lab in ((0, "explore"), (28, "a foe approaches: tension"), (54, "combat, heat rising"), (82, "the foe falls: victory stinger, aftermath"), (112, "a lit fire: rest")):
                pass
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-i", meta, "-map_metadata", "1", "-c:a", "libmp3lame", "-b:a", "256k", a.out], check=True)
    with open(os.path.splitext(a.out)[0] + "_tracklist.txt", "w") as f:
        f.write("In-game-level demo (one constant gain; nothing normalised per excerpt)\n\n")
        for s0, title in marks:
            f.write("%d:%02d  %s\n" % (s0 // 60, s0 % 60, title))
        f.write("\nInside the Hearthward night: 0:00 explore (bed breathing), 0:28 a foe approaches (tension), 0:54 combat with the heat rising, 1:22 the foe falls "
                "(victory stinger, aftermath), 1:52 a lit fire (rest).\n")
    print("wrote", a.out)


if __name__ == "__main__":
    main()
