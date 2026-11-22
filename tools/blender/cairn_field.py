"""THE THOUSAND CAIRNS, the cairns themselves (replaces the code-built RockKit.cairn heaps of realm_pois_east_reach.gd).

Pilgrims who turned back each left a stone: heaps of fieldstone across the heath. Ten variants, low to tall, each a
set of real stones (cleaved, chamfered, warped; a rounded cube each, never a box) that were DROPPED onto one another here,
ray by ray, until every stone touches the one under it. Weathered in the vertex colour: lichen rosettes on the weather
side, moss low and on the tops, dark where stones close in on each other and at the foot.

  tools/blender/run.sh cairn_field.py -- [--preview DIR]

Exports art/models/cairn_field.glb. Per variant NN (01 .. 10):
  CairnNN__stone        the near mesh (stones of ~50-200 triangles)
  CairnNNFar__stone     the far LOD (the same heap, collapsed to ~24 triangles a stone)
  CairnNN-colonly       the bigger ones only (hull-ish proxy, 12 triangles a stone): trimesh collision
Frame: Blender Z up -> Godot Y up; origin on the ground at the heap's centre, its lowest stones at y = 0.
"""
import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import flicker_lib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "models", "cairn_field.glb")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
TILE = 2.5                                  # metres per texture tile (the rocks are small: finer than the 6 m of buildings)


def lerp(a, b, t):
    return a + (b - a) * t


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


# ------------------------------------------------------------------------------------------ one stone

def stone_geo(size, seed, cuts=2, box=0.78, cleave=3, flat_top=0.0, dish=None):
    """A stone as (verts, faces): a subdivided cube pulled toward a sphere (box = how square it stays: the chamfer), cleaved
    by `cleave` random planes (flat fracture faces), a flat bed under it, warped by noise. size = full extents (x, y, z).
    flat_top > 0 levels its top (capstones). dish = (radius, depth): a bowl pressed into the top."""
    r = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    if cuts > 0:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    planes = []
    for _ in range(cleave):
        n = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 0.7))).normalized()
        planes.append((n, r.uniform(0.62, 0.84)))
    sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    amp = min(size) * 0.16
    off = Vector((r.uniform(0, 50), r.uniform(0, 50), r.uniform(0, 50)))
    bed = r.uniform(0.74, 0.82)
    top = 1.0 - flat_top * 0.28 if flat_top else r.uniform(0.9, 1.0)
    for v in bm.verts:
        p = v.co.copy()
        q = p.normalized().lerp(p, box)
        for n, d in planes:
            k = q.dot(n) - d
            if k > 0.0:
                q -= n * k
        q.z = max(-bed, min(top * 0.97 if flat_top else 0.97, q.z))
        w = Vector((q.x * sx, q.y * sy, q.z * sz))
        f = 1.5 / max(min(size), 0.2) ** 0.35
        w += Vector((noise.noise(w * f + off), noise.noise(w * f + off + Vector((9, 0, 0))), noise.noise(w * f + off + Vector((0, 9, 0))) * 0.3)) * amp
        v.co = w
    if dish:
        rad, dep = dish
        for v in bm.verts:
            if v.co.z > sz * 0.5:
                d = math.hypot(v.co.x, v.co.y)
                if d < rad:
                    v.co.z -= dep * (1.0 - (d / rad) ** 2)
    vs = [v.co.copy() for v in bm.verts]
    idx = {v: i for i, v in enumerate(bm.verts)}
    fs = [[idx[v] for v in f.verts] for f in bm.faces]
    bm.free()
    return vs, fs


# ------------------------------------------------------------------------------------------ a heap, dropped stone by stone

