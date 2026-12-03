"""THE WAYSTONE LANTERNS (wave 2): the lantern-on-a-plinth that marks every 26 m of the Realm's ways (realm_wayfinding.gd
lanterns(), ~130 of them). One family, four variants, each its own node in art/models/props_w2/way_lanterns.glb:
  A  Weathered   a dressed waystone shaft on a set plinth, a road-mark cut in its face, an iron cage with a hexagonal glass
                 belly and a stepped hat with a ring finial
  B  Leaning     the same stone, settled and leaning off true, its plinth cracked, the cage hanging a little askew
  C  Broken      two panes gone from the cage (the flame bare to the weather), the hat dented, soot up the shaft
  D  Hooded      a gabled stone hood over the lantern on two short piers, an offering ledge under it
Material sets (core/world/props_w2/w2_models.gd): w2s_hewn (the stone, a 1.6 m tile of hand-tooled block), w2s_iron, w2e_glass
(the belly: `lit` drives it), w2e_flame (the wick's flame). Baked vertex AO x tone. Each variant has <V>_LOD1 (a 40% copy);
collision is the game's own boxes (realm_wayfinding.gd). Origin: the ground at the plinth's centre; the light at 2.05 m.

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/way_lanterns.py -- [--review DIR]
"""
import bpy
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L

REVIEW = L.arg("--review", "")
ST, IR, GL, FL = "w2s_hewn", "w2s_iron", "w2e_glass", "w2e_flame"


def chamfer_block(P, key, c, size, R=None, bev=0.025):
    L.box(P, key, c, size, R, bevel=bev)


def plinth(P, R, crack=False):
    # a rough-cut plinth set deep in the ground, its top weathered to a slope
    chamfer_block(P, ST, (0, 0, 0.05), (0.66, 0.66, 0.8), R, 0.04)
    chamfer_block(P, ST, (0, 0, 0.48), (0.56, 0.56, 0.08), R, 0.02)
    if crack:
        # a split plinth: one corner block fallen a little away
        chamfer_block(P, ST, R @ Vector((0.27, -0.27, 0.32)) if R else (0.27, -0.27, 0.32), (0.18, 0.2, 0.22), L.rot(0.3, 0.08, -0.12), 0.02)
    # field stones round its foot
    for i, (x, y, s) in enumerate(((0.42, 0.18, 0.13), (-0.36, 0.33, 0.1), (-0.2, -0.44, 0.12), (0.3, -0.38, 0.08))):
        chamfer_block(P, ST, (x, y, s * 0.25), (s * 1.6, s * 1.3, s), L.rot(i * 1.3, 0.1 * i, 0.05), 0.02)


def shaft(P, R, top=1.82, soot=False):
    base = 0.52
    h = top - base
    # the shaft: square, slightly tapered (four lofted rings so it tapers), chamfered corners (8-sided section)
    rings = []
    for z, r in ((base, 0.17), (base + h * 0.5, 0.162), (top, 0.152)):
        ring = []
        for k in range(8):
            a = math.pi / 8 + math.tau * k / 8
            rr = r / math.cos(math.pi / 8) * (1.0 if k % 2 == 0 else 0.93)
            p = Vector((math.cos(a) * rr * 0.95, math.sin(a) * rr * 0.95, z))
            ring.append(R @ p if R else p)
        rings.append(ring)
    L.ring_loft(P, ST, rings)
    # the capital and the road-mark cut in the face toward the road (+Y)
    cap = R @ Vector((0, 0, top + 0.05)) if R else Vector((0, 0, top + 0.05))
    chamfer_block(P, ST, cap, (0.4, 0.4, 0.1), R, 0.025)
    for (ax, az), (bx, bz) in (((0, 1.0), (0, 1.45)), ((0, 1.38), (0.07, 1.3)), ((0, 1.38), (-0.07, 1.3)), ((-0.06, 1.1), (0.06, 1.1))):
        a = Vector((ax, 0.163, az))
        b = Vector((bx, 0.163, bz))
        if R:
            a, b = R @ a, R @ b
        L.beam(P, "w2s_iron", a, b, 0.018, 0.01)   # leaded into the cut: a dark iron line


