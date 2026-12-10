"""The shared animation library for every UmbralHumanoid, keyed in-house (no bought or captured motion).

    blender -b --python tools/blender/aaa_anim.py                   # build, save art/blender/aaa_anim.blend, export the GLB
    blender -b --python tools/blender/aaa_anim.py -- --preview DIR  # also contact sheets of every clip on the mannequin

Writes art/models/aaa/anim_humanoid.glb (animation only: the 56-bone armature and one animation per clip, named
"<archetype>_<clip>"), art/blender/aaa_anim.blend and core/enemy/aaa_clip_data.gd (lengths, ground speeds, contact times).

Archetypes are sets of the same clips with a different body behind them:
    shambler   the Wretch: hunched, long arms hanging forward, knees bent, a dragging left foot, a lurching gait, claws
    soldier    upright, a weapon carried in the right hand and a guard hand, a steady gait, a swung blow

Clips (ClipRig's names first): idle walk run windup windup_hold strike stagger howl air land death, then hit_front
hit_back turn_l turn_r sprint strike_b. Locomotion is IN PLACE: each cycle covers `stride` metres in `T` seconds on the
1.8 m rig and its stance feet travel back at exactly that speed, so ClipRig plays it at ground speed / (stride / T) and
the feet do not skate. Root carries no motion. The turns are catch-up turns: they begin twisted off the root (which the game
has already turned) and unwind to rest, the head leading and the feet stepping.

Authoring: key poses and gait cycles are written in the pose language of aaa/anim_lib.py, splined per channel, run through
a follow-through spring on the loosely-attached bones, solved (leg IK keeps planted feet planted), reduced to clean linear
keys and put on one NLA track each.
"""
import json
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from aaa import anim_lib as L  # noqa: E402
from aaa import anim_review as R  # noqa: E402
from aaa import mannequin, skeleton  # noqa: E402
from aaa import wanderer_anim as W  # noqa: E402

ROOT = skeleton.ROOT
P = L.pose
add = L.add
c = math.cos
s = math.sin
PI2 = 2.0 * math.pi

# ---------------------------------------------------------------------------------------------------------------------
# the two bodies
# (an upper arm's lean is OUT from the A-pose rest, which already holds it 45 degrees out: a carried arm leans in.
#  9 Dec: both bases leaned 9-12 degrees further out, so every foe stood and walked with its arms held wide)
# ---------------------------------------------------------------------------------------------------------------------
SHAMBLER = {
    "name": "shambler",
    "base": P(hips=(0, 0.04, -0.085), Hips=(10, 0, 0), Spine=(14, 0, 0), Chest=(14, 0, 0), UpperChest=(8, 0, 0),
              Neck=(12, 0, 0), Head=(-27, 0, 0),
              LeftShoulder=(9, -4, 0), RightShoulder=(9, -4, 0),
              LeftUpperArm=(14, -18, 0), RightUpperArm=(14, -18, 0), LeftLowerArm=(24, 0, 0), RightLowerArm=(24, 0, 0),
              LeftHand=(14, 0, 0), RightHand=(14, 0, 0), handL=0.55, handR=0.55,
              footL=(0.035, 0, 0, 0), footR=(0.035, 0, 0, 0)),
}
SOLDIER = {
    "name": "soldier",
    "base": P(hips=(0, 0.01, -0.03), Hips=(1, 0, 0), Spine=(2, 0, 0), Chest=(1, 0, 0), Neck=(-1, 0, 0),
              LeftShoulder=(2, -1, 0), RightShoulder=(2, -1, 0),
              RightUpperArm=(28, -24, 0), RightLowerArm=(75, 0, 0), RightHand=(-8, 0, 0), handR=0.9,
              LeftUpperArm=(22, -26, 0), LeftLowerArm=(58, 0, 0), LeftHand=(4, 0, 0), handL=0.5,
              footL=(0.02, 0, 0, 0), footR=(0.02, 0, 0, 0)),
}
ARCH = {a["name"]: a for a in (SHAMBLER, SOLDIER)}

# gait parameters per archetype and speed: T cycle seconds, L metres per cycle (so the stance foot's backward speed is
# L / T), duty = share of the cycle a foot is down, lift = swing foot height, drop = pelvis below standing, bounce = its
# rise and fall, sway/roll/pt/ct = pelvis shift, tilt, twist and the chest's counter-twist, sw = arm swing degrees,
# ek = elbow flexion added with the swing, lean = torso pitch added, heel/toe = heel-strike and toe-off foot pitch,
# w = ankles in (negative) or out, drag = how far the left leg's swing is cut (shambler), lurch = lean onto the stance leg
GAIT = {
    "shambler": {
        "walk": dict(T=1.6, L=1.05, duty=0.64, lift=0.09, drop=0.01, bounce=0.03, sway=0.035, roll=3.0, pt=7.0, ct=8.0, sw=14.0,
                     ek=10.0, lean=0.0, heel=10.0, toe=22.0, w=0.0, drag=0.45, lurch=5.0, twitch=3.0, limp=0.025, run=False),
        "run": dict(T=0.66, L=2.3, duty=0.38, lift=0.17, drop=0.03, bounce=0.07, sway=0.03, roll=3.0, pt=10.0, ct=12.0, sw=38.0,
                    ek=26.0, lean=6.0, heel=8.0, toe=34.0, w=0.0, drag=0.7, lurch=6.0, twitch=4.0, limp=0.015, run=True),
        "sprint": dict(T=0.5, L=3.1, duty=0.32, lift=0.2, drop=0.05, bounce=0.085, sway=0.025, roll=2.5, pt=12.0, ct=14.0, sw=46.0,
                       ek=34.0, lean=10.0, heel=6.0, toe=40.0, w=0.0, drag=0.8, lurch=5.0, twitch=3.0, limp=0.0, run=True),
    },
    "soldier": {
        "walk": dict(T=1.1, L=1.5, duty=0.62, lift=0.1, drop=0.0, bounce=0.04, sway=0.03, roll=2.5, pt=6.0, ct=7.0, sw=20.0,
                     ek=8.0, lean=0.0, heel=16.0, toe=26.0, w=-0.01, drag=1.0, lurch=0.0, twitch=0.0, limp=0.0, run=False),
        "run": dict(T=0.7, L=2.9, duty=0.4, lift=0.2, drop=0.04, bounce=0.07, sway=0.02, roll=2.0, pt=9.0, ct=11.0, sw=42.0,
                    ek=30.0, lean=7.0, heel=10.0, toe=36.0, w=-0.01, drag=1.0, lurch=0.0, twitch=0.0, limp=0.0, run=True),
        "sprint": dict(T=0.56, L=3.7, duty=0.33, lift=0.24, drop=0.07, bounce=0.085, sway=0.015, roll=1.5, pt=11.0, ct=13.0, sw=52.0,
                       ek=38.0, lean=13.0, heel=6.0, toe=42.0, w=-0.01, drag=1.0, lurch=0.0, twitch=0.0, limp=0.0, run=True),
    },
}


