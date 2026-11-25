"""The wanderer's staff arts, casts, held poses, reactions, death, idle acts, overlays, the seat and the traversal moves
(archetype "wanderer"; the locomotion is wanderer_anim.py, whose pose helpers these use).

The casts are keyed at the rig's gameplay lengths (CharacterRig.CAST_LEN) so the runtime's stretch is 1:1 and the blow
lands on staff_arts' frame (strike 0.13 s, finisher 0.21, heavy 0.28; the Nova's slam 0.35). Upper-body clips still key
the legs (the runtime masks them; the planted ones lend the legs while he stands): their feet stay planted at rest.
Every one-shot ends on BASE (the idle's first frame); the held poses and overlays loop.
"""
import math

from . import anim_lib as L
from .wanderer_anim import (BASE, P, add, arm, env, frames, legs, mix, mj, put, sc, sm, staff, air_pose)

s = math.sin
c = math.cos
PI2 = 2.0 * math.pi
UP_LAG = {"Head": 7.0, "Neck": 8.0, "armL": 8.0, "armR": 9.0, "staffA": 7.5}
STRIKE_LAG = {"Head": 7.0, "Neck": 8.0, "armL": 11.0, "armR": 12.0}    # the sweeps: the staff on its arc, no spring
BODY_LAG = {"hips": 8.0, "Hips": 9.0, "Spine": 10.0, "Chest": 11.0}     # a slam: the body arrives a beat after the staff


def clip(name, T, keys, lag=None, loop=False, post=None, **meta):
    m = {"loop": loop}
    m.update(meta)
    return L.Clip(name, frames(T), keys, loop=loop, post=post, lag=lag if lag is not None else dict(UP_LAG), meta=m)


def two(at=-0.32):
    """The left hand on the staff, `at` metres along it from the right grip (- toward the butt)."""
    return {"grab.w": 1.0, "grab.s": at}


def one():
    return {"grab.w": 0.0}


def body(**kw):
    return P(**kw)


def B(*parts):
    return put(BASE, *parts)


# ---------------------------------------------------------------------------------------------------------------------
# the staff chain (two-handed): a sweep, the backhand, the overhead slam, the heavy, the parry; held guard and wind-up
# ---------------------------------------------------------------------------------------------------------------------
def strike_a():
    """The sweep (contact 0.13 of 0.38): wound back to the right, the hips turn first, the chest whips after them, the
    staff carried level across the front and past the target to the left, then home."""
    T = 0.38
    wind = B(body(hips=(0, -0.01, -0.03), Hips=(2, 0, -12), Spine=(2, 0, -10), Chest=(1, 0, -14), UpperChest=(0, 0, -6),
                  Head=(0, 0, 22)), arm("R", 10, 60, 0.3, 0.06), staff(78, -118), two(-0.34))
    hit = B(body(hips=(0, 0.05, -0.06), Hips=(5, 0, 10), Spine=(5, 0, 10), Chest=(5, 0, 14), UpperChest=(2, 0, 6),
                 Head=(-2, 0, -18)), arm("R", 46, 34, -0.02, 0.0), staff(84, 22), two(-0.36),
            {})
    past = B(body(hips=(0, 0.04, -0.05), Hips=(4, 0, 15), Spine=(4, 0, 14), Chest=(4, 0, 20), UpperChest=(2, 0, 9),
                  Head=(-1, 0, -26)), arm("R", 40, 44, -0.28, 0.02), staff(86, 92), two(-0.34),
             {})
    keys = [(0.0, BASE), (0.055, wind, "out"), (0.13, hit), (0.2, past, "out"), (0.3, mix(past, BASE, 0.7)),
            (T, BASE)]
    return clip("strike_a", T, keys, lag=STRIKE_LAG, contact=0.13)


def strike_b():
    """The backhand (contact 0.13 of 0.38): from the left, swept back across to the right."""
    T = 0.38
    wind = B(body(hips=(0, 0.0, -0.03), Hips=(2, 0, 12), Spine=(2, 0, 12), Chest=(1, 0, 16), UpperChest=(0, 0, 7),
                  Head=(0, 0, -20)), arm("R", 34, 58, -0.24, 0.06), staff(80, 112), two(-0.32))
    hit = B(body(hips=(0, 0.05, -0.06), Hips=(5, 0, -9), Spine=(5, 0, -10), Chest=(5, 0, -14), UpperChest=(2, 0, -6),
                 Head=(-2, 0, 16)), arm("R", 44, 36, 0.08, 0.0), staff(84, -26), two(-0.36),
            {})
    past = B(body(hips=(0, 0.04, -0.05), Hips=(4, 0, -14), Spine=(4, 0, -14), Chest=(4, 0, -20), UpperChest=(2, 0, -9),
                  Head=(-1, 0, 24)), arm("R", 30, 50, 0.32, 0.0), staff(86, -100), two(-0.34),
             {})
    keys = [(0.0, BASE), (0.055, wind, "out"), (0.13, hit), (0.2, past, "out"), (0.3, mix(past, BASE, 0.7)),
            (T, BASE)]
    return clip("strike_b", T, keys, lag=STRIKE_LAG, contact=0.13)


def slam(name, T, hit_t, big):
    """The overhead slam: a dip, the staff swept up overhead two-handed with the body rising onto the toes, brought down in
    front (contact `hit_t`), the knees taking the blow, a shudder, a held beat, a long recovery."""
    dip = B(body(hips=(0, 0.0, -0.03 * big), Hips=(3, 0, 0), Spine=(3, 0, 0), Chest=(2, 0, 0)),
            arm("R", 30, 70, 0.08, 0.04), staff(10, -4), two(-0.3))
    up = B(body(hips=(0, -0.02, 0.04 * big), Hips=(-4, 0, 0), Spine=(-7 * big, 0, 0), Chest=(-8 * big, 0, 0),
                UpperChest=(-4, 0, 0), Head=(10, 0, 0)), arm("R", 150, 20, 0.05, 0.0), staff(-38 * big, -4), two(-0.3),
           {})
    hit = B(body(hips=(0, 0.08, -0.16 * big), Hips=(10, 0, 0), Spine=(12 * big, 0, 0), Chest=(10 * big, 0, 0),
                 UpperChest=(4, 0, 0), Head=(-18, 0, 0)), arm("R", 58, 10, 0.02, -0.02), staff(118, -2), two(-0.32),
            {})
    shud = add(hit, body(hips=(0, 0.0, 0.015), Chest=(-2, 0, 0), Head=(3, 0, 0)))
    keys = [(0.0, BASE), (hit_t * 0.22, dip, "out"), (hit_t * 0.55, up), (hit_t, hit, "in"), (hit_t + 0.05, shud),
            (hit_t + 0.1, hit), (T * 0.75, mix(hit, BASE, 0.6)), (T, BASE)]

    def post(t, f):
        j = env(t, hit_t, hit_t + 0.01, hit_t + 0.02, hit_t + 0.2)
        f["Chest.p"] = f.get("Chest.p", 0.0) + 2.0 * j * s(PI2 * 22.0 * t)
        f["staffA.p"] = f.get("staffA.p", 0.0) + 2.5 * j * s(PI2 * 18.0 * t)

    return clip(name, T, keys, post=post, lag=dict(UP_LAG, **BODY_LAG), contact=hit_t, butt_ground=True)


