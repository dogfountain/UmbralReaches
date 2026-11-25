"""Stingers: short composed phrases the director lays over the bed on a bar line (stinger_<what>), dark cinematic like the rest of the score.
One stem, not looped, with a long tail. They keep to the key of the act's suite where they can, so they sit in the bed instead of cutting it.

  victory    D ionian  a deep drum and gong, the Hearth motif in low horns over trombones, a choir opening on D major, bells rising: hope, hard won
  defeat     D aeolian a slow drum, low brass sinking onto the root, cellos falling 5 4 3 2 1, a gong, a men's choir dying out
  act        A aeolian the peal rung up from the bottom, a fifth drone in low horns and sub, a choir, a timpani roll and a hit
  discovery  D lydian  celesta, glass and a soprano choir over held strings and a bell: a place found
  quest      D dorian  three celesta notes and a low cello and horn answer over a soft drum: one step"""
from compose.dsl import P, MP, MF, F, stretch
from compose.cine import chant, organ_floor, sub_under, conform, N, fit, low, chord, voice, line, QUAL
from compose.suites import HEARTH_A, PEAL_A

HALL = {"hall": {"rt60": 6.0, "predelay": 0.03, "damp": 0.55, "brightness": 0.5}, "chapel": {"rt60": 3.0, "predelay": 0.02, "damp": 0.5, "brightness": 0.55}}


def _p(pid, title, key, mode, bpm, bars):
    q = P(pid, title, key, mode, bpm, bars, loop=False, role="stinger", tail=5.0, spaces=dict(HALL), seed=sum(map(ord, pid)))
    q.stem("main", "stinger", 0.0, True, 4.0)
    global _LAST
    _LAST = q
    return q


def _t(q, name, inst, **kw):
    kw.setdefault("sends", {"hall": 0.6})
    return q.track(name, inst, "main", **kw)


def _extras(sid, q):
    """The sacred and martial layer: sub drops, organ pedal, a men's choir chanting, field drum and snare, a solo voice."""
    sc = q.sc
    drum = lambda n, i, g=0.0, **k: _t(q, n, i, art="hit", gain_db=g, humanize={"ms": 0.0, "vel": 0}, **k)
    if sid == "stinger_victory":
        sub_under(q, "main", [(0, 0.0, N(q, 0, 1) + 12)], vel=112, gain=6.0, dur=8.0)
        chant(q, "main", 0, HEARTH_A, beat=1.0, vel=92, oct_=-1, name="men", gain=1.0, scale=1.0)
        sn = drum("snare_roll", "march_snare", 0.0, sends={"hall": 0.3})
        for k in range(8):
            sn.add(q.beat(0, 3.0 + k * 0.125), 0.25, 60, 50 + k * 6, "hit")
        drum("field", "field_drum", 1.0, sends={"hall": 0.5}).add(q.beat(0, 0.0), 4.0, 60, 110, "hit")
        og = q.track("tuba_pedal", "tuba", "main", legato=True, gain_db=0.0, sends={"hall": 0.7})
        og.add(q.beat(0), 6 * 4, 38, 80)
    elif sid == "stinger_defeat":
        sub_under(q, "main", [(0, 0.0, N(q, 0, 1) + 12)], vel=118, gain=7.0, dur=10.0)
        vs = _t(q, "voice", "voice_solo", legato=True, sends={"hall": 0.95, "chapel": 0.3}, gain_db=3.0)
        line(q, vs, 0, [(5, 3), (3, 3), (2, 3), (1, 6)], beat=2.0, vel=62, oct_=0, scale=1.0)
        og = q.track("tuba_pedal", "tuba", "main", legato=True, gain_db=1.0, sends={"hall": 0.8})
        og.add(q.beat(0), 5 * 4, 38, 84)
        drum("field", "field_drum", 2.0, sends={"hall": 0.6}).add(q.beat(0, 2.0), 4.0, 60, 100, "hit")
    elif sid == "stinger_act":
        sub_under(q, "main", [(5, 0.0, N(q, 0, 1) + 12), (0, 0.0, N(q, 0, 1) + 12)], vel=112, gain=6.0, dur=8.0)
        chant(q, "main", 1, [(1, 2), (5, 2), (8, 2), (7, 1), (5, 3)], beat=0.0, vel=88, oct_=-1, name="men", gain=1.0, scale=0.9)
        og = q.track("tuba_pedal", "tuba", "main", legato=True, gain_db=0.0, sends={"hall": 0.8})
        og.add(q.beat(0), 6 * 4, N(q, 0, 2), 80)
        drum("field", "field_drum", 1.0, sends={"hall": 0.5}).add(q.beat(5, 0.0), 4.0, 60, 112, "hit")
    elif sid == "stinger_discovery":
        vs = _t(q, "voice", "voice_solo", legato=True, sends={"hall": 0.95, "chapel": 0.3}, gain_db=2.0)
        line(q, vs, 0, [(5, 2), (8, 1), (9, 3)], beat=0.5, vel=58, oct_=0, scale=1.0)
        sub_under(q, "main", [(0, 0.0, N(q, 0, 1) + 12)], vel=80, gain=3.0, dur=6.0)
    elif sid == "stinger_quest":
        chant(q, "main", 0, [(1, 1), (5, 1), (8, 2)], beat=0.0, vel=70, oct_=-1, name="men", gain=0.0, scale=1.0)
        sub_under(q, "main", [(0, 0.0, N(q, 0, 1) + 12)], vel=84, gain=4.0, dur=4.0)


