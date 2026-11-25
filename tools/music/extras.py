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
    singles = {      # one-shots with their own pitch: a rumble under the floor, a cymbal that swells, a cymbal hit, a gong scraped
        "rumble": (["bassdrum_rub1_v1.wav", "bassdrum_rub2_v1.wav", "bassdrum_rub3_v1.wav", "bassdrum_rub4_v1.wav"], 36),
        "cymbal_swell": (["susCymb1-cresc-Long_v1.wav", "susCymb1-cresc-Median_v1.wav", "susCymb1-cresc-Short_v1.wav"], 60),
        "cymbal_hit": (["susCymb1-hit_pp_rr1.wav", "susCymb1-hit_mp_rr1.wav", "susCymb1-hit_f_rr1.wav", "susCymb1-hit_fff_rr1.wav"], 60),
        "gong_scrape": (["gongscrape_pp.wav", "gongscrape_mf.wav"], 60),
        "cymbal_bow": (["susCymb1-bow-1.wav", "susCymb1-bow-2.wav", "susCymb1-bow-3.wav", "susCymb1-bow-4.wav"], 60),
        "bell_tree": (["BellTree_Stroke1_v1_Sum.wav", "BellTree_Stroke2_v1_Sum.wav", "BellTree_Stroke3_v1_Sum.wav", "BellTree_Stroke4_v1_Sum.wav"], 60),
    }
    for name, (files, key) in singles.items():
        have = [f for f in files if os.path.exists(os.path.join(perc, f))]
        if not have:
            continue
        lines = [head]
        for i, f in enumerate(have):
            lo, hi = int(i * 128 / len(have)), int((i + 1) * 128 / len(have)) - 1
            lines.append(_region(f, lo, hi, None, key, 0))
        p = os.path.join(out_dir, name + ".sfz")
        open(p, "w").write("".join(lines))
        out[name] = p
    vcsl = os.path.join(os.path.dirname(os.path.abspath(root)), "VCSL-1.2.2-RC")
    if os.path.isdir(vcsl):
        out.update(write_vcsl_extras(vcsl, out_dir))
    return out


