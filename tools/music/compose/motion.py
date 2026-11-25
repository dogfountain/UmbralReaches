"""Motion (Luke, round 6: "the score has too long periods where it's a single note; it should be variable"). The drones and pedals stay underneath; this
module puts something that MOVES above them, in every kind of piece:

  chunks     every segment cut into two-bar chunks whose chords MOVE: a segment's first chunk sits on its chord, the next goes to the fifth, the next seg's chord
             (an anticipation), the flat seventh or the fourth, by the segment's variant (A, A-answered, A-prime, C: the ABAC of a song). Open fifths only, so
             the new harmony fits any mode and any pad that is already sounding.
  bass_walk  a contrabass line that changes note every bar (root, fifth, a scale step, an approach note), different in each variant.
  counter    a counter-line a few scale steps wide, a note every beat or two, in an instrument that changes with the variant (viola, solo cello, horn, solo
             violin): contours that rise, fall, answer each other.
  figure     a quiet figure of bells, celesta, glass or glockenspiel on the chord's own scale steps (up, down, a skip, a rolled chord), a different one per variant.
  riffs      combat and boss ostinatos that DEVELOP: the figure of bars 1-2 (A), the answering figure of bars 3 (A-prime), a fill that runs up the scale into the
             next section; bass and cello on the chunk's own root, a stab rhythm that changes, an arpeggio whose direction changes.

Everything is written as data on tracks like any other layer, and stays inside the piece's own mode through the scale (`step`)."""
from compose.cine import N, low, subnote, grid, repeat_grid, QUAL

VARIANTS = 4          # ABAC


def step(q, semi_root, steps, octv):
    """The pitch `steps` scale steps above (or below) the scale tone at/under `semi_root` semitones above the tonic, in octave `octv` of that tone."""
    iv = q.sc.iv
    base, s = divmod(int(semi_root), 12)
    i0 = max(i for i, x in enumerate(iv) if x <= s)
    o, k = divmod(i0 + steps, len(iv))
    return N(q, iv[k] + 12 * (base + o), octv)


