"""The interiors' own music: a piece for each room the director detects (Ambience.reverb_zone: hall, crypt, cave), sparse and steady, three stems that
share the names of the suites' beds (bed_low, bed_mid, bed_high) so score_director.gd drives them like any bed. 16 bars, looped; quiet (the interior's
own ambience bed plays under it) and in the key of the world (D) so a hand-over from the act's suite on a bar line is in key.

  interior_hall   D aeolian, 50 bpm   a low organ (16' and 32' pedal) on D, B flat, D; a men's choir swelling twice; a solo voice sings its line; a bell tolled
  interior_crypt  D phrygian, 44 bpm  a 32' pedal and a sub on D, the flat second leaning on it; a men's murmur far down; bones knocked; one cold glass note
  interior_cave   D dorian, 46 bpm    a sub and a cello fifth for a drone; a breath of air on the fifth; single drops of tone (celesta, glock, glass) in the dark

Long notes cross the loop point (a note that starts late and runs past the end is folded onto the start by the renderer), and nothing is struck in the
first two bars, so the loop has no seam."""
from compose.dsl import P
from compose.cine import N, low, subnote, conform, line, QUAL
from compose import lines as L

HALL = {"hall": {"rt60": 9.0, "predelay": 0.05, "damp": 0.6, "brightness": 0.42}, "chapel": {"rt60": 4.0, "predelay": 0.02, "damp": 0.5, "brightness": 0.5}}

SPECS = {
    "interior_hall": dict(title="A Stone Hall", key="D", mode="aeolian", bpm=50),
    "interior_crypt": dict(title="A Crypt", key="D", mode="phrygian", bpm=44),
    "interior_cave": dict(title="A Cave", key="D", mode="dorian", bpm=46),
}
INTERIORS = list(SPECS)


def _piece(pid):
    s = SPECS[pid]
    q = P(pid, s["title"], s["key"], s["mode"], s["bpm"], 16, role="interior", tail=16.0, spaces=dict(HALL), seed=sum(map(ord, pid)))
    for name in ("bed_low", "bed_mid", "bed_high"):
        q.stem(name, "bed", 0.0, True, 2.0 if name == "bed_high" else 0.0, mid_db=-3.0 if name != "bed_low" else 0.0)
    return q


def _tr(q, name, inst, stem, **kw):
    kw.setdefault("sends", {"hall": 0.8})
    return q.track(name, inst, stem, **kw)


def _drone(q, tr, plan, octv, vel, extra=2.0, semis=(0,)):
    """plan [(bar, bars, root)]: held tones; the last one starts late and runs past the end, so it wraps onto the first (which starts at bar 2)."""
    for bar, n, root in plan:
        for k in semis:
            tr.add(q.beat(bar), n * q.bpb + extra, N(q, root + k, octv), vel)


def _hall(q):
    plan = [(2, 8, 0), (10, 4, 8), (14, 4, 0)]
    p16 = _tr(q, "organ_pedal", "organ_pedal", "bed_low", legato=True, gain_db=2.0)
    p32 = _tr(q, "organ32", "organ32", "bed_low", legato=True, gain_db=1.0, sends={"hall": 0.6})
    sub = _tr(q, "sub", "sub", "bed_low", legato=True, gain_db=7.0, sends={"hall": 0.1})
    for bar, n, root in plan:
        r = low(q, root, 36)
        p16.add(q.beat(bar), n * q.bpb + 2.0, r, 56)
        p16.add(q.beat(bar), n * q.bpb + 2.0, r + 7, 46)
        p32.add(q.beat(bar), n * q.bpb + 2.0, r, 58)
        sub.add(q.beat(bar), n * q.bpb + 2.0, subnote(q, root), 66)
    oc = _tr(q, "organ_chords", "organ_loud", "bed_mid", legato=True, gain_db=-4.0, sends={"hall": 0.9})
    ch = _tr(q, "men_choir", "choir_oo", "bed_mid", legato=True, gain_db=0.0, sends={"hall": 0.9})
    for bar, n, root in ((4, 5, 0), (10, 5, 8)):
        for m in (N(q, root, 3), N(q, root + 7, 3), N(q, root + 12, 3)):
            ch.add(q.beat(bar), n * q.bpb, m, 40, "sus+swell")
        for m in (N(q, root, 3), N(q, root + 7, 3)):
            oc.add(q.beat(bar), n * q.bpb, m, 40)
    vs = _tr(q, "solo_voice", "voice_solo", "bed_high", legato=True, sends={"hall": 0.95, "chapel": 0.3}, gain_db=2.0)
    for bar in (5, 11):
        line(q, vs, bar, L.LINES["interior_hall"]["v"], vel=46, oct_=0, scale=1.3)
    bl = _tr(q, "toll", "tubular_bells", "bed_high", art="hit", gain_db=-3.0, sends={"hall": 0.9, "chapel": 0.4})
    for bar, semi in ((3, 0), (9, 7), (14, 0)):
        bl.add(q.beat(bar), 8.0, N(q, semi, 4), 52, "hit")
    gl = _tr(q, "glass", "wine_glass", "bed_high", legato=True, gain_db=-5.0, sends={"hall": 0.9}, attack=1.0)
    gl.add(q.beat(7, 1), 10.0, N(q, 19, 5), 28)