class Heap:
    def __init__(self, seed):
        self.seed = seed
        self.stones = []                    # (verts, faces, kind, tint)
        self.rng = random.Random(seed)

    def _bvh(self):
        vs, fs, base = [], [], 0
        for (sv, sf, _k, _t) in self.stones:
            vs += sv
            fs += [[base + i for i in f] for f in sf]
            base += len(sv)
        return BVHTree.FromPolygons(vs, fs, all_triangles=False) if fs else None

    def drop(self, size, at=(0.0, 0.0), yaw=None, pitch=0.0, roll=0.0, kind="stone", cuts=2, box=0.78, cleave=3,
             flat_top=0.0, dish=None, embed=0.035, tint=None, extra_z=0.0):
        """Make a stone, turn it, put it over `at`, and let it fall straight down until its lowest contact touches."""
        r = self.rng
        n = len(self.stones)
        vs, fs = stone_geo(size, self.seed * 131 + n * 17 + 3, cuts, box, cleave, flat_top, dish)
        yaw = r.uniform(0, math.tau) if yaw is None else yaw
        m = Matrix.Translation((at[0], at[1], 0.0)) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(pitch, 4, 'Y') @ Matrix.Rotation(roll, 4, 'X')
        vs = [m @ v for v in vs]
        bvh = self._bvh()
        top = max([v.z for s in self.stones for v in s[0]] + [0.0])
        lift = top + 0.6 - min(v.z for v in vs)
        vs = [v + Vector((0, 0, lift)) for v in vs]
        drop = min(v.z for v in vs)                     # onto the ground (z = 0)
        if bvh is not None:
            for v in vs:
                hit = bvh.ray_cast(v, Vector((0, 0, -1)))
                if hit[0] is not None:
                    drop = min(drop, v.z - hit[0].z)
        vs = [v - Vector((0, 0, drop + embed - extra_z)) for v in vs]
        self.stones.append((vs, fs, kind, tint if tint is not None else r.random()))

    def merged(self):
        """One bmesh of every stone: per-loop uv (metric box), no colour yet. Returns (bm, stone id per face)."""
        bm = bmesh.new()
        ids = []
        for i, (vs, fs, _k, _t) in enumerate(self.stones):
            bv = [bm.verts.new(v) for v in vs]
            for f in fs:
                try:
                    bf = bm.faces.new([bv[j] for j in f])
                except ValueError:
                    continue
                bf.smooth = True
                ids.append((bf.index, i))
        bm.faces.ensure_lookup_table()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.normal_update()
        sid = {}
        for fi, i in ids:
            sid[fi] = i
        return bm, sid


# ------------------------------------------------------------------------------------------ stacks

def stack(h, n, w0, wtop, height, lean=(0.0, 0.0), sway=0.26, at=(0.0, 0.0), flat=1.1, cuts=2, tilt=0.045, wide=0.3):
    """n stones up a column, each narrower, each set a little off the one below: the lean grows with the height."""
    r = h.rng
    ws = [lerp(w0, wtop, (k / max(n - 1, 1)) ** 0.85) * r.uniform(0.9, 1.1) for k in range(n)]
    hs = [w * r.uniform(flat * 0.6, flat * 1.35) for w in ws]
    sc = height / (sum(hs) * 1.0)
    x, y = at
    for k in range(n):
        t = k / max(n - 1, 1)
        w = ws[k] * (1.0 + wide * r.uniform(-1, 1))
        hh = hs[k] * sc
        ox = x + lean[0] * t * height + r.uniform(-sway, sway) * ws[k] * 0.8
        oy = y + lean[1] * t * height + r.uniform(-sway, sway) * ws[k] * 0.8
        h.drop((w * r.uniform(0.9, 1.25), w * r.uniform(0.6, 1.0), max(hh, 0.1)), (ox, oy), None, r.uniform(-tilt, tilt), r.uniform(-tilt, tilt), cuts=2 if w > 0.5 else 1)


def pebbles(h, n, around, rmin, rmax, size=(0.1, 0.2), z_top=False):
    """Small offering stones: pale quartz, rusty ironstone, dark flint; dropped near `around` (a centre point)."""
    r = h.rng
    for k in range(n):
        a = r.uniform(0, math.tau)
        d = r.uniform(rmin, rmax)
        s = r.uniform(*size)
        kind = r.choice(["quartz", "quartz", "iron", "flint"])
        h.drop((s * r.uniform(1.0, 1.5), s * r.uniform(0.8, 1.2), s * r.uniform(0.55, 0.9)),
               (around[0] + math.cos(a) * d, around[1] + math.sin(a) * d), None, r.uniform(-.3, .3), r.uniform(-.3, .3),
               kind=kind, cuts=1, box=0.5, cleave=1, embed=0.01, tint=r.random())


def ring(h, n, rad, size, rot=0.0, jitter=0.12, pitch=0.12, cuts=2):
    r = h.rng
    for k in range(n):
        a = rot + math.tau * k / n + r.uniform(-jitter, jitter)
        d = rad * r.uniform(0.85, 1.1)
        s = size * r.uniform(0.8, 1.2)
        h.drop((s * 1.15, s * r.uniform(0.75, 0.95), s * r.uniform(0.55, 0.8)), (math.cos(a) * d, math.sin(a) * d), a + r.uniform(-0.5, 0.5),
               r.uniform(-pitch, pitch), r.uniform(-pitch, pitch), cuts=cuts)


