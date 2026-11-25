#!/usr/bin/env python3
"""A listening suite: one MP3 of the whole score, a ~40 s excerpt of every piece, each at the same loudness (-16 LUFS), with fades and a tracklist
(chapters in the MP3 and a .txt beside it).

  suite.py --music art/audio/music --out OUT.mp3                         every piece in the game's order
  suite.py --music art/audio/music --out OUT.mp3 --ab BEFORE_DIR AFTER_DIR [ids...]
                                                                         before/after pairs: for each id the old render then the new one (a click
                                                                         before the first, two before the second)

What an excerpt is: a suite  = the explore bed, then tension, then the war (combat_lo + combat_hi), then the rest/aftermath stem; a region =
its loudest 40 s; a boss = the base stem, then base + high; a stinger = the whole stinger and its tail."""
import argparse, json, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np  # noqa: E402

import dsp  # noqa: E402
import master  # noqa: E402

SR = dsp.SR
ORDER = ["hearthward", "peal", "aurel", "ending", "region_thornwood", "region_fen", "region_moor", "region_downs", "region_rift", "region_ossuary",
         "region_heights", "region_salt", "boss_thornwarden", "boss_bone_abbot", "boss_ascended_warden", "boss_r37_anchoress", "boss_r37_hierarch",
         "stinger_discovery", "stinger_quest", "stinger_act", "stinger_victory", "stinger_defeat"]
TITLES = {"hearthward": "Hearthward (act 1 suite)", "peal": "The Peal (act 2 suite)", "aurel": "Aurel's Wrong Turn (act 3 suite)", "ending": "The Door Is Shut (ending suite)",
          "region_thornwood": "Region: Thornwood", "region_fen": "Region: The Fen", "region_moor": "Region: The Moor", "region_downs": "Region: The Downs",
          "region_rift": "Region: The Ashen Rift", "region_ossuary": "Region: The Ossuary", "region_heights": "Region: The Heights", "region_salt": "Region: The Salt Flats",
          "boss_thornwarden": "Boss: Thornwarden", "boss_bone_abbot": "Boss: The Bone Abbot", "boss_ascended_warden": "Boss: The Ascended Warden",
          "boss_r37_anchoress": "Boss: The Anchoress", "boss_r37_hierarch": "Boss: The Hierarch", "stinger_discovery": "Stinger: Discovery", "stinger_quest": "Stinger: Quest",
          "stinger_act": "Stinger: New Act", "stinger_victory": "Stinger: Victory", "stinger_defeat": "Stinger: Defeat"}


def load(d, pid):
    pj = json.load(open(os.path.join(d, pid, "piece.json")))
    st = {}
    for n, f in pj["files"].items():
        a, _ = dsp.read_wav(os.path.join(d, pid, f))
        st[n] = dsp.to_stereo(a)
    return pj, st


def seg(x, a, b):
    return x[int(a * SR):int(b * SR)]


def xfade(parts, fade=1.5):
    """Join arrays with an equal-power crossfade of `fade` seconds."""
    out = parts[0]
    n = int(fade * SR)
    for p in parts[1:]:
        n2 = min(n, out.shape[0], p.shape[0])
        t = np.linspace(0, np.pi / 2, n2, dtype=np.float32)[:, None]
        mid = out[-n2:] * np.cos(t) + p[:n2] * np.sin(t)
        out = np.concatenate([out[:-n2], mid, p[n2:]])
    return out


