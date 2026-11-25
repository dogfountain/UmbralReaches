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


STEM_DB = {"bed_low": 0.0, "bed_mid": 0.0, "bed_high": 0.0, "tension": -1.0, "combat_lo": -1.0, "combat_hi": -1.0, "aftermath": 0.0, "rest": 0.0}


def mix_levels(st, levels, db_offset=0.0):
    """The suite's stems summed the way score_suites.gd plays them: each at STEM_DB + 20 log10(level) on top of its file level."""
    x = None
    for n, k in levels.items():
        if n in st and k > 0.0008:
            g = 10.0 ** ((STEM_DB.get(n, 0.0) + db_offset) / 20.0) * k
            x = st[n] * g if x is None else x + st[n] * g
    return x


def ladder_report(root, ids):
    """The level ladder as the director plays it (core/audio/score_director.gd): bed at the top of its 105 s breath and in its trough, bed with tension at
    full (bed x 0.4), combat (lo alone, lo + hi), the full stack, aftermath, rest (bed_low x .8, bed_mid x .5, rest); regions at -1 dB, bosses at -9 dB
    (boss_themes.gd DB) base alone and with high. Integrated LUFS of each sum."""
    for pid in ids:
        pj, st = load_piece(os.path.join(root, pid))
        if pj["role"] == "suite":
            bed = {"bed_low": 1.0, "bed_mid": 0.9, "bed_high": 1.0}
            trough = {k: v * 0.18 for k, v in bed.items()}
            combos = [("explore (breath top)", bed), ("explore (breath trough)", trough),
                      ("bed + tension", {"bed_low": 0.4, "bed_mid": 0.36, "bed_high": 0.4, "tension": 1.0}),
                      ("combat_lo", {"combat_lo": 1.0}), ("combat_lo + hi", {"combat_lo": 1.0, "combat_hi": 1.0}),
                      ("full stack", {"combat_lo": 1.0, "combat_hi": 1.0, "tension": 1.0}), ("aftermath", {"aftermath": 1.0}),
                      ("rest", {"bed_low": 0.42, "bed_mid": 0.4, "rest": 1.0})]
            out = []
            for name, lv in combos:
                x = mix_levels(st, lv)
                out.append("%s %.1f" % (name, dsp.lufs(x) if x is not None else -99))
            print("%-10s %s" % (pid, " | ".join(out)))
        elif pj["role"] == "boss":
            b = mix_levels(st, {"base": 1.0}, -9.0)
            h = mix_levels(st, {"base": 1.0, "high": 1.0}, -9.0)
            print("%-22s boss base %.1f | base + high %.1f (at the director's -9 dB)" % (pid, dsp.lufs(b), dsp.lufs(h)))
        elif pj["role"] == "region":
            x = mix_levels(st, {"main": 1.0}, -1.0)
            print("%-22s region %.1f" % (pid, dsp.lufs(x)))
        elif pj["role"] == "interior":
            k = 0.55 + 0.45 * 0.8
            print("%-22s interior (calm, breath .8) %.1f" % (pid, dsp.lufs(mix_levels(st, {"bed_low": k, "bed_mid": k * 0.9, "bed_high": k}))))
        else:
            print("%-22s stinger %.1f" % (pid, dsp.lufs(st["main"])))


def mudband(root, ids):
    """200-500 Hz share of the energy, per stem group: the build-up that makes a stack of busy stems muddy."""
    for pid in ids:
        pj, st = load_piece(os.path.join(root, pid))
        if pj["role"] == "suite":
            groups = {"explore": ["bed_low", "bed_mid", "bed_high"], "combat": ["combat_lo", "combat_hi"], "ALL": list(st)}
        elif pj["role"] == "boss":
            groups = {"base+high": ["base", "high"]}
        else:
            continue
        out = []
        for g, names in groups.items():
            x = sum(st[n] for n in names)
            m = x.mean(axis=1)
            sp = np.abs(np.fft.rfft(m)) ** 2
            fr = np.fft.rfftfreq(m.shape[0], 1.0 / dsp.SR)
            tot = sp[(fr >= 20)].sum()
            out.append("%s: 200-500Hz %.0f%%, 1-4kHz %.0f%%" % (g, 100 * sp[(fr >= 200) & (fr < 500)].sum() / tot, 100 * sp[(fr >= 1000) & (fr < 4000)].sum() / tot))
        print("%-22s %s" % (pid, " | ".join(out)))


