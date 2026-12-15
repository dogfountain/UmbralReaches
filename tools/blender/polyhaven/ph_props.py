"""Kit props from Poly Haven scans (CC0), 14 Dec: barrel, buckets, chest, stool, cupboard, spinning wheel, the fire rings' stones,
kindling, the field stones and site rubble. The hand is ph_lib.py's; every model keeps the shipped file's box, pivot, node
names and collision, and draws as a baked prop set (`<Part>__easy<name>`: WestKit._baked_prop_mat, art/textures/props_w2/).

  tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup \
      -P tools/blender/polyhaven/ph_props.py -- --only barrel,chest [--stage build|grade|all] [--src DIR] [--raw DIR] [--orig DIR]
      [--props-out DIR] [--tex-out DIR] [--rocks-out DIR]
  stages: build = geometry, raw bakes (to --raw) and the GLBs; grade = raw bakes -> the game's pictures (seconds: regrade freely)
  --orig: a folder holding the shipped GLBs as they were before the first run (default: art/models/props itself; a model's
          collision and kept parts survive a re-run either way)
Sources: polyhaven_<id>/ under --src, from https://polyhaven.com/a/<id> (authors in assets/provenance.csv).
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector as V

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ph_lib as P  # noqa: E402

ORIG = os.path.expanduser(P.arg("--orig", P.PROPS))
STAGE = P.arg("--stage", "all")
ONLY = [s for s in (P.arg("--only", "") or "").split(",") if s]

# name -> (albedo x k in linear light, saturation, tint, halvings of the 2048 bake): tuned against the neighbours in game stills
# (14 Dec, second pass: at the survey's x0.5, and with the bake's whole AO in the ORM (ph_lib.grade's ao_k), the barrels stood
# at a quarter of the crates beside them, the cupboard was black in the crypt and the field stones a quarter of the kit's stone
# they replaced. The neighbours are r37_timber 0.12/0.08/0.05 and r37_stone 0.18/0.16/0.13 in linear light.
# Third pass: the wood scans take timber's sky-bounce fill (WestKit.SCAN_WOOD), which is what the second pass missed (the
# deep halls' cupboards drew at a fifth of the old ones), so they are graded against r37_timber itself (luminance 0.087):
# barrel and kindling at 0.9 of it, chest 0.8, the pale stool and the dark-stained cupboard and wheel two thirds, the buckets
# (orange oak, the brightest of them in moonlight) about half. SiteProps' x1.6 lift in the open is NOT theirs: it answers
# the old models' dark vertex tone, and with it the barrels and buckets glowed pale beside the crates (tried, 15 Dec).
# The stone scans sit at three quarters of r37_stone: older, darker things.
# Fourth pass (15 Dec, the stool): the scan is a pale weathered stool with its blue at 0.58 of its red and a roughness near
# 0.55. In the deep halls it drew as a grey ghost with a cold edge (seat 24/24/44 in sRGB where the timber stool was
# 38/21/25): the room's blue haze mirrored in the smooth seat, and under it an albedo the sky fill's own blue outweighed.
# Tinted to the cupboard's hue and its roughness lifted to timber's 0.8. At r37_timber's own luminance (x0.8: 0.146/0.079/
# 0.046) the seat was still 23/14/22: the fill's flat blue is a constant, so the wood has to outweigh it. It stands at the
# timber stool's drawn tone instead (r37_timber under SiteProps' lift, 0.19/0.117/0.068): 0.19/0.108/0.053)
GRADE = {
    "easybarrel": dict(k=0.95, sat=0.95, shrink=0),
    "easybucket": dict(k=0.5, sat=0.75, shrink=1),
    "easytub": dict(k=0.8, sat=0.75, shrink=1),
    "easychest": dict(k=0.7, sat=0.9, shrink=0),
    "easystool": dict(k=1.05, sat=1.1, tint=(1.08, 0.92, 0.6), shrink=1, arm=False, rough_k=1.5, rough_min=0.7),
    "easycupboard": dict(k=2.0, sat=0.9, shrink=0),
    "easywheel": dict(k=1.6, sat=0.9, shrink=0),
    "easyfirepit": dict(k=0.9, sat=0.7, shrink=1, metal=False),
    "easybranches": dict(k=1.2, sat=0.75, shrink=1, metal=False),
    "easystones": dict(k=1.4, sat=0.6, shrink=0, arm=False),
}


def gb(x0, x1, y0, y1, z0, z1):
    """A box in the game's frame (y up) as Blender's (lo, hi)."""
    return V((x0, -z1, y0)), V((x1, -z0, y1))


def low_from(his, name, target, sharp=50.0):
    lo = P.join([P.dup(h) for h in his], name)
    P.weld(lo)
    P.drop_hidden(lo)
    return P.decimate(lo, target, sharp)


def col_of(file):
    return P.shipped(os.path.join(ORIG, file), lambda n: "-colonly" in n)


def out(file):
    os.makedirs(P.PROPS, exist_ok=True)
    return os.path.join(P.PROPS, file)


def centre_floor(objs, s=1.0):
    """Scale by s, the box's middle to the origin in plan, its floor to z = 0."""
    lo, hi = P.bbox(objs)
    m = Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Translation((-(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, -lo.z))
    P.xform(objs, m)


# --- barrels ---------------------------------------------------------------------------------------------------------
# The barrel stands by the dozen in a town, in MultiMeshes, and a collapse cannot take the scan under ~5,000 triangles without
# breaking its hoops. So it carries a far LOD made by hand: a 16-sided lathe of the scan's own profile (416 triangles), baked
# from the same scan into its own corner of the same atlas (the scan's UVs are pressed into the left 85 %). The file holds it
# as `<name>-lod1-e<mm>`; tools/import/prop_lod_fold.gd (the GLB's post-import script) folds it into the drawn mesh as its
# LOD at that error, so every reader of the file sees one mesh and a batch a few metres off draws 416 triangles a barrel.

FAR_U = 0.85                                                    # the scan's UVs keep u < 0.85; the far LOD has the rest


def _barrel_far(his, name, seg=16):
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(h, dg) for h in his]
    H = max(v.co.z for h in his for v in h.data.vertices)

    def cast(origin, d):
        """The nearest hit of a ray on the scan, or None."""
        best = None
        for t in trees:
            hit = t.ray_cast(origin, d)
            if hit[0] is not None and (best is None or hit[3] < best[1]):
                best = (hit[0], hit[3])
        return best[0] if best else None

    def r_out(z, pct=90.0):                                     # the scan's outer radius at a height, from 48 rays inward
        rs = []
        for i in range(48):
            a = math.tau * (i + 0.5) / 48
            d = V((math.cos(a), math.sin(a), 0.0))
            hit = cast(d * 2.0 + V((0, 0, z)), -d)
            if hit is not None:
                rs.append(math.hypot(hit.x, hit.y))
        return float(np.percentile(rs, pct))

    def r_in(z):                                                # the chime's inner wall, from the axis outward
        rs = []
        for i in range(48):
            a = math.tau * (i + 0.5) / 48
            d = V((math.cos(a), math.sin(a), 0.0))
            hit = cast(V((0, 0, z)), d)
            if hit is not None:
                rs.append(math.hypot(hit.x, hit.y))
        return float(np.percentile(rs, 20.0))
    k = 0.5 * (1.0 + 1.0 / math.cos(math.pi / seg))            # between inscribed and circumscribed: the silhouette's mean
    # the scan's profile every 5 mm (the middle radius round the barrel: the bung is one side's), then a ring's radius is the
    # profile's mean about its height: the lathe runs between the staves and the hoops' faces, which stay in the normal map
    fz = np.linspace(0.004, H - 0.004, int(H / 0.005))
    fr = np.array([r_out(float(zz), 50.0) for zz in fz])
    zs = (0.0, 0.035, 0.13, 0.28, H * 0.5, H - 0.28, H - 0.13, H - 0.035, H)
    side = []
    for i, zk in enumerate(zs):
        w = 0.5 * min(abs(zk - zs[j]) for j in (i - 1, i + 1) if 0 <= j < len(zs))
        side.append((float(fr[np.abs(fz - zk) <= max(w, 0.006)].mean()) * k, zk))
    heads = [cast(V((0.1 * math.cos(a), 0.1 * math.sin(a), H + 1.0)), V((0, 0, -1))) for a in (0.3, 2.4, 4.5)]
    feet = [cast(V((0.1 * math.cos(a), 0.1 * math.sin(a), -1.0)), V((0, 0, 1))) for a in (0.3, 2.4, 4.5)]
    z_lid = float(np.median([p2.z for p2 in heads]))             # the heads sit inside the chime
    z_base = float(np.median([p2.z for p2 in feet]))
    r_top = min(r_in((z_lid + H) * 0.5), side[-1][0] - 0.008)
    r_bot = min(r_in(z_base * 0.5), side[0][0] - 0.008)
    P.log("barrel far: side", [(round(r, 3), round(zz, 3)) for r, zz in side], "heads", round(z_base, 3), round(z_lid, 3),
          "inner", round(r_bot, 3), round(r_top, 3))
    rings = [(r_bot, z_base), (r_bot, 0.0)] + side + [(r_top, H), (r_top, z_lid)]
    verts = [(0.0, 0.0, z_base)]
    for r, zz in rings:
        verts += [(r * math.cos(math.tau * i / seg), r * math.sin(math.tau * i / seg), zz) for i in range(seg)]
    verts.append((0.0, 0.0, z_lid))
    top_c = len(verts) - 1
    n_side0, n_side1 = 2, 2 + len(side) - 1                     # the rings the side strip runs between

    def polar(path, j, i, centre):                             # an end's UV: a disc, its radius the way along the end's profile
        total = path[-1]
        t = 1.0 - path[j] / total
        a = math.tau * i / seg
        return (0.978 + 0.019 * t * math.cos(a), centre + 0.019 * t * math.sin(a))
    # the way from the chime's outer edge inward: rim, wall, head
    bot_path = [0.0, side[0][0] - r_bot, side[0][0] - r_bot + z_base, side[0][0] - r_bot + z_base + r_bot]
    top_path = [0.0, side[-1][0] - r_top, side[-1][0] - r_top + (H - z_lid), side[-1][0] - r_top + (H - z_lid) + r_top]

    def uv(j, i):
        """Ring j (0 = the bottom head's edge ... last = the top head's edge), column i (0..seg: seg is the seam's far side)."""
        if n_side0 <= j <= n_side1 and uv.side:
            return (0.87 + 0.08 * rings[j][1] / H, 0.004 + 0.992 * i / seg)
        if j <= n_side0:
            return polar(bot_path, 2 - j, i, 0.80)
        return polar(top_path, j - n_side1, i, 0.90)
    faces = []
    uvs = []
    uv.side = False
    for i in range(seg):                                        # the two heads' fans
        a, b2 = 1 + i, 1 + (i + 1) % seg
        faces.append((0, b2, a))
        uvs.append([polar(bot_path, 3, 0, 0.80), uv(0, i + 1), uv(0, i)])
        a, b2 = 1 + (len(rings) - 1) * seg + i, 1 + (len(rings) - 1) * seg + (i + 1) % seg
        faces.append((top_c, a, b2))
        uvs.append([polar(top_path, 3, 0, 0.90), uv(len(rings) - 1, i), uv(len(rings) - 1, i + 1)])
    for j in range(len(rings) - 1):
        uv.side = n_side0 <= j and j + 1 <= n_side1
        for i in range(seg):
            a, b2 = 1 + j * seg + i, 1 + j * seg + (i + 1) % seg
            c, d = b2 + seg, a + seg
            faces.append((a, b2, c, d))
            uvs.append([uv(j, i), uv(j, i + 1), uv(j + 1, i + 1), uv(j + 1, i)])
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="UVMap")
    flat = [c for f in uvs for q in f for c in q]
    layer.data.foreach_set("uv", flat)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    P.shade(o, 50.0)
    return o