def loud_window(x, length):
    """Start (s) of the loudest `length` seconds, by 3 s short-term blocks."""
    blk = int(3 * SR)
    e = np.array([float(np.mean(x[i:i + blk] ** 2)) for i in range(0, max(1, x.shape[0] - blk), blk // 2)])
    k = max(1, int(length / 1.5) - 1)
    if e.size <= k:
        return 0.0
    s = np.convolve(e, np.ones(k), mode="valid")
    return float(np.argmax(s)) * 1.5


def excerpt(d, pid):
    pj, st = load(d, pid)
    bar = pj["bar_sec"]
    tot = pj["seconds"]
    role = pj["role"]
    if role == "suite":
        bed = sum(st[n] for n in ("bed_low", "bed_mid", "bed_high"))
        # the melody's first entry sits at bar 1; start a bar before it
        parts = [seg(bed, 0.0, 15.0), seg(st["tension"], 3 * bar, 3 * bar + 7.5), seg(st["combat_lo"] + st["combat_hi"], 4 * bar, 4 * bar + 11.0)]
        parts.append(seg(st["rest"] + st["bed_low"] * 0.5, 8 * bar, 8 * bar + 8.0) if pid == "hearthward" else seg(st["aftermath"], 4 * bar, 4 * bar + 8.0))
        tags = "explore 0:00, tension, combat, " + ("rest (the village fire)" if pid == "hearthward" else "aftermath")
        return xfade(parts, 1.5), tags
    if role == "interior":
        x = st["bed_low"] + st["bed_mid"] * 0.9 + st["bed_high"]
        return seg(x, 4.0, 44.0), "the room's three stems, 4 s to 44 s"
    if role == "region":
        x = st["main"]
        a = loud_window(x, 40.0)
        return seg(x, a, a + 40.0), "window from %.0f s" % a
    if role == "boss":
        base, high = st["base"], st["high"]
        parts = [seg(base, bar * 4, bar * 4 + 18.0), seg(base + high, bar * 12, bar * 12 + 22.0)]
        return xfade(parts, 1.5), "base, then base + high"
    return st["main"], "whole stinger"


def reel_excerpt(d, pid):
    """The variety reel: 20 s of a piece so that the differences between pieces are easy to hear (a suite: 9 s of its bed then 11 s of its combat; a region: its
    loudest 20 s; a boss: 20 s of base + high from a third of the way in; the others: the first 20 s)."""
    pj, st = load_piece(d, pid)
    bar = pj["bar_sec"]
    role = pj["role"]
    if role == "suite":
        bed = sum(st[n] for n in ("bed_low", "bed_mid", "bed_high"))
        s0 = 8 * bar
        return xfade([seg(bed, s0, s0 + 9.5), seg(st["combat_lo"] + st["combat_hi"], 8 * bar, 8 * bar + 11.5)], 1.0), "bed 9 s, then combat 11 s"
    if role == "region":
        x = st["main"]
        a = loud_window(x, 20.0)
        return seg(x, a, a + 20.0), "loudest 20 s"
    if role == "boss":
        s0 = (pj["bars"] // 3) * bar
        return seg(st["base"] + st["high"], s0, s0 + 20.0), "base + high, 20 s"
    x = sum(st.values())
    return x[:int(20 * SR)], "first 20 s"


def norm_to(x, lufs=-16.0):
    g = 10 ** ((lufs - dsp.lufs(x)) / 20.0)
    y = x * g
    lim = master.limiter_gain(y, -1.5)
    return (y * lim[:, None]).astype(np.float32)


def fades(x, fi=1.2, fo=2.5):
    x = x.copy()
    a, b = min(int(fi * SR), x.shape[0] // 2), min(int(fo * SR), x.shape[0] // 2)
    x[:a] *= np.sin(np.linspace(0, np.pi / 2, a, dtype=np.float32))[:, None] ** 2
    x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b, dtype=np.float32))[:, None] ** 2
    return x


def click(n=1):
    t = np.arange(int(0.05 * SR)) / SR
    c = (np.sin(2 * np.pi * 1500 * t) * np.exp(-t * 90) * 0.35).astype(np.float32)
    gap = np.zeros(int(0.22 * SR), dtype=np.float32)
    seq = np.concatenate([np.concatenate([c, gap]) for _ in range(n)])
    return np.stack([seq, seq], axis=1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--music", default=os.path.join(HERE, "..", "..", "art", "audio", "music"))
    ap.add_argument("--out", required=True)
    ap.add_argument("--ab", nargs=2, metavar=("BEFORE", "AFTER"))
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--lufs", type=float, default=-16.0)
    ap.add_argument("--reel", action="store_true", help="20 s of each piece back to back (the variety reel)")
    a = ap.parse_args()
    ids = a.ids or ORDER
    gap = np.zeros((int(1.4 * SR), 2), dtype=np.float32)
    parts, marks, t = [], [], 0.0
    jobs = []
    for pid in ids:
        if a.ab:
            jobs.append((pid, a.ab[0], "BEFORE"))
            jobs.append((pid, a.ab[1], "AFTER"))
        else:
            jobs.append((pid, a.music, ""))
    for pid, d, tag in jobs:
        x, tags = (reel_excerpt(d, pid) if a.reel else excerpt(d, pid))
        x = fades(norm_to(x, a.lufs))
        if a.ab:
            x = np.concatenate([click(1 if tag == "BEFORE" else 2), np.zeros((int(0.25 * SR), 2), dtype=np.float32), x])
        title = TITLES.get(pid, pid) + ((" [" + tag + "]") if tag else "")
        marks.append((t, t + x.shape[0] / SR, title, tags))
        parts += [x, gap]
        t += (x.shape[0] + gap.shape[0]) / SR
        print("%-44s %6.1f s  %s" % (title, x.shape[0] / SR, tags))
    full = np.concatenate(parts)
    full *= 1.0
    print("suite %.1f s  integrated %.1f LUFS  peak %.1f dBFS" % (full.shape[0] / SR, dsp.lufs(full), 20 * np.log10(max(float(np.abs(full).max()), 1e-9))))
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wav = os.path.join(td, "s.wav")
        dsp.write_wav(wav, full, SR, 16)
        meta = os.path.join(td, "m.txt")
        with open(meta, "w") as f:
            f.write(";FFMETADATA1\ntitle=Umbral Reaches score\nartist=Umbral Reaches\n")
            for s0, s1, title, tags in marks:
                f.write("[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\ntitle=%s\n" % (s0 * 1000, s1 * 1000, title))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-i", meta, "-map_metadata", "1", "-c:a", "libmp3lame", "-b:a", "256k", a.out], check=True)
    with open(os.path.splitext(a.out)[0] + "_tracklist.txt", "w") as f:
        f.write("Umbral Reaches score: listening suite, every excerpt at %.0f LUFS\n\n" % a.lufs)
        for s0, s1, title, tags in marks:
            f.write("%d:%02d  %-44s (%s)\n" % (s0 // 60, s0 % 60, title, tags))
    print("wrote", a.out)


if __name__ == "__main__":
    main()
