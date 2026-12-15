"""The Tollman (core/enemy/tollman.gd): a hooded bell-ringer, an old man gone hollow, brown and road-worn, ember-gold eyed.
Its build is its old recipe's (aaa_chars/tollman.py); a monk's robe the colour of the road, frayed at the ankles, its cowl
up, and from its old model the hand-bell of black iron in the right fist (the mesh node "Bell" on Prop_hand_r: tollman.gd
hangs and swings it, its weak point), the small iron bells sewn along the cape's hem and the rope belt. Its mouth is sewn
shut (the bell speaks for it), ember light behind the seam."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "aaa_chars"))   # (the old recipe imports its neighbour, robed)
from aaa_foes import _robed as R  # noqa: E402

ROBE = (0.25, 0.19, 0.125)
MOUTH = 0.05         # the lips' line over the chin's underside, metres (R.face)
SPEC = {
    "skin": "onlytheghosts_old_eurasian_male", "flesh": (0.36, 0.3, 0.25), "bruise": (0.3, 0.16, 0.12), "glow": (1.0, 0.72, 0.25),
    "skirt_half": 0.2, "body": 0.38, "claws": 0.022, "props": ("Bell", "G_Bells", "G_Belt"), "prop_ref": "Hips", "clear": ("G_Robe",), "hood": (0.55, 0.7),
    "pieces": [("Hood", "donitz_monk_robe_hood", 0.3, ROBE, "head", None),
               ("Robe", "donitz_monk_robe", 0.34, ROBE, "skirt hide", ("foot_l", 0.1))],
}


def skin(c):
    p, P, smooth = c["p"], c["P"], c["smooth"]
    c["rough"] += 0.08                                       # weathered, not wet
    f = R.face(c)
    zm = f["chin"] + MOUTH
    i = np.nonzero((np.abs(p[:, 0]) < 0.04) & (np.abs(p[:, 2] - zm) < 0.03) & (p[:, 1] < P["lid_l"].y + 0.03))[0]
    q = p[i]
    x, dz = q[:, 0], q[:, 2] - zm
    wide = smooth(0.031, 0.026, np.abs(x))
    seam = np.exp(-(dz / 0.0016) ** 2) * wide
    pucker = np.exp(-(dz / 0.009) ** 2) * wide
    cord = (np.abs((x / 0.0068) % 1.0 - 0.5) < 0.11) * (np.abs(dz) < 0.011) * (np.abs(x) < 0.027)
    c["col"][i] *= (1.0 - 0.45 * pucker)[:, None]
    c["col"][i] = c["col"][i] * (1.0 - cord[:, None]) + np.array((0.05, 0.04, 0.03), np.float32) * cord[:, None]
    c["height"][i] += 0.3 * cord - 0.4 * seam * (1.0 - cord)
    c["ao"][i] *= 1.0 - 0.4 * seam
    c["glow"][i] += 0.6 * seam * (1.0 - cord) * (0.5 + 0.5 * c["noise3"](q, 80.0, 5.0))


def fit(name, o, P):
    if name == "Robe":
        R.one_sleeve(o)


def cut(h, P):
    R.bare(h, R.TRUNK, P["calf_l"].z + 0.1, P["neck_01"].z - 0.05)
    R.behind(h, P["lid_l"].y + 0.055, P["neck_01"].z - 0.02)


def sparse(h):
    R.thin(h, [(R.FACE, 0.55), (R.HANDS, 0.33), (R.FEET, 0.25), (None, 0.38)])


def gear(arm, objs):
    b = arm.data.bones
    z = {n.name: n.head_local.z for n in b}
    robe = R.named(objs, "G_Robe")
    R.hang(R.named(objs, "G_Bells"), robe, z["UpperChest"] + 0.04, b["Neck"].head_local.y - 0.02)
    belt = R.named(objs, "G_Belt")
    R.lift(belt, R.tree([robe]), 0.003)
    from aaa_foes import _carried as K
    K.on_skin(belt, robe)                                   # (the rope moves as the robe under it does: its knot hung off the robe in a stride)