def parry():
    """The parry: the staff snapped up crosswise across the blow, two-handed, turned aside, the body braced and rocked back
    by the impact, then down again."""
    T = 0.42
    up = B(body(hips=(0, -0.01, -0.05), Hips=(2, 0, -6), Spine=(2, 0, -8), Chest=(0, 0, -10), Head=(-2, 0, 10)),
           arm("R", 70, 50, 0.22, 0.0), staff(86, 86), two(0.42))
    rock = add(up, body(hips=(0, -0.04, -0.02), Spine=(-4, 0, 0), Chest=(-6, 0, 0), Head=(6, 0, 0)),
               {"armR.f": -0.05, "armL.f": -0.05})
    keys = [(0.0, BASE), (0.06, up, "out"), (0.09, rock, "out"), (0.18, up), (0.32, mix(up, BASE, 0.7)), (T, BASE)]
    return clip("parry", T, keys, contact=0.08)


def guard():
    """The staff held crosswise before the body, two-handed, a slow breath (a loop)."""
    T = 2.0
    g0 = B(body(hips=(0, 0.0, -0.04), Spine=(3, 0, 0), Chest=(2, 0, 0), Head=(-3, 0, 0)),
           arm("R", 40, 64, 0.2, 0.0), staff(78, 82), two(0.4))
    g1 = add(g0, body(Chest=(-1.2, 0, 0), UpperChest=(-1.0, 0, 0)), {"armR.u": 0.012, "armL.u": 0.012})
    return clip("guard", T, [(0.0, g0), (T * 0.5, g1)], loop=True)


def heavy_wind():
    """A heavy drawn back overhead, two-handed, the arms trembling with it (a loop)."""
    T = 1.0
    w0 = B(body(hips=(0, -0.03, -0.05), Hips=(-3, 0, -8), Spine=(-6, 0, -6), Chest=(-7, 0, -8), UpperChest=(-3, 0, 0),
                Head=(10, 0, 10)), arm("R", 150, 26, 0.12, 0.0), staff(-58, -24), two(-0.3),
           {})

    def post(t, f):
        for k, a in (("armR.u", 0.004), ("armR.f", 0.003), ("staffA.p", 1.2)):
            f[k] = f.get(k, 0.0) + a * s(PI2 * 7.0 * t / T)
        f["Chest.p"] = f.get("Chest.p", 0.0) + 0.8 * s(PI2 * t / T)
    return clip("heavy_wind", T, [(0.0, w0)], loop=True, post=post)


def charge_hold():
    """The Ember Lance drawn back to throw: the staff level by the ear, the free hand pointing the line, the weight on the
    back leg, a tremor of held power (a loop)."""
    T = 1.0
    c0 = B(body(hips=(0, -0.05, -0.04), Hips=(-2, 0, -14), Spine=(-2, 0, -12), Chest=(-3, 0, -14), UpperChest=(-2, 0, -6),
                Head=(2, 0, 30)), arm("R", 60, 100, 0.22, 0.06), staff(84, 4), one(),
           arm("L", 84, 6, -0.04, 0.0), {"wristL.p": -10.0},
           {})

    def post(t, f):
        f["staffA.p"] = f.get("staffA.p", 0.0) + 0.8 * s(PI2 * 9.0 * t / T)
        f["armR.u"] = f.get("armR.u", 0.0) + 0.003 * s(PI2 * 9.0 * t / T + 1.0)
        f["armL.u"] = f.get("armL.u", 0.0) + 0.004 * s(PI2 * 3.0 * t / T)
    return clip("charge_hold", T, [(0.0, c0)], loop=True, post=post)


# ---------------------------------------------------------------------------------------------------------------------
# the casts
# ---------------------------------------------------------------------------------------------------------------------
def cast_bolt():
    """A flick (0.42): a hair of cock-back, the staff snapped out at the target off a hip turn, a recoil as the bolt
    leaves, held a beat, drawn back home."""
    T = 0.42
    cock = B(body(Hips=(0, 0, 3), Chest=(0, 0, 5)), arm("R", 16, 76, 0.06, 0.04), staff(-4, -4))
    out = B(body(hips=(0, 0.02, -0.025), Hips=(1, 0, -6), Spine=(2, 0, -8), Chest=(2, 0, -12), Head=(0, 0, 16)),
            arm("R", 64, 20, 0.04, 0.0), staff(74, 6), arm("L", 18, 30, 0.12))
    recoil = add(out, {"armR.f": -0.04, "armR.u": 0.03, "staffA.p": -10.0}, body(Chest=(-2, 0, 0)))
    keys = [(0.0, BASE), (0.033, cock, "out"), (0.1, out), (0.14, recoil, "out"), (0.2, mix(recoil, out, 0.4)),
            (T, BASE)]
    return clip("cast_bolt", T, keys, contact=0.06)


def cast_lance():
    """The throw out of the held draw (0.62): the hips fire first, the chest whips round after them, the staff driven
    forward nearly level with the weight onto the front foot, the free arm flung back."""
    T = 0.62
    draw = charge_hold().keys[0][1]
    hips = add(draw, body(Hips=(0, 0, 14), hips=(0, 0.04, 0)))
    throw = B(body(hips=(0, 0.1, -0.08), Hips=(6, 0, 12), Spine=(8, 0, 12), Chest=(8, 0, 16), UpperChest=(3, 0, 6),
                   Head=(-6, 0, -14)), arm("R", 84, 4, -0.02, 0.0), staff(80, 4), one(),
              arm("L", -30, 30, 0.2), {})
    keys = [(0.0, draw), (0.06, hips, "in"), (0.12, throw, "in"), (0.22, add(throw, {"staffA.p": 4.0}), "out"),
            (0.42, mix(throw, BASE, 0.6)), (T, BASE)]
    return clip("cast_lance", T, keys, contact=0.12)


def cast_nova():
    """A dip, the staff swept up overhead with the body rising onto it, then the butt slammed down as the pull detonates
    (0.35): the knees take it, the free arm thrown out, a shudder through the body, a long rise."""
    T = 0.9
    dip = B(body(hips=(0, 0.0, -0.04), Spine=(4, 0, 0), Chest=(3, 0, 0)), arm("R", 20, 66, 0.06), staff(8, -3))
    up = B(body(hips=(0, -0.02, 0.04), Spine=(-6, 0, 0), Chest=(-8, 0, 0), Head=(12, 0, 0)),
           arm("R", 160, 10, 0.06), staff(-6, -4), arm("L", 40, 30, 0.3), {})
    slam = B(body(hips=(0, 0.06, -0.17), Hips=(8, 0, 0), Spine=(12, 0, 0), Chest=(8, 0, 0), Head=(-14, 0, 0)),
             arm("R", 34, 4, 0.08, -0.06), staff(4, -6), arm("L", 50, 10, 0.5, 0.06), {"wristL.p": -24.0},
             {})
    shud = add(slam, body(hips=(0, 0, 0.012)))
    keys = [(0.0, BASE), (0.08, dip, "out"), (0.22, up), (0.35, slam, "in"), (0.4, shud), (0.46, slam),
            (0.7, mix(slam, BASE, 0.6)), (T, BASE)]

    def post(t, f):
        j = env(t, 0.35, 0.36, 0.37, 0.56)
        f["Chest.p"] = f.get("Chest.p", 0.0) + 2.0 * j * s(PI2 * 22.0 * t)
    return clip("cast_nova", T, keys, post=post, lag=dict(UP_LAG, **BODY_LAG), contact=0.35, butt_ground=True)