def _crypt(q):
    plan = [(2, 8, 0), (10, 4, 1), (14, 4, 0)]
    p32 = _tr(q, "organ32", "organ32", "bed_low", legato=True, gain_db=3.0, sends={"hall": 0.6})
    sub = _tr(q, "sub", "sub", "bed_low", legato=True, gain_db=8.0, sends={"hall": 0.1})
    bas = _tr(q, "basses", "bass_ens", "bed_low", legato=True, gain_db=4.0)
    for bar, n, root in plan:
        r = low(q, root, 36)
        p32.add(q.beat(bar), n * q.bpb + 2.0, r, 60)
        sub.add(q.beat(bar), n * q.bpb + 2.0, subnote(q, root), 68)
        bas.add(q.beat(bar), n * q.bpb + 2.0, subnote(q, root) + 12, 52)
    cl = _tr(q, "cold_cluster", "choir_oo", "bed_mid", legato=True, gain_db=-2.0, sends={"hall": 0.9})
    for bar, n in ((5, 4), (11, 4)):
        for m in (N(q, 0, 2), N(q, 1, 3), N(q, 7, 3)):
            cl.add(q.beat(bar), n * q.bpb, m, 38, "sus+swell")
    from compose.cine import chant
    chant(q, "bed_mid", 6, L.get("interior_crypt", "c"), vel=40, oct_=-2, name="murmur", scale=1.7, gain=1.0, send=0.9)
    kn = _tr(q, "bones", "tom_hi", "bed_high", art="hit", gain_db=12.0, sends={"hall": 0.7, "chapel": 0.4}, humanize={"ms": 60.0, "vel": 8})
    for bar, beat in ((3, 1.5), (5, 3.0), (7, 0.5), (8, 2.0), (11, 1.0), (13, 3.5), (14, 2.0)):
        kn.add(q.beat(bar, beat), 2.0, 64 + (bar % 3) * 2, 62 + (bar % 4) * 4, "hit")
    gl = _tr(q, "cold_glass", "wine_glass", "bed_high", legato=True, gain_db=8.0, sends={"hall": 0.95}, attack=1.2)
    gl.add(q.beat(4, 0), 12.0, N(q, 1, 5), 28)
    gl.add(q.beat(4, 0), 12.0, N(q, 0, 5), 26)
    bl = _tr(q, "one_bell", "tubular_bells", "bed_high", art="hit", gain_db=8.0, sends={"hall": 0.95, "chapel": 0.5})
    bl.add(q.beat(9, 0), 10.0, N(q, 0, 3), 50, "hit")


