"""The solid ground flora that core/world/realm/tree_gen.gd still lofted in code (1 Dec, the model check's family 7): mushrooms,
glowcaps, lily pads, cinders and the quarries' fallen scaffolding, as Blender ground kinds (FloraAssets.GROUND reads
art/models/flora/ground_<kind>.glb: `<id>_bark` the solid mesh, `<id>_META` its (spread, height, radius)). The surfaces take the
game's flora materials by name: flora_cap (vertex colour), flora_glow (the glowcaps' wisp light), flora_ember (the cinders),
bark_dead (the scaffold's weathered wood). The card kinds (flowers, litter, moss, ash drifts) stay in code: their atlas cells
are the realm foliage atlas's, which the Blender flora atlases do not carry.

  UMBRAL_REDUCE=0 tools/blender/run.sh flora/flora_solid.py [-- --kind mushroom,glowcap]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import bpy
import bmesh
from mathutils import Vector as V
import prop_lib as P  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
KINDS = {"mushroom": 3, "glowcap": 1, "lily": 1, "cinders": 1, "scaffold": 2}
ONLY = args[args.index("--kind") + 1].split(",") if "--kind" in args else list(KINDS)
OUT = os.path.join(P.MODELS, "flora")


class Coloured:
    """Parts by colour, merged into one mesh with a vertex-colour layer."""

    def __init__(self, seed):
        self.parts = []
        self.rng = random.Random(seed)

    def part(self, col):
        p = P.Part(self.rng.randint(0, 99999))
        self.parts.append((p, col))
        return p


def mesh_of(name, cp, mat_name, tile=0.5):
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for p, col in cp.parts:
        for st, sub in p.sets.items():
            bmesh.ops.remove_doubles(sub, verts=sub.verts[:], dist=1e-5)
            zs = [v.co.z for v in sub.verts]
            if zs and max(zs) - min(zs) < 0.03:                                # a flat part (a lily pad): faces up, whatever the recalc says
                for f in sub.faces:
                    if f.normal.z < 0.0:
                        f.normal_flip()
            else:
                bmesh.ops.recalc_face_normals(sub, faces=sub.faces[:])
            me = bpy.data.meshes.new("_t")
            sub.to_mesh(me)
            sub.free()
            n0 = len(bm.faces)
            bm.from_mesh(me)
            nm_ = me.name
            me = None
            P.drop_mesh(nm_)
            bm.faces.ensure_lookup_table()
            for f in bm.faces[n0:]:
                for lp in f.loops:
                    z = lp.vert.co.z
                    k = 0.65 + 0.35 * max(0.0, min(1.0, (lp.vert.normal.z + 1.0) * 0.5))
                    k *= 0.75 + 0.25 * max(0.0, min(1.0, z / 0.15))
                    lp[col_layer] = (col[0] * k, col[1] * k, col[2] * k, 1.0)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-9], context='FACES_ONLY')
    for f in bm.faces:
        f.smooth = True
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for lp in f.loops:
            co = lp.vert.co
            u, v = ((co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y))
            lp[uv_layer].uv = (u / tile, v / tile)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    P._active_col(me)
    m = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mushroom(cp, at, h, col, glow=False):
    """A stem bending a little, a cap (domed, a rolled rim, gills under it), spots on some."""
    rng = cp.rng
    stem = cp.part((0.82, 0.78, 0.7) if not glow else (0.8, 0.95, 0.9))
    lean = V((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0)) * h
    r = h * rng.uniform(0.09, 0.13)
    top = V(at) + V((0, 0, h)) + lean
    stem.tube("daub", [(V(at) + V((0, 0, -0.03)), r * 1.25, r * 1.25), (V(at) + V((0, 0, h * 0.4)) + lean * 0.3, r, r),
                       (top, r * 0.85, r * 0.85)], 5)
    cr = h * rng.uniform(0.42, 0.6)
    cap = cp.part(col)
    prof = [(cr * 0.15, -cr * 0.05), (cr * 0.85, -cr * 0.06), (cr, 0.0), (cr * 0.96, cr * 0.18), (cr * 0.78, cr * 0.38),
            (cr * 0.45, cr * 0.52), (0.0, cr * 0.56)]
    cap.lathe("daub", prof[1:], 8, cap0=True, cap1=False, at=top, lump=0.03)
    gill = cp.part((col[0] * 0.75 + 0.15, col[1] * 0.75 + 0.12, col[2] * 0.75 + 0.1))
    gill.lathe("daub", [(cr * 0.82, -cr * 0.055), (r * 1.1, -cr * 0.12)], 8, cap0=False, cap1=False, at=top)
    return top, cr


def build_kind(kind):
    objs = []
    for v in range(KINDS[kind]):
        tid = "%s_%d" % (kind, v)
        cp = Coloured(sum(ord(ch) * (i + 1) for i, ch in enumerate(tid)))
        rng = cp.rng
        mat, h, spread, r = "flora_cap", 0.3, 0.4, 1.0
        if kind == "mushroom":
            cols = [(0.55, 0.38, 0.22), (0.7, 0.55, 0.32), (0.5, 0.18, 0.12)]
            for k in range(rng.randint(2, 3)):
                at = V((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0))
                c = cols[(v + k) % 3]
                top, cr = mushroom(cp, at, rng.uniform(0.08, 0.2), c)
                if v == 2:                                                    # the red caps carry pale warts
                    spots = cp.part((0.9, 0.86, 0.78))
                    for q in range(5):
                        a = rng.uniform(0, math.tau)
                        rr = rng.uniform(0.2, 0.7) * cr
                        spots.blob("daub", top + V((math.cos(a) * rr, math.sin(a) * rr, cr * 0.56 * (1 - (rr / cr) ** 2) * 0.9 + 0.004)),
                                   (cr * 0.1, cr * 0.1, cr * 0.04), sub=1, rough=0.0)
            h, spread = 0.3, 0.4
        elif kind == "glowcap":
            mat = "flora_glow"
            for k in range(rng.randint(2, 3)):
                at = V((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0))
                mushroom(cp, at, rng.uniform(0.07, 0.16), (0.9, 1.0, 0.95), glow=True)
            h, spread = 0.25, 0.4
        elif kind == "lily":
            for k in range(rng.randint(3, 4)):
                c = V((rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), 0.005 + k * 0.004))
                rr = rng.uniform(0.14, 0.3)
                notch = rng.uniform(0, math.tau)
                pad = cp.part((0.2, 0.32, 0.16) if k % 2 else (0.3, 0.36, 0.15))
                bm = pad.bm("daub")
                segs = 12
                ctr = bm.verts.new(c)
                ring = []
                for j in range(segs + 1):
                    a = notch + 0.3 + (math.tau - 0.6) * j / segs
                    ring.append(bm.verts.new(c + V((math.cos(a) * rr, math.sin(a) * rr, 0.012 * math.sin(j * 2.1)))))
                for j in range(segs):
                    bm.faces.new([ctr, ring[j], ring[j + 1]])
                # (one-sided, facing up: a pad lies on the water and its underside is never seen; a 6 mm solidified pad's
                # shell came out turned in by the normal recalc, the ray scan's 190 rays through it)
                if rng.random() < 0.45:                                       # a water lily's flower
                    fl = cp.part((0.92, 0.9, 0.84))
                    for q in range(7):
                        a = q * math.tau / 7
                        d = V((math.cos(a), math.sin(a), 0.45)).normalized()
                        fl.blob("daub", c + V((0, 0, 0.02)) + d * 0.04, (0.045, 0.018, 0.012), m=P.frame(d) @ P.rotx(math.pi / 2), sub=1,
                                rough=0.05)
                    cp.part((0.95, 0.75, 0.2)).blob("daub", c + V((0, 0, 0.035)), (0.018, 0.018, 0.014), sub=1, rough=0.0)
            h, spread = 0.05, 0.9
        elif kind == "cinders":
            mat = "flora_ember"
            for k in range(rng.randint(3, 4)):
                c = V((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), -0.01))
                rr = rng.uniform(0.04, 0.09)
                cp.part((1.0, 0.55, 0.3)).blob("daub", c + V((0, 0, rr * 0.35)), (rr, rr * 0.85, rr * 0.6), sub=2, rough=0.3, flat=0.4)
            h, spread = 0.1, 0.5
        else:                                                                 # scaffold: split planks and poles, a broken trestle
            mat = "bark_dead"
            wood = cp.part((0.75, 0.68, 0.6))
            for k in range(3 + v):
                a = rng.uniform(0, math.tau)
                d = V((math.cos(a), math.sin(a), 0))
                ln = rng.uniform(2.0, 3.6)
                c = V((rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), 0.06 + 0.07 * k))
                if k % 2 == 0:
                    wood.plank("timber", c, (ln, 0.24, 0.05), m=P.rotz(a), warp=0.02, bevel=0.01)
                else:
                    wood.rod("timber", c - d * ln * 0.5, c + d * ln * 0.5 + V((0, 0, rng.uniform(-0.1, 0.25))), 0.06, n=7, r1=0.05,
                             lump=0.05)
            tb = V((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), 0))
            for s in (-1, 1):                                                 # the trestle's splayed legs, one snapped
                wood.rod("timber", tb + V((s * 0.4, -0.2, 0)), tb + V((s * 0.15, 0.0, 0.85 if s < 0 else 0.45)), 0.04, n=6)
            wood.plank("timber", tb + V((0, 0.0, 0.88)), (1.1, 0.12, 0.06), m=P.roty(0.5), warp=0.01)
            h, spread, r = 0.9, 1.6, 1.0
        objs.append(mesh_of(tid + "_bark", cp, mat))
        e = bpy.data.objects.new(tid + "_META", None)
        bpy.context.scene.collection.objects.link(e)
        e.scale = (spread, r, h)                                              # (Blender x, y, z) -> the game's (spread, h, r)
        objs.append(e)
        tris = sum(len(pg.vertices) - 2 for pg in objs[-2].data.polygons)
        print("FLORA_SOLID %s %d tris" % (tid, tris))
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "ground_%s.glb" % kind), export_format='GLB', use_selection=True,
                              use_active_scene=True, export_apply=True, export_yup=True, export_materials='EXPORT',
                              export_image_format='NONE', export_normals=True, export_texcoords=True, export_vertex_color='ACTIVE')


def main():
    for kind in ONLY:
        sc = P.scene("FloraSolid_" + kind)
        with bpy.context.temp_override(scene=sc):
            build_kind(kind)


main()
