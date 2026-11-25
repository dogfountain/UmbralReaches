"""The four suites: Hearthward (act 1), the Peal (act 2), Aurel's wrong turn (act 3) and the Ending, scored DARK CINEMATIC (Luke, 25 Nov:
'some stuff sounds medieval'): drones and pedal tones, divisi low strings, brass swells, deep drums, a sung choir, sparse high colour.
Only the village keeps the folk colour: Hearthward's `rest` stem (by a fire, in an inn) stays modal harp, cello and viola.

A suite is eight stems that share one tempo, one key and one length, so score_director can fade any of them in or out on a bar line:

  bed_low  bed_mid  bed_high    the explore bed in three layers: the floor (sub, basses, cellos), the middle (choir, horns, a brass swell now
                                and then; mostly held notes and silence), the top (one solo voice with the tune, glass and bells, sparse)
  tension                       a tremolo cluster a semitone apart, a far heartbeat, glass, breath (a hostile within 45 m)
  combat_lo  combat_hi          the war: taiko and war drum, low-string ostinato, trombone and tuba stabs, anvil; then the tune in horns,
                                driving violins, the choir shouting, toms, cymbal risers
  aftermath                     a slow choir, the tune at half speed in one cello, a bell falling, the sub exhaling
  rest                          by a fire. Hearthward: harp, one cello, a viola (the village's folk colour); the others: a hushed low pad

THE THEME. One tune runs through the three acts (docs/sound_aaa/basis.md):
  Hearth motif   1 3 5 4 3 2 1 (D F A G F E D in Hearthward's dorian: warm; the village's tune)
  the Peal       the same skeleton rung out by bells, rising from the bottom (1 5 8 7 5 6 5 in A aeolian)
  Aurel          the Hearth motif again, note for note, in a scale whose fourth has gone sharp (G sharp): the tune with one wrong note
  the Ending     the Hearth motif in D major: the wrong note put right
Every statement is a few bars in a bed that is mostly held notes: long silences are part of the music."""
from compose.dsl import P, MF, MP, F, FF, PP, invert, stretch, lift
from compose import lines as L
from compose import motion as M
from compose import redwar as R
from compose.cine import clear_seam, subnote, sparkle, chant, organ_floor, sub_under, conform, N, fit, low, chord, voice, seg_chords, grid, repeat_grid, hold, swell_hold, curve, line, stab, riser, QUAL

HALL = {"hall": {"rt60": 6.6, "predelay": 0.04, "damp": 0.62, "brightness": 0.42},
        "chapel": {"rt60": 3.4, "predelay": 0.02, "damp": 0.5, "brightness": 0.55}}

HEARTH_A = [(1, 2), (3, 1), (5, 1), (4, 2), (3, 1), (2, 1), (1, 4)]                                  # 12 beats
HEARTH_B = [(5, 2), (6, 1), (8, 1), (7, 1.5), (5, 0.5), (4, 1), (3, 1), (2, 2), (1, 2)]               # 12 beats: the answer
AUREL_A = [(1, 1.5), (4, 1.5), (3, 1), (6, 2), (5, 1), (4, 1), (1, 3)]                                 # 12 beats: the tritone leap 1-4 (G sharp)
AUREL_B = [(5, 2), (4, 1), (3, 1), (6, 2), (4, 2), (1, 4)]
ENDING_A = [(1, 3), (3, 1), (5, 2), (6, 1), (8, 3), (7, 0.5), (8, 0.5), (5, 1)]                      # 12 beats: the hearth tune risen and resolved (long first note, a climb to the octave)
ENDING_B = [(8, 2), (6, 2), (5, 1), (3, 1), (5, 2), (2, 1), (1, 3)]                                    # 12 beats
PEAL_A = [(1, 1.5), (5, 1.5), (8, 2), (7, 1), (5, 1), (6, 2), (5, 3)]                                 # 12 beats

