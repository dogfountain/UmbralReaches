"""Round 9 (Luke, 25 Nov): the organ as a real instrument, in about 30% of the whole score and nowhere else.

An organ part is written onto a finished Piece from a plan of SECTIONS: (stem, from_bar, to_bar, kind, registration).  Every section follows the piece's own
harmony (the root of each bar is read from what the other tracks play low down, so the organ never contradicts the key or the Aurel / Peal / Ending's own
chords) and is written as music, not as a held chord:

  pedal    a pedal line: the root, its fifth, a step towards the next root; rhythm changes with the meter; a long pedal point on the section's first and last bars
  chorale  the pedal plus three manual voices that move by the smallest steps from chord to chord; chords are lifted a beat before each phrase end (the breath)
  tune     a melody on the manual: a four-bar arch of chord tones and steps over the pedal and a thin held fifth
  swell    a chord that opens out of nothing over the section and is cut at its end (the box swell), the pedal under it
  drive    short manual chords on an off-beat pattern and the pedal pulsing on the beat: the organ played hard under a fight

Registration is a choice of tracks: "soft" is the quiet organ (flutes) with the 16' pedal, "mid" the loud organ on the manual with 16' pedal, "full" adds the
organ an octave up (the mixture) and the 32' pedal, "tutti" adds the 4' pedal octave and a second manual. A change of registration is a change of tracks, and the
phrase hairpins (every four bars) are a volume line on each track, so the organ breathes in and out of its phrases."""
import random

from compose.dsl import MODES, TONIC

UNPITCHED = {"taiko", "war_drum", "tom_lo", "tom_hi", "gong_deep", "anvil", "brake_drum", "rumble", "cymbal_swell", "cymbal_hit", "gong_scrape", "snare", "march_snare",
             "field_drum", "bass_drum", "tamtam", "clock_tick", "timpani", "air", "cymbal_bow", "bell_tree"}

CELLS = {
    3: [[2, 1], [1, 1, 1], [1.5, 0.5, 1], [1, 2]],
    4: [[2, 1, 1], [1.5, 0.5, 1, 1], [1, 1, 2], [3, 1], [1, 1, 1, 1], [2, 2]],
    5: [[3, 2], [2, 1, 2], [2, 1, 1, 1], [3, 1, 1]],
    6: [[3, 3], [2, 1, 3], [1.5, 1.5, 3], [3, 1.5, 1.5]],
    7: [[4, 3], [2, 2, 3], [3, 2, 2], [2, 1, 2, 2]],
}
DRIVE = {4: [(0, 1.0), (1.5, 0.6), (2, 0.9), (3.5, 0.6)], 3: [(0, 1.0), (1.5, 0.6), (2, 0.8)], 5: [(0, 1.0), (1.5, 0.6), (3, 0.9), (4, 0.6)],
         6: [(0, 1.0), (1.5, 0.6), (3, 0.9), (4.5, 0.6)], 7: [(0, 1.0), (1.5, 0.6), (3, 0.9), (4, 0.6), (5.5, 0.6)]}


def roots_by_bar(p):
    """The root pitch class of every bar: the pitch class that sounds longest and loudest below E3 (midi 52) across the pitched tracks."""
    bpb = p.beats_per_bar
    sc = (TONIC[p.key])
    out = []
    for bar in range(p.bars):
        a, b = bar * bpb, (bar + 1) * bpb
        acc = {}
        for t in p.tracks:
            if t.instrument in UNPITCHED or t.instrument.startswith(("organ", "choir_chant")):
                continue
            for n in t.notes:
                if n[2] <= 52 and n[3] >= 28 and n[0] < b and n[0] + n[1] > a:
                    d = min(n[0] + n[1], b) - max(n[0], a)
                    acc[n[2] % 12] = acc.get(n[2] % 12, 0.0) + d * n[3]
        out.append(max(acc, key=acc.get) if acc else None)
    last = sc % 12
    for i, r in enumerate(out):
        if r is None:
            out[i] = last
        else:
            last = r
    return out


