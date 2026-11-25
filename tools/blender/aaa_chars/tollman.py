"""The Tollman: a hooded bell-ringer in the Chanter's rags, brown and road-worn where the Chanter is grave-dark, an old
man gone hollow with ember-gold eyes. A torn robe, a tunic with bell sleeves, a deep hood, a mantle with small iron
bells sewn along its hem, a rope belt; in the right fist a hand-bell of black iron (a wooden grip with a pommel, a flared
bell with a rolled lip, bands and a clapper). The bell is its own mesh, weighted to an added Prop_hand_r bone on the right
hand and exported as the node "Bell": tollman.gd finds it, hangs it from the fist and swings it while it tolls; the
bell is its weak point.
Built by tools/blender/aaa_char.py with the kit (tools/blender/aaa/live_kit.py)."""
import math

import bpy
import numpy as np
from mathutils import Vector

import robed as R

PREFIX = "TL"
MACRO = {"gender": 0.85, "age": 0.95, "muscle": 0.3, "weight": 0.2, "height": 0.66, "proportions": 0.35}
TARGETS = {
    "head/head-age-incr": 1.0, "head/head-fat-decr": 0.8, "cheek/l-cheek-volume-decr": 0.8, "cheek/r-cheek-volume-decr": 0.8,
    "cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6, "eyes/l-eye-bag-incr": 1.0, "eyes/r-eye-bag-incr": 1.0,
    "eyes/l-eye-push1-in": 0.5, "eyes/r-eye-push1-in": 0.5, "nose/nose-hump-incr": 0.8, "nose/nose-point-down": 0.6,
    "nose/nose-scale-vert-incr": 0.5, "nose/nose-volume-incr": 0.3, "mouth/mouth-angles-down": 0.8,
    "mouth/mouth-lowerlip-volume-decr": 0.6, "mouth/mouth-upperlip-volume-decr": 0.6, "chin/chin-prominent-incr": 0.5,
    "chin/chin-height-incr": 0.3, "forehead/forehead-temple-decr": 0.8, "neck/neck-trans-forward": 0.9,
    "neck/measure-neck-circ-decr": 0.6, "torso/torso-muscle-pectoral-decr": 0.6, "stomach/stomach-pregnant-decr": 0.6,
    "ears/l-ear-scale-incr": 0.6, "ears/r-ear-scale-incr": 0.6, "ears/l-ear-lobe-incr": 0.8, "ears/r-ear-lobe-incr": 0.8,
}
for _s in ("l", "r"):
    TARGETS.update({f"arms/{_s}-upperarm-fat-decr": 0.8, f"arms/{_s}-lowerarm-fat-decr": 0.8,
                    f"hands/{_s}-hand-fingers-length-incr": 0.6, f"hands/{_s}-hand-scale-incr": 0.35,
                    f"legs/{_s}-upperleg-fat-decr": 0.6, f"legs/{_s}-lowerleg-fat-decr": 0.6})
STARVE = 0.55
SKIN = 1.15
SKIN_TONE = ((0.11, 0.1, 0.095), (0.3, 0.27, 0.25))
GLOW = (1.0, 0.72, 0.25)
BODY_TEX = 2048
GEAR_TEX = 2048
ROBE = ("robe", ((0.12, 0.095, 0.066), (0.22, 0.175, 0.12)))
MATERIALS = {"Robe": ROBE, "Tunic": ("robe", ((0.1, 0.08, 0.055), (0.18, 0.145, 0.1))), "Hood": ROBE,
             "Mantle": ("robe", ((0.08, 0.064, 0.045), (0.15, 0.12, 0.085))), "Belt": "rope", "Bells": "iron",
             "Bell": ("iron", ((0.035, 0.033, 0.032), (0.14, 0.13, 0.12))), "Claws": "claw"}
# photoscanned detail over the previews (scan_mats.py): part -> (ambientCG set, tiles per metre, bump[, colour mix])
SCAN = {"High": ("Leather008", 14.0, 0.3, 0.25), "Robe": ("Fabric083", 5.0, 0.7), "Tunic": ("Fabric083", 5.0, 0.7),
        "Hood": ("Fabric085", 5.0, 0.6), "Mantle": ("Fabric085", 5.0, 0.7), "Belt": ("Rope001", 10.0, 0.6),
        "Bells": ("Metal064", 8.0, 0.5), "Bell": ("Metal055A", 6.0, 0.6)}