# plan: (bars, root semitones above the tonic, quality). Each suite is 32 bars = eight four-bar segments.
SUITES = {
    "hearthward": dict(
        title="Hearthward", key="D", mode="dorian", bpm=66, bars=32,
        plan=[(4, 0, "sus2"), (4, 10, "M"), (4, 5, "M"), (4, 0, "sus2"), (4, 3, "M"), (4, 10, "M"), (4, 5, "add9"), (4, 7, "m")],
        motifs={"a": HEARTH_A, "b": HEARTH_B},
        entries=[(1, "a", "cello_solo", 58, 0, -1, 1.0), (13, "a", "horn_ens", 52, 0, -1, 1.0), (17, "b", "cello_solo", 54, 0, -1, 1.0), (25, "a", "horn_ens", 56, 0, -1, 1.0)],
        choir="choir_oo", choir_segs=[2, 3, 6, 7], horn_segs=[1, 5], string_segs=[0, 4], braams=[(14, 2), (30, 2)],
        bells=[(0, 7, 4), (4, 0, 4), (6, 7, 4)], celesta=[(5, 12), (21, 14)], glass=[(3, 12), (7, 12)], tick=False, drone5=False, tuba=[2, 6],
        folk_rest=True, hall=0.45,
        sac=dict(organ=(True, False, False, 44), chants=[(8, "a", "bed_mid", 60), (24, "b", "bed_mid", 62)], voice=[(21, "b", "bed_high", 50, 0)], murmur=[6, 22],
                 field="X.......x...x...|X...x.......x.x.", snare="..x...x...x.x.xX|..x...x...x.x.x.", shout="a", sub_db=0.0)),
    "peal": dict(
        title="The Peal", key="A", mode="aeolian", bpm=88, bars=32,
        plan=[(4, 0, "m"), (4, 8, "M"), (4, 5, "m"), (4, 7, "M"), (4, 0, "5o"), (4, 3, "M"), (4, 8, "add9"), (4, 10, "M")],
        motifs={"a": PEAL_A, "b": lift(PEAL_A, 2)},
        entries=[(1, "a", "tubular_bells", 62, 0, 0, 1.0), (9, "a", "trumpet", 56, 0, 0, 1.0), (17, "b", "tubular_bells", 60, 0, 0, 1.0), (25, "a", "horn_ens", 58, 0, -1, 1.0)],
        choir="choir_ah", choir_segs=[1, 3, 5, 7], horn_segs=[0, 4, 6], string_segs=[1, 5], braams=[(6, 2), (14, 2), (22, 2), (30, 2)],
        bells=[(0, 7, 4), (1, 0, 4), (2, 7, 4), (4, 7, 4), (5, 0, 4), (6, 0, 4)], celesta=[(11, 12)], glass=[(5, 12)], tick=False, drone5=True, tuba=[0, 2, 4, 6],
        folk_rest=False, hall=0.55, bell_rise=True, combat_db=3.0,
        sac=dict(organ=(True, True, True, 60), chants=[(4, "b", "bed_mid", 66), (16, "c", "bed_mid", 66), (28, "a", "bed_mid", 66)], voice=[], murmur=[10, 26],
                 field="X.......X.......|X..x....X.o.x...", snare="....X.......X...|....X.....o.X.o.", shout="b", sub_db=1.0)),
    "aurel": dict(
        title="Aurel's Wrong Turn", key="D", mode="wrong", bpm=58, bars=32,
        plan=[(4, 0, "sus2"), (4, 6, "dim"), (4, 0, "5"), (4, 8, "M"), (4, 3, "m"), (4, 6, "tri"), (4, 10, "M"), (4, 0, "cl")],
        motifs={"a": AUREL_A, "b": AUREL_B},                       # his own theme: leaps by the tritone that never settles where it should
        entries=[(1, "a", "bass_clarinet", 54, 0, 0, 1.0), (9, "b", "alto_flute", 48, 0, 0, 1.0), (19, "a", "horn_ens", 50, 0, -1, 1.0), (25, "b", "cello_solo", 54, 0, -1, 1.0)],
        choir="choir_morph", choir_segs=[1, 2, 5, 7], horn_segs=[3], string_segs=[0, 2, 4, 6], braams=[(10, 2), (26, 2)],
        bells=[(1, 6, 4), (5, 6, 4)], celesta=[(9, 14), (17, 12), (29, 11)], glass=[(1, 12), (3, 12), (5, 12), (7, 13)], tick=True, drone5=False, tuba=[1, 5],
        folk_rest=False, hall=0.55,
        combat_db=1.5, sac=dict(organ=(False, True, False, 58), chants=[(12, "c", "bed_mid", 56), (28, "c", "bed_mid", 54)], voice=[(5, "a", "bed_high", 48, 0), (13, "b", "bed_high", 44, 1), (27, "a", "bed_high", 46, 0)], murmur=[2, 10, 18, 26],
                 field="X..x..X...x..X..|X.....x..x.X....", snare="..o..X..o..X....|..o..X.....X.o..", shout="c", sub_db=0.0)),
    "ending": dict(
        title="The Door Is Shut", key="D", mode="ionian", bpm=54, bars=32,
        plan=[(4, 0, "5o"), (4, 7, "M"), (4, 9, "m"), (4, 5, "M"), (4, 0, "add9"), (4, 7, "sus4"), (4, 5, "add9"), (4, 0, "5o")],
        motifs={"a": ENDING_A, "b": ENDING_B},                      # the wrong note put right: the village's tune in D major
        entries=[(1, "a", "cello_solo", 58, 0, -1, 1.0), (9, "a", "violin_solo", 56, 0, 0, 1.0), (17, "b", "horn_ens", 56, 0, -1, 1.0), (25, "a", "horn_ens", 62, 0, -1, 1.0)],
        choir="choir_ah", choir_segs=[1, 3, 4, 5, 7], horn_segs=[0, 2, 6], string_segs=[1, 3, 5, 7], braams=[(14, 2), (30, 2)],
        bells=[(0, 7, 4), (4, 0, 4), (7, 0, 4)], celesta=[(13, 12), (19, 14), (27, 12)], glass=[(7, 12)], tick=False, drone5=False, tuba=[2, 6],
        folk_rest=False, hall=0.55,
        combat_db=1.0, sac=dict(organ=(True, True, True, 52), chants=[(8, "b", "bed_mid", 58), (20, "a", "bed_mid", 62)], voice=[(1, "a", "bed_high", 52, 0), (17, "b", "bed_high", 52, 0)], murmur=[14],
                 field="X...x...X...x...|X...x...X.X.X...", snare="....X.......X...|....X...o...X.xX", shout="a", sub_db=0.5)),
}

STEMS = [("bed_low", "bed", 0.0, True, 0.0), ("bed_mid", "bed", -1.5, True, 2.0), ("bed_high", "bed", -1.0, True, 5.0), ("tension", "tension", 5.0, False, 2.0),
         ("combat_lo", "combat_lo", 0.0, False, 1.0), ("combat_hi", "combat_hi", 1.0, False, 6.0), ("aftermath", "aftermath", 3.0, False, 4.0),
         ("rest", "rest", 5.0, False, 0.0)]


CHANTS = {   # plainchant: syllabic, stepwise, a fifth's compass, ending on a fall to the leading tone below the tonic (degrees; (deg, beats, vel, alt))
    "a": [(1, 2), (1, 1), (2, 2), (3, 1), (2, 1), (1, 2), (0, 4)],
    "b": [(5, 2), (5, 1), (6, 1), (5, 2), (4, 1), (3, 2), (2, 1), (1, 4)],
    "c": [(1, 2), (2, 1, 0, -1), (1, 1), (0, 2), (1, 1), (2, 2, 0, -1), (1, 4)],       # the flat second leaning on the tonic
}


