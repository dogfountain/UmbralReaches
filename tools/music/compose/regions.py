"""The regions' ambient beds, scored DARK CINEMATIC: each is one long, mostly-held piece (two minutes or so) that the director starts now and
then and lets die back into the soundscape, with long silences between. A drone (a sub, basses, divisi cellos) and a slow swell, one tune stated
twice at most, brass that opens out and is cut by a deep hit, a choir that is felt more than heard, single notes of glass and bell that sit where
the silence is. Not looped (the piece ends in its own reverb). One stem, "main". Each region has its own mode and its own palette inside the
cinematic one, so the world changes colour as the wanderer walks:

  thornwood  E phrygian, 3/4   a tangle: bass pizzicati and hollow wood knocks, a men's choir on a flat second, a horn call lost in the trees
  fen        F# aeolian        black water: drowned bells, glass, a women's choir far off, a deep slow pulse like something turning over
  moor       A dorian          wind and distance: a lone horn tune over empty fifths, breath on the air, a frame drum for a heartbeat
  downs      E aeolian         the broad heath: horns and low strings in slow minor chords, timpani rolls swelling and dying, a tune in one horn
  rift       C locrian         the Ashen Rift's depth: tuba, trombones, sub, a choir cluster, gong and anvil far down, the longest brass swells
  ossuary    B phrygian        the crypts: a pipe organ and a men's choir, a bell tolled slowly, bones knocked, a tam-tam
  heights    Bb lydian         cold clear air: high strings and glass, horn calls opening upward, a soprano choir, a timpani roll like far thunder
  salt       F# dorian         the pale flats: breath and glass over a deep sub, a violin harmonic, a taiko hit once in a long while"""
from compose.dsl import P, invert, lift
from compose import lines as L
from compose import motion as M
from compose.cine import subnote, sparkle, chant, organ_floor, sub_under, conform, N, fit, low, chord, voice, seg_chords, line, QUAL

HALL = {"hall": {"rt60": 7.2, "predelay": 0.045, "damp": 0.6, "brightness": 0.4},
        "chapel": {"rt60": 3.6, "predelay": 0.02, "damp": 0.5, "brightness": 0.5}}


def mk(q, name, inst, **kw):
    kw.setdefault("sends", {"hall": 0.7})
    return q.track(name, inst, "main", **kw)


def tone(q, tr, bar, nb, semis, octv, vel, art="sus", beat=0.0, extra=1.5):
    """Held tone(s) from bar (+beat) for nb bars + extra beats, never starting past the end."""
    for s_ in (semis if isinstance(semis, (list, tuple)) else [semis]):
        t = q.beat(bar, beat)
        if t < q.p.beats - 0.01:
            tr.add(t, nb * q.bpb + extra - beat, N(q, s_, octv), vel, art)


def hit(q, tr, bar, beat, midi, vel, dur=3.0):
    t = q.beat(bar, beat)
    if t < q.p.beats - 0.01:
        tr.add(t, dur, midi, vel, "hit")


def env_of(nb, peak=0.5, floor=-34.0, top=-1.0, shoulder=0.18, drop=0.8):
    """A piece-long volume line: out of silence, up to `top` at `peak`, a second lower crest, and back into silence."""
    return [(0, floor), (shoulder * nb, top - 7), (peak * nb, top), (drop * nb, top - 8), (0.92 * nb, top - 4), (nb, floor)]


def foundation(q, plan, env, sub=-2.0, bass=0.0, cello=-2.0):
    """The drone: sub, double basses, divisi cellos on each segment's root (and its colour tones), breathing under `env`."""
    segs = seg_chords(q, plan)
    s = mk(q, "sub", "sub", gain_db=sub + 7.0, legato=True, sends={"hall": 0.1})
    b = mk(q, "basses", "bass_ens", gain_db=bass + 5.0, legato=True)
    c = mk(q, "cellos", "cello_ens", gain_db=cello, legato=True)
    c2 = mk(q, "cellos_colour", "cello_ens", gain_db=cello - 6.0, legato=True)
    for bar, n, root, qual in segs:
        lo = subnote(q, root)
        s.add(q.beat(bar), n * q.bpb + 2, lo, 62)
        b.add(q.beat(bar), n * q.bpb + 2, lo if lo >= 33 else lo + 12, 54)
        c.add(q.beat(bar), n * q.bpb + 2, N(q, root, 2), 50)
        c.add(q.beat(bar), n * q.bpb + 2, N(q, root + 7, 2), 46)
        for k in QUAL[qual]:
            if k not in (0, 7, 12):
                c2.add(q.beat(bar, 1.0), n * q.bpb, N(q, root + k, 3), 38)
    q._segs = segs
    for tr in (s, b, c, c2):
        q.swell(tr, env)
    return segs


def tune(q, tr, bar, tokens, vel, octv, scale=1.0, art="sus"):
    return line(q, tr, bar, tokens, vel=vel, art=art, oct_=octv, scale=scale)


def _sacred(q, s):
    """The gothic layer of a region (config s["sac"]): organ pedal floor, plainchant far off, a solo voice over the drone, ritual drums, a sub drop on each hit."""
    sac = SAC[q.p.id[len("region_"):]]
    if q.__dict__.get("_segs"):
        sparkle(q, "main", q._segs, vel=36, gain=-2.0, every=2)
    segs = q.__dict__.get("_segs", [])
    if sac.get("organ") and segs:
        organ_floor(q, "main", segs, vel=sac["organ"][1], thirty_two=True, chords=sac["organ"][0] == "chords", gain=sac.get("organ_db", 0.0))
        for t_ in q.p.tracks:
            if t_.name.startswith("organ"):
                q.swell(t_, env_of(q.p.bars, 0.55, floor=-36.0))
        if False:
            pass
    for bar, key, vel, scl in (sac.get("chants", []) if q.p.id == "region_ossuary" else []):          # round 8: the plainchant is the ossuary's
        chant(q, "main", bar, L.get(q.p.id, key), vel=vel, oct_=-1, name="chant", scale=scl, send=0.9, gain=sac.get("chant_db", 0.0))
    for bar, vel, octv, scl in sac.get("voice", []):
        tr = mk(q, "solo_voice_%d" % bar, "voice_solo", legato=True, sends={"hall": 0.95, "chapel": 0.3}, gain_db=sac.get("voice_db", 2.0))
        line(q, tr, bar, s["tune"], vel=vel, oct_=octv, scale=scl)
    fd = mk(q, "ritual_drum", "field_drum", art="hit", gain_db=sac.get("drum_db", -4.0), sends={"hall": 0.8}, humanize={"ms": 10.0, "vel": 6})
    for bar, beat, vel in sac.get("drum", []):
        hit(q, fd, bar, beat, 60, vel, 4.0)
    for bar, beat, midi in sac.get("subdrop", []):
        sub_under(q, "main", [(bar, beat, subnote(q, 0))], vel=100, gain=sac.get("sub_db", 3.0), dur=5.0)


