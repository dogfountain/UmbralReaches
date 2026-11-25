"""The Chanter: a robed, hooded wretch, starved thin under dark rags, with a bone staff caging a corpse-light (green).
A torn robe from the waist, a tunic with drooping bell sleeves, a deep hood with a peak and an overhanging brow (the face a
pale blank in its shadow, the eyes green), a mantle simulated over the shoulders, a rope belt hung with bone charms. The
staff is a bone shaft through the right fist, an iron cage at its head round the light (chanter.gd's weak point and the
origin of its sigil and its thread: the Prop_staff bone marks it; chanter.gd's Kin_glow_hand_r is put there).
Built by tools/blender/aaa_char.py with the kit (tools/blender/aaa/live_kit.py)."""
import math

import bpy
import numpy as np
from mathutils import Vector

import aaa_wretch_live as W
import robed as R

PREFIX = "CH"
MACRO = {"gender": 0.7, "age": 0.75, "muscle": 0.15, "weight": 0.05, "height": 0.62, "proportions": 0.3}
TARGETS = dict(W.TARGETS)
TARGETS.update({"neck/neck-trans-forward": 0.7, "head/head-scale-vert-incr": 0.2, "nose/nose-scale-vert-incr": 0.4,
                "chin/chin-height-incr": 0.4})
STARVE = 0.85
SKIN = 1.1
SKIN_TONE = ((0.09, 0.105, 0.125), (0.27, 0.3, 0.34))
GLOW = (0.45, 1.0, 0.3)
GLOAM = (0.45, 1.0, 0.28)
BODY_TEX = 2048
GEAR_TEX = 2048
REVIEW_NO_SHADOW = ("Staff", "Cage", "Light")
GLOW_PARTS = {"Light": ((0.3, 0.85, 0.16), 1.6)}
ROBE = ("robe", ((0.06, 0.066, 0.056), (0.12, 0.13, 0.105)))
MATERIALS = {"Robe": ROBE, "Tunic": ROBE, "Hood": ROBE, "Mantle": ("robe", ((0.05, 0.055, 0.047), (0.1, 0.108, 0.088))),
             "Belt": "rope", "Charms": "bone", "Staff": "bone", "Cage": "iron", "Claws": "claw"}
# photoscanned detail over the previews (scan_mats.py): part -> (ambientCG set, tiles per metre, bump[, colour mix])
SCAN = {"High": ("Leather008", 14.0, 0.3, 0.25), "Robe": ("Fabric085", 5.0, 0.7), "Tunic": ("Fabric085", 5.0, 0.7),
        "Hood": ("Fabric085", 5.0, 0.6), "Mantle": ("Fabric083", 5.0, 0.7), "Belt": ("Rope001", 10.0, 0.6), "Cage": ("Metal041A", 8.0, 0.5)}
RATIOS = {"Body": 0.3, "Robe": 0.13, "Tunic": 0.14, "Hood": 0.11, "Mantle": 0.14, "Belt": 0.2, "Charms": 0.6,
          "Staff": 1.0, "Cage": 1.0, "Claws": 0.5, "Eyes": 0.45, "Light": 1.0}


def _staff_axis():
    return Vector((0.0, -1.0, 0.0))                 # along the thumb (forward at rest; up when the forearm rises)


def _tip(P):
    return R.grip(P) + _staff_axis() * 0.56


def gear(K, P):
    import bmesh
    K.eyes(P, radius=0.011)
    K.claws(P, length=0.024, curl=0.009)
    cloth, waist = R.robe_set(K, P, seed=1.0, hood_kw={"peak": 0.06}, robe_relax=4, robe_bending=0.3)
    K.rope_belt(P + "_Belt", P, waist + 0.005)
    j = R.Jv(P)
    # bone charms on cords from the belt (left hip)
    cm = bmesh.new()
    ring = K.body_ring(P, waist, 0.02, 0.3)
    for k, idx in enumerate((5, 7, 9, 11, 41)):
        top = ring[idx % len(ring)]
        bot = top + Vector((0.0, -0.01, -0.12 - 0.04 * (k % 2)))
        K.tube_bm(cm, [top, top.lerp(bot, 0.5) + Vector((0, -0.006, 0)), bot], 0.0022, sides=4)
        K.blob_bm(cm, bot + Vector((0, 0, -0.02)), (0.012, 0.008, 0.024), segs=8, rings=6, lumpy=0.25, seed=k)
    K.mesh_obj(P + "_Charms", cm)
    # the staff: a knotted bone shaft through the fist, the cage at its head, the light inside
    g, ax = R.grip(P), _staff_axis()
    side = Vector((1, 0, 0))
    sm = bmesh.new()
    pts = [g + ax * (0.57 - 0.85 * i / 18) + side * 0.006 * math.sin(i * 1.3) + Vector((0, 0, 0.005 * math.sin(i * 0.7))) for i in range(19)]
    K.tube_bm(sm, pts, [0.017 + 0.004 * math.sin(i * 1.9) + (0.006 if i in (4, 11) else 0.0) for i in range(19)], sides=9)
    K.mesh_obj(P + "_Staff", sm)
    K.detail(bpy.data.objects[P + "_Staff"], "bone")
    tip = _tip(P)
    up = Vector((0, 0, 1))
    cg = bmesh.new()
    for k in range(5):
        a = 2 * math.pi * k / 5
        off = side * math.cos(a) + up * math.sin(a)
        K.tube_bm(cg, [tip + ax * 0.02 + off * 0.02, tip - ax * 0.03 + off * 0.055, tip - ax * 0.1 + off * 0.06,
                       tip - ax * 0.16 + off * 0.03, tip - ax * 0.19 + off * 0.005], 0.0045, sides=5)
    K.tube_bm(cg, [tip - ax * 0.05 + (side * math.cos(a) + up * math.sin(a)) * 0.058 for a in np.linspace(0, 2 * math.pi, 17)[:-1]],
              0.004, sides=5, closed=True)
    K.mesh_obj(P + "_Cage", cg)
    K.detail(bpy.data.objects[P + "_Cage"], "iron")
    lm = bmesh.new()
    K.blob_bm(lm, tip - ax * 0.085, (0.04, 0.05, 0.04), segs=14, rings=10, lumpy=0.2, seed=3.0)
    K.mesh_obj(P + "_Light", lm)
    return cloth + [P + "_Belt"], {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)}


def gear_binders(K, P):
    return None, {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P), P + "_Charms": K.nearest_bone(["Hips"])}


def rig_extra(K, P):
    """Prop_staff (its head at the light: chanter.gd's tip and weak point) on the right hand; the staff, cage and light ride it."""
    K.skirt_weights(P + "_Robe", P, hips_keep=0.15, side_w=0.045)   # one cloth on the hips and both legs, the legs leading
    K.fist(P, R.grip(P))
    tip = _tip(P) - _staff_axis() * 0.085
    K.add_prop_bone("Prop_staff", "RightHand", tip, tip + _staff_axis() * 0.08)
    K.bind_rigid({P + "_Staff": lambda p: "Prop_staff", P + "_Cage": lambda p: "Prop_staff", P + "_Light": lambda p: "Prop_staff"})