def _press_u(o, k):
    uv = o.data.uv_layers[0].data
    a = np.empty(len(uv) * 2, dtype=np.float32)
    uv.foreach_get("uv", a)
    a[0::2] *= k
    uv.foreach_set("uv", a)


def barrel():
    P.reset()
    his = P.load("wine_barrel_01")
    lo = low_from(his, "barrel__easybarrel", 5400)
    blo, bhi = P.bbox(his)
    # the shipped barrel's box: 0.64 across, 0.85 tall (x0.86 in plan, the survey's x0.87; x0.975 in height)
    to = gb(-0.32, 0.32, 0.0, 0.85, -0.32, 0.32)
    P.xform(his + [lo], P.fit_matrix(blo, bhi, to[0], to[1]))
    _press_u(lo, FAR_U)
    far = _barrel_far(his, "barrel_far")
    P.bake(lo, his, "easybarrel", 2048, cage=0.006, more=[(far, 0.012, 0.06)])
    P.white(lo)
    P.white(far)
    bpy.context.view_layer.update()
    # its error: how far the scan's body stands from it (90th percentile over the outward verts between the heads: the staves'
    # inner sides and the chime's joints crowd the count and are not what shows), x1.5 so it takes over a little later than measured
    from mathutils.bvhtree import BVHTree
    bvh = BVHTree.FromObject(far, bpy.context.evaluated_depsgraph_get())
    ds = sorted(bvh.find_nearest(v.co)[3] for v in lo.data.vertices
                if 0.06 < v.co.z < 0.79 and v.normal.x * v.co.x + v.normal.y * v.co.y > 0.3 * math.hypot(v.co.x, v.co.y))
    mm = max(6, int(round(ds[int(len(ds) * 0.9)] * 1500.0)))
    P.named(far, "barrel-lod1-e%d" % mm)
    P.log("barrel far LOD", P.tris(far), "tris, error mm", mm)
    P.export([lo, far] + col_of("barrel.glb"), out("barrel.glb"))
    # on its side, along the shipped model's axis (28.6 degrees off x in plan), its belly on the ground
    for o in [o for o in bpy.data.objects if "-colonly" in o.name]:
        bpy.data.objects.remove(o, do_unlink=True)
    tip = P.named(lo, "barrel_tipped__easybarrel")
    tfar = P.named(far, "barrel_tipped-lod1-e%d" % mm)
    axis = V((0.878, 0.479, 0.0)).normalized()                # game (0.878, 0, -0.479)
    r = max(math.hypot(v.co.x, v.co.y) for v in tip.data.vertices)
    q = V((0, 0, 1)).rotation_difference(axis).to_matrix().to_4x4()
    P.xform([tip, tfar], Matrix.Translation((0, 0, r)) @ q @ Matrix.Rotation(math.radians(110.0), 4, 'Z') @ Matrix.Translation((0, 0, -0.425)))
    P.export([tip, tfar] + col_of("barrel_tipped.glb"), out("barrel_tipped.glb"))


