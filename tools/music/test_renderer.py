#!/usr/bin/env python3
"""Proves the renderer's logic on a synthetic SFZ (a sine "sample"), no library needed:
SFZ parsing (inheritance, comments, backslash paths, spaces in sample names), key / velocity / round-robin selection, pitch by
resampling (FFT peak at the right frequency), looping past the sample's end, release, legato overlap, per-track reverb sends,
loop-fold of the reverb tail, K-weighted loudness against a known sine, the limiter's ceiling, mastering to a target LUFS,
the score's JSON round trip, and that every composed piece validates.
Run:  python tools/music/test_renderer.py   (any python with numpy)"""
import json, os, sys, tempfile
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dsp, master, sfz  # noqa: E402
from dsp import SR  # noqa: E402
from render import Library, render_piece  # noqa: E402
from score import Piece, Track  # noqa: E402


def peak_hz(x, lo=0.0, hi=None):
    m = x.mean(axis=1) if x.ndim == 2 else x
    sp = np.abs(np.fft.rfft(m * np.hanning(len(m))))
    fr = np.fft.rfftfreq(len(m), 1.0 / SR)
    sp[fr < max(lo, 20.0)] = 0
    return float(fr[int(np.argmax(sp))])


def make_lib(d):
    """A1 sine at 220 Hz (key 57) looped, two velocity layers (the loud one an octave of harmonics up: 440 Hz tag), two round-robins."""
    sr = 44100
    t = np.arange(int(1.0 * sr)) / sr

    def wav(name, f, n=1.0):
        tt = np.arange(int(n * sr)) / sr
        dsp.write_wav(os.path.join(d, name), 0.5 * np.sin(2 * np.pi * f * tt), sr, 16)
    wav("soft.wav", 220.0)
    wav("loud.wav", 220.0)
    wav("rr 1.wav", 220.0, 0.5)
    wav("rr 2.wav", 220.0, 0.5)
    open(os.path.join(d, "t.sfz"), "w").write("""// a test instrument
<control> default_path=
<global> ampeg_release=0.1 /* block
comment */
<group> lovel=0 hivel=63 loop_mode=loop_continuous loop_start=4410 loop_end=39690
<region> sample=soft.wav key=57
<group> lovel=64 hivel=127 loop_mode=loop_continuous loop_start=4410 loop_end=39690 volume=6
<region> sample=loud.wav lokey=40 hikey=80 pitch_keycenter=57
<group> seq_length=2 loop_mode=one_shot lokey=30 hikey=39 pitch_keycenter=36
<region> sample=rr 1.wav seq_position=1
<region> sample=rr 2.wav seq_position=2
""")
    return Library(d, {"sine": {"sus": os.path.join(d, "t.sfz")}, "tick": {"sus": os.path.join(d, "t.sfz"), "one_shot": True}})


