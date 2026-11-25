#!/usr/bin/env python3
"""Listening proxies for rendered music (nobody here can hear it): loudness, where the energy sits, clipping, loop seams.

  analyze.py [DIR] [ids...] [--notes] [--spec OUTDIR] [--curve]
DIR holds <piece>/<stem>.ogg + piece.json (default art/audio/music). Per stem it prints:
  LUFS (integrated), short-term (3 s) min..max, true-ish peak dBFS, band shares of the energy (sub <60 Hz, bass 60-250, low-mid 250-1k, mid 1-4k,
  high >4k), spectral centroid, and for looping pieces the SEAM test: the stem is rotated by half its length so its loop point sits in the
  middle, then the sample step and the level step across it are compared with the same steps elsewhere (a clean loop reads ~1x and ~0 dB).
Per piece: the sum of every stem (the director's worst case): peak and any clipped samples.
--notes  the score's range report per track: instrument, lowest/highest note, note count, velocity range (what the arrangement really uses).
--spec   a spectrogram PNG per stem (ffmpeg showspectrumpic) into OUTDIR.
--curve  a sparkline of the reference mix's short-term loudness over the piece."""
import argparse, json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402

import dsp  # noqa: E402

BANDS = ((28, 60), (60, 250), (250, 1000), (1000, 4000), (4000, 24000))
NAMES = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