def cage(P, at, R, broken=False, dent=False):
    """The iron lantern on top of the capital: base plate, four posts, glass hex belly, flame, stepped hat, finial."""
    def T(v):
        v = Vector(v)
        return at + (R @ v if R else v)
    L.box(P, IR, T((0, 0, 0.02)), (0.3, 0.3, 0.04), R, bevel=0.008)
    L.box(P, IR, T((0, 0, 0.045)), (0.22, 0.22, 0.015), R)
    for sx in (-1, 1):
        for sy in (-1, 1):
            L.beam(P, IR, T((sx * 0.12, sy * 0.12, 0.04)), T((sx * 0.11, sy * 0.11, 0.38)), 0.022, 0.022)
    # the glass: six panes round the flame (two gone on a broken one)
    n = 6
    for k in range(n):
        if broken and k in (1, 2):
            continue
        a0, a1 = math.tau * k / n, math.tau * (k + 1) / n
        r = 0.1
        p0 = (math.cos(a0) * r, math.sin(a0) * r)
        p1 = (math.cos(a1) * r, math.sin(a1) * r)
        L.quad(P, GL, T((p0[0], p0[1], 0.06)), T((p1[0], p1[1], 0.06)), T((p1[0], p1[1], 0.34)), T((p0[0], p0[1], 0.34)), two_sided=True)
        # the leading between panes
        L.beam(P, IR, T((p0[0], p0[1], 0.06)), T((p0[0], p0[1], 0.34)), 0.012, 0.012)
        L.beam(P, IR, T((p0[0], p0[1], 0.2)), T((p1[0], p1[1], 0.2)), 0.008, 0.008)
    # the wick and its flame
    L.cyl(P, IR, T((0, 0, 0.05)), T((0, 0, 0.12)), 0.025, 0.02, seg=6)
    L.tube(P, FL, [T((0, 0, 0.12)), T((0, 0, 0.16)), T((0, 0, 0.21)), T((0, 0, 0.25))], [0.012, 0.03, 0.022, 0.002], sides=7)
    # the hat: stepped, with a drip rim, a vent, a ring finial
    tilt = L.rot(0.0, 0.09, -0.05) if dent else Matrix.Identity(3)
    R2 = (R @ tilt) if R else tilt
    def H(v):
        return at + R2 @ Vector(v)
    L.box(P, IR, H((0, 0, 0.385)), (0.36, 0.36, 0.035), R2, bevel=0.006)
    pyr = [[H((math.cos(a) * r, math.sin(a) * r, z)) for a in [math.pi / 4 + math.tau * k / 4 for k in range(4)]]
           for r, z in ((0.25, 0.4), (0.13, 0.5), (0.05, 0.56))]
    L.ring_loft(P, IR, pyr)
    L.cyl(P, IR, H((0, 0, 0.56)), H((0, 0, 0.6)), 0.03, 0.03, seg=6)
    ring = [H((0.0, math.cos(a) * 0.045, 0.64 + math.sin(a) * 0.045)) for a in [math.tau * k / 10 for k in range(11)]]
    L.tube(P, IR, ring, [0.008] * len(ring), sides=5, cap=False)


def hood(P):
    """D: a gabled stone hood on two short piers over the lantern, an offering ledge."""
    for sx in (-1, 1):
        L.box(P, ST, (sx * 0.21, 0, 2.15), (0.1, 0.34, 0.58), bevel=0.015)
    for s in (-1, 1):
        L.box(P, ST, (0, s * 0.14, 2.54), (0.62, 0.34, 0.07), L.rot(0, -s * 0.62, 0), bevel=0.012)   # eaves down (was +s: a V)
    L.box(P, ST, (0, 0, 2.64), (0.64, 0.07, 0.06), bevel=0.01)
    L.box(P, ST, (0, 0.27, 1.78), (0.44, 0.18, 0.05), bevel=0.01)
    # offerings on the ledge: a wax stub and a small stone
    L.cyl(P, "w2s_wax", (0.12, 0.29, 1.805), (0.12, 0.29, 1.86), 0.022, 0.02, seg=7)
    L.box(P, ST, (-0.1, 0.3, 1.82), (0.06, 0.05, 0.04), L.rot(0.4), bevel=0.01)


def variant(name, lean=0.0, crack=False, broken=False, dent=False, hooded=False, x=0.0):
    P = L.Parts()
    R = L.rot(0.0, lean, lean * 0.4) if lean else None
    plinth(P, None, crack)
    shaft(P, R, soot=broken)
    top = Vector((0, 0, 1.82 + 0.1))
    at = (R @ top) if R else top
    cage(P, at, R, broken, dent)
    if hooded:
        hood(P)
    L.roughen(P, ST, 0.008, 6.0, seed=len(name))
    objs = L.finish(P, name)
    for o in objs:
        o.location.x = x
    return objs