def cast_ward():
    """The lantern drawn in, then lifted high and held, the body arching under it and leaning away for balance, the staff
    planted out to the side; lowered slowly (1.0)."""
    T = 1.0
    gather = B(body(Spine=(4, 0, 0), Chest=(4, 0, 0), Head=(-6, 0, 0)), arm("L", 30, 90, -0.06, 0.04))
    high = B(body(hips=(-0.03, 0.0, -0.03), Spine=(-6, -4, 0), Chest=(-8, -6, 0), UpperChest=(-4, 0, 0), Head=(16, 0, 6)),
             arm("L", 168, 6, 0.06), {"wristL.p": -20.0}, arm("R", 20, 30, 0.3, 0.0), staff(14, -70))
    keys = [(0.0, BASE), (0.07, gather, "out"), (0.28, high), (0.64, add(high, body(Head=(2, 0, 0)))), (T, BASE)]
    return clip("cast_ward", T, keys)


def cast_step():
    """The rift step (0.55): thrown forward low, the arms and the staff trailing, then up again with a rebound."""
    T = 0.55
    low = B(body(hips=(0, 0.14, -0.14), Hips=(18, 0, 0), Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(-26, 0, 0)),
            arm("L", -46, 20, 0.18), arm("R", -30, 30, 0.14), staff(-64, -3), {})
    keys = [(0.0, BASE), (0.11, low), (0.19, low), (0.34, add(BASE, body(hips=(0, 0.0, 0.02), Chest=(-3, 0, 0)))),
            (T, BASE)]
    return clip("cast_step", T, keys)


def cast_tether():
    """The Rift Tether (0.75): the staff drawn back over the shoulder, cast out like a line off a hip turn, then hauled back
    hand over hand, the body sitting back against the pull."""
    T = 0.75
    back = B(body(Hips=(0, 0, -8), Spine=(-2, 0, -8), Chest=(-3, 0, -12), Head=(0, 0, 14)),
             arm("R", 140, 50, 0.1), staff(-50, -10))
    cast = B(body(hips=(0, 0.05, -0.03), Hips=(3, 0, 8), Spine=(6, 0, 8), Chest=(6, 0, 10), Head=(-4, 0, -8)),
             arm("R", 78, 6, 0.0), staff(70, 4))
    haul0 = B(body(hips=(0, -0.05, -0.06), Spine=(-6, 0, 0), Chest=(-4, 0, 0)), arm("R", 50, 70, 0.08), staff(60, 6),
              two(0.45))
    haul1 = add(haul0, {"armR.f": -0.08, "grab.s": -0.15}, body(Chest=(-2, 0, 0)))
    keys = [(0.0, BASE), (0.14, back), (0.23, cast, "in"), (0.34, cast), (0.42, haul0), (0.52, haul1), (0.6, haul0),
            (T, BASE)]
    return clip("cast_tether", T, keys, contact=0.23)


def cast_well():
    """The Umbral Well (0.95): the staff lifted and driven down upright before the body, the knees taking it; the free hand
    reaches out over the ground and drags down; then the body rises."""
    T = 0.95
    lift = B(body(hips=(0, 0, 0.03), Spine=(-3, 0, 0), Head=(4, 0, 0)), arm("R", 64, 70, 0.04, 0.1), staff(2, -3))
    plant = B(body(hips=(0, 0.06, -0.15), Hips=(8, 0, 0), Spine=(12, 0, 0), Chest=(6, 0, 0), Head=(-16, 0, 0)),
              arm("R", 40, 8, 0.0, -0.02), staff(2, -3), {})
    reach = put(plant, arm("L", 70, 6, 0.12, -0.04), {"wristL.p": -20.0})
    drag = put(plant, arm("L", 20, 20, 0.16, 0.0), {"wristL.p": 16.0})
    keys = [(0.0, BASE), (0.22, lift), (0.32, plant, "in"), (0.48, reach), (0.75, drag), (T, BASE)]
    return clip("cast_well", T, keys, lag=dict(UP_LAG, **BODY_LAG), contact=0.32, butt_ground=True)


def cast_familiar():
    """The Bound Shade (0.85): the lantern drawn into the chest, the body curling round it, then held out and up as the
    wisp leaves it, the head and chest following it away."""
    T = 0.85
    gather = B(body(hips=(0, 0.0, -0.03), Spine=(8, 0, 0), Chest=(8, 0, 0), UpperChest=(4, 0, 0), Head=(-14, 0, 0)),
               arm("L", 34, 100, -0.18, 0.08), {"wristL.p": 10.0})
    out = B(body(Spine=(-4, 0, 6), Chest=(-6, 0, 8), Head=(22, 0, 14)), arm("L", 118, 4, 0.08), {"wristL.p": -24.0})
    keys = [(0.0, BASE), (0.22, gather), (0.4, out, "out"), (0.6, add(out, body(Head=(3, 0, 4)))), (T, BASE)]
    return clip("cast_familiar", T, keys)


def greet():
    """Hello, not a spell (0.9): a slow nod from the shoulders and the lantern hand lifted."""
    T = 0.9
    lifted = B(arm("L", 54, 66, 0.16), {"wristL.p": -10.0}, body(Head=(0, 0, 6)))
    nod = add(lifted, body(Head=(16, 0, 0), Neck=(6, 0, 0), UpperChest=(4, 0, 0), Chest=(2, 0, 0)))
    keys = [(0.0, BASE), (0.28, lifted), (0.36, nod), (0.62, lifted), (T, BASE)]
    return clip("greet", T, keys)


def reach():
    """The free hand reaches out to the thing, the body leaning after it, and back (0.7)."""
    T = 0.7
    out = B(body(hips=(0, 0.02, -0.03), Spine=(7, 0, 0), Chest=(6, 0, 4), Head=(8, 0, 0)), arm("L", 72, 8, 0.06),
            {"wristL.p": -16.0})
    keys = [(0.0, BASE), (0.25, out, "out"), (0.42, out), (T, BASE)]
    return clip("reach", T, keys)


# ---------------------------------------------------------------------------------------------------------------------
# blows taken, and the end
# ---------------------------------------------------------------------------------------------------------------------
def hit_clip(name, d, heavy):
    """A blow from `d` (f, b, l, r): the body snaps away from it and comes back past rest (the runtime adds its own spring
    kick); a heavy one is the whole body: a stagger step away from the blow and back."""
    pitch = {"f": -1.0, "b": 1.0, "l": 0.0, "r": 0.0}[d]
    lean = {"f": 0.0, "b": 0.0, "l": -1.0, "r": 1.0}[d]
    k = 1.8 if heavy else 1.0
    jolt = B(body(hips=(0.02 * lean * k, 0.03 * pitch * k, -0.03 * k), Hips=(4 * pitch * k, 3 * lean * k, 0),
                  Spine=(6 * pitch * k, 5 * lean * k, 4 * lean * k), Chest=(8 * pitch * k, 6 * lean * k, 6 * lean * k),
                  UpperChest=(4 * pitch * k, 3 * lean * k, 0), Head=(10 * pitch * k, 8 * lean * k, -10 * lean * k)),
             arm("L", 18 - 10 * pitch, 40, 0.16 + 0.06 * abs(lean)), arm("R", 22 - 8 * pitch, 66, 0.1),
             staff(14 - 14 * pitch, -3 + 14 * lean))
    back = add(BASE, sc(add(jolt, sc(BASE, -1.0)), -0.25))
    if not heavy:
        keys = [(0.0, BASE), (0.06, jolt, "out"), (0.2, mix(BASE, jolt, 0.45)), (0.32, back), (0.45, BASE)]
        return clip(name, 0.45, keys, lag={"Head": 9.0, "Neck": 10.0, "armL": 8.0, "armR": 9.0, "staffA": 7.0})
    # the stagger: the foot on the far side from the blow steps away and comes back under him
    fd = {"f": (0.0, -0.24), "b": (0.0, 0.22), "l": (-0.16, 0.0), "r": (0.16, 0.0)}[d]
    foot = "R" if d in ("f", "l") else "L"
    step = legs((fd[0] if foot == "L" else -fd[0], fd[1], 0, 0), (0, 0, 0, 0)) if foot == "L" else \
        legs((0, 0, 0, 0), (-fd[0], fd[1], 0, 0))
    lift = legs((0, 0, 0.08, -10), (0, 0, 0, 0)) if foot == "L" else legs((0, 0, 0, 0), (0, 0, 0.08, -10))
    stag = add(jolt, step, body(hips=(0.4 * fd[0], 0.4 * fd[1], -0.08)))
    keys = [(0.0, BASE), (0.07, add(jolt, sc(lift, 0.6)), "out"), (0.2, add(stag, sc(lift, 0.3))), (0.32, stag), (0.4, stag),
            (0.5, add(mix(stag, BASE, 0.5), sc(lift, 0.8))), (0.66, add(BASE, body(hips=(0, 0, -0.03)))), (0.9, BASE)]
    return clip(name, 0.9, keys, lag={"Head": 7.0, "Neck": 8.0, "armL": 7.0, "armR": 8.0, "staffA": 6.0})


