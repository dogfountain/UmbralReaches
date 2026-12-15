"""The Husk (core/enemy/husk.gd): a gravedigger's corpse that got up. Its build is its old recipe's (aaa_chars/husk.py);
a torn robe's yoke and cowl, a sackcloth kilt, horn claws, the spade from its old model, and the gut split and stitched
shut with ember light leaking along the seam."""
import numpy as np

from . import _robed as R

SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.27, 0.29, 0.34), "bruise": (0.24, 0.17, 0.27), "glow": (1.0, 0.42, 0.1),
    "body": 0.4, "claws": 0.03, "props": ("G_Spade",), "clear": ("G_Kilt",), "hood": (0.6, 0.7),
    "pieces": [("Hood", "donitz_monk_robe_hood", 0.38, (0.2, 0.185, 0.15), "head", None),
               ("Mantle", "donitz_monk_robe", 0.42, (0.2, 0.185, 0.15), "", ("spine_03", 0.13)),
               ("Kilt", "toigo_long_full_skirt", 0.5, (0.2, 0.165, 0.125), "skirt hide", ("calf_l", 0.06))],
}


def fit(name, o, P):
    if name == "Mantle":
        R.one_sleeve(o)


def skin(c):
    """The gut's seam: sternum to under the navel, a little crooked, stitched every 26 mm, lit along its core."""
    p, P, smooth = c["p"], c["P"], c["smooth"]
    z0, z1 = P["pelvis"].z + 0.03, P["spine_02"].z + 0.05
    t = (p[:, 2] - z0) / (z1 - z0)
    on = ((t > 0.0) & (t < 1.0) & (p[:, 1] < P["spine_01"].y - 0.03)) * smooth(0.0, 0.1, t) * smooth(0.0, 0.1, 1.0 - t)
    dx = p[:, 0] - 0.018 * np.sin(t * 5.0)
    core = np.exp(-(dx / 0.0035) ** 2) * on
    lip = np.exp(-(dx / 0.015) ** 2) * on
    stitch = ((np.abs(((p[:, 2] - z0) / 0.026) % 1.0 - 0.5) < 0.06) & (np.abs(dx) < 0.019)) * (on > 0.3)
    c["col"] *= (1.0 - 0.62 * lip)[:, None]
    c["col"][:] = c["col"] * (1.0 - stitch[:, None]) + np.array((0.05, 0.04, 0.035), np.float32) * stitch[:, None]
    c["height"] += 0.25 * np.exp(-((np.abs(dx) - 0.012) / 0.006) ** 2) * on - 0.5 * core + 0.3 * stitch
    c["ao"] *= 1.0 - 0.5 * core
    c["glow"] += core * (0.5 + 0.5 * c["noise3"](p, 70.0, 3.0)) * (1.0 - stitch)


def gear(arm, objs):
    """The spade stood 7 cm off the back at its lower end, held by nothing (the old model's back was thinner): it is turned
    onto the back and two leather bands round the trunk, over it, hold it there."""
    from aaa_foes import _carried as K
    by = {o.name: o for o in objs}
    body, mantle, spade = by["G_Body"], by["G_Mantle"], by["G_Spade"]
    import bpy
    import math
    n0 = len(spade.data.vertices)
    m = spade.modifiers.new("bevel", "BEVEL")                # (a flat board with square edges read as cardboard, F-15: its edges worn round)
    m.width, m.segments, m.limit_method, m.angle_limit = 0.006, 2, "ANGLE", math.radians(35.0)
    bpy.context.view_layer.objects.active = spade
    bpy.ops.object.modifier_apply(modifier="bevel")
    print("HUSK spade bevelled: %d -> %d vertices" % (n0, len(spade.data.vertices)))
    cloth = R.tree([body, mantle], {"G_Mantle": arm.data.bones["UpperChest"].head_local.z + 0.13})      # (the mantle's torn-off part is not drawn)
    turn, dy = R.seat_flat(spade, cloth)
    print("HUSK spade turned %.1f degrees onto the back, drawn in %.3f m" % (turn, dy))
    zs = sorted(v.co.z for v in spade.data.vertices)
    low, high = zs[0], zs[-1]
    over = R.tree([body, mantle, spade])                  # (the whole mantle: the upper band lies over it, round the chest)
    strap, lay = R.band(arm, "G_Strap", over, (low + 0.2 * (high - low), low + 0.62 * (high - low)))
    K.on_skin(strap, body)
    R.band_paint(strap, lay, "Strap", (0.14, 0.095, 0.06))      # (its own picture in strips, the leather laid along it: R.repaint's
                                                                # 256 texels of smart-projected scraps were a blur with seams)
    return objs + [strap]