# the ten variants: name, footprint radius (m, for the game's ground seat), builder
def v01(h):          # knee-high: three stones
    stack(h, 3, 0.95, 0.5, 0.55)


def v02(h):          # a low flat heap
    ring(h, 5, 0.45, 0.55)
    ring(h, 3, 0.18, 0.5, rot=0.5)
    stack(h, 1, 0.42, 0.42, 0.22, at=(0.0, 0.0))


def v03(h):          # hip-high: five stones
    stack(h, 5, 0.95, 0.42, 1.05, lean=(0.03, 0.0))


def v04(h):          # tall, leaning
    stack(h, 7, 1.0, 0.36, 1.7, lean=(0.1, 0.04))


def v05(h):          # a spire
    stack(h, 9, 0.9, 0.28, 2.45, lean=(-0.05, 0.08))


def v06(h):          # toppled: the stack gave way
    stack(h, 2, 0.95, 0.7, 0.55)
    r = h.rng
    for k in range(6):
        a = r.uniform(-0.9, 0.9) + (0.3 if k % 2 else 0.0) + math.pi * 0.15
        d = 0.55 + k * 0.17 + r.uniform(-0.1, 0.1)
        s = 0.62 - k * 0.04
        h.drop((s * 1.2, s * 0.85, s * 0.6), (math.cos(a) * d, math.sin(a) * d), a + r.uniform(-.6, .6),
               r.uniform(-0.35, 0.35), r.uniform(-0.35, 0.35) + (1.2 if k in (2, 4) else 0.0))


def v07(h):          # half fallen: the top three slid off down one side
    stack(h, 5, 1.0, 0.55, 1.15, lean=(0.04, 0.0))
    r = h.rng
    for k in range(3):
        a = r.uniform(-0.5, 0.5)
        d = 0.85 + k * 0.28
        s = 0.45 - k * 0.05
        h.drop((s * 1.2, s * 0.85, s * 0.7), (math.cos(a) * d, math.sin(a) * d), a + r.uniform(-.5, .5),
               r.uniform(-0.25, 0.25), r.uniform(-0.25, 0.25) + (0.9 if k == 1 else 0.0))


def v08(h):          # an offering cairn: a wide flat capstone holding small stones, more at its foot
    stack(h, 4, 1.0, 0.7, 0.85)
    top = max(v.z for s in h.stones for v in s[0])
    h.drop((0.78, 0.66, 0.2), (0.0, 0.0), 0.4, 0.0, 0.0, cuts=3, box=0.5, flat_top=1.0, dish=(0.22, 0.05), cleave=1)
    pebbles(h, 5, (0.0, 0.0), 0.0, 0.17, (0.06, 0.1))
    pebbles(h, 4, (0.0, 0.0), 0.7, 0.95, (0.08, 0.14))


def v09(h):          # carved cap: a capstone with a grooved ring and a bowl in it
    stack(h, 5, 1.05, 0.55, 1.45, lean=(0.0, 0.05))
    h.drop((0.82, 0.74, 0.26), (0.02, 0.0), 0.2, 0.0, 0.0, cuts=4, box=0.5, flat_top=1.0, dish=(0.27, 0.07), cleave=1, kind="carved")
    pebbles(h, 2, (0.0, 0.0), 0.0, 0.1, (0.05, 0.08))


def v10(h):          # the broad heap: a cone of fieldstone
    ring(h, 8, 0.75, 0.62)
    ring(h, 5, 0.42, 0.55, rot=0.3)
    ring(h, 3, 0.18, 0.5, rot=0.9)
    stack(h, 1, 0.44, 0.44, 0.25)


VARIANTS = [("Cairn01", 0.6, v01, False), ("Cairn02", 0.75, v02, False), ("Cairn03", 0.6, v03, False), ("Cairn04", 0.65, v04, True),
            ("Cairn05", 0.6, v05, True), ("Cairn06", 1.35, v06, False), ("Cairn07", 1.3, v07, True), ("Cairn08", 1.05, v08, True),
            ("Cairn09", 0.65, v09, True), ("Cairn10", 1.05, v10, True)]


# ------------------------------------------------------------------------------------------ colour and objects

