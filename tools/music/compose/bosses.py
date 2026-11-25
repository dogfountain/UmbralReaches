"""The five boss themes, scored big, menacing and rhythmic (dark cinematic: Elden Ring's remembrance fights, Bloodborne's cathedral, Destiny 2's
raid bosses). Each is a looping two-stem piece (base, high) of one tempo and key, so boss_themes.gd can fade "high" in as the fight heats and the
two never drift. Each reuses the act's tune in a new coat, so a boss is part of the same story:

  thornwarden       E phrygian, 6/8 lurch (3/4): taiko and war drum on the lurch, a cello and bass ostinato on the flat second, low brass, a men's
                    choir chanting, the wood tune in the horns; high: toms, driving violins, shouted choir
  bone_abbot        B phrygian dominant: a pipe organ, a choir chanting on one note, bells tolled on every bar, a slow war drum, the tune in the
                    choir; high: taiko, spiccato strings, brass
  ascended_warden   D wrong mode: the Hearth motif turned upside down in horns and trombones over a driving ostinato; the fallen warden is
                    Aurel's own; high: snares, choir shouts, cymbal risers
  r37_anchoress     A phrygian dominant: an anvil pulse, shrieking high strings, a soprano choir, the peal's bell motif gone sharp
  r37_hierarch      C# locrian: the largest: tuba and sub, organ, a full choir, gong and taiko in a slow terrible pulse"""
from compose.dsl import P, invert, stretch, lift, F, FF, MF
from compose.cine import clear_seam, subnote, sparkle, chant, organ_floor, sub_under, conform, N, fit, low, chord, voice, seg_chords, grid, repeat_grid, hold, swell_hold, curve, line, stab, silence_gate, QUAL
from compose.suites import HEARTH_A, HEARTH_B, PEAL_A
from compose import lines as L
from compose import motion as M

HALL = {"hall": {"rt60": 4.6, "predelay": 0.03, "damp": 0.58, "brightness": 0.45}, "chapel": {"rt60": 2.8, "predelay": 0.02, "damp": 0.5, "brightness": 0.55}}
WOOD = [(5, 3), (6, 3), (5, 3), (4, 3), (2, 3), (1, 6)]
ABBOT = [(1, 4), (2, 2), (3, 2), (5, 4), (4, 2), (3, 2), (1, 4)]


def _repeat(q, tr, segs, pat, midis_for, vel, art="", step=None):
    for b, n, root, qual in segs:
        repeat_grid(q, tr, b, n, pat, midis_for(root, qual), vel, step, art)


