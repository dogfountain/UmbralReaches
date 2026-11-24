"""The score format: a piece is note data. Pure python, JSON-serialisable (Piece.to_dict / from_dict), so a score can be read,
diffed and reviewed like code.

Piece   id, title, bpm, beats_per_bar, bars, key, mode, loop, role, spaces, stems, tracks, tail_sec, meta
          loop     True: the render's reverb tail is folded back onto the start, so the stems loop without a seam
          role     what the game uses it as ("suite", "region", "stinger", "boss"); sets the loudness target (master.TARGETS)
          spaces   {name: {rt60, predelay, damp, brightness}}  the reverbs the tracks send to
          stems    {name: {"role": "bed"|"tension"|"combat_lo"|..., "gain_db": 0}}  every stem is the same length and tempo: the
                   director can fade any set of them in or out and they stay locked (vertical layering)
Track   name, instrument (a key of instruments.json), stem, notes, art (default articulation), gain_db, pan,
        sends {space: level 0..1}, legato (overlapping notes crossfade instead of re-attacking), automation [(beat, db)] (a volume
        line: swells, fades), humanize {"ms": timing jitter, "vel": velocity jitter}, attack / release (seconds, overrides the
        sample's own), transpose (semitones)
Note    (beat, dur_beats, midi, vel 1..127, art or "")   beat counts from the start of bar 1 (0.0); art one of
        sus (sustain), stac, pizz, trem, harm, "" (the track's default)
"""
import json
from dataclasses import dataclass, field, asdict


@dataclass
class Track:
    name: str
    instrument: str
    stem: str = "bed"
    notes: list = field(default_factory=list)
    art: str = "sus"
    gain_db: float = 0.0
    pan: float = 0.0
    sends: dict = field(default_factory=dict)
    legato: bool = False
    automation: list = field(default_factory=list)
    humanize: dict = field(default_factory=lambda: {"ms": 12.0, "vel": 4})
    attack: float = -1.0
    release: float = -1.0
    transpose: int = 0

    def add(self, beat, dur, midi, vel=80, art=""):
        self.notes.append([float(beat), float(dur), int(midi), int(vel), art])
        return self


@dataclass
class Piece:
    id: str
    title: str
    bpm: float
    bars: int
    key: str = "D"
    mode: str = "dorian"
    beats_per_bar: int = 4
    loop: bool = True
    role: str = "suite"
    tail_sec: float = 6.0
    spaces: dict = field(default_factory=lambda: {"hall": {"rt60": 4.5, "predelay": 0.03, "damp": 0.5, "brightness": 0.6}})
    stems: dict = field(default_factory=dict)
    tracks: list = field(default_factory=list)
    meta: dict = field(default_factory=dict)

    @property
    def beats(self):
        return self.bars * self.beats_per_bar

    @property
    def bar_sec(self):
        return self.beats_per_bar * 60.0 / self.bpm

    @property
    def seconds(self):
        return self.bars * self.bar_sec

    def stem_names(self):
        seen = []
        for t in self.tracks:
            if t.stem not in seen:
                seen.append(t.stem)
        return seen

    def to_dict(self):
        return asdict(self)

    def to_json(self, **kw):
        return json.dumps(self.to_dict(), **kw)

    @classmethod
    def from_dict(cls, d):
        d = dict(d)
        d["tracks"] = [Track(**t) for t in d.get("tracks", [])]
        return cls(**d)

    def validate(self):
        """Raises ValueError on a score the renderer cannot honour (notes outside the piece, bad velocities, unknown stems)."""
        for t in self.tracks:
            if t.stem not in self.stems:
                raise ValueError("%s: track %s uses stem %s that is not declared" % (self.id, t.name, t.stem))
            for n in t.notes:
                b, d, m, v = n[0], n[1], n[2], n[3]
                if not (0.0 <= b < self.beats + 1e-6) or d <= 0 or not (0 <= m <= 127) or not (1 <= v <= 127):
                    raise ValueError("%s/%s: bad note %r (piece is %d beats)" % (self.id, t.name, n, self.beats))
            for s in t.sends:
                if s not in self.spaces:
                    raise ValueError("%s/%s: send to unknown space %s" % (self.id, t.name, s))
        return self