# --- buckets ---------------------------------------------------------------------------------------------------------

def bucket():
    # the pail (wooden_bucket_01): the room's bucket as it is, the yard's a tenth larger
    P.reset()
    his = P.load("wooden_bucket_01")
    lo = low_from(his, "prop_bucket__easybucket", 1500)
    centre_floor(his + [lo])
    P.bake(lo, his, "easybucket", 2048, cage=0.004)
    P.white(lo)
    P.export([lo] + col_of("prop_bucket.glb"), out("prop_bucket.glb"))
    yard = P.dup(lo, "site_bucket_a__easybucket")
    P.xform([yard], Matrix.Rotation(math.radians(70.0), 4, 'Z') @ Matrix.Diagonal((1.1, 1.1, 1.1, 1.0)))
    P.export([yard], out("site_bucket_a.glb"))
    # the tub (wooden_bucket_02) at two thirds, tipped on its side: its foot at the origin, its mouth to +x (the shipped pose)
    P.reset()
    his = P.load("wooden_bucket_02")
    lo = low_from(his, "site_bucket_b__easytub", 1500)
    centre_floor(his + [lo], 0.66)
    P.bake(lo, his, "easytub", 2048, cage=0.004)
    P.white(lo)
    zs = [v.co.z for v in lo.data.vertices]
    h = max(zs)
    r_foot = max(math.hypot(v.co.x, v.co.y) for v in lo.data.vertices if v.co.z < 0.03)
    r_rim = max(math.hypot(v.co.x, v.co.y) for v in lo.data.vertices if v.co.z > h - 0.03 and abs(v.co.y) < 0.12)
    lean = math.atan2(r_rim - r_foot, h)                       # its side wall lies on the ground
    P.xform([lo], Matrix.Rotation(math.radians(90.0) - lean, 4, 'Y'))
    P.xform([lo], Matrix.Translation((0.0, 0.0, -min(v.co.z for v in lo.data.vertices) - 0.012)))
    P.export([lo], out("site_bucket_b.glb"))


