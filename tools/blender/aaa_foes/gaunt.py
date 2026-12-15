"""The Gaunt (core/enemy/gaunt.gd): a long-shanked hollowed one that hunts by the hit-and-run. Its build is its old
recipe's (aaa_chars/gaunt.py: stretched limbs, hands to the knees, a head drawn long); bone-pale, the cage standing
through deeper than the Wretch's, a burial shroud clinging to the head and shoulders and hanging in tatters down the
chest (the monk's cowl, and his robe without its sleeves, torn off under the breast), a loincloth tied with its rope
(the same robe from the waist to mid-thigh), the wrists bound thick in linen and the shins bound (painted into the
skin), long horn claws, ember eyes."""
import aaa_folk as F
from . import _hollowed as H
from . import _robed as R

LINEN = (0.5, 0.45, 0.35)
PALL = (0.4, 0.385, 0.34)
LOIN = 0.45                           # the loincloth's triangles kept: thinned in fit() (H.waist), before its rolled top is made
SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.66, 0.64, 0.58), "bruise": (0.5, 0.46, 0.5), "glow": (1.0, 0.5, 0.16),
    "body": 0.4, "claws": 0.045, "hood": (0.6, 0.7), "soles": 0.2,
    "pieces": [("Shroud", "donitz_monk_robe_hood", 0.36, PALL, "head", None),
               ("Pall", "donitz_monk_robe", 0.4, PALL, "", ("spine_03", 0.17)),
               ("Loin", "donitz_monk_robe", 1.0, (0.27, 0.22, 0.15), "skirt hide", ("thigh_l", -0.24))],
}


def fit(name, o, P):
    """The robe is a body, a cape, two sleeves and a rope: the pall keeps the body and the cape, the loincloth the body
    under the knot and the rope, its top tied in to the waist and rolled down onto the rope (H.waist: it was a level band
    standing off the body)."""
    z, mid = P["pelvis"].z, (P["pelvis"].z + P["neck_01"].z) * 0.5
    if name == "Pall":
        H.keep(o, lambda lo, hi: lo[0] < 0.08 and hi[0] > -0.08 and hi[2] > mid)
        H.soften(o, P["spine_03"].z + 0.03)
    elif name == "Loin":
        floor = P["thigh_l"].z - 0.38                                # (where the builder crops the torn cloth, as SPEC's tear has it)
        H.keep(o, lambda lo, hi: lo[0] < 0.08 and hi[0] > -0.08 and lo[2] < mid, z + 0.145)
        F.girth(o, z, z + 0.3, P["pelvis"].y, 0.01)                  # (cinched skin-tight, the thinned body showed through it)
        H.soften(o, floor)
        H.waist(o, P["pelvis"].y, LOIN, floor, seed=2.0)


def skin(c):
    H.starve(c, 1.45)
    c["rough"] += 0.1
    for i, s in enumerate("lr"):
        H.bind(c, "lowerarm_" + s, "hand_" + s, 0.45, 1.0, LINEN, 11.0 + i)
        H.bind(c, "calf_" + s, "foot_" + s, 0.66, 0.97, LINEN, 15.0 + i)


def gear(arm, objs):
    H.fill_pinholes(R.named(objs, "G_Loin"))
    by = {o.name: o for o in objs}
    zs = [v.co.z for v in by["G_Loin"].data.vertices]
    # shortcut: a few pinholes of the tear (5 cm2 in all, measured) lie over the hip that is taken out, and show the cloth's
    # far side, not skin; kept under them the hip came through the cloth at every stride. A longer loincloth would not need it.
    top = H.top(by["G_Loin"], arm.data.bones["Hips"].head_local.y)    # (the rolled top is not level: 3 cm under it wherever it is)
    H.unseen(by["G_Body"], ("Hips", "Spine", "Chest", "LeftUpperLeg", "RightUpperLeg"),
             lambda p: min(zs) + 0.3 < p.z < top(p) - 0.03 and abs(p.x) < 0.3)
    H.cover(by["G_Loin"], by["G_Body"], arm.data.bones["Hips"].head_local.y, top)       # (the hip bones, thinned under the cloth, stood through the roll)