def _smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def foot_path(ph, G, left):
    """(forward, up, pitch, world toe pitch) of one ankle at cycle phase `ph`: the stance moves backward at exactly the ground
    speed (the clip is in place), the swing is a Hermite arc that leaves and meets the stance at that speed."""
    D, Lg = G["duty"], G["L"]
    a = Lg * D * 0.5
    lift = G["lift"]
    if left:
        a *= 1.0 - 0.12 * (1.0 - G["drag"])
        lift *= G["drag"]
    toe, heel = G["toe"], G["heel"]
    if ph < D:
        u = ph / D
        fwd = a - 2.0 * a * u
        up = 0.0
        pitch = 0.0
        if u < 0.14:
            pitch = heel * (1.0 - u / 0.14) ** 1.5
            up = 0.07 * s(math.radians(pitch))
        elif u > 0.58:
            k = (u - 0.58) / 0.42
            pitch = -toe * k ** 1.5
            up = 0.12 * s(math.radians(-pitch))
            fwd += 0.12 * (1.0 - c(math.radians(-pitch)))
        return fwd, up, pitch, 0.0
    u = (ph - D) / (1.0 - D)
    m = -Lg * (1.0 - D) * 0.55
    h00, h10, h01, h11 = 2 * u ** 3 - 3 * u * u + 1, u ** 3 - 2 * u * u + u, -2 * u ** 3 + 3 * u * u, u ** 3 - u * u
    fwd = h00 * (-a) + h10 * m + h01 * a + h11 * m
    up = lift * s(math.pi * u ** 0.78) + 0.12 * s(math.radians(toe)) * max(0.0, 1.0 - u / 0.2)
    pitch = -toe * max(0.0, 1.0 - u / 0.4) + heel * _smooth((u - 0.5) / 0.5)
    if left and G["drag"] < 1.0:
        pitch -= (1.0 - G["drag"]) * 40.0 * s(math.pi * u)             # the dragging foot's toe trails
    return fwd, up, pitch, max(0.0, -pitch) * 0.0


def gait_post(G):
    D, T = G["duty"], G["T"]
    bph = D * 0.5 + (0.25 if G["run"] else 0.0)

    def post(t, f):
        ph = (t / T) % 1.0
        c1 = c(PI2 * ph)
        pa = ph - D * 0.5
        cs = c(PI2 * pa)
        if G["run"]:
            bounce = G["bounce"] * 0.5 * (1.0 - c(2 * PI2 * (ph - D * 0.5)))
        else:
            bounce = -G["bounce"] * 0.5 * (1.0 - c(2 * PI2 * (ph - bph)))
        stance_l = 1.0 if (ph < D) else 0.0
        f["hips.u"] = f.get("hips.u", 0.0) - G["drop"] + bounce - G["limp"] * stance_l
        f["hips.x"] = f.get("hips.x", 0.0) + G["sway"] * cs
        f["Hips.t"] = f.get("Hips.t", 0.0) - G["pt"] * c1
        f["Hips.l"] = f.get("Hips.l", 0.0) + G["roll"] * cs
        f["Spine.t"] = f.get("Spine.t", 0.0) + G["ct"] * 0.35 * c1
        f["Chest.t"] = f.get("Chest.t", 0.0) + G["ct"] * 0.45 * c1
        f["UpperChest.t"] = f.get("UpperChest.t", 0.0) + G["ct"] * 0.35 * c1
        f["Chest.l"] = f.get("Chest.l", 0.0) - 0.7 * G["roll"] * cs + G["lurch"] * cs
        f["Spine.l"] = f.get("Spine.l", 0.0) + 0.3 * G["lurch"] * cs
        f["Head.t"] = f.get("Head.t", 0.0) - 0.6 * G["ct"] * c1 + G["twitch"] * s(PI2 * 3.0 * ph)
        f["Head.l"] = f.get("Head.l", 0.0) - 0.8 * G["roll"] * cs + G["twitch"] * 0.8 * s(PI2 * 2.0 * ph + 1.0)
        f["Head.p"] = f.get("Head.p", 0.0) + 1.5 * s(PI2 * 2 * (ph - bph)) + (-1.0 if not G["run"] else 0.0)
        lean = G["lean"]
        f["Spine.p"] = f.get("Spine.p", 0.0) + lean * 0.35
        f["Chest.p"] = f.get("Chest.p", 0.0) + lean * 0.4 + 0.8 * s(PI2 * 2 * ph)
        f["UpperChest.p"] = f.get("UpperChest.p", 0.0) + lean * 0.25
        f["Head.p"] += -lean * 0.8
        f["hips.f"] = f.get("hips.f", 0.0) + 0.012 * lean
        sw = G["sw"]
        arm_l = c(PI2 * (ph - 0.02))
        for sd, sign in (("Left", -1.0), ("Right", 1.0)):
            ac = sign * arm_l
            f[sd + "UpperArm.p"] = f.get(sd + "UpperArm.p", 0.0) + sw * ac + (4.0 if G["run"] else 0.0)
            f[sd + "UpperArm.l"] = f.get(sd + "UpperArm.l", 0.0) - (6.0 if G["run"] else 0.0) + 2.0 * s(PI2 * ph)
            f[sd + "LowerArm.p"] = f.get(sd + "LowerArm.p", 0.0) + G["ek"] * (0.55 + 0.45 * ac) + (22.0 if G["run"] else 0.0)
            f[sd + "Shoulder.p"] = f.get(sd + "Shoulder.p", 0.0) - 0.15 * sw * ac * 0.2
        for left in (True, False):
            sd = "L" if left else "R"
            fw, up, pc, tb = foot_path((ph if left else ph + 0.5) % 1.0, G, left)
            key = "foot" + sd
            f[key + ".f"] = f.get(key + ".f", 0.0) + fw
            f[key + ".u"] = f.get(key + ".u", 0.0) + up
            f[key + ".p"] = f.get(key + ".p", 0.0) + pc
            f[key + ".o"] = f.get(key + ".o", 0.0) + G["w"]
    return post


