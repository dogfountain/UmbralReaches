"""The dark cinematic vocabulary (Elden Ring, Bloodborne, Dark Souls, Destiny 2's darker cues): drones and pedal tones, divisi low
strings, brass swells and stabs, deep drums, a sung choir, sparse high colour. Layered on dsl.P; nothing here makes sound.

Pitch is written as SEMITONES ABOVE THE PIECE'S TONIC (not scale degrees), so a piece can move by a chromatic mediant or lean on a
flat second without a mode table in the way:  N(q, 3, 2) = the minor third above the tonic, in octave 2 (C4 = octave 4).
Chords are (root semitones, quality): QUAL below. Rhythm is written as a GRID string, one char per grid step of a bar:
  X loud   x firm   o soft   g ghost   . rest      "X...x...X.x.x..g"   (16 steps = a 4/4 bar in sixteenths; bars separated by | or space)
Swells: a note with art "sus+swell" grows from nothing to its peak at its end (a brass swell, a string crescendo); "sus+fall" dies away;
a one-shot with art "hit+rev" is played backwards so it ends on the beat after it (a riser into a hit)."""
from compose.dsl import MP, MF, F, FF, PP, P

QUAL = {
    "5": [0, 7], "5o": [0, 7, 12], "m": [0, 3, 7], "M": [0, 4, 7], "m7": [0, 3, 7, 10], "m9": [0, 3, 7, 14], "sus2": [0, 2, 7], "sus4": [0, 5, 7],
    "b2": [0, 1, 7], "dim": [0, 3, 6], "mM7": [0, 3, 7, 11], "M7": [0, 4, 7, 11], "7": [0, 4, 7, 10], "tri": [0, 6, 12], "cl": [0, 1, 2],
    "add9": [0, 4, 7, 14], "lyd": [0, 4, 7, 11, 14, 18], "m6": [0, 3, 7, 9], "quartal": [0, 5, 10], "m11": [0, 3, 7, 10, 17], "o": [0], "sus2o": [0, 7, 14],
    "phr": [0, 1, 5, 7], "loc": [0, 3, 6], "m_b6": [0, 3, 7, 8], "5b9": [0, 7, 13], "aug": [0, 4, 8],
}
STEP = {"X": 1.0, "x": 0.78, "o": 0.55, "g": 0.32}


def N(q, semi, octv=3):
    """The MIDI note `semi` semitones above the tonic in octave `octv` (C4 = 60)."""
    return q.sc.root + 12 * (octv - 4) + int(semi)


def fit(m, lo, hi):
    """The octave of MIDI note m that lies in [lo, hi] (a drum is tuned to the chord's root inside its own range)."""
    while m < lo:
        m += 12
    while m > hi:
        m -= 12
    return m


def low(q, semi, floor=29):
    """The tonic-relative pitch as the lowest tone a bass should play: octave 1 or 2, never under `floor` (F1 = 43.7 Hz)."""
    m = N(q, semi, 1)
    while m < floor:
        m += 12
    return m


def subnote(q, semi):
    """The sub-bass pitch for a root: always a real 31-58 Hz fundamental (MIDI 23-34), whatever the key, so the low end is felt and not only heard."""
    m = N(q, semi, 1)
    while m > 34:
        m -= 12
    while m < 23:
        m += 12
    return m


def chord(q, root, qual, octv=3, add=()):
    return [N(q, root + i, octv) for i in list(QUAL[qual]) + list(add)]


def voice(q, root, qual, lo=2, top=4):
    """An open voicing: the root in octave `lo`, the other tones spread upward alternately an octave higher, kept under octave `top` + 1."""
    ivs = QUAL[qual]
    out = [N(q, root + ivs[0], lo)]
    for k, i in enumerate(ivs[1:]):
        out.append(N(q, root + i, lo + 1 + (k % 2) * (1 if top > lo + 1 else 0)))
    return out


def seg_chords(q, plan):
    """plan: [(bars, root, qual), ...] covering the piece -> [(bar, bars, root, qual)]."""
    out, b = [], 0
    for n, root, qual in plan:
        out.append((b, n, root, qual))
        b += n
    return out


