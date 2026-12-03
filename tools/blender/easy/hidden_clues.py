"""HIDDEN-FIND CLUE MARKERS (easy models, 25 Nov): the five trail clues of r39's hidden finds (wonders/r39/hidden_finds.gd _clue):
a cairn of three stones laid as an arrow, a blaze post with a pale pennant, a ribbon on a stake, a scratched slab with a chevron,
a caged lantern on a stake. Props glbs in the lore kit's frame (art/models/props/, parts `<Part>__<set>`), origin at the ground,
the way the clue points = the game's +Z (Blender -Y):
  hidden_clue_stones.glb   hidden_clue_blaze.glb   hidden_clue_ribbon.glb   hidden_clue_slab.glb   hidden_clue_lantern.glb
No collision (the code's had none). The lantern's pane is the lit glass set (`lampglass`).

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/hidden_clues.py -- [--review DIR]
"""
import bpy
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "props_w2"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
import w2_lib as L
import fires as F

REVIEW = L.arg("--review", "")
ST, TM, IR, CL, GL = "w2s_stone", "w2s_timber", "w2s_iron", "w2s_cloth", "w2s_lampglass"
PROPS = F.PROPS


def V(side, up, fwd):
    return Vector((side, -fwd, up))


def stone(P, c, size, yaw, rng, bev=0.07):
    import easy_bake as B
    B.rock(P, ST, c, size, yaw, rng.uniform(-0.12, 0.12), seed=rng.random() * 9, flat=0.5, subdiv=2 if bev > 0.05 else 1)


def post(P, base, top, r0, r1, rng, sag=0.0):
    pts = [base.lerp(top, t) + Vector((rng.uniform(-sag, sag), rng.uniform(-sag, sag), 0)) for t in (0, 0.3, 0.65, 1.0)]
    L.tube(P, TM, pts, [r0, (r0 + r1) / 2 * 1.05, (r0 + r1) / 2, r1], sides=9, cap=True)


def stones():
    rng = random.Random(1)
    P = L.Parts()
    for s in (-1.0, 1.0):
        stone(P, V(s * 0.45, 0.12, -0.3), (0.5, 0.4, 0.25), math.pi / 2 + s * 0.6, rng)
    stone(P, V(0, 0.14, 0.5), (0.6, 0.45, 0.3), 0.0, rng)
    for i in range(5):                                          # packing stones and gravel round them
        a = rng.random() * 6.28
        stone(P, V(math.cos(a) * 0.5, 0.04, 0.1 + math.sin(a) * 0.5), (0.12, 0.1, 0.07), rng.random() * 3, rng, 0.02)
    L.roughen(P, ST, 0.012, 8.0, seed=2)
    return P


def blaze():
    rng = random.Random(2)
    P = L.Parts()
    post(P, V(0, -0.2, 0), V(0.0, 1.8, 0), 0.075, 0.058, rng, 0.012)
    for z in (0.9, 1.4):                                        # an iron band and a notch-cut blaze, painted pale on the face
        L.cyl(P, IR, V(0, z, 0), V(0, z + 0.03, 0), 0.075, 0.075, seg=8, cap=True)     # (closed: an open band showed its inside)
    L.box(P, CL, V(0, 1.1, -0.058), (0.08, 0.02, 0.36), None, bevel=0.004)
    # the pennant: a pale cloth strip from the post's head, forward, tapering to a swallowtail, sagging in folds
    import math as m
    nu, nv = 8, 3
    for k in range(nu):
        t0, t1 = k / nu, (k + 1) / nu
        def pt(t, v):
            h = 0.5 * (1 - 0.82 * t)
            return V(0.0, 1.72 - v * h + 0.035 * m.sin(t * 9.0) - 0.05 * t * t, 0.06 + t * 1.0)
        # two faces 8 mm apart, each wound outward (1 Dec, the model audit: two_sided laid a coincident back face on the front one)
        off = V(0.004, 0.0, 0.0)
        L.quad(P, CL, pt(t0, 0) + off, pt(t1, 0) + off, pt(t1, 1) + off, pt(t0, 1) + off)
        L.quad(P, CL, pt(t0, 1) - off, pt(t1, 1) - off, pt(t1, 0) - off, pt(t0, 0) - off)
    L.roughen(P, TM, 0.004, 14.0, seed=3)
    return P


def ribbon():
    rng = random.Random(3)
    P = L.Parts()
    post(P, V(0, -0.2, 0), V(0, 1.1, 0), 0.045, 0.036, rng, 0.01)
    # a chalk-white ribbon from the stake's top to a peg, hanging in a sag, two tails
    pts = [V(0.0, 1.05 - 0.35 * t - 0.12 * math.sin(t * math.pi), 1.1 * t) for t in [k / 10 for k in range(11)]]
    for k in range(10):
        a, b = pts[k], pts[k + 1]
        w = 0.05
        L.quad(P, CL, a + Vector((-w, 0, 0)), a + Vector((w, 0, 0)), b + Vector((w, 0, 0)), b + Vector((-w, 0, 0)), two_sided=True)
    L.tube(P, TM, [V(0, 0.0, 1.1), V(0, 0.42, 1.1), V(0, 0.7, 1.1)], [0.022, 0.02, 0.016], sides=5, cap=True)
    for s in (-1, 1):                                           # the tails tied at the top
        a = V(0, 1.05, 0.0)
        L.quad(P, CL, a, a + Vector((0.04, 0, 0)) * s, a + Vector((0.09 * s, 0.01, -0.2)), a + Vector((0.04 * s, 0.0, -0.2)), two_sided=True)
    return P