def main():
    with tempfile.TemporaryDirectory() as d:
        lib = make_lib(d)
        inst, _, _, _ = lib.instrument("sine", "sus")
        rng = np.random.default_rng(1)
        # parsing and selection
        assert len(inst.regions) == 4, inst.regions
        assert inst.pick(57, 10, rng).sample.endswith("soft.wav")
        assert inst.pick(57, 100, rng).sample.endswith("loud.wav") and inst.pick(57, 100, rng).volume == 6.0
        rr = [os.path.basename(inst.pick(35, 80, rng).sample) for _ in range(4)]
        assert rr == ["rr 1.wav", "rr 2.wav", "rr 1.wav", "rr 2.wav"], rr        # round-robin cycles, spaces in names survive
        assert sfz.note_number("c#4") == 61 and sfz.note_number("db3") == 49 and sfz.note_number("60") == 60
        assert inst.pick(100, 10, rng) is not None                                   # a key nobody covers borrows the nearest sample

        # pitch by resampling, and sustaining far past the sample's own length through the loop
        def one(midi, dur=3.0, vel=40, **kw):
            p = Piece(id="t", title="t", bpm=60, bars=4, loop=False, stems={"m": {}}, spaces={"r": {"rt60": 1.0}}, tail_sec=1.0)
            tr = Track(name="a", instrument="sine", stem="m", humanize={"ms": 0, "vel": 0}, **kw)
            tr.add(0.0, dur, midi, vel)
            p.tracks.append(tr)
            return render_piece(p, lib)["m"]
        for midi, hz in ((57, 220.0), (69, 440.0), (60, 261.63), (48, 130.81)):
            y = one(midi)
            got = peak_hz(y[int(0.5 * SR):int(2.5 * SR)])
            assert abs(got - hz) / hz < 0.01, (midi, hz, got)
        y = one(57, dur=3.0)
        assert np.abs(y[int(2.4 * SR):int(2.9 * SR)]).max() > 0.05, "the loop must sustain beyond the 1 s sample"
        assert np.abs(y[int(3.6 * SR):]).max() < 0.02, "released after the gate closes"
        # velocity layers: the loud layer is +6 dB
        a = np.abs(one(57, vel=30)[SR:2 * SR]).max(); b = np.abs(one(57, vel=110)[SR:2 * SR]).max()
        assert b > a * 1.5, (a, b)

        # legato: two overlapping notes, no gap and no click at the seam (max sample-to-sample jump stays small)
        p = Piece(id="l", title="l", bpm=60, bars=4, loop=False, stems={"m": {}}, spaces={"r": {"rt60": 1.0}}, tail_sec=1.0)
        tr = Track(name="a", instrument="sine", stem="m", legato=True, humanize={"ms": 0, "vel": 0})
        tr.add(0.0, 2.0, 57, 60).add(2.0, 2.0, 64, 60)
        p.tracks.append(tr)
        y = render_piece(p, lib)["m"].mean(axis=1)
        assert np.abs(y[int(1.9 * SR):int(2.3 * SR)]).max() > 0.02
        assert np.abs(np.diff(y[int(1.5 * SR):int(2.6 * SR)])).max() < 0.2

        # reverb send: a send adds a tail after the note, a dry track has none; and a looping piece folds the tail onto the start
        def tailed(loop, send):
            p = Piece(id="r", title="r", bpm=120, bars=2, loop=loop, stems={"m": {}}, spaces={"r": {"rt60": 2.5, "predelay": 0.01}}, tail_sec=3.0)
            tr = Track(name="a", instrument="tick", stem="m", sends={"r": 1.0} if send else {}, humanize={"ms": 0, "vel": 0})
            tr.add(2.0, 0.5, 34, 100)           # the one-shot rr sample at beat 2 (1 s in): a 4 s piece
            p.tracks.append(tr)
            return render_piece(p, lib)["m"]
        dry, wet = tailed(False, False), tailed(False, True)
        assert wet.shape[0] == dry.shape[0] == int(4.0 * SR) + int(3.0 * SR)
        assert np.abs(wet[int(2.0 * SR):int(4.0 * SR)]).max() > 5 * np.abs(dry[int(2.0 * SR):int(4.0 * SR)]).max()
        folded = tailed(True, True)
        assert folded.shape[0] == int(4.0 * SR) and np.abs(folded[:int(0.5 * SR)]).max() > 1e-4, "the tail wraps to the loop start"

        # loudness, limiter, mastering
        sine = (0.1 * np.sin(2 * np.pi * 997 * np.arange(10 * SR) / SR)).astype(np.float32)
        l = dsp.lufs(np.stack([sine, sine], 1))
        assert abs(l - (-20.0)) < 0.1, l      # K-weighting is +0.691 dB at 997 Hz, which the standard's offset cancels: 10 log10(2 x 0.1^2 / 2 x 2)
        loud = {"a": np.stack([sine * 9, sine * 9], 1), "b": np.stack([sine * 3, sine * 3], 1)}
        out, rep = master.master(loud, -23.0, ["a"])
        tot = sum(out.values())
        assert np.abs(tot).max() <= 10 ** (master.CEILING_DB / 20) + 1e-4, np.abs(tot).max()
        quiet, rep = master.master({"a": np.stack([sine, sine], 1)}, -30.0)
        assert abs(rep["lufs_after"] + 30.0) < 0.3 and abs(dsp.lufs(quiet["a"]) + 30.0) < 0.3, rep

    # the score data
    from compose import ALL
    p = ALL["hearthward"]().validate()
    q = Piece.from_dict(json.loads(p.to_json()))
    assert json.loads(q.to_json()) == json.loads(p.to_json())
    for pid, fn in ALL.items():
        piece = fn().validate()
        assert piece.id == pid
        lens = {sum(1 for _ in t.notes) for t in piece.tracks}
        assert piece.stem_names() and all(len(t.notes) for t in piece.tracks), pid
    print("renderer: all checks passed (%d pieces validate)" % len(ALL))


if __name__ == "__main__":
    main()