def grid(q, tr, bar, pat, midi, vel=96, step=None, art="", every=1, lift=None):
    """Write a rhythm grid onto track `tr` from bar `bar`. pat: bars separated by '|' (or spaces); each char one step (default a sixteenth of
    a beat in 4/4: 16 per bar; with 3 beats a bar 12 per bar). `midi` is a note or a list cycled per hit (an ostinato's pitches)."""
    bars = pat.replace("|", " ").split()
    st = step or 0.25
    k = 0
    for bi, bs in enumerate(bars):
        for i, ch in enumerate(bs):
            if ch in STEP:
                m = midi[k % len(midi)] if isinstance(midi, (list, tuple)) else midi
                tr.add(q.beat(bar + bi * every, i * st), st * 1.6, m, int(min(127, max(1, vel * STEP[ch]))), art)
                k += 1


def repeat_grid(q, tr, bar0, bars, pat, midi, vel=96, step=None, art="", skip=()):
    """The same one- or few-bar grid over `bars` bars (a pattern of several bars repeats as a block)."""
    nb = len(pat.replace("|", " ").split())
    if nb == 0:
        return
    b = bar0
    while b < bar0 + bars:
        if (b - bar0) // nb not in skip and b + nb <= bar0 + bars:
            grid(q, tr, b, pat, midi, vel, step, art)
        b += nb


def hold(q, tr, bar, bars, midis, vel=MP, art="", extra=1.0, beat=0.0, stagger=0.0):
    """Sustained chord tones from bar (+beat) for `bars` bars + extra beats (overlap into the next chord). stagger: each tone enters later."""
    for k, m in enumerate(midis):
        tr.add(q.beat(bar, beat) + k * stagger, bars * q.bpb + extra - beat - k * stagger, m, vel, art)


def swell_hold(q, tr, bar, bars, midis, peak=F, beat=0.0, extra=0.0):
    """A held chord that swells to its peak over its length (a brass or string crescendo). It ends with its gate: cut it with a hit."""
    for m in midis:
        tr.add(q.beat(bar, beat), bars * q.bpb - beat + extra, m, peak, "sus+swell")


def breathe(q, tr, points):
    """A slow volume line: points [(bar, db)]: the drone's breathing."""
    q.swell(tr, points)


def curve(q, bars, lo=-9.0, hi=0.0, period=8, phase=0.0, step=2):
    """A breathing volume line over the piece: rises and falls once per `period` bars between lo and hi dB."""
    import math
    pts = []
    for b in range(0, bars + 1, step):
        pts.append((b, lo + (hi - lo) * (0.5 - 0.5 * math.cos(2 * math.pi * (b / period + phase)))))
    return pts


def line(q, tr, bar, tokens, beat=0.0, vel=MF, art="sus", shift=0, oct_=0, scale=1.0):
    """The motif from `bar` (+beat), duration scaled; degree tokens as dsl.P.line. Returns the beat after its last note."""
    t = q.beat(bar, beat)
    for tok in tokens:
        deg, dur = tok[0], tok[1] * scale
        v = tok[2] if len(tok) > 2 and tok[2] else vel
        alt = tok[3] if len(tok) > 3 else 0
        if deg is not None:
            tr.add(t, dur * 0.98, q.sc.midi(deg + shift, alt) + 12 * oct_, v, art)
        t += dur
    return t


def stab(q, tr, bar, beat, dur, midis, vel=F, art=""):
    for m in midis:
        tr.add(q.beat(bar, beat), dur, m, vel, art)


def riser(q, bar, beat, bars, stem, gain=-4.0, hit_vel=100, space="hall"):
    """A cymbal swell that lands on bar+bars with a deep gong-and-drum hit: the cinematic 'here it comes'."""
    cs = q.track("riser_%d" % (bar,), "cymbal_swell", stem, art="hit", gain_db=gain, sends={space: 0.5}, humanize={"ms": 0.0, "vel": 0})
    cs.add(q.beat(bar, beat), bars * q.bpb - beat, 60, 70, "hit+rev")