def death():
    """The end (2.2): the blow, a stagger, the knees buckle onto the ground, he slumps and topples forward onto his face,
    the staff falling flat beside him, the lantern on its side."""
    T = 2.2
    jolt = B(body(hips=(0, -0.05, -0.04), Hips=(-6, 0, -4), Spine=(-8, 0, -4), Chest=(-10, 0, -6), Head=(-10, 0, 8)),
             arm("L", 20, 40, 0.24), arm("R", 30, 60, 0.18), staff(-10, -20))
    sway = B(body(hips=(0.02, -0.04, -0.1), Hips=(6, 4, 0), Spine=(6, 4, 0), Chest=(6, 2, 0), Head=(14, 6, 0)),
             arm("L", 6, 20, 0.14), arm("R", 10, 50, 0.12), staff(20, -30), legs((0, 0.04, 0, 0), (0, -0.12, 0, -8)))
    knees = B(body(hips=(0, -0.06, -0.5), Hips=(10, 0, 0), Spine=(14, 0, 0), Chest=(12, 0, 0), UpperChest=(4, 0, 0),
                   Neck=(6, 0, 0), Head=(16, 0, 0)),
              legs((0.04, -0.42, 0.02, -70), (0.05, -0.44, 0.02, -70)),
              arm("L", 0, 10, 0.12), arm("R", 4, 30, 0.12), staff(40, -40))
    tip = put(knees, body(hips=(0, 0.18, -0.12), Hips=(40, 0, 0), Spine=(14, 0, 0), Chest=(10, 0, 0), Head=(6, 0, 20)),
              {"handL.rw": 0.8, "handL.o": 0.24, "handL.f": 0.55, "handL.u": 0.1, "handR.rw": 0.6, "handR.o": 0.3,
               "handR.f": 0.5, "handR.u": 0.15}, staff(80, -40))
    flat = B(body(hips=(0, 0.42, -0.74), Hips=(86, 0, 0), Spine=(2, 0, 0), Chest=(-2, 0, 0), UpperChest=(-4, 0, 0),
                  Neck=(-8, 0, 0), Head=(-16, 0, 62)),
             legs((0.08, -0.32, 0.02, -80), (0.12, -0.36, 0.02, -78)),
             {"handL.rw": 1.0, "handL.o": 0.34, "handL.f": 1.0, "handL.u": 0.05, "handR.rw": 1.0, "handR.o": 0.36,
              "handR.f": 0.92, "handR.u": 0.06, "lant.x": 0.94, "lant.y": -0.2}, staff(92, -26), {"handL": -0.3})
    settle = add(flat, body(hips=(0, 0, 0.012), Head=(0, 0, -3)), {"handR.f": 0.02})
    keys = [(0.0, BASE), (0.12, jolt, "out"), (0.4, sway), (0.8, knees, "in"), (0.98, add(knees, body(hips=(0, 0, 0.02)))),
            (1.3, tip, "in"), (1.52, flat, "in"), (1.7, settle), (T, flat)]
    return L.Clip("death", frames(T), keys, lag={"Head": 6.0, "Neck": 7.0, "armL": 7.0, "armR": 7.0, "staffA": 5.0},
                  meta={"loop": False, "pendulum": False, "butt_ground": True})


# ---------------------------------------------------------------------------------------------------------------------
# idle acts (wanderer_idles.gd order), the tired idle
# ---------------------------------------------------------------------------------------------------------------------
def act(name, T, keys, **kw):
    return clip(name, T, [(0.0, BASE)] + keys + [(T, BASE)],
                lag={"Head": 3.5, "Neck": 4.0, "armL": 4.0, "armR": 4.5, "staffA": 4.0}, **kw)


def idle_acts():
    out = []
    look_l = B(body(Head=(2, 0, 38), Neck=(0, 0, 12), UpperChest=(0, 0, 6), Chest=(0, 0, 3)))
    look_r = B(body(Head=(4, 0, -34), Neck=(0, 0, -12), UpperChest=(0, 0, -5), Chest=(0, 0, -2)))
    out.append(act("idle_look", 3.8, [(0.9, look_l), (1.6, look_l), (2.5, look_r), (3.1, look_r)]))
    lift = B(body(Spine=(3, 0, 0), Chest=(2, 0, 0), Head=(8, 0, 0)), arm("L", 82, 50, 0.04, 0.04), {"wristL.p": -18.0})
    out.append(act("idle_lantern", 3.4, [(0.8, lift), (1.3, add(lift, body(Head=(3, 0, -6)))),
                                         (2.2, add(lift, body(Head=(2, 0, 8)))), (2.6, mix(lift, BASE, 0.4))]))
    lean = B(body(hips=(-0.03, 0.0, -0.02), Hips=(0, -3, 0), Spine=(2, -4, 0), Chest=(1, -3, 0), Head=(2, 3, 0)),
             arm("R", 26, 74, 0.12, 0.14), staff(-8, -50), {})
    out.append(act("idle_staff", 4.4, [(1.0, lean), (2.0, add(lean, body(Chest=(-1.5, 0, 0)))), (3.3, lean)]))
    glance = B(body(Head=(4, 0, 62), Neck=(0, 0, 22), UpperChest=(0, 0, 12), Chest=(0, 0, 8), Spine=(0, 0, 4)),
               arm("L", 10, 18, 0.12))
    out.append(act("idle_glance", 2.6, [(0.55, glance), (1.4, glance)]))
    warm = B(body(hips=(0, 0.02, -0.03), Spine=(5, 0, 0), Chest=(4, 0, 0), Head=(10, 0, 0)), arm("L", 56, 34, 0.0, 0.0),
             {"wristL.p": -20.0}, arm("R", 40, 72, 0.1), staff(30, 20))
    rub = add(warm, {"armL.o": -0.04, "armR.o": -0.02, "armL.u": 0.01})
    out.append(act("idle_warm", 4.6, [(0.9, warm), (1.4, rub), (1.8, warm), (2.2, rub), (2.6, warm), (3.0, rub),
                                      (3.7, warm)]))
    hunch = B(body(Spine=(4, 0, 0), Chest=(5, 0, 0), UpperChest=(4, 0, 0), Neck=(6, 0, 0), Head=(6, 0, 0),
                   LeftShoulder=(3, 6, 0), RightShoulder=(3, 6, 0)),
              arm("L", 20, 70, -0.08, 0.06), arm("R", 18, 80, 0.0, 0.04))

    def shiver(t, f):
        k = env(t, 0.5, 0.9, 3.4, 4.0)
        f["Chest.l"] = f.get("Chest.l", 0.0) + 0.9 * k * s(PI2 * 9.0 * t)
        f["Head.t"] = f.get("Head.t", 0.0) + 0.8 * k * s(PI2 * 11.0 * t + 1.0)
        f["armL.u"] = f.get("armL.u", 0.0) + 0.002 * k * s(PI2 * 10.0 * t)
    out.append(clip("idle_shiver", 4.2, [(0.0, BASE), (0.7, hunch), (3.4, hunch), (4.2, BASE)], post=shiver,
                    lag={"Head": 4.0, "armL": 5.0, "armR": 5.0, "staffA": 4.0}))
    shrug = B(body(LeftShoulder=(0, 10, 0), RightShoulder=(0, 10, 0), Head=(-4, 0, 0)))

    def shake(t, f):
        k = env(t, 0.5, 0.7, 1.6, 2.0)
        f["Chest.l"] = f.get("Chest.l", 0.0) + 6.0 * k * s(PI2 * 4.5 * t)
        f["Spine.l"] = f.get("Spine.l", 0.0) + 3.0 * k * s(PI2 * 4.5 * t - 0.6)
        f["Head.t"] = f.get("Head.t", 0.0) + 14.0 * k * s(PI2 * 4.5 * t + 0.8)
    out.append(clip("idle_shake", 3.0, [(0.0, BASE), (0.4, shrug), (0.6, BASE), (3.0, BASE)], post=shake,
                    lag={"Head": 6.0, "armL": 6.0, "armR": 6.0, "staffA": 5.0}))
    out.append(breath_clip("idle_breath", 4.0, False))
    land = B(body(Head=(-12, 0, 18), Neck=(-4, 0, 6), UpperChest=(-3, 0, 6), Chest=(-2, 0, 3)), arm("R", 30, 70, 0.08, 0.06),
             staff(14, 10))
    out.append(act("idle_landmark", 4.0, [(1.0, land), (3.0, add(land, body(Head=(2, 0, -3))))]))
    reach = B(body(hips=(0, 0, 0.01), Spine=(-6, 0, 0), Chest=(-8, 0, 0), UpperChest=(-4, 0, 0), Head=(16, 0, 0)),
              arm("R", 168, 4, 0.06), staff(-4, -4), arm("L", 150, 20, 0.12), {"wristL.p": -20.0},
              {})
    out.append(act("idle_stretch", 3.4, [(1.1, reach), (1.7, add(reach, body(Spine=(-2, 3, 0)))), (2.4, mix(reach, BASE, 0.4))]))
    return out