def clash_report(ids):
    """Do the stems stack in key? For each stem combination the director can play, sample every beat and count the moments when two DIFFERENT stems sound
    pitches a semitone (or a major seventh) apart. The tension stem's minor second is its job and is reported apart from the rest."""
    from compose import ALL
    combos = {"bed": ["bed_low", "bed_mid", "bed_high"], "bed+tension": ["bed_low", "bed_mid", "bed_high", "tension"],
              "bed+combat": ["bed_low", "bed_mid", "bed_high", "combat_lo", "combat_hi"], "aftermath+rest": ["aftermath", "rest", "bed_low"],
              "combat+tension": ["combat_lo", "combat_hi", "tension"], "combat": ["combat_lo", "combat_hi"]}
    for pid in ids:
        p = ALL[pid]()
        if p.role != "suite":
            continue
        out = []
        for cname, stems in combos.items():
            bad = tot = 0
            for beat in range(0, int(p.beats), 1):
                by = {}
                for tr in p.tracks:
                    if tr.stem not in stems or tr.instrument in UNPITCHED or tr.instrument in ("sub",):
                        continue
                    for n in tr.notes:
                        if n[0] + 0.5 <= beat + 0.5 < n[0] + n[1] - 0.4 and n[3] >= 30:
                            by.setdefault(tr.stem, set()).add(n[2] + (12 if (n[4] or tr.art).partition("+")[0] == "harm" else 0))
                if len(by) < 2:
                    continue
                tot += 1
                names = list(by)
                hit = False
                for i in range(len(names)):
                    for j in range(i + 1, len(names)):
                        if "tension" in (names[i], names[j]):
                            continue
                        if any(abs(a_ - b_) in (1, 13) for a_ in by[names[i]] for b_ in by[names[j]]):
                            hit = True
                bad += hit
            out.append("%s %d%%" % (cname, int(100 * bad / max(tot, 1))))
        print("%-10s semitone clashes between stems: %s" % (pid, " | ".join(out)))


SUB_LIKE = {"sub", "air", "rumble"}


def _harm_runs(p, notes):
    """The harmony's stasis: bars whose pitch-class set (the pitched notes sounding for more than a beat of the bar) is the same as the bar before, in runs longer
    than 2 bars. -> (number of such runs, the longest run in bars)."""
    bpb = p.beats_per_bar
    sets = []
    for bar in range(p.bars):
        a, b = bar * bpb, (bar + 1) * bpb
        acc = {}
        for s0, s1, m, pitched in notes:
            if pitched and s0 < b and s1 > a:
                acc[m % 12] = acc.get(m % 12, 0.0) + min(s1, b) - max(s0, a, s0)      # a pitch class counts once it has sounded for a beat in the bar (short notes add up)
        sets.append(frozenset(pc for pc, d in acc.items() if d >= 1.0))
    runs, cur, longest, n = 0, 1, 1, 0
    for i in range(1, len(sets) + 1):
        if i < len(sets) and sets[i] == sets[i - 1] and sets[i]:
            cur += 1
        else:
            if cur > 2:
                n += 1
            longest = max(longest, cur)
            cur = 1
    return n, longest


