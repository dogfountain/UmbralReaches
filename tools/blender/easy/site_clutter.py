"""SITE CLUTTER (easy models, 25 Nov): the small lived-in props of the yards and camps that site_props.gd still built from code
(bucket, log, kindling, hay). Props glbs in the lore kit's frame (art/models/props/, parts `<Part>__<set>`), foot at y = 0, the middle
at the origin in xz, the sizes of the cheap meshes they replace (a bucket 0.3 high and 0.4 across, a log 1.2 m, kindling 0.45 m
sticks, a hay roll 0.8 m long and 0.6 across):
  site_bucket_a / _b   a stave bucket with two iron hoops and a rope bail; b lies on its side with the bail dropped
  site_log_a / _b      a felled log with bark, knots, an axe-cut end and a broken branch stub; b is split, its flat face up
  site_kindling_a / _b a bundle of split sticks tied with twine; b a loose scatter beside a sliver of bark
  site_hay_a / _b      a round bale on its side bound with twine and ragged with loose straw; b a slumped, half-spread flake

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/site_clutter.py -- [--review DIR] [--only site_log_a,site_hay_b]
  (--only keeps the shared atlas: the named files take their UVs from their old glb, see rebuild_only)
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
    """s3 fix (1 Dec): the end-grain discs sat inside an open bark tube (a magenta ring round each end, a crescent on b where the disc
    was off the bent tube's axis) and flat bark flaps were stuck on. Now the bark is closed and each end disc sits flush across the
    whole end, square to the log's own axis there; b is truly split: a half log, riven face up."""
    rng = random.Random(seed)
    P = L.Parts()
    BK, EG = "w2s_bark", "w2s_endgrain"
    pts, rad = [], []
    for i in range(13):
        t = i / 12
        pts.append(Vector((0.0 if split else 0.02 * math.sin(t * 5), -0.6 + 1.2 * t, 0.16 + (0.0 if split else 0.01 * math.sin(t * 7)))))
        rad.append(0.165 + 0.012 * math.sin(t * 9 + seed))
    if not split:
        L.tube(P, BK, pts, rad, sides=16, cap=True)
        for end, sg in ((0, -1), (12, 1)):                                  # the sawn ends: a disc over the whole end, a hair proud
            c = pts[end]
            d = (pts[end] - pts[end - sg]).normalized()
            L.cyl(P, EG, c - d * 0.014, c + d * 0.005, rad[end] * 0.97, rad[end] * 0.97, seg=16, cap=True)
        for (t, side) in ((0.3, 1), (0.72, -1)):                    # a knot and a broken branch stub, rooted inside the bark
            c = Vector((side * 0.13, -0.6 + 1.2 * t, 0.19))
            L.cyl(P, BK, c, c + Vector((side * 0.13, 0.03, 0.08)), 0.036, 0.026, seg=8)
            L.cyl(P, EG, c + Vector((side * 0.13, 0.03, 0.08)) * 0.99, c + Vector((side * 0.135, 0.031, 0.083)), 0.025, 0.025, seg=8)
    else:
        rad = [0.158 + 0.004 * math.sin(i * 1.3 + seed) for i in range(13)]
        ZC = 0.17                                                    # the riven face: one flat plane, a little above the axis
        n = 14

        def half(c, r, zax):                                         # the section below the cut, (x, z) round the axis at zax
            al = math.asin(max(-0.9, min(0.9, (ZC - zax) / r)))
            return [Vector((c.x + r * math.cos(a), c.y, zax + r * math.sin(a))) for a in [al - (math.pi + 2 * al) * k / n for k in range(n + 1)]]
        L.ring_loft(P, BK, [half(p_, r, r) for p_, r in zip(pts, rad)], close_ends=True)
        for end, sg in ((0, -1), (12, 1)):                           # half end-grain slabs, flush over each end
            a, b = pts[end].copy(), pts[end].copy()
            a.y -= sg * 0.014
            b.y += sg * 0.005
            L.ring_loft(P, EG, [half(a, rad[end] * 0.97, rad[end]), half(b, rad[end] * 0.97, rad[end])], close_ends=True)
        w = 2 * math.sqrt(min(rad) ** 2 - (ZC - min(rad)) ** 2) * 0.97
        L.box(P, TM, Vector((0.0, 0.0, ZC + 0.002)), (w, 1.19, 0.012), None, bevel=0.004)   # the riven face
        for k in range(6):
            L.box(P, TM, Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.5, 0.5), ZC + 0.008)), (0.006, rng.uniform(0.1, 0.3), 0.006), L.rot(rng.uniform(-0.1, 0.1)))
    L.roughen(P, BK, 0.005, 9.0, seed=seed)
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
        # s3 fix (1 Dec: overlapping rectangular slabs read as planks): a slumped heap of loose straw, a low lumpy mound strewn with
        # strands lying every way, a few spilled on the ground round it
        def R(a):
            return 0.45 * (1.0 + 0.12 * math.sin(3 * a + 1.0) + 0.07 * math.sin(5 * a + 2.0))

        def H(rn):
            return 0.17 * max(0.0, 1.0 - rn * rn) ** 0.7

        n = 28
        rings = []
        for rn in (1.0, 0.92, 0.78, 0.6, 0.4, 0.2):
            rings.append([Vector((math.cos(math.tau * k / n) * R(math.tau * k / n) * rn, math.sin(math.tau * k / n) * R(math.tau * k / n) * rn, H(rn) + (0.0 if rn == 1.0 else 0.012 * math.sin(k * 2.3 + rn * 9))))
                          for k in range(n)])
        L.ring_loft(P, TH, rings, close_ends=True)
        from mathutils.bvhtree import BVHTree
        heap = BVHTree.FromBMesh(P.of(TH))                           # (built before any strand: the heap alone)

        def on(rn, a):
            return Vector((math.cos(a) * R(a) * rn, math.sin(a) * R(a) * rn, H(min(rn, 1.0)) + 0.004))
        def lay(b, e):                                               # (2 Dec: straight strands stood off the heap's curve and
            pts = []                                                 # off the ground at its foot, quills): each strand now
            for q in range(5):                                       # follows the heap and the ground, 5 points along it
                p = b.lerp(e, q / 4.0)
                hit = heap.ray_cast(Vector((p.x, p.y, 1.0)), Vector((0, 0, -1)))
                p.z = max(hit[0].z if hit[0] is not None else 0.0, 0.0) + 0.002
                pts.append(p)
            L.tube(P, TH, pts, [0.0038] * 5, sides=3, cap=True)
        for i in range(150):                                         # strands on the heap
            rn, a = math.sqrt(rng.uniform(0.0, 0.9)), rng.uniform(0, math.tau)
            b = on(rn, a)
            d = rng.uniform(0, math.tau)
            ln = rng.uniform(0.14, 0.32)
            lay(b, Vector((b.x + math.cos(d) * ln, b.y + math.sin(d) * ln, 0.0)))
        for i in range(26):                                          # spilled round the foot
            a = rng.uniform(0, math.tau)
            lay(on(rng.uniform(0.82, 0.98), a), on(rng.uniform(1.05, 1.25), a + rng.uniform(-0.5, 0.5)))
    L.roughen(P, TH, 0.008, 9.0, seed=seed)
    return L.finish(P, nm)


