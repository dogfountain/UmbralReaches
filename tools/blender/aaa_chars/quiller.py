"""The Quiller: one of the Ossuary dead that has learned to throw its own ribs. A dried, ash-dark husk starved to the bone
(the ribs, hips and joints standing out, a skull's face with sunken cheeks and sockets lit cold blue), hooded in a torn
burial shroud with a shroud mantle over the shoulders, a ragged loincloth, bone plates worn as armour (a scapula
pauldron on the left shoulder, a bracer of bone on the left forearm), a quiver of long curved ribs bristling over the
right shoulder on a strap across the chest, and a rib drawn in the right fist. Its skull is the weak point (quiller.gd:
the head socket, found between the eyes).
Built by tools/blender/aaa_char.py with the kit (tools/blender/aaa/live_kit.py)."""
import math

import bpy
import numpy as np
from mathutils import Vector

import aaa_wretch_live as W
import robed as R

PREFIX = "QL"
MACRO = {"gender": 0.8, "age": 0.7, "muscle": 0.35, "weight": 0.0, "height": 0.6, "proportions": 0.35}
TARGETS = dict(W.TARGETS)
TARGETS.update({"eyes/l-eye-push1-in": 1.0, "eyes/r-eye-push1-in": 1.0, "eyes/l-eye-push2-in": 0.8, "eyes/r-eye-push2-in": 0.8,
                "nose/nose-volume-decr": 0.8, "nose/nose-scale-depth-decr": 0.7, "mouth/mouth-lowerlip-volume-decr": 1.0,
                "mouth/mouth-upperlip-volume-decr": 1.0, "chin/chin-bones-incr": 1.0, "head/head-age-incr": 1.0,
                "neck/neck-trans-forward": 0.3, "torso/measure-shoulder-dist-incr": 0.3})
STARVE = 1.35
SKIN = 1.3
SKIN_TONE = ((0.045, 0.04, 0.038), (0.17, 0.15, 0.135))
GLOW = (0.6, 0.8, 1.0)
BODY_TEX = 2048
GEAR_TEX = 2048
SHROUD = ("robe", ((0.2, 0.185, 0.16), (0.34, 0.31, 0.265)))
BONE = ("bone", ((0.3, 0.27, 0.22), (0.62, 0.57, 0.47)))
MATERIALS = {"Hood": SHROUD, "Mantle": ("robe", ((0.17, 0.155, 0.135), (0.29, 0.265, 0.225))), "Loin": SHROUD,
             "Quiver": "leather", "Strap": "leather", "Quills": BONE, "Rib": BONE, "Bracer": BONE, "Pauldron": BONE,
             "Wraps": ("robe", ((0.22, 0.2, 0.17), (0.36, 0.33, 0.28))), "Claws": "claw"}
RATIOS = {"Body": 0.3, "Hood": 0.13, "Mantle": 0.14, "Loin": 0.14, "Quiver": 1.0, "Strap": 1.0, "Quills": 1.0, "Rib": 1.0,
          "Bracer": 1.0, "Pauldron": 1.0, "Wraps": 0.3, "Claws": 0.5, "Eyes": 0.45}
RIB_AXIS = Vector((0.0, -1.0, 0.0))


def extra(P, N, J):
    """The skull under the skin: deeper sockets, a harder cheekbone ridge, the jaw's line, and cracked dried skin."""
    D = np.zeros(len(P))
    for s in ("l", "r"):
        e = J[s + "-eye"]
        d = np.linalg.norm(P - (e + np.array([0, 0.005, 0])), axis=1)
        D += -0.004 * np.exp(-(d / 0.022) ** 2)
        cb = e + np.array([0.012 if s == "l" else -0.012, -0.005, -0.03])
        D += 0.0025 * np.exp(-(np.linalg.norm(P - cb, axis=1) / 0.014) ** 2)
    jaw = J["jaw"]
    for s in (1, -1):
        d, _ = _seg(P, jaw + np.array([0, -0.02, -0.02]), jaw + np.array([s * 0.055, 0.05, 0.02]))
        D += 0.0018 * np.exp(-(d / 0.006) ** 2)
    return D


def _seg(P, a, b):
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1), t