CHANT_SYL = ("choir_chant", "choir_chant_t", "choir_chant_s", "choir_chant_k")


def chant(q, stem, bar, tokens, vel=70, oct_=-1, name="chant", fifth=True, gain=0.0, sylls=CHANT_SYL, send=0.75, beat=0.0, scale=1.0):
    """Plainchant: a men's choir in unison singing Latin-like syllables (each note takes the next of `sylls`: m-o, t-a, s-e, k-o-u), doubled a
    fifth below (organum). tokens are dsl degree tokens; notes are short and syllabic with a soft consonant onset."""
    cache = q.__dict__.setdefault("_chant_tracks", {})

    def tr(inst, tag):
        k = (stem, name, inst, tag)
        if k not in cache:
            cache[k] = q.track("%s_%s_%s%s" % (name, stem, inst.replace("choir_", ""), tag), inst, stem, gain_db=gain - (3.0 if tag else 0.0), legato=False,
                               attack=0.07, release=0.45, sends={"hall": send, "chapel": 0.35} if "chapel" in q.p.spaces else {"hall": send},
                               humanize={"ms": 18.0, "vel": 5})
        return cache[k]
    t = q.beat(bar, beat)
    i = 0
    for tok in tokens:
        deg, dur = tok[0], tok[1] * scale
        v = tok[2] if len(tok) > 2 and tok[2] else vel
        if deg is not None:
            m = q.sc.midi(deg, tok[3] if len(tok) > 3 else 0) + 12 * oct_
            inst = sylls[i % len(sylls)]
            i += 1
            tr(inst, "").add(t, max(0.4, dur * 0.92), m, v, "sus")
            if fifth:
                tr(inst, "_5").add(t, max(0.4, dur * 0.92), m - 7, v - 6, "sus")
        t += dur
    return t


ORGAN_OK = {"region_ossuary", "boss_bone_abbot", "boss_r37_hierarch", "interior_hall", "interior_crypt"}     # round 8: the organ belongs to the sacred places only


