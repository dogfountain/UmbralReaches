"""VILLAGE LAMPS (easy models, 25 Nov): the lamp posts of the villages and Reach towns (core/life/village/village_props.gd lamps())
and the lantern that hangs from each post's hook and swings in the wind (Sway.hang). Nodes in art/models/props_w2/village_lamps.glb:
  LampPost_A, LampPost_B   a stepped, chipped stone plinth, an eight-sided oak post (tapered, fluted), riveted iron bands, a
                           capped crown and finial, a forged bracket arm with a scroll and a diagonal brace ending in a hook.
                           A is straight, B has a sagging bracket and a cracked plinth. Origin: the ground at the post's centre;
                           the arm reaches toward Blender +Y (the game's -Z, the way a Godot node faces); the hook is at (0, 0.5, 2.6).
  LampLantern_A, _B        the iron cage in the hook's frame: origin at the lantern's centre (0.25 below the hook), six corner
                           posts round the code's hexagonal glass cylinder (r 0.085, 0.22 tall, which stays code: the lit/halo
                           shaders), a flared hat with vent and ring, a drip-pan base. B has a bent post and a dented hat.
Sets: w2s_hewn (plinth), w2s_oak (post), w2s_iron. Each has _LOD1. Collision: the plinth and post as boxes (the old solids).

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/lamps.py -- [--review DIR]
"""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "props_w2"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L

REVIEW = L.arg("--review", "")
ST, OK, IR = "w2s_hewn", "w2s_oak", "w2s_iron"


def octa(P, key, z0, z1, r0, r1, flute=0.09, bulge=0.0):
    """An eight-sided tapering shaft, its corners chamfered into sixteen so the light rolls round it, flutes between."""
    rings = []
    for t in (0, 0.25, 0.5, 0.75, 1.0):
        z = z0 + (z1 - z0) * t
        r = r0 + (r1 - r0) * t + bulge * math.sin(t * math.pi)
        ring = []
        for k in range(16):
            a = math.tau * k / 16
            rr = r * (1.0 if k % 2 == 0 else 1.0 - flute)
            ring.append(Vector((math.cos(a) * rr, math.sin(a) * rr, z)))
        rings.append(ring)
    L.ring_loft(P, key, rings)


def band(P, z, r, h=0.05, rivets=8):
    rings = [[Vector((math.cos(math.tau * k / 16) * rr, math.sin(math.tau * k / 16) * rr, zz)) for k in range(16)]
             for rr, zz in ((r, z - h / 2), (r + 0.012, z - h / 2 + 0.005), (r + 0.012, z + h / 2 - 0.005), (r, z + h / 2))]
    L.ring_loft(P, IR, rings)
    for k in range(rivets):
        a = math.tau * (k + 0.5) / rivets
        L.cyl(P, IR, Vector((math.cos(a) * (r + 0.01), math.sin(a) * (r + 0.01), z)),
              Vector((math.cos(a) * (r + 0.03), math.sin(a) * (r + 0.03), z)), 0.011, 0.007, seg=5)


def scroll(P, key, c, r0, turns, w):
    """A forged volute: a spiral wound in the YZ plane about c, thick to thin."""
    pts, rad = [], []
    n = 22
    for i in range(n + 1):
        t = i / n
        a = turns * math.tau * t
        rr = r0 * (1.0 - 0.72 * t)
        pts.append(c + Vector((0, math.cos(a) * rr, math.sin(a) * rr)))
        rad.append(w * (1.0 - 0.45 * t))
    L.tube(P, key, pts, rad, sides=5, cap=True)