def loco(name, A, kind):
    G = dict(GAIT[A["name"]][kind])
    G["T"] = round(G["T"] * L.FPS) / float(L.FPS)           # whole frames, so the loop closes and the speed is exact
    lag = {"Head": 7.0, "Neck": 9.0, "LeftLowerArm": 9.0, "RightLowerArm": 9.0, "LeftHand": 8.0, "RightHand": 8.0}
    meta = {"loop": True, "stride": G["L"], "cycle": G["T"], "speed": G["L"] / G["T"]}
    return L.Clip(name, G["T"], [(0.0, A["base"])], loop=True, post=gait_post(G), lag=lag, meta=meta)


# ---------------------------------------------------------------------------------------------------------------------
# the poses of the standing and fighting clips
# ---------------------------------------------------------------------------------------------------------------------
def idle_clip(A):
    b = A["base"]
    sh = A["name"] == "shambler"
    # four seconds eight: two breaths, the weight rocking onto one leg then the other, a glance each way
    def breath(k, shift, glance, extra=None):
        d = P(UpperChest=(-2.2 * k, 0, 0), Chest=(-1.2 * k, 0, 0), Spine=(-0.5 * k, 0, 0),
              LeftShoulder=(0, 1.6 * k, 0), RightShoulder=(0, 1.6 * k, 0), Head=(0.8 * k, 0, glance),
              hips=(shift, 0, 0), Hips=(0, -shift * 60.0, 0))
        d.update(P(Spine=(-0.5 * k, shift * -45.0, 0)))
        if shift != 0.0:
            side = "R" if shift > 0 else "L"
            d.update(P(**{"foot" + side: (0, 0, 0.014, -5)}))
        return add(b, d, extra or {})
    twitch = P(Head=(2, 7, -9), handL=0.15, LeftUpperArm=(2, 3, 0)) if sh else P(RightLowerArm=(3, 0, 0), RightHand=(2, 0, 0))
    keys = [(0.0, breath(0.0, 0.0, 0.0)),
            (1.2, breath(1.0, 0.028, 6.0 if not sh else 9.0)),
            (1.95, breath(0.45, 0.02, 5.0 if not sh else 8.0, twitch if sh else None)),
            (2.4, breath(-0.2, 0.0, 0.0)),
            (3.6, breath(1.0, -0.028, -5.0 if not sh else -8.0)),
            (4.15, breath(0.3, -0.012, -2.0)),
            ]
    lag = {"Head": 3.2, "Neck": 3.6, "LeftLowerArm": 3.6, "RightLowerArm": 3.6, "LeftHand": 4.2, "RightHand": 4.2,
           "LeftUpperArm": 3.4, "RightUpperArm": 3.4}
    return L.Clip("idle", 4.8, keys, loop=True, lag=lag, meta={"loop": True})


def coil_pose(A):
    """The body drawn back for the blow."""
    b = A["base"]
    if A["name"] == "shambler":
        # rears up: the hunch straightens, the head lifts, the claws go up and back, the weight on the back foot
        return add(b, P(hips=(0, -0.07, -0.07), Hips=(-14, 0, 6), Spine=(-12, 0, 5), Chest=(-14, 0, 9), UpperChest=(-10, 0, 6),
                        Neck=(-4, 0, 0), Head=(12, 0, -10),
                        RightShoulder=(-4, 8, 0), LeftShoulder=(-2, 4, 0),
                        RightUpperArm=(112, 14, 0), RightLowerArm=(66, 0, 0), RightHand=(10, 0, 0),
                        LeftUpperArm=(54, 22, 0), LeftLowerArm=(50, 0, 0), handR=0.85, handL=0.8,
                        footL=(0, 0.14, 0, 0), footR=(0.02, -0.18, 0, 0)))
    return add(b, P(hips=(0.02, -0.06, -0.09), Hips=(-4, 0, -10), Spine=(-4, 0, -9), Chest=(-5, 0, -12), UpperChest=(-3, 0, -8),
                    Head=(2, 0, 14),
                    RightShoulder=(-5, 6, 0), RightUpperArm=(118, 18, 0), RightLowerArm=(98, 0, 0), RightHand=(-8, 0, 0),
                    LeftUpperArm=(40, 18, 0), LeftLowerArm=(70, 0, 0), handR=1.0, handL=0.6,
                    footL=(0, 0.28, 0, 0), footR=(0.03, -0.2, 0, 0)))


