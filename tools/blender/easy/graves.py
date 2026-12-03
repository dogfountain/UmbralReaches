"""GRAVES (easy models, 25 Nov): the road's code-built burials (lore/road.gd _cairn_grave and _graves_west's pilgrim slab,
lore/scenes.gd _grave, Aldo's). Props glbs in the lore kit's frame (parts `<Part>__<set>`, art/models/props/); the head of every
grave is toward the game's -Z (Blender +Y), where the wooden marker stands:
  wayside_grave_cairn.glb    a long low earthen mound under a cairn of fieldstones, a leaning oak stake with a cross-bar
  wayside_grave_aldo.glb     a taller mound edged with twelve fieldstones the way the Rooted edged theirs, a sprig of oak laid on the breast,
                             a hull for its collision (1.1 x 0.35 x 2.1)
  wayside_grave_pilgrim.glb  the pilgrim with the stone pillow: a long low worn slab and a rounded stone at its head, a hull
Origin: the ground at the mound's centre; y up.

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/graves.py -- [--review DIR] [--only wayside_grave_aldo]
  (--only keeps the shared atlas: see rebuild_only; --src DIR takes the UVs from DIR's copies, e.g. the files as they were)
"""
import bmesh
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
ST, TM, EA = "w2s_stone", "w2s_timber", "w2s_earth"
PROPS = F.PROPS


def mound(P, key, rx, ry, rz, seed, lumps=0.08, n=28, rings=10, freq=1.6, squash=1.0, closed=False):
    """A half-ellipsoid mound (rx wide, ry long, rz high), lumpy, its foot sunk below the ground. squash < 1 keeps it full to near
    the top (a heaped grave with a flat back, not an egg); freq the lumps' scale; closed shuts its sunk foot."""
    out = []
    for j in range(rings):
        t = j / (rings - 1)
        ang = t * math.pi * 0.5
        c, s = math.cos(ang) ** squash, math.sin(ang)
        ring = []
        for k in range(n):
            a = math.tau * k / n
            bump = 1.0 + lumps * L.fbm(Vector((math.cos(a) * freq + seed, math.sin(a) * freq, t * 2.0 * freq / 1.6)), 3)
            ring.append(Vector((math.cos(a) * rx * c * bump, math.sin(a) * ry * c * bump, s * rz * bump - 0.05)))
        out.append(ring)
    out[-1] = [Vector((0.0, 0.0, rz - 0.05))] * n
    vr = L.ring_loft(P, key, out, close_ends=False)
    if closed:
        P.of(key).faces.new(vr[0][::-1])


def stake(P, at, lean, height=1.0, rng=None):
    base = Vector(at)
    top = base + Vector((lean, 0.0, height))
    L.tube(P, TM, [base + Vector((0, 0, -0.1)), base.lerp(top, 0.5), top], [0.038, 0.034, 0.03], sides=6, cap=True)
    c = base.lerp(top, 0.68)
    L.beam(P, TM, c + Vector((-0.24, 0, -0.02)), c + Vector((0.24, 0, 0.03)), 0.04, 0.04)
    L.cyl(P, IR_, c + Vector((0, -0.03, 0)), c + Vector((0, 0.03, 0)), 0.012, 0.012, seg=5)      # the nail


IR_ = "w2s_iron"


