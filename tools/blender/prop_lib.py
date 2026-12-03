"""Shared builder for the code-built families remodelled in Blender (1 Dec, model check Job 2): small hand-placed props and
assemblies drawn in the game's tiling PBR sets through WestKit.place (west_marches_kit.gd): every mesh is `<Part>__<set>` with
set in stone / ashlar / hewn / timber / iron / wax / cloth / thatch / daub / slate; `<Part>-colonly` boxes are their collision.
Box-projected UVs at TILE metres a repeat, a vertex tone (darker underneath, at the foot and into hollows). Origin at the foot,
1 BU = 1 m; Blender -Y is the game's +Z (export_yup). Built at budget: the scripts export with UMBRAL_REDUCE=0 (no 10x cut).

    import prop_lib as P
    p = P.Part(); p.stone("stone", (0, 0, 0.2), (1, 1, 0.4)); P.export("props/x.glb", {"X": p}, cols=[((0,0,0.2),(1,1,0.4))])
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODELS = os.path.join(ROOT, "art", "models")
V = Vector
SETS = ("stone", "ashlar", "hewn", "timber", "iron", "wax", "cloth", "thatch", "daub", "slate")


def rotz(a):
    return Matrix.Rotation(a, 3, 'Z')


def rotx(a):
    return Matrix.Rotation(a, 3, 'X')


def roty(a):
    return Matrix.Rotation(a, 3, 'Y')


def frame(d):
    """A rotation whose local +Z runs along d."""
    d = V(d).normalized()
    return d.to_track_quat('Z', 'Y').to_matrix()


class Part:
    """Geometry by material set; one Part becomes one node per set."""

    def __init__(self, seed=1):
        self.sets = {}
        self.thick = {}
        self.rng = random.Random(seed)

    def bm(self, st):
        assert st in SETS, st
        if st not in self.sets:
            self.sets[st] = bmesh.new()
        return self.sets[st]

    # --- primitives ---------------------------------------------------------------------------------------------------
    def tube(self, st, rings, n, cap0=True, cap1=True, rot=0.0, lump=0.0):
        """Loft round rings [(centre, rx, ry)] along their run (parallel-transported frame: no twist where the run bends)."""
        bm = self.bm(st)
        loops = []
        prev = None
        for i, (c, rx, ry) in enumerate(rings):
            c = V(c)
            t = (V(rings[min(i + 1, len(rings) - 1)][0]) - V(rings[max(i - 1, 0)][0])).normalized()
            if prev is None:
                sd = V((1, 0, 0)) if abs(t.x) < 0.8 else V((0, 1, 0))
            else:
                sd = prev
            sd = (sd - t * sd.dot(t)).normalized()
            prev = sd
            up = t.cross(sd).normalized()
            if rx <= 0.0:
                loops.append([bm.verts.new(c)])
                continue
            ring = []
            for k in range(n):
                a = math.tau * (k + 0.5) / n + rot
                j = 1.0 + (self.rng.uniform(-lump, lump) if lump else 0.0)
                ring.append(bm.verts.new(c + sd * (math.cos(a) * rx * j) + up * (math.sin(a) * ry * j)))
            loops.append(ring)
        for a, b in zip(loops, loops[1:]):
            for k in range(n):
                k2 = (k + 1) % n
                if len(a) == 1:
                    bm.faces.new([a[0], b[k], b[k2]])
                elif len(b) == 1:
                    bm.faces.new([a[k], a[k2], b[0]])
                else:
                    bm.faces.new([a[k], a[k2], b[k2], b[k]])
        if cap0 and len(loops[0]) > 2:
            bm.faces.new(loops[0][::-1])
        if cap1 and len(loops[-1]) > 2:
            bm.faces.new(loops[-1])

    def rod(self, st, a, b, r, n=6, r1=None, lump=0.0):
        """A straight round piece from a to b (a pole, a rung, a log): a few rings so a lump can bend it."""
        a, b = V(a), V(b)
        r1 = r if r1 is None else r1
        rings = [(a.lerp(b, t), r + (r1 - r) * t, r + (r1 - r) * t) for t in (0.0, 0.35, 0.7, 1.0)]
        self.tube(st, rings, n, lump=lump)

    def lathe(self, st, prof, n, cap0=True, cap1=True, at=(0, 0, 0), m=Matrix.Identity(3), lump=0.0):
        """Revolve [(r, z)] round local Z, placed by m then at."""
        bm = self.bm(st)
        at = V(at)
        rings = []
        for r, z in prof:
            ring = []
            for k in range(n):
                j = 1.0 + (self.rng.uniform(-lump, lump) if lump else 0.0)
                ring.append(bm.verts.new(at + m @ V((math.cos(math.tau * k / n) * r * j, math.sin(math.tau * k / n) * r * j, z))))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(n):
                k2 = (k + 1) % n
                bm.faces.new([a[k], a[k2], b[k2], b[k]])
        if cap0:
            bm.faces.new(rings[0][::-1])
        if cap1:
            bm.faces.new(rings[-1])

    def box(self, st, c, size, m=Matrix.Identity(3)):
        bm = self.bm(st)
        h = V(size) * 0.5
        vs = [bm.verts.new(V(c) + m @ V((sx * h.x, sy * h.y, sz * h.z)))
              for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            bm.faces.new([vs[i] for i in f])

    def stone(self, st, c, size, m=Matrix.Identity(3), bevel=0.03, chip=0.012, seg=1):
        """A dressed block: eased arrises (a real bevel, `seg` segments), its corners knocked by `chip` (seeded noise)."""
        tmp = bmesh.new()
        h = V(size) * 0.5
        vs = [tmp.verts.new(V((sx * h.x, sy * h.y, sz * h.z)))
              for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            tmp.faces.new([vs[i] for i in f])
        bv = min(bevel, min(size) * 0.3)
        if bv > 0.002:
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bv, segments=seg, profile=0.5, affect='EDGES', clamp_overlap=True)
        off = V((self.rng.uniform(0, 99), self.rng.uniform(0, 99), self.rng.uniform(0, 99)))
        for v in tmp.verts:
            if chip:
                v.co += V((noise.noise(v.co * 6.0 + off), noise.noise(v.co * 6.0 + off + V((5, 0, 0))),
                           noise.noise(v.co * 6.0 + off + V((0, 7, 0))))) * chip
            v.co = V(c) + m @ v.co
        self._merge(st, tmp)

    def plank(self, st, c, size, m=Matrix.Identity(3), warp=0.01, bevel=0.008):
        """A sawn board or beam: a slight bevel and a bow along its length."""
        tmp = bmesh.new()
        h = V(size) * 0.5
        long_ax = max(range(3), key=lambda i: size[i])
        nseg = 4
        # a box with cuts along the long axis so it can bow
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            v.co = V((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        cuts = bmesh.ops.subdivide_edges(tmp, edges=[e for e in tmp.edges
                                                     if abs((e.verts[0].co - e.verts[1].co)[long_ax]) > 1e-6],
                                         cuts=nseg - 1, use_grid_fill=True)
        bv = min(bevel, min(size) * 0.3)
        if bv > 0.001:
            outer = [e for e in tmp.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.5]
            bmesh.ops.bevel(tmp, geom=outer, offset=bv, segments=1, profile=0.5, affect='EDGES', clamp_overlap=True)
        side = (long_ax + 1) % 3
        ph = self.rng.uniform(0, 6)
        for v in tmp.verts:
            t = v.co[long_ax] / max(size[long_ax], 1e-6) + 0.5
            d = V((0, 0, 0))
            d[side] = math.sin(math.pi * t) * warp
            d[(long_ax + 2) % 3] = math.sin(math.pi * t * 2 + ph) * warp * 0.4
            v.co = V(c) + m @ (v.co + d)
        self._merge(st, tmp)

    def blob(self, st, c, rad, m=Matrix.Identity(3), sub=2, rough=0.18, flat=0.0):
        """A lump (a heap, a stone, a mound): an icosphere, noise-pushed, its underside flattened by `flat` (0..1)."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1.0)
        off = V((self.rng.uniform(0, 99), self.rng.uniform(0, 99), self.rng.uniform(0, 99)))
        r = V(rad)
        for v in tmp.verts:
            k = 1.0 + rough * noise.noise(v.co * 1.7 + off) + rough * 0.4 * noise.noise(v.co * 4.1 + off)
            p = V((v.co.x * r.x * k, v.co.y * r.y * k, v.co.z * r.z * k))
            if flat and p.z < 0:
                p.z *= (1.0 - flat)
            v.co = V(c) + m @ p
        self._merge(st, tmp)

    def sheet(self, st, grid, cols, rows, thick=0.0):
        """A cloth or hide from a (rows+1) x (cols+1) grid of points; `thick` > 0 gives it a back (no one-sided cloth)."""
        bm = self.bm(st)
        vv = [bm.verts.new(V(p)) for p in grid]
        W = cols + 1
        for r in range(rows):
            for ci in range(cols):
                bm.faces.new([vv[r * W + ci], vv[r * W + ci + 1], vv[(r + 1) * W + ci + 1], vv[(r + 1) * W + ci]])
        if thick > 0:
            self.thick[st] = thick                   # (solidified in finish(): a cloth with a back, never one-sided)

    def _merge(self, st, tmp):
        bm = self.bm(st)
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        nm = me.name
        me = None
        drop_mesh(nm)


