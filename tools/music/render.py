"""The sample renderer: a Piece (score.py) + a Library (SFZ instruments) -> one stereo buffer per stem, all the same length.

  lib = Library(root, "tools/music/instruments.json")
  stems = render_piece(piece, lib)            # {stem: float32 (n, 2)} at 48 kHz, reverb in, tail folded when piece.loop

What it does per note: picks the region (key + velocity layer, round-robin), pitch-shifts it by Catmull-Rom resampling (key distance +
tune), sustains past the sample's end by crossfade-looping (the SFZ loop points, else the sample's own back half), shapes it with an
attack and a release (the gate closes at the note's end; one-shots and plucks ring out), and places it with constant-power pan.
Per track: gain, a dB automation line, legato (overlaps crossfade instead of re-attacking), humanised timing and velocity (seeded:
the same score renders the same). Per stem: the tracks' sends are summed per space and convolved with that space's synthetic hall."""
import os
import numpy as np

import dsp
import synth
from dsp import SR
from sfz import load_sfz

ONE_SHOT_ARTS = {"stac", "pizz", "hit", "pluck", "roll"}


class Library:
    """instruments.json: {name: {art: "relative/path.sfz", ..., "gain_db": 0}} resolved against `root`; samples and parsed SFZ cached."""

    def __init__(self, root, mapping, extras_dir=None):
        import json
        self.root = root
        raw = json.load(open(mapping)) if isinstance(mapping, str) else dict(mapping)
        self.map = {k: dict(v) for k, v in raw.items() if not k.startswith("_")}
        self.default_norm = raw.get("_norm")
        if extras_dir is not None:                       # "@name" entries -> the generated SFZ (extras.py)
            from extras import write_extras
            ex = write_extras(root, extras_dir)
            for e in self.map.values():
                for k, v in list(e.items()):
                    if isinstance(v, str) and v.startswith("@"):
                        e[k] = ex.get(v[1:], v)
        self._inst = {}
        self._samples = {}
        self.missing = set()

    def norm(self, name):
        """[sustained RMS dBFS, hit peak dBFS] at velocity 127 for this instrument (its "norm", else the file's "_norm"); None = off."""
        entry = self.map.get(name, {})
        return entry["norm"] if "norm" in entry else self.default_norm

    def synth(self, name):
        """The synth spec of an instrument ({"synth": "choir", ...}) or None when it is a sampled instrument."""
        entry = self.map.get(name)
        return entry if entry is not None and "synth" in entry else None

    def instrument(self, name, art):
        entry = self.map.get(name)
        if entry is None:
            self.missing.add(name)
            return None, 0.0, 0, False
        rel = entry.get(art) or entry.get("sus") or next((v for k, v in entry.items() if k.endswith(".sfz") or isinstance(v, str) and v.endswith(".sfz")), None)
        if rel is None:
            self.missing.add("%s/%s" % (name, art))
            return None, 0.0, 0, False
        key = (name, art if entry.get(art) else "sus")
        if key not in self._inst:
            path = rel if os.path.isabs(rel) else os.path.normpath(os.path.join(self.root, rel))
            if not os.path.exists(path):
                self.missing.add(path)
                return None, 0.0, 0, False
            self._inst[key] = load_sfz(path)
        # per-articulation tweaks on a shared sample set: art_transpose {"harm": 12} (harmonics from the sustain sample, an octave up)
        gdb = float(entry.get("gain_db", 0.0)) + float(entry.get("art_gain", {}).get(art, 0.0))
        return self._inst[key], gdb, int(entry.get("transpose", 0)) + int(entry.get("art_transpose", {}).get(art, 0)), bool(entry.get("one_shot", False))

    def sample(self, path):
        s = self._samples.get(path)
        if s is None:
            if len(self._samples) > 96:
                self._samples.pop(next(iter(self._samples)))
            a, sr = dsp.read_wav(path)
            s = (dsp.to_stereo(a), sr)
            self._samples[path] = s
        return s


