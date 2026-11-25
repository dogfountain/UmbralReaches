"""YARD FENCES AND PENS (easy models, 25 Nov): the towns' yard scenes (settlement_yards_more.gd _fence and _geese, settlement_yards.gd
"pen"). Props glbs in the lore kit's frame (art/models/props/, parts `<Part>__<set>`), origin at the ground at the run's centre, a
run along x (game x = Blender x; game +z = Blender -y):
  yard_fence_post_rail.glb   seven posts at 1 m, two rails between, leaning a little, a rail end split and one rail sprung
  yard_fence_wattle.glb      seven stakes woven with four courses of withies, in and out, the ends tied back with twine
  yard_fence_picket.glb      whitewashed pointed pickets between posts every third, a gate leaf ajar on its hinge post, the lime flaking
  yard_pen.glb               the animal pen: twelve posts on a 2.0 x 1.7 m oval, two rails between, one rail down at the gap
  yard_hurdles.glb           the geese's low woven hurdle ring: ten stakes on a 1.8 x 1.5 m oval, withies woven between
No collision in the glb (the posts' light solids stay in the yard code).

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/fences.py -- [--review DIR]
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
TM, IR, LM, ST = "w2s_timber", "w2s_iron", "w2s_daub", "w2s_stone"
PROPS = F.PROPS


def V(x, up, z):
    return Vector((x, -z, up))


def post(P, c, h, w, rng, lean=0.0, cap="pitched", key=TM):
    base, top = V(c[0], -0.15, c[1]), V(c[0] + lean * h, h, c[1])
    pts = [base.lerp(top, t) + Vector((rng.uniform(-0.006, 0.006), rng.uniform(-0.006, 0.006), 0)) for t in (0, 0.35, 0.7, 1.0)]
    L.tube(P, key, pts, [w * 0.55, w * 0.52, w * 0.5, w * 0.47], sides=6, cap=True)
    if cap == "pitched":
        L.cyl(P, key, top, top + Vector((0, 0, 0.05)), w * 0.5, w * 0.12, seg=6)


def rail(P, a, b, w, rng, key=TM, sag=0.0, h=None):
    a, b = Vector(a), Vector(b)
    m = (a + b) * 0.5 + Vector((0, 0, -sag))
    L.tube(P, key, [a, a.lerp(m, 0.5), m, m.lerp(b, 0.5), b], [w * 0.5, w * 0.48, w * 0.5, w * 0.48, w * 0.45], sides=5, cap=True)


def lash(P, c, r=0.045):
    L.cyl(P, "w2s_cloth", c + Vector((0, 0, -0.012)), c + Vector((0, 0, 0.012)), r, r, seg=7, cap=False)


def post_rail():
    rng = random.Random(1)
    P = L.Parts()
    for i in range(7):
        x = -3.0 + i
        post(P, (x, 0.0), 1.1, 0.13, rng, lean=0.03 * ((i * 5) % 3 - 1))
        if i < 6:
            for y in (0.4, 0.85):
                sprung = (i == 4 and y == 0.85)
                a, b = V(x + 0.03, y, 0.075), V(x + 0.97, y - (0.18 if sprung else 0.0), 0.075)
                rail(P, a, b, 0.07, rng)
                L.box(P, TM, V(x + 0.95, y, 0.0), (0.12, 0.06, 0.07), None, bevel=0.01)      # the mortised end where it meets the post
    for z in (0.43, 0.88):                                          # nail heads
        for i in range(7):
            L.cyl(P, IR, V(-3 + i, z, 0.07), V(-3 + i, z, 0.085), 0.008, 0.007, seg=5)
    L.roughen(P, TM, 0.004, 12.0, seed=2)
    return P


def weave_course(P, pts_fn, n, y0, phase, rng, r=0.022, per_bay=5):
    """One withy running the length of the fence: in front of a stake, behind the next (a cosine through the stakes)."""
    pts = []
    for k in range(n * per_bay + 1):
        t = k / per_bay
        pts.append(pts_fn(t, y0 + 0.012 * math.sin(t * 2.3 + phase), 0.09 * math.cos(math.pi * (t + phase))))
    L.tube(P, TM, pts, [r * (0.85 + 0.3 * rng.random()) if i % 6 == 3 else r for i in range(len(pts))], sides=3, cap=True)


def wattle():
    rng = random.Random(2)
    P = L.Parts()
    for i in range(7):
        x = -3.0 + i
        post(P, (x, 0.0), 1.2, 0.075, rng, lean=0.03 * ((i * 5) % 3 - 1), cap="none")
    for j in range(4):                                              # four courses, each a pair of withies out of step
        y0 = 0.25 + 0.26 * j
        for ph in (0.0, 1.0):
            weave_course(P, lambda t, y, z: V(-3.0 + t, y + 0.035 * ph, z), 6, y0, ph + 0.5 * (j % 2), rng)
    for i in range(7):                                              # twine ties at the top course
        lash(P, V(-3.0 + i, 1.1, 0.0), 0.04)
    L.roughen(P, TM, 0.003, 14.0, seed=3)
    return P


def picket():
    rng = random.Random(3)
    P = L.Parts()
    for i in range(7):
        x = -3.0 + i
        if i % 3 == 0:
            post(P, (x, 0.0), 1.3, 0.14, rng)
    for rz in (0.25, 0.8):
        for g in range(2):
            a, b = V(-3.0 + 3 * g, rz, -0.06), V(-3.0 + 3 * g + 3.0, rz, -0.06)
            rail(P, a, b, 0.06, rng)
    for i in range(6):
        x = -3.0 + i
        if i == 3:
            continue
        for j in range(3):
            px = x + 0.2 + 0.3 * j
            h = 1.0 + rng.uniform(-0.04, 0.03)
            L.box(P, LM, V(px, 0.5 + 0.0, -0.1), (0.12, 0.03, h), L.rot(0, 0, rng.uniform(-0.02, 0.02)), bevel=0.008)
            L.box(P, LM, V(px, 1.0 + (h - 1.0) * 0.5 + 0.05, -0.1), (0.1, 0.03, 0.1), L.rot(0, 0, math.pi / 4), bevel=0.004)
    # the gate leaf ajar on the hinge post at x = 0: a frame, pickets and a diagonal brace, swung out 0.5 rad
    hinge = V(0.0, 0.0, 0.0)
    ang = 0.5
    def G(u, v):
        return Vector((u * math.cos(ang), -(u * math.sin(ang) + 0.05), v))
    for v in (0.2, 0.85):
        L.beam(P, TM, G(0.0, v), G(0.92, v), 0.06, 0.055)
    L.beam(P, TM, G(0.0, 0.2), G(0.92, 0.85), 0.04, 0.04)
    for u in (0.05, 0.9):
        L.beam(P, TM, G(u, 0.15), G(u, 0.9), 0.06, 0.055)
    for k in range(5):
        L.beam(P, LM, G(0.18 + 0.15 * k, 0.15), G(0.18 + 0.15 * k, 0.95), 0.09, 0.025)
    for v in (0.3, 0.8):                                            # the strap hinges
        L.beam(P, IR, V(0.0, v, 0.0) + Vector((0, -0.06, 0)), G(0.3, v), 0.025, 0.02)
    L.box(P, ST, V(-2.5, 0.15, 0.3), (0.5, 0.4, 0.3), None, bevel=0.07)
    L.roughen(P, TM, 0.004, 12.0, seed=4)
    return P


def ring_pen(n, rx, rz, h, rails, rng, gap=None, stake_w=0.12, woven=False, rough=0.004):
    P = L.Parts()
    pts = []
    for i in range(n):
        a = math.tau * i / n
        pts.append((math.cos(a) * rx, math.sin(a) * rz))
    for i, p in enumerate(pts):
        post(P, p, h, stake_w, rng, lean=rng.uniform(-0.02, 0.02))
    if woven:                                                       # withies woven in and out of the stakes, all the way round
        per = 4
        for j, y in enumerate(rails + (rails[-1] + 0.12, rails[0] - 0.1)):
            for ph in (0.0, 1.0):
                seg = []
                for k in range(n * per + 1):
                    t = k / per
                    a = math.tau * t / n
                    off = 0.05 * math.cos(math.pi * (t + ph + 0.5 * (j % 2)))
                    seg.append(V((rx + off) * math.cos(a), y + 0.03 * ph + 0.01 * math.sin(t * 2), (rz + off) * math.sin(a)))
                L.tube(P, TM, seg, [0.02] * len(seg), sides=3, cap=True)
    else:
        for i in range(n):
            p, q = pts[i], pts[(i + 1) % n]
            for y in rails:
                if gap is not None and i == gap and y == rails[-1]:
                    rail(P, V(p[0], y, p[1]), V((p[0] + q[0]) * 0.5, y * 0.2 + 0.05, (p[1] + q[1]) * 0.5), 0.05, rng)
                    continue
                rail(P, V(p[0], y, p[1]), V(q[0], y, q[1]), 0.05, rng)
    L.roughen(P, TM, rough, 12.0, seed=len(pts))
    return P


def main():
    import easy_bake as B
    L.reset()
    rng = random.Random(11)
    jobs = {"yard_fence_post_rail": post_rail(), "yard_fence_wattle": wattle(), "yard_fence_picket": picket(),
            "yard_pen": ring_pen(12, 2.0, 1.7, 1.1, (0.45, 0.85), rng, gap=5),
            "yard_hurdles": ring_pen(10, 1.8, 1.5, 0.7, (0.3, 0.5), rng, stake_w=0.07, woven=True)}
    models, offs = {}, {}
    for i, (fn, P) in enumerate(jobs.items()):
        objs = L.finish(P, fn)
        for o in objs:
            o.location.y = -i * 5.0
        F.tint(objs, "w2s_daub", (0.86, 0.83, 0.74), 0.85, 0.3, i)
        F.tint(objs, "w2s_timber", (0.9, 0.82, 0.72), 0.4, 0.3, i)
        models[fn] = objs
        offs[fn] = (0, -i * 5.0, 0)
    res = B.bake_atlas(models, "easyfences", size=2048, offsets=offs)
    B.export_props(res, "easyfences")
    L.save_blend("fences")
    if REVIEW:
        for n, o in res.items():
            o.location.y = -[*jobs].index(n.split("|")[0]) * 5.0
        L.review("fences", REVIEW, [((0.0, 3.2, 1.7), (0.0, -2.0, 0.6), 30), ((0.0, -3.4, 1.2), (0.0, -5.0, 0.6), 45),
                                    ((3.0, -9.0, 1.8), (0.0, -15.0, 0.5), 40), ((-4.0, -17.0, 3.0), (0.0, -20.0, 0.4), 40)],
                 size=(1280, 720), samples=40, warm=[((0.0, 2.0, 1.4), 12.0)], moon=2.5, ground=0.0)


if __name__ == "__main__":
    main()