def windup_clip(A, dur=0.4):
    b = A["base"]
    co = coil_pose(A)
    # a small dip first (the anticipation of the anticipation), then the rise, a touch past, and settle
    dip = add(b, P(Hips=(3, 0, 0), Chest=(4, 0, 0), RightUpperArm=(-6, 0, 0), LeftUpperArm=(-6, 0, 0),
                   hips=(0, 0, -0.035), Head=(-3, 0, 0)))
    over = add(co, scale_pose(add(co, L.scale(b, -1.0)), 0.07))
    keys = [(0.0, b), (0.1, dip, "out"), (0.31, over, "in"), (dur, co)]
    return L.Clip("windup", dur, keys, loop=False, lag={"Head": 8.0, "RightHand": 9.0, "LeftHand": 9.0}, meta={"loop": False})


def scale_pose(p, k):
    return L.scale(p, k)


def hold_clip(A):
    """The held coil: a tremor in the arms, the breath, the head's tiny search, a cycle that closes on itself."""
    co = coil_pose(A)
    shake = 1.4 if A["name"] == "shambler" else 0.7

    def post(t, f):
        ph = (t / 0.9) % 1.0
        for k, ax in (("RightUpperArm.p", 1.0), ("LeftUpperArm.p", -0.8), ("RightLowerArm.p", 0.9), ("RightHand.p", 1.2)):
            f[k] = f.get(k, 0.0) + shake * ax * s(PI2 * 4 * ph + ax)
        f["Chest.p"] = f.get("Chest.p", 0.0) + 1.2 * s(PI2 * ph)
        f["Head.t"] = f.get("Head.t", 0.0) + 2.0 * s(PI2 * 2 * ph)
        f["hips.u"] = f.get("hips.u", 0.0) + 0.006 * s(PI2 * 2 * ph + 1)
    return L.Clip("windup_hold", 0.9, [(0.0, co)], loop=True, post=post, meta={"loop": True})


def strike_pose(A):
    """The moment of contact."""
    b = A["base"]
    if A["name"] == "shambler":
        return add(b, P(hips=(0, 0.2, -0.17), Hips=(14, 0, -10), Spine=(10, 0, -12), Chest=(12, 0, -18), UpperChest=(9, 0, -12),
                        Neck=(4, 0, 0), Head=(-10, 0, 8),
                        RightShoulder=(14, -8, 0), LeftShoulder=(4, -3, 0),
                        RightUpperArm=(58, 8, 0), RightLowerArm=(18, 0, 0), RightHand=(18, 0, 0),
                        LeftUpperArm=(8, 24, 0), LeftLowerArm=(28, 0, 0), handR=0.35, handL=0.7,
                        footL=(0.0, 0.46, 0, 6), footR=(0.04, -0.14, 0.0, -16, 0, 0, 16)))
    return add(b, P(hips=(0, 0.16, -0.12), Hips=(5, 0, 8), Spine=(8, 0, 12), Chest=(8, 0, 20), UpperChest=(4, 0, 12),
                    Head=(-3, 0, -12),
                    RightShoulder=(12, -5, 0), RightUpperArm=(38, -8, 0), RightLowerArm=(24, 0, 0), RightHand=(8, 0, 0),
                    LeftUpperArm=(10, 30, 0), LeftLowerArm=(48, 0, 0), handR=1.0, handL=0.4,
                    footL=(0, 0.5, 0, 6), footR=(0.03, -0.16, 0, -12, 0, 0, 12)))


def follow_pose(A):
    """Past the blow: the swing carries through before the body catches it."""
    b = A["base"]
    st = strike_pose(A)
    if A["name"] == "shambler":
        return add(st, P(Spine=(5, 0, -5), Chest=(6, 0, -8), RightUpperArm=(-22, 6, 0), RightLowerArm=(-6, 0, 0),
                         RightHand=(12, 0, 0), Head=(5, 0, 4), hips=(0, 0.05, -0.02)))
    return add(st, P(Chest=(3, 0, 12), Spine=(2, 0, 6), RightUpperArm=(-14, -14, 0), RightLowerArm=(-8, 0, 0), hips=(0, 0.04, 0.0)))


def strike_clip(A, name="strike"):
    b = A["base"]
    co = coil_pose(A)
    st, fo = strike_pose(A), follow_pose(A)
    rec = add(b, L.scale(L.add(fo, L.scale(b, -1.0)), 0.22))
    # contact at 0.20 s (Enemy.STRIKE_AT): the coil is already held when it starts, so the swing is 0.2 s of acceleration
    keys = [(0.0, co), (0.07, add(co, L.scale(add(st, L.scale(co, -1.0)), 0.12)), "lin"),
            (0.2, st, "in"), (0.31, fo, "out"), (0.45, rec), (0.62, b)]
    return L.Clip(name, 0.62, keys, loop=False, lag={"Head": 10.0, "RightHand": 11.0, "LeftHand": 11.0},
                  meta={"loop": False, "contact": 0.2})