def tint_of(kind, t, rr):
    """Base stone colour: grey-brown granite family; the offerings pale, rusty or dark."""
    if kind == "quartz":
        v = rr.uniform(0.82, 0.95)
        return (v, v * 0.98, v * 0.92)
    if kind == "iron":
        return (0.52, 0.3, 0.2)
    if kind == "flint":
        return (0.2, 0.21, 0.24)
    v = rr.uniform(0.66, 0.98)
    fam = t
    if fam < 0.55:
        return (v * 0.96, v * 0.95, v * 0.9)
    if fam < 0.85:
        return (v * 1.02, v * 0.96, v * 0.84)
    return (v * 0.8, v * 0.84, v * 0.9)


def build_object(heap, name, seed):
    bm, sid = heap.merged()
    bm.faces.ensure_lookup_table()
    bvh = BVHTree.FromBMesh(bm)
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.color.new("Col")
    rr = random.Random(seed)
    tones = {}
    # occlusion per vertex: eight rays over the normal's hemisphere, 0.4 m
    ao = {}
    dirs = []
    for k in range(8):
        a = math.tau * k / 8.0
        dirs.append(Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.6 if k % 2 else 0.25)).normalized())
    for v in bm.verts:
        n = v.normal.normalized()
        t1 = n.orthogonal().normalized()
        t2 = n.cross(t1)
        hit = 0
        for d in dirs:
            w = t1 * d.x + t2 * d.y + n * (d.z + 0.15)
            if bvh.ray_cast(v.co + n * 0.012, w.normalized(), 0.4)[0] is not None:
                hit += 1
        ao[v.index] = hit / 8.0
    off = Vector((rr.uniform(0, 60), rr.uniform(0, 60), rr.uniform(0, 60)))
    for f in bm.faces:
        i = sid.get(f.index, 0)
        kind, t = heap.stones[i][2], heap.stones[i][3]
        if i not in tones:
            tones[i] = tint_of(kind, t, rr)
        base = tones[i]
        fn = f.normal
        axis = max(range(3), key=lambda a: abs(fn[a]))
        for l in f.loops:
            co = l.vert.co
            n = l.vert.normal
            if axis == 0:
                l[uv].uv = (co.y / TILE, co.z / TILE)
            elif axis == 1:
                l[uv].uv = (co.x / TILE, co.z / TILE)
            else:
                l[uv].uv = (co.x / TILE, co.y / TILE)
            c = list(base)
            if kind == "stone" or kind == "carved":
                # lichen rosettes: pale orange / yellow-green / grey-white, on the weather side (-x) and the tops
                ln = noise.noise(co * 4.2 + off) * 0.5 + 0.5
                weather = 0.4 + 0.6 * max(0.0, -n.x * 0.8 - n.y * 0.2 + 0.3)
                lic = sstep(0.5, 0.64, ln) * weather
                lt = noise.noise(co * 1.3 + off + Vector((5, 5, 5))) * 0.5 + 0.5
                lc = (0.88, 0.72, 0.42) if lt < 0.38 else ((0.64, 0.7, 0.42) if lt < 0.7 else (0.84, 0.85, 0.8))
                for j in range(3):
                    c[j] = lerp(c[j], lc[j], lic * 0.65)
                # moss: low on the heap and on every up-facing top
                ms = noise.noise(co * 2.6 + off + Vector((2, 7, 1))) * 0.5 + 0.5
                moss = (sstep(0.5, 0.0, co.z) * 0.8 + max(0.0, n.z) * 0.32) * sstep(0.32, 0.55, ms)
                mc = (0.3, 0.4, 0.2)
                for j in range(3):
                    c[j] = lerp(c[j], mc[j] * (0.6 + 0.6 * base[1]), min(moss, 0.85))
            # crevices and the foot go dark; stones lit from above read from the up-faces
            dark = 1.0 - 0.45 * ao[l.vert.index] - 0.18 * sstep(0.2, 0.0, co.z) - 0.12 * max(0.0, -n.z)
            l[col] = (max(c[0] * dark, 0.0), max(c[1] * dark, 0.0), max(c[2] * dark, 0.0), 1.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.color_attributes.active_color = me.color_attributes["Col"]
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def copy_obj(ob, name):
    c = ob.copy()
    c.data = ob.data.copy()
    c.name = name
    c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def decimate_to(ob, tris_target):
    cur = tris(ob)
    ob.data.materials.clear()
    bpy.context.view_layer.objects.active = ob
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = max(0.02, min(1.0, tris_target / max(cur, 1)))
    md.use_collapse_triangulate = True
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def col_object(heap, name, n_stones):
    """The collision proxy: each stone as a little hull (a cube's eight corners pulled to the stone's extents)."""
    bm = bmesh.new()
    for (vs, fs, _k, _t) in heap.stones:
        if _k not in ("stone", "carved"):
            continue
        pts = [Vector(v) for v in vs]
        bmh = bmesh.new()
        for p in pts:
            bmh.verts.new(p)
        res = bmesh.ops.convex_hull(bmh, input=bmh.verts[:])
        bmesh.ops.delete(bmh, geom=[x for x in set(res["geom_interior"] + res["geom_unused"]) if isinstance(x, bmesh.types.BMVert)], context='VERTS')
        mesh = bpy.data.meshes.new("tmp")
        bmh.to_mesh(mesh)
        bmh.free()
        bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    decimate_to(ob, 14 * n_stones)
    return ob


# ------------------------------------------------------------------------------------------ export and preview

def export(objs):
    flicker_lib.fix_objects([o for o in objs if "colonly" not in o.name], label="cairn_field")
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    kw = dict(filepath=OUT, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
              export_materials='NONE', export_normals=True, export_texcoords=True, export_tangents=True)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED", OUT)


def preview_setup():
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.11, 1)
    return sc