# --- VCSL (the Versilian Community Sample Library): the drums, gongs and anvils a dark cinematic score leans on -----------------------
# Extracted next to vsco2 as art/audio/_libs/VCSL-1.2.2-RC (`build.py vcsl` does it from the zip). Each entry: (folder, [(file, lovel, hivel,
# round-robin position)], round-robins, keycenter, keytrack %). The instrument's own transpose (instruments.json) sets how far down it plays.
VCSL_DIRS = [
    "Membranophones/Struck Membranophones/Frame Drum", "Membranophones/Struck Membranophones/Bass Drum 2",
    "Membranophones/Struck Membranophones/Tom 1", "Membranophones/Struck Membranophones/Tom 2",
    "Idiophones/Struck Idiophones/Gong 1", "Idiophones/Struck Idiophones/Anvil", "Idiophones/Struck Idiophones/Brake Drum",
    "Idiophones/Friction Idiophones/Wine Glasses", "Membranophones/Struck Membranophones/Snare Drum, Rope Tension", "Membranophones/Struck Membranophones/Legacy Snares/drum3_marching",
]
VCSL_DEFS = {
    "taiko": ("Membranophones/Struck Membranophones/Frame Drum", [
        ("HDrumL_Hit_v2_rr1_Sum.wav", 0, 83, 1), ("HDrumL_Hit_v2_rr2_Sum.wav", 0, 83, 2),
        ("HDrumL_Hit_v3_rr1_Sum.wav", 84, 127, 1), ("HDrumL_Hit_v3_rr2_Sum.wav", 84, 127, 2)], 2, 60, 100),
    "war_drum": ("Membranophones/Struck Membranophones/Bass Drum 2", [
        ("bassdrum_hit_pp1.wav", 0, 25, 1), ("bassdrum_hit_pp2.wav", 0, 25, 2), ("bassdrum_hit_mp1.wav", 26, 60, 1), ("bassdrum_hit_mp2.wav", 26, 60, 2),
        ("bassdrum_hit_mf1.wav", 61, 95, 1), ("bassdrum_hit_mf2.wav", 61, 95, 2), ("bassdrum_hit_f.wav", 96, 115, 1), ("bassdrum_hit_ff.wav", 116, 127, 1)], 2, 36, 0),
    "tom_lo": ("Membranophones/Struck Membranophones/Tom 2/Mallet", [
        ("TomL_HitM_v2_rr1_Mid.wav", 0, 55, 1), ("TomL_HitM_v2_rr2_Mid.wav", 0, 55, 2), ("TomL_HitM_v3_rr1_Mid.wav", 56, 95, 1),
        ("TomL_HitM_v3_rr2_Mid.wav", 56, 95, 2), ("TomL_HitM_v4_rr1_Mid.wav", 96, 127, 1), ("TomL_HitM_v4_rr2_Mid.wav", 96, 127, 2)], 2, 60, 100),
    "tom_hi": ("Membranophones/Struck Membranophones/Tom 1/Mallet", [
        ("TomH_HitM_v2_rr1_Mid.wav", 0, 55, 1), ("TomH_HitM_v2_rr2_Mid.wav", 0, 55, 2), ("TomH_HitM_v3_rr1_Mid.wav", 56, 95, 1),
        ("TomH_HitM_v3_rr2_Mid.wav", 56, 95, 2), ("TomH_HitM_v4_rr1_Mid.wav", 96, 127, 1), ("TomH_HitM_v4_rr2_Mid.wav", 96, 127, 2)], 2, 60, 100),
    "gong_deep": ("Idiophones/Struck Idiophones/Gong 1", [
        ("gong_p.wav", 0, 40, 1), ("gong_mf.wav", 41, 80, 1), ("gong_f.wav", 81, 105, 1), ("gong_fff.wav", 106, 127, 1)], 1, 60, 100),
    "anvil": ("Idiophones/Struck Idiophones/Anvil", [
        ("Anvil_Hit1_v1_rr1_Mid.wav", 0, 42, 1), ("Anvil_Hit2_v1_rr1_Mid.wav", 0, 42, 2), ("Anvil_Hit1_v2_rr1_Mid.wav", 43, 84, 1),
        ("Anvil_Hit2_v2_rr1_Mid.wav", 43, 84, 2), ("Anvil_Hit1_v3_rr1_Mid.wav", 85, 127, 1), ("Anvil_Hit3_v3_rr1_Mid.wav", 85, 127, 2)], 2, 60, 0),
    "field_drum": ("Membranophones/Struck Membranophones/Snare Drum, Rope Tension/Low", [
        ("RopeSnare_low_sn_Main_vl1_rr1.wav", 0, 42, 1), ("RopeSnare_low_sn_Main_vl1_rr2.wav", 0, 42, 2), ("RopeSnare_low_sn_Main_vl2_rr1.wav", 43, 84, 1),
        ("RopeSnare_low_sn_Main_vl2_rr2.wav", 43, 84, 2), ("RopeSnare_low_sn_Main_vl3_rr1.wav", 85, 127, 1), ("RopeSnare_low_sn_Main_vl3_rr3.wav", 85, 127, 2)], 2, 60, 0),
    "march_snare": ("Membranophones/Struck Membranophones/Legacy Snares/drum3_marching", [
        ("snare3_pp_rr1.wav", 0, 30, 1), ("snare3_p_rr1.wav", 31, 60, 1), ("snare3_mp_rr1.wav", 61, 90, 1), ("snare3_f_rr1.wav", 91, 110, 1), ("snare3_fff_rr1.wav", 111, 127, 1)], 1, 60, 0),
    "brake_drum": ("Idiophones/Struck Idiophones/Brake Drum", [
        ("BrakeDrum1_Hammer_v1_rr1_Mid.wav", 0, 42, 1), ("BrakeDrum1_Hammer_v2_rr1_Mid.wav", 43, 84, 1), ("BrakeDrum1_Hammer_v3_rr1_Mid.wav", 85, 127, 1)], 1, 60, 100),
}


def write_vcsl_extras(vcsl_root, out_dir):
    """-> {name: sfz path} for the VCSL drums above (an entry is skipped when its folder or files are not extracted)."""
    out = {}
    os.makedirs(out_dir, exist_ok=True)
    for name, (folder, files, rr, key, track) in VCSL_DEFS.items():
        d = os.path.join(os.path.abspath(vcsl_root), folder)
        lines = ["<control>\ndefault_path=%s/\n<global>\nampeg_attack=0.001\nampeg_release=2.5\n" % d.replace("\\", "/")]
        n = 0
        for f, lo, hi, pos in files:
            if os.path.exists(os.path.join(d, f)):
                lines.append(_region(f, lo, hi, (rr, pos), key, track))
                n += 1
        if n:
            p = os.path.join(out_dir, name + ".sfz")
            open(p, "w").write("".join(lines))
            out[name] = p
    return out