class Harmony:
    def __init__(self, p):
        self.p = p
        self.bpb = p.beats_per_bar
        self.scale = sorted({(TONIC[p.key] + i) % 12 for i in MODES[p.mode]})
        self.third_iv = MODES[p.mode][2]
        self.roots = roots_by_bar(p)

    def pcs(self, root):
        sc = set(self.scale)
        third = None
        for iv in ((3, 4) if self.third_iv == 3 else (4, 3)):
            if (root + iv) % 12 in sc:
                third = (root + iv) % 12
                break
        fifth = (root + 7) % 12 if (root + 7) % 12 in sc else ((root + 6) % 12 if (root + 6) % 12 in sc else (root + 7) % 12)
        return root % 12, third, fifth

    def root_at(self, bar):
        return self.roots[max(0, min(bar, len(self.roots) - 1))]

    def step(self, midi, k):
        """`midi` moved k steps along the scale."""
        m = midi
        d = 1 if k > 0 else -1
        for _ in range(abs(k)):
            m += d
            while m % 12 not in self.scale:
                m += d
        return m


def _near(pc, target, lo, hi):
    best = None
    for m in range(lo, hi + 1):
        if m % 12 == pc and (best is None or abs(m - target) < abs(best - target)):
            best = m
    return best if best is not None else target


