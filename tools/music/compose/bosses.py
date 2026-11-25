"""The five boss themes, each its own builder-plan (round 8: 'there needs to be variance, not the same slop'). Each is a looping two-stem piece (base, high) of one
tempo, meter and key, so boss_themes.gd can fade "high" in as the fight heats and the two never drift. The martial backbone is compose/redwar.py (Red War build
style: snare and field-drum cadences, big timpani, driving low-string ostinatos, heroic brass in unison and octaves, trumpet calls, mournful solo strings, swelling
climaxes); the Taken King's gothic colour (organ, plainchant) is kept for the two liturgical bosses only. What differs, boss by boss:

  thornwarden       E phrygian, 3/4 at 100, 40 bars, OSTINATO-BUILT: pizzicato basses and cellos, col legno wood, low horns and bassoon; the layers arrive one by one
  bone_abbot        B phrygian dominant, 4/4 at 56, 24 bars, LITURGICAL and through-composed: organ and plainchant, trombones and tuba, a bell tolled on every bar
  ascended_warden   D wrong mode, 4/4 at 112, 40 bars, a RELENTLESS MARCH: marcato strings, a snare cadence that never stops, trumpet calls over horns
  r37_anchoress     A phrygian dominant, 7/8 at 132 (seven beats a bar), 28 bars, CALL AND RESPONSE: an anvil pulse, shrieking violins, trumpets answered by strings
  r37_hierarch      C# locrian, 4/4 at 52, 24 bars, THEME AND VARIATIONS: tuba and sub, organ and men's chant, one slow terrible theme turned four ways"""
from compose.dsl import P, F, FF, MF, stretch
from compose.cine import clear_seam, subnote, sparkle, chant, organ_floor, sub_under, conform, N, fit, low, seg_chords, grid, line, silence_gate, QUAL, riser
from compose import lines as L
from compose import motion as M
from compose import redwar as R

HALL = {"hall": {"rt60": 4.6, "predelay": 0.03, "damp": 0.58, "brightness": 0.45}, "chapel": {"rt60": 2.8, "predelay": 0.02, "damp": 0.5, "brightness": 0.55}}