def breath_clip(name, T, loop):
    """Hands to the knees, the chest working: the act after a sprint (one-shot in and out) or the tired idle (a loop)."""
    bent = B(body(hips=(0, -0.06, -0.12), Hips=(28, 0, 0), Spine=(16, 0, 0), Chest=(10, 0, 0), UpperChest=(4, 0, 0),
                  Neck=(-6, 0, 0), Head=(-18, 0, 0)), {},
             {"handL.rw": 0.9, "handL.o": 0.12, "handL.f": 0.24, "handL.u": 0.56, "handR.rw": 0.9, "handR.o": 0.14,
              "handR.f": 0.24, "handR.u": 0.56}, staff(24, -40))

    def heave(t, f):
        k = 1.0 if loop else env(t, 0.5, 0.9, T - 0.9, T - 0.4)
        b = s(PI2 * t / 0.62)
        f["Chest.p"] = f.get("Chest.p", 0.0) - 2.4 * k * b
        f["UpperChest.p"] = f.get("UpperChest.p", 0.0) - 1.6 * k * b
        f["LeftShoulder.l"] = f.get("LeftShoulder.l", 0.0) + 2.0 * k * b
        f["RightShoulder.l"] = f.get("RightShoulder.l", 0.0) + 2.0 * k * b
        f["hips.u"] = f.get("hips.u", 0.0) + 0.004 * k * b
    if loop:
        return clip(name, frames(0.62 * 4), [(0.0, bent)], loop=True, post=heave,
                    lag={"Head": 4.0, "armL": 5.0, "armR": 5.0, "staffA": 4.0})
    return clip(name, T, [(0.0, BASE), (0.7, bent), (T - 0.6, bent), (T, BASE)], post=heave,
                lag={"Head": 4.0, "armL": 5.0, "armR": 5.0, "staffA": 4.0})


# ---------------------------------------------------------------------------------------------------------------------
# overlays (looped poses the runtime weights by the rig's own 0..1)
# ---------------------------------------------------------------------------------------------------------------------
LEDGE = (0.36, 2.0)                       # the ledge's lip from the root while hanging (Player.WALL_GAP, HANG_DROP)


def hang_pose(dl=0.0, dr=0.0, sway=0.0, lift=0.0):
    """Hanging by both hands (the staff's fist hooked over the lip, the staff hanging down the wall), the legs loose."""
    return B(body(hips=(0.01 * sway, 0.02, 0.05 + lift), Spine=(-2, 2 * sway, 0), Chest=(-3, 0, 0), Head=(-10, 0, 0),
                  LeftShoulder=(0, 14, 0), RightShoulder=(0, 14, 0)),
             {"handL.rw": 1.0, "handL.o": 0.24 + dl, "handL.f": LEDGE[0], "handL.u": LEDGE[1],
              "handR.rw": 1.0, "handR.o": 0.24 + dr, "handR.f": LEDGE[0], "handR.u": LEDGE[1]},
             staff(172, -10), legs((0.0, 0.12 + 0.02 * sway, 0.06, -34), (0.01, 0.06 - 0.02 * sway, 0.1, -30)))