def stasis_scan(ids, brief=False):
    """The 'single note for too long' scan (Luke, round 6), from the score data. For a stem or a combination of stems an EVENT is an onset of an
    unpitched instrument (a drum, a cymbal, a bell tree) or an onset after which the set of sounding pitches differs from what it was (a new note, a chord change,
    a melody note over a drone; a drone re-struck on the same pitches is no event). A STASIS is a gap between events longer than 4 s in explore music (beds,
    regions, interiors, tension, aftermath) or 2 s in combat and boss music. Prints per piece and combination: the number of stretches and the longest."""
    from compose import ALL
    for pid in ids:
        p = ALL[pid]()
        spb = 60.0 / p.bpm
        if p.role == "suite":
            combos = [("bed", ["bed_low", "bed_mid", "bed_high"], 4.0), ("bed_low", ["bed_low"], 4.0), ("bed_mid", ["bed_mid"], 4.0), ("bed_high", ["bed_high"], 4.0),
                      ("tension", ["tension"], 4.0), ("bed+tension", ["bed_low", "bed_mid", "bed_high", "tension"], 4.0), ("aftermath", ["aftermath"], 4.0),
                      ("combat_lo", ["combat_lo"], 2.0), ("combat_hi", ["combat_hi"], 2.0), ("combat", ["combat_lo", "combat_hi"], 2.0)]
        elif p.role == "boss":
            combos = [("base", ["base"], 2.0), ("high", ["high"], 2.0), ("base+high", ["base", "high"], 2.0)]
        else:
            combos = [("all", list(p.stems), 4.0)]
        out = []
        for cname, stems, thr in combos:
            ons = []          # (beat, pitched?, midi)
            notes = []
            for tr in p.tracks:
                if tr.stem not in stems or tr.instrument in SUB_LIKE:
                    continue
                pitched = tr.instrument not in UNPITCHED
                for n in tr.notes:
                    if n[3] < 28:
                        continue
                    m = n[2] + (12 if (n[4] or tr.art).partition("+")[0] == "harm" else 0)
                    notes.append((n[0], n[0] + n[1], m, pitched))
            if not notes:
                continue
            notes.sort()
            events = [] if p.loop else [0.0]
            prev = None
            for b0, b1, m, pitched in notes:
                if not pitched:
                    events.append(b0)
                    continue
                state = frozenset(x[2] for x in notes if x[3] and x[0] <= b0 + 1e-6 < x[1] - 0.05)
                if state != prev:
                    events.append(b0)
                    prev = state
            if p.loop and events:
                events.append(events[0] + p.beats)            # a loop is a circle: the stretch across the seam counts
            else:
                events.append(p.beats)
            events = sorted(set(events))
            gaps = [(events[i + 1] - events[i]) * spb for i in range(len(events) - 1)]
            bad = [g for g in gaps if g > thr]
            hs = _harm_runs(p, notes)
            out.append("%s %d/%.0fs H%d/%.0fs" % (cname, len(bad), max(gaps), hs[0], hs[1] * p.bar_sec))
        print("%-22s %s" % (pid, " | ".join(out)))


FAMILY = {"strings": ("violin", "viola", "cello", "bass_ens", "harp"), "brass": ("horn", "trombone", "tuba", "trumpet"), "winds": ("flute", "oboe", "bassoon", "clarinet", "bass_clar", "alto_flute"),
          "bells": ("tubular", "glock", "celesta", "wine_glass"), "choir": ("choir", "voice"), "organ": ("organ",), "synth": ("sub", "air")}


def _features(p, root=None):
    spb = 60.0 / p.bpm
    fam = {k: 0.0 for k in FAMILY}
    fam["perc"] = 0.0
    onsets = 0
    for t in p.tracks:
        d = sum(n[1] for n in t.notes) * spb
        onsets += len(t.notes)
        placed = False
        for k, names in FAMILY.items():
            if any(t.instrument.startswith(n) for n in names):
                fam[k] += d
                placed = True
                break
        if not placed:
            fam["perc"] += sum(min(n[1], 1.0) for n in t.notes) * spb
    tot = max(sum(fam.values()), 1e-9)
    theme = (p.meta.get("tune") or (p.meta.get("motifs") or {}).get("a") or [])
    degs = [tok[0] for tok in theme if tok[0] is not None]
    ivs = tuple(b - a for a, b in zip(degs, degs[1:]))
    rhy = tuple(round(tok[1] / max(theme[0][1], 0.5), 1) for tok in theme)
    vec = {"bpm": p.bpm, "bpb": p.beats_per_bar, "fam": {k: v / tot for k, v in fam.items()}, "ivs": set(zip(ivs, ivs[1:])) | set((i,) for i in ivs), "rhy": set(rhy),
           "dens": onsets / max(p.seconds, 1.0)}
    if root:
        try:
            pj, st = load_piece(os.path.join(root, p.id))
            x = sum(st.values())
            b, cen = band_shares(x)
            vec["spec"] = b[:5]
        except Exception:
            pass
    return vec


def _dist(a, b):
    import math
    d = abs(math.log2(a["bpm"] / b["bpm"])) * 1.0
    d += 0.0 if a["bpb"] == b["bpb"] else 0.5
    ja = len(a["ivs"] & b["ivs"]) / max(len(a["ivs"] | b["ivs"]), 1)
    d += 1.0 - ja
    jr = len(a["rhy"] & b["rhy"]) / max(len(a["rhy"] | b["rhy"]), 1)
    d += 0.5 * (1.0 - jr)
    d += sum(abs(a["fam"][k] - b["fam"][k]) for k in a["fam"])
    d += 0.3 * abs(math.log2(max(a["dens"], 0.1) / max(b["dens"], 0.1)))
    if "spec" in a and "spec" in b:
        d += 2.0 * sum(abs(x - y) for x, y in zip(a["spec"], b["spec"]))
    return d


