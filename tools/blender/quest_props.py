"""The quest props the camera frames (core/story/quest_props.gd: Edda's tongs, a name-slate, the Keg's mug, Father Harrow's
lantern, Joram's staff), modelled (30 Nov, the model check's code-built list, item 2: they were OssKit boxes; a mug of eight flat
staves, a square lantern). Round where the real thing is round: a turned stave mug with hoops and a handle, an eight-sided lantern
with a stepped hat and a bail, a tapering knotted staff, tongs whose jaws curve to meet. The parts are `<Part>__<set>` in the kit's
prop sets (iron, timber, slate, stone, cloth, daub; the lantern's glass `lampglass`, lit or dark at load), box UVs at the props'
tile, a vertex tone (darker underneath and into hollows). Origin at the foot, 1 BU = 1 m; Blender -Y is Godot +Z (the holders
turn them). The satchel is its own node, `Satchel__cloth`. Small: 60-400 triangles each, built at budget (reduce_lib.KEEP spares them the 10x export cut).

  props/quest_tongs.glb    two crossed iron arms, a rivet, curved jaws, cloth-bound grips, lying flat (0.55 m)
  props/quest_slate.glb    a chipped roof-slate with three chalked name lines, leaning on a stone
  props/quest_mug.glb      a stave mug, two iron hoops, a handle (origin at its base's centre, upright)
  props/quest_lantern.glb  foot, four posts, eight-sided glass belly, mid band, stepped hat, ring and bail (origin at the foot)
  props/quest_staff.glb    a 1.7 m knotted staff with a pale cloth grip, and the satchel he left (the staff stands from the origin)

  tools/blender/run_guarded.sh blender -b -P tools/blender/quest_props.py [-- --only mug,lantern]
Runs in a live Blender too (scene "QuestProps"; the other scenes are left alone).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROPS = os.path.join(ROOT, "art", "models", "props")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
TILE = 0.5            # metres per texture repeat on these small things
V = Vector


class Part:
    def __init__(self):
        self.sets = {}

    def bm(self, st):
        if st not in self.sets:
            self.sets[st] = bmesh.new()
        return self.sets[st]

    def tube(self, st, rings, n, cap0=True, cap1=True, rot=0.0, side=None):
        """Loft round rings [(centre, rx, rz)]; rx along `side` (default world X, or Y for a ring whose axis runs along X)."""
        bm = self.bm(st)
        loops = []
        for i, (c, rx, rz) in enumerate(rings):
            c = V(c)
            t = (V(rings[min(i + 1, len(rings) - 1)][0]) - V(rings[max(i - 1, 0)][0])).normalized()
            sd = V(side) if side else (V((1, 0, 0)) if abs(t.x) < 0.8 else V((0, 1, 0)))
            sd = (sd - t * sd.dot(t)).normalized()
            up = t.cross(sd).normalized()
            if rx <= 0.0:
                loops.append([bm.verts.new(c)])
                continue
            loops.append([bm.verts.new(c + sd * (math.cos(math.tau * (k + 0.5) / n + rot) * rx)
                                       + up * (math.sin(math.tau * (k + 0.5) / n + rot) * rz)) for k in range(n)])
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
            bm.faces.new(loops[0])
        if cap1 and len(loops[-1]) > 2:
            bm.faces.new(loops[-1])

    def lathe(self, st, prof, n, cap0=True, cap1=True, z0=V((0, 0, 0))):
        """Revolve [(r, z)] round Z in a fixed frame (a profile that turns back down, a lip, stays untwisted: tube() takes its frame
        from the rings' run and mirrors where it reverses)."""
        bm = self.bm(st)
        rings = []
        for r, z in prof:
            rings.append([bm.verts.new(z0 + V((math.cos(math.tau * k / n) * r, math.sin(math.tau * k / n) * r, z))) for k in range(n)])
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
        vs = []
        for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            vs.append(bm.verts.new(V(c) + m @ V((sx * h.x, sy * h.y, sz * h.z))))
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            bm.faces.new([vs[i] for i in f])


def rotz(a):
    return Matrix.Rotation(a, 3, 'Z')


def rotx(a):
    return Matrix.Rotation(a, 3, 'X')


# --- the props ---------------------------------------------------------------------------------------------------------
def tongs(p):
    # two long arms crossed at a rivet 0.12 m behind the jaws; each jaw bends in to meet the other; grips wrapped in cloth
    for s in (-1.0, 1.0):
        a = 0.17 * s
        d = V((math.sin(a), -math.cos(a), 0.0))          # the arm's line, toward the jaws (-Y)
        piv = V((0.0, -0.12, 0.018))
        grip0 = piv - d * 0.38
        p.tube("iron", [(tuple(grip0), 0.011, 0.008), (tuple(piv), 0.013, 0.009),
                        (tuple(piv + d * 0.1), 0.012, 0.009), (tuple(piv + d * 0.13 + V((-0.012 * s, -0.01, 0))), 0.016, 0.012),
                        (tuple(piv + d * 0.15 + V((-0.03 * s, -0.025, 0))), 0.012, 0.01)], 6)
        p.tube("cloth", [(tuple(grip0 + d * 0.02), 0.016, 0.013), (tuple(grip0 + d * 0.16), 0.017, 0.014)], 6)
    p.tube("iron", [((0, -0.12, 0.0), 0.018, 0.018), ((0, -0.12, 0.04), 0.018, 0.018)], 6, rot=0.3)


def slate(p):
    # a roof-slate (a chipped eight-sided outline, 0.34 x 0.42 x 0.03) leaning back on a stone, three chalked lines
    m = rotx(-0.32)
    out = [(-0.16, 0.0), (0.15, 0.0), (0.17, 0.05), (0.165, 0.38), (0.12, 0.42), (-0.13, 0.42), (-0.17, 0.37), (-0.17, 0.04)]
    bm = p.bm("slate")
    front = [bm.verts.new(m @ V((x, -0.0175, y))) for x, y in out]
    back = [bm.verts.new(m @ V((x, 0.0175, y))) for x, y in out]
    bm.faces.new(front[::-1])
    bm.faces.new(back)
    for i in range(len(out)):
        j = (i + 1) % len(out)
        bm.faces.new([front[i], front[j], back[j], back[i]])
    for (x, y, w) in ((0.0, 0.27, 0.22), (-0.02, 0.21, 0.17), (0.03, 0.15, 0.12)):
        p.box("daub", m @ V((x, -0.019, y)), (w, 0.003, 0.017), m)
    p.tube("stone", [((0.0, 0.11, 0.0), 0.15, 0.08), ((0.0, 0.11, 0.07), 0.13, 0.07), ((0.0, 0.11, 0.09), 0.08, 0.04)], 7,
           side=(1, 0, 0))


def mug(p):
    # a stave mug 0.13 high, 0.09 across, wider at the foot; hollow (a rim and an inner wall to a floor), two hoops, a handle
    p.lathe("timber", [(0.047, 0.0), (0.0425, 0.124), (0.0405, 0.1315), (0.0375, 0.132), (0.0362, 0.125), (0.038, 0.012)], 12)
    for z, r in ((0.025, 0.048), (0.105, 0.044)):           # (a rolled lip, the hoops as bands: lathes, W31's scan)
        p.lathe("iron", [(r - 0.003, z - 0.006), (r, z - 0.006), (r, z + 0.006), (r - 0.003, z + 0.006)], 12)
    pts = [(0.036, 0.0, 0.1), (0.07, 0.0, 0.1), (0.083, 0.0, 0.065), (0.072, 0.0, 0.03), (0.038, 0.0, 0.028)]   # (its ends set into the wall)
    p.tube("timber", [(q, 0.009, 0.009) for q in pts], 5, side=(0, 1, 0))


def lantern(p):
    # 0.33 tall: a square iron foot, four posts at the corners, an eight-sided glass belly, a mid band, a stepped hat, ring, bail
    p.tube("iron", [((0, 0, 0.0), 0.1, 0.1), ((0, 0, 0.025), 0.1, 0.1)], 4, rot=math.pi / 4 - math.pi / 4)
    p.tube("iron", [((0, 0, 0.0), 0.07, 0.07), ((0, 0, -0.0), 0.07, 0.07)], 8, cap0=False, cap1=False)
    p.tube("lampglass", [((0, 0, 0.025), 0.05, 0.05), ((0, 0, 0.06), 0.068, 0.068), ((0, 0, 0.2), 0.068, 0.068),
                         ((0, 0, 0.24), 0.05, 0.05)], 8)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("iron", (sx * 0.07, sy * 0.07, 0.14), (0.016, 0.016, 0.24))
    p.tube("iron", [((0, 0, 0.125), 0.076, 0.076), ((0, 0, 0.14), 0.076, 0.076)], 8)
    p.tube("iron", [((0, 0, 0.25), 0.095, 0.095), ((0, 0, 0.27), 0.085, 0.085), ((0, 0, 0.3), 0.05, 0.05),
                    ((0, 0, 0.32), 0.025, 0.025), ((0, 0, 0.335), 0, 0)], 8)
    arc = [(-0.05, 0.0, 0.3), (-0.045, 0.0, 0.37), (0.0, 0.0, 0.395), (0.045, 0.0, 0.37), (0.05, 0.0, 0.3)]
    p.tube("iron", [(q, 0.006, 0.006) for q in arc], 4, side=(0, 1, 0))


def staff(p):
    # a staff of ash 1.7 m, thicker at the head, two knots, a pale cloth grip; the satchel at its foot (0.25, -0.35 m)
    rs = [(0.0, 0.021), (0.4, 0.023), (0.62, 0.028), (0.66, 0.023), (1.0, 0.024), (1.18, 0.03), (1.22, 0.025), (1.55, 0.027),
          (1.68, 0.031), (1.7, 0.0)]
    p.tube("timber", [((0.004 * math.sin(z * 9.0), 0.0, z), r, r * 0.92) for z, r in rs], 7)
    p.tube("cloth", [((0.0, 0.0, 1.38), 0.031, 0.03), ((0.0, 0.0, 1.52), 0.032, 0.031)], 7)
    c = V((0.25, -0.35, 0.0))
    p.tube("satchel:cloth", [(tuple(c + V((0, 0, 0.0))), 0.12, 0.08), (tuple(c + V((0, 0, 0.06))), 0.15, 0.1),
                     (tuple(c + V((0, 0, 0.12))), 0.13, 0.09), (tuple(c + V((0, 0, 0.15))), 0.09, 0.05)], 8)
    p.tube("satchel:cloth", [(tuple(c + V((-0.1, 0, 0.1))), 0.012, 0.012), (tuple(c + V((-0.02, 0, 0.26))), 0.012, 0.012),
                      (tuple(c + V((0.1, 0, 0.1))), 0.012, 0.012)], 4, cap0=False, cap1=False, side=(0, 1, 0))


REG = {"tongs": tongs, "slate": slate, "mug": mug, "lantern": lantern, "staff": staff}


def finish(name, p, sc):
    objs = []
    for st, bm in p.sets.items():
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.normal_update()
        uv = bm.loops.layers.uv.new("UVMap")
        col = bm.loops.layers.color.new("Col")
        zs = [v.co.z for v in bm.verts]
        z0, z1 = min(zs), max(zs) + 1e-6
        for f in bm.faces:
            f.smooth = not st.endswith("slate")
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops:
                co = l.vert.co
                l[uv].uv = ((co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y))
                l[uv].uv = (l[uv].uv[0] / TILE, l[uv].uv[1] / TILE)
                k = 0.72 + 0.28 * max(0.0, min(1.0, (l.vert.normal.z + 1.0) * 0.5)) * (0.8 + 0.2 * (co.z - z0) / (z1 - z0))
                l[col] = (k, k, k, 1.0)
        part, _, mat = st.rpartition(":")                      # "satchel:cloth": its own node (the holder leans the staff alone)
        nm = "%s__%s" % ((part or name).capitalize(), mat)
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        if me.color_attributes:                     # the built layer as COLOR_0 (unset, the export wrote a white COLOR_0 first)
            me.color_attributes.active_color = me.color_attributes[0]
            me.color_attributes.render_color_index = 0
        bm.free()
        m = bpy.data.materials.get(mat)
        if m is None or m.library is not None:
            m = bpy.data.materials.new(mat)
        me.materials.append(m)
        ob = bpy.data.objects.new(nm, me)
        sc.collection.objects.link(ob)
        objs.append(ob)
    return objs


def main():
    sc = bpy.data.scenes.get("QuestProps") or bpy.data.scenes.new("QuestProps")
    if bpy.context.window:
        bpy.context.window.scene = sc
    for o in list(sc.objects):
        bpy.data.objects.remove(o)
    out = {}
    for i, name in enumerate(ONLY or list(REG)):
        p = Part()
        REG[name](p)
        objs = finish(name, p, sc)
        for o in sc.objects:
            o.select_set(o in objs)
        path = os.path.join(PROPS, "quest_%s.glb" % name)
        with bpy.context.temp_override(scene=sc):
            bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                      export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                      export_texcoords=True, export_vertex_color='ACTIVE')
        tris = sum(len(pg.vertices) - 2 for o in objs for pg in o.data.polygons)
        for o in objs:
            o.location.x = i * 0.8
        out[name] = (tris, [o.name for o in objs])
        print("QUEST_PROP %-8s %4d tris  %s" % (name, tris, [o.name for o in objs]))
    return out


result = main()