def post(name, bent=False, cracked=False, x=0.0):
    P = L.Parts()
    L.box(P, ST, (0, 0, 0.06), (0.52, 0.52, 0.14), L.rot(0.05), bevel=0.03)
    L.box(P, ST, (0, 0, 0.2), (0.4, 0.4, 0.16), L.rot(-0.03), bevel=0.028)
    L.box(P, ST, (0, 0, 0.31), (0.34, 0.34, 0.07), None, bevel=0.02)
    if cracked:
        L.box(P, ST, (0.26, -0.22, 0.05), (0.2, 0.18, 0.1), L.rot(0.6, 0.05, 0.1), bevel=0.02)
        L.box(P, ST, (-0.24, 0.25, 0.04), (0.14, 0.12, 0.08), L.rot(1.1, 0, 0.06), bevel=0.02)
    # field stones bedded against the plinth's foot (1 Dec: they lay 2-6 cm clear of it and read as loose cubes)
    for i, (x2, y2, s) in enumerate(((0.3, 0.17, 0.09), (-0.28, -0.17, 0.08), (0.08, -0.3, 0.07))):
        L.box(P, ST, (x2, y2, s * 0.2), (s * 1.7, s * 1.3, s * 0.9), L.rot(i * 1.4, 0.1, 0.05), bevel=0.02)
    L.cyl(P, IR, (0, 0, 0.34), (0, 0, 0.5), 0.1, 0.082, seg=8)
    octa(P, OK, 0.5, 2.62, 0.088, 0.066, bulge=0.006)
    for z in (0.62, 1.55, 2.4):
        band(P, z, 0.083 - (z - 0.5) * 0.0105, 0.05)
    L.box(P, OK, (0, 0, 2.66), (0.2, 0.2, 0.06), L.rot(0.78), bevel=0.012)
    L.box(P, OK, (0, 0, 2.7), (0.14, 0.14, 0.05), None, bevel=0.01)
    L.cyl(P, IR, (0, 0, 2.725), (0, 0, 2.77), 0.04, 0.012, seg=8)
    L.tube(P, IR, [Vector((0, 0, 2.77)), Vector((0, 0, 2.82)), Vector((0, 0, 2.86))], [0.014, 0.022, 0.004], sides=6)
    sag = -0.015 if bent else 0.0
    yb = 0.5
    arm = [Vector((0, 0.07 + (yb - 0.07) * t, 2.55 + sag * 4 * t * t)) for t in (0, 0.25, 0.5, 0.75, 1.0)]
    L.tube(P, IR, arm, [0.02, 0.018, 0.016, 0.0145, 0.013], sides=6, cap=True)
    L.box(P, IR, (0, 0.085, 2.55), (0.09, 0.05, 0.12), None, bevel=0.01)
    L.tube(P, IR, [Vector((0, 0.07, 2.12)), Vector((0, 0.19, 2.33)), Vector((0, yb * 0.84, 2.545))], [0.014, 0.0125, 0.011], sides=6, cap=True)
    scroll(P, IR, Vector((0, 0.33, 2.38)), 0.075, 1.15, 0.011)
    hook = [Vector((0, yb - 0.01, 2.55)), Vector((0, yb, 2.585)), Vector((0, yb, 2.62)), Vector((0, yb + 0.02, 2.62)), Vector((0, yb + 0.025, 2.59))]
    L.tube(P, IR, hook, [0.014, 0.012, 0.011, 0.011, 0.01], sides=5, cap=True)
    L.roughen(P, ST, 0.006, 7.0, seed=3 + len(name))
    L.roughen(P, OK, 0.0025, 11.0, seed=len(name))
    objs = L.finish(P, name)
    for o in objs:
        o.location.x = x
    C = L.Parts()
    L.box(C, "col", (0, 0, 0.06), (0.52, 0.52, 0.12))
    L.box(C, "col", (0, 0, 0.22), (0.38, 0.38, 0.2))
    L.box(C, "col", (0, 0, 1.4), (0.13, 0.13, 2.4))
    col = L.colonly(C, name)
    col.location.x = x
    return objs, col