MOTION = {   # round 6: the line that always moves, per region: (counter-line instruments by variant, bell figure instruments, bass instrument)
    "thornwood": (("cello_solo", "viola_ens", "cello_solo", "viola_ens"), ("glockenspiel", "wine_glass"), "bass_ens"),
    "fen": (("viola_ens", "cello_solo", "violin_solo", "viola_ens"), ("celesta", "wine_glass"), "cello_ens"),
    "moor": (("horn_ens", "cello_solo", "horn_ens", "viola_ens"), ("tubular_bells", "celesta"), "bass_ens"),
    "downs": (("horn_ens", "viola_ens", "cello_solo", "horn_ens"), ("glockenspiel", "celesta"), "cello_ens"),
    "rift": (("trombone", "horn_ens", "trombone", "cello_solo"), ("tubular_bells", "wine_glass"), "tuba"),
    "ossuary": (("cello_solo", "viola_ens", "horn_ens", "cello_solo"), ("celesta", "tubular_bells"), "bass_ens"),
    "heights": (("violin_solo", "horn_ens", "violin_solo", "viola_ens"), ("celesta", "glockenspiel"), "cello_ens"),
    "salt": (("violin_solo", "cello_solo", "viola_ens", "violin_solo"), ("wine_glass", "celesta"), "bass_ens"),
}


def _motion(q, rid):
    """Round 6: under and over the drone something moves: the chord goes to the fifth, the fourth or the next chord every two bars, a bass walks, a counter-line
    changes instrument with the variant, bells answer. It fades in and out with the piece (the same envelope as the drone), so the silences at the ends stay."""
    segs = q.__dict__.get("_segs", [])
    if not segs:
        return
    counters, figs, low_inst = MOTION[rid]
    hs = M.chunks(q, segs)
    nb = q.p.bars
    env = env_of(nb, 0.5, floor=-36.0)
    trs = []
    trs.append(M.bass_walk(q, "main", hs, 2 if low_inst != "tuba" else 1, 40, -4.0, inst=low_inst))
    trs.extend(M.counter(q, "main", hs, counters, octv=3, vel=36, gain=-5.0, per_bar=2 if q.p.bar_sec > 3.8 else 1).values())
    trs.extend(M.figure(q, "main", hs, figs, octv=5, vel=30, gain=-7.0).values())
    for t in trs:
        q.swell(t, env)


# round 8: each region's own palette and FORM. (counter-line instruments by variant, bell figures, bass instrument and articulation, octave overrides, the bars in which each
# layer sounds: through-composed, call and response, ostinato-built ...)
IDENT = {
    "thornwood": dict(counters=("bassoon", "bass_clarinet", "cello_solo", "bassoon"), figs=("glockenspiel", "wine_glass"), low=("bass_ens", "pizz"), octs={"bass_clarinet": 4, "bassoon": 2},
                      form={"walk": [(0, 44)], "counter": [(10, 44)], "figure": [(20, 40)]}),                       # through-composed: layers arrive one by one
    "fen": dict(counters=("alto_flute", "viola_ens", "alto_flute", "cello_solo"), figs=("harp", "celesta"), low=("bass_ens", "sus"), octs={"alto_flute": 4},
                form={"walk": [(0, 28)], "counter": [(6, 12), (16, 22)], "figure": [(3, 6), (12, 16), (22, 28)]}),    # call and response: the flute and the harp answer each other
    "moor": dict(counters=("horn_ens", "violin_ens", "horn_ens", "viola_ens"), figs=("tubular_bells", "celesta"), low=("bass_ens", "sus"), octs={"violin_ens": 5},
                 form={"walk": [(4, 30)], "counter": [(10, 26)], "figure": [(0, 30)]}),                              # ostinato-built: the figure never stops, the lone horn comes late
    "downs": dict(counters=("trumpet", "horn_ens", "trombone", "horn_ens"), figs=("glockenspiel", "celesta"), low=("cello_ens", "sus"), octs={"trumpet": 4},
                  form={"walk": [(0, 28)], "counter": [(4, 24)], "figure": [(8, 28)]}),
    "rift": dict(counters=("trombone", "tuba", "trombone", "horn_ens"), figs=("tubular_bells", "wine_glass"), low=("tuba", "sus"), octs={"tuba": 2},
                 form={"walk": [(0, 24)], "counter": [(6, 18)], "figure": [(12, 24)]}),
    "ossuary": dict(counters=("cello_solo", "bassoon", "horn_ens", "cello_solo"), figs=("celesta", "tubular_bells"), low=("bass_ens", "sus"), octs={"bassoon": 2},
                    form={"walk": [(0, 28)], "counter": [(8, 24)], "figure": [(4, 12), (18, 28)]}),
    "heights": dict(counters=("violin_solo", "trumpet", "violin_solo", "horn_ens"), figs=("celesta", "glockenspiel"), low=("cello_ens", "sus"), octs={"violin_solo": 4, "trumpet": 4},
                    form={"walk": [(6, 28)], "counter": [(2, 26)], "figure": [(0, 14), (18, 28)]}),
    "salt": dict(counters=("violin_solo", "wine_glass", "viola_ens", "violin_solo"), figs=("wine_glass", "celesta"), low=("bass_ens", "sus"), octs={"violin_solo": 4, "wine_glass": 5},
                 form={"walk": [(14, 26)], "counter": [(8, 20)], "figure": [(0, 26)]}),
}