def overlays():
    out = []
    out.append(clip("hang_idle", 2.4, [(0.0, hang_pose(0, 0, -1.0)), (1.2, hang_pose(0, 0, 1.0))], loop=True, air=True))
    for side, sx in (("l", 1.0), ("r", -1.0)):
        # hand over hand: the leading hand reaches along the lip, the trailing hand follows, the body swinging under
        lead = (0.2, -0.1) if sx > 0 else (-0.1, 0.2)
        k0 = hang_pose(0.0, 0.0, 0.0)
        k1 = hang_pose(lead[0], lead[1], -sx, 0.02)
        k2 = hang_pose(lead[0] * 0.5 - 0.05 * sx, lead[1] * 0.5 + 0.05 * sx, sx, 0.0)
        out.append(clip("hang_shimmy_" + side, 0.9, [(0.0, k0), (0.3, k1), (0.6, k2)], loop=True, air=True))
    steep = B(body(hips=(0, -0.06, -0.24), Hips=(8, 0, 10), Spine=(-4, 0, -6), Chest=(-4, 0, -6), Head=(6, 0, -6)),
              legs((0.04, 0.24, 0.0, 10), (0.06, -0.2, 0.0, -6)), arm("L", 40, 30, 0.42, 0.06), {"wristL.p": -20.0},
              arm("R", -20, 40, 0.3), staff(110, -150))
    out.append(clip("steep_slide", 1.2, [(0.0, steep), (0.6, add(steep, body(hips=(0.01, 0, 0.01), Chest=(-1, 1, 0)),
                                                                  {"armL.u": 0.02}))], loop=True))
    slide = B(body(hips=(0, -0.12, -0.46), Hips=(-14, 0, 0), Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(8, 0, 0)),
              legs((0.02, 0.58, 0.02, 26), (0.06, -0.12, 0.12, -60)), arm("L", -20, 30, 0.34),
              {"handL.rw": 0.5, "handL.o": 0.34, "handL.f": -0.12, "handL.u": 0.12}, arm("R", 50, 60, 0.12), staff(60, 10))
    out.append(clip("slide_crouch", 1.0, [(0.0, slide), (0.5, add(slide, body(Chest=(-1, 0, 0)), {"armR.u": 0.01}))],
                    loop=True))
    beam = B(body(hips=(0, 0, -0.04), Spine=(2, 0, 0), Head=(10, 0, 0)), arm("L", 14, 10, 0.44, 0.18),
             {"wristL.p": -10.0}, arm("R", 18, 12, 0.42, 0.16), staff(88, -96),
             legs((-0.125, 0.12, 0, 0), (-0.125, -0.12, 0, 0)))

    def wobble(t, f):
        a = s(PI2 * t / 3.0)
        b2 = s(PI2 * 2.0 * t / 3.0 + 1.0)
        f["hips.x"] = f.get("hips.x", 0.0) + 0.018 * a
        f["Spine.l"] = f.get("Spine.l", 0.0) - 3.0 * a
        f["armL.u"] = f.get("armL.u", 0.0) - 0.05 * a + 0.01 * b2
        f["armR.u"] = f.get("armR.u", 0.0) + 0.05 * a
        f["staffA.p"] = f.get("staffA.p", 0.0) + 3.0 * a
    out.append(clip("beam_idle", 3.0, [(0.0, beam)], loop=True, post=wobble))
    glide = B(body(hips=(0, 0.0, 0.04), Hips=(30, 0, 0), Spine=(8, 0, 0), Chest=(-2, 0, 0), UpperChest=(-6, 0, 0),
                   Neck=(-10, 0, 0), Head=(-22, 0, 0), LeftShoulder=(0, 6, 0), RightShoulder=(0, 6, 0)),
              legs((0.02, -0.34, 0.32, -50), (0.04, -0.4, 0.28, -54)),
              arm("L", 10, 8, 0.56, 0.12), {"wristL.p": -20.0}, arm("R", 12, 8, 0.56, 0.12), staff(98, -104))

    def flutter(t, f):
        a = s(PI2 * t / 1.6)
        f["armL.u"] = f.get("armL.u", 0.0) + 0.02 * a
        f["armR.u"] = f.get("armR.u", 0.0) + 0.02 * s(PI2 * t / 1.6 + 0.5)
        f["Hips.l"] = f.get("Hips.l", 0.0) + 2.0 * a
        f["Spine.l"] = f.get("Spine.l", 0.0) - 1.5 * a
    out.append(clip("glide", 1.6, [(0.0, glide)], loop=True, post=flutter, air=True))
    return out


# ---------------------------------------------------------------------------------------------------------------------
# the seat: in the saddle (the pelvis kept at its standing height, as the horse places the rider), loops sampled at the
# horse's own phase (0 = its left hind down), and the climb on
# ---------------------------------------------------------------------------------------------------------------------
STIR = (0.2, 0.08, 0.53)                  # the stirrups from the ankles' rest (out, forward, up): a palfrey's

SEAT = B(body(hips=(0, -0.02, 0.018), Hips=(-4, 0, 0), Spine=(2, 0, 0), Chest=(2, 0, 0), Head=(-2, 0, 0)),
         legs((STIR[0], STIR[1], STIR[2], 6), (STIR[0], STIR[1] + 0.02, STIR[2], 6)),
         {"footL.k": 0.5, "footR.k": 0.5},
         arm("L", 26, 64, 0.0, 0.0), {"wristL.p": 10.0}, arm("R", 20, 66, 0.08), staff(16, -6))


def ride_clip(name, gait):
    T = 1.0

    def post(t, f):
        ph = (t / T) % 1.0
        g = f.get
        if gait == "idle":
            b = s(PI2 * t / T)
            f["Chest.p"] = g("Chest.p", 0.0) - 0.8 * b
            f["armL.u"] = g("armL.u", 0.0) + 0.004 * b
            return
        if gait == "walk":                # the seat follows the back: forward and back twice, a side roll once
            f["hips.f"] = g("hips.f", 0.0) + 0.014 * s(2 * PI2 * ph)
            f["Hips.p"] = g("Hips.p", 0.0) + 3.0 * s(2 * PI2 * ph + 0.5)
            f["Hips.l"] = g("Hips.l", 0.0) + 2.0 * s(PI2 * ph)
            f["Spine.p"] = g("Spine.p", 0.0) - 1.5 * s(2 * PI2 * ph + 0.5)
            f["Head.p"] = g("Head.p", 0.0) - 1.0 * s(2 * PI2 * ph + 0.7)
        elif gait == "trot":              # posting: up out of the saddle on one diagonal, down on the other
            r = 0.5 - 0.5 * c(PI2 * (ph - 0.25) + math.pi)
            f["hips.u"] = g("hips.u", 0.0) + 0.06 * r
            f["hips.f"] = g("hips.f", 0.0) + 0.04 * r
            f["Spine.p"] = g("Spine.p", 0.0) + 6.0 + 2.0 * r
            f["Chest.p"] = g("Chest.p", 0.0) + 3.0
            f["armL.u"] = g("armL.u", 0.0) - 0.03 * r
            f["armR.u"] = g("armR.u", 0.0) - 0.03 * r
        elif gait == "canter":            # the rolling seat: the hips sweep with the stride, the shoulders still
            f["hips.f"] = g("hips.f", 0.0) + 0.03 * s(PI2 * ph)
            f["Hips.p"] = g("Hips.p", 0.0) + 7.0 * s(PI2 * ph + 0.4)
            f["Spine.p"] = g("Spine.p", 0.0) + 4.0 - 5.0 * s(PI2 * ph + 0.4)
            f["Chest.p"] = g("Chest.p", 0.0) + 2.0 - 2.0 * s(PI2 * ph + 0.6)
        else:                             # the gallop: up off the seat over the stirrups, low over the neck
            f["hips.u"] = g("hips.u", 0.0) + 0.08 + 0.015 * s(PI2 * ph)
            f["hips.f"] = g("hips.f", 0.0) + 0.06
            f["Hips.p"] = g("Hips.p", 0.0) + 24.0
            f["Spine.p"] = g("Spine.p", 0.0) + 10.0 + 2.0 * s(PI2 * ph + 0.3)
            f["Chest.p"] = g("Chest.p", 0.0) + 6.0
            f["Head.p"] = g("Head.p", 0.0) - 28.0
            f["armL.f"] = g("armL.f", 0.0) + 0.12 + 0.03 * s(PI2 * ph + 1.0)
            f["armR.f"] = g("armR.f", 0.0) + 0.1
            f["staffA.p"] = g("staffA.p", 0.0) + 34.0
    return clip(name, T, [(0.0, SEAT)], loop=True, post=post,
                lag={"Head": 5.0, "Neck": 6.0, "armL": 6.0, "armR": 6.0, "staffA": 5.0})


