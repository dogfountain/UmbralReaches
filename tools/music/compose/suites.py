"""The four suites: Hearthward (act 1), the Peal (act 2), Aurel's wrong turn (act 3) and the Ending. A suite is eight stems that share
one tempo, one key and one length, so score_director can fade any of them in or out on a bar line and they stay in step:

  bed_low  bed_mid  bed_high    the explore bed in three layers (the harmony; the pad; the melody, sparse, with silences)
  tension                       a minor second beating under a thin tremolo, a far heartbeat (a hostile within 45 m)
  combat_lo  combat_hi          the war: drum, low ostinato, brass stabs; then snares, a driving violin line, the motif in horns
  aftermath                     a slow choir, the motif at half speed in one cello, a bell falling
  rest                          by a fire: a harp, one cello, the pad

THE THEME. One tune runs through the three acts, recurring as the game's memory (docs/sound_aaa/basis.md):
  Hearth motif   1 3 5 4 3 2 1 (D F A G F E D in Hearthward's dorian: warm; the village's tune)
  the Peal       the same skeleton rung out by bells, rising from the bottom (1 5 8 7 5 6 5 in A aeolian)
  Aurel          the Hearth motif again, note for note, but in a scale whose fourth has gone sharp (G sharp): the tune with one wrong note
  the Ending     the Hearth motif in D major: the wrong note put right
Every statement is a few bars in a bed that is mostly held notes: long silences are part of the music."""
from compose.dsl import P, MF, MP, F, FF, PP, invert, stretch, lift

HALL = {"hall": {"rt60": 5.2, "predelay": 0.035, "damp": 0.55, "brightness": 0.6},
        "chapel": {"rt60": 3.0, "predelay": 0.02, "damp": 0.4, "brightness": 0.7}}

HEARTH_A = [(1, 2), (3, 1), (5, 1), (4, 2), (3, 1), (2, 1), (1, 4)]                                  # 12 beats
HEARTH_B = [(5, 2), (6, 1), (8, 1), (7, 1.5), (5, 0.5), (4, 1), (3, 1), (2, 2), (1, 2)]               # 12 beats: the answer
PEAL_A = [(1, 1.5), (5, 1.5), (8, 2), (7, 1), (5, 1), (6, 2), (5, 3)]                                 # 12 beats

SUITES = {
    "hearthward": dict(
        title="Hearthward", key="D", mode="dorian", bpm=72, bars=32, chord_bars=4,
        prog=[(1, "open"), (7, "triad"), (4, "triad"), (1, "sus2"), (3, "triad"), (7, "triad"), (4, "add9"), (5, "triad")],
        motifs={"a": HEARTH_A, "b": HEARTH_B},
        entries=[(1, "a", "cello_solo", MP, 0), (13, "a", "flute", MP, 0), (17, "b", "horn_ens", 52, 0), (25, "a", "cello_solo", MP, 0)],
        bells="chime", fifth_drone=False, choir=False, tick=False),
    "peal": dict(
        title="The Peal", key="A", mode="aeolian", bpm=80, bars=32, chord_bars=4,
        prog=[(1, "open"), (6, "triad"), (4, "triad"), (5, "sus4"), (1, "open"), (3, "triad"), (6, "add9"), (7, "triad")],
        motifs={"a": PEAL_A, "b": lift(PEAL_A, 2)},
        entries=[(1, "a", "tubular_bells", MP, 0), (9, "a", "cello_solo", MP, 0), (17, "b", "tubular_bells", 56, 0), (25, "a", "violin_solo", 58, 0)],
        bells="rise", fifth_drone=True, choir=True, tick=False),
    "aurel": dict(
        title="Aurel's Wrong Turn", key="D", mode="wrong", bpm=66, bars=32, chord_bars=4,
        prog=[(1, "sus2"), (4, "triad"), (1, "power"), (6, "triad"), (3, "triad"), (4, "sus2"), (7, "triad"), (1, "cluster")],
        motifs={"a": HEARTH_A, "b": invert(HEARTH_A, 3)},          # the same tune, with its fourth gone sharp; then upside down
        entries=[(1, "a", "cello_solo", 56, 0), (9, "b", "violin_solo", 46, 0), (19, "a", "oboe", 50, 0), (25, "b", "cello_solo", 54, 0)],
        bells="chime", fifth_drone=True, choir=True, tick=True),
    "ending": dict(
        title="The Door Is Shut", key="D", mode="ionian", bpm=72, bars=32, chord_bars=4,
        prog=[(1, "open"), (5, "triad"), (6, "triad"), (4, "triad"), (1, "add9"), (5, "sus4"), (4, "add9"), (1, "open")],
        motifs={"a": HEARTH_A, "b": HEARTH_B},                      # the wrong note put right: the village's tune in D major
        entries=[(1, "a", "cello_solo", MP, 0), (9, "a", "violin_solo", 60, 0), (17, "b", "flute", 60, 0), (25, "a", "horn_ens", 58, 0)],
        bells="chime", fifth_drone=False, choir=True, tick=False),
}