def build_boss(bid):
    s = SPECS[bid]
    q = P("boss_" + bid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], bpb=s["bpb"], role="boss", tail=4.0, spaces=dict(HALL),
          seed=sum(map(ord, bid)))
    q.stem("base", "base", 0.0, True, 2.0)
    q.stem("high", "high", 3.0, False, 6.0)
    q.p.meta = {"palette": s["palette"], "tune": [list(t) for t in s["tune"]]}
    sc, bpb, nb = q.sc, q.bpb, s["bars"]
    segs = seg_chords(q, s["plan"])
    step = 0.25

    def T(name, inst, stem, **kw):
        kw.setdefault("sends", {"hall": 0.35})
        return q.track(name, inst, stem, **kw)

    def drum(name, inst, stem, **kw):
        kw.setdefault("humanize", {"ms": 4.0, "vel": 5})
        return T(name, inst, stem, art="hit", **kw)

    # ============================================================================ base: the floor and the weight
    sub = T("sub", "sub", "base", legato=True, gain_db=10.0 + s.get("bass_db", 0.0), sends={"hall": 0.1})
    bas = T("basses", "bass_ens", "base", legato=True, gain_db=8.0 + s.get("bass_db", 0.0))
    vcl = T("cellos", "cello_ens", "base", legato=True, gain_db=0.0)
    for b, n, root, qual in segs:
        lo = subnote(q, root)
        sub.add(q.beat(b), n * bpb + 1.5, lo, 70)
        bas.add(q.beat(b), n * bpb + 1.5, lo if lo >= 33 else lo + 12, 62)
        vcl.add(q.beat(b), n * bpb + 1.5, N(q, root, 2), 56)
        vcl.add(q.beat(b), n * bpb + 1.5, N(q, root + 7, 2), 52)
    tk = drum("timpani", "timpani", "base", gain_db=3.0, sends={"hall": 0.4})
    wd = drum("war_drum", "war_drum", "base", gain_db=-1.0, sends={"hall": 0.3})
    ost = T("cello_ostinato", "cello_ens", "base", art="stac", gain_db=-1.0, sends={"hall": 0.2}, humanize={"ms": 3.0, "vel": 5})
    ostb = T("bass_ostinato", "bass_ens", "base", art="stac", gain_db=7.0 + s.get("bass_db", 0.0), sends={"hall": 0.2}, humanize={"ms": 3.0, "vel": 5})
    for b, n, root, qual in segs:
        r2 = N(q, root, 2)
        lo = low(q, root, 28)
        osc = [r2, r2, r2 + s["osc_b2"], r2, r2, r2, r2 + s["osc_up"], r2 + s["osc_b2"]]
        repeat_grid(q, ost, b, n, s["osc"], osc, 90, art="stac")
        repeat_grid(q, ostb, b, n, s["osc_b"], [lo if lo >= 33 else lo + 12], 92, art="stac")
        repeat_grid(q, tk, b, n, s["taiko"], fit(N(q, root, 2), 38, 50), 104, art="hit")
        repeat_grid(q, wd, b, n, s["drum"], 36, 96, art="hit")
    # brass: long weighted chords that swell and are cut on the segment's hit; a stab on the lurch
    tz = T("trombones", "trombone", "base", gain_db=-1.0, sends={"hall": 0.4})
    tb = T("tuba", "tuba", "base", gain_db=6.0 + s.get("bass_db", 0.0), sends={"hall": 0.35})
    hn = T("horns", "horn_ens", "base", gain_db=-2.0, sends={"hall": 0.4})
    for i, (b, n, root, qual) in enumerate(segs):
        for m in (N(q, root, 2), N(q, root + 7, 2)):
            tz.add(q.beat(b), (n - 1) * bpb + 2.0 if i % 2 == 0 else bpb * 2, m, 78, "sus+swell" if i % 2 == 0 else "sus")
        tb.add(q.beat(b), n * bpb - 0.5, low(q, root, 28) + (12 if low(q, root, 28) < 29 else 0), 84)
        for m in voice(q, root, "m" if qual in ("m", "loc", "tri", "dim", "b2") else "5o", 2, 3)[1:]:
            hn.add(q.beat(b, 0.0), n * bpb - 0.5, m, 64, "sus+swell" if i % 2 else "sus")
    # the choir
    ch = T("choir", s["choir"], "base", legato=True, gain_db=-1.0, sends={"hall": 0.7})
    for i, (b, n, root, qual) in enumerate(segs):
        tones = [N(q, root, 3), N(q, root + 7, 3), N(q, root, 4)] + ([N(q, root + 1, 4)] if qual in ("b2", "loc") else [])
        for m in tones:
            ch.add(q.beat(b), n * bpb + 0.5, m, 62 if i % 2 else 54, "sus+swell" if i % 2 else "sus")
    q.swell(ch, curve(q, nb, -7, 0, 8, 0.0, 1))
    # the tune: stated four times across the loop (bars 2, 10, 18, 26 in a 32-bar loop), rests between
    ld = T("tune_" + s["lead"], s["lead"], "base", legato=True, sends={"hall": 0.55}, gain_db=1.0 if s["lead"] != "tubular_bells" else -1.0)
    starts = list(range(2, nb - 5, 8)) if nb % 8 == 0 else [2, 12, 22, 32]
    for bar in starts:
        line(q, ld, bar, s["tune"], vel=F + 2, art="hit" if s["lead"] == "tubular_bells" else "sus", oct_=s["lead_oct"], scale=1.0)
    if s.get("tune_inv"):
        for bar in starts:
            if bar + 4 < nb - 2:
                line(q, ld, bar + 4, invert(s["tune"], 3)[:4], vel=F, art="sus", oct_=s["lead_oct"], scale=1.0)
    if s.get("organ"):
        og = T("organ_pedal", "organ", "base", gain_db=-3.0, legato=True, sends={"hall": 0.7})
        og2 = T("organ_chords", "organ", "base", gain_db=-5.0, legato=True, sends={"hall": 0.7})
        for b, n, root, qual in segs:
            og.add(q.beat(b), n * bpb + 0.5, N(q, root, 2), 72)
            og.add(q.beat(b), n * bpb + 0.5, N(q, root + 7, 2), 62)
            for m in chord(q, root, "5o", 3):
                og2.add(q.beat(b), n * bpb + 0.5, m, 56)
    if s.get("bell"):
        bl = T("toll", "tubular_bells", "base", art="hit", gain_db=-3.0, sends={"hall": 0.8, "chapel": 0.3}, humanize={"ms": 5.0, "vel": 4})
        for bar in range(0, nb, s["bell"]):
            bl.add(q.beat(bar), 6.0, N(q, 0, 3) if bar % (2 * s["bell"]) == 0 else N(q, 7, 3), 70, "hit")
    if s.get("anvil"):
        av = drum("anvil", "anvil", "base", gain_db=-3.0, sends={"hall": 0.4})
        for b, n, root, qual in segs:
            repeat_grid(q, av, b, n, s["anvil"], 60, 88, art="hit")
    gg = drum("gong", "gong_deep", "base", gain_db=-8.0, sends={"hall": 0.7})
    for b, n, root, qual in segs[::2]:
        gg.add(q.beat(b), 6.0, 46, 84, "hit")

    # ============================================================================ high: the heat
    tm = drum("toms", "tom_lo", "high", gain_db=-1.0, sends={"hall": 0.3})
    th = drum("toms_hi", "tom_hi", "high", gain_db=-3.0, sends={"hall": 0.3})
    sn = drum("snares", "snare", "high", gain_db=-2.0, sends={"hall": 0.25})
    vs = T("strings_drive", "violin_ens", "high", art="stac", gain_db=0.0, sends={"hall": 0.25}, humanize={"ms": 3.0, "vel": 5})
    vo = T("viola_drive", "viola_ens", "high", art="stac", gain_db=-2.0, sends={"hall": 0.25}, humanize={"ms": 3.0, "vel": 5})
    for b, n, root, qual in segs:
        q3 = [N(q, root + k, 4) for k in QUAL["m" if qual in ("m", "loc", "tri", "dim", "b2") else "5o"]]
        q.arp(vs, b, n, q3 + [q3[1] + 12 if len(q3) > 1 else q3[0] + 12, q3[0] + 12], step=0.25, vel=64, pattern="updown", art="stac")
        q.arp(vo, b, n, [m - 12 for m in q3], step=0.5, vel=58, pattern="up", art="stac")
        repeat_grid(q, tm, b, n, s["toms"], fit(N(q, root, 3) + 2, 44, 53), 90, art="hit")
        repeat_grid(q, th, b, n, s["toms_hi"], fit(N(q, root, 3) + 9, 52, 62), 78, art="hit")
        if s.get("snare"):
            repeat_grid(q, sn, b, n, s["snare"], 38, 80, art="hit")
    hl = T("high_brass_tune", "horn_ens", "high", legato=True, sends={"hall": 0.5}, gain_db=0.0)
    tl = T("high_trombone_tune", "trombone", "high", legato=True, sends={"hall": 0.5}, gain_db=-2.0)
    for bar in range(6, nb - 4, 8):
        line(q, hl, bar, s["tune"], vel=FF, oct_=s["hi_oct"], scale=0.5)
        line(q, tl, bar, s["tune"], vel=F + 4, oct_=s["hi_oct"] - 1, scale=0.5)
    hc = T("high_choir", s["choir_hi"], "high", legato=True, sends={"hall": 0.7}, gain_db=-1.0)
    for b, n, root, qual in segs:
        for m in voice(q, root, "5o" if qual in ("5", "5o") else "m", 3, 4) + [N(q, root + 12, 5)]:
            hc.add(q.beat(b), n * bpb + 0.5, m, 84, "sus+swell")
    cy = drum("cymbal", "cymbal_hit", "high", gain_db=-7.0, sends={"hall": 0.5})
    cs = T("riser", "cymbal_swell", "high", art="hit", gain_db=-6.0, sends={"hall": 0.5}, humanize={"ms": 0.0, "vel": 0})
    for b, n, root, qual in segs:
        cy.add(q.beat(b), 4.0, 60, 76, "hit")
        if n >= 2 and b + n <= nb:
            cs.add(q.beat(b + n - 2), 2 * bpb, 60, 66, "hit+rev")
    # the sacred and martial layer (Taken King / Red War build style): organ pedal with its 32', plainchant in unison and organum over the ostinato, a ritual
    # field drum and marching snare, a sub drop under every segment's downbeat, a men's choir shouting the tune with the horns, a lone voice in the breakdown
    sac = s["sac"]
    q.p.stems["base"].update({"mud_db": -3.0, "mid_db": -1.0})
    q.p.stems["high"].update({"mud_db": -4.0})
    sparkle(q, "high", segs, vel=66, gain=1.0, air=True)
    sparkle(q, "base", segs, vel=44, gain=-2.0, every=2)
    organ_floor(q, "base", segs, vel=74, thirty_two=True, chords=sac.get("chords", False), gain=5.0)
    for bar, key, vel in sac["chants"]:
        chant(q, "base", bar, L.get(q.p.id, key), vel=vel, oct_=-1, name="chant", gain=1.0, scale=sac.get("chant_scale", 1.0))
    for bar in range(6, nb - 4, 8):
        chant(q, "high", bar, s["tune"], vel=104, oct_=-1, name="shout", scale=0.5, gain=2.0)
    fdr = drum("field_drum", "field_drum", "base", gain_db=2.0, sends={"hall": 0.4})
    msn = drum("march_snare", "march_snare", "high", gain_db=1.0, sends={"hall": 0.3})
    for b, n, root, qual in segs:
        repeat_grid(q, fdr, b, n, sac["field"], 60, 104, art="hit")
        repeat_grid(q, msn, b, n, sac["msnare"], 60, 100, art="hit")
    sub_under(q, "base", [(b, 0.0, subnote(q, root)) for b, n, root, qual in segs], vel=112, gain=7.0 + s.get("bass_db", 0.0), dur=bpb * 2.0)
    if s.get("brk"):
        vs_ = T("mourning_voice", "voice_solo", "base", legato=True, gain_db=3.0, sends={"hall": 0.9})
        line(q, vs_, s["brk"][0], stretch(s["tune"], 1.2)[:5], vel=70, oct_=0)
    if s.get("high_extra"):
        s["high_extra"](q, T, drum, segs, s)
    # motion (round 6): the harmony moves every two bars, the ostinato develops (A, A', B and a fill into each section), brass and strings carry a counter-line
    # that changes with the section, bells answer on the high stem
    hs = M.chunks(q, segs)
    gone = {"cello_ostinato", "bass_ostinato", "strings_drive", "viola_drive"}
    q.p.tracks = [t for t in q.p.tracks if t.name not in gone]
    M.riffs(q, "base", "base", hs, vel_c=90, vel_b=92, arp_stem="high", arp_insts=("violin_ens", "viola_ens"))
    M.counter(q, "base", hs, ("trombone", "horn_ens", "cello_solo", "horn_ens"), octv=3, vel=58, gain=-2.0, per_bar=1, name="counter_base", sends={"hall": 0.45})
    M.counter(q, "high", hs, ("horn_ens", "violin_solo", "horn_ens", "trumpet"), octv=4, vel=70, gain=-1.0, per_bar=2, name="counter_high", sends={"hall": 0.45})
    M.figure(q, "high", hs, ("tubular_bells", "glockenspiel", "celesta"), octv=5, vel=48, gain=-3.0, name="bells_high")
    # the breakdown: for two bars the drums and the drive drop out and only the weight stays (basses, brass, choir), then everything lands on one
    # enormous hit: a boss theme that never lets go is tiring, one that lets go and comes back is a fight
    if s.get("brk"):
        a, b = s["brk"]
        for t in q.p.tracks:
            if t.name in ("taiko", "war_drum", "cello_ostinato", "bass_ostinato", "toms", "toms_hi", "snares", "strings_drive", "viola_drive",
                          "anvil", "brake_drum", "timpani", "cymbal", "tune_horn", "high_brass_tune", "high_trombone_tune", "rumble", "arp_violin_ens", "arp_viola_ens"):
                silence_gate(q, t, [(a, b)])
        ld_ = drum("landing", "war_drum", "base", gain_db=2.0, sends={"hall": 0.6}, humanize={"ms": 0.0, "vel": 0})
        ld_.add(q.beat(b), 5.0, 36, 118, "hit")
        lg = drum("landing_gong", "gong_deep", "base", gain_db=-3.0, sends={"hall": 0.85}, humanize={"ms": 0.0, "vel": 0})
        lg.add(q.beat(b), 9.0, 44, 108, "hit")
        lt = drum("landing_timpani", "timpani", "base", gain_db=3.0, humanize={"ms": 0.0, "vel": 0})
        lt.add(q.beat(b), 5.0, fit(N(q, 0, 2), 38, 50), 122, "hit")
        rs = T("break_riser", "cymbal_swell", "high", art="hit", gain_db=-3.0, sends={"hall": 0.6}, humanize={"ms": 0.0, "vel": 0})
        rs.add(q.beat(a), (b - a) * bpb, 60, 80, "hit+rev")
        bh = T("break_horns", "horn_ens", "base", gain_db=-1.0, sends={"hall": 0.6})
        for m in (N(q, 0, 2), N(q, 7, 2), N(q, 12, 2), N(q, 19, 2)):
            bh.add(q.beat(a), (b - a) * bpb, m, 76, "sus+swell")
    q.p.tracks = [t for t in q.p.tracks if t.notes]
    M.deconflict(conform(q.p))
    return q.p