# --- finishing and export --------------------------------------------------------------------------------------------
def _active_col(me):
    """Make the built colour layer the mesh's active and render colour (the glTF export writes the ACTIVE one as COLOR_0; unset,
    it wrote a white COLOR_0 and the real colours as COLOR_1, which the game never reads)."""
    if me.color_attributes:
        ca = me.color_attributes[0]
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = me.color_attributes.find(ca.name)


def finish(name, p, sc, tile=0.6, smooth=("iron", "wax", "cloth", "daub", "thatch")):
    objs = []
    thick = p.thick
    for st, bm in p.sets.items():
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        if st in thick:
            bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick[st])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        # no slivers: a zero-area triangle shades black where its tangent fails
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-9], context='FACES_ONLY')
        bm.normal_update()
        uv = bm.loops.layers.uv.new("UVMap")
        col = bm.loops.layers.color.new("Col")
        zs = [v.co.z for v in bm.verts] or [0.0]
        z0, z1 = min(zs), max(zs) + 1e-6
        for f in bm.faces:
            f.smooth = st in smooth
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for lp in f.loops:
                co = lp.vert.co
                u, v = ((co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y))
                lp[uv].uv = (u / tile, v / tile)
                up = max(0.0, min(1.0, (lp.vert.normal.z + 1.0) * 0.5))
                foot = min(1.0, max(0.0, co.z / 0.35)) if z0 < 0.05 else 1.0
                k = (0.7 + 0.3 * up) * (0.82 + 0.18 * (co.z - z0) / (z1 - z0)) * (0.78 + 0.22 * foot)
                lp[col] = (k, k, k, 1.0)
        nm = "%s__%s" % (name, st)
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        bm.free()
        _active_col(me)
        m = bpy.data.materials.get(st)
        if m is None or m.library is not None:
            m = bpy.data.materials.new(st)
        me.materials.append(m)
        ob = bpy.data.objects.new(nm, me)
        sc.collection.objects.link(ob)
        objs.append(ob)
    return objs