# --- furniture -------------------------------------------------------------------------------------------------------

def chest():
    P.reset()
    his = P.load("treasure_chest")
    lo = low_from(his, "prop_chest__easychest", 8000, sharp=40.0)
    centre_floor(his + [lo], 0.97)                             # 0.93 x 0.60 x 0.51: inside the shipped collision (0.92 x 0.55 x 0.6)
    P.bake(lo, his, "easychest", 2048, cage=0.006)
    P.white(lo)
    P.export([lo] + col_of("prop_chest.glb"), out("prop_chest.glb"))


def stool():
    P.reset()
    his = P.load("wooden_stool_01")
    lo = low_from(his, "prop_stool__easystool", 1500)
    centre_floor(his + [lo], 0.445 / 0.437)
    P.bake(lo, his, "easystool", 2048, cage=0.004)
    P.white(lo)
    P.export([lo] + col_of("prop_stool.glb"), out("prop_stool.glb"))


def cupboard():
    P.reset()

    def shut(nodes):                                           # the scan's doors stand ajar: closed (a press against a wall)
        for n, o in nodes.items():
            if "door" in n:
                o.rotation_mode = 'QUATERNION'
                o.rotation_quaternion = (1, 0, 0, 0)
    his = P.load("GothicCabinet_01", pose=shut)
    lo = low_from(his, "prop_cupboard__easycupboard", 6000, sharp=40.0)
    blo, bhi = P.bbox(his)
    # onto the shipped press's box exactly (1.08 x 1.745 x 0.54: width x0.63, height x0.74, depth x0.53), so it stands where the
    # old one stood, clear of the wall behind it, under the crockery on its top (kept) and inside its collision
    to = gb(-0.54, 0.54, 0.0, 1.745, -0.27, 0.272)
    P.xform(his + [lo], P.fit_matrix(blo, bhi, to[0], to[1]))
    P.bake(lo, his, "easycupboard", 2048, cage=0.008)
    P.white(lo)
    keep = P.shipped(os.path.join(ORIG, "prop_cupboard.glb"), lambda n: "-colonly" in n or n.endswith("__daub"))
    P.export([lo] + keep, out("prop_cupboard.glb"))


def wheel():
    P.reset()
    his = P.load("spinning_wheel_01")
    lo = low_from(his, "prop_spinning_wheel__easywheel", 8000)
    blo, bhi = P.bbox(his)
    # x1.05: 0.51 x 1.01 x 1.08, the wheel at +z as the shipped one; the middle of its length on the shipped middle
    s = 1.05
    m = Matrix.Translation((0.0, -0.036, 0.0)) @ Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Translation((-(blo.x + bhi.x) * 0.5, -(blo.y + bhi.y) * 0.5, -blo.z))
    P.xform(his + [lo], m)
    P.bake(lo, his, "easywheel", 2048, cage=0.004)
    P.white(lo)
    P.export([lo] + col_of("prop_spinning_wheel.glb"), out("prop_spinning_wheel.glb"))


# --- fire rings ------------------------------------------------------------------------------------------------------

def _loose_parts(o):
    """Face index lists of the mesh's connected pieces (verts welded by place: the file splits them at seams)."""
    me = o.data
    key = {}
    par = []

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    vid = []
    for v in me.vertices:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        if k not in key:
            key[k] = len(par)
            par.append(len(par))
        vid.append(key[k])
    for p in me.polygons:
        a = find(vid[p.vertices[0]])
        for i in p.vertices[1:]:
            par[find(vid[i])] = a
    groups = {}
    for p in me.polygons:
        groups.setdefault(find(vid[p.vertices[0]]), []).append(p.index)
    return list(groups.values())


