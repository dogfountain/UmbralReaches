"""BOUNTY BOARD AND POST (easy models, 25 Nov): core/life/encounters/bounty_post.gd (the one board at the gate and the post at each
elite's haunt). Nodes in art/models/props_w2/bounty_post.glb, the notices on the game's +Z face (Blender -Y):
  BountyBoard   two hewn uprights (2.0 m) with a pegged crossbar cap and a gabled drip-board, a dark plank face of five boards, five
                notices of curling paper pinned with iron nails and tarred twine, one torn, a hung iron lantern hook; 1.66 m wide
  BountyPost    a single leaning post (1.6 m) with a split top, one nailed notice, a hook of rope, a scrap of cloth
Sets: w2s_timber, w2s_iron, w2s_cloth (the paper, tinted). Each has _LOD1. The box collision stays in the script (1.5 x 2.0 x 0.25).

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/bounty_post.py -- [--review DIR]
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
TM, IR, PA = "w2s_timber", "w2s_iron", "w2s_cloth"


def V(x, up, z):
    return Vector((x, -z, up))


def paper(P, c, w, h, rng, curl=0.02, torn=False):
    """A notice: a sheet on the face, curling at the corners, optionally torn along a diagonal."""
    nu, nv = 4, 4
    for a in range(nu):
        for b in range(nv):
            def pt(u, v):
                x = c[0] + (u - 0.5) * w
                y = c[1] + (v - 0.5) * h
                z = c[2] + curl * (max(0.0, u - 0.6) ** 2 * 8 + max(0.0, 0.4 - v) ** 2 * 6) + 0.004 * math.sin(u * 7 + v * 5)
                return V(x, y, z)
            u0, u1, v0, v1 = a / nu, (a + 1) / nu, b / nv, (b + 1) / nv
            if torn and (u0 + v0) > 1.2:
                continue
            L.quad(P, PA, pt(u0, v0), pt(u1, v0), pt(u1, v1), pt(u0, v1), two_sided=True)
    # the text: a few darker inked lines as thin raised strips on the paper (they read as writing in the bake's AO)
    for k in range(4):
        L.box(P, IR, V(c[0], c[1] + h * (0.3 - 0.18 * k), c[2] + 0.006), (w * rng.uniform(0.5, 0.75), 0.002, 0.012), None)
    L.cyl(P, IR, V(c[0], c[1] + h * 0.45, c[2] + 0.004), V(c[0], c[1] + h * 0.45, c[2] + 0.024), 0.011, 0.006, seg=6)   # the nail


def post(P, base, top, w, rng):
    pts = [base.lerp(top, t) + Vector((rng.uniform(-0.006, 0.006), rng.uniform(-0.006, 0.006), 0)) for t in (0, 0.3, 0.7, 1.0)]
    L.tube(P, TM, pts, [w * 0.55, w * 0.52, w * 0.5, w * 0.48], sides=8, cap=True)


def board():
    rng = random.Random(1)
    P = L.Parts()
    for sx in (-0.62, 0.62):
        post(P, V(sx, -0.15, 0), V(sx + 0.03 * sx, 2.0, 0), 0.13, rng)
        L.box(P, TM, V(sx + 0.03 * sx, 2.03, 0), (0.15, 0.15, 0.07), None, bevel=0.012)        # the cap
    for k in range(5):                                      # the face: five boards, a little proud of each other
        z = 0.02 + 0.006 * (k % 2)
        L.box(P, TM, V(0.0, 1.14 + 0.16 * k, z), (1.5, 0.04, 0.16), L.rot(0, 0, 0.0), bevel=0.006)
    for y in (1.14, 1.78):                                  # battens behind
        L.box(P, TM, V(0.0, y, -0.03), (1.55, 0.04, 0.07), None, bevel=0.006)
    L.box(P, TM, V(0.0, 1.92, 0.0), (1.66, 0.16, 0.1), L.rot(0, 0, 0.02), bevel=0.01)       # the header
    for s in (-1, 1):                                       # the gabled drip-board
        L.box(P, TM, V(0.0, 2.04, s * 0.06), (1.78, 0.14, 0.04), L.rot(0, s * 0.5, 0), bevel=0.006)
    L.box(P, TM, V(0.0, 2.1, 0.0), (1.8, 0.07, 0.07), None, bevel=0.008)
    for sx in (-0.62, 0.62):                                # pegs through the uprights
        L.cyl(P, TM, V(sx, 1.92, 0.07), V(sx, 1.92, 0.11), 0.014, 0.012, seg=6)
    for i in range(5):
        x = -0.52 + 0.26 * i
        y = 1.5 + 0.12 * math.sin(i * 2.1)
        paper(P, (x, y, 0.065), 0.22, 0.3, rng, torn=(i == 3))
    L.tube(P, IR, [V(0.62, 1.7, 0.08), V(0.7, 1.7, 0.2), V(0.7, 1.62, 0.3)], [0.012] * 3, sides=5, cap=True)    # a lantern hook
    L.roughen(P, TM, 0.004, 11.0, seed=2)
    return P


def bounty_post():
    rng = random.Random(2)
    P = L.Parts()
    post(P, V(0, -0.15, 0), V(0.04, 1.6, 0), 0.115, rng)
    for s in (-1, 1):                                       # a split top
        L.box(P, TM, V(0.04 + s * 0.025, 1.62, 0), (0.05, 0.06, 0.14), L.rot(0, 0, s * 0.12), bevel=0.01)
    L.box(P, TM, V(0.0, 1.38, 0.055), (0.34, 0.012, 0.42), None, bevel=0.004)           # the backing board
    paper(P, (0.0, 1.38, 0.068), 0.3, 0.38, rng, curl=0.03)
    L.tube(P, "w2s_cloth", [V(0.02, 1.2, 0.07), V(0.1, 1.12, 0.09), V(0.12, 0.98, 0.08)], [0.01] * 3, sides=4, cap=True)   # a scrap hanging
    L.roughen(P, TM, 0.003, 12.0, seed=3)
    return P


def main():
    L.reset()
    names = {"BountyBoard": board(), "BountyPost": bounty_post()}
    groups = {}
    for i, (nm, P) in enumerate(names.items()):
        objs = L.finish(P, nm)
        F.tint(objs, "w2s_cloth", (0.8, 0.74, 0.6), 0.8, 0.2, i)
        for o in objs:
            o.location.x = i * 2.4
        groups[nm] = objs
    L.vertex_ao([o for g in groups.values() for o in g], samples=20, dist=0.2)
    out = []
    for nm, objs in groups.items():
        loc = objs[0].location.x
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = j.data.name = nm
        j.location = (loc, 0, 0)
        out.append(j)
    lods = L.lods(out, ratios=(0.4,), min_tris=200)
    for o in out + lods:
        o.location.x = 0.0 if o.name.startswith("BountyBoard") else 0.0
    L.export(out + lods, os.path.join(L.MODELS, "bounty_post.glb"), "bounty_post", fix=False)
    for j in out:
        print("VARIANT", j.name, L.tris(j), "tris")
    L.save_blend("bounty_post")
    if REVIEW:
        out[1].location.x = 2.4
        for o in lods:
            o.hide_render = True
        L.review("bounty_post", REVIEW, [((0.6, -3.6, 1.9), (0.9, 0.0, 1.3), 36), ((0.0, -1.6, 1.6), (0.0, 0.0, 1.45), 45),
                                         ((2.5, -1.5, 1.5), (2.4, 0.0, 1.3), 45)],
                 size=(1280, 720), samples=48, warm=[((0.0, -2.0, 1.6), 20.0)], moon=3.0, ground=0.0)


if __name__ == "__main__":
    main()