def collider(name, boxes, sc):
    """`<name>-colonly`: boxes [(centre, size[, Matrix])] merged into one convex-per-box trimesh the importer turns to a body."""
    bm = bmesh.new()
    for b in boxes:
        c, s = V(b[0]), V(b[1]) * 0.5
        m = b[2] if len(b) > 2 else Matrix.Identity(3)
        vs = [bm.verts.new(c + m @ V((sx * s.x, sy * s.y, sz * s.z)))
              for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            bm.faces.new([vs[i] for i in f])
    me = bpy.data.meshes.new(name + "-colonly")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name + "-colonly", me)
    sc.collection.objects.link(ob)
    return ob


def clear_objects(sc):
    """Remove a scene's objects by name, holding no Python reference to any of them across a remove (1 Dec: a list of wrappers to
    removed objects, freed at the frame's end, was a use-after-free: Blender 4.5 SIGBUS in list_dealloc / BM_mesh_bm_from_me)."""
    for n in [o.name for o in sc.objects]:
        ob = bpy.data.objects.get(n)
        if ob is not None:
            bpy.data.objects.remove(ob, do_unlink=True)
        ob = None


def drop_mesh(name):
    """Remove a mesh datablock by name (the caller has already dropped its own reference)."""
    me = bpy.data.meshes.get(name)
    if me is not None:
        bpy.data.meshes.remove(me)
    me = None


def scene(nm="PropLib"):
    sc = bpy.data.scenes.get(nm) or bpy.data.scenes.new(nm)
    if bpy.context.window:
        bpy.context.window.scene = sc
    clear_objects(sc)
    return sc


def export(rel, parts, cols=None, tile=0.6, sc=None):
    """Write art/models/<rel>: parts {NodeName: Part}; cols {NodeName: [boxes]} or a list for the first node. Returns tris."""
    sc = sc or scene()
    clear_objects(sc)
    objs = []
    for nm, p in parts.items():
        objs += finish(nm, p, sc, tile)
    if cols:
        if isinstance(cols, list):
            cols = {list(parts)[0]: cols}
        for nm, bx in cols.items():
            objs.append(collider(nm, bx, sc))
    for o in sc.objects:
        o.select_set(o in objs)
    path = os.path.join(MODELS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                  export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                  export_texcoords=True, export_vertex_color='ACTIVE')
    tris = sum(len(pg.vertices) - 2 for o in objs if not o.name.endswith("-colonly") for pg in o.data.polygons)
    print("PROP_LIB %-40s %6d tris  %s" % (rel, tris, [o.name for o in objs]))
    return tris