def build_stinger(sid):
    globals()["_" + sid]()
    _extras(sid, _LAST)
    from compose import motion as M
    return M.orchestrate(conform(_LAST.p))


def _stinger_victory():
    q = _p("stinger_victory", "Victory", "D", "ionian", 72, 6)
    sc = q.sc
    wd = _t(q, "drum", "war_drum", art="hit", gain_db=-1.0, humanize={"ms": 0.0, "vel": 0})
    wd.add(q.beat(0), 4.0, 36, 100, "hit")
    gg = _t(q, "gong", "gong_deep", art="hit", gain_db=-8.0, sends={"hall": 0.8})
    gg.add(q.beat(0), 8.0, 46, 80, "hit")
    sb = _t(q, "sub", "sub", legato=True, gain_db=-2.0, sends={"hall": 0.1})
    sb.add(q.beat(0), 6 * 4 + 2, N(q, 0, 1) + 12, 70)
    hh = _t(q, "horns", "horn_ens", legato=True, gain_db=1.0)
    line(q, hh, 0, stretch(HEARTH_A, 1.0), beat=1.0, vel=F + 6, oct_=-1)
    tz = _t(q, "trombones", "trombone", legato=True, gain_db=-2.0)
    for m in (N(q, 0, 2), N(q, 7, 2), N(q, 12, 2)):
        tz.add(q.beat(0, 1.0), 14.0, m, 74, "sus+swell")
    bs = _t(q, "basses", "bass_ens", legato=True)
    bs.add(q.beat(0), 6 * 4 + 1, N(q, 0, 2), 62)
    vc = _t(q, "cellos", "cello_ens", legato=True, gain_db=-2.0)
    for m in (N(q, 0, 2), N(q, 7, 2), N(q, 4, 3)):
        vc.add(q.beat(0), 6 * 4, m, 56)
    ch = _t(q, "choir", "choir_ah", legato=True, gain_db=-1.0, sends={"hall": 0.85})
    for m in (N(q, 0, 3), N(q, 7, 3), N(q, 12, 3), N(q, 16, 3), N(q, 19, 3)):
        ch.add(q.beat(1, 2.0), 17.0, m, 56, "sus+swell")
    bl = _t(q, "bells", "tubular_bells", art="hit", gain_db=-3.0, sends={"hall": 0.9})
    for k, d in enumerate((0, 4, 7, 12)):
        bl.add(q.beat(2, 1.0 + k * 1.5), 8.0, N(q, d, 5), 56, "hit")
    ce = _t(q, "celesta", "celesta", art="hit", gain_db=-2.0, sends={"hall": 0.9})
    for k, d in enumerate((0, 7, 12, 16)):
        ce.add(q.beat(3, 0.5 + k * 1.0), 6.0, N(q, d, 6), 44, "hit")
    tp = _t(q, "timpani", "timpani", art="hit", gain_db=-3.0)
    tp.add(q.beat(4, 0.0), 4.0, fit(N(q, 0, 2), 41, 50), 78, "hit")
    return q.p