def distinct_report(root, ids, threshold=1.0):
    """Round 8 ('not the same slop'): a per-piece fingerprint (tempo, meter, theme contour and rhythm, instrument-family shares, onset density, spectral band shares of the
    rendered audio) and the distance of every piece from its nearest neighbour. A distance under `threshold` marks a near-duplicate."""
    from compose import ALL
    feats = {}
    for pid in ids:
        feats[pid] = _features(ALL[pid](), root)
    print("%-22s %6s %4s  %-34s %-6s nearest (distance)" % ("piece", "bpm", "bpb", "instrument shares (str/brass/wind/bell/perc)", "dens"))
    worst = (9e9, "", "")
    for pid, f in feats.items():
        near = min(((_dist(f, g), q) for q, g in feats.items() if q != pid))
        fam = f["fam"]
        print("%-22s %6.0f %4d  %2.0f/%2.0f/%2.0f/%2.0f/%2.0f%s %6.1f %s (%.2f)" % (pid, f["bpm"], f["bpb"], 100 * fam["strings"], 100 * fam["brass"], 100 * fam["winds"], 100 * fam["bells"],
              100 * fam["perc"], " " * 12, f["dens"], near[1], near[0]))
        if near[0] < worst[0]:
            worst = (near[0], pid, near[1])
    print("closest pair: %s and %s, distance %.2f (%s)" % (worst[1], worst[2], worst[0], "NEAR-DUPLICATE" if worst[0] < threshold else "distinct"))


def usage_report(ids):
    """Round 8 (Luke: 'why is the whole score an organ?'): how much of each piece is organ and how much is the synthesised choir, as a share of its sounding time
    (note-seconds of pitched notes) and the track names. org = organ, pad = choir pads (sustained), chant = choir syllables, voice = the synth solo voice."""
    from compose import ALL
    for pid in ids:
        p = ALL[pid]()
        spb = 60.0 / p.bpm
        tot = {"org": 0.0, "pad": 0.0, "chant": 0.0, "voice": 0.0, "all": 0.0}
        for t in p.tracks:
            if t.instrument in UNPITCHED:
                continue
            d = sum(n[1] for n in t.notes) * spb
            tot["all"] += d
            if t.instrument.startswith("organ"):
                tot["org"] += d
            elif t.instrument.startswith("choir_chant"):
                tot["chant"] += d
            elif t.instrument.startswith("choir"):
                tot["pad"] += d
            elif t.instrument == "voice_solo":
                tot["voice"] += d
        a = max(tot["all"], 1e-9)
        print("%-22s organ %4.1f%% | choir pad %4.1f%% | chant %4.1f%% | solo voice %4.1f%%" % (pid, 100 * tot["org"] / a, 100 * tot["pad"] / a, 100 * tot["chant"] / a, 100 * tot["voice"] / a))


def _sustain_windows(x, win=1.5, hop=0.5, flux_thr=None):
    """Round 9: the organ-like share of a stem. The stem is cut in windows of `win` s every `hop` s; a window is organ-like when it is a held sound: no new onset
    (the loudness never gains more than SUSTAIN_FLUX dB within 40 ms) and a steady level (its 50 ms loudness stays within
    `STEADY_DB` of itself). -> (organ-like share by energy, share by time, number of windows, energy-weighted). Silent windows (more than 50 dB under the loudest) are left out."""
    mono = x.mean(axis=1).astype(np.float32)
    n_fft, hop_s = 2048, 480
    nfr = 1 + (mono.shape[0] - n_fft) // hop_s
    if nfr < 40:
        return 0.0, 0.0, 0
    idx = np.arange(n_fft)[None, :] + hop_s * np.arange(nfr)[:, None]
    rms = np.sqrt(np.mean(mono[idx] ** 2, axis=1) + 1e-12)
    db = 20 * np.log10(rms)
    rise = np.concatenate([np.zeros(4), db[4:] - db[:-4]])           # the loudness gained over 40 ms: a new note or strike
    flux = rise
    fps = dsp.SR / hop_s
    w, h = int(win * fps), int(hop * fps)
    top = db.max()
    e_org = e_all = t_org = t_all = 0.0
    for i in range(0, nfr - w, h):
        seg_db = db[i:i + w]
        e = float(np.mean(rms[i:i + w] ** 2))
        if seg_db.mean() < top - 50:
            continue
        onset = float(np.max(flux[i:i + w])) > SUSTAIN_FLUX
        steady = float(np.percentile(seg_db, 95) - np.percentile(seg_db, 5)) <= STEADY_DB
        e_all += e
        t_all += 1
        if steady and not onset:
            e_org += e
            t_org += 1
    return (e_org / max(e_all, 1e-20), t_org / max(t_all, 1), int(t_all))