def strike_b_clip(A):
    """The second blow: the other claw for the shambler, a backhand back across for the soldier."""
    b = A["base"]
    if A["name"] == "shambler":
        k = strike_clip(A, "strike_b")
        # the mirror of the first, starting from where the first ended (its recovery) rather than the coil
        co2 = L.mirror_pose(coil_pose(A))
        st2 = L.mirror_pose(strike_pose(A))
        fo2 = L.mirror_pose(follow_pose(A))
        rec = add(b, L.scale(L.add(fo2, L.scale(b, -1.0)), 0.22))
        keys = [(0.0, add(b, L.scale(L.add(co2, L.scale(b, -1.0)), 0.8))), (0.2, st2, "in"), (0.31, fo2, "out"), (0.45, rec), (0.62, b)]
        return L.Clip("strike_b", 0.62, keys, lag={"Head": 10.0, "RightHand": 11.0, "LeftHand": 11.0},
                      meta={"loop": False, "contact": 0.2})
    st = strike_pose(A)
    back = add(b, P(hips=(0, 0.12, -0.1), Hips=(3, 0, -10), Spine=(6, 0, -14), Chest=(7, 0, -22), UpperChest=(4, 0, -12), Head=(-2, 0, 16),
                    RightShoulder=(8, 0, 0), RightUpperArm=(66, 10, 0), RightLowerArm=(40, 0, 0), RightHand=(14, 0, 0),
                    LeftUpperArm=(14, 34, 0), LeftLowerArm=(52, 0, 0), handR=1.0, handL=0.4,
                    footL=(0, 0.46, 0, 4), footR=(0.03, -0.14, 0, -12, 0, 0, 12)))
    keys = [(0.0, add(st, P(Chest=(0, 0, 8)))), (0.2, back, "in"), (0.32, add(back, P(Chest=(0, 0, -6), RightUpperArm=(-10, 8, 0))), "out"),
            (0.46, add(b, L.scale(L.add(back, L.scale(b, -1.0)), 0.2))), (0.62, b)]
    return L.Clip("strike_b", 0.62, keys, lag={"Head": 10.0, "RightHand": 11.0}, meta={"loop": False, "contact": 0.2})