def _motion2(q, rid):
    """The line that always moves (round 6), now per region (round 8): its own instruments and its own form (the bars each layer sounds in)."""
    segs = q.__dict__.get("_segs", [])
    if not segs:
        return
    idt = IDENT[rid]
    hs = M.chunks(q, segs)
    nb = q.p.bars
    env = env_of(nb, 0.5, floor=-36.0)
    low_inst, low_art = idt["low"]
    groups = {"walk": [M.bass_walk(q, "main", hs, 2 if low_inst != "tuba" else 1, 40, -4.0, inst=low_inst, art=low_art)],
              "counter": list(M.counter(q, "main", hs, idt["counters"], octv=3, vel=36, gain=-5.0, per_bar=2 if q.p.bar_sec > 3.8 else 1, octs=idt["octs"]).values()),
              "figure": list(M.figure(q, "main", hs, idt["figs"], octv=5, vel=30, gain=-7.0).values())}
    for g, trs in groups.items():
        wins = idt["form"][g]
        for t in trs:
            t.notes = [n for n in t.notes if any(a * q.bpb <= n[0] < b * q.bpb for a, b in wins)]
            q.swell(t, env)
    if rid == "downs":                    # the downs march: a far snare cadence and a soft timpani under it, with the brass counter-line above
        from compose.cine import grid
        sn = mk(q, "march_snare", "march_snare", art="hit", gain_db=-2.0, sends={"hall": 0.6}, humanize={"ms": 6.0, "vel": 6})
        tp = mk(q, "march_timpani", "timpani", art="hit", gain_db=-4.0, sends={"hall": 0.7}, humanize={"ms": 6.0, "vel": 6})
        for bar in range(6, 26):
            grid(q, sn, bar, "x.x.x.x.x.x.x.xX" if bar % 4 != 3 else "xxxxxxxxXxXxXXXX", 60, 54, art="hit")
            if bar % 2 == 0:
                grid(q, tp, bar, "X...........x...", fit(N(q, 0, 2), 38, 50), 70, art="hit")
        q.swell(sn, env_of(nb, 0.55, floor=-30.0))
    if rid == "rift":                     # the rift's brass clusters are answered by anvils far down
        from compose.cine import grid
        av = mk(q, "anvil_far", "anvil", art="hit", gain_db=-5.0, sends={"hall": 0.9}, humanize={"ms": 20.0, "vel": 6})
        for bar in range(4, 22, 2):
            grid(q, av, bar, "X.....o.....X...", 60, 66, art="hit")


def build_region(rid):
    s = SPECS[rid]
    q = P("region_" + rid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], bpb=s["bpb"], loop=False, role="region", tail=10.0,
          spaces=dict(HALL), seed=sum(map(ord, rid)))
    q.stem("main", "region", 0.0, True, 4.0, mid_db=-2.5)
    q.p.meta = {"palette": s["palette"], "silence": "everything breathes in from silence and back out; single notes never closer than a few bars"}
    BUILD[rid](q, s)
    _sacred(q, s)
    _motion2(q, rid)
    q.p.tracks = [t for t in q.p.tracks if t.notes]
    M.deconflict(conform(q.p))
    return q.p


# --------------------------------------------------------------------------------------------------------------------------------------
def _thornwood(q, s):
    nb, bpb = s["bars"], q.bpb
    segs = foundation(q, [(8, 0, "5"), (8, 1, "b2"), (8, 0, "m"), (4, 1, "b2"), (8, 0, "5"), (8, 5, "m")], env_of(nb, 0.55))
    # bass pizzicati and wood knocks, like boughs under a weight: not a beat, a creak
    bp = mk(q, "bass_thumps", "bass_ens", art="pizz", gain_db=2.0, sends={"hall": 0.5}, humanize={"ms": 30.0, "vel": 8})
    for bar in (10, 12, 15, 17, 19, 24, 26, 29, 31):
        hit(q, bp, bar, [0.0, 1.5, 2.0][bar % 3], N(q, [0, 0, 1, 0][bar % 4], 2), 62 + bar % 3 * 6)
    kn = mk(q, "wood_knocks", "tom_lo", art="hit", gain_db=-2.0, sends={"hall": 0.6}, humanize={"ms": 25.0, "vel": 8})
    for bar, beat in ((12, 1.5), (13, 0.0), (15, 2.0), (19, 1.0), (24, 0.0), (24, 0.5), (27, 1.5), (33, 0.0), (35, 1.0)):
        hit(q, kn, bar, beat, fit(N(q, 0, 3) + (5 if bar % 2 else 0), 44, 54), 56)
    hb = mk(q, "far_heartbeat", "war_drum", art="hit", gain_db=-9.0, sends={"hall": 0.5}, humanize={"ms": 6.0, "vel": 4})
    for bar in range(16, 31):
        hit(q, hb, bar, 0.0, 36, 50)
        hit(q, hb, bar, 0.75, 36, 38)
    q.swell(hb, [(15, -40), (20, -4), (28, -4), (31, -40)])
    ch = mk(q, "men_choir", "choir_oo", legato=True, gain_db=-2.0, sends={"hall": 0.8})
    for bar, n, semis in ((14, 8, [0, 7, 12]), (22, 6, [1, 8, 13]), (28, 6, [0, 7, 15])):
        tone(q, ch, bar, n, semis, 3, 42, "sus+swell" if bar == 28 else "sus")
    q.swell(ch, [(13, -40), (18, -3), (26, -3), (34, -40)])
    hn = mk(q, "horn_pedal", "horn_ens", legato=True, gain_db=-2.0)
    tb = mk(q, "tuba_swell", "tuba", gain_db=-2.0)
    for bar, n in ((20, 4), (32, 4)):
        tone(q, hn, bar, n, [0, 7], 2, 56, "sus+swell", extra=0.0)
        tone(q, tb, bar, n, [0], 1, 60, "sus+swell", extra=0.0)
    hit(q, mk(q, "boom", "war_drum", art="hit", gain_db=-3.0, sends={"hall": 0.7}), 24, 0.0, 36, 84, 4.0)
    hit(q, mk(q, "boom2", "gong_deep", art="hit", gain_db=-9.0, sends={"hall": 0.85}), 36, 0.0, 46, 70, 6.0)
    hit(q, mk(q, "boom3", "war_drum", art="hit", gain_db=-3.0, sends={"hall": 0.7}), 36, 0.0, 36, 92, 4.0)
    tr = mk(q, "timpani_roll", "timpani", art="roll", gain_db=-3.0)
    tr.add(q.beat(30, 0.0), 6.0, N(q, 0, 2) + 12, 70, "roll+swell")
    ce = mk(q, "tune_cello", "cello_solo", legato=True, sends={"hall": 0.7, "chapel": 0.1})
    tune(q, ce, 22, s["tune"], 54, -1)
    hr = mk(q, "tune_horn", "horn_ens", legato=True, sends={"hall": 0.75})
    tune(q, hr, 34, invert(s["tune"], 3), 50, -1)
    vh = mk(q, "creak_harmonics", "violin_ens", art="harm", gain_db=-4.0, sends={"hall": 0.9}, humanize={"ms": 40.0, "vel": 6})
    for bar, semi in ((9, 1), (12, 0), (25, 1), (28, 7), (38, 1)):
        tone(q, vh, bar, 2, [semi], 6, 30, "harm", extra=2.0)
    ar = mk(q, "breath_in_the_boughs", "air", legato=True, gain_db=-3.0, sends={"hall": 0.85})
    tone(q, ar, 2, 7, [1], 4, 50, extra=3.0)
    tone(q, ar, 36, 7, [0, 1], 4, 46, extra=3.0)