def dress(objs):
    tex = os.path.join(ROOT, "art", "textures", "r37_stone_albedo.png")
    m = bpy.data.materials.new("pv_stone")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    if os.path.exists(tex):
        img = nt.nodes.new("ShaderNodeTexImage")
        img.image = bpy.data.images.load(tex)
        mul = nt.nodes.new("ShaderNodeMixRGB")
        mul.blend_type = 'MULTIPLY'
        mul.inputs[0].default_value = 1.0
        nt.links.new(img.outputs[0], mul.inputs[1])
        nt.links.new(vc.outputs[0], mul.inputs[2])
        nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
    else:
        nt.links.new(vc.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(m)


def lights_ground(radius):
    sc = bpy.context.scene
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=radius, fill_type='NGON', location=(0, 0, -0.02))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.15, 0.09, 1)
    g.data.materials.append(gm)
    for n, rot, e, c in (("moon", (math.radians(48), 0, math.radians(32)), 6.0, (0.7, 0.78, 1.0)),
                         ("fill", (math.radians(66), 0, math.radians(210)), 1.6, (0.6, 0.65, 0.85))):
        ld = bpy.data.lights.new(n, 'SUN')
        ld.energy = e
        ld.color = c
        lo = bpy.data.objects.new(n, ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    return g


def shoot(views, size):
    sc = bpy.context.scene
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, loc, tgt, lens in views:
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = size
        sc.render.filepath = os.path.join(PREVIEW, "%s.png" % name)
        bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    near, far, cols, heaps = [], [], [], []
    for k, (name, rad, fn, big) in enumerate(VARIANTS):
        h = Heap(900 + k * 7)
        fn(h)
        ob = build_object(h, name + "__stone", 4100 + k)
        heaps.append(h)
        n_st = len(h.stones)
        fo = copy_obj(ob, name + "Far__stone")
        decimate_to(fo, 16 * n_st)
        near.append(ob)
        far.append(fo)
        if big:
            cols.append(col_object(h, name + "-colonly", sum(1 for s in h.stones if s[2] in ("stone", "carved"))))
        print("CAIRN", name, "stones", n_st, "near", tris(ob), "far", tris(fo), "col", tris(cols[-1]) if big and cols else 0)
    allobjs = near + far + cols
    export(allobjs)
    print("TOTAL near tris", sum(tris(o) for o in near), "far", sum(tris(o) for o in far))
    if not PREVIEW:
        return
    os.makedirs(PREVIEW, exist_ok=True)
    for o in cols + far:
        o.hide_render = True
    preview_setup()
    dress(near)
    gx = 3.6
    for i, o in enumerate(near):
        o.location = Vector(((i - 4.5) * gx, 0, 0))
    lights_ground(24)
    shoot([("line_front", (0, -26, 5.0), (0, 0, 1.0), 34), ("line_34", (-9, -20, 8.0), (0, 0, 0.9), 34)], (1700, 520))
    for i in (4, 3, 5, 7, 8, 9):
        c = near[i].location
        shoot([("close_%02d_a" % (i + 1), (c.x + 3.4, c.y - 4.6, 1.9), (c.x, c.y, 0.9 if i not in (4,) else 1.2), 38),
               ("close_%02d_b" % (i + 1), (c.x - 4.6, c.y + 2.0, 1.2), (c.x, c.y, 0.8 if i != 4 else 1.2), 38)], (900, 800))


main()