def _drop_faces(o, faces):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in faces], context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def _rim_down(o, z):
    """The open rim's verts carried down to `z` (a ring on a slope shows no gap under its stones)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for e in bm.edges:
        if len(e.link_faces) == 1:
            for v in e.verts:
                v.co.z = min(v.co.z, z)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def firepit():
    P.reset()
    his = P.load("stone_fire_pit")
    lo = low_from(his, "FireRing", 1500, sharp=180.0)
    P.bake(lo, his, "easyfirepit", 2048, cage=0.008, ground=None)
    P.white(lo)
    # the scan is a dug pit: its ash bed lies 19 cm under the stones' feet. The ring stands on the game's ground at its own z = 0,
    # the bed is lifted to 3 cm under it (the game lays its own ash, logs and embers over it) and the open rim is carried 9 cm down.
    for v in lo.data.vertices:
        v.co.z = max(v.co.z, -0.03)
    _rim_down(lo, -0.09)
    P.shade(lo, 180.0)
    P.white(lo)
    P.log("fire ring", P.tris(lo), "tris")
    # the camp's pit: 1.21 m across as shipped, the crossed logs kept
    camp = P.dup(lo, "Firepit__easyfirepit")
    P.xform([camp], Matrix.Diagonal((0.835, 0.835, 0.835, 1.0)))
    keep = P.shipped(os.path.join(ORIG, "camp_firepit.glb"), lambda n: n.startswith("FirepitLogs"))
    P.export([camp] + keep, out("camp_firepit.glb"))
    for o in keep:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.objects.remove(camp, do_unlink=True)
    # the wayside rings: the shipped ash bed, charred logs, hearthstone and spit stay (their own baked set); its nine stones go
    for name, yaw, s in (("a", 0.0, 1.02), ("b", 137.0, 1.07), ("c", 251.0, 1.0)):
        file = "wayside_fire_ring_%s.glb" % name
        old = P.shipped(os.path.join(ORIG, file), lambda n: "__easyfires" in n)[0]
        drop = []
        for faces in _loose_parts(old):
            pts = [old.data.vertices[i].co for f in faces for i in old.data.polygons[f].vertices]
            c = sum(pts, V()) / len(pts)
            ntri = sum(len(old.data.polygons[f].vertices) - 2 for f in faces)
            if ntri == 80 and math.hypot(c.x, c.y) > 0.45:       # a ring stone (the hearthstone lies at the middle)
                drop.extend(faces)
        _drop_faces(old, drop)
        P.named(old, "wayside_fire_ring_%s__easyfires" % name)
        ring = P.dup(lo, "FireRing%s__easyfirepit" % name.upper())
        P.xform([ring], Matrix.Rotation(math.radians(yaw), 4, 'Z') @ Matrix.Diagonal((s, s, s, 1.0)))
        P.export([ring, old], out(file))
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.objects.remove(ring, do_unlink=True)


# --- kindling ----------------------------------------------------------------------------------------------------------

def _lay(o, length, yaw, at, roll=0.0, sink=0.008, thick=1.0, tilt=0.0):
    """A branch scaled to `length` along its own long axis (y in the scan), `thick` times as stout across it, rolled, tipped
    up by `tilt` at its far end, turned and set down at `at` (x, y[, lift])."""
    lo, hi = P.bbox([o])
    c = (lo + hi) * 0.5
    s = length / (hi.y - lo.y)
    P.xform([o], Matrix.Rotation(tilt, 4, 'X') @ Matrix.Rotation(roll, 4, 'Y') @ Matrix.Diagonal((s * thick, s, s * thick, 1.0)) @ Matrix.Translation(-c))
    P.xform([o], Matrix.Rotation(yaw, 4, 'Z'))
    z = min(v.co.z for v in o.data.vertices)
    P.xform([o], Matrix.Translation((at[0], at[1], -z - sink + (at[2] if len(at) > 2 else 0.0))))


def kindling():
    # (second pass, 14 Dec: three sticks at their own girth were a centimetre thick at this length and could not be found
    # on the ground at night; six, 1.7 times as stout, in two layers)
    P.reset()
    his = P.load("dry_branches_medium_01")
    by = {h.name[-1]: h for h in his}                          # ..._a (the twiggy one), _b, _c
    lows = {}
    for k, h in by.items():
        lows[k] = P.decimate(P.dup(h, "branch_" + k), 400, sharp=180.0)
        P.close_small_holes(lows[k])
    both = P.join([P.dup(l) for l in lows.values()], "branches_low")
    P.bake(both, his, "easybranches", 2048, cage=0.004, ground=None)
    bpy.data.objects.remove(both, do_unlink=True)
    for l in lows.values():
        l.data.materials.clear()
    T = 1.7
    # a: a bundle along z, 0.44 long (the shipped box 0.14 x 0.11 x 0.44): four on the ground, two laid in their laps
    a = [P.dup(lows[k]) for k in "bcbcab"]
    _lay(a[0], 0.44, 0.03, (-0.048, 0.0), thick=T)
    _lay(a[1], 0.41, math.pi - 0.05, (-0.016, 0.012), roll=1.9, thick=T)
    _lay(a[2], 0.43, math.pi + 0.04, (0.016, -0.008), roll=3.6, thick=T)
    _lay(a[3], 0.40, -0.06, (0.048, 0.006), roll=0.9, thick=T)
    _lay(a[4], 0.42, 0.05, (-0.014, -0.004, 0.03), roll=0.6, thick=1.3)
    _lay(a[5], 0.39, math.pi + 0.09, (0.022, 0.004, 0.032), roll=2.7, thick=T)
    oa = P.join(a, "site_kindling_a__easybranches")
    P.white(oa)
    P.export([oa], out("site_kindling_a.glb"))
    # b: dropped sticks, 0.66 x 0.57 as shipped: three thrown down, three across them
    b = [P.dup(lows[k]) for k in "cbacbc"]
    _lay(b[0], 0.50, 1.15, (-0.04, 0.03), thick=T)
    _lay(b[1], 0.55, -0.35, (0.10, -0.10), roll=2.4, thick=T)
    _lay(b[2], 0.44, 2.2, (0.14, 0.12), roll=1.2, thick=1.3)
    _lay(b[3], 0.46, 0.55, (-0.12, -0.10), roll=3.1, thick=T)
    _lay(b[4], 0.52, 1.75, (0.02, 0.02, 0.022), roll=0.4, thick=T, tilt=0.05)
    _lay(b[5], 0.40, -1.0, (-0.06, 0.12, 0.02), roll=4.4, thick=T, tilt=-0.04)
    ob = P.join(b, "site_kindling_b__easybranches")
    P.white(ob)
    P.export([ob], out("site_kindling_b.glb"))


# --- stones: the lore kit's field stones and the sites' rubble (the rock library's own stones: ph_stones.py) ----------------

ROCKS = ("rock07", "rock08", "rock09", "rock10", "rock11", "rock12", "rock13")


def rock_lows(tris_each=500):
    """The seven scans of rock_moss_set_02, each on its own: high and low (its floor at z = 0, its middle on the origin)."""
    his = P.load("rock_moss_set_02")
    pairs = {}
    for h in his:
        k = h.name.rsplit("_", 1)[-1]
        lo, hi = P.bbox([h])
        m = Matrix.Translation((-(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, -lo.z))
        low = P.decimate(P.dup(h, "low_" + k), tris_each, sharp=180.0)
        P.close_small_holes(low)
        P.xform([h, low], m)
        pairs[k] = (h, low)
    return pairs


def bake_rocks(pairs, name="easystones"):
    """One bake for all seven (they share the scan's atlas): spread out first so no rock shades its neighbour's AO."""
    keys = sorted(pairs)
    for i, k in enumerate(keys):
        P.xform(list(pairs[k]), Matrix.Translation((i * 6.0, 0, 0)))
    both = P.join([P.dup(pairs[k][1]) for k in keys], "rocks_low")
    P.bake(both, [pairs[k][0] for k in keys], name, 2048, cage=0.04)
    bpy.data.objects.remove(both, do_unlink=True)
    for i, k in enumerate(keys):
        P.xform(list(pairs[k]), Matrix.Translation((-i * 6.0, 0, 0)))
        pairs[k][1].data.materials.clear()


def _tinted(o, rgb):
    me = o.data
    ca = me.color_attributes.active_color
    n = len(me.loops)
    a = np.ones((n, 4), dtype=np.float32)
    a[:, :3] = rgb
    ca.data.foreach_set("color", a.ravel())


def stones():
    P.reset()
    pairs = rock_lows(500)
    bake_rocks(pairs)
    # field stones: four shapes on the shipped stone's box in plan (0.99 x 0.95, its top at 0.80), the foot carried down to 0.03
    # (the shipped mesh began at 0.11: LoreKit.stone buries the lower fifth). _m keeps the scan's moss, _p greys it a little.
    for letter, k in (("a", "rock11"), ("b", "rock13"), ("c", "rock12"), ("d", "rock08")):
        for tone, rgb in (("m", (1.0, 1.0, 1.0)), ("p", (1.0, 0.9, 0.96))):
            file = "lore_field_%s_%s.glb" % (letter, tone)
            blo, bhi = P.shipped_box(os.path.join(ORIG, file))
            o = P.dup(pairs[k][1], "Field%s%s__easystones" % (letter.upper(), tone.upper()))
            lo, hi = P.bbox([o])
            P.xform([o], P.fit_matrix(lo, hi, V((blo.x, blo.y, 0.03)), bhi))
            P.white(o)
            _tinted(o, rgb)
            P.export([o], out(file))
            bpy.data.objects.remove(o, do_unlink=True)
    # site rubble: three small stones a file (170 triangles each), laid inside the shipped cluster's box
    small = {k: P.decimate(P.dup(pairs[k][1], "small_" + k), 170, sharp=180.0) for k in pairs}
    for file, part, seed in (("lore_site_rubble_a", "SiteRubbleA", 3), ("lore_site_rubble_b", "SiteRubbleB", 5),
                             ("lore_site_rubble2_a", "SiteRubble2A", 8), ("lore_site_rubble2_b", "SiteRubble2B", 13)):
        rng = random.Random(seed)
        blo, bhi = P.shipped_box(os.path.join(ORIG, file + ".glb"))
        w, d = bhi.x - blo.x, bhi.y - blo.y
        keys = rng.sample(sorted(small), 3)
        spots = [(0.3, 0.5, 0.62), (0.74, 0.58, 0.5), (0.52, 0.2, 0.36)]
        if d > w:
            spots = [(v, u, s) for u, v, s in spots]
        objs = []
        for k, (u, v, s) in zip(keys, spots):
            o = P.dup(small[k])
            lo, hi = P.bbox([o])
            f = s * max(w, d) / max(hi.x - lo.x, hi.y - lo.y)
            P.xform([o], Matrix.Translation((blo.x + u * w, blo.y + v * d, -0.12 * (hi.z - lo.z) * f))
                    @ Matrix.Rotation(rng.uniform(0, math.tau), 4, 'Z') @ Matrix.Rotation(rng.uniform(-0.25, 0.25), 4, 'X')
                    @ Matrix.Diagonal((f, f, f * rng.uniform(1.0, 1.25), 1.0)))
            objs.append(o)
        o = P.join(objs, part + "__easystones")
        lo, hi = P.bbox([o])
        P.xform([o], P.fit_matrix(lo, hi, V((blo.x, blo.y, -0.02)), bhi))
        P.white(o)
        P.export([o], out(file + ".glb"))
        bpy.data.objects.remove(o, do_unlink=True)
    family(pairs)


# --- the rock library's scatter stones (core/world/realm/rock_kit.gd, family `stones`) ------------------------------------
# The library's contract, kept: art/models/rocks/stones.glb with <variant>_LOD0/_LOD1/_LOD2/_hull, stones.json, and the two
# atlases rock_baked.gdshader reads on the meshes' own UVs: stones_n (RG tangent normal, B tone), stones_m (R AO, G cavity,
# B moss). No albedo: the five styles (granite, mossy, basalt, ash, chalk) are that shader's uniforms over its own stone
# tiles, so a scan colour would end them. What the scan gives the stones here is its SHAPE (500 triangles, the far LOD the old
# 40) and its SURFACE: the scan's relief as the normal, its light and dark as the tone, its creases as the cavity, and its own
# moss as the moss mask (grade_family below).

ROCKLIB = os.path.expanduser(P.arg("--rocks-out", os.path.join(P.ROOT, "art", "models", "rocks")))


def _fib(n):
    out = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(max(1 - z * z, 0))
        out.append(V((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    return out


def _hull(src, name, ndirs=48):
    """Convex collision piece: the support points of `src` along ndirs directions, hulled (as tools/blender/rocks/rocks.py)."""
    vs = [v.co.copy() for v in src.data.vertices]
    pts = {}
    for d in _fib(ndirs):
        best = max(vs, key=lambda q: q.dot(d))
        pts[tuple(round(x, 4) for x in best)] = best
    bm = bmesh.new()
    for q in pts.values():
        bm.verts.new(q)
    bmesh.ops.convex_hull(bm, input=bm.verts[:])
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _lod_err(fine, coarse):
    """How far the coarse LOD's surface stands from the fine one's: the 90th percentile over the fine LOD's verts (metres)."""
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    bvh = BVHTree.FromObject(coarse, dg)
    ds = sorted(bvh.find_nearest(v.co)[3] for v in fine.data.vertices)
    return ds[int(len(ds) * 0.9)]


def family(pairs):
    import json
    objs = []
    meta = {}
    for i, k in enumerate(sorted(pairs)):
        vn = "stone_%02d" % (i + 1)
        l0 = P.dup(pairs[k][1], vn + "_LOD0")
        lo, hi = P.bbox([l0])
        s = 0.8 / max(hi.x - lo.x, hi.y - lo.y)                 # 0.8 m across (the kit scales a variant to the size asked)
        sink = 0.1 * (hi.z - lo.z) * s                           # the scan's foot goes a tenth under the ground: the buried skirt
        P.xform([l0], Matrix.Translation((0, 0, -sink)) @ Matrix.Diagonal((s, s, s, 1.0)))
        l1 = P.decimate(P.dup(l0, vn + "_LOD1"), 170, sharp=180.0)
        l2 = P.decimate(P.dup(l0, vn + "_LOD2"), 44, sharp=180.0)
        hull = _hull(l2, vn + "_hull")
        bpy.context.view_layer.update()
        for o in (l0, l1, l2):
            o.data.materials.clear()
            while o.data.color_attributes:
                o.data.color_attributes.remove(o.data.color_attributes[0])
        lo, hi = P.bbox([l0])
        meta[vn] = {"ext": [round(hi.x - lo.x, 4), round(hi.z, 4), round(hi.y - lo.y, 4)], "centre": [0.0, 0.0], "sink": round(sink, 4),
                    "tris": [P.tris(l0), P.tris(l1), P.tris(l2)], "lod_err": [round(_lod_err(l0, l1), 5), round(_lod_err(l0, l2), 5)],
                    "tags": [], "hull_pts": len(hull.data.vertices), "scan": k}
        objs += [l0, l1, l2, hull]
    P.only(objs, objs[0])
    glb = os.path.join(ROCKLIB, "stones.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_tangents=True, export_materials="NONE", export_vertex_color="NONE",
                              export_animations=False, export_skins=False, export_morph=False, export_extras=False)
    with open(os.path.join(ROCKLIB, "stones.json"), "w") as f:
        json.dump({"family": "stones", "rev": 2, "atlas": 2048, "source": "https://polyhaven.com/a/rock_moss_set_02 (CC0)", "variants": meta},
                  f, indent=1, sort_keys=True)
    P.log("rock library stones", os.path.getsize(glb) // 1024, "KB", {k: v["tris"] for k, v in meta.items()},
          {k: v["lod_err"] for k, v in meta.items()})
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)


