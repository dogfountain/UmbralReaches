"""The Chanter (core/enemy/chanter.gd): a robed, hooded wretch, starved thin under grave-dark rags, green-eyed. Its build
is its old recipe's (aaa_chars/chanter.py); a monk's robe gone black-green and torn off at the shins, its cowl deep, and
from its old model the bone staff through the right fist with the iron cage and the corpse-light at its head (Prop_staff:
the game's weak point and the origin of its sigil), the rope belt and the bone charms hung from it. The corpse-light has
got into it: a lit crack weeps from each eye, and the veins of the hand that holds the staff are lit."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "aaa_chars"))   # (the old recipe imports its neighbour, robed)
from aaa_foes import _robed as R  # noqa: E402

ROBE = (0.15, 0.17, 0.135)
SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.33, 0.39, 0.34), "bruise": (0.15, 0.2, 0.19), "glow": (0.45, 1.0, 0.3),
    "skirt_half": 0.14, "body": 0.38, "claws": 0.024, "props": ("G_Staff", "G_Cage", "G_Light", "G_Charms", "G_Belt"), "prop_ref": "Hips", "clear": ("G_Robe",),
    "hood": (0.42, 0.7),
    "pieces": [("Hood", "donitz_monk_robe_hood", 0.3, ROBE, "head", None),
               ("Robe", "donitz_monk_robe", 0.37, ROBE, "skirt hide", ("calf_l", -0.2))],
}


def skin(c):
    p, P, smooth = c["p"], c["P"], c["smooth"]
    c["rough"] += 0.22                                       # grave-dry, not wet
    # the weeping: from under each eye down the cheek to the jaw's edge, a little crooked, dark-lipped, lit along its core
    eye = P["lid_l"]
    z1, z0 = eye.z - 0.014, R.face(c)["chin"] + 0.012
    t = (z1 - p[:, 2]) / (z1 - z0)
    on = ((t > 0.0) & (t < 1.0) & (p[:, 1] < eye.y + 0.03)) * smooth(0.0, 0.08, t) * smooth(0.0, 0.35, 1.0 - t)
    dx = np.abs(p[:, 0]) - (abs(eye.x) + 0.004 * np.sin(t * 9.0) + 0.006 * t)
    core = np.exp(-(dx / 0.0016) ** 2) * on
    lip = np.exp(-(dx / 0.006) ** 2) * on
    c["col"] *= (1.0 - 0.6 * lip)[:, None]
    c["height"] += 0.2 * np.exp(-((np.abs(dx) - 0.005) / 0.003) ** 2) * on - 0.45 * core
    c["ao"] *= 1.0 - 0.4 * core
    c["glow"] += core * (0.55 + 0.45 * c["noise3"](p, 90.0, 3.0))
    # the staff hand: its veins lit, fading up the forearm
    hand, elbow = np.array(P["hand_r"], np.float32), np.array(P["lowerarm_r"], np.float32)
    i = np.nonzero((p[:, 0] < 0.0) & (np.linalg.norm(p - hand, axis=1) < 0.3))[0]
    q = p[i]
    m = 1.0 - smooth(0.1, 0.3, np.linalg.norm(q - hand, axis=1))
    along = (hand - elbow) / np.linalg.norm(hand - elbow)
    run = q - np.outer((q - hand) @ along, along) * 0.72     # (the noise drawn out along the arm: veins run to the knuckles, they do not ring)
    vein = (1.0 - smooth(0.0, 0.02, np.abs(c["fbm"](run, 30.0, 41.0, 3) - 0.5))) * m
    c["col"][i] *= (1.0 - 0.5 * vein)[:, None]
    c["glow"][i] += 0.75 * vein * (0.6 + 0.4 * c["noise3"](q, 60.0, 8.0))


def fit(name, o, P):
    if name == "Robe":
        R.one_sleeve(o)


def cut(h, P):
    R.bare(h, R.TRUNK, P["calf_l"].z + 0.1, P["neck_01"].z - 0.05)
    R.behind(h, P["lid_l"].y + 0.055, P["neck_01"].z - 0.02)


def sparse(h):
    R.thin(h, [(R.FACE, 0.55), (R.HANDS, 0.33), (R.FEET, 0.25), (None, 0.38)])


def gear(arm, objs):
    robe = R.named(objs, "G_Robe")
    cloth = R.tree([robe])
    from aaa_foes import _carried as K
    for n in ("G_Belt", "G_Charms"):
        R.lift(R.named(objs, n), cloth, 0.003)
        K.on_skin(R.named(objs, n), robe)                   # (the rope and its charms move as the robe under them does)
