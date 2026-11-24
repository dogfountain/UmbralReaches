"""The regions' ambient beds: ambient-first scoring. Each is one long, mostly-held piece (two minutes or so) that the director starts
now and then and lets die back into the soundscape, with long silences between: a drone and a slow swell, one tune stated twice
at most, scattered single notes (the drips) that sit where the silence is. Not looped (a fold of the tail is not wanted: the piece
ends in its own reverb). One stem, "main". Each region has its own mode so the world changes colour as the wanderer walks:

  thornwood  E phrygian, 3/4   a bassoon and low strings in the tangle; col legno thumps, high harmonics like creaking boughs
  fen        F# aeolian        a celesta and harp over a viola whisper: the stillness of black water
  moor       A dorian          one oboe tune over empty fifths: wind and distance
  downs      E aeolian         a slow harp and a flute: the heath's loneliness, the village's tune's cousin
  rift       C locrian         tuba, trombones, a huge choir and a tam-tam: the Ashen Rift's depth
  ossuary    B phrygian        organ and whispering choir, a bell tolled slowly, bones: the crypts
  heights    Bb lydian         horn calls over bare strings and glass: cold clear air at the summit
  salt       F# dorian         glass harmonics and a flute: the pale flats"""
from compose.dsl import P, invert, lift

HALL = {"hall": {"rt60": 6.0, "predelay": 0.04, "damp": 0.5, "brightness": 0.55},
        "chapel": {"rt60": 3.4, "predelay": 0.02, "damp": 0.4, "brightness": 0.7}}

SPECS = {
    "thornwood": dict(title="Thornwood", key="E", mode="phrygian", bpm=60, bpb=3, bars=44,
        drones=[("bass_ens", [1], -3, 8, 44, 0.0), ("cello_ens", [1, 5], -2, 8, 38, -3.0), ("horn_ens", [5], -2, 16, 30, -6.0)],
        tune=[(5, 3), (6, 3), (5, 3), (4, 3), (2, 3), (1, 6)],
        events=[(6, "bassoon", "sus", "tune", 54, -1), (22, "cello_solo", "sus", "tune", 50, -1), (34, "bassoon", "sus", "inv", 46, -1)],
        drips=[("bass_ens", "pizz", [1, 2, 5], 9, 42, -3), ("violin_ens", "harm", [5, 8, 9], 7, 30, 0), ("tamtam", "hit", [1], 2, 34, 0)]),
    "fen": dict(title="The Fen", key="F#", mode="aeolian", bpm=50, bpb=4, bars=28,
        drones=[("viola_ens", [1, 5], -1, 8, 30, 0.0), ("cello_ens", [1], -2, 8, 30, -4.0)],
        tune=[(3, 2), (5, 2), (4, 2), (2, 4), (3, 2), (1, 6)],
        events=[(5, "celesta", "sus", "tune", 44, 1), (17, "violin_solo", "harm", "tune", 36, 0)],
        drips=[("celesta", "sus", [1, 3, 5, 8, 10], 14, 28, 1), ("harp", "sus", [1, 5, 8], 6, 32, 0), ("glockenspiel", "sus", [5, 8], 4, 24, 1)]),
    "moor": dict(title="The Moor", key="A", mode="dorian", bpm=58, bpb=4, bars=30,
        drones=[("cello_ens", [1, 5], -2, 10, 40, 0.0), ("bass_ens", [1], -3, 10, 38, -3.0)],
        tune=[(5, 3), (6, 1), (5, 2), (3, 2), (4, 2), (3, 1), (2, 1), (1, 5)],
        events=[(5, "oboe", "sus", "tune", 52, 0), (17, "flute", "sus", "tune", 44, 1), (24, "oboe", "sus", "inv", 42, 0)],
        drips=[("harp", "sus", [1, 3, 5], 6, 34, 0)]),
    "downs": dict(title="The Downs", key="E", mode="aeolian", bpm=66, bpb=4, bars=28,
        drones=[("viola_ens", [1, 5], -1, 8, 34, 0.0), ("bass_ens", [1], -3, 8, 36, -2.0)],
        tune=[(1, 2), (2, 1), (3, 2), (5, 3), (4, 1), (3, 2), (2, 2), (1, 3)],
        events=[(4, "flute", "sus", "tune", 50, 0), (14, "cello_solo", "sus", "tune", 48, -1), (21, "flute", "sus", "lift", 46, 0)],
        drips=[("harp", "sus", [1, 3, 5, 8], 16, 38, 0)]),
    "rift": dict(title="The Ashen Rift", key="C", mode="locrian", bpm=44, bpb=4, bars=24,
        drones=[("tuba", [1], -3, 8, 50, 0.0), ("trombone", [1, 2], -2, 12, 42, -2.0), ("choir_ah", [1, 3, 5], -1, 12, 36, -3.0)],
        tune=[(1, 4), (5, 2), (4, 6)],
        events=[(6, "horn_ens", "sus", "tune", 54, -1), (16, "horn_ens", "sus", "inv", 50, -1)],
        drips=[("tamtam", "hit", [1], 4, 50, 0), ("tubular_bells", "sus", [1, 5], 3, 36, -2)]),
    "ossuary": dict(title="The Ossuary", key="B", mode="phrygian", bpm=50, bpb=4, bars=28,
        drones=[("organ", [1, 5], -2, 14, 34, 0.0), ("choir_ah", [1, 2], -1, 14, 30, -4.0)],
        tune=[(1, 4), (2, 2), (1, 2), (7, 4), (1, 6)],
        events=[(8, "cello_solo", "sus", "tune", 44, -1), (20, "bassoon", "sus", "tune", 42, -1)],
        drips=[("tubular_bells", "sus", [1], 4, 40, -2), ("celesta", "sus", [1, 2, 5], 5, 26, 0), ("tamtam", "hit", [1], 2, 34, 0)]),
    "heights": dict(title="The Heights", key="Bb", mode="lydian", bpm=62, bpb=4, bars=28,
        drones=[("violin_ens", [1, 5, 8], 0, 10, 28, -2.0), ("cello_ens", [1, 5], -2, 10, 36, 0.0)],
        tune=[(1, 3), (5, 3), (8, 6)],
        events=[(4, "horn_ens", "sus", "tune", 58, -1), (14, "horn_ens", "sus", "lift", 54, -1), (22, "flute", "sus", "tune", 44, 1)],
        drips=[("glockenspiel", "sus", [5, 8, 12], 6, 30, 1), ("harp", "sus", [1, 5, 8], 5, 34, 0)]),
    "salt": dict(title="The Salt Flats", key="F#", mode="dorian", bpm=54, bpb=4, bars=26,
        drones=[("viola_ens", [1, 5], -1, 9, 30, 0.0)],
        tune=[(1, 3), (3, 1), (2, 2), (5, 4), (4, 2), (3, 2), (1, 4)],
        events=[(5, "flute", "sus", "tune", 44, 1), (16, "violin_solo", "harm", "tune", 36, 0)],
        drips=[("glockenspiel", "sus", [1, 3, 5, 8], 8, 26, 1), ("violin_ens", "harm", [5, 8, 12], 6, 28, 0), ("harp", "harm", [1, 5, 8], 6, 30, 1)]),
}