RATIOS = {"Body": 0.26, "Robe": 0.13, "Tunic": 0.14, "Hood": 0.11, "Mantle": 0.14, "Belt": 0.2, "Bells": 0.6,
          "Bell": 1.0, "Claws": 0.5, "Eyes": 0.45}
NODE_NAMES = {"Bell": "Bell"}
AXIS = Vector((0.0, 1.0, 0.0))                       # the bell hangs behind the fist at rest (below it when the arm rises)


def gear(K, P):
    import bmesh
    K.eyes(P, radius=0.0105)
    K.claws(P, length=0.022, curl=0.008)
    cloth, waist = R.robe_set(K, P, seed=7.0, hood_kw={"peak": 0.04, "brow": 0.055})
    K.rope_belt(P + "_Belt", P, waist + 0.005)
    j = R.Jv(P)
    # small iron bells sewn along the mantle's front hem
    mantle = bpy.data.objects[P + "_Mantle"]
    zs = np.array([v.co.z for v in mantle.data.vertices])
    V = np.array([v.co[:] for v in mantle.data.vertices])
    bm = bmesh.new()
    for k, x in enumerate((-0.16, -0.1, -0.04, 0.03, 0.09, 0.15)):
        sel = (np.abs(V[:, 0] - x) < 0.02) & (V[:, 1] < j["neck"][1])
        if not sel.any():
            continue
        lo = V[sel][np.argmin(V[sel][:, 2])]
        top = Vector(lo) + Vector((0, -0.006, 0.0))
        K.tube_bm(bm, [top + Vector((0, 0, 0.012)), top], 0.0018, sides=4)
        K.lathe_bm(bm, [(0.002, 0.0), (0.007, 0.004), (0.011, 0.018), (0.014, 0.028), (0.012, 0.031)], top, (0, 0, -1), segs=10)
    K.mesh_obj(P + "_Bells", bm)
    # the hand-bell: grip through the fist, pommel forward, the bell behind
    g, a = R.grip(P), AXIS
    bb = bmesh.new()
    K.lathe_bm(bb, [(0.0005, -0.115), (0.02, -0.11), (0.026, -0.095), (0.02, -0.08), (0.017, -0.07), (0.019, 0.0),
                    (0.017, 0.055), (0.024, 0.065), (0.03, 0.075)], g, a, segs=14)
    for t in (-0.045, -0.015, 0.015, 0.04):                                         # leather wrap on the grip
        K.lathe_bm(bb, [(0.0205, t), (0.0215, t + 0.006), (0.0205, t + 0.012)], g, a, segs=14, cap=False)
    prof = [(0.03, 0.075), (0.045, 0.09), (0.052, 0.12), (0.055, 0.16), (0.064, 0.2), (0.08, 0.235), (0.094, 0.255),
            (0.1, 0.268), (0.096, 0.272), (0.085, 0.262), (0.075, 0.24), (0.05, 0.2), (0.035, 0.14), (0.02, 0.1)]
    K.lathe_bm(bb, prof, g, a, segs=32)
    for t, r in ((0.13, 0.056), (0.215, 0.073)):
        K.lathe_bm(bb, [(r, t - 0.006), (r + 0.006, t), (r, t + 0.006)], g, a, segs=32, cap=False)
    K.tube_bm(bb, [g + a * 0.12, g + a * 0.235], 0.005, sides=6)
    K.blob_bm(bb, g + a * 0.25, (0.024, 0.024, 0.024), segs=12, rings=8)
    K.mesh_obj(P + "_Bell", bb)
    K.detail(bpy.data.objects[P + "_Bell"], "iron", 0.0012)
    return cloth + [P + "_Belt"], {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)}


def gear_binders(K, P):
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P), P + "_Bells": K.nearest_bone(["UpperChest"])}


def rig_extra(K, P):
    """Prop_hand_r at the fist (the bell's pivot), on the right hand; the bell rides it."""
    K.skirt_weights(P + "_Robe", P, hips_keep=0.15, side_w=0.045)   # one cloth on the hips and both legs, the legs leading
    g = R.grip(P)
    K.fist(P, g)
    K.add_prop_bone("Prop_hand_r", "RightHand", g, g + AXIS * 0.08)
    K.bind_rigid({P + "_Bell": lambda p: "Prop_hand_r"})