SUSTAIN_FLUX = 2.0
STEADY_DB = 3.0


def sustain_report(root, ids):
    """Per piece and stem: the organ-like sustain share (held, steady, no new onsets) by energy; the piece figure is the stem figures averaged by stem length."""
    allw = []
    for pid in ids:
        pj, st = load_piece(os.path.join(root, pid))
        parts, tot = [], 0.0
        for n, x in sorted(st.items()):
            e, t, nw = _sustain_windows(x)
            parts.append("%s %d%%" % (n, round(100 * e)))
            tot += e
        mean = tot / max(len(st), 1)
        allw.append(mean)
        print("%-22s sustain %3d%% | %s" % (pid, round(100 * mean), " ".join(parts)))
    print("score mean sustain share %d%%  (pieces over 35%%: %s)" % (round(100 * sum(allw) / max(len(allw), 1)), sum(1 for v in allw if v > 0.35)))


def organ_report(ids):
    """Round 9: real organ (organ tracks) as a share of playing time: for each stem the fraction of its length with an organ note sounding (the union of the
    organ notes' intervals), per piece the mean over its stems, and for the whole score the mean over every stem-second. The target is about 30%."""
    from compose import ALL
    tot_s = tot_o = 0.0
    for pid in ids:
        p = ALL[pid]()
        spb = 60.0 / p.bpm
        L = p.bars * p.beats_per_bar
        per = []
        for sn in p.stems:
            iv = sorted((n[0], n[0] + n[1]) for t in p.tracks if t.stem == sn and t.instrument.startswith("organ") for n in t.notes)
            cov, end = 0.0, 0.0
            for a, b in iv:
                a = max(a, end)
                if b > a:
                    cov += b - a
                    end = b
            per.append(min(cov / max(L, 1e-9), 1.0))
        sec = p.bars * p.beats_per_bar * spb
        tot_s += sec * len(per)
        tot_o += sec * sum(per)
        print("%-22s organ %3d%% of its stems' time | %s" % (pid, round(100 * sum(per) / max(len(per), 1)), " ".join("%s %d%%" % (sn, round(100 * v)) for sn, v in zip(p.stems, per) if v > 0.005)))
    print("WHOLE SCORE organ share by stem-seconds: %.1f%%" % (100 * tot_o / max(tot_s, 1e-9)))


def seam_report(root, ids):
    """The seam test on every looping stem: flags a sample step more than 3x the local median step or a level step more than 1.5 dB over the 90th percentile of normal steps."""
    bad = 0
    for pid in ids:
        pj, st = load_piece(os.path.join(root, pid))
        if not pj.get("loop", True):
            continue
        for n, x in sorted(st.items()):
            mid = np.roll(x.mean(axis=1), x.shape[0] // 2)[x.shape[0] // 2 - 4800:x.shape[0] // 2 + 4800]
            if float(np.abs(mid).max()) < 3e-4:          # silent at the seam (under -70 dBFS): the codec's noise floor decides the ratio, nothing to hear
                continue
            step, lvl, norm = seam(x)
            flag = step > 3.0 or lvl > norm + 1.5
            bad += flag
            if flag:
                print("%-22s %-10s SEAM  step x%.1f  level %.1f dB (normal %.1f)" % (pid, n, step, lvl, norm))
    print("seam check: %d stems flagged" % bad)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("args", nargs="*")
    ap.add_argument("--notes", action="store_true")
    ap.add_argument("--spec")
    ap.add_argument("--curve", action="store_true")
    ap.add_argument("--voicing", action="store_true")
    ap.add_argument("--lowband", action="store_true")
    ap.add_argument("--ladder", action="store_true")
    ap.add_argument("--mud", action="store_true")
    ap.add_argument("--clash", action="store_true")
    ap.add_argument("--stasis", action="store_true")
    ap.add_argument("--usage", action="store_true")
    ap.add_argument("--distinct", action="store_true")
    ap.add_argument("--sustain", action="store_true")
    ap.add_argument("--organ", action="store_true")
    ap.add_argument("--seam", action="store_true")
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
    if a.distinct:
        distinct_report(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.sustain:
        sustain_report(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.organ:
        organ_report([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.seam:
        seam_report(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.usage:
        usage_report([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.stasis:
        stasis_scan([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.clash:
        clash_report([os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.ladder:
        ladder_report(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
    if a.mud:
        mudband(os.path.dirname(dirs[0].rstrip("/")), [os.path.basename(d.rstrip("/")) for d in dirs])
        return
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
