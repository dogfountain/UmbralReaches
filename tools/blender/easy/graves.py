"""GRAVES (easy models, 25 Nov): the road's code-built burials (lore/road.gd _cairn_grave and _graves_west's pilgrim slab,
lore/scenes.gd _grave, Aldo's). Props glbs in the lore kit's frame (parts `<Part>__<set>`, art/models/props/); the head of every
grave is toward the game's -Z (Blender +Y), where the wooden marker stands:
  wayside_grave_cairn.glb    a long low earthen mound under a cairn of fieldstones, a leaning oak stake with a cross-bar
  wayside_grave_aldo.glb     a taller mound edged with twelve fieldstones the way the Rooted edged theirs, a sprig of oak laid on the breast,
                             a hull for its collision (1.1 x 0.35 x 2.1)
  wayside_grave_pilgrim.glb  the pilgrim with the stone pillow: a long low worn slab and a rounded stone at its head, a hull
Origin: the ground at the mound's centre; y up.

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/graves.py -- [--review DIR]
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
ST, TM, EA = "w2s_stone", "w2s_timber", "w2s_daub"
PROPS = F.PROPS


def mound(P, key, rx, ry, rz, seed, lumps=0.08, n=28, rings=10):
    """A half-ellipsoid mound (rx wide, ry long, rz high), lumpy, its foot sunk below the ground."""
    out = []
    for j in range(rings):
        t = j / (rings - 1)
        ang = t * math.pi * 0.5
        c, s = math.cos(ang), math.sin(ang)
        ring = []
        for k in range(n):
            a = math.tau * k / n
            bump = 1.0 + lumps * L.fbm(Vector((math.cos(a) * 1.6 + seed, math.sin(a) * 1.6, t * 2.0)), 3)
            ring.append(Vector((math.cos(a) * rx * c * bump, math.sin(a) * ry * c * bump, s * rz * bump - 0.05)))
        out.append(ring)
    out[-1] = [Vector((0.0, 0.0, rz - 0.05))] * n
    L.ring_loft(P, key, out, close_ends=False)


def stake(P, at, lean, height=1.0, rng=None):
    base = Vector(at)
    top = base + Vector((lean, 0.0, height))
    L.tube(P, TM, [base + Vector((0, 0, -0.1)), base.lerp(top, 0.5), top], [0.038, 0.034, 0.03], sides=6, cap=True)
    c = base.lerp(top, 0.68)
    L.beam(P, TM, c + Vector((-0.24, 0, -0.02)), c + Vector((0.24, 0, 0.03)), 0.04, 0.04)
    L.cyl(P, IR_, c + Vector((0, -0.03, 0)), c + Vector((0, 0.03, 0)), 0.012, 0.012, seg=5)      # the nail


IR_ = "w2s_iron"


def fieldstone(P, c, s, rng):
    L.box(P, ST, c, (s * rng.uniform(1.0, 1.4), s * rng.uniform(0.9, 1.2), s * rng.uniform(0.7, 1.0)), L.rot(rng.random() * 3, rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2)), bevel=s * 0.28)


def cairn():
    rng = random.Random(21)
    P = L.Parts()
    mound(P, EA, 0.5, 0.95, 0.2, 1.0)
    for i in range(14):                                        # the cairn: stones laid over the mound, bigger toward the foot
        x, y = rng.uniform(-0.34, 0.34), rng.uniform(-0.72, 0.62)
        h = 0.2 * (1 - (x / 0.5) ** 2 - (y / 0.95) ** 2) ** 0.5
        fieldstone(P, (x, y, max(h, 0.04) + 0.02), rng.uniform(0.14, 0.26), rng)
    stake(P, (0, 0.95, 0.0), 0.06, 1.0, rng)
    L.roughen(P, ST, 0.012, 8.0, seed=5)
    return P, None


def aldo():
    rng = random.Random(33)
    P = L.Parts()
    mound(P, EA, 0.6, 1.15, 0.32, 3.0, lumps=0.06)
    for i in range(12):
        t = i / 12 * math.tau
        fieldstone(P, (math.cos(t) * 0.75, math.sin(t) * 1.3 * -1, 0.09), 0.24, rng)
    # the oak sprig laid on the breast: a spine and four leaves
    base = Vector((0, -0.2, 0.34))
    L.tube(P, TM, [base, base + Vector((0.04, 0.2, 0.01)), base + Vector((0.0, 0.42, 0.0))], [0.007, 0.006, 0.004], sides=4, cap=True)
    for k in range(5):
        t = 0.1 + k * 0.08
        sd = -1 if k % 2 else 1
        c = base + Vector((0.01, t * 3.3 * 0.2 + 0.03, 0.005))
        L.quad(P, "w2s_cloth", c, c + Vector((sd * 0.11, 0.05, 0.0)), c + Vector((sd * 0.14, 0.11, 0.015)), c + Vector((sd * 0.03, 0.09, 0.01)), two_sided=True)
    L.roughen(P, ST, 0.01, 8.0, seed=2)
    C = L.Parts()
    L.box(C, "col", (0, 0, 0.1), (1.1, 2.1, 0.35))
    return P, C


def pilgrim():
    rng = random.Random(8)
    P = L.Parts()
    L.box(P, ST, (0, -0.4, 0.08), (0.7, 1.9, 0.28), L.rot(0.02), bevel=0.06)
    for i in range(4):                                         # the slab's worn lip: chips and a crack line
        L.box(P, ST, (rng.uniform(-0.3, 0.3), -0.4 + rng.uniform(-0.8, 0.8), 0.215), (rng.uniform(0.1, 0.2), rng.uniform(0.1, 0.25), 0.02), L.rot(rng.random()), bevel=0.01)
    L.box(P, ST, (0, 0.7, 0.25), (0.6, 0.4, 0.38), L.rot(0.1), bevel=0.14)          # the pillow stone, rounded
    for i, (x, y, s) in enumerate(((0.45, -1.2, 0.1), (-0.46, -0.1, 0.08), (0.42, 0.5, 0.09))):
        fieldstone(P, (x, y, s * 0.35), s, rng)
    L.roughen(P, ST, 0.014, 6.0, seed=9)
    C = L.Parts()
    L.box(C, "col", (0, -0.2, 0.1), (0.8, 2.6, 0.5))
    return P, C


def main():
    L.reset()
    jobs = {"wayside_grave_cairn": cairn(), "wayside_grave_aldo": aldo(), "wayside_grave_pilgrim": pilgrim()}
    built = []
    for i, (fn, (P, C)) in enumerate(jobs.items()):
        objs = L.finish(P, "Part", smooth_keys=(EA,))
        for o in objs:
            o.name = o.name.replace("__w2s_", "__")
            o.data.name = o.name
            o.location.x = i * 3.0
        F.tint(objs, "__daub", (0.5, 0.4, 0.28), 0.9, 0.5, i)
        F.tint(objs, "__stone", (0.8, 0.8, 0.78), 0.3, 0.3, i)
        F.tint(objs, "__timber", (0.45, 0.38, 0.32), 0.6, 0.3, i)
        hull = None
        if C is not None:
            hull = L.colonly(C, "Grave")
            hull.name = hull.data.name = "Grave-convcolonly"
            hull.hide_render = True
        built.append((fn, objs, hull))
    L.vertex_ao([o for _, g, _ in built for o in g], samples=20, dist=0.25)
    for i, (fn, objs, hull) in enumerate(built):
        for o in objs:
            o.location.x = 0.0
        L.export(objs + ([hull] if hull else []), os.path.join(PROPS, fn + ".glb"), fn, fix=False)
        print("MODEL", fn, sum(L.tris(o) for o in objs), "tris")
        for o in objs:
            o.location.x = i * 3.0
    L.save_blend("graves")
    if REVIEW:
        L.review("graves", REVIEW, [((3.0, -6.0, 3.6), (3.0, 0.0, 0.2), 38), ((0.0, -3.0, 1.6), (0.0, 0.3, 0.3), 45),
                                    ((3.0, -3.0, 1.6), (3.0, 0, 0.3), 45), ((6.0, -3.0, 1.6), (6.0, 0, 0.3), 45)],
                 size=(1280, 720), samples=40, warm=[((3.0, -1.0, 1.4), 10.0)], moon=1.4, ground=0.0)


if __name__ == "__main__":
    main()
