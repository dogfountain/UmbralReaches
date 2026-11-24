"""The five boss themes. Each is a looping two-stem piece (base, high) of one tempo and key, so boss_themes.gd can fade "high"
in as the fight heats and the two never drift. Each reuses the act's tune in a new coat, so a boss is part of the same story:

  thornwarden       E phrygian, 6/8 lurch (3 beats a bar): timpani on the one, col legno basses, low horns, the wood tune in the bassoons
  bone_abbot        B phrygian dominant: a pipe organ and a choir chanting, bells tolled on every bar, the tune in the choir
  ascended_warden   D wrong mode: the Hearth motif turned upside down in brass over a driving ostinato; the fallen warden is Aurel's own
  r37_anchoress     A phrygian dominant: high strings over a clanging anvil-pulse; the peal's bell motif gone sharp
  r37_hierarch      C# locrian: the largest: organ, tuba, a full choir, a slow terrible pulse"""
from compose.dsl import P, invert, stretch, lift, F, FF, MF
from compose.suites import HEARTH_A, HEARTH_B, PEAL_A

HALL = {"hall": {"rt60": 4.2, "predelay": 0.03, "damp": 0.5, "brightness": 0.6}}
WOOD = [(5, 3), (6, 3), (5, 3), (4, 3), (2, 3), (1, 6)]

SPECS = {
    "thornwarden": dict(title="Thornwarden", key="E", mode="phrygian", bpm=108, bpb=3, bars=40, prog=[1, 2, 1, 6, 1, 2, 1, 4],
        tune=WOOD, low="cello_ens", mid="bassoon", lead="horn_ens", organ=False, choir=False, bell=False, pulse=[(0, 1.0), (1.5, 0.5)]),
    "bone_abbot": dict(title="The Bone Abbot", key="B", mode="phrygian_dom", bpm=84, bpb=4, bars=32, prog=[1, 2, 1, 7],
        tune=[(1, 4), (2, 2), (3, 2), (5, 4), (4, 2), (3, 2), (1, 4)], low="bass_ens", mid="organ", lead="choir_ah", organ=True, choir=True, bell=True,
        pulse=[(0, 1.0), (2, 0.7)]),
    "ascended_warden": dict(title="The Ascended Warden", key="D", mode="wrong", bpm=96, bpb=4, bars=32, prog=[1, 4, 1, 6],
        tune=invert(HEARTH_A, 3), low="cello_ens", mid="trombone", lead="trumpet", organ=False, choir=True, bell=False,
        pulse=[(0, 1.0), (1, 0.6), (2, 0.9), (3.5, 0.5)]),
    "r37_anchoress": dict(title="The Anchoress", key="A", mode="phrygian_dom", bpm=88, bpb=4, bars=32, prog=[1, 2, 1, 5],
        tune=lift(PEAL_A, 1), low="cello_ens", mid="violin_ens", lead="tubular_bells", organ=False, choir=False, bell=True,
        pulse=[(0, 1.0), (1.5, 0.6), (2.5, 0.8)]),
    "r37_hierarch": dict(title="The Hierarch", key="C#", mode="locrian", bpm=76, bpb=4, bars=32, prog=[1, 2, 5, 2],
        tune=stretch(HEARTH_B, 1.0), low="tuba", mid="organ", lead="choir_ah", organ=True, choir=True, bell=True, pulse=[(0, 1.0), (2, 0.8)]),
}