def fieldstone(P, c, s, rng):
    import easy_bake as B
    return B.rock(P, ST, c, (s * rng.uniform(1.0, 1.4), s * rng.uniform(0.9, 1.2), s * rng.uniform(0.7, 1.0)), rng.random() * 3, rng.uniform(-0.2, 0.2), seed=rng.random() * 9, flat=0.5)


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
    """s3 fix (1 Dec: the sprig floated 0.1 m over the mound on two-sided leaf cards, the mound was a smooth egg, open underneath):
    a heaped, lumpy grave with a fuller back, closed below the ground; the sprig laid on it, every point of it dropped onto the
    earth, its leaves thin closed blades."""
    from mathutils.bvhtree import BVHTree
    rng = random.Random(33)
    P = L.Parts()
    mound(P, EA, 0.6, 1.15, 0.34, 3.0, lumps=0.14, n=32, rings=12, freq=3.0, squash=0.82, closed=True)
    for k in range(9):                                       # clods of turned earth on it
        a, r = rng.uniform(0, math.tau), rng.uniform(0.2, 0.75)
        x, y = math.cos(a) * 0.6 * r, math.sin(a) * 1.15 * r
        F_ = 1 - r * r
        L.box(P, EA, (x, y, 0.34 * F_ ** 0.5 - 0.08), (rng.uniform(0.08, 0.14), rng.uniform(0.07, 0.12), 0.07), L.rot(rng.uniform(0, 3), rng.uniform(-0.3, 0.3)), bevel=0.02)
    for i in range(12):
        t = i / 12 * math.tau
        vs = fieldstone(P, (math.cos(t) * 0.75, math.sin(t) * 1.3 * -1, 0.09), 0.24, rng)
        dz = min(v.co.z for v in vs) + 0.012                 # (2 Dec: the edging stones stood 1-3 cm off the ground: bedded 1.2 cm in;
                                                             # the lore kit sinks the whole grave 5 cm more)
        for v in vs:
            v.co.z -= dz
    earth = BVHTree.FromBMesh(P.of(EA))

    def on(x, y, up=0.0):                                    # the earth's surface under (x, y)
        hit = earth.ray_cast(Vector((x, y, 2.0)), Vector((0, 0, -1)))
        return Vector((x, y, (hit[0].z if hit[0] is not None else 0.0) + up))
    # the oak sprig laid on the breast: a spine and five leaves
    spine = [on(0.0, -0.2, 0.012), on(0.02, -0.1, 0.012), on(0.04, 0.0, 0.012), on(0.03, 0.1, 0.012), on(0.0, 0.22, 0.01)]
    L.tube(P, TM, spine, [0.007, 0.0065, 0.006, 0.005, 0.004], sides=5, cap=True)
    for k in range(5):                                       # oak leaves off the spine, each outline point dropped on the earth
        sd = -1 if k % 2 else 1
        y0 = -0.15 + k * 0.08
        d = Vector((sd * 0.8, 0.6, 0.0)).normalized()
        w = Vector((-d.y, d.x, 0.0))
        b0 = Vector((0.02 * sd, y0, 0.0))
        outline = [b0 + d * (u * 0.13) + w * (v * 0.04) for u, v in ((0.0, 0.0), (0.3, 1.0), (0.65, 0.8), (1.0, 0.0), (0.65, -0.8), (0.3, -1.0))]
        top = [on(p.x, p.y, 0.008) for p in outline]       # (2 Dec: the leaves lay 1 cm proud: now on the earth, their underside in it)
        L.ring_loft(P, "w2s_cloth", [top, [c - Vector((0, 0, 0.011)) for c in top]], close_ends=True)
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


def SPRIG(c):                                                     # the pre-s3 aldo glb's sprig (floating over the breast; git show
    return c.z > 0.33 and abs(c.x) < 0.2 and -0.25 < c.y < 0.3   # 5c190bbe:art/models/props/wayside_grave_aldo.glb), else none


BUILDERS = {"wayside_grave_cairn": cairn, "wayside_grave_aldo": aldo, "wayside_grave_pilgrim": pilgrim}