def _fen(q, s):
    nb, bpb = s["bars"], q.bpb
    segs = foundation(q, [(8, 0, "m"), (4, 8, "M"), (4, 5, "m"), (4, 0, "5"), (4, 3, "M"), (4, 0, "m")], env_of(nb, 0.5, floor=-36), sub=-1.0, cello=-4.0)
    ch = mk(q, "far_choir", "choir_ah", legato=True, gain_db=-3.0, sends={"hall": 0.9})
    for bar, n, root, qual in segs[1:5]:
        for m in voice(q, root, "m" if qual in ("m",) else "5o", 4, 5):
            if bar < nb:
                ch.add(q.beat(bar, 1.0), n * bpb, m, 36, "sus+swell" if bar == 16 else "sus")
    q.swell(ch, [(7, -40), (12, -3), (22, -4), (27, -40)])
    vl = mk(q, "viola_pad", "viola_ens", legato=True, gain_db=-4.0)
    vn = mk(q, "violin_harm", "violin_ens", art="harm", legato=True, gain_db=-5.0, sends={"hall": 0.9})
    for bar, n, root, qual in segs:
        tone(q, vl, bar, n, [root + k for k in (0, 3 if qual != "M" else 4, 7)], 3, 36, extra=1.0)
        tone(q, vn, bar, n, [root + 7, root + 12 + (3 if qual != "M" else 4)], 5, 30, "harm", beat=2.0, extra=0.0)
    q.swell(vl, env_of(nb, 0.6, floor=-40))
    bl = mk(q, "drowned_bells", "tubular_bells", art="hit", gain_db=-3.0, sends={"hall": 0.95, "chapel": 0.3}, humanize={"ms": 50.0, "vel": 6})
    for bar, beat, semi, octv, vel in ((3, 0, 0, 3, 46), (8, 2, 7, 3, 42), (11, 1, 3, 4, 40), (15, 0, 0, 3, 48), (19, 3, 7, 3, 40), (22, 1, 5, 4, 38), (25, 0, 0, 3, 44)):
        hit(q, bl, bar, beat, N(q, semi, octv), vel, 8.0)
    gl = mk(q, "glass", "wine_glass", legato=True, gain_db=-4.0, sends={"hall": 0.9}, attack=1.2, humanize={"ms": 80.0, "vel": 5})
    for bar, n, semi, octv in ((5, 3, 10, 5), (13, 4, 7, 5), (20, 3, 12, 5), (24, 3, 0, 6)):
        tone(q, gl, bar, n, [semi], octv, 30, extra=2.0)
    ce = mk(q, "celesta", "celesta", art="hit", gain_db=-1.0, sends={"hall": 0.9}, humanize={"ms": 30.0, "vel": 5})
    for bar, toks in ((5, s["tune"]), (17, invert(s["tune"], 3))):
        t = q.beat(bar)
        for deg, dur in toks:
            if t < q.p.beats - 1:
                ce.add(t, 3.0, q.sc.midi(deg) + 12, 42, "hit")
            t += dur * 1.3
    sc_ = mk(q, "cello_solo", "cello_solo", legato=True, sends={"hall": 0.8})
    tune(q, sc_, 11, s["tune"], 50, -1, 1.5)
    rb = mk(q, "turning_over", "rumble", art="hit", gain_db=-4.0, sends={"hall": 0.7})
    hit(q, rb, 13, 0.0, 36, 70, 8.0)
    wd = mk(q, "far_thunder", "war_drum", art="hit", gain_db=-8.0, sends={"hall": 0.9})
    for bar in (9, 17, 23):
        hit(q, wd, bar, 0.0, 36, 52, 5.0)
    ar = mk(q, "water_breath", "air", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    tone(q, ar, 0, 6, [10], 4, 44, extra=3.0)
    tone(q, ar, 21, 6, [8, 10], 4, 42, extra=3.0)


def _moor(q, s):
    nb, bpb = s["bars"], q.bpb
    segs = foundation(q, [(10, 0, "5"), (6, 10, "5"), (6, 5, "5"), (8, 0, "5")], env_of(nb, 0.5), cello=-3.0)
    ar = mk(q, "wind", "air", legato=True, gain_db=-1.0, sends={"hall": 0.8})
    for bar, n, semi, octv, vel in ((0, 8, 7, 3, 58), (6, 8, 0, 4, 54), (14, 9, 7, 4, 56), (22, 8, 0, 3, 56)):
        tone(q, ar, bar, n, [semi], octv, vel, extra=3.0)
    ar2 = mk(q, "wind_hollow", "air", legato=True, gain_db=-4.0, sends={"hall": 0.9}, humanize={"ms": 200.0, "vel": 6})
    for bar, n, semi in ((3, 9, 12), (12, 8, 19), (20, 8, 14)):
        tone(q, ar2, bar, n, [semi], 4, 48, extra=3.0)
    hn = mk(q, "lone_horn", "horn_ens", legato=True, sends={"hall": 0.85}, gain_db=1.0)
    tune(q, hn, 5, s["tune"], 56, -1, 1.2)
    tune(q, hn, 24, invert(s["tune"], 3), 50, -1, 1.2)
    ce = mk(q, "answer_cello", "cello_solo", legato=True, sends={"hall": 0.8})
    tune(q, ce, 16, s["tune"], 50, -1, 1.2)
    fd = mk(q, "frame_drum", "taiko", art="hit", gain_db=-6.0, sends={"hall": 0.8}, humanize={"ms": 8.0, "vel": 5})
    for bar in range(8, 26, 2):
        hit(q, fd, bar, 0.0, fit(N(q, 0, 3), 45, 56), 58, 4.0)
        hit(q, fd, bar, 1.0, fit(N(q, 0, 3), 45, 56), 40, 4.0)
    q.swell(fd, [(7, -40), (12, -2), (22, -2), (27, -40)])
    ch = mk(q, "choir_in_the_wind", "choir_oo", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    for bar, n, semis in ((10, 6, [0, 7, 12]), (18, 6, [10, 14, 17]), (24, 6, [0, 7, 16])):
        tone(q, ch, bar, n, semis, 3, 36)
    q.swell(ch, [(9, -40), (14, -3), (26, -4), (29, -40)])
    bz = mk(q, "distant_brass", "trombone", gain_db=-3.0, sends={"hall": 0.9})
    hit_ = mk(q, "distant_boom", "war_drum", art="hit", gain_db=-7.0, sends={"hall": 0.9})
    tone(q, bz, 20, 3, [0, 7], 2, 52, "sus+swell", extra=0.0)
    hit(q, hit_, 23, 0.0, 36, 70, 5.0)
    vh = mk(q, "high_glint", "violin_ens", art="harm", gain_db=-5.0, sends={"hall": 0.95}, humanize={"ms": 60.0, "vel": 5})
    for bar, semi in ((7, 7), (15, 0), (27, 7)):
        tone(q, vh, bar, 2, [semi], 6, 30, "harm", extra=2.0)


def _downs(q, s):
    nb, bpb = s["bars"], q.bpb
    plan = [(4, 0, "m"), (4, 8, "M"), (4, 3, "M"), (4, 10, "M"), (4, 0, "m"), (4, 8, "M"), (4, 5, "m")]
    segs = foundation(q, plan, env_of(nb, 0.45, floor=-32), sub=-2.0, cello=-1.0)
    hr = mk(q, "horns_chords", "horn_ens", legato=True, gain_db=-2.0, sends={"hall": 0.8})
    vl = mk(q, "violas", "viola_ens", legato=True, gain_db=-3.0)
    vh = mk(q, "violin_harm", "violin_ens", art="harm", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    for i, (bar, n, root, qual) in enumerate(segs):
        if i in (1, 2, 4, 5):
            for m in voice(q, root, qual, 2, 3):
                hr.add(q.beat(bar, 1.0), n * bpb - 1.0, m, 48, "sus+swell" if i in (2, 5) else "sus")
        if i in (0, 3, 4, 6):
            for m in chord(q, root, qual, 3):
                vl.add(q.beat(bar), n * bpb + 1.0, m, 38)
        vh.add(q.beat(bar, 2.0), n * bpb - 2.0, N(q, root + (3 if qual == "m" else 4), 5), 30, "harm")
    tp = mk(q, "timpani_swells", "timpani", art="roll", gain_db=-4.0, sends={"hall": 0.7})
    for bar in (7, 15, 23):
        tp.add(q.beat(bar, 0.0), 4 * bpb, fit(N(q, 0, 2), 41, 50), 66, "roll+swell")
        hit(q, mk(q, "landing_%d" % bar, "war_drum", art="hit", gain_db=-5.0, sends={"hall": 0.7}), bar + 4, 0.0, 36, 74, 4.0)
    th = mk(q, "tune_horn", "horn_ens", legato=True, sends={"hall": 0.8}, gain_db=1.0)
    tune(q, th, 4, s["tune"], 60, -1, 1.1)
    tune(q, th, 21, lift(s["tune"], 2), 56, -1, 1.1)
    tc = mk(q, "tune_cello", "cello_solo", legato=True, sends={"hall": 0.8})
    tune(q, tc, 12, s["tune"], 52, -1, 1.1)
    ch = mk(q, "choir", "choir_ah", legato=True, gain_db=-3.0, sends={"hall": 0.9})
    for bar, n, semis in ((8, 8, [0, 7, 15, 19]), (20, 8, [3, 10, 15, 19])):
        tone(q, ch, bar, n, semis, 3, 38, "sus+swell" if bar == 20 else "sus")
    q.swell(ch, [(7, -40), (12, -2), (26, -3), (28, -40)])
    bl = mk(q, "bell", "tubular_bells", art="hit", gain_db=-6.0, sends={"hall": 0.9, "chapel": 0.3})
    for bar, semi in ((2, 7), (10, 0), (18, 3), (25, 0)):
        hit(q, bl, bar, 0.0, N(q, semi, 4), 38, 8.0)
    ar = mk(q, "heath_wind", "air", legato=True, gain_db=-5.0, sends={"hall": 0.85})
    tone(q, ar, 0, 8, [7], 4, 46, extra=3.0)
    tone(q, ar, 19, 8, [0], 4, 44, extra=3.0)


def _rift(q, s):
    nb, bpb = s["bars"], q.bpb
    plan = [(2, 0, "loc"), (2, 1, "5"), (2, 0, "loc"), (2, 6, "tri"), (2, 0, "loc"), (2, 1, "5"), (2, 3, "5"), (2, 6, "tri"), (1, 0, "loc"), (1, 3, "5"), (2, 1, "5"), (2, 6, "tri"), (2, 0, "5")]    # round 9: the chord moves every two bars (it sat on one for 30 s); 26 Nov: bars 16-17 split (bars 17-19 held one harmony 18 s, the score's longest in a region)
    segs = foundation(q, plan, env_of(nb, 0.5, floor=-30), sub=0.0, bass=1.0)
    tb = mk(q, "tuba", "tuba", legato=True, gain_db=0.0, sends={"hall": 0.7})
    tz = mk(q, "trombones", "trombone", legato=True, gain_db=-1.0, sends={"hall": 0.7})
    hn = mk(q, "horns", "horn_ens", legato=True, gain_db=-1.0, sends={"hall": 0.8})
    boom = mk(q, "boom", "war_drum", art="hit", gain_db=-1.0, sends={"hall": 0.8})
    gong = mk(q, "gong", "gong_deep", art="hit", gain_db=-5.0, sends={"hall": 0.9})
    for bar, n in ((4, 4), (14, 5), (20, 4)):                  # the long swells: each is cut by a hit and a gong
        n1 = n // 2                                            # round 9: the harmony moves half-way through each swell (it stood for 30 s)
        tone(q, tb, bar, n1, [0, 7], 1, 60, "sus+swell", extra=0.0)
        tone(q, tz, bar, n1, [0, 3, 7], 2, 58, "sus+swell", extra=0.0)
        tone(q, hn, bar, n1, [6, 10, 12], 2, 54, "sus+swell", extra=0.0)
        n2 = min(2, n - n1)
        tone(q, tb, bar + n1, n2, [1, 8], 1, 64, "sus+swell", extra=0.0)
        tone(q, tz, bar + n1, n2, [1, 6, 8], 2, 62, "sus+swell", extra=0.0)
        tone(q, hn, bar + n1, n2, [3, 8, 13], 2, 58, "sus+swell", extra=0.0)
        if n - n1 - n2 > 0:                                    # a fifth bar: the harmony turns again
            tone(q, tb, bar + n1 + n2, n - n1 - n2, [0, 6], 1, 66, "sus+swell", extra=0.0)
            tone(q, tz, bar + n1 + n2, n - n1 - n2, [0, 6, 10], 2, 64, "sus+swell", extra=0.0)
            tone(q, hn, bar + n1 + n2, n - n1 - n2, [3, 6, 12], 2, 60, "sus+swell", extra=0.0)
        hit(q, boom, bar + n, 0.0, 36, 100, 5.0)
        hit(q, gong, bar + n, 0.0, 44, 88, 8.0)
    ch = mk(q, "choir_cluster", "choir_morph", legato=True, gain_db=-1.0, sends={"hall": 0.9})
    for bar, n, semis in ((8, 3, [0, 1, 6, 12]), (11, 3, [1, 5, 6, 13]), (16, 2, [0, 3, 6, 13]), (18, 2, [1, 6, 8, 13]), (19, 3, [3, 6, 10, 15]), (20, 4, [0, 6, 12, 18])):
        tone(q, ch, bar, n, semis, 3, 42, "sus+swell" if bar == 20 else "sus")
    q.swell(ch, [(7, -40), (12, -2), (22, -2), (23.5, -40)])
    av = mk(q, "anvil_far", "anvil", art="hit", gain_db=-7.0, sends={"hall": 0.95}, humanize={"ms": 30.0, "vel": 6})
    for bar, beat in ((9, 0), (11, 2), (17, 1)):
        hit(q, av, bar, beat, 60, 60, 4.0)
    rb = mk(q, "rumble", "rumble", art="hit", gain_db=-2.0, sends={"hall": 0.7})
    for bar in (1, 12, 18):
        hit(q, rb, bar, 0.0, 36, 76, 8.0)
    cs = mk(q, "swell_cymbal", "cymbal_swell", art="hit", gain_db=-9.0, sends={"hall": 0.7})
    for bar, n in ((14, 5), (20, 4)):
        cs.add(q.beat(bar), n * bpb, 60, 60, "hit+rev")
    th = mk(q, "tune_horns", "horn_ens", legato=True, sends={"hall": 0.85}, gain_db=1.0)
    tune(q, th, 6, s["tune"], 58, -1, 1.0)
    tune(q, th, 16, invert(s["tune"], 3), 56, -1, 1.0)
    sc_ = mk(q, "scrape", "gong_scrape", art="hit", gain_db=-6.0, sends={"hall": 0.9})
    hit(q, sc_, 3, 0.0, 60, 70, 6.0)
    ar = mk(q, "breath", "air", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    tone(q, ar, 0, 7, [6], 3, 48, extra=3.0)
    tone(q, ar, 17, 6, [0, 6], 3, 46, extra=3.0)


def _ossuary(q, s):
    nb, bpb = s["bars"], q.bpb
    plan = [(8, 0, "5"), (4, 1, "b2"), (4, 0, "m"), (4, 5, "m"), (4, 1, "b2"), (4, 0, "5")]
    segs = foundation(q, plan, env_of(nb, 0.5), sub=-1.0, cello=-4.0)
    og = mk(q, "organ_pedal", "organ", legato=True, gain_db=-1.0, sends={"hall": 0.9, "chapel": 0.3})
    og2 = mk(q, "organ_chords", "organ", legato=True, gain_db=-4.0, sends={"hall": 0.9, "chapel": 0.3})
    for i, (bar, n, root, qual) in enumerate(segs):
        og.add(q.beat(bar), n * bpb + 2, N(q, root, 2), 58)
        og.add(q.beat(bar), n * bpb + 2, N(q, root + 7, 2), 50)
        if i % 2 == 1 or bar > 14:
            for m in chord(q, root, qual if qual != "b2" else "5o", 3):
                og2.add(q.beat(bar, 1.0), n * bpb - 1.0, m, 40)
    q.swell(og, env_of(nb, 0.55, floor=-36))
    q.swell(og2, env_of(nb, 0.6, floor=-40, shoulder=0.3))
    ch = mk(q, "men_choir", "choir_oo", legato=True, gain_db=-1.0, sends={"hall": 0.9, "chapel": 0.3})
    for bar, n, semis in ((6, 6, [0, 7, 12]), (12, 6, [0, 1, 7, 13]), (20, 6, [0, 7, 12, 15])):
        tone(q, ch, bar, n, semis, 3, 44)
    q.swell(ch, [(5, -40), (9, -2), (25, -2), (27, -40)])
    chw = mk(q, "choir_ah_high", "choir_ah", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    tone(q, chw, 14, 8, [0, 7, 12, 19], 4, 36, "sus+swell", extra=0.0)
    bl = mk(q, "toll", "tubular_bells", art="hit", gain_db=-1.0, sends={"hall": 0.9, "chapel": 0.5}, humanize={"ms": 8.0, "vel": 4})
    for bar in (3, 7, 11, 15, 19, 23):
        hit(q, bl, bar, 0.0, N(q, 0, 3) if bar % 8 != 3 else N(q, 7, 3), 62, 10.0)
    tt = mk(q, "tamtam", "gong_deep", art="hit", gain_db=-8.0, sends={"hall": 0.9})
    hit(q, tt, 16, 0.0, 46, 84, 9.0)
    hit(q, tt, 0, 0.0, 46, 60, 9.0)
    bn = mk(q, "bones", "tom_hi", art="hit", gain_db=-2.0, sends={"hall": 0.7, "chapel": 0.4}, humanize={"ms": 40.0, "vel": 8})
    for bar, beat in ((9, 1), (9, 3), (13, 2), (18, 0), (18, 1), (18, 2), (21, 3), (25, 0)):
        hit(q, bn, bar, beat, 64, 50, 2.0)
    hb = mk(q, "grave_drum", "war_drum", art="hit", gain_db=-6.0, sends={"hall": 0.8})
    for bar in (8, 16, 24):
        hit(q, hb, bar, 0.0, 36, 72, 5.0)
    sc_ = mk(q, "tune_cello", "cello_solo", legato=True, sends={"hall": 0.85})
    tune(q, sc_, 8, s["tune"], 48, -1, 1.2)
    bsn = mk(q, "tune_horn", "horn_ens", legato=True, sends={"hall": 0.85})
    tune(q, bsn, 20, invert(s["tune"], 3), 46, -1, 1.2)
    cel = mk(q, "celesta", "celesta", art="hit", gain_db=0.0, sends={"hall": 0.95}, humanize={"ms": 60.0, "vel": 5})
    for bar, semi in ((5, 1), (13, 0), (22, 1)):
        hit(q, cel, bar, 1.0, N(q, semi, 6), 36, 6.0)


def _heights(q, s):
    nb, bpb = s["bars"], q.bpb
    plan = [(4, 0, "lyd"), (4, 5, "5o"), (4, 2, "M"), (4, 0, "5o"), (4, 7, "M"), (4, 5, "M"), (4, 0, "lyd")]
    segs = foundation(q, plan, env_of(nb, 0.5, floor=-32), sub=-3.0, cello=-2.0)
    vh = mk(q, "high_strings", "violin_ens", legato=True, gain_db=-3.0, sends={"hall": 0.9})
    vh2 = mk(q, "violin_harm", "violin_ens", art="harm", legato=True, gain_db=-3.0, sends={"hall": 0.95})
    for i, (bar, n, root, qual) in enumerate(segs):
        if i % 2 == 0:
            for k in (7, 12, 16):
                vh.add(q.beat(bar, 1.0), n * bpb - 1.0, N(q, root + k, 5), 34, "sus+swell")
        vh2.add(q.beat(bar, 2.0), n * bpb - 2.0, N(q, root + 12 + 7, 5), 30, "harm")
    q.swell(vh, env_of(nb, 0.55, floor=-40))
    cl = mk(q, "horn_calls", "horn_ens", legato=True, gain_db=1.0, sends={"hall": 0.85})
    call = [(1, 3), (5, 3), (8, 6)]
    for bar, toks in ((4, call), (14, [(1, 3), (5, 3), (8, 3), (10, 6)]), (24, [(5, 3), (8, 3), (12, 8)])):
        tune(q, cl, bar, toks, 60, -1, 1.0)
    tr = mk(q, "trombone_swell", "trombone", gain_db=-1.0, sends={"hall": 0.85})
    tb = mk(q, "tuba_swell", "tuba", gain_db=-1.0, sends={"hall": 0.8})
    for bar, n in ((10, 4), (20, 4)):
        tone(q, tr, bar, n, [0, 7], 2, 54, "sus+swell", extra=0.0)
        tone(q, tb, bar, n, [0], 1, 56, "sus+swell", extra=0.0)
        hit(q, mk(q, "landing_%d" % bar, "war_drum", art="hit", gain_db=-5.0, sends={"hall": 0.8}), bar + n, 0.0, 36, 82, 5.0)
    tp = mk(q, "thunder_roll", "timpani", art="roll", gain_db=-3.0, sends={"hall": 0.8})
    tp.add(q.beat(6, 0.0), 4 * bpb, fit(N(q, 0, 2), 41, 50), 60, "roll+swell")
    tp.add(q.beat(16, 0.0), 4 * bpb, fit(N(q, 7, 2), 41, 50), 62, "roll+swell")
    ch = mk(q, "soprano_choir", "choir_ah", legato=True, gain_db=-2.0, sends={"hall": 0.95})
    for bar, n, semis in ((8, 8, [0, 7, 16, 19]), (18, 8, [5, 12, 16, 21])):
        tone(q, ch, bar, n, semis, 4, 36, "sus+swell" if bar == 18 else "sus")
    q.swell(ch, [(7, -40), (12, -2), (24, -3), (27, -40)])
    gl = mk(q, "glass", "wine_glass", legato=True, gain_db=-3.0, sends={"hall": 0.95}, attack=1.2, humanize={"ms": 80.0, "vel": 5})
    for bar, n, semi in ((2, 4, 16), (9, 4, 12), (17, 4, 19), (23, 4, 7)):
        tone(q, gl, bar, n, [semi], 5, 32, extra=2.0)
    ce = mk(q, "celesta", "celesta", art="hit", gain_db=-1.0, sends={"hall": 0.95}, humanize={"ms": 30.0, "vel": 5})
    for bar, semi in ((5, 7), (12, 12), (15, 16), (22, 12)):
        hit(q, ce, bar, 0.0, N(q, semi, 6), 40, 6.0)
    ar = mk(q, "cold_air", "air", legato=True, gain_db=-3.0, sends={"hall": 0.9})
    tone(q, ar, 0, 8, [0, 7], 4, 46, extra=3.0)
    tone(q, ar, 20, 8, [0, 7], 4, 44, extra=3.0)
    sc_ = mk(q, "tune_cello", "cello_solo", legato=True, sends={"hall": 0.85})
    tune(q, sc_, 12, s["tune"], 50, 0, 1.2)


def _salt(q, s):
    nb, bpb = s["bars"], q.bpb
    plan = [(8, 0, "sus2"), (6, 7, "5"), (6, 0, "sus2"), (6, 5, "5")]
    segs = foundation(q, plan, env_of(nb, 0.5, floor=-36), sub=0.0, cello=-5.0)
    ar = mk(q, "breath", "air", legato=True, gain_db=-1.0, sends={"hall": 0.85})
    for bar, n, semis, octv in ((1, 9, [0], 4), (8, 9, [7], 4), (17, 8, [0, 7], 4)):
        tone(q, ar, bar, n, semis, octv, 54, extra=3.0)
    gl = mk(q, "glass", "wine_glass", legato=True, gain_db=-2.0, sends={"hall": 0.9}, attack=1.1, humanize={"ms": 100.0, "vel": 5})
    for bar, n, semi, octv in ((3, 4, 0, 5), (6, 4, 7, 5), (11, 5, 2, 5), (15, 4, 12, 5), (19, 4, 7, 5), (22, 3, 0, 6)):
        tone(q, gl, bar, n, [semi], octv, 32, extra=2.0)
    vh = mk(q, "violin_harm", "violin_ens", art="harm", gain_db=-3.0, sends={"hall": 0.95}, humanize={"ms": 80.0, "vel": 5})
    for bar, semi in ((4, 0), (9, 7), (13, 0), (21, 7)):
        tone(q, vh, bar, 2, [semi], 6, 32, "harm", extra=2.0)
    vs = mk(q, "violin_solo", "violin_solo", art="harm", legato=True, sends={"hall": 0.9})
    tune(q, vs, 16, s["tune"], 44, 0, 1.3, "harm")
    ch = mk(q, "choir_oo", "choir_oo", legato=True, gain_db=-3.0, sends={"hall": 0.95})
    for bar, n, semis, octv in ((7, 8, [0, 7, 12], 4), (15, 8, [5, 12, 16], 4)):
        tone(q, ch, bar, n, semis, octv, 34)
    q.swell(ch, [(6, -40), (11, -2), (20, -3), (24, -40)])
    tk = mk(q, "taiko_far", "taiko", art="hit", gain_db=-3.0, sends={"hall": 0.9})
    for bar in (10, 18):
        hit(q, tk, bar, 0.0, fit(N(q, 0, 3), 45, 56), 80, 6.0)
    hit(q, mk(q, "sub_boom", "war_drum", art="hit", gain_db=-4.0, sends={"hall": 0.9}), 10, 0.0, 36, 70, 5.0)
    hit(q, mk(q, "sub_boom2", "war_drum", art="hit", gain_db=-4.0, sends={"hall": 0.9}), 18, 0.0, 36, 70, 5.0)
    sc_ = mk(q, "tune_cello", "cello_solo", legato=True, sends={"hall": 0.9})
    tune(q, sc_, 5, s["tune"], 46, -1, 1.3)
    th = mk(q, "bass_thumps", "bass_ens", art="pizz", gain_db=2.0, sends={"hall": 0.7}, humanize={"ms": 40.0, "vel": 8})
    for bar in (12, 14, 20, 23):
        hit(q, th, bar, 0.0, N(q, 0, 2), 58, 3.0)


SPECS = {
    "thornwood": dict(title="Thornwood", key="D", mode="phrygian", bpm=64, bpb=3, bars=44, tune=[(5, 3), (6, 3), (5, 3), (4, 3), (2, 3), (1, 6)],
                      palette="bass pizzicati and wood knocks, men's choir on a flat second, a horn call"),
    "fen": dict(title="The Fen", key="D", mode="aeolian", bpm=84, bpb=6, bars=28, tune=[(3, 2), (5, 2), (4, 2), (2, 4), (3, 2), (1, 6)],
                palette="drowned bells, glass, far women's choir, a slow turning pulse"),
    "moor": dict(title="The Moor", key="A", mode="dorian", bpm=62, bpb=5, bars=30, tune=[(5, 3), (6, 1), (5, 2), (3, 2), (4, 2), (3, 1), (2, 1), (1, 5)],
                 palette="wind, a lone horn, empty fifths, a frame drum heartbeat"),
    "downs": dict(title="The Downs", key="D", mode="aeolian", bpm=92, bpb=4, bars=28, tune=[(1, 2), (2, 1), (3, 2), (5, 3), (4, 1), (3, 2), (2, 2), (1, 3)],
                  palette="horns and low strings in slow minor, timpani swells"),
    "rift": dict(title="The Ashen Rift", key="D", mode="locrian", bpm=40, bpb=4, bars=24, tune=[(1, 4), (5, 2), (4, 6)],
                 palette="tuba, trombones, sub, choir cluster, gong and anvil, long brass swells"),
    "ossuary": dict(title="The Ossuary", key="D", mode="phrygian", bpm=46, bpb=4, bars=28, tune=[(1, 4), (2, 2), (1, 2), (7, 4), (1, 6)],
                    palette="pipe organ, men's choir, a tolled bell, bones, a tam-tam"),
    "heights": dict(title="The Heights", key="D", mode="lydian", bpm=58, bpb=3, bars=28, tune=[(1, 3), (5, 3), (8, 6)],
                    palette="high strings and glass, horn calls, soprano choir, timpani thunder"),
    "salt": dict(title="The Salt Flats", key="D", mode="dorian", bpm=84, bpb=7, bars=26, tune=[(1, 3), (3, 1), (2, 2), (5, 4), (4, 2), (3, 2), (1, 4)],
                 palette="breath and glass over a deep sub, a violin harmonic, a taiko hit once in a long while"),
}
# the gothic layer per region: organ (kind, velocity), chants (bar, chant, vel, stretch), voice (bar, vel, octave, stretch), ritual drum (bar, beat, vel),
# sub drops (bar, beat, midi)
SAC = {
    "thornwood": dict(organ=None, chants=[(10, "c", 46, 1.6), (26, "c", 50, 1.5)], voice=[(30, 40, 0, 1.6)], drum=[(18, 0, 64), (21, 0, 60), (24, 0, 66), (27, 0, 60), (30, 0, 66)],
                      subdrop=[(24, 0, 36), (36, 0, 36)], chant_db=0.0, drum_db=-2.0),
    "fen": dict(organ=None, chants=[], voice=[(7, 40, 0, 1.7), (19, 38, 0, 1.7)], drum=[], subdrop=[(9, 0, 36), (23, 0, 36)], voice_db=3.0),
    "moor": dict(organ=None, chants=[(12, "b", 44, 1.5)], voice=[(3, 46, 0, 1.6), (19, 44, 0, 1.5)], drum=[(9, 0, 60), (11, 0, 54), (13, 0, 60), (15, 0, 54), (23, 0, 70)],
                 subdrop=[(23, 0, 36)], drum_db=-3.0),
    "downs": dict(organ=None, chants=[(5, "b", 54, 1.2), (17, "a", 58, 1.2)], voice=[], drum=[(20, 0, 70), (20, 2, 56), (21, 0, 70), (21, 2, 56), (22, 0, 76), (23, 0, 80)],
                  subdrop=[(11, 0, 36), (19, 0, 36), (27, 0, 38)], drum_db=-1.0),
    "rift": dict(organ=("16", 72), chants=[(2, "c", 66, 1.8), (10, "c", 70, 1.8), (16, "a", 70, 1.6)], voice=[], drum=[(9, 0, 80), (11, 0, 70), (17, 0, 84)],
                 subdrop=[(8, 0, 36), (18, 0, 36), (24, 0, 36)], sub_db=6.0, organ_db=3.0, chant_db=1.5, drum_db=0.0),
    "ossuary": dict(organ=None, chants=[(2, "c", 62, 1.6), (12, "c", 64, 1.6), (20, "a", 64, 1.6)], voice=[(16, 46, 0, 1.5)], drum=[(8, 0, 70), (16, 0, 74), (24, 0, 70)],
                    subdrop=[(8, 0, 36), (16, 0, 36)], chant_db=1.0),
    "heights": dict(organ=None, chants=[(14, "b", 56, 1.2)], voice=[(1, 52, 1, 1.4), (21, 52, 1, 1.4)], drum=[(21, 0, 62), (22, 0, 66), (23, 0, 74)],
                    subdrop=[(14, 0, 36), (24, 0, 36)], voice_db=2.0),
    "salt": dict(organ=("16", 48), chants=[], voice=[(2, 42, 0, 1.6), (14, 44, 0, 1.6)], drum=[(10, 0, 64), (18, 0, 64)], subdrop=[(10, 0, 36), (18, 0, 36)], organ_db=-2.0, voice_db=3.0),
}
BUILD = {"thornwood": _thornwood, "fen": _fen, "moor": _moor, "downs": _downs, "rift": _rift, "ossuary": _ossuary, "heights": _heights, "salt": _salt}