def gear(K, P):
    import bmesh
    j = R.Jv(P)
    K.eyes(P, radius=0.0095, sink=0.006)
    K.claws(P, length=0.03, curl=0.01)
    K.hood(P + "_Hood", P, peak=0.03, brow=0.045, opening=(0.068, 0.092), seed=4.0)
    K.detail(bpy.data.objects[P + "_Hood"], "cloth", 0.0025, seed=4)
    K.drape(P + "_Mantle", P, j["neck"].z - 0.015, j["l-clavicle"].z - 0.26, margin=0.014, include_arms=True, flare=0.05,
            tear=1.1, holes=0.8, seed=4.0, rings=26, segs=64, frames=100, bending=0.15)
    K.detail(bpy.data.objects[P + "_Mantle"], "cloth", seed=5)
    pel = j["pelvis"].z
    K.garment_tube(P + "_Loin", P, pel + 0.05, j["l-knee"].z + 0.1, flare=0.08, cinch=1.0, seed=6.0, holes=1.1, subdiv=1)
    K.detail(bpy.data.objects[P + "_Loin"], "cloth", seed=6)
    # bone armour: a scapula pauldron on the left shoulder, a bracer on the left forearm
    sh = j["l-shoulder"]
    K.hard_plate(P + "_Pauldron", P, sh + Vector((0.01, 0.0, 0.04)), 0.085, offset=0.014, thickness=0.008, bevel=0.002)
    K.detail(bpy.data.objects[P + "_Pauldron"], "bone", 0.003)

    def keep_b(C, CN, Jd):
        d, t = K.seg_dist(C, Jd["l-elbow"], Jd["l-hand"])
        return (d < 0.06) & (t > 0.25) & (t < 0.85)
    K.shell(P + "_Bracer", P, keep_b, lambda Pv, N, Jd: K.along(N, 0.009), thickness=0.007, smooth=2, sub=1)
    K.detail(bpy.data.objects[P + "_Bracer"], "bone", 0.0025)
    # the quiver on the back, its mouth over the right shoulder; the strap across the chest
    Q, _ = K.body_arrays(P)
    back_y = float(Q[(np.abs(Q[:, 2] - j["spine-1"].z) < 0.02) & (np.abs(Q[:, 0]) < 0.05)][:, 1].max())
    bot = Vector((0.1, back_y + 0.06, pel + 0.12))
    top = Vector((-0.13, back_y + 0.07, j["l-clavicle"].z + 0.06))
    ax = (top - bot).normalized()
    qm = bmesh.new()
    K.lathe_bm(qm, [(0.0, -0.01), (0.04, 0.0), (0.05, 0.03), (0.052, 0.3), (0.056, 0.45), (0.06, (top - bot).length),
                    (0.055, (top - bot).length + 0.004)], bot, ax, segs=16)
    for t in (0.1, 0.25, 0.4):
        K.lathe_bm(qm, [(0.054, t - 0.012), (0.06, t), (0.054, t + 0.012)], bot, ax, segs=16, cap=False)
    K.mesh_obj(P + "_Quiver", qm)
    K.detail(bpy.data.objects[P + "_Quiver"], "leather")
    sm = bmesh.new()
    K.strap(None, P, [j["r-clavicle"] + Vector((0, -0.04, 0.03)), Vector((-0.02, -0.25, j["spine-2"].z)), Vector((0.14, -0.2, pel + 0.1))],
            width=0.04, off=0.004, thick=0.005, steps=40, bm=sm)
    K.strap(None, P, [j["r-clavicle"] + Vector((0, 0.04, 0.03)), Vector((-0.02, 0.3, j["spine-2"].z)), Vector((0.14, 0.25, pel + 0.1))],
            width=0.04, off=0.004, thick=0.005, steps=40, bm=sm)
    K.mesh_obj(P + "_Strap", sm, smooth=False)
    # the quills: long curved ribs standing from the quiver's mouth, fanned
    rng = np.random.default_rng(9)
    s1, s2 = K._frame(ax)
    qq = bmesh.new()
    for k in range(11):
        a = 2 * math.pi * k / 11 + rng.uniform(-0.3, 0.3)
        base = top - ax * 0.18 + (s1 * math.cos(a) + s2 * math.sin(a)) * 0.03
        L = rng.uniform(0.38, 0.55)
        bend = (s1 * math.cos(a) + s2 * math.sin(a)) * rng.uniform(0.05, 0.1)
        pts = [base + ax * (L * i / 10) + bend * (i / 10) ** 2 for i in range(11)]
        K.tube_bm(qq, pts, [0.013 * (1 - 0.8 * (i / 10)) + 0.0015 for i in range(11)], sides=6)
    K.mesh_obj(P + "_Quills", qq)
    K.detail(bpy.data.objects[P + "_Quills"], "bone")
    # the drawn rib in the right fist: a curved shard, its point forward
    g = R.grip(P)
    rb = bmesh.new()
    pts = [g + RIB_AXIS * (-0.18 + 0.62 * i / 12) + Vector((0, 0, 0.05 * math.sin(math.pi * i / 12))) for i in range(13)]
    K.tube_bm(rb, pts, [0.015 * (1 - 0.8 * (i / 12) ** 1.5) + 0.0015 for i in range(13)], sides=7)
    K.mesh_obj(P + "_Rib", rb)
    K.detail(bpy.data.objects[P + "_Rib"], "bone")
    K.bandage(P + "_Wraps", P, seed=9.0)
    K.detail(bpy.data.objects[P + "_Wraps"], "weave")
    return ([P + "_Hood", P + "_Mantle", P + "_Loin", P + "_Bracer", P + "_Pauldron", P + "_Strap", P + "_Wraps"],
            {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)})


def rig_extra(K, P):
    """The right hand closed round the drawn rib, which rides Prop_hand_r."""
    g = R.grip(P)
    K.fist(P, g)
    K.add_prop_bone("Prop_hand_r", "RightHand", g, g + RIB_AXIS * 0.08)
    K.bind_rigid({P + "_Rib": lambda p: "Prop_hand_r"})


def gear_binders(K, P):
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P),
                  P + "_Quiver": K.nearest_bone(["UpperChest"]),
                  P + "_Quills": K.nearest_bone(["UpperChest"])}
