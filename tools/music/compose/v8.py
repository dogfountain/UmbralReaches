"""Score v8 (round 9, Luke 25 Nov): the finishing pass every piece goes through after its builder and the consonance pass.

  1. Articulation.  Long held notes in the strings, brass and winds are no longer one flat sustain: each is cut into bow strokes or breaths (2 to 3 s) that follow
     a phrase arc (a swell into the middle, a decay at the end) with a new onset at each change; the long ones also break into spiccato, pizzicato or staccato
     figures for their last part; chords of four or more notes are thinned to three; velocity is humanised by about 10% and timing by 14 to 24 ms; combat and
     boss music sends 45% less to the hall (a shorter reverb).
  2. The organ (compose/organ.py): the old flat organ tracks go, and PLANS write real organ in about 30% of the score: lines, pedal, swells, registration changes.
Hearthward is left as it was (its folk rest stem is unchanged by order)."""
import random

from compose.organ import Organ, UNPITCHED

SUSTAINED = {"violin_ens", "viola_ens", "cello_ens", "bass_ens", "violin_solo", "cello_solo", "horn_ens", "trombone", "trumpet", "tuba", "flute", "oboe", "bassoon",
             "clarinet", "bass_clarinet", "alto_flute"}
STRINGS = {"violin_ens", "viola_ens", "cello_ens", "bass_ens", "violin_solo", "cello_solo"}
LOW = {"bass_ens", "tuba", "bassoon", "cello_ens"}
FLOW = {"cello_ens", "viola_ens", "bass_ens", "cello_solo"}            # the strings that pluck for the short figures (the upper ones play spiccato)
PADS = {"choir_ah", "choir_oo", "choir_morph", "choir_men"}
LONG_S = 3.2          # a held note longer than this (seconds) is cut into strokes
STROKE_S = 2.5        # about this long a stroke
FIGURE_S = 7.0        # a note longer than this may end in a short figure

# ---- the organ plan: stem, from bar, to bar, kind, registration, velocity, pedal gain, arc ----------------------------------------------------------------
BED = 2.0
CMB = 3.0


def S(stem, a, b, kind, reg, vel=58, gain=None, arc="phrase"):
    if gain is None:
        gain = CMB if stem.startswith("combat") else 0.0 if stem in ("main",) else 4.0 if stem in ("base", "high") else BED
    return (stem, a, b, kind, reg, vel, gain, arc)


