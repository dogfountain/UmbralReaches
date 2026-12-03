"""Family 3 of the model check's Job 2 (1 Dec): the secrets' sites' fittings that were still kit boxes over their modelled sites
(ss_barrow, ss_crypt, ss_tower, ss_oak are models; the sites' stone and wood boxes draw as worn block / plank models). Every puzzle
collider stays where it is (the kit's boxes and Kit.box_body); these draw over them.

  props/crypt_grate.glb    the crypt's doorway grate: seven round wrought bars with spear heads through three flat rails, collars at
                           each crossing (origin at the doorway's foot, bars along the game's z from -0.6 to 0.6, rails at 0.3/1.2/2.1)
  props/rite_lamp.glb      the fen's five rite lamps: a stone post with a chamfered cap, an iron tray, four corner stays and a hipped
                           iron hat (the dark glass and the flame stay the site's, the emblem the kit's); front +z (toward the crypt)
  props/postern_gate.glb   the postern's gate leaf: seven bars and three rails (origin at the hinge, the leaf along +x 1.5 m), a hinge
                           post with two straps, the oak bar on its fen side (+z)

  UMBRAL_REDUCE=0 tools/blender/run.sh secret_fittings.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prop_lib as P  # noqa: E402
from prop_lib import V, rotz, rotx, roty  # noqa: E402


def G(x, y, z):
    return V((x, -z, y))


def spear(p, top):
    p.tube("iron", [(top, 0.024, 0.024), (top + V((0, 0, 0.05)), 0.04, 0.012), (top + V((0, 0, 0.16)), 0.0, 0.0)], 4)


def crypt_grate():
    ir = P.Part(401)
    for i in range(7):
        z = -0.6 + 0.2 * i
        ir.tube("iron", [(G(0, 0.0, z), 0.022, 0.022), (G(0, 1.1, z), 0.022, 0.022), (G(0, 2.2, z), 0.022, 0.022)], 6)
        spear(ir, G(0, 2.2, z))
        for y in (0.3, 1.2, 2.1):
            ir.tube("iron", [(G(0, y - 0.04, z), 0.034, 0.034), (G(0, y + 0.04, z), 0.034, 0.034)], 6)
    for y in (0.3, 1.2, 2.1):
        ir.stone("iron", G(0, y, 0), (0.035, 1.36, 0.065), bevel=0.006, chip=0.0)
    return [("Grate", ir)]


def rite_lamp():
    st = P.Part(411)
    ir = P.Part(412)
    st.stone("stone", G(0, 0.95, 0), (0.42, 0.42, 1.9), bevel=0.035, chip=0.012, seg=2)
    st.stone("stone", G(0, 1.98, 0), (0.58, 0.58, 0.16), bevel=0.03, chip=0.01, seg=2)
    st.stone("stone", G(0, 0.1, 0), (0.5, 0.5, 0.2), bevel=0.03, chip=0.015)                                  # a plinth course
    ir.box("iron", G(0, 2.08, 0), (0.36, 0.36, 0.04))
    for q in range(4):
        o = V((0.15 if q % 2 == 0 else -0.15, 0, 0.15 if q < 2 else -0.15))
        ir.tube("iron", [(G(o.x, 2.1, o.z), 0.014, 0.014), (G(o.x, 2.51, o.z), 0.014, 0.014)], 5)
    bm = ir.bm("iron")
    base = [bm.verts.new(G(sx * 0.2, 2.52, sz * 0.2)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    tip = bm.verts.new(G(0, 2.7, 0))
    for i in range(4):
        bm.faces.new([base[i], base[(i + 1) % 4], tip])
    bm.faces.new(base[::-1])
    ir.tube("iron", [(G(0, 2.69, 0), 0.03, 0.008), (G(0, 2.76, 0), 0.03, 0.008)], 6)
    return [("RiteLamp", st), ("RiteLampIron", ir)]


def postern_gate():
    ir = P.Part(421)
    tm = P.Part(422)
    for i in range(7):
        x = 0.12 + 0.22 * i
        ir.tube("iron", [(G(x, 0.0, 0), 0.026, 0.026), (G(x, 1.25, 0), 0.026, 0.026), (G(x, 2.5, 0), 0.026, 0.026)], 6)
        spear(ir, G(x, 2.5, 0))
    for y in (0.2, 1.3, 2.4):
        ir.stone("iron", G(0.75, y, 0), (1.5, 0.07, 0.08), bevel=0.008, chip=0.0)
    ir.tube("iron", [(G(0.0, 0.0, 0), 0.04, 0.04), (G(0.0, 2.55, 0), 0.04, 0.04)], 8)                        # the hinge post
    for y in (0.4, 2.1):
        ir.tube("iron", [(G(0.0, y, 0), 0.06, 0.06), (G(0.0, y + 0.1, 0), 0.06, 0.06)], 8)
    tm.plank("timber", G(0.75, 1.3, 0.22), (1.9, 0.14, 0.16), warp=0.008, bevel=0.015)
    for x in (0.2, 1.3):                                                                                       # the bar's staples
        ir.box("iron", G(x, 1.3, 0.12), (0.03, 0.2, 0.18))
    return [("PosternGate", ir), ("PosternBar", tm)]


REG = {"grate": ("props/crypt_grate.glb", crypt_grate), "lamp": ("props/rite_lamp.glb", rite_lamp),
       "gate": ("props/postern_gate.glb", postern_gate)}


def main():
    sc = P.scene("SecretFittings")
    return {k: P.export(rel, dict(fn()), sc=sc) for k, (rel, fn) in REG.items()}


result = main()