def wall_lantern(name, x=0.0):
    """E: the same iron lantern hung from a wall bracket (the Weir Mill's door and loft): a back plate bolted to the wall
    (the origin, the wall's face at y = 0, the lantern standing out toward -Y), a forged arm with a scroll under it, a hook
    and a short chain, the cage below (its flame at -0.45 out, -0.58 down from the origin)."""
    P = L.Parts()
    # (1 Dec: the plate stood in the wall, y 0..0.03, its bolt heads loose on the face; the brace jumped 15 cm into a kinked,
    # open-ended curl) the plate on the wall's face, a curved brace from its foot up into the arm, a volute under the arm
    L.box(P, IR, (0, -0.015, 0.0), (0.09, 0.03, 0.42), bevel=0.008)
    for z in (-0.15, 0.15):
        L.cyl(P, IR, (0, -0.028, z), (0, -0.045, z), 0.018, 0.016, seg=6)
    L.beam(P, IR, (0, 0, 0.12), (0, -0.5, 0.12), 0.035, 0.035)
    brace = [Vector((0, -0.025 - 0.335 * math.sin(t * math.pi * 0.5), -0.14 + 0.26 * (1.0 - math.cos(t * math.pi * 0.5))))
             for t in [k / 8 for k in range(9)]]
    L.tube(P, IR, brace, [0.014] * len(brace), sides=6, cap=True)
    vol = [Vector((0, -0.17 + math.cos(math.pi * 0.5 + 6.6 * k / 20) * 0.05 * (1.0 - 0.7 * k / 20),
                   0.0525 + math.sin(math.pi * 0.5 + 6.6 * k / 20) * 0.05 * (1.0 - 0.7 * k / 20))) for k in range(21)]
    L.tube(P, IR, vol, [0.01 * (1.0 - 0.4 * k / 20) for k in range(21)], sides=5, cap=True)
    L.tube(P, IR, [Vector((0, -0.48, 0.12)), Vector((0, -0.48, 0.08)), Vector((0, -0.45, 0.04))], [0.01] * 3, sides=5)
    for k in range(3):
        c = Vector((0, -0.45, 0.02 - k * 0.05))
        ring = [c + Vector((math.cos(a) * 0.012 * (k % 2), math.sin(a) * 0.012 * (1 - k % 2), 0.022 * math.sin(a + 1.57))) for a in [math.tau * q / 8 for q in range(9)]]
        L.tube(P, IR, ring, [0.005] * 9, sides=4, cap=False)
    cage(P, Vector((0, -0.45, -0.76)), None)
    objs = L.finish(P, name)
    for o in objs:
        o.location.x = x
    return objs


def main():
    L.reset()
    groups = {
        "LanternA": variant("LanternA", x=0.0),
        "LanternB": variant("LanternB", lean=0.11, crack=True, x=1.6),
        "LanternC": variant("LanternC", broken=True, dent=True, x=3.2),
        "LanternD": variant("LanternD", hooded=True, x=4.8),
        "WallLantern": wall_lantern("WallLantern", x=6.4),
    }
    every = [o for g in groups.values() for o in g]
    L.vertex_ao(every, samples=24, dist=0.6)
    out = []
    for name, objs in groups.items():
        # one node per variant (its parts joined: a MultiMesh draws a variant as one mesh of four surfaces)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = name
        j.data.name = name
        j.location = (0, 0, 0)
        out.append(j)
    lods = L.lods(out, ratios=(0.4,), min_tris=100)
    L.export(out + lods, os.path.join(L.MODELS, "way_lanterns.glb"), "way_lanterns", fix=False)
    for j in out:
        print("VARIANT", j.name, L.tris(j), "tris")
    L.save_blend("way_lanterns")
    if REVIEW:
        for i, j in enumerate(out):
            j.location.x = i * 1.6
            if j.name == "WallLantern":
                j.location.z = 2.3                     # (hung as on the mill's wall: its plate 2.3 m up)
        for o in lods:
            o.hide_render = True
        L.review("way_lanterns", REVIEW, [((2.4, 5.2, 1.9), (2.4, 0, 1.4), 32), ((0.9, 1.6, 2.2), (0.0, 0.0, 2.0), 45),
                                          ((4.0, 1.4, 2.1), (3.2, 0.0, 2.05), 45), ((5.6, 1.7, 2.6), (4.8, 0, 2.1), 40),
                                          ((7.3, -1.7, 1.8), (6.4, -0.3, 1.85), 42)],
                 size=(1280, 720), samples=48, warm=[((i * 1.6, 0.0, 2.08), 6.0) for i in range(4)] + [((6.4, -0.45, 1.72), 6.0)], moon=0.3, ground=0.0)


if __name__ == "__main__":
    main()