PLANS = {
    "aurel": [S("bed_low", 2, 9, "pedal", "soft"), S("bed_low", 11, 21, "chorale", "mid"), S("bed_low", 23, 31, "pedal", "full"),
              S("bed_mid", 6, 14, "tune", "soft"), S("bed_mid", 18, 28, "tune", "mid"),
              S("tension", 2, 12, "swell", "mid", arc="build"), S("tension", 16, 30, "chorale", "full"),
              S("aftermath", 1, 12, "chorale", "soft", arc="fade"), S("aftermath", 14, 26, "tune", "soft"),
              S("combat_lo", 4, 10, "drive", "full", 62), S("combat_lo", 20, 28, "drive", "full", 62),
              S("rest", 4, 14, "chorale", "soft", arc="flat"), S("bed_high", 8, 12, "tune", "soft", 50)],
    "peal": [S("bed_low", 4, 12, "pedal", "soft"), S("bed_low", 18, 30, "chorale", "mid"),
             S("bed_mid", 8, 16, "tune", "soft"), S("bed_mid", 20, 28, "tune", "mid"),
             S("tension", 2, 10, "swell", "mid", arc="build"), S("tension", 18, 26, "chorale", "full"),
             S("aftermath", 2, 10, "chorale", "soft", arc="fade")],
    "ending": [S("bed_low", 3, 9, "pedal", "soft"), S("bed_low", 11, 21, "chorale", "mid"), S("bed_low", 23, 32, "pedal", "full"),
               S("bed_mid", 6, 14, "tune", "soft"), S("bed_mid", 18, 30, "tune", "mid"),
               S("tension", 2, 14, "swell", "mid", arc="build"), S("tension", 20, 31, "chorale", "full"),
               S("aftermath", 1, 16, "chorale", "soft", arc="fade"), S("aftermath", 18, 28, "tune", "soft"),
               S("rest", 4, 16, "chorale", "soft", arc="flat"), S("bed_high", 10, 16, "tune", "soft", 50),
               S("combat_lo", 22, 31, "drive", "full", 62)],
    "region_ossuary": [S("main", 1, 7, "pedal", "soft"), S("main", 7, 13, "chorale", "mid"), S("main", 13, 19, "tune", "mid"), S("main", 19, 27, "chorale", "full", arc="build")],
    "region_rift": [S("main", 1, 7, "swell", "mid", arc="build"), S("main", 7, 15, "chorale", "full"), S("main", 15, 23, "pedal", "full", arc="fade")],
    "region_heights": [S("main", 2, 10, "tune", "soft"), S("main", 10, 20, "chorale", "mid"), S("main", 20, 27, "tune", "soft", arc="fade")],
    "boss_bone_abbot": [S("base", 1, 8, "chorale", "mid", 62), S("base", 8, 17, "drive", "full", 66), S("base", 17, 23, "chorale", "full", 66),
                        S("high", 3, 11, "tune", "mid", 62), S("high", 14, 22, "tune", "full", 62)],
    "boss_r37_hierarch": [S("base", 1, 9, "pedal", "full", 64), S("base", 9, 17, "chorale", "full", 66), S("base", 17, 23, "drive", "full", 66),
                          S("high", 5, 13, "tune", "mid", 60), S("high", 15, 22, "chorale", "full", 64)],
    "stinger_act": [S("main", 0, 5, "swell", "full", 70, 2.0)],
    "stinger_victory": [S("main", 0, 5, "chorale", "tutti", 72, 2.0, arc="flat")],
    "stinger_defeat": [S("main", 0, 4, "chorale", "soft", 62, 1.0, arc="fade")],
    "interior_hall": [S("bed_low", 1, 15, "pedal", "soft", 52), S("bed_mid", 3, 15, "chorale", "soft", 50), S("bed_high", 7, 14, "tune", "soft", 46)],
    "interior_crypt": [S("bed_low", 1, 15, "pedal", "full", 52), S("bed_mid", 4, 14, "chorale", "soft", 48)],
}
OLD_ORGAN = set(PLANS)
SKIP = {"hearthward"}


