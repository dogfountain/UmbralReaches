"""The composing vocabulary: scales in the game's modes, chords by scale degree, and phrase helpers that write note data onto tracks.
Nothing here makes sound; it only fills score.Track.notes (the notes are then plain data in the Piece).

Degrees count from 1 = the tonic of the piece's scale; 8 is the octave, 0 and -1 are the notes below. A melody is a list of
tokens: (deg, beats) / (deg, beats, vel) / (deg, beats, vel, alt) where alt = +1/-1 semitone, and (None, beats) is a rest.
Dynamics: pp 34, p 48, mp 62, mf 78, f 94, ff 110."""
import random

from score import Piece, Track

TONIC = {"C": 0, "C#": 1, "Db": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "Bb": 10, "B": 11}
MODES = {
    "ionian": [0, 2, 4, 5, 7, 9, 11], "dorian": [0, 2, 3, 5, 7, 9, 10], "phrygian": [0, 1, 3, 5, 7, 8, 10],
    "lydian": [0, 2, 4, 6, 7, 9, 11], "mixolydian": [0, 2, 4, 5, 7, 9, 10], "aeolian": [0, 2, 3, 5, 7, 8, 10],
    "locrian": [0, 1, 3, 5, 6, 8, 10], "phrygian_dom": [0, 1, 4, 5, 7, 8, 10],
    "wrong": [0, 2, 3, 6, 7, 8, 10],        # Aurel's mode: a minor scale with its fourth gone sharp, the tritone in the home chord's reach
    "octatonic": [0, 2, 3, 5, 6, 8, 9, 11],
}
SHAPES = {"triad": [1, 3, 5], "sus2": [1, 2, 5], "sus4": [1, 4, 5], "open": [1, 5, 8], "power": [1, 5], "seventh": [1, 3, 5, 7],
          "add9": [1, 3, 5, 9], "quartal": [1, 4, 7], "cluster": [1, 2, 3], "tenth": [1, 5, 10]}
PP, P, MP, MF, F, FF = 34, 48, 62, 78, 94, 110


class Scale:
    def __init__(self, key, mode, octave=4):
        self.key, self.mode = key, mode
        self.root = 12 * (octave + 1) + TONIC[key]
        self.iv = MODES[mode]

    def midi(self, deg, alt=0):
        o, i = divmod(deg - 1, len(self.iv))
        return self.root + 12 * o + self.iv[i] + alt

    def chord(self, root, kind="triad", octave=0):
        return [self.midi(root + d - 1) + 12 * octave for d in SHAPES[kind]]

    def fifth(self, octave=0):
        return [self.midi(1) + 12 * octave, self.midi(5) + 12 * octave]


class P:
    """A piece under construction: .p (the Piece), .sc (the scale), and helpers that append to named tracks."""

    def __init__(self, pid, title, key, mode, bpm, bars, bpb=4, loop=True, role="suite", tail=6.0, spaces=None, octave=4, seed=1):
        self.p = Piece(id=pid, title=title, bpm=bpm, bars=bars, key=key, mode=mode, beats_per_bar=bpb, loop=loop, role=role, tail_sec=tail)
        if spaces:
            self.p.spaces = spaces
        self.sc = Scale(key, mode, octave)
        self.bpb = bpb
        self.rng = random.Random(seed)
        self._tr = {}

    def stem(self, name, role="bed", gain_db=0.0, ref=False, air_db=0.0, **fx):
        self.p.stems[name] = {"role": role, "gain_db": gain_db, "ref": ref, "air_db": air_db, **fx}

    def track(self, name, instrument, stem, **kw):
        t = Track(name=name, instrument=instrument, stem=stem, **kw)
        self.p.tracks.append(t)
        self._tr[name] = t
        return t

    def beat(self, bar, beat=0.0):
        return bar * self.bpb + beat

    # --- phrases -------------------------------------------------------------------------------------------------
    def hold(self, tr, bar, beats, midis, vel=MP, art=""):
        for m in midis:
            tr.add(self.beat(bar), beats, m, vel, art)

    def line(self, tr, bar, tokens, beat=0.0, vel=MF, art="", shift=0, oct_=0):
        """Write a melody from `bar` (+ beat); returns the beat after its last note. shift moves it by scale degrees."""
        t = self.beat(bar, beat)
        for tok in tokens:
            deg, dur = tok[0], tok[1]
            v = tok[2] if len(tok) > 2 and tok[2] else vel
            alt = tok[3] if len(tok) > 3 else 0
            if deg is not None:
                tr.add(t, dur * 0.98, self.sc.midi(deg + shift, alt) + 12 * oct_, v, art)
            t += dur
        return t

    def pulse(self, tr, bar0, bars, pattern, midi, vel=MF, art="", accent=1.0):
        """pattern: [(beat, vel_scale), ...] inside each bar, repeated over `bars` bars."""
        for b in range(bar0, bar0 + bars):
            for beat, k in pattern:
                tr.add(self.beat(b, beat), 0.25, midi, int(min(127, max(1, vel * k * accent))), art)

    def swell(self, tr, points):
        """points: [(bar, db), ...] a volume line for the track."""
        tr.automation = [(self.beat(b), db) for b, db in points]

    def arp(self, tr, bar, bars, midis, step=0.5, vel=P, pattern="up", art="", vary=6):
        """An arpeggio of `midis` in steps of `step` beats over `bars` bars; pattern up / down / updown / rand (seeded)."""
        order = list(midis)
        if pattern == "down":
            order = order[::-1]
        elif pattern == "updown":
            order = order + order[-2:0:-1]
        t = self.beat(bar)
        end = self.beat(bar + bars)
        i = 0
        while t < end - 1e-6:
            m = self.rng.choice(order) if pattern == "rand" else order[i % len(order)]
            tr.add(t, step * 1.6, m, max(1, vel + self.rng.randint(-vary, vary)), art)
            t += step
            i += 1


def invert(tokens, axis=1):
    """The motif mirrored around degree `axis` (the way Aurel's act turns the hearth's tune upside down)."""
    return [(None if t[0] is None else 2 * axis - t[0],) + tuple(t[1:]) for t in tokens]


def stretch(tokens, k):
    return [(t[0], t[1] * k) + tuple(t[2:]) for t in tokens]


def lift(tokens, degs):
    return [(None if t[0] is None else t[0] + degs,) + tuple(t[1:]) for t in tokens]


def beats_of(tokens):
    return sum(t[1] for t in tokens)