def _stinger_defeat():
    q = _p("stinger_defeat", "Defeat", "D", "aeolian", 60, 5)
    sc = q.sc
    wd = _t(q, "drum", "war_drum", art="hit", gain_db=0.0, humanize={"ms": 0.0, "vel": 0})
    wd.add(q.beat(0), 4.0, 36, 108, "hit")
    wd.add(q.beat(2, 0.0), 4.0, 36, 74, "hit")
    gg = _t(q, "gong", "gong_deep", art="hit", gain_db=-5.0, sends={"hall": 0.9})
    gg.add(q.beat(0), 9.0, 44, 90, "hit")
    tz = _t(q, "trombones", "trombone", legato=True, gain_db=0.0)
    for m in (N(q, 0, 2), N(q, 7, 2), N(q, 3, 3)):
        tz.add(q.beat(0, 0.5), 10.0, m, 74, "sus+fall")
    tb = _t(q, "tuba", "tuba", legato=True, gain_db=-1.0)
    tb.add(q.beat(0, 0.5), 14.0, low(q, 0, 28), 78, "sus+fall")
    vc = _t(q, "cellos", "cello_ens", legato=True, sends={"hall": 0.7})
    for k, d in enumerate((7, 5, 3, 2, 0)):                              # 5 4 3 2 1 falling to the root
        vc.add(q.beat(0, 1.0 + k * 3.0), 5.0, N(q, d, 3), 62 - k * 3)
    bs = _t(q, "basses", "bass_ens", legato=True)
    bs.add(q.beat(0, 4.0), 16.0, N(q, 0, 2), 62, "sus+fall")
    sb = _t(q, "sub", "sub", legato=True, gain_db=-2.0, sends={"hall": 0.1})
    sb.add(q.beat(0), 5 * 4, N(q, 0, 1) + 12, 66, "sus+fall")
    ch = _t(q, "choir", "choir_oo", legato=True, sends={"hall": 0.9}, gain_db=-3.0)
    for m in (N(q, 0, 3), N(q, 7, 3), N(q, 3, 4)):
        ch.add(q.beat(1), 14.0, m, 46, "sus+fall")
    rb = _t(q, "rumble", "rumble", art="hit", gain_db=-3.0, sends={"hall": 0.7})
    rb.add(q.beat(0, 0.0), 8.0, 36, 76, "hit")
    bl = _t(q, "bell", "tubular_bells", art="hit", gain_db=-5.0, sends={"hall": 0.95})
    bl.add(q.beat(2, 2.0), 8.0, N(q, 0, 3), 44, "hit")
    return q.p


def _stinger_act():
    q = _p("stinger_act", "A New Act", "A", "aeolian", 80, 6)
    sc = q.sc
    bl = _t(q, "peal", "tubular_bells", art="hit", sends={"hall": 0.9}, humanize={"ms": 20.0, "vel": 4}, gain_db=-1.0)
    for k, d in enumerate([0, 7, 12, 14, 19, 24]):
        bl.add(q.beat(0, 0.5 + k * 1.6), 10.0, N(q, d, 3), 54 + k * 5, "hit")
    dr = _t(q, "fifth", "horn_ens", legato=True, gain_db=-1.0)
    for m in (N(q, 0, 2), N(q, 7, 2), N(q, 12, 2)):
        dr.add(q.beat(0), 20.0, m, 62, "sus+swell")
    sb = _t(q, "sub", "sub", legato=True, gain_db=-1.0, sends={"hall": 0.1})
    sb.add(q.beat(0), 6 * 4, N(q, 0, 1) + 12, 70)
    tz = _t(q, "trombones", "trombone", gain_db=-2.0)
    for m in (N(q, 0, 2), N(q, 7, 2)):
        tz.add(q.beat(1), 12.0, m, 70, "sus+swell")
    ch = _t(q, "choir", "choir_ah", legato=True, sends={"hall": 0.9}, gain_db=-2.0)
    for m in (N(q, 0, 3), N(q, 7, 3), N(q, 12, 3), N(q, 19, 3)):
        ch.add(q.beat(2), 16.0, m, 56, "sus+swell")
    tp = _t(q, "roll", "timpani", art="roll", gain_db=-3.0)
    tp.add(q.beat(2, 0.0), 12.0, fit(N(q, 0, 2), 41, 50), 74, "roll+swell")
    wd = _t(q, "drum", "war_drum", art="hit", gain_db=-1.0, humanize={"ms": 0.0, "vel": 0})
    wd.add(q.beat(5, 0.0), 4.0, 36, 100, "hit")
    gg = _t(q, "gong", "gong_deep", art="hit", gain_db=-7.0, sends={"hall": 0.8})
    gg.add(q.beat(5, 0.0), 8.0, 46, 84, "hit")
    cs = _t(q, "riser", "cymbal_swell", art="hit", gain_db=-8.0)
    cs.add(q.beat(3, 0.0), 8.0, 60, 70, "hit+rev")
    return q.p


