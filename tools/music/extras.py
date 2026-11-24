"""SFZ files for the instruments VSCO 2 CE ships as loose one-shot WAVs (bass drum, snare, log drum, gong, claves): written next to the
renderer's output, with an absolute default_path so they find the library wherever it lives.  `python build.py extras --lib ROOT`."""
import os


def _region(sample, lo, hi, rr=None, key=60, track=0):
    s = "<region> sample=%s lovel=%d hivel=%d pitch_keycenter=%d lokey=0 hikey=127 pitch_keytrack=%d" % (sample, lo, hi, key, track)
    if rr:
        s += " seq_length=%d seq_position=%d" % rr
    return s + " loop_mode=one_shot\n"


def _layers(prefix, vels, rr=2):
    """Velocity layers v1..vn x round-robins rr1..rrN: [(file, lovel, hivel, seq_position)]."""
    out = []
    n = len(vels)
    for i, v in enumerate(vels):
        lo = int(i * 128 / n)
        hi = int((i + 1) * 128 / n) - 1
        for r in range(1, rr + 1):
            out.append(("%s_v%d_rr%d_Sum.wav" % (prefix, v, r), lo, hi, r))
    return out


def write_extras(root, out_dir):
    """-> {instrument: path to its .sfz}. Missing sample files are skipped (the region simply is not written)."""
    perc = os.path.join(os.path.abspath(root), "Percussion")
    os.makedirs(out_dir, exist_ok=True)
    defs = {
        "bass_drum": (_layers("BDrumNewhit", [1, 2, 3, 4, 5, 6, 7]), 2, 36, 0),
        "snare": (_layers("Snare2-HitNS", [1, 3, 5, 6]), 2, 38, 0),
        "tom": (_layers("LogDrumLo_MedM", [1, 2, 3]), 2, 45, 100),
        "clock_tick": (_layers("Claves1_Hit", [1, 2, 3]), 2, 72, 0),
    }
    out = {}
    head = "<control>\ndefault_path=%s/\n<global>\nampeg_attack=0.001\nampeg_release=1.5\n" % perc.replace("\\", "/")
    for name, (layers, rrn, key, track) in defs.items():
        lines = [head]
        n = 0
        for f, lo, hi, r in layers:
            if os.path.exists(os.path.join(perc, f)):
                lines.append(_region(f, lo, hi, (rrn, r), key, track))
                n += 1
        if n:
            p = os.path.join(out_dir, name + ".sfz")
            open(p, "w").write("".join(lines))
            out[name] = p
    gong = [head]
    for f, lo, hi in (("gongHit_p.wav", 0, 40), ("gongHit_mf.wav", 41, 80), ("gongHit_f.wav", 81, 105), ("gongHit_fff.wav", 106, 127)):
        if os.path.exists(os.path.join(perc, f)):
            gong.append(_region(f, lo, hi, None, 36, 0))
    if len(gong) > 1:
        p = os.path.join(out_dir, "tamtam.sfz")
        open(p, "w").write("".join(gong))
        out["tamtam"] = p
    return out