BUILDERS = {"site_bucket_a": (bucket, False, 1), "site_bucket_b": (bucket, True, 2), "site_log_a": (log, False, 3), "site_log_b": (log, True, 4),
            "site_kindling_a": (kindling, False, 5), "site_kindling_b": (kindling, True, 6), "site_hay_a": (hay, False, 7), "site_hay_b": (hay, True, 8)}


def rebuild_only(names):
    """--only a,b: rebuild just these files on the family's existing atlas (art/textures/props_w2/easyclutter_*.png is shared, so a
    re-bake would move every other model's UVs). The new mesh takes its atlas UVs from the old glb's nearest face: the same kind of
    surface sits in the same place (bark on bark, end grain on end grain, straw on straw)."""
    for nm in names:
        L.reset()
        fn, flag, seed = BUILDERS[nm]
        objs = fn(flag, seed, nm)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        new = bpy.context.view_layer.objects.active
        before = set(bpy.data.objects)
        path = os.path.join(PROPS, nm + ".glb")
        bpy.ops.import_scene.gltf(filepath=path)
        old = [o for o in bpy.data.objects if o not in before and o.type == 'MESH' and o.name.startswith(nm + "__easyclutter")][0]
        mat = old.data.materials[0]
        new.data.materials.clear()
        new.data.materials.append(mat)
        for uv in list(new.data.uv_layers):
            new.data.uv_layers.remove(uv)
        new.data.uv_layers.new(name="UVMap")
        while new.data.color_attributes:
            new.data.color_attributes.remove(new.data.color_attributes[0])
        m = new.modifiers.new("uv", 'DATA_TRANSFER')
        m.object = old
        m.use_loop_data = True
        m.data_types_loops = {'UV'}
        m.loop_mapping = 'POLYINTERP_NEAREST'
        bpy.ops.object.select_all(action='DESELECT')
        new.select_set(True)
        bpy.context.view_layer.objects.active = new
        bpy.ops.object.modifier_apply(modifier=m.name)
        for o in [o for o in bpy.data.objects if o not in before]:
            bpy.data.objects.remove(o)
        new.name = new.data.name = nm + "__easyclutter"
        L.export([new], path, nm, fix=False)
        print("MODEL", nm, L.tris(new), "tris")


def main():
    import easy_bake as B
    only = L.arg("--only", "")
    if only:
        rebuild_only(only.split(","))
        return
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