def chunks(q, segs, size=2):
    """segs [(bar, bars, root, qual)] -> [{b, n, root, qual, v, i, c, last}] two-bar chunks: the chord moves every chunk."""
    out = []
    for i, (b, n, root, qual) in enumerate(segs):
        v = i % VARIANTS
        nxt = segs[(i + 1) % len(segs)]
        k = max(1, n // size)
        for c in range(k):
            if c == 0:
                r, ql = root, qual
            elif c == k - 1 and v == 1:
                r, ql = nxt[2], nxt[3]                       # anticipate the next chord
            else:
                r, ql = root + (7, 10, 5, 7)[(v + c) % 4], "5"
            out.append({"b": b + c * size, "n": (n - c * size) if c == k - 1 else size, "root": r, "qual": ql, "v": v, "i": i, "c": c, "last": c == k - 1})
    return out


def _tr(q, name, inst, stem, **kw):
    kw.setdefault("sends", {"hall": 0.6})
    return q.track(name, inst, stem, **kw)


# ---------------------------------------------------------------------------------------------------------------------------------------- bass
def bass_walk(q, stem, hs, octv=2, vel=46, gain=-3.0, inst="bass_ens", name="bass_walk", art="sus"):
    tr = _tr(q, name + "_" + stem, inst, stem, legato=(art == "sus"), gain_db=gain, sends={"hall": 0.4}, art=art)
    for h in hs:
        r, v = h["root"], h["v"]
        seq = ((0, 7), (0, 5), (7, 12), (0, 7))[v] if h["c"] % 2 == 0 else ((7, 0), (5, 0), (0, 7), (7, 12))[v]            # fifths, fourths and octaves: the line walks without grinding on a pad
        for k in range(h["n"]):
            semi = r + seq[k % 2]
            m = N(q, semi, octv)
            tr.add(q.beat(h["b"] + k), q.bpb + 0.5, m, vel + (4 if k == 0 else 0), art)
            if q.p.bar_sec > 3.8:                              # a slow bar (a 6/8 or a 5/4 at a walking tempo) gets a second note at its middle: the line never waits a whole bar
                tr.add(q.beat(h["b"] + k, q.bpb / 2.0), q.bpb / 2.0 + 0.3, N(q, semi + (7 if k % 2 == 0 else 12), octv), vel - 6, art)
    return tr


# ---------------------------------------------------------------------------------------------------------------------------------------- counter-line
CONTOURS = ((0, 1, 2, 1, 0, -1, 0, 1), (2, 1, 0, -1, 0, 1, 2, 3), (0, 2, 1, 3, 2, 1, 0, 1), (1, 0, -1, 0, 2, 1, 0, 0))


def counter(q, stem, hs, insts, octv=3, vel=40, gain=-4.0, per_bar=2, name="counter", sends=None, octs=None):
    """A moving line: `per_bar` notes a bar through the contour of the segment's variant; the instrument rotates with the variant (insts: one per variant)."""
    trs = {}
    for h in hs:
        v = h["v"]
        inst = insts[v % len(insts)]
        if inst not in trs:
            trs[inst] = _tr(q, "%s_%s_%s" % (name, stem, inst), inst, stem, legato=True, gain_db=gain, sends=sends or {"hall": 0.75})
        cont = CONTOURS[v][(h["c"] % 2) * 4:(h["c"] % 2) * 4 + 4]
        nn = per_bar * h["n"]
        beat_each = q.bpb / per_bar
        for k in range(nn):
            st = cont[k % 4] + 2
            m = step(q, h["root"], st, (octs or {}).get(inst, octv))
            trs[inst].add(q.beat(h["b"]) + k * beat_each, beat_each * 1.05, m, vel + (3 if k % per_bar == 0 else -2), "sus")
    return trs


# ---------------------------------------------------------------------------------------------------------------------------------------- figure
def figure(q, stem, hs, insts, octv=5, vel=32, gain=-8.0, name="figure", every=1):
    """Quiet bell figures on the chord's scale steps: variant 0 climbs (1 3 5 8), 1 falls, 2 skips (1 5 3 8), 3 rolls the chord and rests."""
    pats = ((0, 2, 4, 7), (7, 4, 2, 0), (0, 4, 2, 7), (0, 2, 4, 2))
    trs = {}
    for j, h in enumerate(hs):
        if j % every:
            continue
        v = h["v"]
        inst = insts[v % len(insts)]
        if inst not in trs:
            trs[inst] = _tr(q, "%s_%s_%s" % (name, stem, inst), inst, stem, art="hit" if inst not in ("wine_glass",) else "sus", gain_db=gain, sends={"hall": 0.9},
                            humanize={"ms": 25.0, "vel": 5})
        for k, st in enumerate(pats[v]):
            if v == 3 and k == 3:
                continue
            beat = k * q.bpb * 0.5 / 2 + (0.0 if h["c"] % 2 == 0 else 1.0)
            trs[inst].add(q.beat(h["b"], beat), 4.0, step(q, h["root"], st, octv), vel - k * 2, "hit" if inst != "wine_glass" else "sus")
    return trs


# ---------------------------------------------------------------------------------------------------------------------------------------- answers
def answers(q, stem, entries, motifs, insts, vel=40, octs=None):
    """Each melody entry (bar, motif key) is answered four bars later by another instrument with the other motif (or its opening turned upside down)."""
    from compose.dsl import invert
    from compose.cine import line
    for j, (bar, key, inst) in enumerate(entries):
        ab = bar + 4
        if ab + 3 >= q.p.bars - 1:
            continue
        ai = insts[j % len(insts)]
        if ai == inst:
            ai = insts[(j + 1) % len(insts)]
        toks = motifs.get("b" if key == "a" else "a") or invert(motifs[key], 3)
        tr = _tr(q, "answer_%s_%d" % (ai, ab), ai, stem, legato=True, sends={"hall": 0.75}, gain_db=-1.0)
        line(q, tr, ab, toks[: max(4, len(toks) - 2)], vel=vel, art="sus", oct_=(octs or {}).get(ai, -1 if ai in ("cello_solo", "horn_ens") else 0))


# ---------------------------------------------------------------------------------------------------------------------------------------- riffs
G_A = ("xoxoXoxoxoxoXoxo", "XoxxXoxxXoxxXoxx", "XoxoxoxoXoxoxoxX", "xoXoxoXoxoXoxoXx")
G_B = ("XoxoXoxoXoxoXoxo", "xoxXxoxXxoxXxoxX", "XoxoXoxXXoxoXoxX", "XxoxXxoxXxoxXxox")
G_FILL = "xoxoxoxoxxxxXxXX"
BASS_G = ("X.o.X.o.X.o.X.o.", "X..oX..oX..oX.o.", "X.o.X..oX.o.Xo.o", "X...X.o.X...XxoX")
STAB_G = ("X.......x.......", "X...x...X...x...", "X.x.....X..x....", "X.......X.x.x...")


def riffs(q, stem_c, stem_b, hs, vel_c=88, vel_b=90, art="stac", ost_inst="cello_ens", arp_stem=None, arp_insts=("violin_ens", "viola_ens"), name=""):
    """Develop the ostinato: for each chunk the figure of the chunk's variant, its answer in the next bar, and a FILL that runs up the scale in the last bar of
    the segment into the next section. Pitches follow the chunk's own root (the harmony moves every two bars)."""
    co = _tr(q, name + "cello_ostinato", ost_inst, stem_c, art=art, gain_db=-1.0, sends={"hall": 0.2}, humanize={"ms": 3.0, "vel": 5})
    bo = _tr(q, name + "bass_ostinato", "bass_ens", stem_b or stem_c, art=art, gain_db=5.0, sends={"hall": 0.2}, humanize={"ms": 3.0, "vel": 5})
    ar = None
    if arp_stem:
        ar = [_tr(q, name + "arp_" + i, i, arp_stem, art="stac", gain_db=-1.0 if k == 0 else -3.0, sends={"hall": 0.25}, humanize={"ms": 3.0, "vel": 5})
              for k, i in enumerate(arp_insts)]
    for h in hs:
        v, r = h["v"], h["root"]
        lo = subnote(q, r)
        lo = lo if lo >= 33 else lo + 12
        cyc = [N(q, r, 2), N(q, r, 2), step(q, r, 0, 2) + 1 if v in (0, 2) else step(q, r, 1, 2), N(q, r, 2), N(q, r, 2), N(q, r, 2), step(q, r, 2, 2), step(q, r, 1, 2)]
        for k in range(h["n"]):
            bar = h["b"] + k
            fill = h["last"] and k == h["n"] - 1
            pat = _p(q, G_FILL if fill else (G_A if k == 0 else G_B)[v])
            if fill:
                run = [step(q, r, s_, 2) for s_ in (0, 1, 2, 3, 4, 5, 6, 7)]
                grid(q, co, bar, pat, run, vel_c + 6, art=art)
                grid(q, bo, bar, _p(q, "X.X.X.X.X.X.XxXX"), lo, vel_b, art=art)
            else:
                grid(q, co, bar, pat, cyc, vel_c, art=art)
                grid(q, bo, bar, _p(q, BASS_G[(v + k) % 4]), lo, vel_b, art=art)
            if ar:
                tones = [step(q, r, s_, 4) for s_ in (0, 2, 4, 7)]
                order = {0: tones + tones[::-1][1:3], 1: tones[::-1] + tones[1:3], 2: [tones[0], tones[2], tones[1], tones[3]] * 2, 3: tones + [tones[3] + 0, tones[2]]}[v]
                if fill:
                    order = [step(q, r, s_, 4) for s_ in range(0, 8)]
                for j, i_ in enumerate(ar):
                    i_.notes.extend([[q.beat(bar, t_ * 0.25 * (2 if not fill else 2)), 0.45, order[(t_ + j) % len(order)] + (0 if j == 0 else -12), 62 - 6 * j, "stac"] for t_ in range(int(q.bpb * 2))])
    return co, bo


MOTION_NAMES = ("bass_walk", "counter", "figure", "answer", "after_line", "rest_line", "tension_travel", "after_chords", "cello_ostinato", "bass_ostinato", "arp_",
                "trombone_stabs", "bells_high", "strings_", "after_violas", "lament_", "theme_", "trumpet_call", "answer_strings", "stabs", "arp_")
_UNPITCHED = {"taiko", "war_drum", "tom_lo", "tom_hi", "gong_deep", "anvil", "brake_drum", "rumble", "cymbal_swell", "cymbal_hit", "gong_scrape", "snare", "march_snare",
              "field_drum", "bass_drum", "tamtam", "clock_tick", "timpani", "air", "sub", "cymbal_bow", "bell_tree"}


def _group(stem):
    if stem.startswith("bed_") or stem in ("aftermath", "rest"):
        return "calm"
    if stem.startswith("combat_"):
        return "combat"
    if stem in ("base", "high"):
        return "boss"
    return stem


CHOIR_PADS = {"choir_ah", "choir_oo", "choir_morph", "choir_men"}
GOTHIC = {"region_ossuary", "interior_hall", "interior_crypt", "boss_bone_abbot", "boss_r37_hierarch", "aurel"}     # where the chant and the men's voices still belong


def orchestrate(piece):
    """Round 8: the orchestra leads. (1) The synthesised choir is a background colour: no sustained pad bed anywhere (a pad that is the choir alone is removed,
    the rest are cut to short swelling entries of at most a bar and a half and pulled down 5 dB); chant syllables stay only in the gothic places and are pulled
    down 3 dB elsewhere. (2) The synth solo voice gives its lines to the solo cello and the horn (it was the same formant synth). (3) Any organ left outside the
    sacred places becomes basses and tuba. Runs before the consonance pass."""
    from compose.cine import conform, ORGAN_OK
    pid = piece.id
    bpb = piece.beats_per_bar
    keep = []
    for k, t in enumerate(piece.tracks):
        inst = t.instrument
        if inst in CHOIR_PADS:
            alone = t.stem in ("bed_mid", "aftermath", "rest") or pid.startswith("region_") and pid != "region_ossuary" or pid.startswith("stinger_") and False
            if alone:
                continue
            t.gain_db -= 5.0
            for n in t.notes:
                n[1] = min(n[1], 1.5 * bpb)
                n[4] = "sus+swell"
        elif inst.startswith("choir_chant"):
            if pid not in GOTHIC:
                t.gain_db -= 3.0
        elif inst == "voice_solo":
            t.instrument = "horn_ens" if (k % 2 and pid.startswith(("interior", "region_h"))) else "cello_solo"
            t.legato = True
        elif inst.startswith("organ") and pid not in ORGAN_OK and pid != "ending":
            t.instrument = "bass_ens" if inst != "organ_loud" else "horn_ens"
        keep.append(t)
    piece.tracks = keep
    for t in piece.tracks:                                           # the tune is for the brass, not for the choir
        if t.name.startswith("tune_choir"):
            t.instrument = "horn_ens"
    return conform(piece)


def deconflict(piece):
    """Round 7: the lines added by this module must not grind on what is under them. Every held note of a motion track (a note of about a beat or longer: the ones
    the ear takes as a pitch) is checked, beat by beat, against the other layers of its group that sound with it (the beds together, the combat stems together, a
    boss's base and high): if it falls a semitone or a minor ninth from any of them it is moved to the nearest tone of the piece's mode that does not (a step or a
    third, then a fifth, then an octave), or dropped. Aurel's deliberate wrong-mode colour is the chords' own and stays; only the accidents go."""
    from compose.dsl import MODES, TONIC
    from compose.cine import RANGES
    orchestrate(piece)
    scale = {(TONIC[piece.key] + i) % 12 for i in MODES[piece.mode]}
    by = {}                                           # (group, beat) -> [(track name, midi)]

    def put(g, tn, n0, n1, m):
        b = int(n0) if n0 == int(n0) else int(n0) + 1
        while b + 0.5 < n1 - 0.4:
            by.setdefault((g, b), []).append((tn, m))
            b += 1
    motion = []
    for t in piece.tracks:
        if t.instrument in _UNPITCHED:
            continue
        g = _group(t.stem)
        is_m = t.name.startswith(MOTION_NAMES)
        for n in t.notes:
            if n[3] < 30:
                continue
            m = n[2] + (12 if (n[4] or t.art).partition("+")[0] == "harm" else 0)
            if is_m:
                motion.append((n[0], t, n))
            else:
                put(g, t.name, n[0], n[0] + n[1], m)
    motion.sort(key=lambda x: x[0])
    drop = []
    for n0, t, n in motion:
        g = _group(t.stem)
        if n[1] < 0.9:
            continue
        harm = 12 if (n[4] or t.art).partition("+")[0] == "harm" else 0
        lo, hi = RANGES.get(t.instrument, (0, 127))
        lo, hi = lo + harm, hi + harm

        def ok(m):
            b = int(n0) if n0 == int(n0) else int(n0) + 1
            while b + 0.5 < n0 + n[1] - 0.4:
                for tn, q in by.get((g, b), []):
                    if tn != t.name and abs(m + harm - q) in (1, 13):
                        return False
                b += 1
            return True
        m0 = n[2]
        if not ok(m0):
            for d in (2, -2, 3, -3, 4, -4, 5, -5, 7, -7, 9, -9, 12, -12):
                c = m0 + d
                if (c + harm) % 12 in scale and lo <= c + harm <= hi and ok(c):
                    n[2] = c
                    break
            else:
                drop.append((t, n))
                continue
        put(g, t.name, n0, n0 + n[1], n[2] + harm)
    for t, n in drop:
        t.notes.remove(n)
    return piece


def _p(q, pat):
    """A 16-step grid cut to the bar (a 3/4 bar has 12 sixteenths)."""
    return pat[: int(q.bpb * 4)]


def stabs(q, tr, hs, vel=80, octv=2):
    """Brass stabs whose rhythm changes with the variant (and a held chord on the chunk's last bar)."""
    for h in hs:
        for k in range(h["n"]):
            bar = h["b"] + k
            pat = _p(q, STAB_G[(h["v"] + k) % 4])
            grid(q, tr, bar, pat, [N(q, h["root"], octv), N(q, h["root"] + 7, octv)], vel, art="")
    return tr