def build_region(rid):
    s = SPECS[rid]
    q = P("region_" + rid, s["title"], s["key"], s["mode"], s["bpm"], s["bars"], bpb=s["bpb"], loop=False, role="region", tail=9.0,
          spaces=dict(HALL), seed=sum(map(ord, rid)))
    q.stem("main", "region", 0.0, True)
    sc, bars = q.sc, s["bars"]
    for i, (inst, degs, octv, every, vel, gain) in enumerate(s["drones"]):
        tr = q.track("drone_%d_%s" % (i, inst), inst, "main", gain_db=gain, legato=True, sends={"hall": 0.7})
        for b in range(0, bars, every):
            for d in degs:
                tr.add(q.beat(b), every * q.bpb + 2.0, sc.midi(d) + 12 * octv, vel)
        # in and out of silence: every drone rises and falls over the piece, and the drones peak at different times
        shift = 0.12 * i * bars
        q.swell(tr, [(0, -30), (0.22 * bars + shift, -6), (0.5 * bars, -1), (0.72 * bars - shift * 0.3, -9), (0.9 * bars, -3), (bars, -34)])
    tunes = {"tune": s["tune"], "inv": invert(s["tune"], 3), "lift": lift(s["tune"], 2)}
    for bar, inst, art, which, vel, octv in s["events"]:
        tr = q.track("tune_%s_%d" % (inst, bar), inst, "main", art=art, legato=True, sends={"hall": 0.7, "chapel": 0.1})
        q.line(tr, bar, tunes[which], vel=vel, oct_=octv)
    for inst, art, degs, n, vel, octv in s["drips"]:
        tr = q.track("drips_" + inst, inst, "main", art=art, sends={"hall": 0.9, "chapel": 0.2}, humanize={"ms": 40.0, "vel": 6})
        # scattered through the piece with room around each: the silence is composed, not left over
        slots = list(range(2, bars - 2))
        q.rng.shuffle(slots)
        taken = []
        for b in slots:
            if len(taken) >= n:
                break
            if all(abs(b - t) >= max(2, bars // (n + 2)) for t in taken):
                taken.append(b)
        for b in sorted(taken):
            tr.add(q.beat(b, q.rng.choice([0.0, 1.0, 2.0])), 4.0, sc.midi(q.rng.choice(degs)) + 12 * octv, vel + q.rng.randint(-5, 5))
    q.p.meta = {"tune": [list(t) for t in s["tune"]], "silence": "drones fade from and to nothing; drips never closer than %d bars" % max(2, bars // 10)}
    return q.p
