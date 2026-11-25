"""SITE CLUTTER (easy models, 25 Nov): the small lived-in props of the yards and camps that site_props.gd still built from code
(bucket, log, kindling, hay). Props glbs in the lore kit's frame (art/models/props/, parts `<Part>__<set>`), foot at y = 0, the middle
at the origin in xz, the sizes of the cheap meshes they replace (a bucket 0.3 high and 0.4 across, a log 1.2 m, kindling 0.45 m
sticks, a hay roll 0.8 m long and 0.6 across):
  site_bucket_a / _b   a stave bucket with two iron hoops and a rope bail; b lies on its side with the bail dropped
  site_log_a / _b      a felled log with bark, knots, an axe-cut end and a broken branch stub; b is split, its flat face up
  site_kindling_a / _b a bundle of split sticks tied with twine; b a loose scatter beside a sliver of bark
  site_hay_a / _b      a round bale on its side bound with twine and ragged with loose straw; b a slumped, half-spread flake

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/site_clutter.py -- [--review DIR]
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
TM, IR, TH, CL = "w2s_timber", "w2s_iron", "w2s_thatch", "w2s_rope"
PROPS = F.PROPS


def stave_ring(n, r, z, groove=0.02):
    return [Vector((math.cos(math.tau * k / n) * r * (1.0 if k % 2 == 0 else 1.0 - groove), math.sin(math.tau * k / n) * r * (1.0 if k % 2 == 0 else 1.0 - groove), z)) for k in range(n)]


def bucket(tipped, seed, nm):
    rng = random.Random(seed)
    P = L.Parts()
    n = 16
    prof = ((0.15, 0.0), (0.178, 0.14), (0.2, 0.28), (0.205, 0.285), (0.185, 0.285), (0.18, 0.268), (0.135, 0.03))
    rings = [stave_ring(n, r, z, 0.03 if i < 3 else 0.0) for i, (r, z) in enumerate(prof)]
    L.ring_loft(P, TM, rings, close_ends=True)
    for z, r in ((0.045, 0.158), (0.22, 0.2)):                    # two flat iron hoops
        L.ring_loft(P, IR, [[Vector((math.cos(math.tau * k / 16) * rr, math.sin(math.tau * k / 16) * rr, zz)) for k in range(16)]
                            for rr, zz in ((r, z - 0.02), (r + 0.007, z - 0.018), (r + 0.007, z + 0.018), (r, z + 0.02))])
    # the rope bail: an arc from ear to ear
    bail = [Vector((math.cos(a) * 0.2, 0.0, 0.25 + math.sin(a) * 0.2)) for a in [math.pi * k / 12 for k in range(13)]]
    if tipped:
        bail = [Vector((math.cos(a) * 0.2 * 0.8, 0.12 * math.sin(a * 2), 0.25 - 0.02 + math.sin(a) * 0.04)) for a in [math.pi * k / 12 for k in range(13)]]
    L.tube(P, CL, bail, [0.007] * 13, sides=5, cap=True)
    L.roughen(P, TM, 0.003, 14.0, seed=seed)
    objs = L.finish(P, nm)
    if tipped:                                                    # on its side, resting on its rim and a stave
        for o in objs:
            o.rotation_euler = (0.0, math.radians(86), 0.0)
            o.location = (0.0, 0.0, 0.205)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return objs


def log(split, seed, nm):
    rng = random.Random(seed)
    P = L.Parts()
    BK, EG = "w2s_bark", "w2s_endgrain"
    pts, rad = [], []
    for i in range(9):
        t = i / 8
        pts.append(Vector((0.02 * math.sin(t * 5), -0.6 + 1.2 * t, 0.16 + 0.01 * math.sin(t * 7))))
        rad.append(0.165 + 0.012 * math.sin(t * 9 + seed))
    if split:
        for p_ in pts:
            p_.z = 0.12
        rad = [r * 0.95 for r in rad]
    L.tube(P, BK, pts, rad, sides=14, cap=False)
    for end, sg in ((0, -1), (8, 1)):                                  # the sawn ends: end-grain discs a little proud, a bark lip round each
        c = pts[end]
        L.cyl(P, EG, c + Vector((0, sg * 0.0, 0)) - Vector((0, 0.004 * sg, 0)), c + Vector((0, 0.004 * sg, 0)) * 0 + Vector((0, 0.0, 0)) + Vector((0, 0.01 * sg, 0)), rad[end] * 0.93, rad[end] * 0.93, seg=14, cap=True)
    if split:
        L.box(P, TM, Vector((0.0, 0.0, 0.17)), (0.30, 1.19, 0.025), None, bevel=0.01)       # the riven flat face (timber grain)
        for k in range(6):
            L.box(P, TM, Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.5, 0.5), 0.185)), (0.006, rng.uniform(0.1, 0.3), 0.01), L.rot(rng.uniform(-0.1, 0.1)))
    else:
        for (t, side) in ((0.3, 1), (0.72, -1)):                    # a knot and a broken branch stub
            c = Vector((side * 0.16, -0.6 + 1.2 * t, 0.2))
            L.cyl(P, BK, c, c + Vector((side * 0.1, 0.03, 0.07)), 0.032, 0.026, seg=8)
    for t in (0.08, 0.5, 0.9):                                      # raised bark plates
        for k in range(5):
            a_ = rng.uniform(0, math.tau)
            c = Vector((math.cos(a_) * 0.16, -0.6 + 1.2 * t + rng.uniform(-0.05, 0.05), 0.16 + math.sin(a_) * 0.16 * (1 if not split else 0.8)))
            L.box(P, BK, c, (0.05, 0.12, 0.012), L.rot(0.0, 0.0, a_), bevel=0.004)
    L.roughen(P, BK, 0.004, 9.0, seed=seed)
    return L.finish(P, nm, smooth_keys=(BK,))


def kindling(loose, seed, nm):
    rng = random.Random(seed)
    P = L.Parts()
    for i in range(7):
        a = i * 1.1 + rng.uniform(-0.2, 0.2)
        if loose:
            c = Vector((math.cos(a) * 0.08 * (1 + i % 3), math.sin(a) * 0.08 * (1 + i % 2), 0.014 + 0.012 * (i % 3)))
            e = c + Vector((math.cos(a * 2.3) * 0.21, math.sin(a * 2.3) * 0.21, rng.uniform(0.0, 0.02)))
            s = c - (e - c)
        else:
            s = Vector((rng.uniform(-0.03, 0.03), -0.22, 0.04 + rng.uniform(-0.01, 0.015) + (i % 3) * 0.02))
            e = Vector((rng.uniform(-0.03, 0.03), 0.22, s.z + rng.uniform(-0.01, 0.01)))
            s.x += (i % 3 - 1) * 0.03
            e.x += (i % 3 - 1) * 0.03
        w = rng.uniform(0.026, 0.038)
        L.beam(P, TM, s, e, w, w * rng.uniform(0.7, 1.0), bevel=0.004)
        L.beam(P, TM, e.lerp(s, 0.05), e.lerp(s, 0.2), w * 1.05, w * 0.4, bevel=0.002)      # the splintered end
    if not loose:
        for y in (-0.08, 0.08):                                    # twine
            ring = [Vector((math.cos(a) * 0.065, y, 0.055 + math.sin(a) * 0.05)) for a in [math.tau * k / 10 for k in range(11)]]
            L.tube(P, CL, ring, [0.004] * 11, sides=4, cap=False)
    else:
        L.box(P, TM, Vector((0.12, -0.1, 0.012)), (0.18, 0.1, 0.012), L.rot(0.7), bevel=0.004)       # a sliver of bark
    L.roughen(P, TM, 0.002, 20.0, seed=seed)
    return L.finish(P, nm)


def hay(flake, seed, nm):
    rng = random.Random(seed)
    P = L.Parts()
    if not flake:
        n = 24
        rings = []
        for i, x in enumerate([-0.4 + 0.8 * t / 8 for t in range(9)]):
            r = 0.3 if 0 < i < 8 else 0.27
            rings.append([Vector((x, math.cos(math.tau * k / n) * (r + 0.012 * math.sin(k * 3.1 + i)), 0.3 + math.sin(math.tau * k / n) * (r + 0.012 * math.sin(k * 3.1 + i)))) for k in range(n)])
        L.ring_loft(P, TH, rings, close_ends=True)
        for x in (-0.2, 0.0, 0.2):                                 # twine round the roll
            ring = [Vector((x, math.cos(a) * 0.31, 0.3 + math.sin(a) * 0.31)) for a in [math.tau * k / 24 for k in range(25)]]
            L.tube(P, CL, ring, [0.006] * 25, sides=4, cap=False)
        for k in range(14):                                         # loose straw sticking out at the ends and the seam
            a = rng.uniform(0, math.tau)
            x = rng.choice((-0.41, 0.41, rng.uniform(-0.4, 0.4)))
            b = Vector((x, math.cos(a) * 0.3, 0.3 + math.sin(a) * 0.3))
            d = Vector((math.copysign(0.1, x) * (1 if abs(x) > 0.38 else 0.1), math.cos(a) * 0.05, math.sin(a) * 0.05 + (0.06 if abs(x) <= 0.38 else 0)))
            L.beam(P, TH, b, b + d, 0.006, 0.003)
    else:
        for i in range(28):                                          # a slumped, half-spread flake: layered straw mats
            c = Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.28, 0.28), 0.04 + 0.03 * (i // 7)))
            L.box(P, TH, c, (rng.uniform(0.3, 0.5), rng.uniform(0.18, 0.3), 0.04), L.rot(rng.uniform(0, math.pi)), bevel=0.014)
        for i in range(10):
            a = rng.uniform(0, math.tau)
            b = Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 0.1))
            L.beam(P, TH, b, b + Vector((math.cos(a + 0.4) * 0.2, math.sin(a + 0.4) * 0.2, -0.05)), 0.006, 0.003)
    L.roughen(P, TH, 0.008, 9.0, seed=seed)
    return L.finish(P, nm)


def main():
    import easy_bake as B
    L.reset()
    jobs = {"site_bucket_a": bucket(False, 1, "site_bucket_a"), "site_bucket_b": bucket(True, 2, "site_bucket_b"),
            "site_log_a": log(False, 3, "site_log_a"), "site_log_b": log(True, 4, "site_log_b"),
            "site_kindling_a": kindling(False, 5, "site_kindling_a"), "site_kindling_b": kindling(True, 6, "site_kindling_b"),
            "site_hay_a": hay(False, 7, "site_hay_a"), "site_hay_b": hay(True, 8, "site_hay_b")}
    offs = {}
    for i, (fn, objs) in enumerate(jobs.items()):
        for o in objs:
            o.location.x = i * 1.6
        F.tint(objs, "w2s_timber", (0.8, 0.7, 0.6), 0.4, 0.3, i)
        offs[fn] = (i * 1.6, 0, 0)
    res = B.bake_atlas(jobs, "easyclutter", size=2048, offsets=offs)
    B.export_props(res, "easyclutter")
    L.save_blend("site_clutter")
    if REVIEW:
        for n, o in res.items():
            o.location.x = [*jobs].index(n.split("|")[0]) * 1.6
        L.review("site_clutter", REVIEW, [((3.6, -3.2, 1.8), (3.6, 0, 0.1), 38), ((9.6, -3.2, 1.8), (9.6, 0, 0.1), 38),
                                          ((0.8, -1.4, 0.7), (0.8, 0, 0.1), 40), ((11.2, -2.0, 1.0), (11.2, 0, 0.1), 40)],
                 size=(1280, 720), samples=40, warm=[((5.0, -1.5, 1.2), 14.0), ((10.0, -1.5, 1.2), 14.0)], moon=2.5, ground=0.0)


if __name__ == "__main__":
    main()