def _blur(a, n=1):
    for _ in range(n):
        a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) * 0.2
    return a


def _up_map(n):
    """How far each texel of the family's atlas faces up on its stone as modelled (the library's own LOD0s, drawn into their
    UVs; rows run up), -2 where no stone lies."""
    up = np.full((n, n), -2.0, dtype=np.float32)
    new = P.import_gltf(os.path.join(ROCKLIB, "stones.glb"))
    for o in new:
        if o.type != "MESH" or not o.name.endswith("_LOD0"):
            continue
        me = o.data
        uv = me.uv_layers[0].data
        rot = o.matrix_world.to_3x3()
        for tri in me.loop_triangles:
            q = np.array([(uv[i].uv[0] * n - 0.5, uv[i].uv[1] * n - 0.5) for i in tri.loops], dtype=np.float32)
            z = np.array([(rot @ me.corner_normals[i].vector).normalized().z for i in tri.loops], dtype=np.float32)
            x0, y0 = np.floor(q.min(axis=0)).astype(int) - 1
            x1, y1 = np.ceil(q.max(axis=0)).astype(int) + 1
            x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, n - 1), min(y1, n - 1)
            if x1 < x0 or y1 < y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1 + 1, dtype=np.float32), np.arange(y0, y1 + 1, dtype=np.float32))
            d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
            if abs(d) < 1e-9:
                continue
            w0 = ((q[1, 1] - q[2, 1]) * (xs - q[2, 0]) + (q[2, 0] - q[1, 0]) * (ys - q[2, 1])) / d
            w1 = ((q[2, 1] - q[0, 1]) * (xs - q[2, 0]) + (q[0, 0] - q[2, 0]) * (ys - q[2, 1])) / d
            w2 = 1.0 - w0 - w1
            inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
            view = up[y0:y1 + 1, x0:x1 + 1]
            view[inside] = (w0 * z[0] + w1 * z[1] + w2 * z[2])[inside]
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    return up