def thin_voicings(piece):
    """A chord of four or more long notes in one track keeps its lowest, highest and one middle note (octave doublings go first)."""
    for t in piece.tracks:
        if t.instrument not in SUSTAINED | PADS:
            continue
        groups = {}
        for n in t.notes:
            if n[1] >= 2.0:
                groups.setdefault((round(n[0], 2), round(n[1], 2)), []).append(n)
        drop = []
        for g in groups.values():
            if len(g) < 4:
                continue
            g.sort(key=lambda n: n[2])
            seen, keep = set(), []
            for n in g:
                if n[2] % 12 in seen:
                    drop.append(n)
                else:
                    seen.add(n[2] % 12)
                    keep.append(n)
            while len(keep) > 3:
                mid = keep[len(keep) // 2]
                keep.remove(mid)
                drop.append(mid)
        if drop:
            ids = {id(n) for n in drop}
            t.notes = [n for n in t.notes if id(n) not in ids]


def articulate(piece, rng):
    """Cut long held notes into phrased strokes (see the module doc)."""
    spb = 60.0 / piece.bpm
    long_s, stroke_s = (2.0, 1.3) if piece.role == "stinger" else (LONG_S, STROKE_S)      # a stinger is short: its held notes are cut sooner
    for t in piece.tracks:
        if t.instrument not in SUSTAINED or t.art.partition("+")[0] not in ("", "sus"):
            continue
        out = []
        for n in t.notes:
            beat, dur, midi, vel, art = n
            head, _, shape = (art or t.art).partition("+")
            if head not in ("", "sus") or dur * spb < long_s or shape in ("rev",):
                out.append(n)
                continue
            k = max(2, int(round(dur * spb / stroke_s)))
            cut = max(1.0, round(dur / k * 2) / 2.0)                     # strokes land on half beats
            k = max(2, int(dur // cut))
            bounds = [beat + i * cut for i in range(k)] + [beat + dur]
            if bounds[-1] - bounds[-2] < 0.75 * cut and k > 2:           # a stub at the end joins the stroke before
                bounds.pop(-2)
                k -= 1
            figure = len(bounds) - 1 > 3 and dur * spb > FIGURE_S and t.instrument not in LOW - {"cello_ens"} and rng.random() < 0.55
            split = len(bounds) - 1 - (2 if figure and len(bounds) - 1 > 3 else 0)
            for i in range(len(bounds) - 1):
                s0, s1 = bounds[i], bounds[i + 1]
                if figure and i >= split:
                    break
                arc = 0.82 + 0.22 * __import__("math").sin(3.14159 * (i + 0.5) / (len(bounds) - 1))
                v = int(max(1, min(127, vel * arc * rng.uniform(0.94, 1.04))))
                last = i == len(bounds) - 2 and not figure
                if t.instrument in LOW:
                    shp = ""
                elif i == 0 and len(bounds) - 1 >= 3 and shape == "":
                    shp = "swell"
                elif last:
                    shp = "fall"
                else:
                    shp = shape if (i == 0 and shape) else ""
                out.append([s0, s1 - s0, midi, v, "sus" + ("+" + shp if shp else "")])
            if figure and len(bounds) - 1 > 3:
                a = bounds[split]
                stepb = 1.0 if piece.bpm >= 70 else 0.5
                nm = "pizz" if t.instrument in FLOW and rng.random() < 0.6 else "stac"
                j = 0
                x = a
                while x < bounds[-1] - 0.4:
                    out.append([x, min(0.5, stepb), midi, int(max(8, vel * (0.9 - 0.04 * j) * rng.uniform(0.92, 1.05))), nm])
                    x += stepb * (1.0 if j % 3 != 2 else 1.5)
                    j += 1
        t.notes = [n for n in out if n[0] < piece.beats - 0.02]


def pulse_subs(piece):
    """The sub drone of an interior or a stinger is the steadiest sound in them: it breathes bar by bar (each bar a swell that is let go)."""
    if piece.role not in ("interior", "stinger"):
        return
    bpb = piece.beats_per_bar
    for t in piece.tracks:
        if t.instrument != "sub":
            continue
        out = []
        for beat, dur, midi, vel, art in t.notes:
            if piece.role == "stinger":                    # a thump that dies away, not a held sine
                out.append([beat, dur, midi, vel, "sus+fall"])
                continue
            if dur < 1.5 * bpb:
                out.append([beat, dur, midi, vel, art])
                continue
            x = beat
            end = beat + dur
            i = 0
            while x < end - 0.5:
                d = min(bpb, end - x)
                out.append([x, d + (0.5 if x + d < end else 0.0), midi, int(vel * (0.8 if i % 2 else 1.0)), "sus+swell"])
                x += bpb
                i += 1
        t.notes = [n for n in out if n[0] < piece.beats - 0.02]


def humanize(piece):
    for t in piece.tracks:
        ms = float(t.humanize.get("ms", 0.0))
        if ms <= 0.0:
            continue
        vs = [n[3] for n in t.notes]
        avg = sum(vs) / len(vs) if vs else 60
        if t.instrument in UNPITCHED:
            t.humanize = {"ms": max(ms, 10.0), "vel": int(max(t.humanize.get("vel", 0), round(0.09 * avg)))}
        else:
            t.humanize = {"ms": min(24.0, max(ms, 16.0)), "vel": int(min(12, max(t.humanize.get("vel", 0), round(0.10 * avg))))}


def short_reverb(piece):
    for t in piece.tracks:
        if t.stem.startswith("combat") or piece.role == "boss":
            t.sends = {k: v * 0.55 for k, v in t.sends.items()}


def finish(piece):
    import os
    pid = piece.id
    if pid in SKIP or os.environ.get("UMBRAL_V7"):       # UMBRAL_V7=1 gives the v7 note data back (for comparisons)
        return piece
    if False:
        return piece
    rng = random.Random(sum(map(ord, pid)) + 99)
    if pid in PLANS:
        o = Organ(piece)                                     # the harmony is read before the old organ goes
        piece.tracks = [t for t in piece.tracks if not t.instrument.startswith("organ")]
        piece = _finish_with(piece, o, PLANS[pid], rng)
    else:
        piece.tracks = [t for t in piece.tracks if not t.instrument.startswith("organ")]
        _common(piece, rng)
    piece.tracks = [t for t in piece.tracks if t.notes]
    return piece.validate()


def _common(piece, rng):
    thin_voicings(piece)
    articulate(piece, rng)
    pulse_subs(piece)
    humanize(piece)
    short_reverb(piece)


def _finish_with(piece, o, plan, rng):
    _common(piece, rng)
    o.write(plan)
    return piece