def mount_clip():
    """Getting on from the near side (`mount` 0..1 samples it; getting down runs it backwards): a step to the stirrup, the
    left foot up into it with the hands on the saddle, a spring up, the right leg swept up and back over the rump and down
    into the far stirrup, sitting up into the saddle."""
    T = 1.15
    step = B(body(hips=(0, 0.0, -0.04), Hips=(4, 0, -10), Spine=(6, 0, -8), Head=(0, 0, -10)),
             legs((0.0, 0.1, 0.34, 0), (0, -0.04, 0, -10)),
             {"handR.rw": 0.8, "handR.o": 0.32, "handR.f": 0.1, "handR.u": 1.15, "handL.rw": 0.8, "handL.o": -0.18,
              "handL.f": 0.3, "handL.u": 1.2}, staff(10, -10))
    spring = B(body(hips=(0, 0.04, -0.02), Hips=(14, 0, -14), Spine=(18, 4, -8), Chest=(10, 0, 0), Head=(-12, 0, -8)),
               legs((0.0, 0.02, 0.02, 0), (0.0, -0.1, -0.06, -40)),
               {"handR.rw": 1.0, "handR.o": 0.4, "handR.f": 0.12, "handR.u": 0.62, "handL.rw": 1.0, "handL.o": -0.24,
                "handL.f": 0.32, "handL.u": 0.66}, staff(30, -20))
    over = B(body(hips=(0, 0.06, -0.06), Hips=(30, 0, -10), Spine=(22, 0, 0), Chest=(10, 0, 0), Head=(-20, 0, 0)),
             legs((STIR[0] - 0.02, STIR[1], STIR[2] - 0.16, 4), (0.06, -0.64, 0.42, -30)),
             {"handR.rw": 1.0, "handR.o": 0.2, "handR.f": 0.3, "handR.u": 0.5, "handL.rw": 1.0, "handL.o": 0.0,
              "handL.f": 0.34, "handL.u": 0.5}, staff(40, -20))
    swing = add(over, legs((0, 0, 0, 0), (STIR[0] - 0.06, 0.64 + STIR[1], STIR[2] - 0.16 - 0.42 + 0.1, 30)),
                body(Hips=(-16, 0, 6), Spine=(-10, 0, 0)))
    keys = [(0.0, BASE), (0.18, step), (0.36, spring, "out"), (0.62, over), (0.84, swing), (T, SEAT)]
    return clip("mount_l", T, keys, lag={"Head": 6.0, "armL": 6.0, "armR": 6.0, "staffA": 5.0}, air=True)


# ---------------------------------------------------------------------------------------------------------------------
# traversal moves (stretched over the move's gameplay length; the Player carries the body along its path)
# ---------------------------------------------------------------------------------------------------------------------
def roll_clip():
    """The forward roll (Player.ROLL_TIME): a low dive, tucked over the right shoulder, the body going round on the ground
    (the legs and the staff carried round with the hips), up onto the feet with the momentum still in them."""
    T = 0.55
    from mathutils import Matrix, Vector

    def turn(u):                          # the body's pitch through the roll (degrees, + forward)
        return 360.0 * mj((u - 0.1) / 0.7)

    def height(u):                        # the pelvis' height
        return 0.95 - 0.5 * sm(u / 0.22) + 0.42 * sm((u - 0.7) / 0.3)

    def post(t, f):
        u = t / T
        th = turn(u)
        hz = height(u)
        tuck = env(u, 0.05, 0.25, 0.72, 0.95)
        f["Hips.p"] = f.get("Hips.p", 0.0) + th
        f["hips.u"] = f.get("hips.u", 0.0) + (hz - 0.95)
        f["Spine.p"] = f.get("Spine.p", 0.0) + 22.0 * tuck
        f["Chest.p"] = f.get("Chest.p", 0.0) + 18.0 * tuck
        f["Neck.p"] = f.get("Neck.p", 0.0) + 14.0 * tuck
        f["Head.p"] = f.get("Head.p", 0.0) + 20.0 * tuck
        f["Spine.l"] = f.get("Spine.l", 0.0) - 10.0 * tuck            # over the right shoulder
        R = Matrix.Rotation(math.radians(th), 3, "X")
        hp = Vector((0.0, 0.0, hz))
        for k, sx in (("L", 1.0), ("R", -1.0)):
            # the feet drawn in under the seat in the hips' frame, carried round with it
            loc = Vector((sx * 0.11, -(0.16 + 0.08 * (1.0 if k == "L" else 0.0)) * tuck, -0.86 + 0.44 * tuck))
            w = hp + R @ loc
            stand = Vector((sx * 0.125, 0.02, 0.08))
            push = Vector((0.0, 6.0 * min(t, 0.07), 0.0))        # the push-off foot stays on the ground as he dives
            on = 1.0 - tuck
            if u < 0.5:
                w = w.lerp(stand + push, on * (1.0 - sm(u / 0.1)))
            else:
                w = w.lerp(stand + Vector((0.0, -0.08 if k == "L" else 0.06, 0.0)), on)
            f["foot%s.o" % k] = sx * w.x - 0.1
            f["foot%s.f" % k] = -w.y - 0.02
            f["foot%s.u" % k] = max(w.z - 0.08, -0.05)
            f["foot%s.p" % k] = -30.0 * tuck
        f.update(arm("L", 40 + 40 * tuck, 60 + 40 * tuck, -0.04 * tuck + 0.12 * (1 - tuck)))
        f.update(arm("R", 36 + 40 * tuck, 70 + 30 * tuck, 0.0 + 0.06 * (1 - tuck)))
        f.update(staff((th + 12.0 + 180.0) % 360.0 - 180.0, -6.0))       # one direction, never a turn back round
    # up out of the roll into the run's stance (the left foot down), so a roll that keeps going hands to the run in step;
    # the runtime eases to the idle instead when he has stopped
    from .wanderer_anim import cycle, into_cycle
    post2 = into_cycle(post, cycle("run"), 0.12, T, 0.14)
    return clip("move_roll", T, [(0.0, BASE)], post=post2, lag={"Head": 9.0, "armL": 10.0, "armR": 10.0}, air=True,
                phase_out=0.12)


def hop_clip():
    """The backstep (Player.HOP_TIME): a quick crouch, both feet up off the ground as he springs back, the body forward over
    it, the staff kept up before him, down on bent knees."""
    T = 0.36
    crouch = B(body(hips=(0, 0.02, -0.08), Hips=(8, 0, 0), Spine=(6, 0, 0), Head=(-6, 0, 0)), arm("R", 40, 60, 0.12),
               staff(40, 30), arm("L", 20, 40, 0.16))
    air = B(body(hips=(0, 0.04, 0.02), Hips=(10, 0, 0), Spine=(8, 0, 0), Head=(-8, 0, 0)),
            legs((0.02, 0.12, 0.14, -18), (0.03, 0.04, 0.12, -22)), arm("R", 46, 60, 0.12), staff(50, 30),
            arm("L", 34, 40, 0.24))
    down = B(body(hips=(0, 0.02, -0.09), Hips=(8, 0, 0), Spine=(6, 0, 0), Head=(-6, 0, 0)), arm("R", 34, 62, 0.1),
             staff(30, 16), arm("L", 16, 30, 0.14))
    keys = [(0.0, BASE), (0.06, crouch, "out"), (0.18, air), (0.29, down, "in"), (T, mix(down, BASE, 0.5))]
    return clip("move_hop", T, keys, air=True)


def vault_clip(name, sx):
    """The vault (0.3..0.55 s, stretched): the knees drawn up and swung to one side over the top, the body leaning the
    other way, the lantern arm out for balance, down onto the leading foot."""
    T = 0.45
    tuck = B(body(hips=(0.03 * -sx, 0.02, 0.04), Hips=(8, -10 * sx, 10 * sx), Spine=(6, -6 * sx, 0), Head=(-6, 6 * sx, 0)),
             legs((0.08 * sx + 0.08, 0.16, 0.42, -20), (0.08 * sx + 0.08, 0.06, 0.36, -24)),
             arm("L", 50, 30, 0.4), {"wristL.p": -16.0}, arm("R", 40, 50, 0.26), staff(60, -40))
    reach = B(body(hips=(0, 0.02, 0.0), Hips=(4, 0, 4 * sx), Spine=(2, 0, 0)),
              legs((0.04, 0.2, 0.12, 8), (0.04, -0.12, 0.26, -30)), arm("L", 34, 30, 0.3), arm("R", 30, 56, 0.16),
              staff(30, -10))
    keys = [(0.0, BASE), (0.1, mix(BASE, tuck, 0.6)), (0.22, tuck), (0.36, reach), (T, BASE)]
    return clip(name, T, keys, lag={"Head": 8.0, "armL": 8.0, "armR": 8.0, "staffA": 7.0}, air=True)