def stagger_clip(A, dur=0.9):
    b = A["base"]
    sh = A["name"] == "shambler"
    hit = add(b, P(hips=(0, -0.1, -0.06), Hips=(-12, 0, -8), Spine=(-14, 0, -8), Chest=(-16, 0, -10), UpperChest=(-10, 0, -6),
                   Neck=(-8, 0, 0), Head=(-14, 6, 10),
                   LeftShoulder=(-6, 8, 0), RightShoulder=(-6, 8, 0),
                   LeftUpperArm=(-34, 44, 0), RightUpperArm=(-22, 52, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(22, 0, 0),
                   handL=0.2, handR=0.15, footL=(0, 0.1, 0.02, 0), footR=(0.02, -0.18, 0, 0)))
    reel = add(b, P(hips=(0.03, -0.12, -0.12), Hips=(-4, 0, 8), Spine=(-3, 8, 6), Chest=(-2, 12, 8), Head=(-4, -10, -6),
                    LeftUpperArm=(-10, 36, 0), RightUpperArm=(30, 20, 0), LeftLowerArm=(44, 0, 0), RightLowerArm=(36, 0, 0),
                    footL=(0.02, -0.24, 0.05, -6), footR=(0.05, -0.1, 0, 0)))
    lurch = add(b, P(hips=(-0.03, 0.02, -0.14), Hips=(8, 0, -4), Spine=(8, -8, -4), Chest=(8, -10, -4), Head=(-6, 8, 4),
                     LeftUpperArm=(26, 22, 0), RightUpperArm=(-8, 30, 0),
                     footL=(0.0, 0.0, 0.0, 0), footR=(0.05, -0.1, 0, 0)))
    keys = [(0.0, b), (0.075, hit, "out"), (0.3, reel), (0.55, lurch), (0.75, add(b, L.scale(L.add(lurch, L.scale(b, -1.0)), 0.25))), (dur, b)]
    return L.Clip("stagger", dur, keys, lag={"Head": 6.0, "Neck": 8.0, "LeftHand": 7.0, "RightHand": 7.0, "LeftLowerArm": 7.0,
                                              "RightLowerArm": 7.0}, meta={"loop": False})


def howl_clip(A, dur=1.6):
    b = A["base"]
    sh = A["name"] == "shambler"
    inhale = add(b, P(hips=(0, -0.03, -0.06), Hips=(-8, 0, 0), Spine=(-8, 0, 0), Chest=(-10, 0, 0), UpperChest=(-12, 0, 0),
                      Neck=(-6, 0, 0), Head=(-16, 0, 0), Jaw=(6, 0, 0),
                      LeftShoulder=(-4, 6, 0), RightShoulder=(-4, 6, 0),
                      LeftUpperArm=(-8, 30, 0), RightUpperArm=(-8, 30, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(30, 0, 0),
                      handL=0.8 if sh else 0.4, handR=0.8 if sh else 0.4))
    cry = add(b, P(hips=(0, 0.03, -0.1), Hips=(6, 0, 0), Spine=(8, 0, 0), Chest=(8, 0, 0), UpperChest=(5, 0, 0),
                   Neck=(10, 0, 0), Head=(-8, 0, 0), Jaw=(34, 0, 0),
                   LeftShoulder=(2, 6, 0), RightShoulder=(2, 6, 0),
                   LeftUpperArm=(30, 52, 0), RightUpperArm=(30, 52, 0), LeftLowerArm=(46, 0, 0), RightLowerArm=(46, 0, 0),
                   handL=0.9 if sh else 0.3, handR=0.9 if sh else 0.3, footL=(0.03, 0.04, 0, 0), footR=(0.05, -0.02, 0, 0)))

    def post(t, f):
        if 0.5 <= t <= 1.3:
            k = _smooth((t - 0.5) / 0.1) * (1.0 - _smooth((t - 1.2) / 0.1))
            f["Head.t"] = f.get("Head.t", 0.0) + 4.0 * k * s(PI2 * 9.0 * t)
            f["Chest.p"] = f.get("Chest.p", 0.0) + 1.5 * k * s(PI2 * 7.0 * t + 1)
            f["Jaw.p"] = f.get("Jaw.p", 0.0) + 4.0 * k * s(PI2 * 11.0 * t)
    keys = [(0.0, b), (0.45, inhale), (0.58, cry, "in"), (1.25, add(cry, P(Head=(2, 0, 0)))), (1.6, b)]
    return L.Clip("howl", dur, keys, post=post, lag={"Head": 9.0, "LeftHand": 9.0, "RightHand": 9.0}, meta={"loop": False})


def air_clip(A):
    b = A["base"]
    a = add(b, P(hips=(0, 0.05, 0.0), Hips=(4, 0, 0), Spine=(2, 0, 0), Chest=(0, 0, 0), Head=(-4, 0, 0),
                 LeftUpperArm=(-30, 70, 0), RightUpperArm=(-30, 70, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(30, 0, 0),
                 handL=0.7, handR=0.7, footL=(0.02, 0.28, 0.3, 14), footR=(0.04, -0.14, 0.22, -30, 0, 0, 0)))
    b2 = add(b, P(hips=(0, 0.05, 0.0), Hips=(6, 0, 0), Spine=(3, 0, 0), Chest=(2, 0, 0), Head=(-5, 2, 0),
                  LeftUpperArm=(-22, 62, 0), RightUpperArm=(-36, 76, 0), LeftLowerArm=(36, 0, 0), RightLowerArm=(26, 0, 0),
                  handL=0.6, handR=0.8, footL=(0.02, 0.22, 0.26, 8), footR=(0.04, -0.18, 0.26, -34, 0, 0, 0)))
    return L.Clip("air", 0.8, [(0.0, a), (0.4, b2)], loop=True, lag={"Head": 6.0, "LeftHand": 6.0, "RightHand": 6.0},
                  meta={"loop": True})


def land_clip(A):
    b = A["base"]
    deep = add(b, P(hips=(0, 0.03, -0.3), Hips=(14, 0, 0), Spine=(14, 0, 0), Chest=(10, 0, 0), UpperChest=(6, 0, 0), Neck=(4, 0, 0),
                    Head=(-12, 0, 0), LeftShoulder=(4, -2, 0), RightShoulder=(4, -2, 0),
                    LeftUpperArm=(-6, 28, 0), RightUpperArm=(-6, 28, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(30, 0, 0),
                    footL=(0.06, 0.05, 0, 0), footR=(0.08, -0.03, 0, 0)))
    keys = [(0.0, add(b, P(hips=(0, 0, -0.04), footL=(0.02, 0.2, 0.18, 10), footR=(0.04, -0.1, 0.16, -22))), ),
            (0.11, deep, "in"), (0.3, add(b, L.scale(L.add(deep, L.scale(b, -1.0)), 0.3))), (0.5, b)]
    return L.Clip("land", 0.5, keys, lag={"Head": 8.0, "LeftHand": 9.0, "RightHand": 9.0}, meta={"loop": False})


def death_clip(A, dur=1.9):
    b = A["base"]
    jolt = add(b, P(hips=(0, -0.05, -0.06), Hips=(-8, 0, -6), Spine=(-10, 0, -6), Chest=(-12, 0, -6), Neck=(-6, 0, 0), Head=(-12, 0, 8),
                    LeftUpperArm=(-20, 40, 0), RightUpperArm=(-12, 44, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(20, 0, 0),
                    handL=0.2, handR=0.2, footL=(0.02, 0.06, 0, 0), footR=(0.04, -0.1, 0, 0)))
    buckle = add(b, P(hips=(0, 0.0, -0.46), Hips=(22, 0, 0), Spine=(14, 0, -4), Chest=(12, 0, -6), UpperChest=(8, 0, 0), Neck=(8, 0, 0), Head=(10, 6, 0),
                      LeftUpperArm=(-4, 30, 0), RightUpperArm=(-8, 36, 0), LeftLowerArm=(40, 0, 0), RightLowerArm=(34, 0, 0),
                      handL=0.1, handR=0.1, footL=(0.06, 0.0, 0, 0), footR=(0.1, -0.06, 0, 0)))
    tip = add(b, P(hips=(0, -0.32, -0.7), Hips=(-48, 0, -4), Spine=(-4, 0, -4), Chest=(-8, 0, -4), UpperChest=(-6, 0, 0), Neck=(-6, 0, 0), Head=(-4, 8, 0),
                   LeftUpperArm=(-30, 50, 0), RightUpperArm=(-40, 58, 0), LeftLowerArm=(30, 0, 0), RightLowerArm=(20, 0, 0),
                   handL=0.1, handR=0.1, footL=(0.06, 0.28, 0.1, 40), footR=(0.1, 0.12, 0.04, 30)))
    # on its back: the pelvis on the ground, legs along it, the head back, arms flung wide
    flat = add(b, P(hips=(0, -0.34, -0.79), Hips=(-90, 0, 0), Spine=(2, 0, 0), Chest=(0, 0, 0), UpperChest=(-4, 0, 0), Neck=(-4, 0, 0),
                    Head=(-16, 12, 0),
                    LeftShoulder=(-2, 0, 0), RightShoulder=(-2, 0, 0),
                    LeftUpperArm=(-6, 62, 0, 20), RightUpperArm=(-12, 72, 0, -10), LeftLowerArm=(12, 0, 0), RightLowerArm=(26, 0, 0),
                    handL=0.15, handR=0.1, footL=(0.06, 0.9, 0.03, 78), footR=(0.1, 0.84, 0.02, 70, -12)))
    settle = add(flat, P(hips=(0, 0, 0.012), Head=(2, -3, 0), LeftUpperArm=(0, 4, 0), RightUpperArm=(0, 4, 0), footL=(0, 0, 0, -4), footR=(0, 0, 0, -4)))
    keys = [(0.0, b), (0.12, jolt, "out"), (0.7, buckle), (1.1, tip, "in"), (1.35, flat, "in"), (1.55, settle), (dur, flat)]
    return L.Clip("death", dur, keys, lag={"Head": 7.0, "LeftHand": 8.0, "RightHand": 8.0, "LeftLowerArm": 8.0, "RightLowerArm": 8.0},
                  meta={"loop": False})


def hit_clip(A, front):
    b = A["base"]
    sgn = -1.0 if front else 1.0       # a blow from the front rocks the body back; from behind it pitches forward
    hit = add(b, P(hips=(0, 0.05 * sgn, -0.03), Hips=(10 * sgn, 0, 0), Spine=(9 * sgn, 0, 0), Chest=(12 * sgn, 0, 0),
                   UpperChest=(8 * sgn, 0, 0), Neck=(8 * sgn, 0, 0), Head=(14 * sgn, 5, 10 * sgn),
                   LeftShoulder=(-sgn * 3, 4, 0), RightShoulder=(-sgn * 3, 4, 0),
                   LeftUpperArm=(14 * sgn * -1, 26, 0), RightUpperArm=(12 * sgn * -1, 30, 0), LeftLowerArm=(-8, 0, 0), RightLowerArm=(-8, 0, 0)))
    over = add(b, L.scale(L.add(hit, L.scale(b, -1.0)), -0.3))
    keys = [(0.0, b), (0.06, hit, "out"), (0.2, add(b, L.scale(L.add(hit, L.scale(b, -1.0)), 0.55))), (0.34, over), (0.5, b)]
    return L.Clip("hit_front" if front else "hit_back", 0.5, keys,
                  lag={"Head": 7.0, "LeftHand": 8.0, "RightHand": 8.0, "LeftLowerArm": 8.0, "RightLowerArm": 8.0}, meta={"loop": False})


def foot_yaw_pose(theta, lead_left, step):
    """The feet and pelvis yawed `theta` degrees about the root (rotating their stance), each releasing to rest as it steps.
    `step` = (left release 0..1, right release 0..1): 0 still yawed, 1 back at rest."""
    out = {}
    for sd, rel, x in (("L", step[0], 1.0), ("R", step[1], -1.0)):
        th = math.radians(theta * (1.0 - rel))
        ax, ay = 0.1 * x, 0.0
        nx = ax * c(th) - ay * s(th)
        ny = ax * s(th) + ay * c(th)
        out["foot%s.o" % sd] = (nx - ax) * x
        out["foot%s.f" % sd] = -(ny - ay)
        out["foot%s.y" % sd] = theta * (1.0 - rel)
    return out


def turn_clip(A, left):
    b = A["base"]
    sg = 1.0 if left else -1.0
    th = 80.0
    # the body begins th degrees off the root's new heading and unwinds: the head first, then the chest, then the hips
    # with the feet stepping round (the leading foot first)
    lead = "L" if left else "R"
    trail = "R" if left else "L"

    def stage(k_head, k_chest, k_hips, k_lf, k_tf, lift_l=0.0, lift_t=0.0):
        t_ = -sg * th
        d = P(Head=(0, 0, t_ * k_head * 0.35), Neck=(0, 0, t_ * k_head * 0.25), UpperChest=(0, 0, t_ * k_chest * 0.3),
              Chest=(0, 0, t_ * k_chest * 0.3), Spine=(0, 0, t_ * k_chest * 0.15), Hips=(0, 0, t_ * k_hips * 0.9))
        # arms trail the turn a little
        d.update(P(LeftUpperArm=(0, 8 * k_chest, 0), RightUpperArm=(0, 8 * k_chest, 0)))
        fy = foot_yaw_pose(t_ * 0.9, left, (k_lf if lead == "L" else k_tf, k_tf if lead == "L" else k_lf))
        d.update(fy)
        d["foot%s.u" % lead] = lift_l
        d["foot%s.u" % trail] = lift_t
        return add(b, d)

    keys = [(0.0, stage(1.0, 1.0, 1.0, 0, 0)),
            (0.16, stage(0.35, 0.8, 0.95, 0, 0, 0.0, 0.0), "out"),
            (0.3, stage(0.0, 0.5, 0.7, 0.5, 0, 0.1, 0.0)),
            (0.44, stage(0.0, 0.2, 0.35, 1.0, 0.3, 0.0, 0.08)),
            (0.6, stage(0.0, 0.04, 0.08, 1.0, 1.0, 0.0, 0.02)),
            (0.78, b)]
    return L.Clip("turn_l" if left else "turn_r", 0.78, keys, lag={"Head": 7.0, "LeftHand": 8.0, "RightHand": 8.0},
                  meta={"loop": False, "catchup": True, "degrees": th})


CLIPS = [
    ("idle", lambda A: idle_clip(A)),
    ("walk", lambda A: loco("walk", A, "walk")),
    ("run", lambda A: loco("run", A, "run")),
    ("windup", lambda A: windup_clip(A)),
    ("windup_hold", lambda A: hold_clip(A)),
    ("strike", lambda A: strike_clip(A)),
    ("stagger", lambda A: stagger_clip(A)),
    ("howl", lambda A: howl_clip(A)),
    ("air", lambda A: air_clip(A)),
    ("land", lambda A: land_clip(A)),
    ("death", lambda A: death_clip(A)),
    ("hit_front", lambda A: hit_clip(A, True)),
    ("hit_back", lambda A: hit_clip(A, False)),
    ("turn_l", lambda A: turn_clip(A, True)),
    ("turn_r", lambda A: turn_clip(A, False)),
    ("sprint", lambda A: loco("sprint", A, "sprint")),
    ("strike_b", lambda A: strike_b_clip(A)),
]


def build_all(arm, only=None, archs=None):
    rig = L.Rig(arm)
    data = {}
    made = {}
    sets = [(an, [(cn, (lambda fn=fn, A=A: fn(A))) for cn, fn in CLIPS]) for an, A in ARCH.items()]
    sets.append(("wanderer", W.clips()))                 # his own set: tools/blender/aaa/wanderer_anim.py
    for an, lst in sets:
        if archs and an not in archs:
            continue
        data[an] = {}
        for cn, fn in lst:
            if only and cn not in only:
                continue
            rig.clamp = 0.0
            rig.reach = 0.0
            clip = fn()
            clip.name = "%s_%s" % (an, cn)
            clip.bake(rig)
            made[clip.name] = clip
            m = {k: v for k, v in clip.meta.items() if k not in ("travel", "pendulum", "butt_ground", "air", "nofit")}
            m["length"] = round(clip.nframes / float(L.FPS), 4)
            if rig.clamp > 0.02:
                print("ANIM %s: ankle target out of reach by %.3f m" % (clip.name, rig.clamp))
            if rig.reach > 0.02:
                print("ANIM %s: a hand short of its target by %.3f m" % (clip.name, rig.reach))
            if getattr(clip, "sink", 0.0) > 0.03:
                print("ANIM %s: the legs ask the pelvis down %.3f m" % (clip.name, clip.sink))
            data[an][cn] = m
    return rig, made, data


def review(rig, made, out_dir, views=("side", "front"), sheets=None):
    """The numbers and contact sheets of every clip built (tools/blender/aaa/anim_review.py)."""
    os.makedirs(out_dir, exist_ok=True)
    fl = R.floor()
    R.props(rig.arm)
    lines = []
    nums = {}
    for nm, clip in made.items():
        tv = clip.meta.get("travel", (0.0, 0.0))
        sp = clip.meta.get("speed", 0.0) if clip.loop else 0.0
        travel = (tv[0] * sp, tv[1] * sp)
        m = R.measure(clip, travel)
        nums[nm] = m
        lines.append(R.fmt(nm, m))
        n = clip.nframes + (0 if clip.loop else 1)
        step = 1 if n <= 60 else (2 if n <= 120 else 3)       # slow clips: every 2nd / 3rd frame (the numbers use all)
        if sheets is None or nm.split("_", 1)[1] in sheets:
            R.sheet_both(rig, clip, os.path.join(out_dir, "%s.png" % nm), list(range(0, n, step)), travel=travel,
                         floor_obs=fl)
    with open(os.path.join(out_dir, "numbers.txt"), "w") as fh:
        fh.write("\n".join(lines) + "\n")
    with open(os.path.join(out_dir, "numbers.json"), "w") as fh:
        json.dump({k: {kk: vv for kk, vv in v.items()} for k, v in nums.items()}, fh, default=str)
    print("\n".join(lines))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    prev = argv[argv.index("--preview") + 1] if "--preview" in argv else None
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    archs = argv[argv.index("--arch") + 1].split(",") if "--arch" in argv else None
    rev = argv[argv.index("--review") + 1] if "--review" in argv else None
    no_export = "--no-export" in argv or bool(only) or bool(archs)     # a partial build never overwrites the library
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.fps = L.FPS
    scn.frame_start, scn.frame_end = 0, 300
    arm = skeleton.build()
    body = mannequin.build(arm)
    L.add_prop_bones(arm)                     # after the mannequin's weights: the props carry only the staff and lantern
    rig, made, data = build_all(arm, only, archs)
    if rev:
        review(rig, made, rev, sheets=argv[argv.index("--sheets") + 1].split(",") if "--sheets" in argv else None)
        if no_export:
            return
    for nm, clip in made.items():
        L.write_action(rig, clip)
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
    print("ANIM %d clips" % len(made))
    if prev:
        os.makedirs(prev, exist_ok=True)
        for nm, clip in made.items():
            n = clip.nframes
            frames = [round(n * i / 9.0) for i in range(10)] if not clip.loop else [round(n * i / 10.0) for i in range(10)]
            L.render_strip(rig, clip, os.path.join(prev, nm + "_side.png"), frames, "side", size=(200, 300))
            L.render_strip(rig, clip, os.path.join(prev, nm + "_three.png"), frames, "three", size=(200, 300))
    if no_export:
        return
    scn.render.fps = L.FPS
    out_blend = os.path.join(ROOT, "art", "blender", "aaa_anim.blend")
    out_glb = os.path.join(ROOT, "art", "models", "aaa", "anim_humanoid.glb")
    L.export_library(arm, out_glb)
    L.write_gd_data(os.path.join(ROOT, "core", "enemy", "aaa_clip_data.gd"), data)
    bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    print("ANIM wrote", out_glb)


main()
