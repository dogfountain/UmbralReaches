"""The Gaunt: a long-shanked hollowed one that hunts by hit-and-run. Taller and thinner than the Wretch, stretched limbs,
a ribcage like a cage, hands to the knees, bone-pale grey skin; a ragged shroud clinging to the head and shoulders, a
torn loincloth, the wrists bound in cloth (bound-handed), long horn claws, ember eyes (core/enemy/gaunt.gd)."""
import numpy as np

import aaa_wretch_live as W

PREFIX = "GA"
MACRO = {"gender": 0.8, "age": 0.72, "muscle": 0.1, "weight": 0.0, "height": 0.62, "proportions": 0.1}
GROUND = True
TARGETS = dict(W.TARGETS)
TARGETS.update({
    "arms/measure-lowerarm-length-incr": 1.0, "arms/measure-upperarm-length-incr": 0.8,
    "legs/upperlegs-height-incr": 0.6, "legs/lowerlegs-height-incr": 0.8,
    "neck/measure-neck-height-incr": 0.7, "neck/measure-neck-circ-decr": 1.0,
    "torso/torso-scale-horiz-decr": 0.45, "torso/measure-waist-circ-decr": 1.0, "torso/torso-scale-depth-decr": 0.7,
    "hip/hip-scale-horiz-decr": 0.4, "head/head-scale-vert-incr": 0.35, "head/head-oval": 0.6,
    "chin/chin-jaw-drop-incr": 0.5, "mouth/mouth-lowerlip-volume-decr": 1.0, "mouth/mouth-upperlip-volume-decr": 0.8,
    "nose/nose-scale-depth-incr": 0.3, "nose/nose-hump-incr": 0.8, "nose/nose-width1-decr": 0.6,
    "forehead/forehead-temple-decr": 1.0, "cheek/l-cheek-bones-incr": 1.0, "cheek/r-cheek-bones-incr": 1.0,
})
for _s in ("l", "r"):
    TARGETS.update({
        f"hands/{_s}-hand-fingers-length-incr": 1.0, f"hands/{_s}-hand-scale-incr": 0.8,
        f"hands/{_s}-hand-fingers-diameter-decr": 1.0, f"arms/{_s}-lowerarm-muscle-decr": 0.6,
        f"legs/{_s}-lowerleg-muscle-decr": 0.8, f"legs/{_s}-upperleg-muscle-decr": 0.8,
        f"eyes/{_s}-eye-push1-in": 1.0, f"eyes/{_s}-eye-bag-incr": 1.0,
    })
STARVE = 1.45
SKIN = 1.1
SKIN_TONE = ((0.075, 0.08, 0.09), (0.21, 0.205, 0.2))         # dark at night: the eyes carry it


def extra(P, N, J):
    """Deeper than the Wretch: the hip crests and the iliac hollow, the collarbones standing off, a cage of the lowest
    ribs at the sides, the sternum's notch, and old weals across the back."""
    x, y, z = P.T
    D = np.zeros(len(P))
    pel = J["pelvis"][2]
    for s in (1, -1):
        c = np.array([s * 0.10, J["pelvis"][1] - 0.04, pel + 0.07])
        D += 0.004 * np.exp(-(np.linalg.norm(P - c, axis=1) / 0.022) ** 2)
        D -= 0.004 * np.exp(-(np.linalg.norm(P - (c + np.array([-s * 0.04, -0.02, -0.05])), axis=1) / 0.03) ** 2)
    back = y > J["spine-2"][1] + 0.02
    for i in range(5):
        zz = J["spine-1"][2] - 0.04 - i * 0.07
        D -= 0.0012 * back * np.exp(-((z - zz + 0.25 * x * (1 if i % 2 else -1)) / 0.004) ** 2) * (np.abs(x) < 0.12)
    return D


GLOW = (1.0, 0.5, 0.16)
BODY_TEX = 2048
GEAR_TEX = 1024
SHROUD = ((0.06, 0.056, 0.05), (0.2, 0.18, 0.155))
LOIN = ((0.07, 0.055, 0.04), (0.22, 0.17, 0.12))
LINEN = ((0.1, 0.092, 0.08), (0.26, 0.235, 0.2))
MATERIALS = {"Claws": "claw"}
RATIOS = {"Body": 0.5, "Shroud": 0.4, "Loin": 0.5, "Wraps": 0.32, "Band": 0.4, "Claws": 0.55, "Eyes": 0.45}


def gear(K, P):
    import bpy
    J = K.joints_v(P)
    K.eyes(P)
    K.claws(P, length=0.045, curl=0.016)
    # the shroud: cloth over the skull pinned at the neck, fallen onto the head and shoulders (simulated)
    K.hood(P + "_Shroud", P, drop=0.24, back=0.22, offset=0.01, puff=0.02, flare=0.22, loose=1.0, cowl=(1.22, 1.18, 1.2),
           point=0.02, folds=0.004, nfold=13, tear=1.6, holes=1.0, seed=2.0, thickness=0.003, sim=90,
           pin_band=(-0.04, 0.03), bending=0.15)
    K.relax_edges(P + "_Shroud")
    import aaa_mats as M
    M.assign(bpy.data.objects[P + "_Shroud"], "worn_cloth", SHROUD)
    pel = J["pelvis"].z
    K.garment_tube(P + "_Loin", P, pel + 0.035, pel - 0.3, flare=0.1, tear=1.6, holes=0.0, seed=4.0, cinch=0.98)
    K.relax_edges(P + "_Loin")
    M.assign(bpy.data.objects[P + "_Loin"], "worn_cloth", LOIN)
    # the bound hands: bandage strips wound over the wrists, and over the shins
    K.bandages(P + "_Wraps", P, (("elbow", "hand", 0.66, 0.97), ("knee", "ankle", 0.7, 0.96)), width=0.04, overlap=0.4, lift=0.0012, seed=1.5)
    M.assign(bpy.data.objects[P + "_Wraps"], "worn_cloth", LINEN)
    lz = max(v.co.z for v in bpy.data.objects[P + "_Loin"].data.vertices)
    K.torso_band(P + "_Band", P, lz - 0.03, lz + 0.03, turns=1.6, width=0.035, seed=1.0)
    M.assign(bpy.data.objects[P + "_Band"], "worn_cloth", LOIN)
    return [P + "_Shroud", P + "_Loin", P + "_Wraps", P + "_Band"], {P + "_Eyes": K.eye_bone, P + "_Claws": K.finger_tip_bone(P)}