def _hi_anchoress(q, T, drum, segs, s):
    vh = T("shriek_violins", "violin_ens", "high", art="trem", legato=True, gain_db=-1.0, sends={"hall": 0.7})
    for b, n, root, qual in segs:
        vh.add(q.beat(b), n * q.bpb + 0.5, N(q, root + 1, 5), 54, "trem+swell")
        vh.add(q.beat(b), n * q.bpb + 0.5, N(q, root + 7, 5), 50, "trem+swell")
    br = drum("brake_drum", "brake_drum", "high", gain_db=-3.0)
    for b, n, root, qual in segs:
        repeat_grid(q, br, b, n, "..o...o...o...o.", 62, 70, art="hit")


def _hi_hierarch(q, T, drum, segs, s):
    ch = T("full_choir_top", "choir_morph", "high", legato=True, sends={"hall": 0.8}, gain_db=-1.0)
    for b, n, root, qual in segs:
        for m in (N(q, root + 12, 4), N(q, root + 19, 4), N(q, root + 24, 4)):
            ch.add(q.beat(b), n * q.bpb + 0.5, m, 70, "sus+swell")
    ru = drum("rumble", "rumble", "high", gain_db=-2.0, sends={"hall": 0.6})
    for b, n, root, qual in segs[::2]:
        ru.add(q.beat(b), 8.0, 36, 76, "hit")


