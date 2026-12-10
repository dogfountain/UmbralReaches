"""The Wretch (core/enemy/wretch.gd): a hollowed person, starved to the ribs. Its build is its old recipe's
(aaa_chars/wretch.py); ashen and bare to the hips, the cage and the spine standing through the skin, a sackcloth kilt
torn off at the knee and tied with its rope (the monk's robe from the waist down), wrists and shins bound in linen
(painted into the skin: the old model's were loose coils), horn claws, ember eyes."""
import aaa_folk as F
from . import _hollowed as H

LINEN = (0.46, 0.39, 0.27)
SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.52, 0.5, 0.47), "bruise": (0.43, 0.33, 0.33), "glow": (1.0, 0.42, 0.1),
    "body": 0.45, "claws": 0.03,
    "pieces": [("Kilt", "donitz_monk_robe", 0.45, (0.36, 0.3, 0.2), "skirt hide", ("calf_l", 0.0))],
}


def fit(name, o, P):
    """The kilt is the robe's skirt and its rope: the cape, the sleeves and all above the knot are gone."""
    z = P["pelvis"].z
    H.keep(o, lambda lo, hi: lo[0] < 0.08 and hi[0] > -0.08 and lo[2] < z + 0.2, z + 0.145)
    F.girth(o, z, z + 0.3, P["pelvis"].y, 0.006)                     # (cinched skin-tight, the thinned body showed through it)
    H.soften(o, P["calf_l"].z - 0.14)


def skin(c):
    H.starve(c, 1.0)
    c["rough"] += 0.14                                               # dry as ash
    c["col"] *= (1.0 + 0.25 * c["smooth"](c["P"]["neck_01"].z, c["P"]["neck_01"].z + 0.08, c["p"][:, 2]))[:, None]     # (the builder's blotch sat on the whole head: a dark face on a pale body)
    for i, s in enumerate("lr"):
        H.bind(c, "lowerarm_" + s, "hand_" + s, 0.55, 0.98, LINEN, 1.0 + i)
        H.bind(c, "calf_" + s, "foot_" + s, 0.62, 0.97, LINEN, 5.0 + i)


def gear(arm, objs):
    by = {o.name: o for o in objs}
    top = max(v.co.z for v in by["G_Kilt"].data.vertices) - 0.03
    H.unseen(by["G_Body"], ("Hips", "Spine", "LeftUpperLeg", "RightUpperLeg"), lambda p: 0.8 < p.z < top and abs(p.x) < 0.3)