def orch_floor(q, stem, segs, vel=64, chords=False, gain=0.0, extra=1.0):
    """The floor everywhere else (round 8, 'why is the whole score an organ?'): contrabasses and a tuba on each segment's root, a contrabassoon for colour, a timpani
    roll swelling into the segment in the beds, and (when `chords`) divisi cellos and horns for the voicing: string and brass weight, not a pipe."""
    bas = q.track("basses_floor_" + stem, "bass_ens", stem, legato=True, gain_db=gain - 1.0, sends={"hall": 0.4})
    tub = q.track("tuba_floor_" + stem, "tuba", stem, legato=True, gain_db=gain - 2.0, sends={"hall": 0.5})
    cbn = q.track("contrabassoon_" + stem, "bassoon", stem, legato=True, gain_db=gain - 5.0, sends={"hall": 0.6})
    tim = q.track("timpani_roll_" + stem, "timpani", stem, art="roll", gain_db=gain - 4.0, sends={"hall": 0.6}) if stem.startswith("bed") else None
    cel = q.track("cellos_voicing_" + stem, "cello_ens", stem, legato=True, gain_db=gain - 6.0, sends={"hall": 0.6}) if chords else None
    hrn = q.track("horns_voicing_" + stem, "horn_ens", stem, legato=True, gain_db=gain - 7.0, sends={"hall": 0.7}) if chords else None
    for b, n, root, qual in segs:
        lo = low(q, root, 28)
        bas.add(q.beat(b), n * q.bpb + extra, lo if lo >= 33 else lo + 12, vel - 6)
        tub.add(q.beat(b), n * q.bpb + extra, lo if lo >= 29 else lo + 12, vel - 8, "sus+swell" if (b // max(n, 1)) % 2 else "sus")
        cbn.add(q.beat(b, 1.0), n * q.bpb - 1.0, max(34, N(q, root, 2) - (12 if N(q, root, 2) - 12 >= 34 else 0)), vel - 14)
        if tim:
            tim.add(q.beat(b), min(n, 2) * q.bpb, fit(N(q, root, 2), 38, 50), vel - 4, "roll+swell")
        if cel:
            for m in chord(q, root, "5o" if qual in ("5", "5o", "sus2", "sus4", "b2", "loc", "tri", "dim", "cl") else qual, 2)[:3]:
                cel.add(q.beat(b, 1.0), n * q.bpb - 1.0 + extra, m, vel - 22)
            for m in (N(q, root + 7, 2), N(q, root + 12, 3)):
                hrn.add(q.beat(b, 2.0), n * q.bpb - 2.0 + extra, m, vel - 24, "sus+swell")
    return bas


def organ_floor(q, stem, segs, vel=64, thirty_two=True, chords=False, gain=0.0, extra=1.0):
    """The cathedral floor: a 16' organ pedal on each segment's root (and the 32' an octave under it), a 5th above it for the organum. Only in the sacred places
    (ORGAN_OK, and the last third of the Ending); everywhere else the same call gives the orchestral floor (orch_floor)."""
    if q.p.id == "ending":
        late = [sg for sg in segs if sg[0] >= 24]
        early = [sg for sg in segs if sg[0] < 24]
        if early:
            orch_floor(q, stem, early, vel, chords, gain, extra)
        segs = late
        if not segs:
            return None
    elif q.p.id not in ORGAN_OK:
        return orch_floor(q, stem, segs, vel, chords, gain, extra)
    p16 = q.track("organ_pedal_" + stem, "organ_pedal", stem, legato=True, gain_db=gain, sends={"hall": 0.8})
    p32 = q.track("organ32_" + stem, "organ32", stem, legato=True, gain_db=gain - 1.0, sends={"hall": 0.6}) if thirty_two else None
    ch = q.track("organ_chords_" + stem, "organ_loud", stem, legato=True, gain_db=gain - 6.0, sends={"hall": 0.9}) if chords else None
    for b, n, root, qual in segs:
        r = low(q, root, 36)
        r = r if r >= 36 else r + 12
        p16.add(q.beat(b), n * q.bpb + extra, r, vel)
        p16.add(q.beat(b), n * q.bpb + extra, r + 7, vel - 8)
        if p32:
            p32.add(q.beat(b), n * q.bpb + extra, r, vel + 2)
        if ch:
            for m in chord(q, root, "5o" if qual in ("5", "5o", "sus2", "sus4", "b2", "loc", "tri", "dim", "cl") else qual, 3):
                ch.add(q.beat(b, 1.0), n * q.bpb - 1.0 + extra, m, vel - 22)
    return p16


def sparkle(q, stem, segs, vel=52, gain=0.0, every=1, air=False):
    """Brightness on top (so the dark mix is not muffled): high violin tremolo on each chord's fifth and tenth, a glockenspiel and bell glinting on the
    downbeats, a bell tree sweep now and then. Everything sits in the 2-10 kHz region where the low brass and choir have nothing."""
    vt = q.track("sparkle_trem_" + stem, "violin_ens", stem, art="trem", legato=True, gain_db=gain - 2.0, sends={"hall": 0.8})
    gl = q.track("sparkle_glock_" + stem, "glockenspiel", stem, art="hit", gain_db=gain - 1.0, sends={"hall": 0.85}, humanize={"ms": 12.0, "vel": 6})
    bt = q.track("sparkle_bells_" + stem, "tubular_bells", stem, art="hit", gain_db=gain - 3.0, sends={"hall": 0.9}, humanize={"ms": 8.0, "vel": 5})
    for i, (b, n, root, qual) in enumerate(segs):
        if i % every:
            continue
        for k in (7, 19):
            vt.add(q.beat(b), n * q.bpb + 1.0, N(q, root + k, 5), vel, "trem+swell")
        for j, k in enumerate((12, 19, 24)):
            gl.add(q.beat(b, j * 1.5), 4.0, N(q, root + k, 5), vel - 6, "hit")
        bt.add(q.beat(b, 0.0), 8.0, N(q, root + 12, 4), vel - 4, "hit")
    if air:                       # a real air layer: a bowed suspended cymbal swelling into each new chord, a bell tree sweeping down from it
        cb = q.track("air_cymbal_" + stem, "cymbal_bow", stem, art="hit", gain_db=gain - 4.0, sends={"hall": 0.7}, humanize={"ms": 0.0, "vel": 0})
        tr = q.track("air_belltree_" + stem, "bell_tree", stem, art="hit", gain_db=gain - 3.0, sends={"hall": 0.8}, humanize={"ms": 10.0, "vel": 6})
        for i, (b, n, root, qual) in enumerate(segs):
            if i % every:
                continue
            end = b + n
            cb.add(q.beat(max(b, end - 1)), q.bpb, 60, vel, "hit+swell")
            tr.add(q.beat(b, 0.0), 4.0, 60, vel - 8, "hit")
    return vt


def sub_under(q, stem, bar_beats, vel=96, gain=0.0, dur=3.5):
    """A sub-bass 'drop' under a hit: a sine on the chord's root held a few beats (bar_beats = [(bar, beat, midi), ...]; midi in the sub range)."""
    tr = q.track("sub_hits_" + stem, "sub", stem, legato=False, gain_db=gain, sends={"hall": 0.1}, attack=0.01, release=1.4, humanize={"ms": 0.0, "vel": 0})
    for bar, beat, m in bar_beats:
        tr.add(q.beat(bar, beat), dur, m, vel, "sus")
    return tr


# the written range each pitched instrument is kept to (MIDI): a note outside it is moved by octaves, so an arpeggio or a voicing never asks a horn for
# a note it cannot play or a violin for one that screams. Harmonics sound an octave above what is written, so their top is an octave lower.
RANGES = {"horn_ens": (34, 77), "trombone": (38, 74), "tuba": (28, 62), "trumpet": (55, 82), "violin_ens": (55, 96), "viola_ens": (48, 86),
          "cello_ens": (36, 76), "cello_solo": (36, 79), "violin_solo": (55, 100), "bass_ens": (28, 60), "choir_ah": (38, 82), "choir_oo": (38, 82),
          "choir_morph": (38, 82), "choir_men": (38, 76), "choir_chant": (38, 74), "choir_chant_t": (38, 74), "choir_chant_s": (38, 74), "choir_chant_k": (38, 74),
          "voice_solo": (55, 84), "organ": (24, 96), "organ_loud": (36, 96), "organ_pedal": (30, 60), "organ32": (30, 60), "bassoon": (34, 75), "wine_glass": (60, 96), "bass_clarinet": (62, 94), "alto_flute": (60, 88)}


def conform(piece):
    """Move every note of a pitched instrument into its range by whole octaves (see RANGES). Returns the piece."""
    for t in piece.tracks:
        r = RANGES.get(t.instrument)
        if not r:
            continue
        for n in t.notes:
            lo, hi = r
            if (n[4] or t.art).partition("+")[0] == "harm":
                hi -= 12
            while n[2] > hi and n[2] - 12 >= lo:
                n[2] -= 12
            while n[2] < lo and n[2] + 12 <= hi:
                n[2] += 12
    return piece


def clear_seam(piece, stems, beats=6.0):
    """A loop must be continuous: nothing struck or begun in the first `beats` beats of the listed stems (so the end of the piece, ringing into its
    start through the folded reverb, is not followed by a silence-then-strike at bar 0). Early notes are moved later by `beats`."""
    for t in piece.tracks:
        if t.stem in stems:
            for n in t.notes:
                if n[0] < beats and n[0] + beats < piece.beats - 1.0:
                    n[0] += beats
    return piece


def silence_gate(q, tr, bars_off):
    """Mute a track over [(from_bar, to_bar), ...] with a fast volume line (the silence is composed)."""
    pts = [(0, 0.0)]
    for a, b in sorted(bars_off):
        pts += [(a - 0.03, 0.0), (a, -60.0), (b - 0.03, -60.0), (b, 0.0)]
    pts.append((q.p.bars, 0.0))
    q.swell(tr, sorted(set(pts)))