# ---- each boss's own theme, fanfare, lament and rhythm cells --------------------------------------------------------------------------------
BOSS = {
    "thornwarden": dict(
        title="Thornwarden", key="E", mode="phrygian", bpm=100, bpb=3, bars=40, step=0.25,
        plan=[(5, 0, "5"), (5, 1, "b2"), (5, 0, "5"), (5, 8, "M"), (5, 0, "5"), (5, 1, "b2"), (5, 0, "5"), (5, 5, "m")],
        theme=[(5, 3), (6, 3), (5, 3), (4, 3), (2, 3), (1, 6)], vars=("plain", "inv", "lift", "aug"), theme_scale=1.0, brass=("horn_ens", "bassoon"),
        call=[(1, 1), (2, 0.5), (1, 1.5)], lament=[(5, 3), (4, 3), (2, 3), (1, 6)], art="pizz", ost_inst="cello_ens", arp=("viola_ens", "bass_clarinet"), arp_step=0.75,
        ost=("X.xX.xX.xX.x", "X.....xX.xX.", "XxxX.....Xxx"), fill="xxxxxxxxXXXX", cyc=(0, 0, 1, 0, 0, 2),
        bass=("X.....X.o...", "X.....X..o.o"), timp=("X.....x...x.", "X.....X.X..."), snare=(".....x.x..xx", "..x..x.x..xx"), field=("X..x..x.X.x.", "X.....x.X.x."),
        stab=("X.....x.....", "X...........", "X.x.....x..."), brk=(18, 20), brass_hi=True, gothic=False, bass_db=0.0,
        form=[(5, "bass"), (5, "bass ost"), (5, "bass ost timp"), (5, "bass ost timp field"), (5, "bass ost timp field snare theme"), (5, "bass ost timp field snare arp theme fill"),
              (5, "bass ost timp field snare arp stab theme call fill"), (5, "bass ost timp field snare arp stab theme call climax fill")],
        palette="3/4 lurch, ostinato-built: pizzicato basses and cellos, wood knocks, low horns and bassoon, the wood tune turned four ways"),
    "bone_abbot": dict(
        title="The Bone Abbot", key="B", mode="phrygian_dom", bpm=56, bpb=4, bars=24, step=0.25,
        plan=[(4, 0, "5"), (4, 1, "b2"), (4, 0, "5"), (4, 10, "5"), (4, 1, "b2"), (4, 0, "5")],
        theme=[(1, 4), (2, 2), (3, 2), (5, 4), (4, 2), (3, 2), (1, 4)], vars=("plain", "aug", "inv"), theme_scale=1.0, brass=("trombone", "tuba"), theme_trumpet=False,
        call=None, answer=[(5, 2), (4, 2), (3, 2), (2, 2)], answer_inst="cello_ens", lament=[(3, 4), (2, 2), (1, 6)], art="sus", ost_inst="cello_ens", arp=None,
        ost=("X...x...X...x...", "X.x.x...X.x.x...", "X...x.x.X...x.x."), fill="x.x.x.x.xxxxxxxx", cyc=(0, 0, 1, 0),
        bass=("X...x...X...x...", "X.......X...x...", "X.x.....o...X..."), timp=("X.......x.......", "X.......X.......", "X...x...X...x..."), snare=("",), field=("X...x...x...x...", "X.......X...x..."),
        stab=("X...............", "X.......X..."), brk=(16, 18), gothic=True, bass_db=1.0,
        form=[(4, "bass timp"), (4, "ost bass timp theme"), (4, "ost bass timp field answer"), (4, "ost bass timp field stab theme"), (4, "ost bass timp mourn"),
              (4, "ost bass timp field stab theme climax fill")],
        palette="liturgical and through-composed: organ and plainchant, trombones and tuba, a bell on every bar"),
    "ascended_warden": dict(
        title="The Ascended Warden", key="D", mode="wrong", bpm=112, bpb=4, bars=40, step=0.25,
        plan=[(8, 0, "m"), (8, 6, "tri"), (8, 0, "m"), (8, 8, "M"), (8, 0, "m")],
        theme=[(1, 1), (1, 0.5), (3, 0.5), (5, 2), (4, 1), (3, 1), (5, 1.5), (8, 2.5)], vars=("plain", "lift", "plain", "fast"), theme_scale=1.0, brass=("horn_ens", "trombone", "tuba"),
        call=[(5, 0.5), (5, 0.5), (8, 1), (8, 0.5), (10, 1.5)], answer=[(8, 2), (6, 2)], lament=[(5, 3), (3, 3), (1, 5)], art="stac", ost_inst="cello_ens", feel="marc", arp=("violin_ens", "viola_ens"),
        ost=("XoxoXoxoXoxoXoxo", "XoxoxoXoXoxoxoXo", "XxoxXxoxXxoxXxox"), fill="xoxoxoxoxxxxXxXX", cyc=(0, 0, 1, 0, 0, 0, 2, 1),
        bass=("X.o.X.o.X.o.X.o.", "X..oX..oX..oX.o."), timp=("X...X...X...X...", "X...X...X...XxXx"), snare=("x.x.x.x.x.x.x.xX", "x.x.x.x.X.x.x.xX"), field=("X.x.X.x.X.x.X.xX", "X.x.x.x.X.x.x.xX"),
        stab=("X.......x.......", "X...x...X...x...", "X.x.....X.x....."), brk=(22, 24), gothic=False, bass_db=4.0,
        form=[(8, "ost bass timp field snare arp"), (8, "ost bass timp field snare arp stab theme call"), (8, "ost bass timp field snare arp stab theme climax fill"),
              (8, "ost bass timp snare arp theme call"), (8, "ost bass timp field snare arp stab theme call climax fill")],
        palette="a relentless 4/4 march at 112: marcato strings, a snare cadence that never stops, trumpet calls over horns, the theme returning varied"),
    "r37_anchoress": dict(
        title="The Anchoress", key="A", mode="phrygian_dom", bpm=132, bpb=7, bars=28, step=0.5,
        plan=[(4, 0, "5"), (4, 1, "b2"), (4, 0, "5"), (4, 7, "5"), (4, 1, "b2"), (4, 0, "5"), (4, 7, "5")],
        theme=[(1, 1), (5, 1), (8, 2), (7, 1), (5, 2)], vars=("plain", "inv", "plain", "lift"), theme_scale=1.0, brass=("trumpet", "horn_ens"), theme_trumpet=False,
        call=[(8, 1), (8, 1), (10, 2), (9, 1), (8, 2)], answer=[(5, 1), (6, 1), (5, 1), (4, 1), (3, 2)], answer_inst="violin_ens", lament=[(1, 3), (2, 2), (1, 5)],
        art="stac", ost_inst="cello_ens", arp=("violin_ens", "viola_ens"), arp_step=0.5,
        ost=("X.x.X.x.X.x.x.", "X.xxX.x.X.xxx.", "XxxxX.xxX.x.x."), fill="xxxxxxxxxxxxXX", cyc=(0, 1, 0, 0, 1, 0, 2),
        bass=("X.....X.....X.", "X.X...X.X.....", "X.....X.X.X..."), timp=("X.....X.X.....", "X.X...X.X...X."), snare=("..x...x...x.xx", "..x.x.x...x.xx"), field=("X.x...x.X.x...", "X.....x.X.x.x."),
        stab=("X.....X.......", "X.X.....X.X..."), anvil=("X.o.o.X.o.o.o.", "X.X.X.X.X.X.X."), brk=(20, 22), gothic=False, bass_db=5.0,
        form=[(4, "ost bass timp anvil"), (4, "ost bass timp anvil snare theme answer"), (4, "ost bass timp anvil snare arp call"), (4, "mourn anvil"),
              (4, "ost bass timp anvil snare arp stab fill"), (4, "ost bass anvil theme answer climax fill"), (4, "ost bass timp snare arp theme call answer fill")],
        palette="frantic 7/8 at 132, call and response: an anvil pulse, shrieking violins, trumpets answered by strings"),
    "r37_hierarch": dict(
        title="The Hierarch", key="C#", mode="locrian", bpm=52, bpb=4, bars=24, step=0.25,
        plan=[(4, 0, "loc"), (4, 1, "5"), (4, 6, "tri"), (4, 1, "5"), (4, 0, "loc"), (4, 1, "5")],
        theme=[(1, 4), (2, 2), (1, 2), (5, 4), (4, 2), (2, 2)], vars=("plain", "inv", "aug", "lift", "plain"), theme_scale=1.0, brass=("tuba", "trombone", "horn_ens"), theme_trumpet=False,
        call=None, lament=[(1, 4), (2, 2), (1, 6)], art="sus", ost_inst="cello_ens", arp=None,
        ost=("X...x...X...x...", "X...x...X..x.x..", "X.x.....X.x.x.x."), fill="x.x.x.x.xxxxXXXX", cyc=(0, 0, 1, 0),
        bass=("X...x...X...x...", "X.......X...x..."), timp=("X.......X...x...", "X...X...X...X..."), snare=("",), field=("X...x...x...x...", "X...x...X...X..."),
        stab=("X.......", "X.......X.......", "X...x...X..."), brk=(16, 18), gothic=True, bass_db=2.0,
        form=[(4, "bass timp"), (4, "ost bass timp theme"), (4, "ost bass timp field theme"), (4, "ost bass timp field stab theme"), (4, "mourn bass timp"),
              (4, "ost bass timp field stab theme climax fill")],
        palette="crushing and slow, theme and variations: tuba and sub, organ and men's chant, one terrible theme turned four ways"),
}
SPECS = BOSS