def build_boss(bid):
    s = SPECS[bid]
    q = P("boss_" + bid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], bpb=s["bpb"], role="boss", tail=4.0, spaces=dict(HALL), seed=sum(map(ord, bid)))
    q.stem("base", "base", 0.0, True)
    q.stem("high", "high", 1.0, False)
    sc, bpb = q.sc, q.bpb
    seg = s["bars"] // len(s["prog"]) if s["bars"] % len(s["prog"]) == 0 else 8
    segs = [(i * seg, seg, s["prog"][i % len(s["prog"])]) for i in range(s["bars"] // seg)]

    def T(name, inst, stem, **kw):
        kw.setdefault("sends", {"hall": 0.4})
        return q.track(name, inst, stem, **kw)

    tim = T("timpani", "timpani", "base", art="hit")
    kick = T("drum", "bass_drum", "base", art="hit", gain_db=-2.0)
    low = T("low_ostinato", s["low"], "base", art="stac" if s["low"] in ("cello_ens", "bass_ens") else "sus")
    brass = T("low_brass", "trombone", "base", legato=True, gain_db=-3.0)
    mid = T("mid_" + s["mid"], s["mid"], "base", legato=True, gain_db=-2.0)
    for b, n, root in segs:
        r = sc.midi(root) - 24
        for bar in range(b, b + n):
            for beat, k in s["pulse"]:
                tim.add(q.beat(bar, beat), 0.5, r, int(98 * k))
                kick.add(q.beat(bar, beat), 0.5, 36, int(96 * k))
            for beat in [i * 0.5 for i in range(bpb * 2)]:
                low.add(q.beat(bar, beat), 0.4 if low.art == "stac" else 0.5, r + 12 + (0 if int(beat * 2) % 4 else 7), 70 if beat % 1 == 0 else 52)
        for m in (sc.midi(root) - 12, sc.midi(root + 4) - 12):
            brass.add(q.beat(b), n * bpb + 0.5, m, 80)
        for m in sc.chord(root, "open", 0):
            mid.add(q.beat(b), n * bpb + 0.5, m, 62)
    # the tune: stated in the lead instrument four times across the loop, each time over a different bar, with rests between
    lead = T("lead_" + s["lead"], s["lead"], "base", legato=True, sends={"hall": 0.6})
    for bar in range(2, s["bars"] - 4, 8):
        q.line(lead, bar, s["tune"], vel=F, oct_=0)
    if s["organ"]:
        og = T("organ_pedal", "organ", "base", gain_db=-4.0, legato=True)
        for b, n, root in segs:
            og.add(q.beat(b), n * bpb + 0.5, sc.midi(root) - 24, 70)
    if s["bell"]:
        bl = T("toll", "tubular_bells", "base", gain_db=-4.0, sends={"hall": 0.8})
        for bar in range(0, s["bars"], 2):
            bl.add(q.beat(bar), 6.0, sc.midi(1) - 12 if bar % 4 == 0 else sc.midi(5) - 12, 62)
    # --- high: the heat ---------------------------------------------------------------------------------------
    sn = T("snares", "snare", "high", art="hit", sends={"hall": 0.25})
    tom = T("toms", "tom", "high", art="hit", gain_db=-2.0)
    vs = T("strings_drive", "violin_ens", "high", art="stac", sends={"hall": 0.25})
    for b, n, root in segs:
        tones = sc.chord(root, "triad", 0)
        for bar in range(b, b + n):
            for beat in [x * 0.5 for x in range(bpb * 2) if x % 2]:
                sn.add(q.beat(bar, beat), 0.25, 38, 70)
            tom.add(q.beat(bar, 0), 0.25, 43, 84)
            tom.add(q.beat(bar, bpb - 1), 0.25, 47, 76)
        q.arp(vs, b, n, tones + [tones[1] + 12], step=0.25, vel=68, pattern="updown", art="stac")
    hl = T("high_lead", "horn_ens" if s["lead"] != "horn_ens" else "trumpet", "high", legato=True, sends={"hall": 0.5})
    for bar in range(6, s["bars"] - 4, 8):
        q.line(hl, bar, stretch(s["tune"], 0.5), vel=FF, oct_=0)
    if s["choir"] or s["organ"]:
        hc = T("high_choir", "choir_ah", "high", legato=True, sends={"hall": 0.7}, gain_db=-2.0)
        for b, n, root in segs:
            for m in sc.chord(root, "open", 1):
                hc.add(q.beat(b), n * bpb + 0.5, m, 84)
    return q.p