class Organ:
    """Writes the sections of a plan onto piece p (tracks are created on demand per stem, role and registration)."""

    def __init__(self, p):
        self.p = p
        self.h = Harmony(p)
        self.bpb = p.beats_per_bar
        self.rng = random.Random(sum(map(ord, p.id)) * 7 + 1)
        self.tracks = {}
        self.auto = {}

    # --- tracks ----------------------------------------------------------------------------------------------------------------
    def tr(self, stem, role, inst, gain, **kw):
        k = (stem, role)
        if k not in self.tracks:
            sends = {"hall": 0.8}
            if "chapel" in self.p.spaces:
                sends["chapel"] = 0.3
            t = self.p.__dict__.setdefault("_o_new", [])
            from score import Track
            tr = Track(name="organ_%s_%s" % (role, stem), instrument=inst, stem=stem, gain_db=gain, sends=sends, legato=kw.get("legato", False),
                       humanize={"ms": 18.0, "vel": 3}, attack=kw.get("attack", 0.03), release=kw.get("release", 0.45), art="sus")
            self.p.tracks.append(tr)
            self.tracks[k] = tr
            self.auto[k] = []
        return self.tracks[k]

    def add(self, stem, role, inst, gain, beat, dur, midi, vel, **kw):
        tr = self.tr(stem, role, inst, gain, **kw)
        lim = self.p.beats - 0.01
        if beat < lim:
            tr.add(beat, dur, int(midi), int(max(1, min(127, vel))), "sus")

    def hairpins(self, stem, roles, b0, b1, arc):
        """The volume line of every track used in the section: arc 'phrase' = a swell and a decay every four bars, 'build' = rising over the section, 'fade' = falling,
        'flat' = a gentle breath."""
        for (s, role), tr in self.tracks.items():
            if s != stem or role not in roles:
                continue
            pts = self.auto[(s, role)]
            n = b1 - b0
            if arc == "build":
                pts += [(b0, -14.0), (b0 + 0.6 * n, -4.0), (b1 - 0.2, 0.0), (b1, -2.0)]
            elif arc == "fade":
                pts += [(b0, 0.0), (b0 + 0.5 * n, -4.0), (b1, -16.0)]
            elif arc == "flat":
                pts += [(b0, -4.0), (b0 + 0.5 * n, 0.0), (b1, -4.0)]
            else:
                b = b0
                while b < b1:
                    e = min(b + 4, b1)
                    pts += [(b, -7.0), (b + 0.45 * (e - b), 0.0), (b + 0.8 * (e - b), -2.0), (e, -7.0)]
                    b = e

    # --- the parts -------------------------------------------------------------------------------------------------------------
    def pedal_midi(self, pc):
        return _near(pc, 40, 33, 47)

    def pedal(self, stem, b0, b1, reg, vel, gain, walk=True):
        bpb = self.bpb
        h = self.h
        for bar in range(b0, b1):
            r = h.root_at(bar)
            nxt = h.root_at(bar + 1)
            rm = self.pedal_midi(r)
            first, last = bar == b0, bar == b1 - 1
            beat0 = bar * bpb
            v = vel + (6 if first else 0)
            nxt_m = self.pedal_midi(nxt)
            appr = h.step(nxt_m, 1 if rm < nxt_m else -1) if nxt != r else h.step(rm, -1)
            if appr > 52 or appr < 31:
                appr = rm
            if first or last or not walk or bpb < 3:
                dur = bpb + (0.5 if last else 0.0) if (first or last or not walk) else bpb
                self.add(stem, "ped16", "organ_pedal", gain, beat0, dur - (0.4 if last else 0.0), rm, v)
                if reg in ("full", "tutti"):
                    self.add(stem, "ped32", "organ32", gain - 1.0, beat0, dur - (0.4 if last else 0.0), rm, v + 2)
                continue
            fifth = _near(h.pcs(r)[2], rm + 7, 33, 52)
            plan = {3: [(0, 2.0, rm, 0), (2, 1.0, appr, -6)],
                    4: [(0, 2.0, rm, 0), (2, 1.0, fifth, -8), (3, 1.0, appr, -4)],
                    5: [(0, 3.0, rm, 0), (3, 1.0, fifth, -8), (4, 1.0, appr, -4)],
                    6: [(0, 3.0, rm, 0), (3, 1.5, fifth, -8), (4.5, 1.5, appr, -4)],
                    7: [(0, 3.0, rm, 0), (3, 2.0, fifth, -8), (5, 2.0, appr, -4)]}[bpb]
            if nxt == r:                                 # the root goes on: a plain pedal with one lift
                plan = [(0, bpb - 1.0, rm, 0), (bpb - 1.0, 1.0, appr, -6)]
            for off, d, m, dv in plan:
                self.add(stem, "ped16", "organ_pedal", gain, beat0 + off, d * 0.96, m, v + dv)
            if reg in ("full", "tutti"):
                self.add(stem, "ped32", "organ32", gain - 1.0, beat0, bpb - 0.3, rm, v + 2)
            if reg == "tutti":
                self.add(stem, "ped8", "organ_pedal", gain - 5.0, beat0, bpb - 0.3, rm + 12, v - 8)

    def manual_inst(self, reg):
        return ("organ", -3.0) if reg == "soft" else ("organ_loud", -6.0)

    def chorale(self, stem, b0, b1, reg, vel, gain, thin=False):
        """Three manual voices that move by the smallest steps; a chord changes with the root (and at least every two bars) and is lifted before the phrase end."""
        bpb, h = self.bpb, self.h
        inst, off = self.manual_inst(reg)
        segs, bar = [], b0
        while bar < b1:
            r = h.root_at(bar)
            e = bar + 1
            while e < b1 and h.root_at(e) == r and e - bar < (1 if self.p.bar_sec > 3.5 else 2):          # a slow bar is a long chord: it is re-struck every bar
                e += 1
            segs.append((bar, e, r))
            bar = e
        prev = None
        ranges = [(52, 64), (58, 70), (64, 79)]
        for i, (a, e, r) in enumerate(segs):
            pcs = [x for x in h.pcs(r) if x is not None]
            if thin or len(pcs) < 3:
                pcs = [pcs[0], pcs[-1], pcs[0]]
            best, bc = None, 1e9
            import itertools
            for perm in itertools.permutations(pcs):
                v = [_near(pc, (prev[j] if prev else sum(ranges[j]) / 2), ranges[j][0], ranges[j][1]) for j, pc in enumerate(perm)]
                if len(set(v)) < 3 and not thin:
                    continue
                cost = sum(abs(v[j] - prev[j]) for j in range(3)) if prev else 0
                cost += 0 if v == sorted(v) else 8
                if cost < bc:
                    best, bc = v, cost
            v = best or [_near(pc, sum(ranges[j]) / 2, ranges[j][0], ranges[j][1]) for j, pc in enumerate(pcs[:3])]
            prev = v
            start, end = a * bpb, e * bpb
            phrase_end = (e - b0) % 4 == 0 or e == b1
            gap = 0.5 if phrase_end else 0.0
            arc = 0.86 + 0.18 * ((i % 4) / 3.0) if not phrase_end else 0.84
            for j, m in enumerate(v):
                self.add(stem, "man_" + reg, inst, gain + off, start, (end - start) - gap, m, vel * arc - 6 + (3 if j == 2 else 0), legato=True)
            if (e - a) >= 2 and not thin:                # a two-bar chord is re-voiced half-way: the inner voice steps and the top voice re-lifts
                mid = (a + 1) * bpb
                pass_m = h.step(v[1], 1)
                self.add(stem, "man_" + reg, inst, gain + off, mid, end - mid - gap, pass_m, vel * 0.8)
            if reg in ("full", "tutti"):
                self.add(stem, "mix_" + reg, "organ", gain - 2.0 + off, start, (end - start) - gap, v[2] + 12, vel * 0.8 - 6, legato=True)
            if reg == "tutti":
                for j, m in enumerate(v):
                    self.add(stem, "man2_" + reg, "organ_loud", gain - 3.0 + off, start, (end - start) - gap, m - 12 if j == 0 else m, vel * arc - 14, legato=True)

    def tune(self, stem, b0, b1, reg, vel, gain):
        """A melody on the manual: each four-bar phrase is an arch (up to about the middle, down to a chord tone at the end), a held fifth under it."""
        bpb, h, rng = self.bpb, self.h, self.rng
        inst, off = self.manual_inst(reg)
        cells = CELLS[bpb]
        cur = None
        bar = b0
        while bar < b1:
            e = min(bar + 4, b1)
            n_b = e - bar
            for k in range(n_b):
                b = bar + k
                r = h.root_at(b)
                ct = [x for x in h.pcs(r) if x is not None]
                height = 1.0 - abs((k + 0.5) / n_b * 2 - 1.0)          # 0 at the edges, 1 in the middle
                tgt = 66 + int(8 * height)
                last_bar = k == n_b - 1
                cell = [bpb - 1.0, 1.0] if last_bar else rng.choice(cells)
                t = b * bpb
                for ci, d in enumerate(cell):
                    if last_bar and ci == 1:
                        break
                    if cur is None or ci == 0:
                        pc = ct[rng.choice((0, 1, 2)) if not last_bar else 0]
                        cur = _near(pc, tgt if cur is None else (cur + tgt) / 2, 60, 82)
                    else:
                        direction = 1 if cur < tgt else -1
                        if rng.random() < 0.3:
                            direction = -direction
                        cur = h.step(cur, direction * rng.choice((1, 1, 2)))
                        cur = max(60, min(82, cur))
                    vv = vel * (0.84 + 0.18 * height) - 4 + (4 if ci == 0 else 0)
                    self.add(stem, "tune_" + reg, inst, gain + off + 2.0, t, d * 0.97, cur, vv, legato=True)
                    t += d
            # the held fifth under the tune
            for k in range(0, n_b, 2):
                r = h.root_at(bar + k)
                fifth = _near(h.pcs(r)[2], 55, 48, 62)
                self.add(stem, "man_" + reg, inst, gain + off - 5.0, (bar + k) * bpb, min(2, n_b - k) * bpb - 0.3, fifth, vel * 0.55, legato=True)
            bar = e

    def swell(self, stem, b0, b1, reg, vel, gain):
        """A chord that opens out of nothing over the section and is cut at the end; the pedal sustains the root."""
        bpb, h = self.bpb, self.h
        inst, off = self.manual_inst(reg)
        n = b1 - b0
        half = max(1, n // 2)
        for a, e in ((b0, b0 + half), (b0 + half, b1)):
            if e <= a:
                continue
            r = h.root_at(a)
            pcs = [x for x in h.pcs(r) if x is not None]
            vs = [_near(pcs[0], 57, 52, 64), _near(pcs[-1], 64, 58, 70), _near(pcs[min(1, len(pcs) - 1)], 70, 64, 79)]
            for m in vs:
                self.add(stem, "swl_" + reg, inst, gain + off, a * bpb, (e - a) * bpb - 0.4, m, vel * (0.7 if a == b0 else 0.95), legato=True)
            self.add(stem, "ped16", "organ_pedal", gain, a * bpb, (e - a) * bpb - 0.4, self.pedal_midi(r), vel)
            if reg in ("full", "tutti"):
                self.add(stem, "ped32", "organ32", gain - 1.0, a * bpb, (e - a) * bpb - 0.4, self.pedal_midi(r), vel + 2)

    def drive(self, stem, b0, b1, reg, vel, gain):
        """The organ played hard under a fight: manual chords short on the off-beats, the pedal pulsing on the beat."""
        bpb, h = self.bpb, self.h
        inst, off = self.manual_inst(reg)
        pat = DRIVE[bpb]
        for bar in range(b0, b1):
            r = h.root_at(bar)
            pcs = [x for x in h.pcs(r) if x is not None]
            rm = self.pedal_midi(r)
            for beat, k in pat:
                t = bar * bpb + beat
                if beat == 0 or beat == int(beat) and beat >= 2:
                    self.add(stem, "ped16", "organ_pedal", gain, t, 0.8, rm, vel * k * 0.9)
                    if reg in ("full", "tutti"):
                        self.add(stem, "ped32", "organ32", gain - 1.0, t, 0.8, rm, vel * k * 0.9)
                if beat != 0:
                    for j, pc in enumerate((pcs[0], pcs[-1], pcs[1] if len(pcs) > 1 else pcs[0])):
                        self.add(stem, "drv_" + reg, inst, gain + off, t, 0.45, _near(pc, (57, 64, 70)[j], 52, 79), vel * k * 0.8)
            if (bar - b0) % 4 == 3:                       # the run up to the next phrase: a scale in the pedal
                for j in range(2):
                    self.add(stem, "ped16", "organ_pedal", gain, bar * bpb + bpb - 1.0 + 0.5 * j, 0.5, h.step(rm, 2 + j), vel * 0.8)

    # --- the plan --------------------------------------------------------------------------------------------------------------
    def write(self, plan):
        for stem, b0, b1, kind, reg, vel, gain, arc in plan:
            b1 = min(b1, self.p.bars)
            if b1 <= b0:
                continue
            roles_before = set(self.tracks)
            if kind == "pedal":
                self.pedal(stem, b0, b1, reg, vel, gain)
            elif kind == "chorale":
                self.pedal(stem, b0, b1, reg, vel, gain)
                self.chorale(stem, b0, b1, reg, vel, gain)
            elif kind == "tune":
                self.pedal(stem, b0, b1, "soft" if reg == "soft" else "mid", vel - 8, gain - 2.0, walk=False)
                self.tune(stem, b0, b1, reg, vel, gain)
            elif kind == "swell":
                self.swell(stem, b0, b1, reg, vel, gain)
            elif kind == "drive":
                self.drive(stem, b0, b1, reg, vel, gain)
            self.hairpins(stem, {r for (s, r) in self.tracks if s == stem}, b0, b1, arc)
        for k, tr in self.tracks.items():
            pts = sorted({(round(b, 3), db) for b, db in self.auto[k]})
            dedup, seen = [], set()
            for b, db in pts:
                if b not in seen:
                    seen.add(b)
                    dedup.append((b * self.bpb, db))
            tr.automation = dedup
        self.p.tracks = [t for t in self.p.tracks if t.notes]
        return deconflict_organ(self.p)


def deconflict_organ(piece):
    """The organ must not grind on the other stems (analyze.py --clash): every organ note of a beat or longer that sits a semitone or a minor ninth from a note
    sounding with it in the same group (the calm beds together, the combat stems, a boss's two stems) is moved to the nearest scale tone that does not (a step, a
    third, a fifth, an octave), or dropped when none does. Same rule as motion.deconflict, which is not run on the organ (it would turn it back into basses)."""
    from compose.motion import _group
    scale = {(TONIC[piece.key] + i) % 12 for i in MODES[piece.mode]}
    by = {}

    def put(g, tn, n0, n1, m):
        b = int(n0) if n0 == int(n0) else int(n0) + 1
        while b + 0.5 < n1 - 0.4:
            by.setdefault((g, b), []).append((tn, m))
            b += 1
    org = []
    for t in piece.tracks:
        if t.instrument in UNPITCHED:
            continue
        g = _group(t.stem)
        is_o = t.name.startswith("organ_")
        for n in t.notes:
            if n[3] < 30:
                continue
            m = n[2] + (12 if (n[4] or t.art).partition("+")[0] == "harm" else 0)
            if is_o:
                org.append((n[0], t, n))
            else:
                put(g, t.name, n[0], n[0] + n[1], m)
    org.sort(key=lambda x: x[0])
    lows = {"organ_pedal": (30, 60), "organ32": (30, 60), "organ": (24, 96), "organ_loud": (36, 96)}
    drop = []
    for n0, t, n in org:
        g = _group(t.stem)
        if n[1] < 0.9:
            continue
        lo, hi = lows.get(t.instrument, (0, 127))

        def ok(m):
            b = int(n0) if n0 == int(n0) else int(n0) + 1
            while b + 0.5 < n0 + n[1] - 0.4:
                for tn, q in by.get((g, b), []):
                    if tn != t.name and abs(m - q) in (1, 13):
                        return False
                b += 1
            return True
        m0 = n[2]
        if not ok(m0):
            for d in (2, -2, 3, -3, 4, -4, 5, -5, 7, -7, 12, -12):
                c = m0 + d
                if c % 12 in scale and lo <= c <= hi and ok(c):
                    n[2] = c
                    break
            else:
                drop.append((t, n))
                continue
        put(g, t.name, n0, n0 + n[1], n[2])
    for t, n in drop:
        t.notes.remove(n)
    return piece