def lantern(name, bent=False, dent=False, x=0.0):
    P = L.Parts()
    n = 6
    rc = 0.092
    corner = [(math.cos(math.tau * k / n + math.pi / 6) * rc, math.sin(math.tau * k / n + math.pi / 6) * rc) for k in range(n)]
    L.cyl(P, IR, (0, 0, -0.14), (0, 0, -0.118), 0.118, 0.1, seg=12)
    L.cyl(P, IR, (0, 0, -0.118), (0, 0, -0.105), 0.1, 0.108, seg=12)
    L.cyl(P, IR, (0, 0, -0.165), (0, 0, -0.14), 0.045, 0.1, seg=12)
    L.cyl(P, IR, (0, 0, -0.19), (0, 0, -0.165), 0.012, 0.045, seg=8)
    for i, (cx, cy) in enumerate(corner):
        lean = 0.012 if (bent and i == 1) else 0.0
        L.beam(P, IR, Vector((cx, cy, -0.115)), Vector((cx * (1 + lean * 6), cy * (1 + lean * 6), 0.12)), 0.011, 0.011)
    for z, r in ((-0.11, 0.1), (0.0, 0.098), (0.115, 0.1)):
        pts = [Vector((math.cos(math.tau * k / 12) * r, math.sin(math.tau * k / 12) * r, z)) for k in range(13)]
        L.tube(P, IR, pts, [0.0055] * 13, sides=4, cap=False)
    tilt = L.rot(0.0, 0.07, -0.04) if dent else Matrix.Identity(3)

    def H(v):
        return tilt @ Vector(v)
    skirt = [[H((math.cos(math.tau * k / 12) * r, math.sin(math.tau * k / 12) * r, z)) for k in range(12)]
             for r, z in ((0.13, 0.112), (0.128, 0.126), (0.095, 0.15), (0.06, 0.175), (0.05, 0.19))]
    L.ring_loft(P, IR, skirt)
    L.cyl(P, IR, H((0, 0, 0.19)), H((0, 0, 0.222)), 0.034, 0.03, seg=8)
    L.cyl(P, IR, H((0, 0, 0.222)), H((0, 0, 0.236)), 0.052, 0.012, seg=8)
    L.tube(P, IR, [H((0, 0, 0.236)), H((0, 0, 0.255)), H((0, 0, 0.266))], [0.009, 0.011, 0.004], sides=5)
    ring = [H((0, math.cos(a) * 0.026, 0.285 + math.sin(a) * 0.026)) for a in [math.tau * q / 10 for q in range(11)]]
    L.tube(P, IR, ring, [0.0055] * len(ring), sides=4, cap=False)
    L.cyl(P, IR, (0, 0, -0.105), (0, 0, -0.07), 0.02, 0.012, seg=6)
    objs = L.finish(P, name)
    for o in objs:
        o.location.x = x
    return objs


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = name
    j.data.name = name
    return j


def main():
    import easy_bake as B
    L.reset()
    models, cols, offs = {}, [], {}
    for i, (nm, kw) in enumerate((("LampPost_A", {}), ("LampPost_B", {"bent": True, "cracked": True}))):
        o, c = post(nm, x=i * 1.2, **kw)
        models[nm] = o
        offs[nm] = (i * 1.2, 0, 0)
        cols.append(c)
    models["LampLantern_A"] = lantern("LampLantern_A", x=2.6)
    models["LampLantern_B"] = lantern("LampLantern_B", bent=True, dent=True, x=3.2)
    offs["LampLantern_A"] = (2.6, 0, 0)
    offs["LampLantern_B"] = (3.2, 0, 0)
    res = B.bake_atlas(models, "lamps", size=2048, offsets=offs)
    out = list(res.values())
    for o in out:
        o.location = (0, 0, 0)
    lods = L.lods(out, ratios=(0.35, 0.12), min_tris=150)
    for c in cols:
        c.location.x = 0.0
    L.export(out + lods + cols, os.path.join(L.MODELS, "village_lamps.glb"), "village_lamps", fix=False)
    for j in out:
        print("VARIANT", j.name, L.tris(j), "tris")
    L.save_blend("village_lamps")
    if REVIEW:
        for o in lods + cols:
            o.hide_render = True
        for j in out:
            j.location.x = offs[j.name][0]
            if j.name.startswith("LampLantern"):
                j.location.z = 1.9
        L.review("village_lamps", REVIEW,
                 [((3.6, 7.5, 2.4), (1.2, 0.0, 1.5), 40), ((0.9, 2.6, 2.7), (0.0, 0.3, 2.4), 60),
                  ((3.0, 1.4, 2.1), (2.9, 0, 1.9), 50), ((-1.7, 1.4, 0.8), (0.0, 0, 0.35), 50)],
                 size=(1280, 720), samples=48, warm=[((2.6, 0, 1.9), 7.0), ((3.2, 0, 1.9), 7.0), ((0.0, 0.5, 2.35), 5.0)],
                 moon=0.7, ground=0.0)


if __name__ == "__main__":
    main()