def _stinger_discovery():
    q = _p("stinger_discovery", "A Place Found", "D", "lydian", 76, 3)
    sc = q.sc
    ce = _t(q, "celesta", "celesta", art="hit", sends={"hall": 0.85}, gain_db=1.0)
    for k, d in enumerate((0, 7, 12, 14)):
        ce.add(q.beat(0, k * 0.75), 6.0, N(q, d, 6), 56, "hit")
    gl = _t(q, "glass", "wine_glass", legato=True, gain_db=-3.0, sends={"hall": 0.9}, attack=0.6)
    for m in (N(q, 19, 5), N(q, 14, 5)):
        gl.add(q.beat(0, 1.0), 9.0, m, 40, "sus")
    ch = _t(q, "choir", "choir_ah", legato=True, sends={"hall": 0.9}, gain_db=-2.0)
    for m in (N(q, 12, 3), N(q, 19, 3), N(q, 24, 3), N(q, 26, 3)):
        ch.add(q.beat(0, 1.0), 10.0, m, 50, "sus+swell")
    st = _t(q, "strings", "viola_ens", legato=True, gain_db=-3.0)
    for m in (N(q, 0, 3), N(q, 7, 3), N(q, 12, 3)):
        st.add(q.beat(0), 11.0, m, 44, "sus+swell")
    sb = _t(q, "sub", "sub", legato=True, gain_db=-4.0, sends={"hall": 0.1})
    sb.add(q.beat(0), 12.0, N(q, 0, 1) + 12, 60)
    bl = _t(q, "bell", "tubular_bells", art="hit", gain_db=-4.0, sends={"hall": 0.9})
    bl.add(q.beat(0, 2.0), 8.0, N(q, 12, 4), 50, "hit")
    return q.p


def _stinger_quest():
    q = _p("stinger_quest", "A Step", "D", "dorian", 84, 2)
    sc = q.sc
    ce = _t(q, "celesta", "celesta", art="hit", sends={"hall": 0.7}, gain_db=1.0)
    for k, d in enumerate((0, 7, 14)):
        ce.add(q.beat(0, k * 0.5), 5.0, N(q, d, 6), 60, "hit")
    vc = _t(q, "cello", "cello_solo", legato=True, sends={"hall": 0.7}, gain_db=-1.0)
    line(q, vc, 0, [(None, 2.0), (4, 1.0), (1, 4.0)], vel=56, oct_=-1)
    hn = _t(q, "horn", "horn_ens", legato=True, sends={"hall": 0.7}, gain_db=-4.0)
    hn.add(q.beat(0, 3.0), 6.0, N(q, 0, 2), 50, "sus+swell")
    wd = _t(q, "drum", "war_drum", art="hit", gain_db=-5.0, humanize={"ms": 0.0, "vel": 0})
    wd.add(q.beat(0, 2.0), 4.0, 36, 70, "hit")
    sb = _t(q, "sub", "sub", legato=True, gain_db=-5.0, sends={"hall": 0.1})
    sb.add(q.beat(0, 2.0), 8.0, N(q, 0, 1) + 12, 56)
    return q.p


STINGERS = ["stinger_victory", "stinger_defeat", "stinger_act", "stinger_discovery", "stinger_quest"]