SPECS = {
    "thornwarden": dict(title="Thornwarden", key="E", mode="phrygian", bpm=108, bpb=3, bars=40,
        plan=[(5, 0, "5"), (5, 1, "b2"), (5, 0, "5"), (5, 8, "M"), (5, 0, "5"), (5, 1, "b2"), (5, 0, "5"), (5, 5, "m")],
        brk=(18, 20),
        sac=dict(chants=[(2, "c", 72), (12, "c", 72), (22, "a", 72), (32, "c", 72)], field="X.....x...x.", msnare="....x.x..x.X", chant_scale=0.9),
        tune=WOOD, lead="horn_ens", lead_oct=-1, hi_oct=0, choir="choir_oo", choir_hi="choir_ah", organ=False, bell=0, tune_inv=True,
        osc="X.oX.oX.oX.o", osc_b="X..o..X..o..", osc_b2=1, osc_up=7, taiko="X.....X.o.g.", drum="X.....x.....",
        toms="..o..g..o.X.", toms_hi=".g....g..o..", snare="", anvil="",
        palette="taiko and war drum on the lurch, cello and bass ostinato on the flat second, men's choir, wood tune in horns"),
    "bone_abbot": dict(title="The Bone Abbot", key="B", mode="phrygian_dom", bpm=84, bpb=4, bars=32,
        plan=[(8, 0, "5"), (8, 1, "b2"), (8, 0, "5"), (8, 10, "5")],
        brk=(14, 16),
        sac=dict(chants=[(0, "c", 78), (8, "a", 78), (16, "c", 78), (24, "b", 78)], field="X.......x...x...|X...x.......X.x.", msnare="....X.......X...|....X..x....X.xX", chords=True, chant_scale=1.2),
        tune=ABBOT, lead="choir_ah", lead_oct=0, hi_oct=0, choir="choir_oo", choir_hi="choir_ah", organ=True, bell=2, tune_inv=False,
        osc="X.o.x.o.X.o.x.o.", osc_b="X...o...X...o...", osc_b2=1, osc_up=5, taiko="X.......x..g....|X..g....x..x.g..", drum="X.......o.......|X...o...X.......",
        toms="....X.......X...|......o.X.o.....", toms_hi="..o.....o.o.....", snare="....x.......x...",  anvil="",
        palette="pipe organ and chanting choir, a bell tolled every second bar, slow war drum"),
    "ascended_warden": dict(title="The Ascended Warden", key="D", mode="wrong", bpm=96, bpb=4, bars=32,
        plan=[(8, 0, "m"), (8, 6, "tri"), (8, 0, "m"), (8, 8, "M")],
        brk=(14, 16),
        bass_db=4.0, sac=dict(chants=[(0, "a", 70), (16, "b", 70)], field="X..x..X...x..X..|X..x..x..x.X..xX", msnare="..x.X.x...x.X.x.|..x.X.x.x.x.X.xX", chant_scale=0.8),
        tune=invert(HEARTH_A, 3), lead="horn_ens", lead_oct=-1, hi_oct=-1, choir="choir_ah", choir_hi="choir_ah", organ=False, bell=0, tune_inv=False,
        osc="XoxoXoxoXoxXXoxo", osc_b="X.o.X.o.X.o.X.x.", osc_b2=1, osc_up=7, taiko="X..g..x.X..g.x..|X..x..x.X.g.x.xX", drum="X.......X.......|X.......X.o.o...",
        toms="....X..x....X.xX|....X..x..x.X...", toms_hi="..o...o...o...o.", snare="....X.......X...|....X.....o.X.o.", anvil="",
        palette="driving ostinato, the Hearth tune inverted in horns, choir shouts, snares"),
    "r37_anchoress": dict(title="The Anchoress", key="A", mode="phrygian_dom", bpm=88, bpb=4, bars=32,
        plan=[(8, 0, "5"), (8, 1, "b2"), (8, 0, "5"), (8, 7, "5")],
        brk=(22, 24),
        bass_db=5.0, sac=dict(chants=[(4, "c", 66), (20, "c", 66)], field="X.......X..x....|X.x.....X.......", msnare="....x.......x...|....x..x....x.x.", chant_scale=1.0),
        tune=lift(PEAL_A, 1), lead="tubular_bells", lead_oct=0, hi_oct=0, choir="choir_ah", choir_hi="choir_morph", organ=False, bell=0, tune_inv=False,
        osc="X.oXo.oXo.oX.o.o", osc_b="X..X..o.X..X..o.", osc_b2=1, osc_up=5, taiko="X..g..X.x.g.X...|X.....x.X..g..xx", drum="X.......X..o....|X.o.....X.......",
        toms="....X.....x.X...", toms_hi="..o..o....o..o..", snare="....x.......x...", anvil="X.o.X.o.X.o.X.oX",
        high_extra=_hi_anchoress, palette="anvil pulse, shrieking high strings, soprano choir, the peal's bell motif gone sharp"),
    "r37_hierarch": dict(title="The Hierarch", key="C#", mode="locrian", bpm=76, bpb=4, bars=32,
        plan=[(8, 0, "loc"), (8, 1, "5"), (8, 6, "tri"), (8, 1, "5")],
        brk=(14, 16),
        bass_db=2.0, sac=dict(chants=[(0, "c", 84), (8, "a", 84), (16, "b", 84), (24, "c", 84)], field="X.......X...x...|X...x...X.X.....", msnare="", chords=True, chant_scale=1.4),
        tune=stretch(HEARTH_B, 1.0), lead="choir_morph", lead_oct=0, hi_oct=-1, choir="choir_morph", choir_hi="choir_ah", organ=True, bell=4, tune_inv=False,
        osc="X.......x.......|X...o...X.......", osc_b="X.......o.......", osc_b2=1, osc_up=6, taiko="X.......X.......|X...X...X.X.....", drum="X.......X...o...|X.......X.......",
        toms="....X.......X...", toms_hi="......o.......o.", snare="", anvil="",
        high_extra=_hi_hierarch, palette="tuba and sub, organ, full choir, gong and taiko in a slow terrible pulse"),
}