def grade_family(name="easystones"):
    alb = P.read_png(os.path.join(P.RAW, name + "_albedo.png"))
    ao = P.read_png(os.path.join(P.RAW, name + "_ao.png"))
    nrm = P.read_png(os.path.join(P.RAW, name + "_normal.png"))
    lin = P.to_lin(alb[..., :3])
    lum = (lin * np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)).sum(axis=2)
    cover = ao[..., 0] > 0.02
    top = float(np.percentile(lum[cover], 80))
    # the tone (1 neutral): the scan's own light and dark, lichen patches and stains, held to the shader's range
    tone = np.clip(0.58 + 0.42 * _blur(lum, 1) / top, 0.5, 1.0)
    # the normal: the shader multiplies xy by its normal_strength (1.6, set for the old subtle sculpt); stored so the scan lands whole
    nxy = (nrm[..., :2] * 2.0 - 1.0)
    n = np.zeros(alb.shape[:2] + (3,), dtype=np.float32)
    n[..., :2] = np.clip(nxy / 1.6, -1.0, 1.0) * 0.5 + 0.5
    n[..., 2] = tone
    n[~cover] = (0.5, 0.5, 1.0)
    # the cavity (0 crevice .. 0.52 flat .. 1 arris): the relief's own curvature, the normal field's divergence (rows run up)
    div = np.gradient(nxy[..., 0], axis=1) + np.gradient(nxy[..., 1], axis=0)
    cav = np.clip(0.52 + _blur(div, 2) * 2.2, 0.0, 1.0)
    # the moss macro mask (where moss lives on this stone once a style asks for it): its tops and ledges as it was modelled, and
    # its crevices, as the library's own bake drew it (tools/blender/rocks/rocks.py). The scan's dry moss is olive brown on brown
    # stone, no colour to cut a mask from (tried: the greener texels are its grey lichen).
    up = _up_map(alb.shape[0])
    t = np.clip((up - 0.38) / 0.44, 0.0, 1.0)
    crev = np.clip((0.52 - cav) / 0.25, 0.0, 1.0) * 0.6
    moss = _blur(np.maximum(t * t * (3.0 - 2.0 * t), crev) * (up > -1.5), 2)
    m = np.ones(alb.shape[:2] + (3,), dtype=np.float32)
    m[..., 0] = ao[..., 0]
    m[..., 1] = cav
    m[..., 2] = moss
    m[~cover] = (1.0, 0.52, 0.0)
    P.write_png(os.path.join(ROCKLIB, "stones_n.png"), n)
    P.write_png(os.path.join(ROCKLIB, "stones_m.png"), P.half(m))
    P.log("rock library atlases: stones_n", n.shape[0], "stones_m", n.shape[0] // 2, "moss cover %.2f" % float(moss[cover].mean()),
          "tone mean %.2f" % float(tone[cover].mean()))


RECIPES = {"barrel": (barrel, ["easybarrel"]), "bucket": (bucket, ["easybucket", "easytub"]), "chest": (chest, ["easychest"]),
           "stool": (stool, ["easystool"]), "cupboard": (cupboard, ["easycupboard"]), "wheel": (wheel, ["easywheel"]),
           "firepit": (firepit, ["easyfirepit"]), "kindling": (kindling, ["easybranches"]), "stones": (stones, ["easystones"])}

if __name__ == "__main__":
    for name in (ONLY or list(RECIPES)):
        fn, sets = RECIPES[name]
        if STAGE in ("build", "all"):
            try:
                fn()
            except Exception:                                   # (the other recipes still run; the log names this one)
                import traceback
                traceback.print_exc()
                P.log("FAILED", name)
                continue
        if STAGE in ("grade", "all") and not P.DRY:
            if STAGE == "grade":
                P.reset()
            for s in sets:
                P.grade(s, **GRADE[s])
            if name == "stones":
                grade_family()
        P.log("done", name, STAGE)