def slab():
    rng = random.Random(4)
    P = L.Parts()
    L.box(P, ST, V(0, 0.5, 0), (0.9, 0.25, 1.0), L.rot(0.0, 0.05, 0.0), bevel=0.06)
    L.box(P, ST, V(0.12, 0.96, 0.0), (0.4, 0.18, 0.12), L.rot(0.3, 0, 0.0), bevel=0.04)       # a broken shoulder
    for s in range(3):                                          # the chevron: three scratched bars stepping to the point
        w = 0.5 - 0.14 * s
        L.box(P, "w2s_iron", V(0, 0.3 + 0.2 * s, 0.14), (w, 0.04, 0.09), None, bevel=0.008)
    for i in range(4):
        stone(P, V(rng.uniform(-0.5, 0.5), 0.05, rng.uniform(-0.3, 0.4)), (0.18, 0.14, 0.1), rng.random() * 3, rng, 0.03)
    L.roughen(P, ST, 0.014, 6.0, seed=5)
    return P


def lantern():
    rng = random.Random(5)
    P = L.Parts()
    L.tube(P, IR, [V(0, -0.2, 0), V(0, 0.8, 0), V(0, 1.78, 0)], [0.032, 0.03, 0.026], sides=6, cap=True)
    crook = [V(0, 1.78, 0), V(0, 1.82, 0.08), V(0, 1.8, 0.2), V(0, 1.74, 0.3), V(0, 1.66, 0.32)]
    L.tube(P, IR, crook, [0.02, 0.018, 0.016, 0.014, 0.012], sides=5, cap=True)
    c = V(0, 1.48, 0.32)
    # the cage: base pan, four posts, a hipped hat, a ring; the glass pane inside (lit)
    L.cyl(P, IR, c + Vector((0, 0, -0.14)), c + Vector((0, 0, -0.12)), 0.1, 0.09, seg=8)
    for sx in (-1, 1):
        for sy in (-1, 1):
            L.beam(P, IR, c + Vector((sx * 0.08, sy * 0.08, -0.12)), c + Vector((sx * 0.08, sy * 0.08, 0.1)), 0.012, 0.012)
    L.box(P, GL, c, (0.14, 0.14, 0.2), None)
    hat = [[c + Vector((math.cos(a) * r, math.sin(a) * r, z)) for a in [math.pi / 4 + math.tau * k / 4 for k in range(4)]] for r, z in ((0.13, 0.1), (0.07, 0.16), (0.02, 0.2))]
    L.ring_loft(P, IR, hat)
    L.tube(P, IR, [c + Vector((0, 0, 0.2)), c + Vector((0, 0, 0.23))], [0.012, 0.008], sides=5)
    return P


def main():
    import easy_bake as B
    L.reset()
    jobs = {"hidden_clue_stones": stones(), "hidden_clue_blaze": blaze(), "hidden_clue_ribbon": ribbon(),
            "hidden_clue_slab": slab(), "hidden_clue_lantern": lantern()}
    models, offs = {}, {}
    for i, (fn, P) in enumerate(jobs.items()):
        objs = L.finish(P, fn)
        for o in objs:
            o.location.x = i * 2.4
        F.tint(objs, "w2s_stone", (0.85, 0.85, 0.82), 0.3, 0.3, i)
        F.tint(objs, "w2s_cloth", (0.85, 0.82, 0.72), 0.6, 0.2, i)
        models[fn] = objs
        offs[fn] = (i * 2.4, 0, 0)
    res = B.bake_atlas(models, "easyclues", size=2048, offsets=offs)
    B.export_props(res, "easyclues")
    L.save_blend("hidden_clues")
    if REVIEW:
        k = 0
        for n, o in res.items():
            if "|" not in n:
                o.location.x = [*jobs].index(n) * 2.4
            else:
                o.location.x = [*jobs].index(n.split("|")[0]) * 2.4
        L.review("hidden_clues", REVIEW, [((4.8, -6.0, 2.6), (4.8, 0.0, 0.8), 38), ((2.4, -3.0, 1.6), (2.4, 0, 1.2), 45),
                                          ((7.2, -3.0, 1.4), (7.2, 0, 0.8), 45), ((9.6, -2.6, 2.0), (9.6, -0.3, 1.5), 45)],
                 size=(1280, 720), samples=40, warm=[((9.6, -0.32, 1.5), 3.0)], moon=3.0, ground=0.0)


if __name__ == "__main__":
    main()
