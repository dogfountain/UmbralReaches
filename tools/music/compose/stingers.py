"""Stingers: short composed phrases the director lays over the bed on a bar line (stinger_<what>). One stem, not looped, with a long
tail. They keep to the key of the act's suite where they can, so they sit in the bed instead of cutting it.

  victory    D ionian  the Hearth motif in horns and bells, a harp rising under: the night's small hope
  defeat     D aeolian low strings falling to the root, a tam-tam, a choir dying out
  act        A aeolian the peal rung up from the bottom, the fifth drone, a choir
  discovery  D lydian  a celesta and harp shimmer over two held strings: a place found
  quest      D dorian  three harp notes and a cello answer"""
from compose.dsl import P, MP, MF, F, stretch
from compose.suites import HEARTH_A, PEAL_A

HALL = {"hall": {"rt60": 4.8, "predelay": 0.03, "damp": 0.5, "brightness": 0.6}}


def _p(pid, title, key, mode, bpm, bars):
    q = P(pid, title, key, mode, bpm, bars, loop=False, role="stinger", tail=5.0, spaces=dict(HALL), seed=sum(map(ord, pid)))
    q.stem("main", "stinger", 0.0, True)
    return q


def build_stinger(sid):
    return globals()["_" + sid]()


def _stinger_victory():
    q = _p("stinger_victory", "Victory", "D", "ionian", 72, 6)
    sc = q.sc
    horn = q.track("horns", "horn_ens", "main", legato=True, sends={"hall": 0.6})
    q.line(horn, 0, stretch(HEARTH_A, 1.0), vel=F, oct_=-1)
    bell = q.track("bells", "tubular_bells", "main", gain_db=-3.0, sends={"hall": 0.9})
    for k, d in enumerate([1, 3, 5, 8]):
        bell.add(q.beat(0, 1.0 + k * 1.5), 8.0, sc.midi(d), 60)
    harp = q.track("harp", "harp", "main", sends={"hall": 0.6})
    q.arp(harp, 0, 4, sc.chord(1, "add9", -1) + [sc.midi(8)], step=0.5, vel=50, pattern="up")
    st = q.track("strings", "violin_ens", "main", legato=True, gain_db=-3.0)
    for m in sc.chord(1, "open", 0):
        st.add(q.beat(2), 14.0, m, 56)
    return q.p


def _stinger_defeat():
    q = _p("stinger_defeat", "Defeat", "D", "aeolian", 60, 5)
    sc = q.sc
    vc = q.track("cellos", "cello_ens", "main", legato=True, sends={"hall": 0.7})
    for k, d in enumerate([5, 4, 3, 2, 1]):
        vc.add(q.beat(0, k * 3.0), 5.0, sc.midi(d) - 12, 60 - k * 3)
    bs = q.track("basses", "bass_ens", "main", legato=True)
    bs.add(q.beat(0, 4.0), 16.0, sc.midi(1) - 24, 62)
    tt = q.track("tamtam", "tamtam", "main", art="hit", gain_db=-3.0, sends={"hall": 0.9})
    tt.add(q.beat(0, 0.0), 8.0, 40, 70)
    ch = q.track("choir", "choir_ah", "main", legato=True, sends={"hall": 0.9}, gain_db=-4.0)
    for m in sc.chord(1, "open", 0):
        ch.add(q.beat(1), 14.0, m, 44)
    return q.p


def _stinger_act():
    q = _p("stinger_act", "A New Act", "A", "aeolian", 80, 6)
    sc = q.sc
    bl = q.track("peal", "tubular_bells", "main", sends={"hall": 0.9}, humanize={"ms": 20.0, "vel": 4})
    for k, d in enumerate([1, 5, 8, 10, 12, 15]):
        bl.add(q.beat(0, 0.5 + k * 1.6), 10.0, sc.midi(d) - 12, 54 + k * 5)
    dr = q.track("fifth", "horn_ens", "main", legato=True, gain_db=-5.0)
    for m in sc.fifth(-2):
        dr.add(q.beat(0), 20.0, m, 50)
    ch = q.track("choir", "choir_ah", "main", legato=True, sends={"hall": 0.9}, gain_db=-4.0)
    for m in sc.chord(1, "open", 0):
        ch.add(q.beat(2), 16.0, m, 48)
    return q.p


def _stinger_discovery():
    q = _p("stinger_discovery", "A Place Found", "D", "lydian", 76, 3)
    sc = q.sc
    ce = q.track("celesta", "celesta", "main", sends={"hall": 0.8})
    q.line(ce, 0, [(5, 0.75), (8, 0.75), (9, 0.75), (12, 3.0)], vel=56, oct_=0)
    hp = q.track("harp", "harp", "main", sends={"hall": 0.6})
    q.arp(hp, 0, 2, sc.chord(1, "add9", 0), step=0.5, vel=46, pattern="up")
    st = q.track("strings", "viola_ens", "main", legato=True, gain_db=-4.0)
    for m in sc.chord(1, "open", 0):
        st.add(q.beat(0), 10.0, m, 42)
    return q.p


def _stinger_quest():
    q = _p("stinger_quest", "A Step", "D", "dorian", 84, 2)
    sc = q.sc
    hp = q.track("harp", "harp", "main", sends={"hall": 0.6})
    q.line(hp, 0, [(1, 0.5), (3, 0.5), (5, 1.5)], vel=60, oct_=0)
    vc = q.track("cello", "cello_solo", "main", legato=True, sends={"hall": 0.7}, gain_db=-2.0)
    q.line(vc, 0, [(None, 2.0), (4, 1.0), (1, 4.0)], vel=52, oct_=-1)
    return q.p


STINGERS = ["stinger_victory", "stinger_defeat", "stinger_act", "stinger_discovery", "stinger_quest"]