def _loop_extend(src, loop_a, loop_b, need):
    """Source frames: the head up to loop_b, then the loop body repeated with an equal-power seam until `need` frames exist."""
    if src.shape[0] >= need:
        return src
    a, b = max(0, int(loop_a)), min(src.shape[0], int(loop_b))
    if b - a < 256:
        return src
    body = src[a:b].copy()
    xf = max(16, min(2048, (b - a) // 4))
    fi = np.sin(np.linspace(0, np.pi / 2, xf, dtype=np.float32))[:, None]
    fo = np.cos(np.linspace(0, np.pi / 2, xf, dtype=np.float32))[:, None]
    cyc = body[:-xf].copy()
    cyc[:xf] = body[:xf] * fi + body[-xf:] * fo
    reps = int(np.ceil((need - b) / cyc.shape[0])) + 1
    return np.concatenate([src[:b - 0], np.tile(cyc, (reps, 1))], axis=0)[:max(need, b)]


_LEVELS = {}


def _norm_db(region, src, norm, is_hit):
    """The gain (dB) that replaces the SFZ's own `volume`: it brings this sample to the instrument's target loudness, so every key
    and velocity layer of an instrument sounds as loud as the next (the libraries' sample levels wander by 10-20 dB across a keyboard).
    norm = [sustained RMS dBFS, hit peak dBFS] at velocity 127; None keeps the SFZ volume."""
    if norm is None:
        return region.volume
    key = (region.sample, region.offset, region.end, is_hit)
    lvl = _LEVELS.get(key)
    if lvl is None:
        m = src.mean(axis=1) if src.ndim > 1 else src
        if is_hit:
            lvl = 20.0 * np.log10(max(float(np.abs(m).max()), 1e-6))
        else:
            a, b = min(int(0.2 * SR), m.shape[0] // 4), min(int(3.0 * SR), m.shape[0])
            seg = m[a:b] if b - a > 2048 else m
            lvl = 20.0 * np.log10(max(float(np.sqrt(np.mean(seg.astype(np.float64) ** 2))), 1e-6))
        _LEVELS[key] = lvl
    return float(norm[1] if is_hit else norm[0]) - lvl


def _box_lp(y, win):
    """A moving-average low-pass (cutoff about SR / win): the darkness a swell opens out of."""
    c = np.cumsum(np.pad(y, ((win, 0), (0, 0))), axis=0, dtype=np.float64)
    return ((c[win:] - c[:-win]) / win).astype(np.float32)


def render_note(region, sample, midi, dur, vel, art="sus", attack=-1.0, release=-1.0, one_shot_inst=False, shape="", norm=None):
    """One note -> float32 (n, 2). `dur` in seconds (gate length); returns None when nothing is audible.
    shape: "" | "swell" (the note grows from nothing and opens up to its peak at the gate) | "fall" (it dies away over its length) |
    "rev" (a one-shot played backwards: the riser that lands on the note's end)."""
    arr, sr_s = sample
    end = int(region.end) + 1 if region.end is not None else arr.shape[0]
    src = arr[region.offset:max(region.offset + 16, min(end, arr.shape[0]))]
    src_raw = src
    ratio = 2.0 ** ((midi - region.keycenter) / 12.0 * region.keytrack + region.tune / 1200.0) * (sr_s / SR)
    atk = region.attack if attack < 0 else attack
    rel = region.release if release < 0 else release
    one_shot = region.loop_mode == "one_shot" or art in ONE_SHOT_ARTS or one_shot_inst
    if one_shot:
        n_out = min(int((src.shape[0] - 1) / ratio), int((max(dur, 0.2) + max(rel, 1.0)) * SR)) if art != "roll" else int((src.shape[0] - 1) / ratio)
    else:
        n_out = int((dur + rel) * SR)
        need = int(n_out * ratio) + 8
        if region.looped and region.loop_end is not None:
            src = _loop_extend(src, (region.loop_start or 0) - region.offset, region.loop_end - region.offset, need)
        elif src.shape[0] < need and src.shape[0] > SR // 2:
            src = _loop_extend(src, int(src.shape[0] * 0.55), int(src.shape[0] * 0.92), need)        # no loop points: loop the sustained back half
        n_out = min(n_out, int((src.shape[0] - 1) / ratio))
    if shape == "rev" and one_shot:
        src = src[:max(64, min(src.shape[0], int(dur * SR * ratio)))][::-1].copy()
        n_out = int((src.shape[0] - 1) / ratio)
        atk = 0.004
    if n_out < 32:
        return None
    y = dsp.resample_ratio(src, ratio, n_out)
    t = np.arange(n_out, dtype=np.float32) / SR
    env = np.ones(n_out, dtype=np.float32)
    a_n = max(8, int(atk * SR))
    env[:a_n] = np.sin(np.linspace(0, np.pi / 2, min(a_n, n_out), dtype=np.float32)) ** 1.5
    if shape == "rev":
        env *= (np.arange(n_out, dtype=np.float32) / max(n_out - 1, 1)) ** 2.0
    elif shape == "swell":
        sw = max(64, min(n_out, int(dur * SR * 0.92)))
        ramp = np.minimum(np.arange(n_out, dtype=np.float32) / sw, 1.0) ** 2.0
        env *= ramp
        k = ramp[:, None] ** 0.6
        y = _box_lp(y, 14) * (1.0 - k) + y * k
    elif shape == "fall":
        env *= np.exp(-3.2 * np.arange(n_out, dtype=np.float32) / max(dur * SR, 1.0))
    if one_shot:
        f_n = min(n_out, int(0.04 * SR))
        env[n_out - f_n:] *= np.linspace(1, 0, f_n, dtype=np.float32)
    else:
        g = int(dur * SR)
        r_n = max(8, n_out - g)
        if g < n_out:
            env[g:g + r_n] *= np.cos(np.linspace(0, np.pi / 2, n_out - g, dtype=np.float32)) ** 2
        env[-1] = 0.0
    amp = (vel / 127.0) ** 1.6 * 10.0 ** (_norm_db(region, src_raw, norm, one_shot and art != "roll") / 20.0)
    y = y * env[:, None] * amp
    l = np.sqrt(0.5 * (1.0 - region.pan)); r = np.sqrt(0.5 * (1.0 + region.pan))
    y[:, 0] *= l * np.sqrt(2.0); y[:, 1] *= r * np.sqrt(2.0)
    return y.astype(np.float32)


def _place(buf, y, start):
    if y is None or start >= buf.shape[0]:
        return
    s0 = max(0, start)
    skip = s0 - start
    n = min(y.shape[0] - skip, buf.shape[0] - s0)
    if n > 0:
        buf[s0:s0 + n] += y[skip:skip + n]


def render_track(piece, track, lib, rng, n_total):
    """-> float32 (n_total, 2) dry track, or None when the instrument is not in the library."""
    inst_cache = {}
    buf = np.zeros((n_total, 2), dtype=np.float32)
    spb = 60.0 / piece.bpm
    notes = sorted(track.notes, key=lambda n: (n[0], n[2]))
    over_a = {}
    over_r = {}
    if track.legato:
        for i in range(len(notes) - 1):
            a, b = notes[i], notes[i + 1]
            if abs((a[0] + a[1]) - b[0]) <= 0.26 and a[2] != b[2]:      # a slur: the old note melts into the new one
                over_r[i] = 0.22
                over_a[i + 1] = 0.16
    hum_ms = float(track.humanize.get("ms", 0.0)); hum_v = float(track.humanize.get("vel", 0))
    spec = lib.synth(track.instrument)
    for i, (beat, dur, midi, vel, art) in enumerate(notes):
        art, _, shape = (art or track.art).partition("+")
        if spec is not None:
            m = int(midi) + track.transpose + int(spec.get("transpose", 0))
            v = int(np.clip(vel + (rng.integers(-int(hum_v), int(hum_v) + 1) if hum_v >= 1 else 0), 1, 127))
            jitter = float(np.clip(rng.normal(0, hum_ms / 2.0), -hum_ms, hum_ms)) / 1000.0 if hum_ms > 0 else 0.0
            d = dur * spb + (0.12 if i in over_r else 0.0)
            kw = {k: spec[k] for k in ("vowels", "voices", "tilt", "voice", "vib", "width", "breath_lvl", "cons") if k in spec}
            y = synth.KINDS[spec["synth"]](m, d, v, over_a.get(i, track.attack), over_r.get(i, track.release), seed=zlib_seed(track.name, i) % 997, **kw)
            if y is not None:
                if shape == "fall":
                    y = y * np.exp(-3.2 * np.arange(y.shape[0], dtype=np.float32) / max(d * SR, 1.0))[:, None]
                if shape == "swell":
                    y = y * (np.minimum(np.arange(y.shape[0], dtype=np.float32) / max(d * SR * 0.92, 1.0), 1.0) ** 2.0)[:, None]
                _place(buf, y * (10.0 ** (float(spec.get("gain_db", 0.0)) / 20.0)), int(max(0.0, beat * spb + jitter) * SR))
            continue
        if art not in inst_cache:
            inst_cache[art] = lib.instrument(track.instrument, art)
        inst, gdb, tr_st, one = inst_cache[art]
        if inst is None:
            return None
        m = int(midi) + track.transpose + tr_st
        v = int(np.clip(vel + (rng.integers(-int(hum_v), int(hum_v) + 1) if hum_v >= 1 else 0), 1, 127))
        region = inst.pick(m, v, rng)
        if region is None:
            continue
        jitter = float(np.clip(rng.normal(0, hum_ms / 2.0), -hum_ms, hum_ms)) / 1000.0 if hum_ms > 0 else 0.0
        t0 = max(0.0, beat * spb + jitter)
        d = dur * spb + (0.12 if i in over_r else 0.0)
        atk = over_a.get(i, track.attack)
        rel = over_r.get(i, track.release)
        y = render_note(region, lib.sample(region.sample), m, d, v, art, atk, rel, one, shape, lib.norm(track.instrument))
        if shape == "rev" and y is not None:
            t0 = max(0.0, t0 + d - y.shape[0] / SR)             # a riser ends on the beat after its gate: right-align it
        _place(buf, y * (10.0 ** (gdb / 20.0)) if y is not None else None, int(t0 * SR))
    if track.automation:
        pts = sorted(track.automation)
        xs = np.array([p[0] * spb * SR for p in pts], dtype=np.float64)
        ys = np.array([p[1] for p in pts], dtype=np.float64)
        g = 10.0 ** (np.interp(np.arange(n_total), xs, ys) / 20.0)
        buf *= g[:, None].astype(np.float32)
    pan = float(np.clip(track.pan, -1.0, 1.0))
    if pan != 0.0:
        buf[:, 0] *= np.sqrt(0.5 * (1 - pan)) * np.sqrt(2.0)
        buf[:, 1] *= np.sqrt(0.5 * (1 + pan)) * np.sqrt(2.0)
    buf *= 10.0 ** (track.gain_db / 20.0)
    return buf


def _fold(buf, n_total):
    """Wrap everything past n_total back onto the start: a looping stem's reverb tail lands where the loop begins."""
    out = buf[:n_total].copy()
    rest = buf[n_total:]
    pos = 0
    while pos < rest.shape[0]:
        n = min(n_total, rest.shape[0] - pos)
        out[:n] += rest[pos:pos + n]
        pos += n
    return out


def _seam_fix(mix):
    """Round 9: the loop point of a stem. (1) A level step between the last and the first 50 ms is shared out: the end eases by half of it over the last 0.7 s and
    the start by the other half over the first 0.7 s (up to 9 dB), so the two sides meet at one level. (2) A real jump (more than 2.5x a normal step) is bent away over the last 6 ms."""
    n = mix.shape[0]
    w = int(0.05 * SR)
    if n < 8 * SR:
        return mix

    def lv(a):
        return 20.0 * np.log10(max(float(np.sqrt(np.mean(a.astype(np.float64) ** 2))), 1e-7))
    d = float(np.clip(lv(mix[:w].mean(axis=1)) - lv(mix[-w:].mean(axis=1)), -9.0, 9.0))      # measured as the mono sum, as the seam test does
    if abs(d) > 0.8:
        r = int(0.7 * SR)
        up = np.linspace(0.0, 1.0, r, dtype=np.float32) ** 1.5
        mix[-r:] *= (10.0 ** ((d * 0.5 * up) / 20.0))[:, None]               # the end meets the start half-way
        mix[:r] *= (10.0 ** ((-d * 0.5 * (1.0 - up)) / 20.0))[:, None]
    delta = mix[0] - mix[-1]
    med = float(np.median(np.abs(np.diff(mix[-4800:], axis=0)))) + 1e-9
    if float(np.abs(delta).max()) > 2.5 * med:                      # only a real jump: a bend over 6 ms (a raised cosine)
        k = int(0.006 * SR)
        mix[-k:] += delta[None, :] * (0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, k, dtype=np.float32)))[:, None]
    return mix


def render_piece(piece, lib, seed=7, progress=None):
    """-> {stem: float32 (n, 2)}. A stem whose instruments are absent from the library comes back silent and is listed in lib.missing."""
    piece.validate()
    n_total = int(round(piece.seconds * SR))
    tail_n = int(piece.tail_sec * SR)
    irs = {k: dsp.reverb_ir(seed=zlib_seed(piece.id, k), **v) for k, v in piece.spaces.items()}
    stems = {}
    for sname, sinfo in piece.stems.items():
        dry = np.zeros((n_total + tail_n, 2), dtype=np.float32)
        wet = {k: np.zeros((n_total + tail_n, 2), dtype=np.float32) for k in piece.spaces}
        for track in [t for t in piece.tracks if t.stem == sname]:
            rng = np.random.default_rng(zlib_seed(piece.id, track.name))
            if progress:
                progress("%s / %s / %s" % (piece.id, sname, track.name))
            y = render_track(piece, track, lib, rng, n_total + tail_n)
            if y is None:
                continue
            dry += y
            for space, lvl in track.sends.items():
                wet[space] += y * float(lvl)
        mix = dry
        for space, w in wet.items():
            if np.abs(w).max() > 1e-6:
                mix = mix + dsp.fft_convolve(w, irs[space])[:n_total + tail_n]
        if sinfo.get("mid_db"):
            mix = dsp.eq_bell(mix, 2000.0, 0.8, float(sinfo["mid_db"]))
        if sinfo.get("mud_db"):
            mix = dsp.eq_bell(mix, 330.0, 0.7, float(sinfo["mud_db"]))
        if sinfo.get("air_db"):
            mix = dsp.air_shelf(mix, float(sinfo["air_db"]))
        mix *= 10.0 ** (float(sinfo.get("gain_db", 0.0)) / 20.0)
        if piece.loop:
            mix = _fold(mix, n_total)
            if not (piece.id == "hearthward" and sname == "rest"):          # Hearthward's folk rest stem stays exactly as it was
                mix = _seam_fix(mix)
        else:
            f = min(mix.shape[0], int(1.5 * SR))
            mix[-f:] *= np.cos(np.linspace(0, np.pi / 2, f, dtype=np.float32))[:, None] ** 2
        stems[sname] = mix.astype(np.float32)
    return stems


def zlib_seed(*parts):
    import zlib
    return zlib.crc32("|".join(str(p) for p in parts).encode())
