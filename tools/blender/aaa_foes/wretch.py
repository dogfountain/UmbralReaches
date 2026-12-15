"""The Wretch (core/enemy/wretch.gd): a hollowed person, starved to the ribs. Its build is its old recipe's
(aaa_chars/wretch.py); ashen and bare to the hips, the cage and the spine standing through the skin, a sackcloth kilt
torn off at the knee and tied with its rope (the monk's robe from the waist down), wrists and shins bound in linen
(painted into the skin: the old model's were loose coils), horn claws, ember eyes."""
import aaa_folk as F
from . import _hollowed as H

LINEN = (0.46, 0.39, 0.27)
KILT = 0.45                           # the kilt's triangles kept: thinned in fit() (H.waist), before its rolled top is made
SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.52, 0.5, 0.47), "bruise": (0.43, 0.33, 0.33), "glow": (1.0, 0.42, 0.1),
    "body": 0.45, "claws": 0.03,
    "pieces": [("Kilt", "donitz_monk_robe", 1.0, (0.36, 0.3, 0.2), "skirt hide", ("calf_l", 0.0))],
}


def fit(name, o, P):
    """The kilt is the robe's skirt and its rope: the cape, the sleeves and all above the knot are gone, and its top is
    tied in to the waist and rolled down onto the rope (H.waist: it was a level band standing off the body)."""
    z, floor = P["pelvis"].z, P["calf_l"].z - 0.14                   # (floor: where the builder crops the torn skirt, as SPEC's tear has it)
    H.keep(o, lambda lo, hi: lo[0] < 0.08 and hi[0] > -0.08 and lo[2] < z + 0.2, z + 0.145)
    F.girth(o, z, z + 0.3, P["pelvis"].y, 0.006)                     # (cinched skin-tight, the thinned body showed through it)
    H.soften(o, floor)
    H.waist(o, P["pelvis"].y, KILT, floor, seed=1.0)


def skin(c):
    H.starve(c, 1.0)
    c["rough"] += 0.14                                               # dry as ash
    c["col"] *= (1.0 + 0.25 * c["smooth"](c["P"]["neck_01"].z, c["P"]["neck_01"].z + 0.08, c["p"][:, 2]))[:, None]     # (the builder's blotch sat on the whole head: a dark face on a pale body)
    for i, s in enumerate("lr"):
        H.bind(c, "lowerarm_" + s, "hand_" + s, 0.55, 0.98, LINEN, 1.0 + i)
        H.bind(c, "calf_" + s, "foot_" + s, 0.62, 0.97, LINEN, 5.0 + i)


def gear(arm, objs):
    by = {o.name: o for o in objs}
    top = H.top(by["G_Kilt"], arm.data.bones["Hips"].head_local.y)    # (the rolled top is not level: 3 cm under it wherever it is)
    H.unseen(by["G_Body"], ("Hips", "Spine", "LeftUpperLeg", "RightUpperLeg"), lambda p: 0.8 < p.z < top(p) - 0.03 and abs(p.x) < 0.3)
    H.cover(by["G_Kilt"], by["G_Body"], arm.data.bones["Hips"].head_local.y, top)       # (nothing of the thinned skin through the roll)