STEMS = [("bed_low", "bed", 0.0, True), ("bed_mid", "bed", -2.0, True), ("bed_high", "bed", 0.0, True), ("tension", "tension", -3.0, False),
         ("combat_lo", "combat_lo", 1.0, False), ("combat_hi", "combat_hi", 1.0, False), ("aftermath", "aftermath", 0.0, False),
         ("rest", "rest", 0.0, False)]


def build_suite(sid):
    s = SUITES[sid]
    q = P(sid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], role="suite", spaces=dict(HALL), seed=sum(map(ord, sid)))
    for name, role, gain, ref in STEMS:
        q.stem(name, role, gain, ref)
    sc, bpb, cb = q.sc, q.bpb, s["chord_bars"]
    segs = [(i * cb, cb, s["prog"][i % len(s["prog"])][0], s["prog"][i % len(s["prog"])][1]) for i in range(s["bars"] // cb)]
    q.p.meta = {"motifs": {k: [list(t) for t in v] for k, v in s["motifs"].items()}, "segments": [list(x) for x in segs],
                "theme": "hearth motif 1 3 5 4 3 2 1", "silence": "melody enters on %s only" % [e[0] for e in s["entries"]]}
    cache = {}

    def T(name, inst, stem, **kw):
        k = (name, inst, stem)
        if k not in cache:
            kw.setdefault("sends", {"hall": 0.5})
            cache[k] = q.track(name, inst, stem, **kw)
        return cache[k]

    # --- bed_low: roots in the basses, a cello pedal, the fifth drone for the acts that have one -------------------
    bass = T("bass_roots", "bass_ens", "bed_low", gain_db=-2.0, legato=True)
    cel = T("cello_pedal", "cello_ens", "bed_low", legato=True)
    for b, n, root, kind in segs:
        bass.add(q.beat(b), n * bpb + 1.6, sc.midi(root) - 24, 54)
        cel.add(q.beat(b), n * bpb + 1.2, sc.midi(root) - 12, 50)
    q.swell(bass, [(0, -5), (8, 0), (16, -3), (24, 0), (32, -5)])
    if s["fifth_drone"]:
        dr = T("fifth_drone", "horn_ens", "bed_low", gain_db=-8.0, legato=True)
        for b in range(0, s["bars"], 8):
            dr.add(q.beat(b), 8 * bpb + 2, sc.midi(5) - 24, 40)
        q.swell(dr, [(0, -10), (6, 0), (14, -6), (22, 0), (32, -10)])

    # --- bed_mid: open chords in violas and violins on alternate segments (the other segments are held-note silence) ---
    vla = T("viola_pad", "viola_ens", "bed_mid", legato=True)
    vln = T("violin_air", "violin_ens", "bed_mid", legato=True, gain_db=-3.0)
    for i, (b, n, root, kind) in enumerate(segs):
        if i % 2 == 0:
            for m in sc.chord(root, kind, 0):
                vla.add(q.beat(b, 0.0), n * bpb + 1.0, m, 46)
            vln.add(q.beat(b, 2.0), n * bpb - 1.0, sc.midi(root + 4) + 12, 38)
    if s["choir"]:
        ch = T("choir_ah", "choir_ah", "bed_mid", legato=True, gain_db=-4.0, sends={"hall": 0.7})
        for i, (b, n, root, kind) in enumerate(segs):
            if i % 4 == 2:
                for m in sc.chord(root, "open", 0):
                    ch.add(q.beat(b), n * bpb + 1.5, m, 44)

    # --- bed_high: the motif, sparse; harp drips; bells ---------------------------------------------------------
    for bar, which, inst, vel, shift in s["entries"]:
        tr = T("lead_" + inst, inst, "bed_high", legato=True, sends={"hall": 0.6, "chapel": 0.1})
        q.line(tr, bar, s["motifs"][which], vel=vel, shift=shift, oct_=0 if inst in ("flute", "oboe", "violin_solo") else -1 if inst == "cello_solo" else 0)
    harp = T("harp_drips", "harp", "bed_high", gain_db=-3.0)
    for i, (b, n, root, kind) in enumerate(segs):
        if i % 2 == 1:
            tones = sc.chord(root, "triad", 1) + [sc.midi(root + 7) + 12]
            t = q.beat(b, q.rng.choice([1.0, 1.5, 2.0]))
            for m in tones[: q.rng.choice([3, 4])]:
                harp.add(t, 3.0, m, 40 + q.rng.randint(-4, 4))
                t += q.rng.choice([1.0, 1.5, 2.0])
    bells = T("bells", "tubular_bells", "bed_high", gain_db=-6.0, sends={"hall": 0.8, "chapel": 0.3}, humanize={"ms": 25.0, "vel": 5})
    for i, (b, n, root, kind) in enumerate(segs):
        if s["bells"] == "rise" and i % 2 == 0:
            for k, d in enumerate([1, 5, 8, 10, 12]):                       # rung from the bottom of the peal to the top, a bar apart
                bells.add(q.beat(b + k * 0.9 + 0.5), 4.0, sc.midi(d) - 12, 36 + k * 4)
        elif i % 4 == 0:
            bells.add(q.beat(b), 6.0, sc.midi(root + 4) + 12, 40)

    # --- tension ----------------------------------------------------------------------------------------------
    tc = T("tension_cello", "cello_ens", "tension", art="trem", legato=True)
    tv = T("tension_violin", "violin_ens", "tension", art="trem", gain_db=-3.0, legato=True)
    hb = T("heartbeat", "bass_drum", "tension", art="hit", gain_db=-6.0, sends={"hall": 0.3})
    for b in range(0, s["bars"], 8):
        for m in (sc.midi(1) - 12, sc.midi(1) - 12 + 1, sc.midi(5) - 12 - 1):         # the tonic, a minor second above it, a flat fifth-ish under
            tc.add(q.beat(b), 8 * bpb + 2.0, m, 38)
        tv.add(q.beat(b, 2), 7 * bpb, sc.midi(1) + 24, 30)
        tv.add(q.beat(b, 2), 7 * bpb, sc.midi(1) + 25, 28)
    for b in range(2, s["bars"]):
        hb.add(q.beat(b, 0), 0.5, sc.midi(1) - 24, 44)
        hb.add(q.beat(b, 0.75), 0.5, sc.midi(1) - 24, 32)
    q.swell(hb, [(0, -8), (16, 0), (32, -8)])
    if s["tick"]:
        tk = T("count", "clock_tick", "tension", art="hit", gain_db=-8.0, sends={"chapel": 0.4})
        for b in range(s["bars"]):
            for k in range(bpb):
                tk.add(q.beat(b, k), 0.25, 72, 40 + (14 if k == 0 else 0))

    # --- combat_lo: the floor ---------------------------------------------------------------------------------
    tim = T("timpani", "timpani", "combat_lo", art="hit", sends={"hall": 0.35})
    kick = T("war_drum", "bass_drum", "combat_lo", art="hit", gain_db=-2.0, sends={"hall": 0.3})
    ost = T("cello_ostinato", "cello_ens", "combat_lo", art="stac", sends={"hall": 0.25})
    brass = T("brass_stabs", "trombone", "combat_lo", gain_db=-3.0, legato=True)
    tuba = T("tuba_roots", "tuba", "combat_lo", gain_db=-5.0)
    acc = [(0, 1.0), (0.5, 0.55), (1, 0.7), (1.5, 0.55), (2, 0.9), (2.5, 0.55), (3, 0.7), (3.5, 0.6)]
    for b, n, root, kind in segs:
        r, f5 = sc.midi(root) - 24, sc.midi(root + 4) - 24
        for bar in range(b, b + n):
            tim.add(q.beat(bar, 0), 0.5, r, 96)
            tim.add(q.beat(bar, 2), 0.5, f5 if bar % 2 else r, 84)
            kick.add(q.beat(bar, 0), 0.5, 36, 100)
            for beat, k in acc:
                ost.add(q.beat(bar, beat), 0.45, r + 12 + (7 if (beat == 1.5 and bar % 2) else 0), int(86 * k))
        for m in sc.chord(root, kind if kind != "cluster" else "power", -1):
            brass.add(q.beat(b), 3.0, m, F)
        tuba.add(q.beat(b), n * bpb, r, 80)

    # --- combat_hi: the heat -----------------------------------------------------------------------------------
    sn = T("snares", "snare", "combat_hi", art="hit", sends={"hall": 0.25})
    tom = T("toms", "tom", "combat_hi", art="hit", gain_db=-3.0)
    vs = T("violin_drive", "violin_ens", "combat_hi", art="stac", sends={"hall": 0.25}, gain_db=-1.0)
    for b, n, root, kind in segs:
        tones = sc.chord(root, "triad", 0)
        for bar in range(b, b + n):
            for beat, k in ((1, 1.0), (2.5, 0.65), (3, 1.0), (3.75, 0.6)):
                sn.add(q.beat(bar, beat), 0.25, 38, int(82 * k))
            for beat in (0.5, 1.5, 2.0, 3.5):
                tom.add(q.beat(bar, beat), 0.25, 45 if beat < 2 else 50, 74)
        q.arp(vs, b, n, tones + [tones[1] + 12, tones[0] + 12], step=0.25, vel=64, pattern="updown", art="stac")
    hr = T("horn_motif", "horn_ens", "combat_hi", legato=True, sends={"hall": 0.4})
    tp = T("trumpet_motif", "trumpet", "combat_hi", legato=True, gain_db=-3.0)
    for bar in (4, 12, 20, 28):                                       # the tune at double speed, shouted
        q.line(hr, bar, stretch(s["motifs"]["a"], 0.5), vel=F, oct_=-1)
        q.line(tp, bar + 2, stretch(s["motifs"]["b"], 0.5), vel=F, oct_=0)
    cc = T("combat_choir", "choir_ah", "combat_hi", legato=True, gain_db=-3.0, sends={"hall": 0.6})
    for b, n, root, kind in segs:
        for m in sc.chord(root, "open", 0):
            cc.add(q.beat(b), n * bpb + 0.5, m, 80)

    # --- aftermath: the quiet after ----------------------------------------------------------------------------
    ac = T("after_choir", "choir_ah", "aftermath", legato=True, sends={"hall": 0.8})
    for b, n, root, kind in segs:
        for m in sc.chord(root, "open", 0):
            ac.add(q.beat(b), n * bpb + 2.0, m, 42)
    q.swell(ac, [(0, -6), (4, 0), (12, -2), (20, 0), (28, -4), (32, -6)])
    asolo = T("after_cello", "cello_solo", "aftermath", legato=True, sends={"hall": 0.7})
    for bar in (2, 18):
        q.line(asolo, bar, stretch(s["motifs"]["a"], 2.0), vel=48, oct_=-1)
    ab = T("fall_bells", "tubular_bells", "aftermath", gain_db=-4.0, sends={"hall": 0.9, "chapel": 0.3})
    for k, bar in enumerate(range(1, s["bars"], 2)):
        ab.add(q.beat(bar, 0.5), 8.0, sc.midi([5, 4, 3, 2, 1, 7, 5, 3][k % 8]) + (0 if k % 8 < 5 else -12), 40)

    # --- rest: the fire -----------------------------------------------------------------------------------------
    rh = T("rest_harp", "harp", "rest", sends={"hall": 0.5})
    for b, n, root, kind in segs:
        q.arp(rh, b, n, sc.chord(root, "triad", 0) + [sc.midi(root + 7)], step=1.0, vel=40, pattern="updown")
    rc = T("rest_cello", "cello_solo", "rest", legato=True)
    for bar in (4, 20):
        q.line(rc, bar, s["motifs"]["a"], vel=50, oct_=-1)
    rp = T("rest_pad", "viola_ens", "rest", legato=True, gain_db=-4.0)
    for b, n, root, kind in segs:
        for m in sc.chord(root, "open", 0):
            rp.add(q.beat(b), n * bpb + 1.0, m, 34)
    return q.p