def build_boss(bid):
    s = BOSS[bid]
    q = P("boss_" + bid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], bpb=s["bpb"], role="boss", tail=4.0, spaces=dict(HALL), seed=sum(map(ord, bid)))
    q.stem("base", "base", 0.0, True, 2.0, mud_db=-3.0, mid_db=-1.0)
    q.stem("high", "high", 3.0, False, 6.0, mud_db=-4.0)
    q.p.meta = {"palette": s["palette"], "tune": [list(t) for t in s["theme"]]}
    bpb, nb = q.bpb, s["bars"]
    segs = seg_chords(q, s["plan"])
    bd = s.get("bass_db", 0.0)

    def T(name, inst, stem, **kw):
        kw.setdefault("sends", {"hall": 0.35})
        return q.track(name, inst, stem, **kw)
    # the floor: sub, contrabasses and cellos on each segment's root (an organ only for the two liturgical bosses)
    sub = T("sub", "sub", "base", legato=True, gain_db=10.0 + bd, sends={"hall": 0.1})
    bas = T("basses", "bass_ens", "base", legato=True, gain_db=8.0 + bd)
    vcl = T("cellos", "cello_ens", "base", legato=True, gain_db=0.0)
    for b, n, root, qual in segs:
        lo = subnote(q, root)
        sub.add(q.beat(b), n * bpb + 1.5, lo, 70)
        bas.add(q.beat(b), n * bpb + 1.5, lo if lo >= 33 else lo + 12, 62)
        vcl.add(q.beat(b), n * bpb + 1.5, N(q, root, 2), 56)
        vcl.add(q.beat(b), n * bpb + 1.5, N(q, root + 7, 2), 52)
    organ_floor(q, "base", segs, vel=74, thirty_two=True, chords=s["gothic"], gain=5.0)
    hs = M.chunks(q, segs)
    R.combat(q, s, hs, "base", "high")
    if s.get("anvil"):
        av = T("anvil", "anvil", "base", art="hit", gain_db=-2.0, sends={"hall": 0.4}, humanize={"ms": 3.0, "vel": 5})
        for b in range(nb):
            grid(q, av, b, s["anvil"][b % 2], 60, 86, 0.5, art="hit")
    if bid == "bone_abbot":
        bl = T("toll", "tubular_bells", "base", art="hit", gain_db=-3.0, sends={"hall": 0.8, "chapel": 0.3}, humanize={"ms": 5.0, "vel": 4})
        for bar in range(0, nb, 1):
            bl.add(q.beat(bar), 6.0, N(q, 0, 3) if bar % 2 == 0 else N(q, 7, 3), 66, "hit")
    if bid == "thornwarden":
        kn = T("wood_knocks", "tom_lo", "base", art="hit", gain_db=-1.0, sends={"hall": 0.5}, humanize={"ms": 10.0, "vel": 6})
        for b in range(2, nb, 3):
            grid(q, kn, b, "..o.....o...", fit(N(q, 0, 3), 44, 52), 72, 0.25, art="hit")
    if bid == "r37_anchoress":
        sh = T("shriek_violins", "violin_ens", "high", art="trem", legato=True, gain_db=-1.0, sends={"hall": 0.7})
        for b, n, root, qual in segs:
            sh.add(q.beat(b), n * bpb + 0.5, N(q, root + 1, 5), 54, "trem+swell")
            sh.add(q.beat(b), n * bpb + 0.5, N(q, root + 7, 5), 50, "trem+swell")
    # the Taken King's gothic colour: the two liturgical bosses only
    if s["gothic"]:
        pid = "boss_" + bid
        for bar in range(0, nb - 5, 8 if bpb == 4 and nb > 24 else 6):
            chant(q, "base", bar, L.get(pid, "a" if bid == "bone_abbot" else "c"), vel=78, oct_=-1, name="chant", gain=1.0, scale=1.2)
    for b, n, root, qual in segs:
        gg = T("gong_%d" % b, "gong_deep", "base", art="hit", gain_db=-8.0, sends={"hall": 0.7})
        gg.add(q.beat(b), 6.0, 46, 80, "hit")
    sub_under(q, "base", [(b, 0.0, subnote(q, root)) for b, n, root, qual in segs], vel=112, gain=7.0 + bd, dur=bpb * 2.0)
    M.counter(q, "base", hs, ("trombone", "horn_ens", "cello_solo", "horn_ens"), octv=3, vel=58, gain=-2.0, per_bar=1, name="counter_base", sends={"hall": 0.45})
    M.figure(q, "high", hs, ("tubular_bells", "glockenspiel", "celesta"), octv=5, vel=48, gain=-3.0, name="bells_high")
    sparkle(q, "high", segs, vel=66, gain=1.0, air=True)
    sparkle(q, "base", segs, vel=44, gain=-2.0, every=2)
    # the breakdown: the drums and the drive drop out for two bars; a lone solo violin mourns; then everything lands on one enormous hit
    a, b2 = s["brk"]
    gate = {"cello_ostinato", "bass_ostinato", "timpani", "field_drum", "march_snare", "stabs", "anvil", "trumpet_call", "answer_strings"}
    for t in q.p.tracks:
        if t.name in gate or t.name.startswith(("arp_", "theme_")):
            silence_gate(q, t, [(a, b2)])
    vs_ = T("mourning_strings", "violin_solo", "base", legato=True, gain_db=3.0, sends={"hall": 0.9})
    line(q, vs_, a, stretch(s["theme"], 1.2)[:5], vel=68, oct_=0)
    ld = T("landing", "war_drum", "base", art="hit", gain_db=2.0, sends={"hall": 0.6}, humanize={"ms": 0.0, "vel": 0})
    ld.add(q.beat(b2), 5.0, 36, 118, "hit")
    lt = T("landing_timpani", "timpani", "base", art="hit", gain_db=3.0, humanize={"ms": 0.0, "vel": 0})
    lt.add(q.beat(b2), 5.0, fit(N(q, 0, 2), 38, 50), 122, "hit")
    lg = T("landing_gong", "gong_deep", "base", art="hit", gain_db=-3.0, sends={"hall": 0.85}, humanize={"ms": 0.0, "vel": 0})
    lg.add(q.beat(b2), 9.0, 44, 108, "hit")
    rs = T("break_riser", "cymbal_swell", "high", art="hit", gain_db=-3.0, sends={"hall": 0.6}, humanize={"ms": 0.0, "vel": 0})
    rs.add(q.beat(a), (b2 - a) * bpb, 60, 80, "hit+rev")
    bh = T("break_horns", "horn_ens", "base", gain_db=-1.0, sends={"hall": 0.6})
    for m in (N(q, 0, 2), N(q, 7, 2), N(q, 12, 2), N(q, 19, 2)):
        bh.add(q.beat(a), (b2 - a) * bpb, m, 76, "sus+swell")
    q.p.tracks = [t for t in q.p.tracks if t.notes]
    M.deconflict(conform(q.p))
    return q.p