def _sacred(q, s, segs, T, drum):
    """The gothic layer (Taken King / Red War build style): a cathedral organ floor, plainchant in unison and organum, a solo voice over the drone,
    a murmuring choir under the tension, ritual field drum, marching snare and a sub drop under every hit, a choir shouting the tune with the horns."""
    sac, bpb, nb = s["sac"], q.bpb, s["bars"]
    sparkle(q, "combat_hi", segs, vel=60, gain=1.0, air=True)
    sparkle(q, "bed_high", segs, vel=42, gain=-1.0, every=2)
    sparkle(q, "aftermath", segs, vel=40, gain=-1.0, every=2)
    sc = q.sc
    o16, o32, och, ovel = sac["organ"]
    if o16 or o32:
        organ_floor(q, "bed_low", segs, vel=ovel + 8, thirty_two=o32, chords=och, gain=4.0)
        organ_floor(q, "combat_lo", segs, vel=ovel + 12, thirty_two=True, chords=False, gain=3.0)
    gothic = q.p.id == "aurel"                       # round 8: the plainchant and the men are the haunted places only; the other acts are the orchestra
    for bar, key, stem, vel in (sac["chants"] if gothic else []):
        chant(q, stem, bar, L.get(q.p.id, key), vel=vel, oct_=-1, name="chant", gain=0.0)
        chant(q, "aftermath", min(bar, nb - 6), L.get(q.p.id, key), vel=vel - 14, oct_=-1, name="chant_after", scale=1.6, gain=-1.0) if bar in (8, 16, 12) else None
    for bar, key, stem, vel, octv in sac["voice"]:
        vs = T("voice_" + key + "_%d" % bar, "voice_solo", stem, legato=True, sends={"hall": 0.85, "chapel": 0.3}, gain_db=1.0)
        line(q, vs, bar, L.LINES.get(q.p.id, {}).get("v" + key) or s["motifs"][key], vel=vel, oct_=octv, scale=1.15)
    for bar in (sac["murmur"] if gothic else []):                    # under the tension: a low choir murmuring the chant, far off
        chant(q, "tension", bar, L.get(q.p.id, "c"), vel=44, oct_=-2, name="murmur", scale=1.4, gain=1.0, send=0.9)
    # combat: ritual field drum, marching snare, the sub dropped under the hits, a choir shouting the tune with the horns
    fd = drum("field_drum", "field_drum", "combat_lo", gain_db=1.0, sends={"hall": 0.4})
    sn = drum("march_snare", "march_snare", "combat_hi", gain_db=0.0, sends={"hall": 0.3})
    subs = []
    for b, n, root, qual in segs:
        repeat_grid(q, fd, b, n, sac["field"], 60, 100, art="hit")
        repeat_grid(q, sn, b, n, sac["snare"], 60, 96, art="hit")
        subs.append((b, 0.0, subnote(q, root)))
    sub_under(q, "combat_lo", subs, vel=110, gain=6.0 + sac["sub_db"], dur=5.0)
    motif = {"a": s["motifs"]["a"], "b": s["motifs"].get("b", s["motifs"]["a"]), "c": invert(s["motifs"]["a"], 3)}[sac["shout"]]
    for bar in (4, 12, 20, 28):
        chant(q, "combat_hi", bar, motif, vel=100, oct_=-1, name="shout", scale=0.5, gain=1.5)
    for bar, ln in s["braams"]:                    # every braam gets a sub drop and a bell on its landing
        j = min(len(segs) - 1, bar // 4)
        sub_under(q, "bed_mid", [(bar + ln, 0.0, subnote(q, segs[j][2]))], vel=100, gain=2.0, dur=5.0)


# stem filters: the beds keep 1-4 kHz light (dialogue and footsteps stay clear), the busy stems lose the 200-500 Hz build-up (mud) when they stack
SUITE_FX = {"bed_mid": {"mid_db": -4.0}, "bed_high": {"mid_db": -3.0}, "aftermath": {"mid_db": -3.0}, "tension": {"mid_db": -2.0},
            "combat_lo": {"mud_db": -3.0}, "combat_hi": {"mud_db": -4.0}}


# each suite's own identity (round 8): the counter-line and bell instruments of its beds, and the martial configuration of its combat (compose/redwar.py): its meter
# cells, its fanfare, its lament and its FORM (which layers sound in which bars)
SUITE_IDENT = {
    "hearthward": dict(                       # warm horns and cello; a steady walking march; theme and answer
        counters=("viola_ens", "cello_solo", "horn_ens", "violin_solo"), figs=("celesta", "wine_glass", "glockenspiel", "tubular_bells"),
        combat=dict(step=0.25, ost=("X.x.X.x.X.x.X.x.", "X.xxX.x.X.xxX.x.", "xoxoXoxoxoxoXoxo"), fill="xxxxxxxxXxXxXXXX", cyc=(0, 0, 1, 0, 0, 0, 2, 1),
                    bass=("X...X...X...X...", "X.o.X...X.o.X..."), timp=("X.......x...X...", "X...x...X...x.x."), snare=("....x.x.....x.x.", "..x...x...x.x.xX"),
                    field=("X..x..x.X..x..x.", "X.....x.X..x.x.."), stab=("X.......x.......", "X...x...X...x..."), brass=("horn_ens", "trombone"), vars=("plain", "lift"),
                    call=[(5, 1), (5, 1), (8, 2)], answer=[(8, 2), (7, 1), (5, 3)], lament=[(5, 3), (4, 1), (3, 3), (1, 5)], arp=("violin_ens", "viola_ens"),
                    form=[(4, "bass timp"), (8, "ost bass timp field theme"), (8, "ost bass timp field snare arp stab fill answer"), (8, "ost bass timp field snare arp stab theme call fill"),
                          (4, "ost bass timp mourn climax")])),
    "peal": dict(                             # bells and trumpets; a processional with a backbeat; call and response
        counters=("viola_ens", "trumpet", "cello_solo", "horn_ens"), figs=("tubular_bells", "glockenspiel", "celesta", "tubular_bells"),
        combat=dict(step=0.25, ost=("X..xX..xX..xX..x", "X.x.X.xxX.x.Xxx.", "X..xX.x.X..xXx.x"), fill="xoxoxoxoxxxxXxXX", cyc=(0, 0, 0, 1, 0, 0, 2, 0),
                    bass=("X..X..o.X..X..o.", "X.......X...X..."), timp=("X.......X..x....", "X...X...X..xX..."), snare=("....X.......X...", "....X.....o.X.o."),
                    field=("X.......X.......", "X..x....X.o.x..."), stab=("X...x...X...x...", "X.......X.x....."), brass=("trombone", "horn_ens", "tuba"), vars=("plain", "inv", "lift"),
                    call=[(1, 0.5), (1, 0.5), (5, 1), (8, 2)], answer=[(5, 2), (6, 1), (5, 1), (3, 2)], lament=[(8, 3), (7, 1), (5, 3), (3, 5)], arp=("violin_ens", "viola_ens"), theme_scale=1.0,
                    form=[(4, "ost bass timp field theme"), (4, "ost bass timp field answer call"), (4, "ost bass timp field snare theme"), (4, "ost bass timp field snare answer call fill"),
                          (4, "ost bass timp snare arp stab theme"), (4, "ost bass timp snare arp stab answer call fill"), (4, "ost bass timp field snare arp stab theme call"),
                          (4, "ost bass timp field snare arp theme call climax fill")])),
    "aurel": dict(                            # woodwind colour; a broken, syncopated pulse; through-composed, sections of unequal length
        counters=("bass_clarinet", "viola_ens", "alto_flute", "cello_solo"), figs=("wine_glass", "celesta", "wine_glass", "glockenspiel"),
        combat=dict(step=0.25, ost=("X..x..x.X.x..x..", "x..x.X..x.x.X...", "X.xx..X..xx.X..."), fill="xxxxxxxxXxXxXXXX", cyc=(0, 0, 3, 0, 0, 0, 1, 3),
                    bass=("X..x....X..x....", "X.....x.X...x..."), timp=("X.....x...X.....", "X...x.....X..x.."), snare=(".o..x..o....xx..", "..o..x.o...xx..."),
                    field=("X..x..X...x..X..", "X.....x..x.X...."), stab=("X.....x.....X...", "X...x.....x.X..."), brass=("horn_ens", "trombone"), vars=("plain", "inv", "lift"),
                    call=[(1, 1), (4, 1), (4, 0.5), (3, 1.5)], answer=[(4, 1), (3, 1), (1, 3)], lament=[(1, 3), (4, 2), (3, 3), (1, 4)], arp=("violin_ens", "viola_ens"),
                    form=[(3, "bass"), (5, "ost bass timp"), (4, "ost bass field theme"), (6, "ost bass timp snare arp stab fill"), (2, "fill climax"), (5, "theme mourn"),
                          (7, "ost bass timp field snare arp theme call fill")])),
    "ending": dict(                           # broad and heroic in half-time; theme and variations
        counters=("violin_solo", "cello_solo", "horn_ens", "viola_ens"), figs=("celesta", "glockenspiel", "tubular_bells", "wine_glass"),
        combat=dict(step=0.25, ost=("X...x...X...x...", "X...x...X..xx...", "X.x.x.x.X.x.x.x."), fill="x.x.x.x.xxxxXXXX", cyc=(0, 0, 0, 1, 0, 0, 2, 0), art="sus",
                    bass=("X.......X.......", "X.......x...X..."), timp=("X.......X.......", "X.......x...X..."), snare=("......x.......x.", "....x.......x..."),
                    field=("X.x.....X.x.....", "X.......X.x.x..."), stab=("X.......", "X.......X...x..."), brass=("horn_ens", "trombone", "tuba"), vars=("plain", "lift", "aug", "plain"),
                    call=[(5, 1), (8, 3)], answer=[(8, 2), (5, 2)], lament=[(3, 3), (2, 2), (1, 6)], arp=("violin_ens", "viola_ens"), theme_scale=1.0,
                    form=[(4, "bass timp"), (8, "ost bass timp theme"), (8, "ost bass timp field theme answer"), (8, "ost bass timp field snare stab arp theme call fill"),
                          (4, "mourn climax")])),
}


def _motion(q, s, segs, T):
    """Something always moves (round 6): the chords move every two bars, a contrabass walks, a counter-line passes between viola, solo cello, horn and solo
    violin, bells and glass answer on the chord's scale steps, melody entries are answered, the tension layer's cluster travels, the aftermath has a line, and
    the combat ostinatos develop (A, A', B, a fill into each section). Hearthward's folk `rest` stem is left as it is."""
    hs = M.chunks(q, segs)
    inner = [h for h in hs if h["b"] >= 2]                       # the first two bars of a loop stay clear (no strike after a silence at the seam)
    M.bass_walk(q, "bed_low", hs, 2, 46, -2.0)
    ident = SUITE_IDENT[q.p.id]
    OCTS = {"bass_clarinet": 4, "alto_flute": 4, "trumpet": 4, "violin_solo": 4}
    M.counter(q, "bed_mid", inner, ident["counters"], octv=3, vel=40, gain=-3.0, per_bar=2, octs=OCTS)
    M.figure(q, "bed_high", inner, ident["figs"], octv=5, vel=32, gain=-5.0)
    M.answers(q, "bed_high", [(e[0], e[1], e[2]) for e in s["entries"]], s["motifs"], ("horn_ens", "cello_solo", "bassoon", "alto_flute"), vel=42, octs={"alto_flute": 1, "bassoon": -1})
    # round 8: the strings carry the bed: divisi cellos, violas, and a soft violin tremolo on every other chord (no organ, no choir pad)
    sc_ = q.track("strings_divisi", "cello_ens", "bed_mid", legato=True, gain_db=-4.0, sends={"hall": 0.6})
    sv_ = q.track("strings_violas", "viola_ens", "bed_mid", legato=True, gain_db=-5.0, sends={"hall": 0.6})
    st_ = q.track("strings_tremolo", "violin_ens", "bed_mid", art="trem", legato=True, gain_db=-7.0, sends={"hall": 0.8})
    for j, h in enumerate(inner):
        for k_, m in enumerate((N(q, h["root"], 2), N(q, h["root"] + 7, 2), N(q, h["root"] + 12, 3))):
            sc_.add(q.beat(h["b"], k_ * 0.5), 2 * q.bpb + 1.0, m, 38, "sus+swell" if j % 2 else "sus")
        sv_.add(q.beat(h["b"], 1.0), 2 * q.bpb, M.step(q, h["root"], 2, 3), 34)
        sv_.add(q.beat(h["b"], 1.0), 2 * q.bpb, M.step(q, h["root"], 4, 3), 32)
        if j % 2 == 0:
            st_.add(q.beat(h["b"]), 2 * q.bpb + 0.5, M.step(q, h["root"], 4, 4), 28, "trem+swell")
    tm = q.track("tension_travel", "cello_ens", "tension", art="trem", legato=True, gain_db=-1.0, sends={"hall": 0.6})
    tb = q.track("tension_travel_bass", "bass_ens", "tension", art="trem", legato=True, gain_db=1.0, sends={"hall": 0.4})
    for h in hs:
        tm.add(q.beat(h["b"]), 2 * q.bpb + 0.6, N(q, h["root"] + (1 if h["v"] in (0, 2) else 6), 3), 36)
        tb.add(q.beat(h["b"]), 2 * q.bpb + 0.6, subnote(q, h["root"]) + 12, 40)
    M.counter(q, "aftermath", inner, ("cello_solo", "violin_solo"), octv=3, vel=40, gain=-1.0, per_bar=1, name="after_line", octs={"violin_solo": 4})    # solo strings for loss
    cv = q.track("after_violas", "viola_ens", "aftermath", legato=True, gain_db=-3.0, sends={"hall": 0.8})
    for h in inner:
        for m in (N(q, h["root"], 3), N(q, h["root"] + 7, 3)):
            cv.add(q.beat(h["b"]), 2 * q.bpb + 0.8, m, 36, "sus+swell")
    if not s["folk_rest"]:
        M.counter(q, "rest", inner, ("viola_ens", "cello_solo"), octv=3, vel=30, gain=-3.0, per_bar=1, name="rest_line")
    # combat (round 8, Red War): the old combat tracks go, and the martial backbone is built from this suite's own cfg (redwar.py): its cells, theme, fanfare and form
    old = ("cello_ostinato", "bass_ostinato", "trombone_stabs", "violin_drive", "viola_drive", "timpani", "war_drum", "field_drum", "march_snare", "horn_motif", "trombone_motif",
           "combat_choir", "toms", "toms_hi", "cymbal", "anvil", "tuba_roots", "shout_", "arp_", "stabs")
    q.p.tracks = [t for t in q.p.tracks if not (t.stem in ("combat_lo", "combat_hi") and t.name.startswith(old))]
    cfg = dict(ident["combat"])
    cfg["theme"] = s["motifs"]["a"]
    cfg.setdefault("art", "stac")
    R.combat(q, cfg, hs, "combat_lo", "combat_hi")


def build_suite(sid):
    s = SUITES[sid]
    q = P(sid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], role="suite", spaces=dict(HALL), seed=sum(map(ord, sid)))
    for name, role, gain, ref, air in STEMS:
        q.stem(name, role, gain, ref, air)
    sc, bpb, nb = q.sc, q.bpb, s["bars"]
    segs = seg_chords(q, s["plan"])
    q.p.meta = {"motifs": {k: [list(t) for t in v] for k, v in s["motifs"].items()}, "segments": [list(x) for x in segs],
                "theme": "hearth motif 1 3 5 4 3 2 1", "palette": "dark cinematic: drones, divisi low strings, brass swells, choir, deep drums",
                "silence": "melody enters on %s only" % [e[0] for e in s["entries"]]}
    cache = {}
    hw = s["hall"]

    def T(name, inst, stem, **kw):
        k = (name, inst, stem)
        if k not in cache:
            kw.setdefault("sends", {"hall": hw})
            cache[k] = q.track(name, inst, stem, **kw)
        return cache[k]

    def drum(name, inst, stem, **kw):
        kw.setdefault("humanize", {"ms": 5.0, "vel": 5})
        return T(name, inst, stem, art="hit", **kw)

    # =========================================================================================== bed_low: the floor
    sub = T("sub", "sub", "bed_low", gain_db=11.0, legato=True, sends={"hall": 0.1})
    bass = T("basses", "bass_ens", "bed_low", legato=True, gain_db=9.5)
    vcl = T("cellos_divisi", "cello_ens", "bed_low", legato=True, gain_db=-1.0)
    vcl2 = T("cellos_upper", "cello_ens", "bed_low", legato=True, gain_db=-5.0)
    for i, (b, n, root, qual) in enumerate(segs):
        lo = subnote(q, root)
        sub.add(q.beat(b), n * bpb + 2.0, lo, 68)
        bass.add(q.beat(b), n * bpb + 1.6, lo if lo >= 33 else lo + 12, 58)
        ivs = QUAL[qual]
        vcl.add(q.beat(b), n * bpb + 1.4, N(q, root, 2), 54)
        vcl.add(q.beat(b), n * bpb + 1.4, N(q, root + 7, 2), 50)
        for k in ivs[1:]:
            if k not in (7, 12):
                vcl2.add(q.beat(b, 1.0), n * bpb + 0.5, N(q, root + k, 3), 40)
    q.swell(sub, curve(q, nb, -7, 0, 16, 0.0, 2))
    q.swell(bass, curve(q, nb, -6, 0, 8, 0.25, 2))
    q.swell(vcl, curve(q, nb, -8, 0, 12, 0.5, 2))
    q.swell(vcl2, curve(q, nb, -16, -3, 8, 0.0, 2))
    if s["drone5"]:
        dr = T("fifth_drone", "horn_ens", "bed_low", gain_db=-8.0, legato=True)
        for b, n, root, qual in segs:                       # the fifth of whatever chord is sounding (a fixed E would grind against the F and D minor)
            dr.add(q.beat(b), n * bpb + 2, N(q, root + 7, 2), 42)
        q.swell(dr, [(0, -12), (6, 0), (14, -6), (22, 0), (32, -12)])
    tb = T("tuba_pedal", "tuba", "bed_low", gain_db=-6.0, legato=True)
    for i in s["tuba"]:
        b, n, root, qual = segs[i]
        tb.add(q.beat(b, 2.0), n * bpb - 1.0, low(q, root, 28) + (12 if low(q, root, 28) < 28 else 0), 56, "sus+swell")

    # =========================================================================================== bed_mid: the middle
    ch = T("choir", s["choir"], "bed_mid", legato=True, gain_db=-1.0, sends={"hall": 0.75})
    for i in s["choir_segs"]:
        b, n, root, qual = segs[i]
        tones = voice(q, root, "m" if qual in ("m", "cl", "dim", "tri") else qual, 3, 4) if qual not in ("5", "5o") else [N(q, root, 3), N(q, root + 7, 3), N(q, root, 4)]
        for m in tones + [N(q, root, 2)]:
            ch.add(q.beat(b, 0.5), n * bpb + 1.5, m, 44, "sus")
    q.swell(ch, curve(q, nb, -10, 0, 16, 0.3, 2))
    hr = T("horns_pad", "horn_ens", "bed_mid", legato=True, gain_db=-1.0)
    for i in s["horn_segs"]:
        b, n, root, qual = segs[i]
        for m in voice(q, root, qual if qual not in ("cl", "tri", "dim") else "5", 2, 3)[:3]:
            hr.add(q.beat(b, 1.0), n * bpb, m, 46, "sus+swell")
    vla = T("violas", "viola_ens", "bed_mid", legato=True, gain_db=-1.5)
    vlh = T("violins_harm", "violin_ens", "bed_mid", art="harm", legato=True, gain_db=-4.0, sends={"hall": 0.8})
    for i in s["string_segs"]:
        b, n, root, qual = segs[i]
        for m in chord(q, root, qual if qual in ("M", "5", "5o", "sus2", "sus4", "add9", "dim", "tri", "cl") else "m", 3):
            vla.add(q.beat(b, 0.0), n * bpb + 1.0, m, 42)
        vlh.add(q.beat(b, 2.0), n * bpb - 1.0, N(q, root + 7, 4), 34)
        vlh.add(q.beat(b, 2.0), n * bpb - 1.0, N(q, root + (6 if qual in ("dim", "tri") else 4 if qual in ("M", "add9") else 3), 5), 30)
    # a brass swell (a braam, softened): trombones, tuba and horns open out over two bars and are cut by a deep hit
    bz = T("braam_trombones", "trombone", "bed_mid", gain_db=-3.0)
    bh = T("braam_horns", "horn_ens", "bed_mid", gain_db=-3.0)
    bt = T("braam_tuba", "tuba", "bed_mid", gain_db=-4.0)
    bd = drum("braam_hit", "war_drum", "bed_mid", gain_db=-8.0, sends={"hall": 0.5})
    bg = drum("braam_gong", "gong_deep", "bed_mid", gain_db=-14.0, sends={"hall": 0.7})
    for bar, ln in s["braams"]:
        j = min(len(segs) - 1, bar // 4)
        root, qual = segs[j][2], segs[j][3]
        pk = 62
        for m in (N(q, root, 2), N(q, root + 7, 2), N(q, root, 3)):
            bz.add(q.beat(bar), ln * bpb, m, pk, "sus+swell")
        for m in (N(q, root + 7, 2), N(q, root + (3 if qual in ("m", "dim", "cl", "tri") else 4), 3)):
            bh.add(q.beat(bar), ln * bpb, m, pk, "sus+swell")
        bt.add(q.beat(bar), ln * bpb, low(q, root, 28), pk, "sus+swell")
        bd.add(q.beat(bar + ln), 4.0, 36, 70)
        bg.add(q.beat(bar + ln), 6.0, 48, 60)

    # =========================================================================================== bed_high: the voice and the glass
    for bar, which, inst, vel, shift, octv, scl in s["entries"]:
        tr = T("lead_" + inst + "_%d" % bar, inst, "bed_high", legato=True, sends={"hall": 0.7, "chapel": 0.1}, gain_db=0.0 if inst != "tubular_bells" else -2.0)
        art = "hit" if inst == "tubular_bells" else "sus"
        line(q, tr, bar, s["motifs"][which], vel=vel, art=art, shift=shift, oct_=octv, scale=scl)
    bel = T("bells", "tubular_bells", "bed_high", art="hit", gain_db=-5.0, sends={"hall": 0.85, "chapel": 0.3}, humanize={"ms": 25.0, "vel": 5})
    for i, semi, octv in s["bells"]:
        b, n, root, qual = segs[i]
        if s.get("bell_rise") and i % 2 == 0:
            for k, d in enumerate([1, 5, 8, 10, 12]):                       # rung from the bottom of the peal to the top, a bar apart
                bel.add(q.beat(b + k * 0.9 + 0.5), 4.0, sc.midi(d) - 12, 34 + k * 4, "hit")
        else:
            bel.add(q.beat(b, 0.0), 6.0, N(q, root + semi, octv), 40, "hit")
    cel = T("celesta", "celesta", "bed_high", art="hit", gain_db=-4.0, sends={"hall": 0.9})
    for bar, semi in s["celesta"]:
        j = min(len(segs) - 1, bar // 4)
        for k, iv in enumerate((0, 7, 12)[:3]):
            m = N(q, segs[j][2] + semi % 12 + iv, 6)          # written pitch: the celesta sounds an octave under it (instruments.json)
            cel.add(q.beat(bar, 1.5 + k * 1.5), 4.0, m if m <= 96 else m - 12, 34, "hit")
    gl = T("glass", "wine_glass", "bed_high", gain_db=-5.0, legato=True, sends={"hall": 0.85}, attack=0.9)
    for i, semi in s["glass"]:
        b, n, root, qual = segs[i]
        gl.add(q.beat(b, 1.0), n * bpb - 2.0, N(q, root + semi, 5), 30, "sus")

    # =========================================================================================== tension: something is near
    tb2 = T("tension_basses", "bass_ens", "tension", art="trem", legato=True, gain_db=6.0)
    tc = T("tension_cellos", "cello_ens", "tension", art="trem", legato=True, gain_db=-1.0)
    tv = T("tension_violas", "viola_ens", "tension", art="trem", legato=True, gain_db=-2.0)
    tvl = T("tension_violins", "violin_ens", "tension", art="trem", legato=True, gain_db=-5.0, sends={"hall": 0.8})
    ts = T("tension_sub", "sub", "tension", legato=True, gain_db=8.0, sends={"hall": 0.1})
    for b in range(0, nb, 8):
        root = segs[min(len(segs) - 1, b // 4)][2]
        tb2.add(q.beat(b), 8 * bpb + 2, low(q, root, 28), 40)
        tc.add(q.beat(b), 8 * bpb + 2, N(q, root, 2), 36)
        tc.add(q.beat(b, 2.0), 7 * bpb, N(q, root + 1, 3), 36)                # a minor second against the root: it beats
        tv.add(q.beat(b, 4.0), 7 * bpb - 2, N(q, root + 6, 3), 34)            # and the tritone above it
        tvl.add(q.beat(b, 8.0), 6 * bpb, N(q, root + 1, 6), 30)
        tvl.add(q.beat(b, 8.0), 6 * bpb, N(q, root, 6), 28)
        ts.add(q.beat(b), 8 * bpb + 2, subnote(q, root), 60)
    q.swell(tb2, curve(q, nb, -14, 0, 8, 0.0, 1))
    q.swell(tc, curve(q, nb, -16, 0, 8, 0.25, 1))
    q.swell(tvl, curve(q, nb, -18, -2, 16, 0.5, 2))
    hb = drum("heartbeat", "war_drum", "tension", gain_db=-2.0, sends={"hall": 0.35})
    for b in range(2, nb):
        hb.add(q.beat(b, 0), 0.5, 36, 46)
        hb.add(q.beat(b, 0.75), 0.5, 36, 34)
    q.swell(hb, [(0, -10), (16, 0), (32, -10)])
    ar = T("tension_air", "air", "tension", legato=True, gain_db=-3.0, sends={"hall": 0.8})
    wg = T("tension_glass", "wine_glass", "tension", legato=True, gain_db=-6.0, sends={"hall": 0.85}, attack=1.0)
    rb = drum("tension_rumble", "rumble", "tension", gain_db=-8.0, sends={"hall": 0.6})
    for b in range(4, nb, 8):
        root = segs[min(len(segs) - 1, b // 4)][2]
        ar.add(q.beat(b, 0), 6 * bpb, N(q, root + 6, 4), 52)
        wg.add(q.beat(b + 2, 0), 5 * bpb, N(q, root + 1, 5), 28)
        wg.add(q.beat(b + 2, 0), 5 * bpb, N(q, root, 5), 26)
        rb.add(q.beat((b + 6) % nb, 0), 8.0, 36, 56)
    if s["tick"]:
        tk = drum("count", "clock_tick", "tension", gain_db=-6.0, sends={"chapel": 0.4})
        for b in range(nb):
            for k in range(bpb):
                tk.add(q.beat(b, k), 0.25, 72, 40 + (14 if k == 0 else 0))

    # =========================================================================================== combat_lo: the floor of the war
    tk1 = drum("timpani", "timpani", "combat_lo", gain_db=2.0, sends={"hall": 0.4})
    wd = drum("war_drum", "war_drum", "combat_lo", gain_db=-1.0, sends={"hall": 0.3})
    ost = T("cello_ostinato", "cello_ens", "combat_lo", art="stac", gain_db=-1.0, sends={"hall": 0.25}, humanize={"ms": 4.0, "vel": 5})
    ostb = T("bass_ostinato", "bass_ens", "combat_lo", art="stac", gain_db=6.0, sends={"hall": 0.2}, humanize={"ms": 4.0, "vel": 5})
    bz2 = T("trombone_stabs", "trombone", "combat_lo", gain_db=-1.0, legato=False)
    tu2 = T("tuba_roots", "tuba", "combat_lo", gain_db=5.0)
    av = drum("anvil", "anvil", "combat_lo", gain_db=-6.0, sends={"hall": 0.4})
    sb = T("combat_sub", "sub", "combat_lo", legato=True, gain_db=8.0, sends={"hall": 0.1})
    for i, (b, n, root, qual) in enumerate(segs):
        r2 = N(q, root, 2)
        lo = low(q, root, 28)
        osc = [r2, r2, r2, r2 + 1, r2, r2, r2 + 3 if qual in ("m", "dim", "cl") else r2 + 5, r2]
        osb = [lo if lo >= 33 else lo + 12]
        repeat_grid(q, ost, b, n, "xoxoXoxoxoxoXoxo", osc, 88, art="stac")
        repeat_grid(q, ostb, b, n, "X.o.X.o.X.o.X.o.", osb, 90, art="stac")
        repeat_grid(q, tk1, b, n, "X..g..X.x.g.X..x|X..g..x...gxX.x.", fit(N(q, root, 2), 38, 50), 100, art="hit")
        repeat_grid(q, wd, b, n, "X.......x...o...|X.......X.......", 36, 92, art="hit")
        sb.add(q.beat(b), n * bpb + 1.0, lo, 74)
        for bar in range(b, b + n, 2):
            stab(q, bz2, bar, 0.0, 1.5, [N(q, root, 2), N(q, root + 7, 2)], 80)
            stab(q, bz2, bar, 1.5, 0.75, [N(q, root, 2), N(q, root + 7, 2)], 70)
            tu2.add(q.beat(bar, 0), 3.0, lo + (12 if lo < 31 else 0), 82)
        for bar in range(b + 1, b + n, 2):
            av.add(q.beat(bar, 2.5), 1.0, 60, 70)
    for b in range(0, nb, 8):
        riser(q, b + 6, 0.0, 2, "combat_lo", gain=-8.0)
        tg = drum("combat_gong_%d" % b, "gong_deep", "combat_lo", gain_db=-10.0, sends={"hall": 0.7})
        tg.add(q.beat(b), 6.0, 48, 78)

    # =========================================================================================== combat_hi: the heat
    hh = T("horn_motif", "horn_ens", "combat_hi", legato=True, gain_db=0.0, sends={"hall": 0.45})
    tz = T("trombone_motif", "trombone", "combat_hi", legato=True, gain_db=-3.0, sends={"hall": 0.45})
    vs = T("violin_drive", "violin_ens", "combat_hi", art="stac", sends={"hall": 0.25}, gain_db=0.0, humanize={"ms": 4.0, "vel": 5})
    vo = T("viola_drive", "viola_ens", "combat_hi", art="stac", sends={"hall": 0.25}, gain_db=-2.0, humanize={"ms": 4.0, "vel": 5})
    cc = T("combat_choir", s["choir"] if s["choir"] != "choir_oo" else "choir_ah", "combat_hi", legato=True, gain_db=-1.0, sends={"hall": 0.65})
    tm = drum("toms", "tom_lo", "combat_hi", gain_db=-1.0, sends={"hall": 0.3})
    th = drum("toms_hi", "tom_hi", "combat_hi", gain_db=-3.0, sends={"hall": 0.3})
    cy = drum("cymbal", "cymbal_hit", "combat_hi", gain_db=-8.0, sends={"hall": 0.5})
    for bar in (4, 12, 20, 28):                                       # the tune at double speed, shouted by horns and trombones
        line(q, hh, bar, s["motifs"]["a"], vel=F + 6, oct_=-1, scale=0.5)
        line(q, tz, bar, s["motifs"]["a"], vel=F, oct_=-2, scale=0.5)
        line(q, hh, bar + 2, s["motifs"]["b"], vel=F + 6, oct_=-1, scale=0.5)
    for i, (b, n, root, qual) in enumerate(segs):
        q3 = [N(q, root + k, 4) for k in QUAL["m" if qual not in ("M", "add9", "5o", "5") else "5o"]]
        q.arp(vs, b, n, q3 + [q3[1] + 12 if len(q3) > 1 else q3[0] + 12, q3[0] + 12], step=0.25, vel=64, pattern="updown", art="stac")
        q.arp(vo, b, n, [m - 12 for m in q3], step=0.5, vel=58, pattern="up", art="stac")
        for m in voice(q, root, "5o" if qual in ("5", "5o") else "m", 3, 4):
            cc.add(q.beat(b), n * bpb + 0.5, m, 74, "sus+swell")
        repeat_grid(q, tm, b, n, "....X.....x.X...|....X..x..x.X.xX", fit(N(q, root, 3) + 2, 44, 53), 86, art="hit")
        repeat_grid(q, th, b, n, "..o...o.......o.|......o...o..o..", fit(N(q, root, 3) + 9, 52, 62), 74, art="hit")
        cy.add(q.beat(b), 4.0, 60, 70)

    # =========================================================================================== aftermath: the quiet after
    ac = T("after_choir", "choir_oo", "aftermath", legato=True, gain_db=0.0, sends={"hall": 0.85})
    for b, n, root, qual in segs:
        for m in voice(q, root, "5o" if qual in ("5", "5o", "sus2", "sus4") else "m", 3, 4):
            ac.add(q.beat(b), n * bpb + 2.0, m, 42)
    q.swell(ac, [(0, -8), (4, 0), (12, -2), (20, 0), (28, -4), (32, -8)])
    asub = T("after_sub", "sub", "aftermath", legato=True, gain_db=-4.0, sends={"hall": 0.1})
    for b, n, root, qual in segs[::2]:
        asub.add(q.beat(b), 2 * n * bpb - 2, subnote(q, root), 56)
    asolo = T("after_cello", "cello_solo", "aftermath", legato=True, sends={"hall": 0.75})
    for bar in (2, 18):
        line(q, asolo, bar, s["motifs"]["a"], vel=50, oct_=-1, scale=2.0)
    ab = T("fall_bells", "tubular_bells", "aftermath", art="hit", gain_db=-4.0, sends={"hall": 0.9, "chapel": 0.3})
    for k, bar in enumerate(range(1, nb, 2)):
        ab.add(q.beat(bar, 0.5), 8.0, sc.midi([5, 4, 3, 2, 1, 7, 5, 3][k % 8]) + (0 if k % 8 < 5 else -12), 38, "hit")
    avl = T("after_violas", "viola_ens", "aftermath", legato=True, gain_db=-3.0)
    for i in (1, 5):
        b, n, root, qual = segs[i]
        for m in chord(q, root, "5o", 3):
            avl.add(q.beat(b), n * bpb + 2.0, m, 36, "sus+swell")

    # =========================================================================================== rest: by a fire
    if s["folk_rest"]:
        # the village, the inn: the one place the folk colour stays (modal harp, one cello, a viola)
        rh = T("rest_harp", "harp", "rest", gain_db=-3.0, sends={"hall": 0.5})
        for b, n, root, qual in segs:
            q.arp(rh, b, n, sc.chord(1 + [0, 6, 3, 0, 2, 6, 3, 4][segs.index((b, n, root, qual))], "triad", 0) + [sc.midi(8)], step=1.0, vel=40, pattern="updown")
        rc = T("rest_cello", "cello_solo", "rest", legato=True)
        for bar in (4, 20):
            line(q, rc, bar, s["motifs"]["a"], vel=50, oct_=-1)
        rp = T("rest_pad", "viola_ens", "rest", legato=True, gain_db=-4.0)
        for b, n, root, qual in segs:
            for m in chord(q, root, "5o", 3):
                rp.add(q.beat(b), n * bpb + 1.0, m, 34)
    else:
        rp = T("rest_pad", "viola_ens", "rest", legato=True, gain_db=-3.0)
        rc = T("rest_cello", "cello_solo", "rest", legato=True)
        rch = T("rest_choir", "choir_oo", "rest", legato=True, gain_db=-4.0, sends={"hall": 0.8})
        rs = T("rest_sub", "sub", "rest", legato=True, gain_db=-5.0, sends={"hall": 0.1})
        for b, n, root, qual in segs:
            for m in chord(q, root, "5o", 3):
                rp.add(q.beat(b), n * bpb + 1.0, m, 34)
            rs.add(q.beat(b), n * bpb + 1.5, subnote(q, root), 50)
        for i in (1, 4, 6):
            b, n, root, qual = segs[i]
            for m in voice(q, root, "5o", 3, 4):
                rch.add(q.beat(b), n * bpb + 1.0, m, 34)
        for bar in (4, 20):
            line(q, rc, bar, s["motifs"]["a"], vel=50, oct_=-1)
    _sacred(q, s, segs, T, drum)
    _motion(q, s, segs, T)
    for st_, fx_ in SUITE_FX.items():
        q.p.stems[st_].update(fx_)
    q.p.stems["combat_lo"]["gain_db"] += s.get("combat_db", 0.0)
    clear_seam(q.p, ("bed_high", "bed_mid", "aftermath"), 6.0)
    q.p.tracks = [t for t in q.p.tracks if t.notes]
    M.deconflict(conform(q.p))
    return q.p