def _cave(q):
    plan = [(2, 8, 0), (10, 4, 7), (14, 4, 0)]
    sub = _tr(q, "sub", "sub", "bed_low", legato=True, gain_db=8.0, sends={"hall": 0.1})
    cel = _tr(q, "cello_fifth", "cello_ens", "bed_low", legato=True, gain_db=0.0, sends={"hall": 0.8})
    bas = _tr(q, "basses", "bass_ens", "bed_low", legato=True, gain_db=3.0)
    for bar, n, root in plan:
        sub.add(q.beat(bar), n * q.bpb + 2.0, subnote(q, root), 66)
        bas.add(q.beat(bar), n * q.bpb + 2.0, subnote(q, root) + 12, 48)
        cel.add(q.beat(bar), n * q.bpb + 2.0, N(q, root, 2), 40)
        cel.add(q.beat(bar), n * q.bpb + 2.0, N(q, root + 7, 2), 36)
    ar = _tr(q, "draught", "air", "bed_mid", legato=True, gain_db=-1.0, sends={"hall": 0.9})
    ar.add(q.beat(4, 0), 5 * q.bpb, N(q, 7, 4), 48)
    ar.add(q.beat(10, 0), 5 * q.bpb, N(q, 0, 4), 44)
    sc = _tr(q, "scrape", "gong_scrape", "bed_mid", art="hit", gain_db=-8.0, sends={"hall": 0.9})
    sc.add(q.beat(7, 0), 6.0, 60, 50, "hit")
    # drops of tone: single notes in the dark, never two near each other, each an instrument of its own
    drops = ((3, 1.0, "celesta", 14, 5), (4, 3.0, "glockenspiel", 21, 5), (6, 2.0, "wine_glass", 7, 5), (8, 0.5, "celesta", 12, 6), (9, 3.0, "glockenspiel", 2, 5),
             (11, 2.0, "celesta", 9, 6), (12, 3.5, "wine_glass", 14, 5), (14, 1.0, "glockenspiel", 7, 5))
    for i, (bar, beat, inst, semi, octv) in enumerate(drops):
        tr = _tr(q, "drop_%d" % i, inst, "bed_high", art="hit" if inst != "wine_glass" else "sus", gain_db=-2.0, sends={"hall": 0.95, "chapel": 0.2})
        tr.add(q.beat(bar, beat), 6.0, N(q, semi, octv), 38 + (i % 3) * 5, "hit" if inst != "wine_glass" else "sus")


PLANS = {"interior_hall": [(2, 8, 0, "5"), (10, 4, 8, "5"), (14, 4, 0, "5")], "interior_crypt": [(2, 8, 0, "5"), (10, 4, 1, "5"), (14, 4, 0, "5")],
         "interior_cave": [(2, 8, 0, "5"), (10, 4, 7, "5"), (14, 4, 0, "5")]}
MOTION = {"interior_hall": (("cello_solo", "viola_ens", "horn_ens"), ("tubular_bells", "celesta"), 36), "interior_crypt": (("cello_solo", "viola_ens"), ("wine_glass", "tubular_bells"), 32),
          "interior_cave": (("viola_ens", "cello_solo"), ("celesta", "glockenspiel", "wine_glass"), 32)}


def _motion(q, pid):
    """Round 6: a line that moves in every room: the chord goes to the fifth, the fourth, the flat seventh every two bars, a bass walks, a counter-line passes between
    instruments, soft bells answer. Nothing starts in the first two bars (a clean loop seam)."""
    from compose import motion as M
    counters, figs, vel = MOTION[pid]
    hs = [h for h in M.chunks(q, PLANS[pid]) if h["b"] < q.p.bars]
    M.bass_walk(q, "bed_low", hs, 2, 38, -4.0)
    hs0 = [{"b": 0, "n": 2, "root": 0, "qual": "5", "v": 3, "i": 3, "c": 0, "last": False}]          # the line runs across the seam (a soft, swelling counter-line: no strike)
    M.counter(q, "bed_mid", hs0 + hs, counters, octv=3, vel=vel, gain=-3.0, per_bar=2)
    M.figure(q, "bed_high", hs, figs, octv=5, vel=vel - 4, gain=-3.0)


BUILD = {"interior_hall": _hall, "interior_crypt": _crypt, "interior_cave": _cave}


def build_interior(pid):
    q = _piece(pid)
    BUILD[pid](q)
    _motion(q, pid)
    q.p.meta = {"palette": "sparse interior piece; stems named like the suites' beds", "rooms": pid}
    q.p.tracks = [t for t in q.p.tracks if t.notes]
    from compose import motion as M
    return M.deconflict(conform(q.p))