def midname(m):
    return "%s%d" % (["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"][m % 12], m // 12 - 1)


def band_shares(x):
    m = x.mean(axis=1)
    n = min(m.shape[0], 1 << 21)
    sp = np.abs(np.fft.rfft(m[:n] * np.hanning(n))) ** 2
    fr = np.fft.rfftfreq(n, 1.0 / dsp.SR)
    tot = max(sp.sum(), 1e-20)
    shares = [float(sp[(fr >= a) & (fr < b)].sum() / tot) for a, b in BANDS]
    return shares + [float(sp[fr < 28].sum() / tot)], float((sp * fr).sum() / tot)


def short_term(x, win=3.0):
    n = int(win * dsp.SR)
    out = []
    for i in range(0, max(1, x.shape[0] - n // 2), n // 2):
        seg = x[i:i + n]
        if seg.shape[0] < n // 2:
            break
        out.append(dsp.lufs(seg))
    return np.array(out)


def seam(x):
    """(sample-step ratio, level step dB, low-band level step dB) at the loop point: the stem rotated by half its length."""
    n = x.shape[0]
    y = np.roll(x, n // 2, axis=0)
    m = n // 2
    mono = y.mean(axis=1)
    d = np.abs(np.diff(mono))
    near = d[m - 2400:m + 2400]
    ref = np.median(d[max(0, m - 48000 * 3):m + 48000 * 3]) + 1e-9
    step = float(max(d[m - 2:m + 1].max(), 1e-9) / ref)
    w = int(0.05 * dsp.SR)

    def rms(a):
        return 20 * np.log10(max(float(np.sqrt(np.mean(a ** 2))), 1e-7))
    lvl = abs(rms(mono[m:m + w]) - rms(mono[m - w:m]))
    # the same level step measured at 20 other places: how big is a normal 50 ms step here?
    rng = np.random.default_rng(1)
    others = [abs(rms(mono[p:p + w]) - rms(mono[p - w:p])) for p in rng.integers(w * 3, n - w * 3, 40) if abs(p - m) > w * 4]
    cum = np.cumsum(np.pad(mono, (w, 0)) ** 2)
    return step, lvl, float(np.percentile(others, 90)) if others else 0.0


def load_piece(d):
    pj = json.load(open(os.path.join(d, "piece.json")))
    stems = {}
    for n, f in pj["files"].items():
        a, sr = dsp.read_wav(os.path.join(d, f))
        stems[n] = dsp.to_stereo(a)
    return pj, stems


def spark(v, lo=-45.0, hi=-18.0):
    chars = " .:-=+*#%@"
    return "".join(chars[int(np.clip((x - lo) / (hi - lo), 0, 0.999) * len(chars))] for x in v)


def report(d, curve=False, spec=None):
    pj, stems = load_piece(d)
    print("== %s  %s %s  %.0f bpm  %d bars  %.1fs  %s" % (pj["id"], pj["key"], pj["mode"], pj["bpm"], pj["bars"], pj["seconds"], "loop" if pj["loop"] else "once"))
    mix = None
    ref = None
    for n, x in stems.items():
        b, cen = band_shares(x)
        st = short_term(x)
        pk = 20 * np.log10(max(float(np.abs(x).max()), 1e-9))
        line = "  %-10s LUFS %6.1f  st %6.1f..%6.1f  peak %5.1f  sub %2.0f%% bass %2.0f%% lomid %2.0f%% mid %2.0f%% hi %2.0f%% infra<28Hz %.1f%%  cen %5.0f Hz" % (
            n, dsp.lufs(x), st.min() if st.size else -99, st.max() if st.size else -99, pk, *(100 * v for v in b), cen)
        if pj["loop"]:
            s1, s2, s3 = seam(x)
            line += "  seam step %.1fx level %.1f dB (normal p90 %.1f)" % (s1, s2, s3)
        print(line)
        mix = x.copy() if mix is None else mix + x
        if spec:
            os.makedirs(spec, exist_ok=True)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(d, pj["files"][n]), "-lavfi", "showspectrumpic=s=1200x400:legend=0:scale=log:fscale=log:color=intensity",
                            os.path.join(spec, "%s_%s.png" % (pj["id"], n))])
    pk = float(np.abs(mix).max())
    print("  ALL STEMS  peak %.1f dBFS  clipped samples %d  LUFS %.1f" % (20 * np.log10(max(pk, 1e-9)), int((np.abs(mix) >= 1.0).sum()), dsp.lufs(mix)))
    if curve:
        refn = [n for n in stems if pj["stems"].get(n) in ("bed", "region", "base", "stinger")] or list(stems)
        rm = sum(stems[n] for n in refn)
        print("  loudness curve (3 s):", spark(short_term(rm)))


def notes_report(ids):
    from compose import ALL
    for pid in ids:
        p = ALL[pid]()
        print("== %s  %s %s  %.0f bpm  %d bars" % (pid, p.key, p.mode, p.bpm, p.bars))
        by = {}
        for t in p.tracks:
            by.setdefault(t.stem, []).append(t)
        for stem, trs in by.items():
            print("  [%s]" % stem)
            for t in trs:
                if not t.notes:
                    continue
                ms = [n[2] for n in t.notes]
                vs = [n[3] for n in t.notes]
                print("    %-24s %-13s %4d notes  %s..%s  vel %d-%d  %+.0f dB" % (t.name[:24], t.instrument, len(ms), midname(min(ms)), midname(max(ms)), min(vs), max(vs), t.gain_db))


UNPITCHED = {"taiko", "war_drum", "tom_lo", "tom_hi", "gong_deep", "anvil", "brake_drum", "rumble", "cymbal_swell", "cymbal_hit", "gong_scrape", "snare",
             "bass_drum", "tamtam", "clock_tick", "timpani", "air"}


def voicing_report(ids, every=4):
    """What actually sounds together: for each `every` bars, the pitched notes held across the first beat of that bar, lowest to highest, by stem."""
    from compose import ALL
    for pid in ids:
        p = ALL[pid]()
        print("== %s  %s %s" % (pid, p.key, p.mode))
        for bar in range(0, p.bars, every):
            t = (bar * p.beats_per_bar) + 2.5
            by = {}
            for tr in p.tracks:
                if tr.instrument in UNPITCHED or not (tr.stem.startswith("bed_") or tr.stem in ("main", "base")):
                    continue
                for n in tr.notes:
                    if n[0] <= t < n[0] + n[1] - 0.01:
                        m = n[2] + (12 if (n[4] or tr.art).partition("+")[0] == "harm" else 0)
                        by.setdefault(tr.stem, set()).add(m)
            allm = sorted(set().union(*by.values())) if by else []
            print("  bar %2d  %s" % (bar, " ".join(midname(m) for m in allm)))


def lowband(x, cut=120.0):
    """(level dBFS of the signal below `cut` Hz, level dBFS of everything, 30-60 Hz level): the low end as it is actually in the file."""
    m = x.mean(axis=1)
    n = m.shape[0]
    sp = np.fft.rfft(m)
    fr = np.fft.rfftfreq(n, 1.0 / dsp.SR)

    def lvl(mask):
        e = float((np.abs(sp[mask]) ** 2).sum()) * 2.0 / (n * n)      # Parseval: mean square of the band
        return 10 * np.log10(max(e, 1e-14))
    return lvl((fr >= 20) & (fr < cut)), lvl(fr >= 0), lvl((fr >= 30) & (fr < 60))


def lowband_report(root, ids):
    """Per piece: the summed mix of its explore stems / tension / combat / every stem: low-band level, and its share of the whole, in dB."""
    for pid in ids:
        pj, st = load_piece(os.path.join(root, pid))
        groups = {}
        if pj["role"] == "suite":
            groups = {"explore": ["bed_low", "bed_mid", "bed_high"], "tension": ["tension"], "combat": ["combat_lo", "combat_hi"], "ALL": list(st)}
        elif pj["role"] == "boss":
            groups = {"base": ["base"], "base+high": ["base", "high"]}
        else:
            groups = {"main": list(st)}
        out = []
        for g, names in groups.items():
            x = sum(st[n] for n in names if n in st)
            lo, tot, sub = lowband(x)
            out.append("%s: <120Hz %.1f dBFS (%.1f dB under total), 30-60Hz %.1f" % (g, lo, tot - lo, sub))
        print("%-22s %s" % (pid, " | ".join(out)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("args", nargs="*")
    ap.add_argument("--notes", action="store_true")
    ap.add_argument("--spec")
    ap.add_argument("--curve", action="store_true")
    ap.add_argument("--voicing", action="store_true")
    ap.add_argument("--lowband", action="store_true")
    a = ap.parse_args()
    root = os.path.join(HERE, "..", "..", "art", "audio", "music")
    if a.args and os.path.isdir(a.args[0]) and os.path.exists(os.path.join(a.args[0], "piece.json")):
        dirs = [a.args[0]]
    else:
        if a.args and os.path.isdir(a.args[0]):
            root, ids = a.args[0], a.args[1:]
        else:
            ids = a.args
        ids = ids or sorted(x for x in os.listdir(root) if os.path.exists(os.path.join(root, x, "piece.json")))
        dirs = [os.path.join(root, i) for i in ids]
    if a.lowband:
        lowband_report(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.voicing:
        voicing_report([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.notes:
        notes_report([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    for d in dirs:
        report(d, a.curve, a.spec)


if __name__ == "__main__":
    main()