def rebuild_only(names):
    """--only a,b: rebuild just these files on the family's existing atlas (art/textures/props_w2/easygraves_*.png is shared: a re-bake
    would move the other graves' UVs). The new mesh takes its atlas UVs from the old glb's nearest face (earth on earth, stone on
    stone, leaf on leaf); the old file's hull is kept as it was."""
    for nm in names:
        L.reset()
        P, C = BUILDERS[nm]()
        objs = L.finish(P, nm, smooth_keys=(EA,))
        before = set(bpy.data.objects)
        path = os.path.join(PROPS, nm + ".glb")
        bpy.ops.import_scene.gltf(filepath=os.path.join(L.arg("--src", PROPS), nm + ".glb"))      # --src DIR: the glbs whose UVs to take
        added = [o for o in bpy.data.objects if o not in before]
        old = [o for o in added if o.type == 'MESH' and o.name.startswith(nm + "__easygraves")][0]
        hull = [o for o in added if o.type == 'MESH' and "colonly" in o.name]
        mat = old.data.materials[0]
        has_sprig = any(SPRIG(p.center) for p in old.data.polygons)
        srcs = {}
        for part, keep in (("sprig", True), ("rest", False)):          # the old sprig's faces feed the new sprig, the rest the rest
            o2 = old.copy()
            o2.data = old.data.copy()
            bpy.context.scene.collection.objects.link(o2)
            bm = bmesh.new()
            bm.from_mesh(o2.data)
            sprig = [f for f in bm.faces if SPRIG(f.calc_center_median())]
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f in sprig) != keep], context='FACES')
            bm.to_mesh(o2.data)
            bm.free()
            srcs[part] = o2
        for o in objs:
            o.data.materials.clear()
            o.data.materials.append(mat)
            for uv in list(o.data.uv_layers):
                o.data.uv_layers.remove(uv)
            o.data.uv_layers.new(name="UVMap")
            while o.data.color_attributes:
                o.data.color_attributes.remove(o.data.color_attributes[0])
            m = o.modifiers.new("uv", 'DATA_TRANSFER')
            m.object = srcs["sprig" if has_sprig and o.name.rpartition("__")[2] in ("w2s_cloth", "w2s_timber", "cloth", "timber") else "rest"]
            m.use_loop_data = True
            m.data_types_loops = {'UV'}
            m.loop_mapping = 'POLYINTERP_NEAREST'
            bpy.ops.object.select_all(action='DESELECT')
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        new = bpy.context.view_layer.objects.active
        for o in added + list(srcs.values()):
            if o not in hull:
                bpy.data.objects.remove(o)
        new.name = new.data.name = nm + "__easygraves"
        L.export([new] + hull, path, nm, fix=False)
        print("MODEL", nm, L.tris(new), "tris")


def main():
    import easy_bake as B
    only = L.arg("--only", "")
    if only:
        rebuild_only(only.split(","))
        return
    L.reset()
    jobs = {"wayside_grave_cairn": cairn(), "wayside_grave_aldo": aldo(), "wayside_grave_pilgrim": pilgrim()}
    models, offs, hulls = {}, {}, {}
    for i, (fn, (P, C)) in enumerate(jobs.items()):
        objs = L.finish(P, fn, smooth_keys=(EA,))
        for o in objs:
            o.location.x = i * 3.0
        F.tint(objs, "w2s_stone", (0.85, 0.85, 0.82), 0.3, 0.3, i)
        F.tint(objs, "w2s_cloth", (0.35, 0.55, 0.22), 0.9, 0.3, i)
        models[fn] = objs
        offs[fn] = (i * 3.0, 0, 0)
        if C is not None:
            h = L.colonly(C, "Grave")
            h.name = h.data.name = "Grave-convcolonly"
            h.hide_render = True
            hulls[fn] = [h]
    res = B.bake_atlas(models, "easygraves", size=2048, offsets=offs)
    B.export_props(res, "easygraves", hulls)
    L.save_blend("graves")
    if REVIEW:
        for k, o in enumerate(res.values()):
            o.location.x = k * 3.0
        L.review("graves", REVIEW, [((3.0, -6.0, 3.6), (3.0, 0.0, 0.2), 38), ((0.0, -3.0, 1.6), (0.0, 0.3, 0.3), 45),
                                    ((3.0, -3.0, 1.6), (3.0, 0, 0.3), 45), ((6.0, -3.0, 1.6), (6.0, 0, 0.3), 45)],
                 size=(1280, 720), samples=40, warm=[((3.0, -1.0, 1.4), 10.0)], moon=1.4, ground=0.0)


if __name__ == "__main__":
    main()