def climb_clip():
    """Up from the hang onto the ledge (Player.CLIMB_TIME; the Player lifts him 2 m, then carries him over): the hands hold
    the lip while the body is pulled up past them, the elbows go over and press, a knee comes up onto the top, then the
    other foot, and he stands."""
    T = 0.62
    lip = (0.36, 2.0)

    def root(u):
        up = sm(u / 0.62)
        fw = sm((u - 0.38) / 0.62)
        return 2.03 * up, 0.6 * fw

    def post(t, f):
        u = t / T
        ru, rf = root(u)
        hold = 1.0 - sm((u - 0.62) / 0.2)
        for k in ("L", "R"):
            f["hand%s.rw" % k] = hold
            f["hand%s.o" % k] = 0.24 - 0.06 * sm(u / 0.5)
            f["hand%s.f" % k] = lip[0] + 0.06 - rf
            f["hand%s.u" % k] = lip[1] - ru
        # the knee up onto the lip, then the other foot; both end where they stand on the top
        a = sm((u - 0.3) / 0.25)
        b2 = sm((u - 0.52) / 0.3)
        f["footL.f"] = f.get("footL.f", 0.0) + 0.14 * (1 - a) + (lip[0] + 0.1 - rf) * a * (1 - b2)
        f["footL.u"] = f.get("footL.u", 0.0) + (0.04 + (lip[1] - ru + 0.02) * a) * (1 - b2) + 0.0
        f["footL.p"] = f.get("footL.p", 0.0) - 30.0 * (1 - a) - 20.0 * a * (1 - b2)
        c2 = sm((u - 0.55) / 0.35)
        f["footR.f"] = f.get("footR.f", 0.0) + 0.08 * (1 - c2) + 0.0
        f["footR.u"] = f.get("footR.u", 0.0) + 0.08 * (1 - c2) + 0.22 * env(u, 0.55, 0.72, 0.78, 0.92)
        f["footR.p"] = f.get("footR.p", 0.0) - 34.0 * (1 - c2)
        press = env(u, 0.3, 0.5, 0.6, 0.8)
        f["Spine.p"] = f.get("Spine.p", 0.0) + 22.0 * press
        f["Chest.p"] = f.get("Chest.p", 0.0) + 14.0 * press
        f["Head.p"] = f.get("Head.p", 0.0) - 10.0 * (1 - press) + 8.0 * press
        f["hips.u"] = f.get("hips.u", 0.0) + 0.05 * (1 - sm(u / 0.4)) - 0.12 * env(u, 0.45, 0.62, 0.7, 1.0)
        f.update(staff(172.0 * (1 - sm((u - 0.6) / 0.3)) + 7.0 * sm((u - 0.6) / 0.3), -6.0))
    return clip("move_climb", T, [(0.0, BASE)], post=post, lag={"Head": 8.0, "armL": 9.0, "armR": 9.0, "staffA": 7.0}, air=True)


def mantle_clip():
    """A low ledge (Player.MANTLE_TIME x 1.5): the lantern hand pressed on the top, the left knee up onto it, the body
    hoisted over, standing."""
    T = 0.36
    press = B(body(hips=(0, 0.04, -0.06), Hips=(16, 0, 0), Spine=(14, 0, 0), Head=(-10, 0, 0)),
              {"handL.rw": 0.9, "handL.o": 0.16, "handL.f": 0.36, "handL.u": 0.5},
              legs((0.0, 0.22, 0.36, -10), (0.0, -0.08, 0.0, -24)), arm("R", 30, 60, 0.12), staff(30, -10))
    up = B(body(hips=(0, 0.04, -0.03), Hips=(8, 0, 0), Spine=(6, 0, 0)),
           {"handL.rw": 0.5, "handL.o": 0.16, "handL.f": 0.3, "handL.u": 0.1},
           legs((0.0, 0.08, 0.04, 0), (0.0, -0.1, 0.18, -30)), arm("R", 24, 60, 0.1), staff(16, -6))
    keys = [(0.0, BASE), (0.12, press), (0.26, up), (T, BASE)]
    return clip("move_mantle", T, keys, lag={"Head": 8.0, "armL": 8.0, "armR": 8.0, "staffA": 7.0}, air=True)


def wallkick_clip():
    """Off the wall behind (0.42): the right foot driving against it, the body thrown forward and up, the arms swung up,
    into the rise."""
    T = 0.42
    kick = B(body(hips=(0, 0.04, 0.02), Hips=(14, 0, 0), Spine=(8, 0, 0), Head=(-10, 0, 0)),
             legs((0.02, 0.16, 0.3, -10), (0.03, -0.36, 0.42, 30)), arm("L", -20, 40, 0.2), arm("R", -10, 60, 0.12),
             staff(70, 0))
    keys = [(0.0, kick), (0.12, add(kick, legs((0, 0, 0, 0), (0, -0.06, -0.04, 10)))),
            (T, air_pose("rise", 0.0))]
    return clip("move_wallkick", T, keys, lag={"Head": 8.0, "armL": 8.0, "armR": 8.0, "staffA": 7.0}, air=True)


# ---------------------------------------------------------------------------------------------------------------------
def clips():
    out = [("cast_bolt", cast_bolt), ("strike_a", strike_a), ("strike_b", strike_b),
           ("strike_c", lambda: slam("strike_c", 0.56, 0.21, 1.0)), ("heavy", lambda: slam("heavy", 0.66, 0.28, 1.3)),
           ("parry", parry), ("guard", guard), ("heavy_wind", heavy_wind), ("charge_hold", charge_hold),
           ("cast_lance", cast_lance), ("cast_nova", cast_nova), ("cast_ward", cast_ward), ("cast_step", cast_step),
           ("cast_tether", cast_tether), ("cast_well", cast_well), ("cast_familiar", cast_familiar), ("greet", greet),
           ("reach", reach)]
    for d in ("f", "b", "l", "r"):
        out.append(("hit_" + d, (lambda dd=d: hit_clip("hit_" + dd, dd, False))))
        out.append(("hit_heavy_" + d, (lambda dd=d: hit_clip("hit_heavy_" + dd, dd, True))))
    out.append(("death", death))
    out.append(("idle_tired", lambda: breath_clip("idle_tired", 2.48, True)))
    for cl in idle_acts():
        out.append((cl.name, (lambda x=cl: x)))
    for cl in overlays():
        out.append((cl.name, (lambda x=cl: x)))
    for g in ("idle", "walk", "trot", "canter", "gallop"):
        out.append(("ride_" + g, (lambda gg=g: ride_clip("ride_" + gg, gg))))
    out.append(("mount_l", mount_clip))
    out += [("move_roll", roll_clip), ("move_hop", hop_clip), ("move_vault_l", lambda: vault_clip("move_vault_l", 1.0)),
            ("move_vault_r", lambda: vault_clip("move_vault_r", -1.0)), ("move_climb", climb_clip),
            ("move_mantle", mantle_clip), ("move_wallkick", wallkick_clip)]
    return out
